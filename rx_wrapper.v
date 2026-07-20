// =====================================================
// rx_wrapper.v
//
// Receiver wrapper. Bundles the three RX-side modules
// into a single block with clean external ports:
//
//   manchester_decoder
//         ↓
//   crc_checker
//         ↓
//   packet_parser
//
// External inputs  : 80-bit received frame (from channel_model)
// External outputs : verified telemetry fields + status signals
// =====================================================

module rx_wrapper (
    input  wire        clk,
    input  wire        rst,

    // ---- Received frame input (from channel_model) ----
    input  wire [79:0] received_frame,
    input  wire        received_valid,

    // ---- Decoded telemetry fields (to application layer) ----
    output wire [7:0]  preamble,
    output wire [7:0]  device_id,
    output wire [7:0]  temperature,
    output wire [7:0]  pressure,
    output wire        telemetry_valid,

    // ---- Status signals (useful for monitoring / top-level TB) ----
    output wire        crc_pass,
    output wire        crc_fail,
    output wire        decode_error
);

    // ---- Internal wires between pipeline stages ----
    wire [39:0] decoded_frame;
    wire        decoded_valid;

    wire [31:0] packet;
    wire        packet_valid;

    // ---- Stage 1: Manchester Decoder ----
    manchester_decoder u_manchester_decoder (
        .clk            (clk),
        .rst            (rst),
        .received_frame (received_frame),
        .received_valid (received_valid),
        .decoded_frame  (decoded_frame),
        .decoded_valid  (decoded_valid),
        .decode_error   (decode_error)
    );

    // ---- Stage 2: CRC Checker ----
    crc_checker u_crc_checker (
        .clk          (clk),
        .rst          (rst),
        .decoded_frame(decoded_frame),
        .decoded_valid(decoded_valid),
        .packet       (packet),
        .crc_pass     (crc_pass),
        .crc_fail     (crc_fail),
        .packet_valid (packet_valid)
    );

    // ---- Stage 3: Packet Parser ----
    packet_parser u_packet_parser (
        .clk             (clk),
        .rst             (rst),
        .packet          (packet),
        .packet_valid    (packet_valid),
        .crc_pass        (crc_pass),
        .preamble        (preamble),
        .device_id       (device_id),
        .temperature     (temperature),
        .pressure        (pressure),
        .telemetry_valid (telemetry_valid)
    );

endmodule
