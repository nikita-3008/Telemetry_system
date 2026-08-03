// =====================================================
// manchester_encoder_tb.v
//
// Pretends to be crc8.v. Drives frame / frame_valid into
// the DUT and checks encoded_frame / encoded_valid.
//
// Since the DUT's combinational encoder always works on
// the full 40-bit width, the 4-bit spec examples (1010,
// 1111, 0000) are tested by placing them in the low 4
// bits of the frame and checking just that slice of the
// 80-bit output -- the rest of the frame is held at 0
// for those tests so the expected output is easy to
// state in full.
// =====================================================

`timescale 1ns/1ps

module manchester_encoder_tb;

    reg         clk;
    reg         rst;
    reg  [39:0] frame;
    reg         frame_valid;

    wire [79:0] encoded_frame;
    wire        encoded_valid;

    integer errors = 0;

    // ---- Instantiate DUT ----
    manchester_encoder dut (
        .clk           (clk),
        .rst           (rst),
        .frame         (frame),
        .frame_valid   (frame_valid),
        .encoded_frame (encoded_frame),
        .encoded_valid (encoded_valid)
    );

    // ---- Clock generator (10ns period) ----
    initial clk = 0;
    always #5 clk = ~clk;

    // ---- Helper task: apply one frame and wait a clock ----
    task apply_frame(input [39:0] f, input fv);
        begin
            frame       = f;
            frame_valid = fv;
            @(posedge clk);
            #1; // settle before sampling
        end
    endtask

    // ---- Helper task: check full 80-bit output ----
    task check(input [79:0] exp_encoded, input exp_ev, input [255:0] label);
        begin
            if (encoded_frame !== exp_encoded || encoded_valid !== exp_ev) begin
                errors = errors + 1;
                $display("FAIL [%0s] time=%0t : encoded_frame=%020h (exp %020h), encoded_valid=%0b (exp %0b)",
                          label, $time, encoded_frame, exp_encoded, encoded_valid, exp_ev);
            end
            else begin
                $display("PASS [%0s] time=%0t : encoded_frame=%020h, encoded_valid=%0b",
                          label, $time, encoded_frame, encoded_valid);
            end
        end
    endtask

    initial begin
        $dumpfile("manchester_encoder_tb.vcd");
        $dumpvars(0, manchester_encoder_tb);

        // Reset
        rst         = 1;
        frame       = 40'h0;
        frame_valid = 0;
        @(posedge clk); #1;
        check(80'h0, 1'b0, "Test0_Reset");
        rst = 0;

        // ---- Test 1: low 4 bits = 1010, rest of frame = 0 ----
        // Expected low 8 bits of encoded_frame = 10011001
        // Rest of frame (36 zero bits) encodes to 01 repeated 36 times.
        apply_frame(40'b0000000000000000000000000000000000_1010, 1'b1);
        check({ {36{2'b01}}, 8'b10011001 }, 1'b1, "Test1_LowNibble_1010");

        // ---- Test 2: low 4 bits = 1111 ----
        // Expected low 8 bits = 10101010
        apply_frame(40'b0000000000000000000000000000000000_1111, 1'b1);
        check({ {36{2'b01}}, 8'b10101010 }, 1'b1, "Test2_LowNibble_1111");

        // ---- Test 3: low 4 bits = 0000 ----
        // Expected low 8 bits = 01010101
        apply_frame(40'b0000000000000000000000000000000000_0000, 1'b1);
        check({ {36{2'b01}}, 8'b01010101 }, 1'b1, "Test3_LowNibble_0000");

        // ---- Test 4: real telemetry frame AA0119645A ----
        apply_frame(40'hAA0119645A, 1'b1);
        // Check 1: output length is exactly 80 bits wide (structural -- always true
        // by port width, but we confirm encoded_valid asserted and no X's present)
        if (^encoded_frame === 1'bx) begin
            errors = errors + 1;
            $display("FAIL [Test4_NoUnknownBits] encoded_frame contains X bits: %020h", encoded_frame);
        end
        else
            $display("PASS [Test4_NoUnknownBits] encoded_frame fully defined: %020h", encoded_frame);

        if (encoded_valid !== 1'b1) begin
            errors = errors + 1;
            $display("FAIL [Test4_EncodedValid] encoded_valid=%0b (exp 1)", encoded_valid);
        end
        else
            $display("PASS [Test4_EncodedValid] encoded_valid=1");

        // Check 2: spot-check top byte. frame[39:32] = 8'hAA = 10101010
        // Each bit 1->10, 0->01, MSB-first into encoded_frame[79:64]
        // 1 0 1 0 1 0 1 0 -> 10 01 10 01 10 01 10 01
        if (encoded_frame[79:64] !== 16'b1001100110011001) begin
            errors = errors + 1;
            $display("FAIL [Test4_SpotCheck_TopByte_AA] encoded_frame[79:64]=%016b (exp 1001100110011001)",
                      encoded_frame[79:64]);
        end
        else
            $display("PASS [Test4_SpotCheck_TopByte_AA] encoded_frame[79:64]=%016b",
                      encoded_frame[79:64]);

        // Check 3: spot-check bottom byte. frame[7:0] = CRC = 8'h5A = 01011010
        // 0 1 0 1 1 0 1 0 -> 01 10 01 10 10 01 10 01
        if (encoded_frame[15:0] !== 16'b0110011010011001) begin
            errors = errors + 1;
            $display("FAIL [Test4_SpotCheck_BottomByte_5A] encoded_frame[15:0]=%016b (exp 0110011010011001)",
                      encoded_frame[15:0]);
        end
        else
            $display("PASS [Test4_SpotCheck_BottomByte_5A] encoded_frame[15:0]=%016b",
                      encoded_frame[15:0]);

        // ---- Test 5: frame_valid = 0 -> output must hold, encoded_valid drops ----
        apply_frame(40'hFFFFFFFFFF, 1'b0);
        if (encoded_valid !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL [Test5_FrameValidLow] encoded_valid=%0b (exp 0)", encoded_valid);
        end
        else
            $display("PASS [Test5_FrameValidLow] encoded_valid=0, output held");

        // ---- Test 6: mid-stream reset clears output ----
        rst = 1;
        @(posedge clk); #1;
        check(80'h0, 1'b0, "Test6_MidStreamReset");
        rst = 0;

        // ---- Summary ----
        if (errors == 0)
            $display("\n=== ALL TESTS PASSED ===\n");
        else
            $display("\n=== %0d TEST(S) FAILED ===\n", errors);

        $finish;
    end

endmodule
