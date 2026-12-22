module skid_buffer # (
    parameter W = 8
) (
    input clk,
    input reset,

    // input/sender side
    input logic in_valid,
    input logic [W-1:0] in_data,
    output logic in_ready,

    // output/receiver side
    input logic out_ready,
    output logic out_valid,
    output logic [W-1:0] out_data
);
    logic [W-1:0] buffer [1:0];
    logic [1:0] valid;

    always_ff @(posedge clk) begin
        if (reset) begin
            valid <= '0;
        end else begin
            if (!valid[0] || out_ready) begin
                valid[0] <= valid[1] || in_valid;
                buffer[0] <= valid[1] ? buffer[1] : in_data;
            end

            if (valid[1] && out_valid && out_ready) begin
                valid[1] <= 1'b0;
            end else if (in_valid && in_ready && valid[0] && !out_ready) begin
                valid[1] <= in_valid;
                buffer[1] <= in_data;
            end
        end
    end

    assign in_ready = !valid[1];
    assign out_valid = valid[0];
    assign out_data = buffer[0];
endmodule
