// =====================================================
// channel_model.v
//
// Models the communication channel between the
// Manchester encoder and decoder. Capable of injecting
// deterministic single-bit and burst errors into the
// 80-bit encoded frame, to validate the receiver's
// error-detection capability (CRC) later in the project.
//
// Error modes:
//   error_mode = 0 (MODE_IDEAL)  : no errors, passthrough
//   error_mode = 1 (MODE_SINGLE) : flip exactly bit 17
//   error_mode = 2 (MODE_BURST)  : flip bits 25,26,27
//
// error_enable gates whether any injection happens at
// all -- when low, output always equals input regardless
// of error_mode.
// =====================================================

module channel_model (
    input  wire        clk,
    input  wire        rst,         // synchronous, active-high
    input  wire [79:0] encoded_frame,
    input  wire        encoded_valid,
    input  wire        error_enable,
    input  wire [1:0]  error_mode,

    output reg  [79:0] received_frame,
    output reg         received_valid
);

    localparam [1:0] MODE_IDEAL  = 2'd0;
    localparam [1:0] MODE_SINGLE = 2'd1;
    localparam [1:0] MODE_BURST  = 2'd2;

    // Fixed bit positions for deterministic error injection
    localparam SINGLE_BIT   = 17;
    localparam BURST_BIT_LO = 25;
    localparam BURST_BIT_HI = 27;

    // ---------------------------------------------------
    // Combinational error-injection function.
    // Takes the clean encoded frame and returns the
    // (possibly corrupted) frame the receiver will see.
    // ---------------------------------------------------
    function [79:0] inject_errors;
        input [79:0] clean_frame;
        input        enable;
        input [1:0]  mode;
        reg   [79:0] result;
        begin
            result = clean_frame;
            if (enable) begin
                case (mode)
                    MODE_IDEAL: begin
                        result = clean_frame; // no change
                    end
                    MODE_SINGLE: begin
                        result[SINGLE_BIT] = ~clean_frame[SINGLE_BIT];
                    end
                    MODE_BURST: begin
                        result[BURST_BIT_LO] = ~clean_frame[BURST_BIT_LO];
                        result[BURST_BIT_LO+1] = ~clean_frame[BURST_BIT_LO+1];
                        result[BURST_BIT_HI] = ~clean_frame[BURST_BIT_HI];
                    end
                    default: begin
                        result = clean_frame; // unrecognized mode -> ideal
                    end
                endcase
            end
            inject_errors = result;
        end
    endfunction

    wire [79:0] channel_output = inject_errors(encoded_frame, error_enable, error_mode);

    always @(posedge clk) begin
        if (rst) begin
            received_frame <= 80'd0;
            received_valid <= 1'b0;
        end
        else if (encoded_valid) begin
            received_frame <= channel_output;
            received_valid <= 1'b1;
        end
        else begin
            // encoded_valid = 0: hold previous output, no new frame to pass through
            received_frame <= received_frame;
            received_valid <= 1'b0;
        end
    end

endmodule
