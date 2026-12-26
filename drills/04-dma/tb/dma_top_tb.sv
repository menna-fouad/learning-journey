module dma_top_tb #(
    parameter bit RANDOM_LATENCY = 0,
    parameter bit ERR_ENABLE = 0
);
    localparam ADDR_W = 32;
    localparam DATA_W = 32;
    localparam ID_W = 4;
    localparam MEM_BYTES = 65536;
    localparam logic [8:0] MAX_BURST = 16;
    localparam FIFO_DEPTH = 16;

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

    task automatic check_transfer(
        input logic [31:0] src_addr,
        input logic [31:0] dst_addr,
        input logic [31:0] num_bytes
    );
        int unsigned offset;
        int unsigned num_beats;
        logic [31:0] aligned_src_addr, aligned_dst_addr;
        logic [31:0] curr_src_addr, curr_dst_addr;
        bit err, exp_error;
        logic [7:0] mem[$];

        offset = src_addr % 4;
        num_beats = (offset + num_bytes + 3) / 4;
        exp_error = 1'b0;

        for (int i = 0; i < num_beats; ++i) begin
            aligned_src_addr = src_addr - offset + i * 4;
            aligned_dst_addr = dst_addr - offset + i * 4;
            err = 1'b0;

            for (int j = 0; j < 4; ++j) begin
                curr_src_addr = aligned_src_addr + j;

                if (curr_src_addr >= src_addr &&
                    (curr_src_addr >= MEM_BYTES ||
                    (ERR_ENABLE && curr_src_addr >= ERR_LO &&
                    curr_src_addr <= ERR_HI)))
                    err = 1'b1;
            end

            if (!err) begin
                for (int j = 0; j < 4; ++j) begin
                    curr_dst_addr = aligned_dst_addr + j;

                    if (curr_dst_addr >= dst_addr &&
                        curr_dst_addr - dst_addr < num_bytes &&
                        (curr_dst_addr >= MEM_BYTES ||
                        (ERR_ENABLE && curr_dst_addr >= ERR_LO &&
                        curr_dst_addr <= ERR_HI)))
                        err = 1'b1;
                end
            end

            exp_error |= err;

            for (int j = 0; j < 4; ++j) begin
                curr_src_addr = aligned_src_addr + j;
                curr_dst_addr = aligned_dst_addr + j;

                if (curr_dst_addr >= MEM_BYTES)
                    mem.push_back(8'b0);
                else if (err || curr_src_addr < src_addr ||
                        curr_src_addr - src_addr >= num_bytes)
                    mem.push_back(mem_model.peek_byte(curr_dst_addr));
                else
                    mem.push_back(mem_model.peek_byte(curr_src_addr));
            end
        end

        start_transfer(src_addr, dst_addr, num_bytes);
        wait_for_completion(exp_error);

        for (int i = 0; i < mem.size(); ++i) begin
            curr_dst_addr = dst_addr - offset + i;

            if (curr_dst_addr < MEM_BYTES) begin
                assert (mem_model.peek_byte(curr_dst_addr) === mem[i])
                    else $fatal(1, "Mismatch at address %0h: expected %0h got %0h",
                                curr_dst_addr, mem[i], mem_model.peek_byte(curr_dst_addr));
            end
        end
    endtask

    task automatic check_deferred_reset;
        logic [7:0] expected_mem [0:4095];

        for (int i = 0; i < 4096; ++i)
            expected_mem[i] = mem_model.peek_byte(32'h1000 + i);

        start_transfer(32'h1000, 32'h4000, 4096);

        wait (dut.wr_busy);

        fork
            begin
                write_and_check(DMACR, 32'h00005005, 4'b1111, OKAY,
                                "Request deferred software reset");

                assert (dut.wr_busy === 1'b1)
                    else $fatal(1, "Transfer completed before reset request");

                assert (dut.soft_reset === 1'b0)
                    else $fatal(1, "Premature software reset");
            end

            begin
                while (dut.wr_busy) begin
                    @(negedge clk);

                    assert (!(dut.wr_busy && dut.soft_reset))
                        else $fatal(1, "Software reset during active transfer");
                end
            end
        join

        wait (dut.soft_reset);
        @(posedge clk);
        @(negedge clk);

        for (int i = 0; i < 4096; ++i) begin
            assert (mem_model.peek_byte(32'h4000 + i) === expected_mem[i])
                else $fatal(1, "Deferred reset: data mismatch at address %0h",
                            32'h4000 + i);
        end

        read_and_check(DMACR, 32'h00000002, OKAY, "Reset: DMACR");
        read_and_check(DMASR, 32'h00000003, OKAY, "Reset: DMASR");
        read_and_check(SA, 32'h00000000, OKAY, "Reset: SA");
        read_and_check(DA, 32'h00000000, OKAY, "Reset: DA");
        read_and_check(LENGTH, 32'h00000000, OKAY, "Reset: LENGTH");

        check(irq === 1'b0, "Reset: IRQ must be low");

        check_transfer('h3001, 'h4001, 137);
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

        // Single aligned beat
        check_transfer('h1000, 'h2000, 4);
        
        // Single maximum-length burst
        check_transfer('h1000, 'h2000, 64);

        // Multiple bursts
        check_transfer('h1000, 'h2000, 160);
        
        // Unaligned first and partial last beat
        check_transfer('h1001, 'h2001, 9);

        // Partial final beat
        check_transfer('h1000, 'h2000, 7);

        // Source crosses 4 KB boundary
        check_transfer('h0FF1, 'h2001, 100);

        // Destination crosses 4 KB boundary
        check_transfer('h1001, 'h2FF1, 100);

        // Both cross 4 KB boundary
        check_transfer('h0FF1, 'h2FE1, 100);

        // Sustained transfer and FIFO backpressure
        check_transfer('h1000, 'h4000, 4096);

        // Single byte at maximum offset
        check_transfer('h1003, 'h2003, 1);

        if (ERR_ENABLE) begin
            // Read errors
            check_transfer('h0000, 'h2000, 16);

            // Write errors
            check_transfer('h1000, 'h0000, 16);

            // Unaligned read excludes erroneous preceding lanes
            check_transfer('h0009, 'h2001, 7);

            // Successful transfer despite nearby error range
            check_transfer('h0000, 'h2000, 1);

            // Recovery after erroneous transfers
            check_transfer('h1000, 'h2000, 128);
        end

        // Deferred software reset
        check_deferred_reset();

        $display("Directed tests passed");

        // Randomized tests
        for (int i = 0; i < 100; ++i) begin
            logic [31:0] src_addr, dst_addr, num_bytes;
            int unsigned offset;

            num_bytes = $urandom_range(1024, 1);
            offset = $urandom_range(3, 0);

            src_addr = $urandom_range((MEM_BYTES/2 - 1028)/4, 0)*4 + offset;
            dst_addr = $urandom_range((MEM_BYTES - 1028)/4, MEM_BYTES/8)*4 + offset;

            check_transfer(src_addr, dst_addr, num_bytes);
        end

        $display("Randomized tests passed");

        $display("Tests: %0d | Errors: %0d", tests, errors);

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