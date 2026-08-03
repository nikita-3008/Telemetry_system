// =====================================================
// sensor_interface_tb.v
//
// Pretends to be the external sensors. Drives temp_in /
// pressure_in / valid into the DUT and checks that
// temperature / pressure / data_valid respond correctly.
// =====================================================

`timescale 1ns/1ps

module sensor_interface_tb;

    // ---- DUT signals ----
    reg        clk;
    reg        rst;
    reg  [7:0] temp_in;
    reg  [7:0] pressure_in;
    reg        valid;

    wire [7:0] temperature;
    wire [7:0] pressure;
    wire       data_valid;

    integer errors = 0;

    // ---- Instantiate DUT ----
    sensor_interface dut (
        .clk         (clk),
        .rst         (rst),
        .temp_in     (temp_in),
        .pressure_in (pressure_in),
        .valid       (valid),
        .temperature (temperature),
        .pressure    (pressure),
        .data_valid  (data_valid)
    );

    // ---- Step 1: clock generator (10ns period) ----
    initial clk = 0;
    always #5 clk = ~clk;

    // ---- Helper task: apply one reading and wait a clock ----
    task apply_reading(input [7:0] t, input [7:0] p, input v);
        begin
            temp_in     = t;
            pressure_in = p;
            valid       = v;
            @(posedge clk);
            #1; // small delta so we sample settled outputs, not the edge itself
        end
    endtask

    // ---- Helper task: check outputs against expected values ----
    task check(input [7:0] exp_temp, input [7:0] exp_press, input exp_dv, input [255:0] label);
        begin
            if (temperature !== exp_temp || pressure !== exp_press || data_valid !== exp_dv) begin
                errors = errors + 1;
                $display("FAIL [%0s] time=%0t : temperature=%0d (exp %0d), pressure=%0d (exp %0d), data_valid=%0b (exp %0b)",
                          label, $time, temperature, exp_temp, pressure, exp_press, data_valid, exp_dv);
            end
            else begin
                $display("PASS [%0s] time=%0t : temperature=%0d, pressure=%0d, data_valid=%0b",
                          label, $time, temperature, pressure, data_valid);
            end
        end
    endtask

    // ---- Main stimulus ----
    initial begin
        $dumpfile("sensor_interface_tb.vcd");
        $dumpvars(0, sensor_interface_tb);

        // Step 2: reset the system
        rst         = 1;
        temp_in     = 0;
        pressure_in = 0;
        valid       = 0;

        @(posedge clk); #1;
        check(8'd0, 8'd0, 1'b0, "Test1_Reset");

        // Step 3: remove reset
        rst = 0;

        // Step 4: first sensor reading
        apply_reading(8'd25, 8'd100, 1'b1);
        check(8'd25, 8'd100, 1'b1, "Test2_SingleMeasurement");

        // data_valid should drop next cycle since valid stays... 
        // (we'll set valid=1 again immediately for the multi-reading test)

        // Step 5/6: subsequent readings
        apply_reading(8'd27, 8'd102, 1'b1);
        check(8'd27, 8'd102, 1'b1, "Test3_Reading2");

        apply_reading(8'd31, 8'd108, 1'b1);
        check(8'd31, 8'd108, 1'b1, "Test3_Reading3");

        // Test 4: valid = 0 -> outputs must hold, data_valid must drop
        apply_reading(8'd40, 8'd120, 1'b0);
        check(8'd31, 8'd108, 1'b0, "Test4_ValidLow_HoldsPrevious");

        // Extra: confirm a later valid reading still works after a hold
        apply_reading(8'd50, 8'd130, 1'b1);
        check(8'd50, 8'd130, 1'b1, "Test5_ResumeAfterHold");

        // Extra: mid-stream reset should clear everything again
        rst = 1;
        @(posedge clk); #1;
        check(8'd0, 8'd0, 1'b0, "Test6_MidStreamReset");
        rst = 0;

        // ---- Summary ----
        if (errors == 0)
            $display("\n=== ALL TESTS PASSED ===\n");
        else
            $display("\n=== %0d TEST(S) FAILED ===\n", errors);

        $finish;
    end

endmodule