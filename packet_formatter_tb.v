// =====================================================
// packet_formatter_tb.v
//
// Pretends to be sensor_interface.v. Drives temperature /
// pressure / data_valid into the DUT and checks that
// packet / packet_valid come out correctly formatted.
// =====================================================

`timescale 1ns/1ps

module packet_formatter_tb;

    // ---- DUT signals (same names/widths as sensor_interface outputs) ----
    reg        clk;
    reg        rst;
    reg  [7:0] temperature;
    reg  [7:0] pressure;
    reg        data_valid;

    wire [31:0] packet;
    wire        packet_valid;

    integer errors = 0;

    // ---- Instantiate DUT ----
    packet_formatter dut (
        .clk          (clk),
        .rst          (rst),
        .temperature  (temperature),
        .pressure     (pressure),
        .data_valid   (data_valid),
        .packet       (packet),
        .packet_valid (packet_valid)
    );

    // ---- Clock generator (10ns period) ----
    initial clk = 0;
    always #5 clk = ~clk;

    // ---- Helper task: apply one "sensor_interface output" and wait a clock ----
    task apply_reading(input [7:0] t, input [7:0] p, input dv);
        begin
            temperature = t;
            pressure    = p;
            data_valid  = dv;
            @(posedge clk);
            #1; // settle before sampling
        end
    endtask

    // ---- Helper task: check outputs against expected values ----
    task check(input [31:0] exp_packet, input exp_pv, input [255:0] label);
        begin
            if (packet !== exp_packet || packet_valid !== exp_pv) begin
                errors = errors + 1;
                $display("FAIL [%0s] time=%0t : packet=%08h (exp %08h), packet_valid=%0b (exp %0b)",
                          label, $time, packet, exp_packet, packet_valid, exp_pv);
            end
            else begin
                $display("PASS [%0s] time=%0t : packet=%08h, packet_valid=%0b",
                          label, $time, packet, packet_valid);
            end
        end
    endtask

    // ---- Main stimulus ----
    initial begin
        $dumpfile("packet_formatter_tb.vcd");
        $dumpvars(0, packet_formatter_tb);

        // Reset
        rst         = 1;
        temperature = 0;
        pressure    = 0;
        data_valid  = 0;

        @(posedge clk); #1;
        check(32'h00000000, 1'b0, "Test0_Reset");

        rst = 0;

        // Test 1: temperature=25 (0x19), pressure=100 (0x64), data_valid=1
        // Expected packet: AA 01 19 64
        apply_reading(8'd25, 8'd100, 1'b1);
        check(32'hAA011964, 1'b1, "Test1_Packet_AA011964");

        // Test 2: temperature=35 (0x23), pressure=110 (0x6E), data_valid=1
        // Expected packet: AA 01 23 6E
        apply_reading(8'd35, 8'd110, 1'b1);
        check(32'hAA01236E, 1'b1, "Test2_Packet_AA01236E");

        // Test 3: data_valid=0 -> packet must hold previous value, packet_valid drops
        apply_reading(8'd99, 8'd200, 1'b0);
        check(32'hAA01236E, 1'b0, "Test3_DataValidLow_HoldsPacket");

        // Extra: confirm formatter resumes correctly after a hold
        apply_reading(8'd40, 8'd120, 1'b1);
        // 40 = 0x28, 120 = 0x78
        check(32'hAA0128_78, 1'b1, "Test4_ResumeAfterHold");

        // Extra: mid-stream reset should clear packet again
        rst = 1;
        @(posedge clk); #1;
        check(32'h00000000, 1'b0, "Test5_MidStreamReset");
        rst = 0;

        // ---- Summary ----
        if (errors == 0)
            $display("\n=== ALL TESTS PASSED ===\n");
        else
            $display("\n=== %0d TEST(S) FAILED ===\n", errors);

        $finish;
    end

endmodule
