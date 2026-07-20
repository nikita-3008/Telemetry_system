// =====================================================
// packet_parser.v
//
// Final receiver stage. Extracts individual telemetry
// fields from the 32-bit packet, but ONLY when the
// upstream CRC checker has confirmed integrity
// (crc_pass=1). Performs no error checking itself --
// that responsibility belongs entirely to crc_checker.v.
//
// Design choice (per spec's recommended approach):
// on crc_pass=0, HOLD the last valid telemetry values
// and deassert telemetry_valid, rather than clearing the
// fields to zero. This means a momentary bad packet
// doesn't erase the most recent known-good reading from
// the application's view -- telemetry_valid is the
// authoritative "is this fresh" signal either way.
// =====================================================

module packet_parser (
    input  wire        clk,
    input  wire        rst,         // synchronous, active-high
    input  wire        packet_valid,
    input  wire        crc_pass,
    input  wire [31:0] packet,

    output reg  [7:0]  preamble,
    output reg  [7:0]  device_id,
    output reg  [7:0]  temperature,
    output reg  [7:0]  pressure,
    output reg         telemetry_valid
);

    always @(posedge clk) begin
        if (rst) begin
            preamble        <= 8'd0;
            device_id       <= 8'd0;
            temperature     <= 8'd0;
            pressure        <= 8'd0;
            telemetry_valid <= 1'b0;
        end
        else if (packet_valid && crc_pass) begin
            preamble        <= packet[31:24];
            device_id       <= packet[23:16];
            temperature     <= packet[15:8];
            pressure        <= packet[7:0];
            telemetry_valid <= 1'b1;
        end
        else begin
            // Either no packet arrived, or it failed CRC: hold the last
            // known-good fields, but tell the application this cycle's
            // data is NOT fresh by deasserting telemetry_valid.
            preamble        <= preamble;
            device_id       <= device_id;
            temperature     <= temperature;
            pressure        <= pressure;
            telemetry_valid <= 1'b0;
        end
    end

endmodule
