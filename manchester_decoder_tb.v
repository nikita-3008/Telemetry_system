// =====================================================
// manchester_decoder_tb.v
//
// Test 1: feed manchester_encoder's actual output into
//         the decoder directly -> must recover the
//         original 40-bit frame exactly.
// Test 2: inject an invalid Manchester symbol (00 or 11)
//         -> decode_error must assert.
// Test 3: full chain through channel_model in MODE_IDEAL
//         and MODE_SINGLE, demonstrating that a single
//         bit-flip either trips decode_error OR silently
//         changes the decoded data (CRC's job to catch
//         the latter case).
// =====================================================

`timescale 1ns/1ps

module manchester_decoder_tb;

    localparam [1:0] MODE_IDEAL  = 2'd0;
    localparam [1:0] MODE_SINGLE = 2'd1;
    localparam [1:0] MODE_BURST  = 2'd2;

    reg         clk;
    reg         rst;

    // ---- manchester_encoder signals ----
    reg  [39:0] frame;
    reg         frame_valid;
    wire [79:0] encoded_frame;
    wire        encoded_valid;

    // ---- channel_model signals ----
    reg         error_enable;
    reg  [1:0]  error_mode;
    wire [79:0] received_frame_ch;
    wire        received_valid_ch;

    // ---- manchester_decoder signals (standalone-drive path) ----
    reg  [79:0] received_frame;
    reg         received_valid;
    wire [39:0] decoded_frame;
    wire        decoded_valid;
    wire        decode_error;

    // ---- manchester_decoder signals (chained path, separate instance) ----
    wire [39:0] decoded_frame_ch;
    wire        decoded_valid_ch;
    wire        decode_error_ch;

    integer errors = 0;

    localparam [39:0] ORIGINAL_FRAME = 40'hAA0119645A;

    // ---- Instantiate modules ----
    manchester_encoder enc (
        .clk(clk), .rst(rst),
        .frame(frame), .frame_valid(frame_valid),
        .encoded_frame(encoded_frame), .encoded_valid(encoded_valid)
    );

    manchester_decoder dec_standalone (
        .clk(clk), .rst(rst),
        .received_frame(received_frame), .received_valid(received_valid),
        .decoded_frame(decoded_frame), .decoded_valid(decoded_valid), .decode_error(decode_error)
    );

    channel_model chan (
        .clk(clk), .rst(rst),
        .encoded_frame(encoded_frame), .encoded_valid(encoded_valid),
        .error_enable(error_enable), .error_mode(error_mode),
        .received_frame(received_frame_ch), .received_valid(received_valid_ch)
    );

    manchester_decoder dec_chained (
        .clk(clk), .rst(rst),
        .received_frame(received_frame_ch), .received_valid(received_valid_ch),
        .decoded_frame(decoded_frame_ch), .decoded_valid(decoded_valid_ch), .decode_error(decode_error_ch)
    );

    // ---- Clock generator (10ns period) ----
    initial clk = 0;
    always #5 clk = ~clk;

    // ---- Helper: drive the encoder with a frame, wait a clock ----
    task apply_frame(input [39:0] f, input fv);
        begin
            frame       = f;
            frame_valid = fv;
            @(posedge clk);
            #1;
        end
    endtask

    // ---- Helper: drive the decoder directly with a received_frame, wait a clock ----
    task apply_received(input [79:0] rf, input rv);
        begin
            received_frame = rf;
            received_valid = rv;
            @(posedge clk);
            #1;
        end
    endtask

    initial begin
        $dumpfile("manchester_decoder_tb.vcd");
        $dumpvars(0, manchester_decoder_tb);

        // ---- Global reset ----
        rst            = 1;
        frame          = 40'h0;
        frame_valid    = 0;
        received_frame = 80'h0;
        received_valid = 0;
        error_enable   = 0;
        error_mode     = MODE_IDEAL;
        @(posedge clk); #1;
        rst = 0;

        // =====================================================
        // Test 1: encoder output fed straight into decoder
        // =====================================================
        // Step A: get the encoder to produce encoded_frame for ORIGINAL_FRAME
        apply_frame(ORIGINAL_FRAME, 1'b1);
        $display("INFO: encoder produced encoded_frame = %020h", encoded_frame);

        // Step B: feed that exact value into the standalone decoder
        apply_received(encoded_frame, 1'b1);

        if (decoded_frame !== ORIGINAL_FRAME) begin
            errors = errors + 1;
            $display("FAIL [Test1_RoundTrip_FrameMatches] decoded=%010h (exp %010h)",
                      decoded_frame, ORIGINAL_FRAME);
        end
        else
            $display("PASS [Test1_RoundTrip_FrameMatches] decoded=%010h matches original", decoded_frame);

        if (decode_error !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL [Test1b_RoundTrip_NoError] decode_error=%0b (exp 0)", decode_error);
        end
        else
            $display("PASS [Test1b_RoundTrip_NoError] decode_error=0 as expected");

        if (decoded_valid !== 1'b1) begin
            errors = errors + 1;
            $display("FAIL [Test1c_RoundTrip_Valid] decoded_valid=%0b (exp 1)", decoded_valid);
        end
        else
            $display("PASS [Test1c_RoundTrip_Valid] decoded_valid=1 as expected");

        // =====================================================
        // Test 2: inject an invalid Manchester symbol (11) at
        // the very first pair (bits 79:78), corrupting both
        // bits of that pair so it can no longer be 01 or 10.
        // =====================================================
        apply_received({2'b11, encoded_frame[77:0]}, 1'b1);

        if (decode_error !== 1'b1) begin
            errors = errors + 1;
            $display("FAIL [Test2_InvalidSymbol_ErrorFlagged] decode_error=%0b (exp 1)", decode_error);
        end
        else
            $display("PASS [Test2_InvalidSymbol_ErrorFlagged] decode_error=1 as expected");

        // Also test the 00 invalid case at a different pair (bits 41:40, decodes bit 20)
        apply_received({encoded_frame[79:42], 2'b00, encoded_frame[39:0]}, 1'b1);
        if (decode_error !== 1'b1) begin
            errors = errors + 1;
            $display("FAIL [Test2b_InvalidSymbol00_ErrorFlagged] decode_error=%0b (exp 1)", decode_error);
        end
        else
            $display("PASS [Test2b_InvalidSymbol00_ErrorFlagged] decode_error=1 as expected");

        // =====================================================
        // Test 3: full chain through channel_model
        // =====================================================

        // ---- Mode 0: Ideal channel ----
        error_enable = 0;
        error_mode   = MODE_IDEAL;
        apply_frame(ORIGINAL_FRAME, 1'b1);
        // chan + dec_chained need one more cycle each to propagate
        apply_frame(ORIGINAL_FRAME, 1'b1); // hold valid so pipeline keeps flowing
        apply_frame(ORIGINAL_FRAME, 1'b1);

        if (decoded_frame_ch !== ORIGINAL_FRAME || decode_error_ch !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL [Test3_IdealChannel_ExactRecovery] decoded=%010h err=%0b (exp %010h, err=0)",
                      decoded_frame_ch, decode_error_ch, ORIGINAL_FRAME);
        end
        else
            $display("PASS [Test3_IdealChannel_ExactRecovery] decoded=%010h, decode_error=0",
                      decoded_frame_ch);

        // ---- Mode 1: Single-bit error ----
        error_enable = 1;
        error_mode   = MODE_SINGLE;
        apply_frame(ORIGINAL_FRAME, 1'b1);
        apply_frame(ORIGINAL_FRAME, 1'b1);
        apply_frame(ORIGINAL_FRAME, 1'b1);

        $display("INFO: [Test4_SingleBitError] decoded=%010h decode_error=%0b (original=%010h)",
                  decoded_frame_ch, decode_error_ch, ORIGINAL_FRAME);

        // Per the spec: flipping bit 17 of the encoded frame may either
        // (a) produce an invalid symbol -> decode_error=1, or
        // (b) flip a valid-but-wrong symbol -> decode_error=0 but decoded_frame != ORIGINAL_FRAME.
        // Either outcome is acceptable; what's NOT acceptable is decode_error=0 AND decoded_frame == ORIGINAL_FRAME,
        // since a real bit error occurred and must show up somewhere.
        if (decode_error_ch === 1'b0 && decoded_frame_ch === ORIGINAL_FRAME) begin
            errors = errors + 1;
            $display("FAIL [Test4_SingleBitError_MustShowSomewhere] error was injected but neither decode_error nor data mismatch occurred");
        end
        else
            $display("PASS [Test4_SingleBitError_DetectedSomehow] error manifested as decode_error=%0b and/or data mismatch (decoded!=original: %0b)",
                      decode_error_ch, (decoded_frame_ch !== ORIGINAL_FRAME));

        // ---- Mode 2: Burst error ----
        error_enable = 1;
        error_mode   = MODE_BURST;
        apply_frame(ORIGINAL_FRAME, 1'b1);
        apply_frame(ORIGINAL_FRAME, 1'b1);
        apply_frame(ORIGINAL_FRAME, 1'b1);

        $display("INFO: [Test5_BurstError] decoded=%010h decode_error=%0b (original=%010h)",
                  decoded_frame_ch, decode_error_ch, ORIGINAL_FRAME);

        if (decode_error_ch === 1'b0 && decoded_frame_ch === ORIGINAL_FRAME) begin
            errors = errors + 1;
            $display("FAIL [Test5_BurstError_MustShowSomewhere] burst error injected but neither decode_error nor data mismatch occurred");
        end
        else
            $display("PASS [Test5_BurstError_DetectedSomehow] error manifested as decode_error=%0b and/or data mismatch (decoded!=original: %0b)",
                      decode_error_ch, (decoded_frame_ch !== ORIGINAL_FRAME));

        // =====================================================
        // Test 6: hold / reset behavior on standalone decoder
        // =====================================================
        apply_received(80'hFFFFFFFFFFFFFFFFFFFF, 1'b0);
        if (decoded_valid !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL [Test6_ReceivedValidLow] decoded_valid=%0b (exp 0)", decoded_valid);
        end
        else
            $display("PASS [Test6_ReceivedValidLow] decoded_valid=0, output held");

        rst = 1;
        @(posedge clk); #1;
        if (decoded_frame !== 40'h0 || decoded_valid !== 1'b0 || decode_error !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL [Test7_MidStreamReset] decoded=%010h valid=%0b err=%0b",
                      decoded_frame, decoded_valid, decode_error);
        end
        else
            $display("PASS [Test7_MidStreamReset] cleared correctly");
        rst = 0;

        // ---- Summary ----
        if (errors == 0)
            $display("\n=== ALL TESTS PASSED ===\n");
        else
            $display("\n=== %0d TEST(S) FAILED ===\n", errors);

        $finish;
    end

endmodule
