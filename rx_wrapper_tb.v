// =====================================================
// rx_wrapper_tb.v
//
// Verifies the RX wrapper in isolation.
// Pretends to be channel_model -- drives received_frame
// / received_valid directly.
//
// Pipeline: manchester_decoder -> crc_checker ->
//           packet_parser = 3 stages.
//
// Pre-computed reference frames (Python-verified):
//   temp=25, pressure=100 -> packet AA011964, CRC D9
//     -> frame AA011964D9
//     -> ENC_FRAME_GOOD = 9999555656966965A696
//   Corrupt (bit 25 flipped) = 9999555656966B65A696  -> crc_fail
//   Invalid symbol (top pair forced to 11) = D999555656966965A696 -> decode_error
// =====================================================

`timescale 1ns/1ps

module rx_wrapper_tb;

    reg         clk;
    reg         rst;
    reg  [79:0] received_frame;
    reg         received_valid;

    wire [7:0]  preamble;
    wire [7:0]  device_id;
    wire [7:0]  temperature;
    wire [7:0]  pressure;
    wire        telemetry_valid;
    wire        crc_pass;
    wire        crc_fail;
    wire        decode_error;

    integer errors = 0;

    localparam [79:0] ENC_FRAME_GOOD    = 80'h9999555656966965A696;
    localparam [79:0] ENC_FRAME_CORRUPT = 80'h9999555656966965A697; // bit 0 flipped: CRC byte D9->D8
    localparam [79:0] ENC_FRAME_INVALID = 80'hD999555656966965A696;

    rx_wrapper dut (
        .clk             (clk),
        .rst             (rst),
        .received_frame  (received_frame),
        .received_valid  (received_valid),
        .preamble        (preamble),
        .device_id       (device_id),
        .temperature     (temperature),
        .pressure        (pressure),
        .telemetry_valid (telemetry_valid),
        .crc_pass        (crc_pass),
        .crc_fail        (crc_fail),
        .decode_error    (decode_error)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    task apply_frame(input [79:0] rf, input rv);
        begin
            received_frame = rf;
            received_valid = rv;
            repeat(4) @(posedge clk); // 3 stages + 1 margin
            #1;
        end
    endtask

    initial begin
        $dumpfile("rx_wrapper_tb.vcd");
        $dumpvars(0, rx_wrapper_tb);

        rst            = 1;
        received_frame = 80'h0;
        received_valid = 0;
        @(posedge clk); #1;
        rst = 0;

        // ---- Test 1: valid clean frame ----
        apply_frame(ENC_FRAME_GOOD, 1'b1);

        if (telemetry_valid !== 1'b1 || crc_pass !== 1'b1 || crc_fail !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL [Test1_Status] telemetry_valid=%0b crc_pass=%0b crc_fail=%0b (exp 1,1,0)",
                      telemetry_valid, crc_pass, crc_fail);
        end else
            $display("PASS [Test1_Status] telemetry_valid=1 crc_pass=1 crc_fail=0");

        if (preamble !== 8'hAA || device_id !== 8'h01 || temperature !== 8'd25 || pressure !== 8'd100) begin
            errors = errors + 1;
            $display("FAIL [Test1_Fields] preamble=%02h device_id=%02h temp=%0d pressure=%0d",
                      preamble, device_id, temperature, pressure);
        end else
            $display("PASS [Test1_Fields] preamble=AA device_id=01 temp=25 pressure=100");

        // ---- Test 2: corrupted frame -> crc_fail, fields hold ----
        apply_frame(ENC_FRAME_CORRUPT, 1'b1);

        if (crc_fail !== 1'b1 || telemetry_valid !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL [Test2_CrcFail] crc_fail=%0b telemetry_valid=%0b (exp 1,0)",
                      crc_fail, telemetry_valid);
        end else
            $display("PASS [Test2_CrcFail] crc_fail=1 telemetry_valid=0");

        if (temperature !== 8'd25 || pressure !== 8'd100) begin
            errors = errors + 1;
            $display("FAIL [Test2_FieldsHeld] temp=%0d pressure=%0d (exp 25, 100)", temperature, pressure);
        end else
            $display("PASS [Test2_FieldsHeld] fields held from last good frame");

        // ---- Test 3: invalid Manchester symbol -> decode_error ----
        apply_frame(ENC_FRAME_INVALID, 1'b1);

        if (decode_error !== 1'b1) begin
            errors = errors + 1;
            $display("FAIL [Test3_DecodeError] decode_error=%0b (exp 1)", decode_error);
        end else
            $display("PASS [Test3_DecodeError] decode_error=1 for invalid symbol");

        // ---- Test 4: packet drop -> nothing asserts ----
        apply_frame(ENC_FRAME_GOOD, 1'b0);

        if (telemetry_valid !== 1'b0 || crc_pass !== 1'b0 || crc_fail !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL [Test4_PacketDrop] telemetry_valid=%0b crc_pass=%0b crc_fail=%0b (exp 0,0,0)",
                      telemetry_valid, crc_pass, crc_fail);
        end else
            $display("PASS [Test4_PacketDrop] all outputs deasserted on drop");

        // ---- Test 5: reset clears everything ----
        rst = 1;
        @(posedge clk); #1;
        if (preamble !== 8'h0 || temperature !== 8'h0 || telemetry_valid !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL [Test5_Reset] preamble=%02h temp=%0d telemetry_valid=%0b",
                      preamble, temperature, telemetry_valid);
        end else
            $display("PASS [Test5_Reset] all outputs cleared");
        rst = 0;

        if (errors == 0)
            $display("\n=== ALL TESTS PASSED ===\n");
        else
            $display("\n=== %0d TEST(S) FAILED ===\n", errors);

        $finish;
    end

endmodule