`timescale 1ns/1ps
module skew_network #(
    parameter P = 4,
    parameter DATA_W = 8,
    parameter REVERSE = 0
)(
    input logic clk,
    input logic rstn,

    input logic signed [DATA_W-1:0] data_in [P],
    input logic [P-1:0] valid_in,

    output logic signed [DATA_W-1:0] data_out [P],
    output logic [P-1:0] valid_out
);
    generate
        for (genvar i = 0; i < P; i++) begin : gen_lane
            localparam DELAY = REVERSE ? P-1-i : i;

            if (DELAY == 0) begin : gen_bypass
                assign data_out[i] = data_in[i];
                assign valid_out[i] = valid_in[i];
            end else begin : gen_delay
                logic signed [DATA_W-1:0] data_pipe [DELAY];
                logic valid_pipe [DELAY];

                always_ff @(posedge clk) begin
                    if (!rstn) begin
                        for (int j = 0; j < DELAY; j++) begin
                            data_pipe[j] <= '0;
                            valid_pipe[j] <= 1'b0;
                        end
                    end else begin
                        for (int j = 0; j < DELAY - 1; j++) begin
                            data_pipe[j] <= data_pipe[j+1];
                            valid_pipe[j] <= valid_pipe[j+1];
                        end

                        data_pipe[DELAY-1] <= data_in[i];
                        valid_pipe[DELAY-1] <= valid_in[i];
                    end
                end

                assign data_out[i] = data_pipe[0];
                assign valid_out[i] = valid_pipe[0];
            end
        end
    endgenerate
endmodule
