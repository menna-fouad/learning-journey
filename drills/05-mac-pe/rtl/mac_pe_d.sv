`timescale 1ns/1ps
module mac_pe_d # (
    parameter DATA_W = 8,
    parameter ACC_W = 32
) (
    input logic clk,
    input logic rstn,

    input logic clear,
    input logic en,
    input logic signed [DATA_W-1:0] a,
    input logic signed [DATA_W-1:0] b,

    output logic signed [DATA_W-1:0] a_out,
    output logic signed [DATA_W-1:0] b_out,
    output logic signed [ACC_W-1:0] acc_out
);
    logic cep_d1, cep_d2;
    logic [6:0] opmode;
    logic signed [47:0] P;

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
        .OPMODEREG(1),
        .CARRYINSELREG(1),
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
        .A({{(30-DATA_W){a[DATA_W-1]}}, a}),
        .ACIN(30'b0),
        .ALUMODE(4'b0),
        .B({{(18-DATA_W){b[DATA_W-1]}}, b}),
        .BCIN(18'b0),
        .C(48'b0),
        .CARRYCASCIN(1'b0),
        .CARRYIN(1'b0),
        .CARRYINSEL(3'b0),
        .CEA1(1'b0),
        .CEA2(1'b1),
        .CEAD(1'b0),
        .CEALUMODE(1'b0),
        .CEB1(1'b0),
        .CEB2(1'b1),
        .CEC(1'b0),
        .CECARRYIN(1'b0),
        .CECTRL(1'b1),
        .CED(1'b0),
        .CEINMODE(1'b0),
        .CEM(1'b1),
        .CEP(cep_d2),
        .CLK(clk),
        .D(25'b0),
        .INMODE(5'b0),
        .MULTSIGNIN(1'b0),
        .OPMODE(opmode),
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

    assign acc_out = P[ACC_W-1:0];

    always_ff @(posedge clk) begin
        if (!rstn) begin
            cep_d1 <= 1'b0;
            cep_d2 <= 1'b0;
            opmode <= '0;

            a_out <= '0;
            b_out <= '0;
        end else begin
            cep_d1 <= clear || en;
            cep_d2 <= cep_d1;
            opmode[6:4] <= clear ? 3'b000 : 3'b010;
            opmode[3:0] <= en ? 4'b0101 : 4'b0000;

            a_out <= a;
            b_out <= b;
        end
    end
endmodule
