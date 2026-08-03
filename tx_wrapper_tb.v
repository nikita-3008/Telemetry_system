// =====================================================
// tx_wrapper_tb.v
//
// Verifies the TX wrapper in isolation.
// Pretends to be sensor hardware -- drives temp_in /
// pressure_in / sensor_valid and checks the 80-bit
// Manchester-encoded output.
//
// Pipeline: sensor_interface -> packet_formatter ->
//           crc8 -> manchester_encoder = 4 stages.
// encoded_valid goes high on cycle 5 after reset.
// encoded_valid drops 4 cycles after sensor_valid falls.
//
// Pre-computed reference values (Python-verified):
//   temp=25, pressure=100 -> packet AA011964, CRC D9
//     -> frame AA011964D9
//     -> encoded 9999555656966965A696
//   temp=35, pressure=110 -> packet AA01236E, CRC 94
//     -> frame AA01236E94
//     -> encoded 99995556595A69A99665
// =====================================================

`timescale 1ns/1ps

module tx_wrapper_tb;

    reg        clk;
    reg        rst;
    reg [7:0]  temp_in;
    reg [7:0]  pressure_in;
    reg        sensor_valid;

    wire [79:0] encoded_frame;
    wire        encoded_valid;

    integer errors = 0;

    tx_wrapper dut (
        .clk           (clk),
        .rst           (rst),
        .temp_in       (temp_in),
        .pressure_in   (pressure_in),
        .sensor_valid  (sensor_valid),
        .encoded_frame (encoded_frame),
        .encoded_valid (encoded_valid)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    // Apply sensor reading, wait enough cycles for all 4 pipeline
    // stages to fill, then sample.
    task send_sensor(input [7:0] t, input [7:0] p);
        begin
            temp_in      = t;
            pressure_in  = p;
            sensor_valid = 1'b1;
            repeat(5) @(posedge clk); // 4 stages + 1 margin
            #1;
        end
    endtask

    initial begin
        $dumpfile("tx_wrapper_tb.vcd");
        $dumpvars(0, tx_wrapper_tb);

        rst          = 1;
        temp_in      = 0;
        pressure_in  = 0;
        sensor_valid = 0;
        @(posedge clk); #1;
        rst = 0;

        // ---- Test 1: temp=25, pressure=100 -> known encoded frame ----
        send_sensor(8'd25, 8'd100);

        if (encoded_valid !== 1'b1) begin
            errors = errors + 1;
            $display("FAIL [Test1_EncodedValid] encoded_valid=%0b (exp 1)", encoded_valid);
        end else
            $display("PASS [Test1_EncodedValid] encoded_valid=1");

        if (encoded_frame !== 80'h9999555656966965A696) begin
            errors = errors + 1;
            $display("FAIL [Test1_EncodedFrame] got=%020h (exp 9999555656966965A696)", encoded_frame);
        end else
            $display("PASS [Test1_EncodedFrame] encoded_frame=%020h correct", encoded_frame);

        // ---- Test 2: temp=35, pressure=110 -> different encoded frame ----
        send_sensor(8'd35, 8'd110);

        if (encoded_valid !== 1'b1) begin
            errors = errors + 1;
            $display("FAIL [Test2_EncodedValid] encoded_valid=%0b (exp 1)", encoded_valid);
        end else
            $display("PASS [Test2_EncodedValid] encoded_valid=1");

        if (encoded_frame !== 80'h99995556595A69A99665) begin
            errors = errors + 1;
            $display("FAIL [Test2_EncodedFrame] got=%020h (exp 99995556595A69A99665)", encoded_frame);
        end else
            $display("PASS [Test2_EncodedFrame] encoded_frame=%020h correct", encoded_frame);

        // ---- Test 3: sensor_valid=0 -> encoded_valid drops after 4 cycles ----
        sensor_valid = 1'b0;
        repeat(5) @(posedge clk); #1; // wait for the deassert to ripple through

        if (encoded_valid !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL [Test3_SensorValidLow] encoded_valid=%0b (exp 0)", encoded_valid);
        end else
            $display("PASS [Test3_SensorValidLow] encoded_valid=0 after sensor_valid deasserted");

        // ---- Test 4: mid-stream reset clears pipeline ----
        sensor_valid = 1'b1;
        temp_in      = 8'd99;
        pressure_in  = 8'd200;
        repeat(2) @(posedge clk);
        rst = 1;
        @(posedge clk); #1;
        if (encoded_frame !== 80'h0 || encoded_valid !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL [Test4_Reset] encoded_frame=%020h encoded_valid=%0b", encoded_frame, encoded_valid);
        end else
            $display("PASS [Test4_Reset] pipeline cleared on reset");
        rst = 0;

        if (errors == 0)
            $display("\n=== ALL TESTS PASSED ===\n");
        else
            $display("\n=== %0d TEST(S) FAILED ===\n", errors);

        $finish;
    end

endmodule