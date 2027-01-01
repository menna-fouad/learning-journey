`timescale 1ns/1ps
module skew_network #(
    parameter P = 4,
    parameter DATA_W = 8
) (
    input logic clk,
    input logic rstn,

    input logic signed [DATA_W-1:0] a_in [P],
    input logic signed [DATA_W-1:0] b_in [P],

    input logic input_valid,
    input logic input_first,
    input logic input_last,

    input logic [$clog2(P+1)-1:0] row_active,
    input logic [$clog2(P+1)-1:0] col_active,

    output logic signed [DATA_W-1:0] a_out [P],
    output logic signed [DATA_W-1:0] b_out [P],

    output logic [P-1:0] a_valid_out,
    output logic [P-1:0] a_first_out,
    output logic [P-1:0] a_last_out,

    output logic [P-1:0] b_valid_out,
    output logic [P-1:0] b_first_out,
    output logic [P-1:0] b_last_out
);

    generate
        for (genvar i = 0; i < P; i++) begin : gen_lane
            if (i == 0) begin : gen_bypass
                assign a_out[i] = a_in[i];
                assign b_out[i] = b_in[i];

                assign a_valid_out[i] = input_valid && (i < row_active);
                assign b_valid_out[i] = input_valid && (i < col_active);

                assign a_first_out[i] = input_first;
                assign a_last_out[i]  = input_last;
            end else begin : gen_delay

                logic signed [DATA_W-1:0] a_pipe [i];
                logic signed [DATA_W-1:0] b_pipe [i];

                logic a_valid_pipe [i];
                logic b_valid_pipe [i];

                logic first_pipe [i];
                logic last_pipe [i];

                always_ff @(posedge clk) begin
                    if (!rstn) begin
                        for (int j = 0; j < i; j++) begin
                            a_pipe[j] <= '0;
                            b_pipe[j] <= '0;

                            a_valid_pipe[j] <= 1'b0;
                            b_valid_pipe[j] <= 1'b0;

                            first_pipe[j] <= 1'b0;
                            last_pipe[j]  <= 1'b0;
                        end
                    end else begin
                        for (int j = 0; j < i - 1; j++) begin
                            a_pipe[j] <= a_pipe[j+1];
                            b_pipe[j] <= b_pipe[j+1];

                            a_valid_pipe[j] <= a_valid_pipe[j+1];
                            b_valid_pipe[j] <= b_valid_pipe[j+1];

                            first_pipe[j] <= first_pipe[j+1];
                            last_pipe[j]  <= last_pipe[j+1];
                        end

                        a_pipe[i-1] <= a_in[i];
                        b_pipe[i-1] <= b_in[i];

                        a_valid_pipe[i-1] <= input_valid && (i < row_active);
                        b_valid_pipe[i-1] <= input_valid && (i < col_active);

                        first_pipe[i-1] <= input_first;
                        last_pipe[i-1]  <= input_last;
                    end
                end

                assign a_out[i] = a_pipe[0];
                assign b_out[i] = b_pipe[0];

                assign a_valid_out[i] = a_valid_pipe[0];
                assign b_valid_out[i] = b_valid_pipe[0];

                assign a_first_out[i] = first_pipe[0];
                assign a_last_out[i] = last_pipe[0];
            end
        end
    endgenerate

    assign b_first_out = a_first_out;
    assign b_last_out = a_last_out;
endmodule
