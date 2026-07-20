// =====================================================
// manchester_encoder.v
//
// Takes the full 40-bit frame from crc8.v and produces
// an 80-bit Manchester-encoded frame, all in one clock
// cycle (no serialization, no FSM, no baud generator).
//
// IEEE convention:
//   input bit 0 -> output 01
//   input bit 1 -> output 10
//
// Bit ordering: frame[39] (MSB, the Preamble's top bit)
// is encoded first and placed in encoded_frame[79:78];
// frame[0] (CRC's LSB) is encoded last and placed in
// encoded_frame[1:0]. This preserves the natural
// left-to-right reading order of the original frame.
// =====================================================

module manchester_encoder (
    input  wire        clk,
    input  wire        rst,         // synchronous, active-high
    input  wire [39:0] frame,
    input  wire        frame_valid,

    output reg  [79:0] encoded_frame,
    output reg         encoded_valid
);

    // ---------------------------------------------------
    // Combinational Manchester-encode function.
    // Processes all 40 input bits in one pass (unrolled
    // combinational logic, not 40 sequential cycles).
    // ---------------------------------------------------
    function [79:0] manchester_encode;
        input [39:0] data;
        integer i;
        reg [79:0] result;
        begin
            result = 80'd0;
            for (i = 39; i >= 0; i = i - 1) begin
                // data[i] is encoded into a 2-bit pair.
                // Place it so frame[39] lands at encoded[79:78],
                // frame[0] lands at encoded[1:0].
                if (data[i])
                    result[(2*i)+1 -: 2] = 2'b10; // 1 -> 10
                else
                    result[(2*i)+1 -: 2] = 2'b01; // 0 -> 01
            end
            manchester_encode = result;
        end
    endfunction

    wire [79:0] encoded_result = manchester_encode(frame);

    always @(posedge clk) begin
        if (rst) begin
            encoded_frame <= 80'd0;
            encoded_valid <= 1'b0;
        end
        else if (frame_valid) begin
            encoded_frame <= encoded_result;
            encoded_valid <= 1'b1;
        end
        else begin
            // frame_valid = 0: hold previous encoded frame, no new output
            encoded_frame <= encoded_frame;
            encoded_valid <= 1'b0;
        end
    end

endmodule
