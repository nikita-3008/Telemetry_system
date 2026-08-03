// =====================================================
// crc8_tb.v
//
// Pretends to be packet_formatter.v. Drives packet /
// packet_valid into the DUT and checks that frame /
// frame_valid come out correctly, and that the CRC
// behaves consistently (same packet -> same CRC,
// different packet -> different CRC).
// =====================================================

`timescale 1ns/1ps

module crc8_tb;

    reg         clk;
    reg         rst;
    reg  [31:0] packet;
    reg         packet_valid;

    wire [39:0] frame;
    wire        frame_valid;

    integer errors = 0;

    // Storage for CRC values observed, to compare across tests
    reg [7:0] crc_AA011964_run1;
    reg [7:0] crc_AA011964_run2;
    reg [7:0] crc_AA011A64;
    reg [7:0] crc_AA011969; // pressure 100->105 (0x64 -> 0x69)

    // ---- Instantiate DUT ----
    crc8 dut (
        .clk          (clk),
        .rst          (rst),
        .packet       (packet),
        .packet_valid (packet_valid),
        .frame        (frame),
        .frame_valid  (frame_valid)
    );

    // ---- Clock generator (10ns period) ----
    initial clk = 0;
    always #5 clk = ~clk;

    // ---- Helper task: apply one packet and wait a clock ----
    task apply_packet(input [31:0] p, input pv);
        begin
            packet       = p;
            packet_valid = pv;
            @(posedge clk);
            #1; // settle before sampling
        end
    endtask

    // ---- Helper task: check frame/frame_valid against expected ----
    task check(input [39:0] exp_frame, input exp_fv, input [255:0] label);
        begin
            if (frame !== exp_frame || frame_valid !== exp_fv) begin
                errors = errors + 1;
                $display("FAIL [%0s] time=%0t : frame=%010h (exp %010h), frame_valid=%0b (exp %0b)",
                          label, $time, frame, exp_frame, frame_valid, exp_fv);
            end
            else begin
                $display("PASS [%0s] time=%0t : frame=%010h, frame_valid=%0b",
                          label, $time, frame, frame_valid);
            end
        end
    endtask

    initial begin
        $dumpfile("crc8_tb.vcd");
        $dumpvars(0, crc8_tb);

        // Reset
        rst          = 1;
        packet       = 32'h0;
        packet_valid = 0;
        @(posedge clk); #1;
        check(40'h0000000000, 1'b0, "Test0_Reset");
        rst = 0;

        // ---- Test 1: packet = AA011964, run 1 ----
        apply_packet(32'hAA011964, 1'b1);
        crc_AA011964_run1 = frame[7:0];
        $display("INFO: CRC for AA011964 (run1) = %02h -> frame = %010h", crc_AA011964_run1, frame);
        if (frame[39:8] !== 32'hAA011964) begin
            errors = errors + 1;
            $display("FAIL [Test1_PacketBitsPreserved] frame[39:8]=%08h (exp AA011964)", frame[39:8]);
        end
        else
            $display("PASS [Test1_PacketBitsPreserved] frame[39:8]=%08h", frame[39:8]);

        // ---- Test 1b: same packet again -> CRC must match run1 ----
        // (re-apply via reset-free second pass; valid stays 1 so it recomputes)
        apply_packet(32'hAA011964, 1'b1);
        crc_AA011964_run2 = frame[7:0];
        if (crc_AA011964_run2 !== crc_AA011964_run1) begin
            errors = errors + 1;
            $display("FAIL [Test1b_SamePacketSameCRC] run1=%02h run2=%02h (should match)",
                      crc_AA011964_run1, crc_AA011964_run2);
        end
        else
            $display("PASS [Test1b_SamePacketSameCRC] CRC consistent at %02h", crc_AA011964_run2);

        // ---- Test 2: change temperature 25(0x19) -> 26(0x1A) ----
        // Packet: AA011A64
        apply_packet(32'hAA011A64, 1'b1);
        crc_AA011A64 = frame[7:0];
        $display("INFO: CRC for AA011A64 = %02h -> frame = %010h", crc_AA011A64, frame);
        if (crc_AA011A64 === crc_AA011964_run1) begin
            errors = errors + 1;
            $display("FAIL [Test2_DifferentTempDifferentCRC] CRC unchanged at %02h", crc_AA011A64);
        end
        else
            $display("PASS [Test2_DifferentTempDifferentCRC] CRC changed to %02h (was %02h)",
                      crc_AA011A64, crc_AA011964_run1);

        // ---- Test 3: change pressure 100(0x64) -> 105(0x69), temp back to 25 ----
        // Packet: AA011969
        apply_packet(32'hAA011969, 1'b1);
        crc_AA011969 = frame[7:0];
        $display("INFO: CRC for AA011969 = %02h -> frame = %010h", crc_AA011969, frame);
        if (crc_AA011969 === crc_AA011964_run1) begin
            errors = errors + 1;
            $display("FAIL [Test3_DifferentPressureDifferentCRC] CRC unchanged at %02h", crc_AA011969);
        end
        else
            $display("PASS [Test3_DifferentPressureDifferentCRC] CRC changed to %02h (was %02h)",
                      crc_AA011969, crc_AA011964_run1);

        // ---- Test 4: packet_valid = 0 -> frame must hold, frame_valid drops ----
        apply_packet(32'hFFFFFFFF, 1'b0);
        check({32'hAA011969, crc_AA011969}, 1'b0, "Test4_PacketValidLow_HoldsFrame");

        // ---- Test 5: mid-stream reset clears frame ----
        rst = 1;
        @(posedge clk); #1;
        check(40'h0000000000, 1'b0, "Test5_MidStreamReset");
        rst = 0;

        // ---- Summary ----
        if (errors == 0)
            $display("\n=== ALL TESTS PASSED ===\n");
        else
            $display("\n=== %0d TEST(S) FAILED ===\n", errors);

        $finish;
    end

endmodule
