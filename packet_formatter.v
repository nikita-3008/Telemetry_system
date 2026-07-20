// =====================================================
// packet_formatter.v
//
// Takes the captured temperature/pressure from
// sensor_interface and packs them into a fixed-format
// 32-bit telemetry packet:
//
//   [Preamble 8b][Device ID 8b][Temperature 8b][Pressure 8b]
//   8'hAA         8'h01         from sensor      from sensor
//
// Captures a new packet whenever data_valid=1 on the
// clock edge, and asserts packet_valid for that cycle.
// =====================================================

module packet_formatter (
    input  wire        clk,
    input  wire        rst,         // synchronous, active-high
    input  wire [7:0]  temperature,
    input  wire [7:0]  pressure,
    input  wire        data_valid,

    output reg  [31:0] packet,
    output reg         packet_valid
);

    localparam [7:0] PREAMBLE  = 8'hAA;
    localparam [7:0] DEVICE_ID = 8'h01;

    always @(posedge clk) begin
        if (rst) begin
            packet       <= 32'd0;
            packet_valid <= 1'b0;
        end
        else if (data_valid) begin
            packet       <= {PREAMBLE, DEVICE_ID, temperature, pressure};
            packet_valid <= 1'b1;
        end
        else begin
            // data_valid = 0: hold previous packet, no new packet formed
            packet       <= packet;
            packet_valid <= 1'b0;
        end
    end

endmodule
