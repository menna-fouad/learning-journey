module skid_buffer_bypadd # (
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
    logic [W-1:0] slot_data;
    logic slot_valid;

    always_ff @(posedge clk) begin
        if (reset) begin
            slot_valid <= 1'b0;
        end else if (in_valid && in_ready && !out_ready) begin
            slot_data  <= in_data;
            slot_valid <= 1'b1;
        end else if (out_ready) begin
            slot_valid <= 1'b0;
        end
    end

    assign in_ready = !slot_valid;
    assign out_valid = in_valid || slot_valid;
    assign out_data = slot_valid ? slot_data : in_data;
endmodule
