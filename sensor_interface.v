// =====================================================
// sensor_interface.v
//
// Bridge between "raw sensor inputs" and the rest of the
// telemetry pipeline. Captures temp_in / pressure_in on
// the clock edge whenever valid=1, and asserts data_valid
// for one cycle to flag that fresh data is available.
// =====================================================

module sensor_interface (
    input  wire       clk,
    input  wire       rst,         // synchronous, active-high
    input  wire [7:0] temp_in,
    input  wire [7:0] pressure_in,
    input  wire       valid,

    output reg  [7:0] temperature,
    output reg  [7:0] pressure,
    output reg        data_valid
);

    always @(posedge clk) begin
        if (rst) begin
            temperature <= 8'd0;
            pressure    <= 8'd0;
            data_valid  <= 1'b0;
        end
        else if (valid) begin
            temperature <= temp_in;
            pressure    <= pressure_in;
            data_valid  <= 1'b1;
        end
        else begin
            // valid = 0: hold previous values, no new data
            temperature <= temperature;
            pressure    <= pressure;
            data_valid  <= 1'b0;
        end
    end

endmodule