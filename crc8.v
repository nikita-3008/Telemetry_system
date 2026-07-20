// =====================================================
// crc8.v
//
// Computes an 8-bit CRC (CRC-8-ATM, poly = x^8+x^2+x+1,
// 8'h07) over the 32-bit packet from packet_formatter,
// and outputs a 40-bit frame = {packet, crc}.
//
// CRC computation itself is a pure combinational function
// (crc8) that processes all 32 bits at once -- no FSM,
// no serial shifting. The function's result is then
// registered on the clock edge whenever packet_valid=1,
// same capture style as the earlier modules.
// =====================================================

module crc8 (
    input  wire        clk,
    input  wire        rst,         // synchronous, active-high
    input  wire [31:0] packet,
    input  wire        packet_valid,

    output reg  [39:0] frame,
    output reg         frame_valid
);

    localparam [7:0] CRC_POLY = 8'h07; // x^8 + x^2 + x + 1

    // ---------------------------------------------------
    // Combinational CRC-8 function.
    // Processes the 32-bit packet MSB-first, one bit at a
    // time, using the standard shift-and-XOR CRC algorithm.
    // This is "combinational" in the sense that it's a
    // pure function with no clock/state of its own --
    // the for-loop unrolls into 32 levels of XOR/shift
    // logic in one clock cycle, not 32 sequential cycles.
    // ---------------------------------------------------
    function [7:0] crc8;
        input [31:0] data;
        integer i;
        reg [7:0] crc;
        reg       msb;
        begin
            crc = 8'h00; // initial CRC register value
            for (i = 31; i >= 0; i = i - 1) begin
                msb = crc[7] ^ data[i];
                crc = crc << 1;
                if (msb)
                    crc = crc ^ CRC_POLY;
            end
            crc8 = crc;
        end
    endfunction

    wire [7:0] crc_result = crc8(packet);

    always @(posedge clk) begin
        if (rst) begin
            frame       <= 40'd0;
            frame_valid <= 1'b0;
        end
        else if (packet_valid) begin
            frame       <= {packet, crc_result};
            frame_valid <= 1'b1;
        end
        else begin
            // packet_valid = 0: hold previous frame, no new frame formed
            frame       <= frame;
            frame_valid <= 1'b0;
        end
    end

endmodule
