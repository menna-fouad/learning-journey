`timescale 1ns/1ps
module axi_lite_slave(
    input logic clk,
    input logic reset,

    // Write address channel (AW)
    input logic [4:0] awaddr,
    input logic [2:0] awprot,
    input logic awvalid,
    output logic awready,

    // Write data channel (W)
    input logic [31:0] wdata,
    input logic [3:0] wstrb,
    input logic wvalid,
    output logic wready,

    // Write response channel (B)
    output logic [1:0] bresp,
    output logic bvalid,
    input logic bready,

    // Read address channel (AR)
    input logic [4:0] araddr,
    input logic [2:0] arprot,
    input logic arvalid,
    output logic arready,

    // Read response channel (R)
    output logic [31:0] rdata,
    output logic [1:0] rresp,
    output logic rvalid,
    input logic rready,

    // External status
    input logic [31:0] status_in
);
    import axi_lite_pkg::*; // response codes, and register addresses

    logic [31:0] control_reg;
    logic [31:0] scratch_reg;
    logic [31:0] count_reg;

    logic [31:0] wdata_slot;
    logic [3:0] wstrb_slot;
    logic w_occupied;

    logic [4:0] aw_slot;
    logic aw_occupied;

    logic aw_handshake;
    logic w_handshake;
    logic write_execute;
    logic save_aw;
    logic save_w;

    assign aw_handshake = awvalid && awready;
    assign w_handshake  = wvalid && wready;

    assign write_execute = (aw_handshake || aw_occupied) && (w_handshake || w_occupied) && !bvalid;
    
    assign save_aw = aw_handshake && !write_execute;
    assign save_w = w_handshake && !write_execute;

    // Execute the write instruction if both AW and W are available and there is no pending response

    always_ff @(posedge clk) begin
        if (reset) begin
            w_occupied <= '0;
            aw_occupied <= '0;
        end else begin
            if (save_aw) begin
                aw_slot <= awaddr;
                aw_occupied <= save_aw;
            end else if (write_execute) begin
                aw_occupied <= 1'b0;
            end
            
            if (save_w) begin
                wdata_slot <= wdata;
                wstrb_slot <= wstrb;
                w_occupied <= save_w;
            end else if (write_execute) begin
                w_occupied <= 1'b0;
            end
        end
    end

    assign wready = !w_occupied && !bvalid && !reset;
    assign awready = !aw_occupied && !bvalid && !reset;

    logic [4:0] write_addr;
    logic [31:0] write_data;
    logic [3:0] write_strb;
    logic w_slave_error, w_unaligned_addr, w_valid_addr;

    assign write_addr = aw_occupied ? aw_slot : awaddr;
    assign write_data = w_occupied ? wdata_slot : wdata;
    assign write_strb = w_occupied ? wstrb_slot : wstrb;

    assign w_slave_error = write_addr[4];
    assign w_unaligned_addr = |write_addr[1:0];
    assign w_valid_addr = !(w_slave_error || w_unaligned_addr);

    always_ff @(posedge clk) begin
        if (reset) begin
            bvalid <= '0;
            bresp <= '0;
            control_reg <= '0;
            scratch_reg <= '0;
        end else if (write_execute) begin
            case (write_addr)
                CTRL : begin
                    if (&write_strb) begin
                        control_reg <= write_data & 32'hFFFFFFFD;
                    end
                end

                SCRATCH : begin
                    for (int i = 0; i < 4; ++i) begin
                        if (write_strb[i]) begin
                            scratch_reg[i*8 +:8] <= write_data[i*8 +:8];
                        end
                    end
                end

                default : ; // do nothing
            endcase

            bresp <= (w_valid_addr && !(write_addr == CTRL && ~&write_strb)) ? OKAY : SLVERR;
            bvalid <= 1'b1;
        end else if (bready) begin
            bvalid <= 1'b0;
        end
    end

    always_ff @(posedge clk) begin
        if (reset || (write_execute && write_addr == CTRL && &write_strb && write_data[1])) begin
            count_reg <= '0;
        end else if(control_reg[0]) begin
            count_reg <= count_reg + 1;
        end
    end

    logic ar_handshake;
    logic r_handshake;

    assign arready = !rvalid && !reset;
    assign ar_handshake = arvalid && arready;
    assign r_handshake = rvalid && rready;

    logic r_slave_error, r_unaligned_addr, r_valid_addr;

    assign r_slave_error = araddr[4];
    assign r_unaligned_addr = |araddr[1:0];
    assign r_valid_addr = !(r_slave_error || r_unaligned_addr);

    always_ff @(posedge clk) begin
        if (reset) begin
            rvalid <= '0;
            rdata <= '0;
            rresp <= '0;
        end else if (ar_handshake) begin
            case (araddr)
                CTRL : rdata <= control_reg;
                STATUS : rdata <= status_in;
                SCRATCH : rdata <= scratch_reg;
                COUNT : rdata <= count_reg;
                default : rdata <= '0;
            endcase

            rresp <= r_valid_addr ? OKAY : SLVERR;
            rvalid <= 1'b1;
        end else if (r_handshake) begin
            rvalid <= 1'b0;
        end
    end
endmodule
