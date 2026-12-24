module dma_read_engine_tb #(
    parameter bit RANDOM_LATENCY = 0,
    parameter bit ERR_ENABLE = 0
);
    logic clk, rstn;
    always #5 clk = ~clk;

    logic awvalid, awready;
    logic [ID_W-1:0] awid;
    logic [ADDR_W-1:0] awaddr;
    logic [7:0] awlen;
    logic [2:0] awsize;
    logic [1:0] awburst;

    // W channel
    logic wvalid, wready;
    logic [DATA_W-1:0] wdata;
    logic [(DATA_W/8)-1:0] wstrb;
    logic wlast;

    // B channel
    logic bvalid, bready;
    logic [ID_W-1:0] bid;
    logic [1:0] bresp;

    // AR channel
    logic arvalid, arready;
    logic [ID_W-1:0] arid;
    logic [ADDR_W-1:0] araddr;
    logic [7:0] arlen;
    logic [2:0] arsize;
    logic [1:0] arburst;

    // R channel
    logic rvalid, rready;
    logic [ID_W-1:0] rid;
    logic [1:0] rresp;
    logic [DATA_W-1:0] rdata;
    logic rlast;

    // DMA interface
    logic start;
    logic [31:0] src_addr;
    logic [31:0] length;
    logic busy, done, error;

    // Streaming (FIFO) output
    logic stream_valid, stream_ready;
    logic [31:0] stream_data;
    logic stream_error;

    localparam logic [8:0] MAX_BURST = 16;
    localparam ADDR_W = 32;
    localparam DATA_W = 32;
    localparam ID_W = 4;
    localparam MEM_BYTES = 65536;
    localparam MAX_READY_DELAY = RANDOM_LATENCY ? 5 : 0;
    localparam MAX_RESP_DELAY = RANDOM_LATENCY ? 5 : 0;
    localparam logic [31:0] ERR_LO = 'h0004;
    localparam logic [31:0] ERR_HI = 'h0008;

    localparam logic [1:0] OKAY = 2'b00;
    localparam logic [1:0] SLVERR = 2'b10;

    dma_read_engine #(
        .MAX_BURST(MAX_BURST),
        .ID_W(ID_W)
    ) dut (.*);

    axi4_mem_model #(
        .ADDR_W(ADDR_W),
        .DATA_W(DATA_W),
        .ID_W(ID_W),
        .MEM_BYTES(MEM_BYTES),
        .MAX_READY_DELAY(MAX_READY_DELAY),
        .MAX_RESP_DELAY(MAX_RESP_DELAY),
        .ERR_ENABLE(ERR_ENABLE),
        .ERR_LO(ERR_LO),
        .ERR_HI(ERR_HI)
    ) mem_model (.*);

    task automatic reset_dut();
        @(negedge clk); rstn = 0;

        start = 1'b0;
        src_addr = '0;
        length = '0;
        stream_ready = 1'b0;

        repeat (5) @(negedge clk);

        assert (busy === 1'b0)
            else $fatal(1, "Busy must be low on reset");
        
        assert (done === 1'b0)
            else $fatal(1, "Busy must be low on reset");

        assert (error === 1'b0)
            else $fatal(1, "Error must be low on reset");

        assert (arvalid === 1'b0)
            else $fatal(1, "ARVALID must be low on reset");
        
        assert (rready === 1'b0)
            else $fatal(1, "RREADY must be low on reset");
        
        assert (stream_valid === 1'b0)
            else $fatal(1, "stream_valid must be low on reset");
        
        rstn = 1'b1;
    endtask

    task automatic start_transfer(
        input logic [31:0] addr,
        input logic [31:0] num_bytes
    );
        @(negedge clk);

        assert (busy === 1'b0)
            else $fatal(1, "Transfer cannot start while the read engine is busy");
        
        start = 1'b1;
        src_addr = addr;
        length = num_bytes;

        @(negedge clk);
        start = 1'b0;
        assert (busy === 1'b1)
            else $fatal(1, "DMA Engine must assert busy after accepting a transfer");
    endtask

    task automatic check_transfer(
        input logic [31:0] addr,
        input logic [31:0] num_bytes,
        input int unsigned expected_bursts[],
        input bit random_stall
    );
        logic [31:0] exp_data;
        logic [1:0] exp_resp;
        logic exp_error;

        logic [31:0] aligned_addr, curr_addr, exp_araddr;
        int unsigned expected_beats, received_beats, bursts;

        aligned_addr = (addr / 4) * 4;
        expected_beats = (num_bytes + (addr % 4) + 3) / 4;
        received_beats = 0;
        bursts = 0;
        exp_error = 1'b0;
        exp_araddr = addr;

        while (received_beats < expected_beats) begin
            stream_ready = random_stall ? ($urandom_range(0, 3) != 0) : 1'b1;

            @(posedge clk);

            if (arvalid && arready) begin
                assert (bursts < expected_bursts.size())
                    else $fatal(1, "Unexpected burst");

                assert (araddr === exp_araddr)
                    else $fatal(1, "Incorrect ARADDR, expected %h got %h",
                                exp_araddr, araddr);

                assert ((int'(arlen) + 1) == expected_bursts[bursts])
                    else $fatal(1, "Incorrect burst length, expected %0d got %0d",
                                expected_bursts[bursts], int'(arlen) + 1);

                assert (arsize === 3'b010 && arburst === 2'b01 && arid === '0)
                    else $fatal(1, "Incorrect AR attributes");

                exp_araddr = (exp_araddr / 4) * 4 + expected_bursts[bursts] * 4;
                bursts++;
            end

            if (stream_valid && stream_ready) begin
                exp_data = '0;
                exp_resp = OKAY;

                for (int i = 0; i < 4; ++i) begin
                    curr_addr = aligned_addr + i;

                    if (curr_addr >= addr && (curr_addr >= MEM_BYTES ||
                        (ERR_ENABLE && curr_addr >= ERR_LO && curr_addr <= ERR_HI))) begin
                        exp_resp = SLVERR;
                    end
                end

                if (exp_resp == OKAY) begin
                    exp_data = mem_model.peek_word(aligned_addr);

                    for (int i = 0; i < 4; ++i) begin
                        if (aligned_addr + i < addr)
                            exp_data[i*8 +: 8] = '0;
                    end
                end

                assert (stream_data === exp_data)
                    else $fatal(1, "Incorrect stream_data at %h, expected %h got %h",
                                aligned_addr, exp_data, stream_data);

                assert (stream_error === (exp_resp != OKAY))
                    else $fatal(1, "Incorrect stream_error at %h, expected %b got %b",
                                aligned_addr, (exp_resp != OKAY), stream_error);

                if (exp_resp != OKAY)
                    exp_error = 1'b1;

                // Advance the expected beat index
                received_beats++;
                aligned_addr += 4;
            end

            @(negedge clk);

            assert (error === exp_error)
                else $fatal(1, "Incorrect sticky error flag");

            assert (done === (received_beats == expected_beats))
                else $fatal(1, "Incorrect done signal");

            assert (busy === (received_beats < expected_beats))
                else $fatal(1, "Incorrect busy signal");
        end

        assert (bursts == expected_bursts.size())
            else $fatal(1, "Incorrect total number of bursts, expected %0d got %0d",
                        expected_bursts.size(), bursts);

        stream_ready = 1'b0;

        @(posedge clk);
        @(negedge clk);

        assert (done === 1'b0)
            else $fatal(1, "Done must be a one-cycle pulse");

        $display("Transfer passed: addr=%h length=%0d beats=%0d bursts=%0d",
                addr, num_bytes, received_beats, bursts);
    endtask

    typedef int unsigned burst_queue[$];

    function automatic burst_queue calc_expected_bursts(
        input logic [31:0] addr,
        input logic [31:0] num_bytes
    );
        burst_queue result;
        int unsigned beats_left;
        int unsigned boundary_beats;
        int unsigned burst_beats;
        logic [31:0] aligned_addr;

        beats_left = (num_bytes + (addr % 4) + 3) / 4;
        aligned_addr = (addr / 4) * 4;

        while (beats_left != 0) begin
            boundary_beats = (4096 - (aligned_addr % 4096)) / 4;
            if (beats_left <= MAX_BURST && beats_left <= boundary_beats)
                burst_beats = beats_left;
            else if (boundary_beats < MAX_BURST)
                burst_beats = boundary_beats;
            else
                burst_beats = MAX_BURST;
            
            result.push_back(burst_beats);
            beats_left -= burst_beats;
            aligned_addr += burst_beats * 4;
        end

        return result;
    endfunction

    initial begin
        clk = 1'b0;

        awvalid = 1'b0;
        awid = '0;
        awaddr = '0;
        awlen = '0;
        awsize = '0;
        awburst = '0;

        wvalid = 1'b0;
        wdata = '0;
        wstrb = '0;
        wlast = 1'b0;

        bready = 1'b0;

        reset_dut();
        mem_model.fill_random(32'h0, MEM_BYTES);

        // Single beat
        start_transfer('h1000, 4);
        check_transfer('h1000, 4, {1}, 1'b0);
        $display("Single-beat test passed");

        // Single burst
        start_transfer('h1000, 32);
        check_transfer('h1000, 32, {8}, 1'b0);
        $display("Single-burst test passed");

        // Multiple burst
        start_transfer('h1000, 160);
        check_transfer('h1000, 160, {16, 16, 8}, 1'b0);
        $display("Multiple-burst test passed");

        // Unaligned address & partial final beat
        start_transfer('h1001, 9);
        check_transfer('h1001, 9, {3}, 1'b0);
        $display("Unaligned address & partial final beat test passed");

        // Unaligned address & 4 KB boundary cross
        start_transfer('h0FF1, 64);
        check_transfer('h0FF1, 64, {4, 13}, 1'b0);
        $display("Unaligned address & 4 KB boundary cross passed");

        // Backpressure
        start_transfer('h2000, 256);
        check_transfer('h2000, 256, {16, 16, 16, 16}, 1'b1);
        $display("Backpressure passed");

        if (ERR_ENABLE) begin
            // Mid-burst read error
            start_transfer('h0000, 16);
            check_transfer('h0000, 16, {4}, 1'b0);
            $display("Mid-burst read error test passed");

            // Normal transfer after read with error
            start_transfer('h2000, 32);
            check_transfer('h2000, 32, {8}, 1'b0);
            $display("Normal transfer after read with error test passed");
        end

        repeat (100) begin
            logic [31:0] addr, num_bytes;
            burst_queue expected_bursts;

            addr = $urandom_range(MEM_BYTES - 1024, 0);
            num_bytes = $urandom_range(1024, 1);

            expected_bursts = calc_expected_bursts(addr, num_bytes);

            start_transfer(addr, num_bytes);
            check_transfer(addr, num_bytes, expected_bursts, 1'b1);
        end

        $finish;
    end

    initial begin
        repeat (500_000) @(posedge clk);
        $fatal(1, "TIMEOUT after 500,000 cycles");
    end
endmodule
