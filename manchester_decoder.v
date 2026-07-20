// =====================================================
// manchester_decoder.v
//
// Recovers the original 40-bit frame from the 80-bit
// Manchester-encoded received_frame. Combinational,
// all-at-once (matches the encoder's style: no FSM,
// no serial bit-by-bit processing).
//
// IEEE convention (matches manchester_encoder.v):
//   01 -> decoded bit 0
//   10 -> decoded bit 1
//   00 -> invalid symbol (decode_error)
//   11 -> invalid symbol (decode_error)
//
// Bit ordering matches the encoder exactly:
//   received_frame[79:78] (first pair) -> decoded_frame[39]
//   received_frame[1:0]   (last pair)  -> decoded_frame[0]
//
// decode_error is asserted if ANY of the 40 symbol pairs
// is invalid (00 or 11), even if only one bit was flipped
// by the channel.
// =====================================================

module manchester_decoder (
    input  wire        clk,
    input  wire        rst,         // synchronous, active-high
    input  wire [79:0] received_frame,
    input  wire        received_valid,

    output reg  [39:0] decoded_frame,
    output reg         decoded_valid,
    output reg         decode_error
);

    // ---------------------------------------------------
    // Combinational Manchester-decode function.
    // Processes all 40 symbol pairs in one pass.
    // Returns {error_flag, decoded_bits} packed into 41 bits:
    //   result[40]    = decode_error (1 if any pair invalid)
    //   result[39:0]  = decoded data bits
    // ---------------------------------------------------
    function [40:0] manchester_decode;
        input [79:0] data;
        integer i;
        integer bit_idx;
        reg [1:0] pair;
        reg [39:0] decoded;
        reg        err;
        begin
            decoded = 40'd0;
            err     = 1'b0;
            // i walks the original frame bit positions 39 downto 0,
            // mirroring the encoder's loop exactly.
            for (i = 39; i >= 0; i = i - 1) begin
                // Pair for decoded bit i sits at received_frame[(2*i)+1 : 2*i]
                pair = data[(2*i)+1 -: 2];
                case (pair)
                    2'b10: decoded[i] = 1'b1;
                    2'b01: decoded[i] = 1'b0;
                    default: begin
                        decoded[i] = 1'b0; // undefined bit on error; CRC/parser shouldn't trust it
                        err = 1'b1;
                    end
                endcase
            end
            manchester_decode = {err, decoded};
        end
    endfunction

    wire [40:0] decode_result = manchester_decode(received_frame);

    always @(posedge clk) begin
        if (rst) begin
            decoded_frame <= 40'd0;
            decoded_valid <= 1'b0;
            decode_error  <= 1'b0;
        end
        else if (received_valid) begin
            decoded_frame <= decode_result[39:0];
            decoded_valid <= 1'b1;
            decode_error  <= decode_result[40];
        end
        else begin
            // received_valid = 0: hold previous outputs, nothing new to decode
            decoded_frame <= decoded_frame;
            decoded_valid <= 1'b0;
            decode_error  <= 1'b0;
        end
    end

endmodule
