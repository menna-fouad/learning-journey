module dma_perf_tb #(
    parameter bit RANDOM_LATENCY = 0,
    parameter bit ERR_ENABLE = 0,
    parameter logic [8:0] MAX_BURST = 16,
    parameter int FIFO_DEPTH = 16
);
    localparam ADDR_W = 32;
    localparam DATA_W = 32;
    localparam ID_W = 4;
    localparam MEM_BYTES = 65536;

    localparam MAX_READY_DELAY = RANDOM_LATENCY ? 5 : 0;
    localparam MAX_RESP_DELAY = RANDOM_LATENCY ? 5 : 0;

    localparam logic [31:0] ERR_LO = 32'h0004;
    localparam logic [31:0] ERR_HI = 32'h0008;

    logic clk, rstn;
    always #5 clk = ~clk;

    // AXI4-Lite channels (CPU side)
    // AXI4-Lite AW channel
    logic s_awvalid, s_awready;
    logic [ADDR_W-1:0] s_awaddr;
    logic [2:0] s_awprot;

    // AXI4-Lite W channel
    logic s_wvalid, s_wready;
    logic [31:0] s_wdata;
    logic [3:0] s_wstrb;

    // AXI4-Lite B channel
    logic s_bvalid, s_bready;
    logic [1:0] s_bresp;

    // AXI4-Lite AR channel
    logic s_arvalid, s_arready;
    logic [ADDR_W-1:0] s_araddr;
    logic [2:0] s_arprot;

    // AXI4-Lite R channel
    logic s_rvalid, s_rready;
    logic [31:0] s_rdata;
    logic [1:0] s_rresp;

    // Interrupt signal
    logic irq;

    // AXI4 channels (memory model side)
    // AW channel
    logic m_awvalid, m_awready;
    logic [ID_W-1:0] m_awid;
    logic [31:0] m_awaddr;
    logic [7:0] m_awlen;
    logic [2:0] m_awsize;
    logic [1:0] m_awburst;

    // W channel
    logic m_wvalid, m_wready;
    logic [31:0] m_wdata;
    logic [3:0] m_wstrb;
    logic m_wlast;

    // B channel
    logic m_bvalid, m_bready;
    logic [ID_W-1:0] m_bid;
    logic [1:0] m_bresp;

    // AR channel
    logic m_arvalid, m_arready;
    logic [ID_W-1:0] m_arid;
    logic [31:0] m_araddr;
    logic [7:0] m_arlen;
    logic [2:0] m_arsize;
    logic [1:0] m_arburst;

    // R channel
    logic m_rvalid, m_rready;
    logic [ID_W-1:0] m_rid;
    logic [1:0] m_rresp;
    logic [31:0] m_rdata;
    logic m_rlast;

    localparam logic [ADDR_W-1:0] DMACR = 'h00;
    localparam logic [ADDR_W-1:0] DMASR = 'h04;
    localparam logic [ADDR_W-1:0] SA = 'h18;
    localparam logic [ADDR_W-1:0] DA = 'h48;
    localparam logic [ADDR_W-1:0] LENGTH = 'h28;

    localparam logic [1:0] OKAY = 2'b00;
    localparam logic [1:0] SLVERR = 2'b10;

    dma_top # (
        .ADDR_W(ADDR_W),
        .MAX_BURST(MAX_BURST),
        .FIFO_DEPTH(FIFO_DEPTH),
        .ID_W(ID_W)
    ) dut (.*);

    axi4_mem_model # (
        .ADDR_W(32),
        .DATA_W(DATA_W),
        .ID_W(ID_W),
        .MEM_BYTES(MEM_BYTES),
        .MAX_READY_DELAY(MAX_READY_DELAY),
        .MAX_RESP_DELAY(MAX_RESP_DELAY),
        .ERR_ENABLE(ERR_ENABLE),
        .ERR_LO(ERR_LO),
        .ERR_HI(ERR_HI)
    ) mem_model (
        .clk(clk),
        .rstn(rstn),
        .awvalid(m_awvalid),
        .awready(m_awready),
        .awid(m_awid),
        .awaddr(m_awaddr),
        .awlen(m_awlen),
        .awsize(m_awsize),
        .awburst(m_awburst),
        .wvalid(m_wvalid),
        .wready(m_wready),
        .wdata(m_wdata),
        .wstrb(m_wstrb),
        .wlast(m_wlast),
        .bvalid(m_bvalid),
        .bready(m_bready),
        .bid(m_bid),
        .bresp(m_bresp),
        .arvalid(m_arvalid),
        .arready(m_arready),
        .arid(m_arid),
        .araddr(m_araddr),
        .arlen(m_arlen),
        .arsize(m_arsize),
        .arburst(m_arburst),
        .rvalid(m_rvalid),
        .rready(m_rready),
        .rid(m_rid),
        .rresp(m_rresp),
        .rdata(m_rdata),
        .rlast(m_rlast)
    );

    logic measuring;
    int unsigned cycles;

    int unsigned ar_handshakes;
    int unsigned r_handshakes;
    int unsigned aw_handshakes;
    int unsigned w_handshakes;
    int unsigned b_handshakes;

    int unsigned ar_stalls;
    int unsigned aw_stalls;
    int unsigned r_stalls;
    int unsigned w_stalls;
    int unsigned b_stalls;
    int unsigned r_wait_cycles;
    int unsigned w_wait_cycles;


    int unsigned fifo_full_cycles;
    int unsigned fifo_empty_cycles;
    int unsigned fifo_max_occupancy;
    int unsigned fifo_write_stalls;
    int unsigned fifo_read_stalls;

    always @(posedge clk) begin
        if (!rstn || dut.start) begin
            cycles <= '0;
            measuring <= rstn && dut.start;

            ar_handshakes <= '0;
            r_handshakes <= '0;
            aw_handshakes <= '0;
            w_handshakes <= '0;
            b_handshakes <= '0;

            ar_stalls <= '0;
            aw_stalls <= '0;
            r_stalls <= '0;
            w_stalls <= '0;
            b_stalls <= '0;
            r_wait_cycles <= '0;
            w_wait_cycles <= '0;

            fifo_full_cycles <= '0;
            fifo_empty_cycles <= '0;
            fifo_max_occupancy <= '0;
            fifo_write_stalls <= '0;
            fifo_read_stalls <= '0;
        end else if (measuring) begin
            cycles <= cycles + 1;

            if (m_arvalid && m_arready)
                ar_handshakes <= ar_handshakes + 1;
            
            if (m_rvalid && m_rready)
                r_handshakes <= r_handshakes + 1;
            
            if (m_awvalid && m_awready)
                aw_handshakes <= aw_handshakes + 1;

            if (m_wvalid && m_wready)
                w_handshakes <= w_handshakes + 1;

            if (m_bvalid && m_bready)
                b_handshakes <= b_handshakes + 1;
            
            if (m_arvalid && !m_arready)
                ar_stalls <= ar_stalls + 1;
            
            if (m_rvalid && !m_rready)
                r_stalls <= r_stalls + 1;
            
            if (m_awvalid && !m_awready)
                aw_stalls <= aw_stalls + 1;
            
            if (m_wvalid && !m_wready)
                w_stalls <= w_stalls + 1;
            
            if (m_bvalid && !m_bready)
                b_stalls <= b_stalls + 1;
            
            if (m_rready && !m_rvalid)
                r_wait_cycles <= r_wait_cycles + 1;

            if (m_wready && !m_wvalid)
                w_wait_cycles <= w_wait_cycles + 1;
            
            if (dut.fifo.full)
                fifo_full_cycles <= fifo_full_cycles + 1;

            if (dut.fifo.empty)
                fifo_empty_cycles <= fifo_empty_cycles + 1;
            
            if (dut.fifo.wr_en && !dut.fifo.wr_ready)
                fifo_write_stalls <= fifo_write_stalls + 1;

            if (dut.fifo.rd_en && !dut.fifo.rd_valid)
                fifo_read_stalls <= fifo_read_stalls + 1;
            
            if (int'(dut.fifo.count) > fifo_max_occupancy)
                fifo_max_occupancy <= int'(dut.fifo.count);

            if (dut.wr_done)
                measuring <= 1'b0;
        end
    end

    int tests = 0;
    int errors = 0;

    task automatic send_aw(
        input logic [ADDR_W-1:0] addr
    );
        @(negedge clk);
        s_awaddr = addr;
        s_awvalid = 1'b1;

        do begin
            @(posedge clk);
        end while (!s_awready);

        @(negedge clk); s_awvalid = 1'b0;
    endtask

    task automatic send_w(
        input logic [31:0] data,
        input logic [3:0] strb
    );
        @(negedge clk);
        s_wdata = data;
        s_wstrb = strb;
        s_wvalid = 1'b1;

        do begin
            @(posedge clk);
        end while (!s_wready);

        @(negedge clk); s_wvalid = 1'b0;
    endtask

    task automatic recv_b(
        output logic [1:0] resp
    );
        @(negedge clk); s_bready = 1'b1;

        do begin
            @(posedge clk);
        end while (!s_bvalid);

        resp = s_bresp;
        @(negedge clk); s_bready = 1'b0;
    endtask

    task automatic send_ar(
        input logic [ADDR_W-1:0] addr
    );
        @(negedge clk);
        s_araddr = addr;
        s_arvalid = 1'b1;

        do begin
            @(posedge clk);
        end while (!s_arready);

        @(negedge clk); s_arvalid = 1'b0;
    endtask

    task automatic recv_r(
        output logic [31:0] data,
        output logic [1:0] resp
    );
        @(negedge clk); s_rready = 1'b1;

        do begin
            @(posedge clk);
        end while (!s_rvalid);

        data = s_rdata;
        resp = s_rresp;

        @(negedge clk); s_rready = 1'b0;
    endtask

    task automatic axi_write(
        input logic [ADDR_W-1:0] addr,
        input logic [31:0] data,
        input logic [3:0] strb,
        output logic [1:0] resp,
        input int unsigned aw_delay = 0,
        input int unsigned w_delay = 0,
        input int unsigned b_delay = 0
    );
        fork
            begin
                repeat (aw_delay) @(negedge clk);
                send_aw(addr);
            end

            begin
                repeat (w_delay) @(negedge clk);
                send_w(data, strb);
            end
        join

        repeat (b_delay) @(negedge clk);
        recv_b(resp);
    endtask

    task automatic axi_read(
        input logic [ADDR_W-1:0] addr,
        output logic [31:0] data,
        output logic [1:0] resp,
        input int unsigned r_delay = 0
    );
        send_ar(addr);

        repeat (r_delay) @(negedge clk);
        recv_r(data, resp);
    endtask

    task automatic check(
        input logic condition,
        input string msg
    );
        tests++;
        if (condition !== 1'b1) begin
            errors++;
            $display("%s", msg);
        end
    endtask

    task automatic check_write(
        input logic [1:0] act_resp,
        input logic [1:0] exp_resp,
        input string msg
    );
        tests++;
        $display("%s", msg);

        if (act_resp !== exp_resp) begin
            errors++;
            $display("FAIL | expected response = %0b got = %0b", exp_resp, act_resp);
        end
    endtask

    task automatic check_read(
        input logic [31:0] act_data,
        input logic [31:0] exp_data,
        input logic [1:0] act_resp,
        input logic [1:0] exp_resp,
        input string msg
    );
        tests++;
        $display("%s", msg);

        if (act_data !== exp_data || act_resp !== exp_resp) begin
            errors++;
            $display("FAIL | expected data = %0h resp = %0b, got data = %0h resp = %0b", exp_data, exp_resp, act_data, act_resp);
        end
    endtask

    task automatic write_and_check(
        input logic [ADDR_W-1:0] addr,
        input logic [31:0] data,
        input logic [3:0] strb,
        input logic [1:0] exp_resp,
        input string msg
    );
        logic [1:0] resp;

        axi_write(addr, data, strb, resp);
        check_write(resp, exp_resp, msg);
    endtask

    task automatic read_and_check(
        input logic [ADDR_W-1:0] addr,
        input logic [31:0] exp_data,
        input logic [1:0] exp_resp,
        input string msg
    );
        logic [31:0] data;
        logic [1:0] resp;

        axi_read(addr, data, resp);
        check_read(data, exp_data, resp, exp_resp, msg);
    endtask

    task automatic apply_reset;
        @(negedge clk); rstn = 1'b0;

        s_awvalid = 1'b0;
        s_wvalid = 1'b0;
        s_arvalid = 1'b0;

        s_bready = 1'b0;
        s_rready = 1'b0;

        repeat (3) @(negedge clk);
        check(s_awready === 1'b0, "Reset: AWREADY");
        check(s_wready === 1'b0, "Reset: WREADY");
        check(s_arready === 1'b0, "Reset: ARREADY");
        check(s_bvalid === 1'b0, "Reset: BVALID");
        check(s_rvalid === 1'b0, "Reset: RVALID");

        check(m_awvalid === 1'b0, "Reset: Master AWVALID");
        check(m_wvalid === 1'b0, "Reset: Master WVALID");
        check(m_arvalid === 1'b0, "Reset: Master ARVALID");
        check(m_bready === 1'b0, "Reset: Master BREADY");
        check(m_rready === 1'b0, "Reset: Master RREADY");

        check(irq === 1'b0, "Reset: Interrupt Request must be low");

        rstn = 1'b1;
        @(negedge clk);
        check(s_awready === 1'b1, "Post-reset: AWREADY");
        check(s_wready === 1'b1, "Post-reset: WREADY");
        check(s_arready === 1'b1, "Post-reset: ARREADY");
        check(s_bvalid === 1'b0, "Post-reset: BVALID");
        check(s_rvalid === 1'b0, "Post-reset: RVALID");
    endtask

    task automatic start_transfer(
        input logic [31:0] src_addr,
        input logic [31:0] dst_addr,
        input logic [31:0] num_bytes
    );
        write_and_check(DMASR, 32'h00005000, 4'b1111, OKAY,
                        "Clear previous interrupt flags");
        write_and_check(DMACR, 32'h00005001, 4'b1111, OKAY,
                        "Enable DMA and both interrupts");
        write_and_check(SA, src_addr, 4'b1111, OKAY,
                        "Configure source address");
        write_and_check(DA, dst_addr, 4'b1111, OKAY,
                        "Configure destination address");
        write_and_check(LENGTH, num_bytes, 4'b1111, OKAY,
                        "Configure number of bytes to transfer");
    endtask

    task automatic wait_for_completion(
        input bit exp_error
    );
        logic [31:0] status, exp_status;
        logic [1:0] resp;

        exp_status = exp_error ? 32'h00005022 : 32'h00001002;
        
        wait(irq);

        do begin
            axi_read(DMASR, status, resp);
            assert (resp === OKAY)
                else $fatal(1, "DMASR read failed");
        end while (!status[12]);

        assert (exp_status === status)
            else $fatal(1, "Incorrect status register, expected %0h got %0h",
                            exp_status, status);
        
        assert (irq === 1'b1)
            else $fatal(1, "IRQ not asserted after completion");
    endtask

    task automatic print_metrics(
        input logic [31:0] src_addr,
        input logic [31:0] dst_addr,
        input logic [31:0] num_bytes
    );
        real transfer_time_us;
        real bandwidth;
        real bandwidth_efficiency;
        real read_utilization;
        real write_utilization;
        real avg_read_burst;
        real avg_write_burst;

        assert (cycles > 0 && !measuring)
            else $fatal(1, "Invalid performance measurement");

        transfer_time_us = real'(cycles) / 100.0;
        bandwidth = real'(num_bytes) / transfer_time_us;
        bandwidth_efficiency = bandwidth / 400.0 * 100.0;

        read_utilization = real'(r_handshakes) / cycles * 100.0;
        write_utilization = real'(w_handshakes) / cycles * 100.0;

        avg_read_burst = ar_handshakes > 0 ?
            real'(r_handshakes) / ar_handshakes : 0.0;

        avg_write_burst = aw_handshakes > 0 ?
            real'(w_handshakes) / aw_handshakes : 0.0;

        $display("========================================");
        $display("DMA PERFORMANCE RESULTS");
        $display("========================================");
        $display("Source address       : 0x%08h", src_addr);
        $display("Destination address  : 0x%08h", dst_addr);
        $display("Transfer size        : %0d bytes", num_bytes);
        $display("Maximum burst length : %0d beats", MAX_BURST);
        $display("FIFO depth           : %0d entries", FIFO_DEPTH);
        $display("Random latency       : %0d", RANDOM_LATENCY);

        $display("\nTransfer Performance");
        $display("Elapsed cycles       : %0d", cycles);
        $display("Transfer time        : %0.3f us", transfer_time_us);
        $display("Effective bandwidth  : %0.2f MB/s", bandwidth);
        $display("Bandwidth efficiency : %0.2f%%", bandwidth_efficiency);
        $display("Read utilization     : %0.2f%%", read_utilization);
        $display("Write utilization    : %0.2f%%", write_utilization);

        $display("\nAXI Handshakes");
        $display("AR handshakes        : %0d", ar_handshakes);
        $display("R handshakes         : %0d", r_handshakes);
        $display("AW handshakes        : %0d", aw_handshakes);
        $display("W handshakes         : %0d", w_handshakes);
        $display("B handshakes         : %0d", b_handshakes);
        $display("Average read burst   : %0.2f beats", avg_read_burst);
        $display("Average write burst  : %0.2f beats", avg_write_burst);

        $display("\nAXI Stalls");
        $display("AR stall cycles      : %0d", ar_stalls);
        $display("R stall cycles       : %0d", r_stalls);
        $display("AW stall cycles      : %0d", aw_stalls);
        $display("W stall cycles       : %0d", w_stalls);
        $display("B stall cycles       : %0d", b_stalls);
        $display("R wait cycles        : %0d", r_wait_cycles);
        $display("W wait cycles        : %0d", w_wait_cycles);

        $display("\nFIFO Performance");
        $display("Full cycles          : %0d", fifo_full_cycles);
        $display("Empty cycles         : %0d", fifo_empty_cycles);
        $display("Maximum occupancy    : %0d / %0d",
                fifo_max_occupancy, FIFO_DEPTH);
        $display("Write stall cycles   : %0d", fifo_write_stalls);
        $display("Read stall cycles    : %0d", fifo_read_stalls);
        $display("========================================\n");
    endtask

    task run_experiment(
        input logic [31:0] src_addr,
        input logic [31:0] dst_addr,
        input logic [31:0] num_bytes
    );
        start_transfer(src_addr, dst_addr, num_bytes);
        wait_for_completion(1'b0);
        print_metrics(src_addr, dst_addr, num_bytes);
    endtask

    initial begin
        clk = 1'b0;
        rstn = 1'b0;

        s_awaddr = '0;
        s_awprot = '0;
        s_wdata = '0;
        s_wstrb = '0;
        s_araddr = '0;
        s_arprot = '0;

        apply_reset();

        mem_model.fill_random(32'h0, MEM_BYTES);

        run_experiment('h1000, 'h8000, 64);
        run_experiment('h1000, 'h8000, 256);
        run_experiment('h1000, 'h8000, 1024);
        run_experiment('h1000, 'h8000, 4096);
        run_experiment('h1000, 'h8000, 16384);

        run_experiment('h1001, 'h8001, 16384);
        run_experiment('h1002, 'h8002, 16384);
        run_experiment('h1003, 'h8003, 16384);

        if (errors != 0)
            $fatal(1, "TESTS FAILED");

        $display("ALL TESTS PASSED");
        $finish;
    end

    initial begin
        repeat (500_000) @(posedge clk);
        $fatal(1, "TIMEOUT after 500,000 cycles");
    end 
endmodule
