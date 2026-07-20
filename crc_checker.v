// =====================================================
// crc_checker.v
//
// Receiver-side CRC verification. Splits the 40-bit
// decoded_frame into the 32-bit packet and the 8-bit
// received CRC, recomputes the CRC over the packet using
// the IDENTICAL algorithm as crc8.v (same polynomial,
// same bit order, same initial value), and compares.
//
// decoded_frame = {packet[31:0], received_crc[7:0]}
//
// Outputs crc_pass / crc_fail (mutually exclusive, both
// gated by packet_valid) and passes the packet through
// for the next stage (packet_parser) to consume.
// =====================================================

module crc_checker (
    input  wire        clk,
    input  wire        rst,         // synchronous, active-high
    input  wire [39:0] decoded_frame,
    input  wire        decoded_valid,

    output reg  [31:0] packet,
    output reg         crc_pass,
    output reg         crc_fail,
    output reg         packet_valid
);

    localparam [7:0] CRC_POLY = 8'h07; // x^8 + x^2 + x + 1 (must match crc8.v exactly)

    // ---------------------------------------------------
    // Identical CRC-8 function to the one in crc8.v.
    // Re-declared here (Verilog has no shared-function
    // include mechanism without a package/`include), but
    // logic must be kept byte-for-byte identical to crc8.v
    // any time that module is changed.
    // ---------------------------------------------------
    function [7:0] crc8;
        input [31:0] data;
        integer i;
        reg [7:0] crc;
        reg       msb;
        begin
            crc = 8'h00;
            for (i = 31; i >= 0; i = i - 1) begin
                msb = crc[7] ^ data[i];
                crc = crc << 1;
                if (msb)
                    crc = crc ^ CRC_POLY;
            end
            crc8 = crc;
        end
    endfunction

    wire [31:0] rx_packet      = decoded_frame[39:8];
    wire [7:0]  received_crc   = decoded_frame[7:0];
    wire [7:0]  calculated_crc = crc8(rx_packet);
    wire        crc_match      = (calculated_crc == received_crc);

    always @(posedge clk) begin
        if (rst) begin
            packet       <= 32'd0;
            crc_pass     <= 1'b0;
            crc_fail     <= 1'b0;
            packet_valid <= 1'b0;
        end
        else if (decoded_valid) begin
            packet       <= rx_packet;
            crc_pass     <= crc_match;
            crc_fail     <= ~crc_match;
            packet_valid <= 1'b1;
        end
        else begin
            // decoded_valid = 0: no frame arrived (e.g. packet drop),
            // CRC check never executes -- packet_valid stays 0 and
            // crc_pass/crc_fail both deassert rather than holding
            // a stale verdict from a previous frame.
            packet       <= packet;
            crc_pass     <= 1'b0;
            crc_fail     <= 1'b0;
            packet_valid <= 1'b0;
        end
    end

endmodule
