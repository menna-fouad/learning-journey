module dma_write_engine_tb #(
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
    logic [31:0] dst_addr;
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

    dma_write_engine #(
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
        dst_addr = '0;
        length = '0;
        stream_valid = 1'b0;
        stream_data = '0;
        stream_error = 1'b0;

        repeat (5) @(negedge clk);

        assert (busy === 1'b0)
            else $fatal(1, "Busy must be low on reset");
        
        assert (done === 1'b0)
            else $fatal(1, "Done must be low on reset");

        assert (error === 1'b0)
            else $fatal(1, "Error must be low on reset");

        assert (awvalid === 1'b0)
            else $fatal(1, "AWVALID must be low on reset");
        
        assert (wvalid === 1'b0)
            else $fatal(1, "WVALID must be low on reset");
        
        assert (bready === 1'b0)
            else $fatal(1, "BREADY must be low on reset");
        
        assert (stream_ready === 1'b0)
            else $fatal(1, "stream_ready must be low on reset");
        
        rstn = 1'b1;
    endtask

    task automatic start_transfer(
        input logic [31:0] addr,
        input logic [31:0] num_bytes
    );
        @(negedge clk);

        assert (busy === 1'b0)
            else $fatal(1, "Transfer cannot start while the write engine is busy");
        
        start = 1'b1;
        dst_addr = addr;
        length = num_bytes;

        @(negedge clk);
        start = 1'b0;
        assert (busy === 1'b1)
            else $fatal(1, "DMA Engine must assert busy after accepting a transfer");
        
        assert (awvalid === 1'b1)
            else $fatal(1, "AWVALID must be asserted after start");
    endtask

    function automatic logic [3:0] calc_wstrb(
        input logic [31:0] addr,
        input logic [31:0] num_bytes,
        input int unsigned beat_idx
    );
        logic [3:0] exp_wstrb;
        int offset;
        offset = addr % 4;

        for (int i = 0; i < 4; ++i)
            exp_wstrb[i] = ((beat_idx * 4 + i) >= offset) &&
                           ((beat_idx * 4 + i) <= (offset + num_bytes - 1));
        
        return exp_wstrb;
    endfunction

    task automatic check_transfer(
        input logic [31:0] addr,
        input logic [31:0] num_bytes,
        input int unsigned expected_bursts[],
        input int error_beat = -1,
        input bit random_stall = 1'b0
    );
        int unsigned bursts;
        logic [31:0] exp_awaddr;
        int unsigned expected_beats;
        int unsigned sent_beats;
        int unsigned completed_bursts;
        int unsigned burst_beat_idx;
        int unsigned received_responses;

        bit handshake;
        bit beat_error;
        bit burst_error;
        bit exp_error;
        bit exp_next_awvalid;

        logic [31:0] expected_mem[];
        logic [31:0] aligned_addr;
        logic [31:0] curr_addr;
        logic [3:0] exp_wstrb;
        logic [1:0] expected_responses[$];
        logic [1:0] exp_bresp;

        bursts = 0;
        exp_awaddr = addr;

        completed_bursts = 0;
        burst_beat_idx = 0;
        received_responses = 0;

        expected_beats = (num_bytes + (addr % 4) + 3) / 4;
        sent_beats = 0;

        burst_error = 1'b0;
        exp_error = 1'b0;
        stream_valid = 1'b0;

        aligned_addr = (addr / 4) * 4;
        expected_mem = new[expected_beats];

        for (int i = 0; i < expected_beats; ++i)
            expected_mem[i] = mem_model.peek_word(aligned_addr + i * 4);

        while (received_responses < expected_bursts.size()) begin
            if (!stream_valid && sent_beats < expected_beats) begin
                stream_valid = random_stall ? ($urandom_range(3, 0) != 0) : 1'b1;
                stream_data = $urandom();
                stream_error = (sent_beats == error_beat);
            end

            @(posedge clk);

            exp_next_awvalid = 1'b0;

            assert (wvalid === (stream_valid && (bursts > completed_bursts)))
                else $fatal(1, "Incorrect WVALID assertion");

            assert ((wvalid && wready) === (stream_valid && stream_ready))
                else $fatal(1, "Stream and W handshakes do not match");

            if (awvalid && awready) begin
                assert (bursts < expected_bursts.size())
                    else $fatal(1, "Too many AW requests");

                assert (awaddr === exp_awaddr)
                    else $fatal(1, "Incorrect AWADDR, expected %0h got %0h",
                                exp_awaddr, awaddr);

                assert ((int'(awlen) + 1) === expected_bursts[bursts])
                    else $fatal(1, "Incorrect AWLEN, expected %0d got %0d",
                                expected_bursts[bursts] - 1, awlen);

                assert (awsize === 3'b010 && awburst === 2'b01 && awid === '0)
                    else $fatal(1, "Incorrect AW attributes");

                exp_awaddr = (exp_awaddr / 4) * 4 + expected_bursts[bursts] * 4;
                bursts++;
            end

            if (bvalid && bready) begin
                assert (expected_responses.size() != 0)
                    else $fatal(1, "Unexpected B response");

                exp_bresp = expected_responses.pop_front();

                assert (bid === '0)
                    else $fatal(1, "Incorrect BID");

                assert (bresp === exp_bresp)
                    else $fatal(1, "Incorrect BRESP, expected %0b got %0b",
                                exp_bresp, bresp);

                if (exp_bresp != OKAY)
                    exp_error = 1'b1;

                received_responses++;
            end

            if (wvalid && wready) begin
                assert (sent_beats < expected_beats)
                    else $fatal(1, "Too many W beats");

                assert (completed_bursts < expected_bursts.size())
                    else $fatal(1, "Too many completed bursts");

                exp_wstrb = stream_error ? 4'b0000 :
                            calc_wstrb(addr, num_bytes, sent_beats);

                assert (wdata === stream_data)
                    else $fatal(1, "Incorrect WDATA");

                assert (wstrb === exp_wstrb)
                    else $fatal(1, "Incorrect WSTRB, expected %0b got %0b",
                                exp_wstrb, wstrb);

                beat_error = 1'b0;

                for (int i = 0; i < 4; ++i) begin
                    curr_addr = aligned_addr + sent_beats * 4 + i;

                    if (exp_wstrb[i] &&
                        ((curr_addr >= MEM_BYTES) ||
                        (ERR_ENABLE && curr_addr >= ERR_LO && curr_addr <= ERR_HI)))
                        beat_error = 1'b1;
                end

                if (!beat_error) begin
                    for (int i = 0; i < 4; ++i) begin
                        if (exp_wstrb[i])
                            expected_mem[sent_beats][i*8 +: 8] =
                                stream_data[i*8 +: 8];
                    end
                end

                if (beat_error)
                    burst_error = 1'b1;

                if (stream_error)
                    exp_error = 1'b1;

                if (burst_beat_idx === (expected_bursts[completed_bursts] - 1)) begin
                    assert (wlast === 1'b1)
                        else $fatal(1, "WLAST incorrectly deasserted");

                    expected_responses.push_back(burst_error ? SLVERR : OKAY);

                    burst_error = 1'b0;
                    burst_beat_idx = 0;
                    completed_bursts++;

                    if (completed_bursts < expected_bursts.size())
                        exp_next_awvalid = 1'b1;
                end else begin
                    assert (wlast === 1'b0)
                        else $fatal(1, "WLAST incorrectly asserted");

                    burst_beat_idx++;
                end
            end

            handshake = stream_valid && stream_ready;

            if (handshake)
                sent_beats++;

            @(negedge clk);

            if (handshake)
                stream_valid = 1'b0;

            if (exp_next_awvalid)
                assert (awvalid === 1'b1)
                    else $fatal(1, "AWVALID not asserted after nonfinal burst");

            assert (error === exp_error)
                else $fatal(1, "Incorrect error status");

            assert (done === (received_responses == expected_bursts.size()))
                else $fatal(1, "Incorrect done status");

            assert (busy === (received_responses < expected_bursts.size()))
                else $fatal(1, "Incorrect busy status");
        end

        assert (bursts == expected_bursts.size())
            else $fatal(1, "Incorrect number of AW requests");

        assert (completed_bursts == expected_bursts.size())
            else $fatal(1, "Incorrect number of completed bursts");

        assert (sent_beats == expected_beats)
            else $fatal(1, "Incorrect number of transmitted beats");

        assert (expected_responses.size() == 0)
            else $fatal(1, "Outstanding B responses remain");

        for (int i = 0; i < expected_beats; ++i) begin
            assert (mem_model.peek_word(aligned_addr + i * 4) === expected_mem[i])
                else $fatal(1, "Memory mismatch at %0h, expected %0h got %0h",
                            aligned_addr + i * 4,
                            expected_mem[i],
                            mem_model.peek_word(aligned_addr + i * 4));
        end

        stream_valid = 1'b0;
        stream_error = 1'b0;

        @(posedge clk);
        @(negedge clk);

        assert (done === 1'b0)
            else $fatal(1, "Done must be a one-cycle pulse");

        $display("Transfer passed: addr=%0h, bytes=%0d, bursts=%0d, error=%0b",
                addr, num_bytes, bursts, exp_error);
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

        arvalid = 1'b0;
        arid = '0;
        araddr = '0;
        arlen = '0;
        arsize = '0;
        arburst = '0;
        rready = 1'b0;

        reset_dut();
        mem_model.fill_random(32'h0, MEM_BYTES);

        $display("Test 1: Single beat");
        start_transfer(32'h1000, 4);
        check_transfer(32'h1000, 4, '{1});

        $display("Test 2: Single burst");
        start_transfer(32'h1000, 32);
        check_transfer(32'h1000, 32, '{8});

        $display("Test 3: Multiple bursts");
        start_transfer(32'h1000, 160);
        check_transfer(32'h1000, 160, '{16, 16, 8});

        $display("Test 4: Unaligned transfer");
        start_transfer(32'h1001, 9);
        check_transfer(32'h1001, 9, '{3});

        $display("Test 5: 4KB boundary crossing");
        start_transfer(32'h0FF1, 64);
        check_transfer(32'h0FF1, 64, '{4, 13});

        $display("Test 6: Random stream stalls");
        start_transfer(32'h2000, 256);
        check_transfer(32'h2000, 256, '{16, 16, 16, 16}, -1, 1'b1);

        $display("Test 7: Stream error");
        start_transfer(32'h2000, 32);
        check_transfer(32'h2000, 32, '{8}, 3);

        $display("Test 8: Recovery after stream error");
        start_transfer(32'h2000, 32);
        check_transfer(32'h2000, 32, '{8});

        if (ERR_ENABLE) begin
            $display("Test 9: Memory access error");
            start_transfer(32'h0000, 16);
            check_transfer(32'h0000, 16, '{4});

            $display("Test 10: Recovery after memory access error");
            start_transfer(32'h2000, 32);
            check_transfer(32'h2000, 32, '{8});
        end

        repeat (100) begin
            logic [31:0] addr, num_bytes;
            burst_queue expected_bursts;

            addr = $urandom_range(MEM_BYTES - 1024, 0);
            num_bytes = $urandom_range(1024, 1);

            expected_bursts = calc_expected_bursts(addr, num_bytes);

            start_transfer(addr, num_bytes);
            check_transfer(addr, num_bytes, expected_bursts, -1, 1'b1);
        end

        $finish;
    end

    initial begin
        repeat (500_000) @(posedge clk);
        $fatal(1, "TIMEOUT after 500,000 cycles");
    end
endmodule
