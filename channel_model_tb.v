// =====================================================
// channel_model_tb.v
//
// Pretends to be manchester_encoder.v. Drives
// encoded_frame / encoded_valid / error_enable /
// error_mode into the DUT and checks received_frame /
// received_valid, including counting exactly how many
// bits differ from the clean input in each mode.
// =====================================================

`timescale 1ns/1ps

module channel_model_tb;

    localparam [1:0] MODE_IDEAL  = 2'd0;
    localparam [1:0] MODE_SINGLE = 2'd1;
    localparam [1:0] MODE_BURST  = 2'd2;

    reg         clk;
    reg         rst;
    reg  [79:0] encoded_frame;
    reg         encoded_valid;
    reg         error_enable;
    reg  [1:0]  error_mode;

    wire [79:0] received_frame;
    wire        received_valid;

    integer errors = 0;
    integer i;
    integer diff_count;

    // A representative "clean" frame to corrupt: the
    // Manchester encoding of AA0119645A (from the previous
    // module's verified output).
    localparam [79:0] CLEAN_FRAME = 80'h99995556569669656699;

    // ---- Instantiate DUT ----
    channel_model dut (
        .clk            (clk),
        .rst            (rst),
        .encoded_frame  (encoded_frame),
        .encoded_valid  (encoded_valid),
        .error_enable   (error_enable),
        .error_mode     (error_mode),
        .received_frame (received_frame),
        .received_valid (received_valid)
    );

    // ---- Clock generator (10ns period) ----
    initial clk = 0;
    always #5 clk = ~clk;

    // ---- Helper task: apply one channel input and wait a clock ----
    task apply_input(input [79:0] f, input fv, input ee, input [1:0] em);
        begin
            encoded_frame = f;
            encoded_valid = fv;
            error_enable  = ee;
            error_mode    = em;
            @(posedge clk);
            #1; // settle before sampling
        end
    endtask

    // ---- Helper function: count differing bits between two 80-bit values ----
    function integer count_diff;
        input [79:0] a;
        input [79:0] b;
        integer j;
        integer cnt;
        begin
            cnt = 0;
            for (j = 0; j < 80; j = j + 1)
                if (a[j] !== b[j])
                    cnt = cnt + 1;
            count_diff = cnt;
        end
    endfunction

    initial begin
        $dumpfile("channel_model_tb.vcd");
        $dumpvars(0, channel_model_tb);

        // Reset
        rst           = 1;
        encoded_frame = 80'h0;
        encoded_valid = 0;
        error_enable  = 0;
        error_mode    = MODE_IDEAL;
        @(posedge clk); #1;

        if (received_frame !== 80'h0 || received_valid !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL [Test0_Reset] received_frame=%020h received_valid=%0b", received_frame, received_valid);
        end
        else
            $display("PASS [Test0_Reset] received_frame=0, received_valid=0");

        rst = 0;

        // ---- Test 1: error_enable = 0 -> output must equal input exactly ----
        apply_input(CLEAN_FRAME, 1'b1, 1'b0, MODE_IDEAL);
        if (received_frame !== CLEAN_FRAME) begin
            errors = errors + 1;
            $display("FAIL [Test1_NoError_OutputEqualsInput] received=%020h (exp %020h)",
                      received_frame, CLEAN_FRAME);
        end
        else
            $display("PASS [Test1_NoError_OutputEqualsInput] received=%020h matches clean input",
                      received_frame);

        // Also confirm enabling error_enable but staying in MODE_IDEAL still passes through unchanged
        apply_input(CLEAN_FRAME, 1'b1, 1'b1, MODE_IDEAL);
        diff_count = count_diff(received_frame, CLEAN_FRAME);
        if (diff_count !== 0) begin
            errors = errors + 1;
            $display("FAIL [Test1b_ModeIdeal_NoChange] diff_count=%0d (exp 0)", diff_count);
        end
        else
            $display("PASS [Test1b_ModeIdeal_NoChange] diff_count=0 as expected");

        // ---- Test 2: error_enable = 1, mode = SINGLE -> exactly one bit changes, must be bit 17 ----
        apply_input(CLEAN_FRAME, 1'b1, 1'b1, MODE_SINGLE);
        diff_count = count_diff(received_frame, CLEAN_FRAME);
        if (diff_count !== 1) begin
            errors = errors + 1;
            $display("FAIL [Test2_SingleBit_ExactlyOneFlip] diff_count=%0d (exp 1)", diff_count);
        end
        else
            $display("PASS [Test2_SingleBit_ExactlyOneFlip] diff_count=1 as expected");

        if (received_frame[17] !== ~CLEAN_FRAME[17]) begin
            errors = errors + 1;
            $display("FAIL [Test2b_SingleBit_CorrectBitPosition] bit17=%0b (exp %0b)",
                      received_frame[17], ~CLEAN_FRAME[17]);
        end
        else
            $display("PASS [Test2b_SingleBit_CorrectBitPosition] bit 17 flipped correctly");

        // Confirm every other bit is untouched
        if ((received_frame ^ CLEAN_FRAME) !== (80'h1 << 17)) begin
            errors = errors + 1;
            $display("FAIL [Test2c_SingleBit_OnlyBit17Differs] xor=%020h (exp only bit17 set)",
                      received_frame ^ CLEAN_FRAME);
        end
        else
            $display("PASS [Test2c_SingleBit_OnlyBit17Differs] only bit 17 differs");

        // ---- Test 3: mode = BURST -> exactly bits 25,26,27 change ----
        apply_input(CLEAN_FRAME, 1'b1, 1'b1, MODE_BURST);
        diff_count = count_diff(received_frame, CLEAN_FRAME);
        if (diff_count !== 3) begin
            errors = errors + 1;
            $display("FAIL [Test3_Burst_ExactlyThreeFlips] diff_count=%0d (exp 3)", diff_count);
        end
        else
            $display("PASS [Test3_Burst_ExactlyThreeFlips] diff_count=3 as expected");

        if ((received_frame ^ CLEAN_FRAME) !== ((80'h1 << 25) | (80'h1 << 26) | (80'h1 << 27))) begin
            errors = errors + 1;
            $display("FAIL [Test3b_Burst_CorrectBitPositions] xor=%020h (exp bits 25,26,27 set)",
                      received_frame ^ CLEAN_FRAME);
        end
        else
            $display("PASS [Test3b_Burst_CorrectBitPositions] bits 25,26,27 flipped, nothing else");

        // ---- Test 4: encoded_valid = 0 -> output holds, received_valid drops ----
        apply_input(80'hFFFFFFFFFFFFFFFFFFFF, 1'b0, 1'b1, MODE_BURST);
        if (received_valid !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL [Test4_EncodedValidLow] received_valid=%0b (exp 0)", received_valid);
        end
        else
            $display("PASS [Test4_EncodedValidLow] received_valid=0, output held");

        // ---- Test 5: mid-stream reset clears output ----
        rst = 1;
        @(posedge clk); #1;
        if (received_frame !== 80'h0 || received_valid !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL [Test5_MidStreamReset] received_frame=%020h received_valid=%0b",
                      received_frame, received_valid);
        end
        else
            $display("PASS [Test5_MidStreamReset] cleared correctly");
        rst = 0;

        // ---- Summary ----
        if (errors == 0)
            $display("\n=== ALL TESTS PASSED ===\n");
        else
            $display("\n=== %0d TEST(S) FAILED ===\n", errors);

        $finish;
    end

endmodule
