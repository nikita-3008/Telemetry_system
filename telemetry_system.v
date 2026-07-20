// =====================================================
// telemetry_system.v
//
// Top-level wrapper for the complete telemetry system.
// Connects the TX wrapper, channel model, and RX wrapper
// into a single module hierarchy:
//
//   tx_wrapper  (sensor_interface → packet_formatter
//                → crc8 → manchester_encoder)
//         ↓
//   channel_model  (configurable error injection)
//         ↓
//   rx_wrapper  (manchester_decoder → crc_checker
//                → packet_parser)
//
// All channel control signals are exposed at the top
// level so a single testbench can exercise the entire
// system under different channel conditions without
// touching any internal module directly.
// =====================================================

module telemetry_system (
    input  wire        clk,
    input  wire        rst,

    // ---- Sensor inputs ----
    input  wire [7:0]  temp_in,
    input  wire [7:0]  pressure_in,
    input  wire        sensor_valid,

    // ---- Channel control ----
    input  wire        error_enable,
    input  wire [1:0]  error_mode,

    // ---- Recovered telemetry outputs ----
    output wire [7:0]  preamble,
    output wire [7:0]  device_id,
    output wire [7:0]  temperature,
    output wire [7:0]  pressure,
    output wire        telemetry_valid,

    // ---- System status ----
    output wire        crc_pass,
    output wire        crc_fail,
    output wire        decode_error
);

    // ---- TX → Channel wires ----
    wire [79:0] encoded_frame;
    wire        encoded_valid;

    // ---- Channel → RX wires ----
    wire [79:0] received_frame;
    wire        received_valid;

    // ---- TX Wrapper ----
    tx_wrapper u_tx (
        .clk           (clk),
        .rst           (rst),
        .temp_in       (temp_in),
        .pressure_in   (pressure_in),
        .sensor_valid  (sensor_valid),
        .encoded_frame (encoded_frame),
        .encoded_valid (encoded_valid)
    );

    // ---- Channel Model ----
    channel_model u_channel (
        .clk            (clk),
        .rst            (rst),
        .encoded_frame  (encoded_frame),
        .encoded_valid  (encoded_valid),
        .error_enable   (error_enable),
        .error_mode     (error_mode),
        .received_frame (received_frame),
        .received_valid (received_valid)
    );

    // ---- RX Wrapper ----
    rx_wrapper u_rx (
        .clk             (clk),
        .rst             (rst),
        .received_frame  (received_frame),
        .received_valid  (received_valid),
        .preamble        (preamble),
        .device_id       (device_id),
        .temperature     (temperature),
        .pressure        (pressure),
        .telemetry_valid (telemetry_valid),
        .crc_pass        (crc_pass),
        .crc_fail        (crc_fail),
        .decode_error    (decode_error)
    );

endmodule
