`timescale 1ns/1ps
module psum_buffer #(
    parameter P = 4,
    parameter ACC_W = 32,
    parameter IDX_DEPTH = (P > 1) ? $clog2(P) : 1
) (
    input logic clk,
    input logic rstn,

    input logic en,
    input logic first,
    input logic [IDX_DEPTH-1:0] row_idx,
    input logic signed [ACC_W-1:0] data_in [P],
    
    output logic signed [ACC_W-1:0] c_out [P][P]
);
    always_ff @(posedge clk) begin
        if (!rstn) begin
            for (int i = 0; i < P; ++i) begin
                for (int j = 0; j < P; ++j) begin
                    c_out[i][j] <= '0;
                end
            end
        end else if (en) begin
            for (int j = 0; j < P; ++j) begin
                if (first)
                    c_out[row_idx][j] <= data_in[j];
                else
                    c_out[row_idx][j] <= c_out[row_idx][j] + data_in[j];
            end
        end
    end
endmodule
