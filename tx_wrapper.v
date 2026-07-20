// =====================================================
// tx_wrapper.v
//
// Transmitter wrapper. Bundles the four TX-side modules
// into a single block with clean external ports:
//
//   sensor_interface
//         ↓
//   packet_formatter
//         ↓
//   crc8
//         ↓
//   manchester_encoder
//
// External inputs  : raw sensor data (temp_in, pressure_in, valid)
// External outputs : 80-bit Manchester-encoded frame ready for channel
// =====================================================

module tx_wrapper (
    input  wire        clk,
    input  wire        rst,

    // ---- Sensor inputs (from the outside world / testbench) ----
    input  wire [7:0]  temp_in,
    input  wire [7:0]  pressure_in,
    input  wire        sensor_valid,

    // ---- Encoded frame output (to channel_model) ----
    output wire [79:0] encoded_frame,
    output wire        encoded_valid
);

    // ---- Internal wires between pipeline stages ----
    wire [7:0]  temperature;
    wire [7:0]  pressure;
    wire        data_valid;

    wire [31:0] packet;
    wire        packet_valid;

    wire [39:0] frame;
    wire        frame_valid;

    // ---- Stage 1: Sensor Interface ----
    sensor_interface u_sensor_interface (
        .clk         (clk),
        .rst         (rst),
        .temp_in     (temp_in),
        .pressure_in (pressure_in),
        .valid       (sensor_valid),
        .temperature (temperature),
        .pressure    (pressure),
        .data_valid  (data_valid)
    );

    // ---- Stage 2: Packet Formatter ----
    packet_formatter u_packet_formatter (
        .clk          (clk),
        .rst          (rst),
        .temperature  (temperature),
        .pressure     (pressure),
        .data_valid   (data_valid),
        .packet       (packet),
        .packet_valid (packet_valid)
    );

    // ---- Stage 3: CRC Generator ----
    crc8 u_crc8 (
        .clk          (clk),
        .rst          (rst),
        .packet       (packet),
        .packet_valid (packet_valid),
        .frame        (frame),
        .frame_valid  (frame_valid)
    );

    // ---- Stage 4: Manchester Encoder ----
    manchester_encoder u_manchester_encoder (
        .clk           (clk),
        .rst           (rst),
        .frame         (frame),
        .frame_valid   (frame_valid),
        .encoded_frame (encoded_frame),
        .encoded_valid (encoded_valid)
    );

endmodule
