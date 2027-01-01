`timescale 1ns/1ps
module systolic_ws_pe #(
    parameter DATA_W = 8,
    parameter ACC_W = 32
) (
    input logic clk,
    input logic rstn,

    input logic weight_load,
    input logic signed [DATA_W-1:0] weight_in,

    input logic a_valid_in,
    input logic signed [DATA_W-1:0] a_in,

    output logic a_valid_out,
    output logic signed [DATA_W-1:0] a_out,

    input logic psum_valid_in,
    input logic signed [ACC_W-1:0] psum_in,

    output logic psum_valid_out,
    output logic signed [ACC_W-1:0] psum_out
);
    logic [47:0] P;

    DSP48E1 #(
        // Datapath pipeline registers
        .AREG(1),
        .BREG(1),
        .MREG(1),
        .PREG(1),

        // Cascade registers
        .ACASCREG(1),
        .BCASCREG(1),

        // Unused datapath registers
        .CREG(0),
        .DREG(0),
        .ADREG(0),

        // Control pipeline registers
        .OPMODEREG(0),
        .CARRYINSELREG(0),
        .ALUMODEREG(0),
        .INMODEREG(0),
        .CARRYINREG(0),

        // Input selection
        .A_INPUT("DIRECT"),
        .B_INPUT("DIRECT"),

        // Arithmetic configuration
        .USE_MULT("MULTIPLY"),
        .USE_SIMD("ONE48"),
        .USE_DPORT("FALSE"),
        .USE_PATTERN_DETECT("NO_PATDET")
    ) dsp_inst (
        .A({{(30-DATA_W){a_in[DATA_W-1]}}, a_in}),
        .ACIN(30'b0),
        .ALUMODE(4'b0),
        .B({{(18-DATA_W){weight_in[DATA_W-1]}}, weight_in}),
        .BCIN(18'b0),
        .C({{(48-ACC_W){psum_in[ACC_W-1]}}, psum_in}),
        .CARRYCASCIN(1'b0),
        .CARRYIN(1'b0),
        .CARRYINSEL(3'b0),
        .CEA1(1'b0),
        .CEA2(1'b1),
        .CEAD(1'b0),
        .CEALUMODE(1'b0),
        .CEB1(1'b0),
        .CEB2(weight_load),
        .CEC(1'b0),
        .CECARRYIN(1'b0),
        .CECTRL(1'b0),
        .CED(1'b0),
        .CEINMODE(1'b0),
        .CEM(1'b1),
        .CEP(1'b1),
        .CLK(clk),
        .D(25'b0),
        .INMODE(5'b0),
        .MULTSIGNIN(1'b0),
        .OPMODE(7'b0110101),
        .P(P),
        .PCIN(48'b0),
        .RSTA(!rstn),
        .RSTALLCARRYIN(!rstn),
        .RSTALUMODE(!rstn),
        .RSTB(!rstn),
        .RSTC(!rstn),
        .RSTCTRL(!rstn),
        .RSTD(!rstn),
        .RSTINMODE(!rstn),
        .RSTM(!rstn),
        .RSTP(!rstn)
    );

    logic product_valid;

    always_ff @(posedge clk) begin
        if (!rstn) begin
            a_out <= '0;
            a_valid_out <= 1'b0;
            product_valid <= 1'b0;
            psum_valid_out <= 1'b0;
        end else begin
            a_out <= a_in;
            a_valid_out <= a_valid_in;
            product_valid <= a_valid_out;
            psum_valid_out <= product_valid && psum_valid_in;
        end
    end
    
    assign psum_out = P[ACC_W-1:0];
endmodule
