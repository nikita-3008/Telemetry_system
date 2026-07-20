# Digital Telemetry System — RTL Verilog

A complete end-to-end digital telemetry communication system implemented in synthesisable Verilog. Covers the full pipeline from raw sensor acquisition through Manchester-encoded transmission, configurable channel error injection, and CRC-verified recovery at the receiver.

Built and verified using **Icarus Verilog**. Every module has an independent testbench. All CRC values independently cross-verified against a Python reference implementation.

---

## System Architecture

```
╔══════════════════════════════════════╗
║           TRANSMITTER                ║
║                                      ║
║  ┌─────────────────────────────┐     ║
║  │      sensor_interface       │  ◄──── temp_in, pressure_in, valid
║  └────────────┬────────────────┘     ║
║               │ temperature, pressure, data_valid
║  ┌────────────▼────────────────┐     ║
║  │      packet_formatter       │     ║
║  └────────────┬────────────────┘     ║
║               │ packet[31:0], packet_valid
║  ┌────────────▼────────────────┐     ║
║  │          crc8               │     ║
║  └────────────┬────────────────┘     ║
║               │ frame[39:0], frame_valid
║  ┌────────────▼────────────────┐     ║
║  │     manchester_encoder      │     ║
║  └────────────┬────────────────┘     ║
╚══════════════════════════════════════╝
               │ encoded_frame[79:0], encoded_valid
╔══════════════▼═══════════════════════╗
║           CHANNEL                    ║
║  ┌─────────────────────────────┐     ║
║  │       channel_model         │  ◄──── error_enable, error_mode
║  └────────────┬────────────────┘     ║
╚══════════════════════════════════════╝
               │ received_frame[79:0], received_valid
╔══════════════▼═══════════════════════╗
║            RECEIVER                  ║
║  ┌─────────────────────────────┐     ║
║  │     manchester_decoder      │     ║
║  └────────────┬────────────────┘     ║
║               │ decoded_frame[39:0], decoded_valid, decode_error
║  ┌────────────▼────────────────┐     ║
║  │        crc_checker          │     ║
║  └────────────┬────────────────┘     ║
║               │ packet[31:0], packet_valid, crc_pass, crc_fail
║  ┌────────────▼────────────────┐     ║
║  │       packet_parser         │     ║
║  └────────────┬────────────────┘     ║
╚══════════════════════════════════════╝
               │
        preamble, device_id, temperature, pressure, telemetry_valid
```

---

## Packet Format

Every telemetry transmission follows a fixed 40-bit frame:

```
 39      32  31      24  23      16  15       8  7        0
┌──────────┬──────────┬──────────┬──────────┬──────────┐
│ Preamble │ Device ID│   Temp   │ Pressure │   CRC-8  │
│   0xAA   │   0x01   │  8 bits  │  8 bits  │   0xD9*  │
└──────────┴──────────┴──────────┴──────────┴──────────┘
                                              *for temp=25, pressure=100
```

After Manchester encoding the 40-bit frame becomes **80 bits**.

```
Example:
  Temperature = 25°C  (0x19)
  Pressure    = 100   (0x64)
  Packet      = AA 01 19 64
  CRC-8       = D9
  Frame       = AA 01 19 64 D9      (40 bits)
  Encoded     = 9999555656966965A696 (80 bits)
```

---

## Modules

### Transmitter

| Module | Purpose | Inputs | Outputs |
|---|---|---|---|
| `sensor_interface.v` | Captures sensor data on valid strobe | `temp_in[7:0]`, `pressure_in[7:0]`, `valid` | `temperature[7:0]`, `pressure[7:0]`, `data_valid` |
| `packet_formatter.v` | Builds `[Preamble\|DevID\|Temp\|Pressure]` | `temperature`, `pressure`, `data_valid` | `packet[31:0]`, `packet_valid` |
| `crc8.v` | Computes CRC-8-ATM checksum | `packet[31:0]`, `packet_valid` | `frame[39:0]`, `frame_valid` |
| `manchester_encoder.v` | Encodes 40-bit frame → 80-bit output | `frame[39:0]`, `frame_valid` | `encoded_frame[79:0]`, `encoded_valid` |

### Channel

| Module | Purpose | Inputs | Outputs |
|---|---|---|---|
| `channel_model.v` | Injects deterministic errors | `encoded_frame[79:0]`, `error_enable`, `error_mode[1:0]` | `received_frame[79:0]`, `received_valid` |

**Error modes:**

| `error_mode` | Behaviour |
|---|---|
| `2'b00` — IDEAL | No errors, passthrough |
| `2'b01` — SINGLE | Flip bit 17 (single-bit error) |
| `2'b10` — BURST | Flip bits 25, 26, 27 (burst error) |

### Receiver

| Module | Purpose | Inputs | Outputs |
|---|---|---|---|
| `manchester_decoder.v` | Decodes 80-bit → 40-bit, flags bad symbols | `received_frame[79:0]`, `received_valid` | `decoded_frame[39:0]`, `decoded_valid`, `decode_error` |
| `crc_checker.v` | Recomputes CRC, compares to received | `decoded_frame[39:0]`, `decoded_valid` | `packet[31:0]`, `crc_pass`, `crc_fail`, `packet_valid` |
| `packet_parser.v` | Extracts fields when `crc_pass=1` | `packet[31:0]`, `packet_valid`, `crc_pass` | `preamble`, `device_id`, `temperature`, `pressure`, `telemetry_valid` |

### Wrappers

| Module | Wraps | External Interface |
|---|---|---|
| `tx_wrapper.v` | sensor_interface → packet_formatter → crc8 → manchester_encoder | Sensor inputs in, encoded frame out |
| `rx_wrapper.v` | manchester_decoder → crc_checker → packet_parser | Received frame in, telemetry fields out |
| `telemetry_system.v` | tx_wrapper → channel_model → rx_wrapper | Sensor inputs + channel control in, telemetry + status out |

---

## Manchester Encoding

IEEE 802.3 convention used throughout:

```
Input bit 1  →  10  (high-then-low transition)
Input bit 0  →  01  (low-then-high transition)

Invalid pairs (never produced by encoder):
  00  →  decode_error = 1
  11  →  decode_error = 1
```

Every bit has a guaranteed transition, making the signal **self-clocking** and **DC-balanced**.

---

## CRC-8 Specification

| Parameter | Value |
|---|---|
| Standard | CRC-8-ATM / CRC-8-ITU |
| Polynomial | x⁸ + x² + x + 1 |
| Hex | `0x07` |
| Initial value | `0x00` |
| Processing | MSB-first, 32 bits |
| Final XOR | None |

**Verified reference values:**

| Packet | CRC | Frame |
|---|---|---|
| `AA011964` | `D9` | `AA011964D9` |
| `AA011A64` | `E6` | `AA011A64E6` |
| `AA011969` | `FA` | `AA011969FA` |

All values cross-verified against an independent Python implementation.

---

## Pipeline Latency

Every module is a single registered stage. Total latency through the system:

```
sensor_interface    1 cycle  ┐
packet_formatter    1 cycle  │
crc8                1 cycle  ├── TX: 4 cycles
manchester_encoder  1 cycle  ┘
channel_model       1 cycle  ─── Channel: 1 cycle
manchester_decoder  1 cycle  ┐
crc_checker         1 cycle  ├── RX: 3 cycles
packet_parser       1 cycle  ┘

Total: 8 clock cycles from sensor input to verified telemetry output
```

---

## File Structure

```
telemetry-system/
│
├── sensor_interface.v          # Sensor capture
├── sensor_interface_tb.v
│
├── packet_formatter.v          # Frame builder
├── packet_formatter_tb.v
│
├── crc8.v                      # CRC-8 generator
├── crc8_tb.v
│
├── manchester_encoder.v        # 40→80 bit encoder
├── manchester_encoder_tb.v
│
├── channel_model.v             # Error injection
├── channel_model_tb.v
│
├── manchester_decoder.v        # 80→40 bit decoder
├── manchester_decoder_tb.v
│
├── crc_checker.v               # CRC verifier
├── crc_checker_tb.v
│
├── packet_parser.v             # Field extractor
├── packet_parser_tb.v
│
├── tx_wrapper.v                # TX subsystem wrapper
├── tx_wrapper_tb.v
│
├── rx_wrapper.v                # RX subsystem wrapper
├── rx_wrapper_tb.v
│
├── telemetry_system.v          # Top-level integration
└── telemetry_system_tb.v
```

---

## Requirements

- [Icarus Verilog](http://iverilog.icarus.com/) — `iverilog` + `vvp`
- [GTKWave](http://gtkwave.sourceforge.net/) — for waveform viewing (optional)

**Install on Ubuntu/Debian:**
```bash
sudo apt-get install iverilog gtkwave
```

**Install on Windows:**
Download the [Icarus Verilog Windows installer](https://bleyer.org/icarus/) which includes GTKWave.

---

## Running the Simulations

All commands assume you are inside the project folder.

### Individual modules

```bash
# Sensor Interface
iverilog -o sim_sensor_interface sensor_interface.v sensor_interface_tb.v && vvp sim_sensor_interface

# Packet Formatter
iverilog -o sim_packet_formatter packet_formatter.v packet_formatter_tb.v && vvp sim_packet_formatter

# CRC Generator
iverilog -o sim_crc8 crc8.v crc8_tb.v && vvp sim_crc8

# Manchester Encoder
iverilog -o sim_manchester_encoder manchester_encoder.v manchester_encoder_tb.v && vvp sim_manchester_encoder

# Channel Model
iverilog -o sim_channel_model channel_model.v channel_model_tb.v && vvp sim_channel_model

# Manchester Decoder
iverilog -o sim_manchester_decoder manchester_encoder.v channel_model.v manchester_decoder.v manchester_decoder_tb.v && vvp sim_manchester_decoder

# CRC Checker
iverilog -o sim_crc_checker crc_checker.v crc_checker_tb.v && vvp sim_crc_checker

# Packet Parser
iverilog -o sim_packet_parser packet_parser.v packet_parser_tb.v && vvp sim_packet_parser
```

### Wrapper modules

```bash
# TX Wrapper
iverilog -o sim_tx_wrapper \
  sensor_interface.v packet_formatter.v crc8.v manchester_encoder.v \
  tx_wrapper.v tx_wrapper_tb.v \
  && vvp sim_tx_wrapper

# RX Wrapper
iverilog -o sim_rx_wrapper \
  manchester_decoder.v crc_checker.v packet_parser.v \
  rx_wrapper.v rx_wrapper_tb.v \
  && vvp sim_rx_wrapper

# Full System Integration
iverilog -o sim_telemetry_system \
  sensor_interface.v packet_formatter.v crc8.v manchester_encoder.v \
  channel_model.v \
  manchester_decoder.v crc_checker.v packet_parser.v \
  tx_wrapper.v rx_wrapper.v telemetry_system.v telemetry_system_tb.v \
  && vvp sim_telemetry_system
```

### Viewing waveforms

```bash
gtkwave tx_wrapper_tb.vcd
gtkwave rx_wrapper_tb.vcd
gtkwave telemetry_system_tb.vcd
```

---

## Expected Output

### TX Wrapper
```
PASS [Test1_EncodedValid] encoded_valid=1
PASS [Test1_EncodedFrame] encoded_frame=9999555656966965a696 correct
PASS [Test2_EncodedValid] encoded_valid=1
PASS [Test2_EncodedFrame] encoded_frame=99995556595a69a99665 correct
PASS [Test3_SensorValidLow] encoded_valid=0 after sensor_valid deasserted
PASS [Test4_Reset] pipeline cleared on reset

=== ALL TESTS PASSED ===
```

### RX Wrapper
```
PASS [Test1_Status] telemetry_valid=1 crc_pass=1 crc_fail=0
PASS [Test1_Fields] preamble=AA device_id=01 temp=25 pressure=100
PASS [Test2_CrcFail] crc_fail=1 telemetry_valid=0
PASS [Test2_FieldsHeld] fields held from last good frame
PASS [Test3_DecodeError] decode_error=1 for invalid symbol
PASS [Test4_PacketDrop] all outputs deasserted on drop
PASS [Test5_Reset] all outputs cleared

=== ALL TESTS PASSED ===
```

### Full System Integration
```
========================================
  TELEMETRY SYSTEM INTEGRATION TEST
========================================

--- Scenario 1: Ideal Channel ---
PASS [Scenario1_IdealChannel_CrcPass]
PASS [Scenario1_DataIntegrity] temp=25 pressure=100 recovered correctly

--- Scenario 2: Single-Bit Error (channel flips bit 17) ---
PASS [Scenario2_LineCodeViolation] decode_error=1: Manchester decoder correctly flagged the corrupted symbol

--- Scenario 3: Burst Error (bits 25,26,27 flipped) ---
PASS [Scenario3_BurstError_CrcFail]

--- Scenario 4: Packet Drop ---
PASS [Scenario4_PacketDrop] no valid telemetry, no CRC verdict

--- Scenario 5: Recovery (ideal channel, new reading) ---
PASS [Scenario5_Recovery_CrcPass]
PASS [Scenario5_DataIntegrity] temp=31 pressure=108 recovered correctly

========================================
  ALL INTEGRATION TESTS PASSED
========================================
```

---

## Design Decisions

**Synchronous reset throughout** — all modules use active-high synchronous reset. Reset only takes effect on the rising clock edge, keeping timing deterministic and synthesis-tool-friendly.

**Combinational CRC and Manchester functions** — the CRC-8 calculation and Manchester encode/decode are implemented as Verilog functions whose internal `for` loops unroll into combinational logic at synthesis. Results are registered on the clock edge. This gives a clean one-cycle latency with no FSM complexity.

**Hold-on-invalid pipeline contract** — every module holds its output data register when the upstream valid signal is low, and deasserts its own valid output. This means no zero-injection into the downstream pipeline on idle cycles. The exception is `crc_checker`, where `crc_pass` and `crc_fail` both deassert on idle (no stale verdict persists when no frame arrived).

**Hold-on-CRC-fail in packet_parser** — when `crc_pass=0`, the parser holds the last known-good telemetry values rather than clearing to zero. A momentary bad packet should not erase the most recent valid measurement. `telemetry_valid` is the authoritative freshness signal.

**decode_error and crc_fail are complementary, not redundant:**
- `decode_error` catches line-code violations — a bit flip that produces an illegal Manchester symbol (00 or 11)
- `crc_fail` catches data corruption — a bit flip that turns one valid symbol into another, changing the decoded bit without a symbol violation
- The integration tests demonstrate both cases through simulation

---

## Verification Approach

Each module is verified in isolation before being used in a chain. Every testbench pretends to be only the immediately preceding module — no other modules are instantiated unless the test explicitly requires them (e.g. the Manchester decoder testbench includes a chained encoder+channel path alongside the standalone path).

CRC values and encoded frame values are cross-verified against independent Python implementations to confirm correctness beyond self-referential simulation:

```python
def crc8(data_bytes, poly=0x07):
    crc = 0
    for byte in data_bytes:
        for bit in format(byte, '08b'):
            msb = (crc >> 7) & 1
            crc = (crc << 1) & 0xFF
            if msb ^ int(bit):
                crc ^= poly
    return crc

crc8(bytes.fromhex('AA011964'))  # → 0xD9
```

---

## Possible Extensions

- LFSR-based pseudo-random noise source for probabilistic BER modelling
- Configurable `error_position` input so errors can be injected at any bit
- CRC-16 or CRC-32 for stronger error protection on longer packets
- Packet sequence numbers to detect dropped or reordered frames
- Multiple device IDs to model a multi-sensor network
- ARQ (Automatic Repeat Request) retransmission protocol

---

## License

MIT License — free to use, modify, and distribute with attribution.
