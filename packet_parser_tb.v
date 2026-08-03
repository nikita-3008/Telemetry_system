// =====================================================
// packet_parser_tb.v
//
// Pretends to be crc_checker.v. Drives packet /
// packet_valid / crc_pass into the DUT and checks the
// extracted telemetry fields and telemetry_valid.
// =====================================================

`timescale 1ns/1ps

module packet_parser_tb;

    reg        clk;
    reg        rst;
    reg        packet_valid;
    reg        crc_pass;
    reg [31:0] packet;

    wire [7:0] preamble;
    wire [7:0] device_id;
    wire [7:0] temperature;
    wire [7:0] pressure;
    wire       telemetry_valid;

    integer errors = 0;

    localparam [31:0] TEST_PACKET   = 32'hAA011964; // preamble=AA, devid=01, temp=25(0x19), pressure=100(0x64)
    localparam [31:0] TEST_PACKET_2 = 32'hAA012378; // temp=35(0x23), pressure=120(0x78)

    // ---- Instantiate DUT ----
    packet_parser dut (
        .clk             (clk),
        .rst             (rst),
        .packet_valid    (packet_valid),
        .crc_pass        (crc_pass),
        .packet          (packet),
        .preamble        (preamble),
        .device_id       (device_id),
        .temperature     (temperature),
        .pressure        (pressure),
        .telemetry_valid (telemetry_valid)
    );

    // ---- Clock generator (10ns period) ----
    initial clk = 0;
    always #5 clk = ~clk;

    // ---- Helper task: apply one input and wait a clock ----
    task apply(input [31:0] p, input pv, input cp);
        begin
            packet       = p;
            packet_valid = pv;
            crc_pass     = cp;
            @(posedge clk);
            #1;
        end
    endtask

    // ---- Helper task: check all outputs at once ----
    task check(input [7:0] exp_pre, input [7:0] exp_dev, input [7:0] exp_temp,
               input [7:0] exp_press, input exp_tv, input [255:0] label);
        begin
            if (preamble !== exp_pre || device_id !== exp_dev || temperature !== exp_temp ||
                pressure !== exp_press || telemetry_valid !== exp_tv) begin
                errors = errors + 1;
                $display("FAIL [%0s] time=%0t : preamble=%02h(exp %02h) device_id=%02h(exp %02h) temp=%0d(exp %0d) pressure=%0d(exp %0d) telemetry_valid=%0b(exp %0b)",
                          label, $time, preamble, exp_pre, device_id, exp_dev, temperature, exp_temp,
                          pressure, exp_press, telemetry_valid, exp_tv);
            end
            else begin
                $display("PASS [%0s] time=%0t : preamble=%02h device_id=%02h temp=%0d pressure=%0d telemetry_valid=%0b",
                          label, $time, preamble, device_id, temperature, pressure, telemetry_valid);
            end
        end
    endtask

    initial begin
        $dumpfile("packet_parser_tb.vcd");
        $dumpvars(0, packet_parser_tb);

        // ---- Reset ----
        rst          = 1;
        packet       = 32'h0;
        packet_valid = 0;
        crc_pass     = 0;
        @(posedge clk); #1;
        check(8'h00, 8'h00, 8'h00, 8'h00, 1'b0, "Test0_Reset");
        rst = 0;

        // =====================================================
        // Test 1: Valid packet, CRC pass -> fields extracted correctly
        // =====================================================
        apply(TEST_PACKET, 1'b1, 1'b1);
        check(8'hAA, 8'h01, 8'd25, 8'd100, 1'b1, "Test1_ValidPacket_FieldsExtracted");

        // =====================================================
        // Test 2: CRC failure -> telemetry_valid=0, fields HOLD
        // previous (Test 1's) values
        // =====================================================
        apply(32'hFFFFFFFF, 1'b1, 1'b0); // garbage packet data, crc_pass=0
        check(8'hAA, 8'h01, 8'd25, 8'd100, 1'b0, "Test2_CrcFail_FieldsHoldPrevious");

        // =====================================================
        // Test 3: no packet at all (packet_valid=0) -> same hold behavior
        // =====================================================
        apply(32'h12345678, 1'b0, 1'b0);
        check(8'hAA, 8'h01, 8'd25, 8'd100, 1'b0, "Test3_NoPacket_FieldsHoldPrevious");

        // =====================================================
        // Test 4: new valid packet arrives -> fields update to new values
        // =====================================================
        apply(TEST_PACKET_2, 1'b1, 1'b1);
        check(8'hAA, 8'h01, 8'd35, 8'd120, 1'b1, "Test4_NewValidPacket_FieldsUpdate");

        // =====================================================
        // Test 5: CRC fail right after a good packet -> holds the
        // NEW values from Test 4, not the original Test 1 values
        // =====================================================
        apply(32'hDEADBEEF, 1'b1, 1'b0);
        check(8'hAA, 8'h01, 8'd35, 8'd120, 1'b0, "Test5_CrcFail_HoldsMostRecentGoodValues");

        // =====================================================
        // Test 6: mid-stream reset clears everything
        // =====================================================
        rst = 1;
        @(posedge clk); #1;
        check(8'h00, 8'h00, 8'h00, 8'h00, 1'b0, "Test6_MidStreamReset");
        rst = 0;

        // ---- Summary ----
        if (errors == 0)
            $display("\n=== ALL TESTS PASSED ===\n");
        else
            $display("\n=== %0d TEST(S) FAILED ===\n", errors);

        $finish;
    end

endmodule
