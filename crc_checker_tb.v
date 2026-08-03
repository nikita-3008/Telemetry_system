// =====================================================
// crc_checker_tb.v
//
// Pretends to be manchester_decoder.v only.
// Drives decoded_frame[39:0] and decoded_valid directly
// into the DUT -- no other modules instantiated.
// =====================================================

`timescale 1ns/1ps

module crc_checker_tb;

    reg         clk;
    reg         rst;
    reg  [39:0] decoded_frame;
    reg         decoded_valid;

    wire [31:0] packet;
    wire        crc_pass;
    wire        crc_fail;
    wire        packet_valid;

    integer errors = 0;

    // Pre-computed values (verified against Python reference earlier):
    //   CRC of AA011964 = D9  -> valid frame = AA011964D9
    //   CRC of AA011A64 = E6  -> different temperature
    //   CRC of AA011969 = FA  -> different pressure
    localparam [39:0] VALID_FRAME_1  = 40'hAA011964D9; // packet AA011964, CRC D9
    localparam [39:0] VALID_FRAME_2  = 40'hAA011A64E6; // packet AA011A64, CRC E6
    localparam [39:0] CORRUPT_FRAME  = 40'hAA0119645A; // packet AA011964, WRONG CRC 5A (should be D9)

    // ---- Instantiate DUT only ----
    crc_checker dut (
        .clk          (clk),
        .rst          (rst),
        .decoded_frame(decoded_frame),
        .decoded_valid(decoded_valid),
        .packet       (packet),
        .crc_pass     (crc_pass),
        .crc_fail     (crc_fail),
        .packet_valid (packet_valid)
    );

    // ---- Clock generator (10ns period) ----
    initial clk = 0;
    always #5 clk = ~clk;

    // ---- Helper task: apply one decoded_frame and wait a clock ----
    task apply(input [39:0] df, input dv);
        begin
            decoded_frame = df;
            decoded_valid = dv;
            @(posedge clk);
            #1;
        end
    endtask

    // ---- Helper task: check outputs ----
    task check(input exp_pass, input exp_fail, input exp_pv, input [255:0] label);
        begin
            if (crc_pass !== exp_pass || crc_fail !== exp_fail || packet_valid !== exp_pv) begin
                errors = errors + 1;
                $display("FAIL [%0s] time=%0t : crc_pass=%0b(exp %0b) crc_fail=%0b(exp %0b) packet_valid=%0b(exp %0b)",
                          label, $time, crc_pass, exp_pass, crc_fail, exp_fail, packet_valid, exp_pv);
            end
            else begin
                $display("PASS [%0s] time=%0t : crc_pass=%0b crc_fail=%0b packet_valid=%0b",
                          label, $time, crc_pass, crc_fail, packet_valid);
            end
        end
    endtask

    initial begin
        $dumpfile("crc_checker_tb.vcd");
        $dumpvars(0, crc_checker_tb);

        // ---- Reset ----
        rst           = 1;
        decoded_frame = 40'h0;
        decoded_valid = 0;
        @(posedge clk); #1;
        check(1'b0, 1'b0, 1'b0, "Test0_Reset");
        rst = 0;

        // =====================================================
        // Test 1: Valid frame, correct CRC -> crc_pass = 1
        // =====================================================
        apply(VALID_FRAME_1, 1'b1);
        $display("INFO [Test1] packet=%08h crc_pass=%0b crc_fail=%0b", packet, crc_pass, crc_fail);
        check(1'b1, 1'b0, 1'b1, "Test1_CorrectCRC_CrcPass");

        if (packet !== 32'hAA011964) begin
            errors = errors + 1;
            $display("FAIL [Test1b_PacketExtracted] packet=%08h (exp AA011964)", packet);
        end
        else
            $display("PASS [Test1b_PacketExtracted] packet=%08h correct", packet);

        // =====================================================
        // Test 2: Frame with wrong CRC byte -> crc_fail = 1
        // (packet AA011964 but CRC byte is 5A, should be D9)
        // =====================================================
        apply(CORRUPT_FRAME, 1'b1);
        $display("INFO [Test2] packet=%08h crc_pass=%0b crc_fail=%0b", packet, crc_pass, crc_fail);
        check(1'b0, 1'b1, 1'b1, "Test2_WrongCRC_CrcFail");

        // =====================================================
        // Test 3: decoded_valid = 0 (packet drop) ->
        //         packet_valid=0, neither crc_pass nor crc_fail
        // =====================================================
        apply(VALID_FRAME_1, 1'b0);
        check(1'b0, 1'b0, 1'b0, "Test3_PacketDrop_NoVerdict");

        // =====================================================
        // Test 4: second valid frame with different data ->
        //         confirms parser updates correctly
        // =====================================================
        apply(VALID_FRAME_2, 1'b1);
        $display("INFO [Test4] packet=%08h crc_pass=%0b crc_fail=%0b", packet, crc_pass, crc_fail);
        check(1'b1, 1'b0, 1'b1, "Test4_SecondValidFrame_CrcPass");

        if (packet !== 32'hAA011A64) begin
            errors = errors + 1;
            $display("FAIL [Test4b_PacketExtracted] packet=%08h (exp AA011A64)", packet);
        end
        else
            $display("PASS [Test4b_PacketExtracted] packet=%08h correct", packet);

        // =====================================================
        // Test 5: mid-stream reset clears all outputs
        // =====================================================
        rst = 1;
        @(posedge clk); #1;
        check(1'b0, 1'b0, 1'b0, "Test5_MidStreamReset");
        rst = 0;

        // ---- Summary ----
        if (errors == 0)
            $display("\n=== ALL TESTS PASSED ===\n");
        else
            $display("\n=== %0d TEST(S) FAILED ===\n", errors);

        $finish;
    end

endmodule
