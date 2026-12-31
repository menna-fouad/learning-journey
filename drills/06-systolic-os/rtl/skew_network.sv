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

                assign a_valid_out[i] = input_valid;
                assign a_first_out[i] = input_first;
                assign a_last_out[i] = input_last;
            end else begin : gen_delay
                logic signed [DATA_W-1:0] a_pipe [i];
                logic signed [DATA_W-1:0] b_pipe [i];

                always_ff @(posedge clk) begin
                    if (!rstn) begin
                        for (int j = 0; j < i; j++) begin
                            a_pipe[j] <= '0;
                            b_pipe[j] <= '0;
                        end

                        a_valid_out[i] <= 1'b0;
                        a_first_out[i] <= 1'b0;
                        a_last_out[i] <= 1'b0;

                    end else begin
                        for (int j = 0; j < i - 1; j++) begin
                            a_pipe[j] <= a_pipe[j+1];
                            b_pipe[j] <= b_pipe[j+1];
                        end

                        a_pipe[i-1] <= a_in[i];
                        b_pipe[i-1] <= b_in[i];

                        a_valid_out[i] <= a_valid_out[i-1];
                        a_first_out[i] <= a_first_out[i-1];
                        a_last_out[i] <= a_last_out[i-1];
                    end
                end

                assign a_out[i] = a_pipe[0];
                assign b_out[i] = b_pipe[0];
            end
        end
    endgenerate

    assign b_valid_out = a_valid_out;
    assign b_first_out = a_first_out;
    assign b_last_out = a_last_out;
endmodule
