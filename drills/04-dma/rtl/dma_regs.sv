module dma_regs # (
    parameter ADDR_W = 32
) (
    input logic clk,
    input logic rstn,

    // AXI4-Lite AW channel
    input logic awvalid,
    output logic awready,
    input logic [ADDR_W-1:0] awaddr,
    input logic [2:0] awprot,

    // AXI4-Lite W channel
    input logic wvalid,
    output logic wready,
    input logic [31:0] wdata,
    input logic [3:0] wstrb,

    // AXI4-Lite B channel
    output logic bvalid,
    input logic bready,
    output logic [1:0] bresp,

    // AXI4-Lite AR channel
    input logic arvalid,
    output logic arready,
    input logic [ADDR_W-1:0] araddr,
    input logic [2:0] arprot,

    // AXI4-Lite R channel
    output logic rvalid,
    input logic rready,
    output logic [31:0] rdata,
    output logic [1:0] rresp,

    // DMA command interface
    output logic start,
    output logic [31:0] src_addr,
    output logic [31:0] dst_addr,
    output logic [31:0] length,
    output logic soft_reset,

    // Engine status
    input logic wr_done,
    input logic wr_error,
    input logic rd_error,

    // Interrupt
    output logic irq
);
    localparam logic [ADDR_W-1:0] DMACR = 'h00;
    localparam logic [ADDR_W-1:0] DMASR = 'h04;
    localparam logic [ADDR_W-1:0] SA = 'h18;
    localparam logic [ADDR_W-1:0] DA = 'h48;
    localparam logic [ADDR_W-1:0] LENGTH = 'h28;

    localparam logic [1:0] OKAY = 2'b00;
    localparam logic [1:0] SLVERR = 2'b10;

    logic awready_raw;
    logic awready_buffer, awvalid_buffer;
    logic [ADDR_W+2:0] awpayload_buffer;
    logic [ADDR_W-1:0] awaddr_buffer;
    logic [2:0] awprot_buffer;

    logic wready_raw;
    logic wready_buffer, wvalid_buffer;
    logic [35:0] wpayload_buffer;
    logic [31:0] wdata_buffer;
    logic [3:0] wstrb_buffer;

    skid_buffer # (.W(ADDR_W+3)) awbuffer (
        .clk(clk),
        .reset(!rstn),
        .in_valid(awvalid),
        .in_data({awaddr, awprot}),
        .in_ready(awready_raw),
        .out_ready(awready_buffer),
        .out_valid(awvalid_buffer),
        .out_data(awpayload_buffer)
    );

    assign {awaddr_buffer, awprot_buffer} = awpayload_buffer;
    assign awready_buffer = rstn && !soft_reset && wvalid_buffer && (!bvalid || bready);
    assign awready = rstn && awready_raw;

    skid_buffer # (.W(36)) wbuffer (
        .clk(clk),
        .reset(!rstn),
        .in_valid(wvalid),
        .in_data({wdata, wstrb}),
        .in_ready(wready_raw),
        .out_ready(wready_buffer),
        .out_valid(wvalid_buffer),
        .out_data(wpayload_buffer)
    );

    assign {wdata_buffer, wstrb_buffer} = wpayload_buffer;
    assign wready_buffer = rstn && !soft_reset && awvalid_buffer && (!bvalid || bready);
    assign wready = rstn && wready_raw;

    logic arready_raw;
    logic arready_buffer, arvalid_buffer;
    logic [ADDR_W+2:0] arpayload_buffer;
    logic [ADDR_W-1:0] araddr_buffer;
    logic [2:0] arprot_buffer;

    skid_buffer # (.W(ADDR_W+3)) arbuffer (
        .clk(clk),
        .reset(!rstn),
        .in_valid(arvalid),
        .in_data({araddr, arprot}),
        .in_ready(arready_raw),
        .out_ready(arready_buffer),
        .out_valid(arvalid_buffer),
        .out_data(arpayload_buffer)
    );

    assign {araddr_buffer, arprot_buffer} = arpayload_buffer;
    assign arready_buffer = rstn && !soft_reset && (!rvalid || rready);
    assign arready = rstn && arready_raw;

    logic [31:0] control_reg;
    logic [31:0] status_reg;

    logic aw_handshake;
    logic w_handshake;
    logic write_execute;
    logic valid_length_write;
    logic transfer_active;
    logic [32:0] src_end_addr, dst_end_addr;

    assign aw_handshake = awvalid_buffer && awready_buffer;
    assign w_handshake  = wvalid_buffer && wready_buffer;
    assign write_execute = aw_handshake && w_handshake;

    assign src_end_addr = {1'b0, src_addr} + {1'b0, wdata_buffer} - 33'd1;
    assign dst_end_addr = {1'b0, dst_addr} + {1'b0, wdata_buffer} - 33'd1;

    assign valid_length_write = control_reg[0] && !transfer_active && !control_reg[2] &&
                                (&wstrb_buffer) && (|wdata_buffer) &&
                                (src_addr[1:0] == dst_addr[1:0]) &&
                                !src_end_addr[32] && !dst_end_addr[32];

    logic w_valid_addr;
    logic config_write_error;

    assign w_valid_addr = (awaddr_buffer == DMACR) ||
                          (awaddr_buffer == DMASR) ||
                          (awaddr_buffer == SA) ||
                          (awaddr_buffer == DA) ||
                          (awaddr_buffer == LENGTH);

    // Updated any of the transfer configuration addresses
    // while a transfer is already active
    assign config_write_error = transfer_active && (|wstrb_buffer) &&
                                ((awaddr_buffer == SA) ||
                                (awaddr_buffer == DA) ||
                                (awaddr_buffer == LENGTH));
    
    always_ff @(posedge clk) begin
        if (!rstn) begin
            bvalid <= '0;
            bresp <= '0;
            control_reg <= 32'h00000002;
            status_reg[31:2] <= '0;     // Bits 0 & 1 are driven combinationally
            start <= 1'b0;
            transfer_active <= 1'b0;
            src_addr <= '0;
            dst_addr <= '0;
            length <= '0;
        end else begin
            start <= 1'b0;
            if (write_execute) begin
                case (awaddr_buffer)
                    SA: begin
                        if (!transfer_active) begin
                            for (int i = 0; i < 4; ++i) begin
                                if (wstrb_buffer[i])
                                    src_addr[i*8 +: 8] <= wdata_buffer[i*8 +: 8];
                            end
                        end
                    end

                    DA: begin
                        if (!transfer_active) begin
                            for (int i = 0; i < 4; ++i) begin
                                if (wstrb_buffer[i])
                                    dst_addr[i*8 +: 8] <= wdata_buffer[i*8 +: 8];
                            end
                        end
                    end

                    LENGTH : if (valid_length_write) begin
                        start <= 1'b1;
                        transfer_active <= 1'b1;
                        length <= wdata_buffer;
                        status_reg[4] <= 1'b0;
                        status_reg[5] <= 1'b0;
                    end else if (|wstrb_buffer) begin
                        status_reg[4] <= 1'b1;      // DMAIntErr
                        status_reg[14] <= 1'b1;     // Err_Irq
                    end

                    DMACR : begin
                        if (wstrb_buffer[0]) begin
                            control_reg[0] <= wdata_buffer[0];      // update RS signal
                            if (wdata_buffer[2])
                                control_reg[2] <= 1'b1;             // update reset signal
                        end
                        if (wstrb_buffer[1]) begin
                            control_reg[12] <= wdata_buffer[12];    // update IOC_IrqEn signal
                            control_reg[14] <= wdata_buffer[14];    // update Err_IrqEn signal
                        end
                    end

                    DMASR : if (wstrb_buffer[1]) begin
                        if (wdata_buffer[12])
                            status_reg[12] <= 1'b0;
                        
                        if (wdata_buffer[14])
                            status_reg[14] <= 1'b0;
                    end

                    default: ;
                endcase

                bresp <= (w_valid_addr && !config_write_error &&
                         !(awaddr_buffer == LENGTH && (|wstrb_buffer) && !valid_length_write)) ?
                         OKAY : SLVERR;
                bvalid <= 1'b1;
            end else if (bready) begin
                bvalid <= 1'b0;
            end

            if (transfer_active && wr_done) begin
                transfer_active <= 1'b0;
                status_reg[12] <= 1'b1;
            end

            if (transfer_active && !start && !status_reg[5] && 
                (wr_error || rd_error)) begin
                status_reg[5] <= 1'b1;
                status_reg[14] <= 1'b1;
            end

            if (soft_reset) begin
                control_reg <= 32'h00000002;
                status_reg[31:2] <= '0;
                src_addr <= '0;
                dst_addr <= '0;
                length <= '0;
            end
        end
    end

    assign status_reg[0] = !control_reg[0] && !transfer_active;
    assign status_reg[1] = !transfer_active;
    assign irq = (status_reg[12] && control_reg[12]) ||     // IOC_Irq and IOC_IrqEn or
                 (status_reg[14] && control_reg[14]);       // Err_Irq and Err_IrqEn or
    assign soft_reset = rstn && control_reg[2] && !transfer_active;

    logic ar_handshake;
    logic r_handshake;

    assign ar_handshake = arvalid_buffer && arready_buffer;
    assign r_handshake = rvalid && rready;

    // AXI4-lite read side
    always_ff @(posedge clk) begin
        if (!rstn) begin
            rvalid <= 1'b0;
            rdata <= '0;
            rresp <= '0;
        end else if (ar_handshake) begin
            case (araddr_buffer)
                DMACR : begin
                    rvalid <= 1'b1;
                    rdata <= control_reg;
                    rresp <= OKAY;
                end

                DMASR : begin
                    rvalid <= 1'b1;
                    rdata <= status_reg;
                    rresp <= OKAY;
                end

                SA : begin
                    rvalid <= 1'b1;
                    rdata <= src_addr;
                    rresp <= OKAY;
                end

                DA : begin
                    rvalid <= 1'b1;
                    rdata <= dst_addr;
                    rresp <= OKAY;
                end

                LENGTH : begin
                    rvalid <= 1'b1;
                    rdata <= length;
                    rresp <= OKAY;
                end

                default : begin
                    rvalid <= 1'b1;
                    rdata <= '0;
                    rresp <= SLVERR;
                end
            endcase
        end else if (r_handshake) begin
            rvalid <= 1'b0;
        end
    end
endmodule
