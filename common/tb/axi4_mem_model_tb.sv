module axi4_mem_model_tb #(
    parameter bit RANDOM_LATENCY = 0,
    parameter bit ERR_ENABLE = 0
);
    localparam ADDR_W = 32;
    localparam DATA_W = 32;
    localparam ID_W = 4;
    localparam MEM_BYTES = 65536;
    localparam BYTE_LANES = DATA_W / 8;

    localparam MAX_READY_DELAY = RANDOM_LATENCY ? 5 : 0;
    localparam MAX_RESP_DELAY = RANDOM_LATENCY ? 5 : 0;

    localparam logic [1:0] OKAY = 2'b00;
    localparam logic [1:0] SLVERR = 2'b10;

    logic clk;
    logic rstn;

    always #5 clk = ~clk;

    // AW channel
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

    axi4_mem_model #(
        .ADDR_W(ADDR_W),
        .DATA_W(DATA_W),
        .ID_W(ID_W),
        .MEM_BYTES(MEM_BYTES),
        .MAX_READY_DELAY(MAX_READY_DELAY),
        .MAX_RESP_DELAY(MAX_RESP_DELAY),
        .ERR_ENABLE(ERR_ENABLE),
        .ERR_LO('h0004),
        .ERR_HI('h0008)
    ) dut (.*);

    task automatic send_aw(
        input logic [ID_W-1:0] id,
        input logic [ADDR_W-1:0] addr,
        input logic [7:0] len,
        input logic [2:0] size,
        input logic [1:0] burst = 2'b01
    );
        @(negedge clk);
        awid = id;
        awaddr = addr;
        awlen = len;
        awsize = size;
        awburst = burst;
        awvalid = 1'b1;

        do begin
            @(posedge clk);
        end while (!awready);

        @(negedge clk); awvalid = 1'b0;
    endtask

    task automatic send_w(
        input logic [DATA_W-1:0] data,
        input logic [BYTE_LANES-1:0] strb,
        input logic last
    );
        @(negedge clk);
        wdata = data;
        wstrb = strb;
        wlast = last;
        wvalid = 1'b1;

        do begin
            @(posedge clk);
        end while (!wready);

        @(negedge clk); wvalid = 1'b0;
    endtask

    task automatic recv_b(
        output logic [ID_W-1:0] id,
        output logic [1:0] resp
    );
        @(negedge clk);
        bready = 1'b1;

        do begin
            @(posedge clk);
        end while (!bvalid);

        id = bid;
        resp = bresp;

        @(negedge clk); bready = 1'b0;
    endtask

    task automatic send_ar(
        input logic [ID_W-1:0] id,
        input logic [ADDR_W-1:0] addr,
        input logic [7:0] len,
        input logic [2:0] size,
        input logic [1:0] burst = 2'b01
    );
        @(negedge clk);
        arid = id;
        araddr = addr;
        arlen = len;
        arsize = size;
        arburst = burst;
        arvalid = 1'b1;

        do begin
            @(posedge clk);
        end while (!arready);

        @(negedge clk); arvalid = 1'b0;
    endtask

    task automatic recv_r(
        output logic [ID_W-1:0] id,
        output logic [DATA_W-1:0] data,
        output logic [1:0] resp,
        output logic last
    );
        @(negedge clk); rready = 1'b1;

        do begin
            @(posedge clk);
        end while (!rvalid);

        id = rid;
        data = rdata;
        resp = rresp;
        last = rlast;

        @(negedge clk); rready = 1'b0;
    endtask

    task automatic test_reset();
        rstn = 1'b0;
        @(negedge clk);

        repeat (3) @(posedge clk);
        @(negedge clk);

        assert (awready === 1'b0)
            else $fatal(1, "AWREADY must be low during reset");
        
        assert (wready === 1'b0)
            else $fatal(1, "WREADY must be low during reset");
        
        assert (arready === 1'b0)
            else $fatal(1, "ARREADY must be low during reset");
        
        assert (bvalid === 1'b0)
            else $fatal(1, "BVALID must be low during reset");
        
        assert (rvalid === 1'b0)
            else $fatal(1, "RVALID must be low during reset");
        
        rstn = 1'b1;
    endtask

    task automatic test_write();
        logic [ID_W-1:0] id;
        logic [ADDR_W-1:0] addr;
        logic [7:0] len;
        logic [2:0] size;

        logic [DATA_W-1:0] data;
        logic [BYTE_LANES-1:0] strb;
        logic last;

        logic [ID_W-1:0] resp_id;
        logic [1:0] resp;

        id = ID_W'(3);
        addr = 32'h1000;
        len = 8'b0;
        size = 3'd2;

        data = 32'h12345678;
        strb = '1;
        last = 1'b1;

        fork
            send_aw(id, addr, len, size);
            send_w(data, strb, last);
        join

        recv_b(resp_id, resp);
        
        assert (resp_id === ID_W'(3))
            else $fatal(1, "Incorrect response ID, expected 3 got %0d", resp_id);
        
        assert (resp === OKAY)
            else $fatal(1, "Incorrect response, expected OKAY (00) got %0b", resp);
        
        assert (dut.peek_word(addr) === data)
            else $fatal(1, "Incorrect memory contents, expected %h got %h",
                        data, dut.peek_word(addr));
        
        // Two-beat INCR burst
        id = ID_W'(4);
        addr = 32'h2000;
        len = 8'd1;
        size = 3'd2;

        fork
            send_aw(id, addr, len, size);
            begin
                send_w(32'hAABBCCDD, '1, 1'b0);
                send_w(32'h11223344, '1, 1'b1);
            end
        join

        recv_b(resp_id, resp);

        assert (resp_id === id)
            else $fatal(1, "Incorrect response ID");

        assert (resp === OKAY)
            else $fatal(1, "Expected OKAY response");

        assert (dut.peek_word(addr) === 32'hAABBCCDD)
            else $fatal(1, "Incorrect first beat contents");

        assert (dut.peek_word(addr + 4) === 32'h11223344)
            else $fatal(1, "Incorrect second beat contents");

        $display("Two-beat write burst passed");

        // 16-beat INCR burst
        id = ID_W'(5);
        addr = 32'h3000;
        len = 8'd15;
        size = 3'd2;

        fork
            send_aw(id, addr, len, size);
            begin
                for (int i = 0; i < 16; ++i) begin
                    send_w({BYTE_LANES{8'(i)}}, '1, i == 15);
                end
            end
        join

        recv_b(resp_id, resp);

        assert (resp_id === id)
            else $fatal(1, "Incorrect response ID");

        assert (resp === OKAY)
            else $fatal(1, "Expected OKAY response");

        for (int i = 0; i < 16; ++i) begin
            assert (dut.peek_word(addr + i * BYTE_LANES) === {BYTE_LANES{8'(i)}})
                else $fatal(1, "Incorrect contents for beat %0d", i);
        end
        
        $display("16-beat write burst passed");

        // 256 beat INCR burst
        id = ID_W'(6);
        addr = 32'h4000;
        len = 8'd255;
        size = 3'd2;

        fork
            send_aw(id, addr, len, size);
            begin
                for (int i = 0; i < 256; ++i) begin
                    send_w({BYTE_LANES{8'(i)}}, '1, i == 255);
                end
            end
        join

        recv_b(resp_id, resp);

        assert (resp_id === id)
            else $fatal(1, "Incorrect response ID");

        assert (resp === OKAY)
            else $fatal(1, "Expected OKAY response");

        for (int i = 0; i < 256; ++i) begin
            assert (dut.peek_word(addr + i * BYTE_LANES) === {BYTE_LANES{8'(i)}})
                else $fatal(1, "Incorrect contents for beat %0d", i);
        end

        $display("256-beat write burst passed");

        // Partial & zero WSTRB
        id = ID_W'(7);
        addr = 32'h5000;
        len = 8'd3;
        size = 3'($clog2(BYTE_LANES));

        begin
            logic [BYTE_LANES-1:0] strobes [4];
            logic [DATA_W-1:0] expected;

            strobes[0] = BYTE_LANES'('h9);
            strobes[1] = BYTE_LANES'('h6);
            strobes[2] = BYTE_LANES'('h8);
            strobes[3] = '0;

            fork
                send_aw(id, addr, len, size);
                begin
                    for (int i = 0; i < 4; ++i) begin
                        send_w({BYTE_LANES{8'(i + 1)}}, strobes[i], i == 3);
                    end
                end
            join

            recv_b(resp_id, resp);

            assert (resp_id === id)
                else $fatal(1, "Incorrect response ID");

            assert (resp === OKAY)
                else $fatal(1, "Expected OKAY response");

            for (int i = 0; i < 4; ++i) begin
                for (int j = 0; j < BYTE_LANES; ++j) begin
                    expected[j*8 +: 8] = strobes[i][j] ? 8'(i + 1) : 8'h00;
                end

                assert (dut.peek_word(addr + i * BYTE_LANES) === expected)
                    else $fatal(1, "Incorrect contents for beat %0d", i);
            end
        end

        $display("Partial and zero WSTRB test passed");

        // Narrow aligned transfers
        id = ID_W'(8);
        addr = 32'h6000;
        len = 8'd255;
        size = 3'd0;

        fork
            send_aw(id, addr, len, size);
            begin
                for (int i = 0; i < 256; ++i) begin
                    send_w({BYTE_LANES{8'(i)}}, BYTE_LANES'(1) << (i % BYTE_LANES), i == 255);
                end
            end
        join

        recv_b(resp_id, resp);

        assert (resp_id === id)
            else $fatal(1, "Incorrect response ID");

        assert (resp === OKAY)
            else $fatal(1, "Expected OKAY response");

        for (int i = 0; i < 256; ++i) begin
            assert (dut.peek_byte(addr + i) === 8'(i))
                else $fatal(1, "Incorrect byte at beat %0d", i);
        end

        $display("Narrow byte transfer test passed");

        // Narrow aligned half-word transfers
        id = ID_W'(9);
        addr = 32'h7000;
        len = 8'd255;
        size = 3'd1;

        fork
            send_aw(id, addr, len, size);
            begin
                for (int i = 0; i < 256; ++i) begin
                    send_w({BYTE_LANES{8'(i)}}, BYTE_LANES'(3) << ((i * 2) % BYTE_LANES), i == 255);
                end
            end
        join

        recv_b(resp_id, resp);

        assert (resp_id === id)
            else $fatal(1, "Incorrect response ID");

        assert (resp === OKAY)
            else $fatal(1, "Expected OKAY response");

        for (int i = 0; i < 512; ++i) begin
            assert (dut.peek_byte(addr + i) === 8'(i / 2))
                else $fatal(1, "Incorrect byte at beat %0d", i);
        end

        $display("Narrow half-word transfer test passed");

        // Unaligned full-width burst
        id = ID_W'(10);
        addr = 32'h8001;
        len = 8'd3;
        size = 3'd2;

        fork
            send_aw(id, addr, len, size);
            begin
                send_w(32'h11111111, 4'b1110, 0);
                send_w(32'h22222222, 4'b1111, 0);
                send_w(32'h33333333, 4'b1111, 0);
                send_w(32'h44444444, 4'b1111, 1);
            end
        join

        recv_b(resp_id, resp);

        assert (resp_id === id)
            else $fatal(1, "Incorrect response ID");

        assert (resp === OKAY)
            else $fatal(1, "Expected OKAY response");

        assert (dut.peek_word(32'h8000) === 32'h11111100)
            else $fatal(1, "Incorrect first beat contents");

        assert (dut.peek_word(32'h8004) === 32'h22222222)
            else $fatal(1, "Incorrect second beat contents");

        assert (dut.peek_word(32'h8008) === 32'h33333333)
            else $fatal(1, "Incorrect third beat contents");

        assert (dut.peek_word(32'h800C) === 32'h44444444)
            else $fatal(1, "Incorrect fourth beat contents");

        $display("Unaligned full-width burst passed");

        // Unaligned halfword burst
        id = ID_W'(11);
        addr = 32'h9001;
        len = 8'd3;
        size = 3'd1;

        fork
            send_aw(id, addr, len, size);
            begin
                send_w(32'h11111111, 4'b0010, 0);
                send_w(32'h22222222, 4'b1100, 0);
                send_w(32'h33333333, 4'b0011, 0);
                send_w(32'h44444444, 4'b1100, 1);
            end
        join

        recv_b(resp_id, resp);

        assert (resp_id === id)
            else $fatal(1, "Incorrect response ID");

        assert (resp === OKAY)
            else $fatal(1, "Expected OKAY response");

        assert (dut.peek_word(32'h9000) === 32'h22221100)
            else $fatal(1, "Incorrect first word contents");

        assert (dut.peek_word(32'h9004) === 32'h44443333)
            else $fatal(1, "Incorrect second word contents");

        $display("Unaligned halfword burst passed");

        // AW before W
        id = ID_W'(12);
        addr = 32'hA000;
        len = 8'd1;
        size = 3'd2;

        send_aw(id, addr, len, size);

        repeat (10) @(negedge clk);

        assert (bvalid === 1'b0)
            else $fatal(1, "BVALID asserted before receiving W");

        send_w(32'hAABBCCDD, '1, 1'b0);
        assert (bvalid === 1'b0)
            else $fatal(1, "BVALID asserted before receiving last W beat");
        
        send_w(32'h11223344, '1, 1'b1);

        recv_b(resp_id, resp);

        assert (resp_id === id)
            else $fatal(1, "Incorrect response ID");

        assert (resp === OKAY)
            else $fatal(1, "Expected OKAY response");

        assert (dut.peek_word(addr) === 32'hAABBCCDD)
            else $fatal(1, "Incorrect memory contents");
        
        assert (dut.peek_word(addr + BYTE_LANES) === 32'h11223344)
            else $fatal(1, "Incorrect memory contents");

        $display("AW before W passed");

        // W before AW
        id = ID_W'(13);
        addr = 32'hB000;
        len = 8'd0;
        size = 3'd2;

        fork
            send_w(32'h11223344, '1, 1'b1);

            begin
                repeat (10) begin
                    @(posedge clk);

                    assert (wready === 1'b0)
                        else $fatal(1, "WREADY asserted before receiving AW");

                    assert (bvalid === 1'b0)
                        else $fatal(1, "Premature BVALID");
                end

                send_aw(id, addr, len, size);
            end
        join

        recv_b(resp_id, resp);

        assert (resp_id === id)
            else $fatal(1, "Incorrect response ID");

        assert (resp === OKAY)
            else $fatal(1, "Expected OKAY response");

        assert (dut.peek_word(addr) === 32'h11223344)
            else $fatal(1, "Incorrect memory contents");

        $display("W before AW passed");

        // B channel backpressure
        id = ID_W'(14);
        addr = 32'hC000;
        len = 8'd0;
        size = 3'd2;

        fork
            send_aw(id, addr, len, size);
            send_w(32'hAAAAAAAA, '1, 1'b1);
        join

        wait (bvalid === 1'b1);

        repeat (10) begin
            @(negedge clk);

            assert (bvalid === 1'b1)
                else $fatal(1, "BVALID dropped during backpressure");

            assert (bid === id)
                else $fatal(1, "BID incorrect during backpressure");

            assert (bresp === OKAY)
                else $fatal(1, "BRESP incorrect during backpressure");
        end

        recv_b(resp_id, resp);

        assert (resp_id === id)
            else $fatal(1, "Incorrect response ID");

        assert (resp === OKAY)
            else $fatal(1, "Expected OKAY response");

        assert (dut.peek_word(addr) === 32'hAAAAAAAA)
            else $fatal(1, "Incorrect memory contents");

        $display("B channel backpressure passed");

        // Multiple outstanding writes
        addr = 32'hD000;
        len = 8'd0;
        size = 3'd2;

        // Fill outstanding transaction capacity
        for (int i = 0; i < 4; ++i) begin
            send_aw(ID_W'(i), addr + i * BYTE_LANES, len, size);
        end

        assert (awready === 1'b0)
            else $fatal(1, "AWREADY asserted at maximum capacity");

        // Complete the first write without accepting its response
        send_w(32'h11111111, '1, 1'b1);

        wait (bvalid === 1'b1);

        assert (awready === 1'b0)
            else $fatal(1, "Capacity released before B handshake");

        // Accept the first response
        recv_b(resp_id, resp);

        assert (resp_id === ID_W'(0))
            else $fatal(1, "Incorrect response ordering");

        assert (resp === OKAY)
            else $fatal(1, "Expected OKAY response");

        wait (awready);

        // Submit another request using the newly available slot
        send_aw(ID_W'(4), addr + 4 * BYTE_LANES, len, size);

        assert (awready === 1'b0)
            else $fatal(1, "AWREADY asserted at maximum capacity");

        // Complete the remaining four writes
        for (int i = 1; i < 5; ++i) begin
            send_w({BYTE_LANES{8'(i + 1)}}, '1, 1'b1);

            recv_b(resp_id, resp);

            assert (resp_id === ID_W'(i))
                else $fatal(1, "Incorrect response ordering");

            assert (resp === OKAY)
                else $fatal(1, "Expected OKAY response");
        end

        // Verify all five writes
        assert (dut.peek_word(addr) === 32'h11111111)
            else $fatal(1, "Incorrect first transaction contents");

        for (int i = 1; i < 5; ++i) begin
            assert (dut.peek_word(addr + i * BYTE_LANES) ===
                    {BYTE_LANES{8'(i + 1)}})
                else $fatal(1, "Incorrect contents for transaction %0d", i);
        end

        $display("Multiple outstanding writes passed");
    endtask

    task automatic test_read();
        logic [ID_W-1:0] id;
        logic [ADDR_W-1:0] addr;
        logic [7:0] len;
        logic [2:0] size;

        logic [DATA_W-1:0] exp_data;
        logic [DATA_W-1:0] data;
        logic last;

        logic [ID_W-1:0] resp_id;
        logic [1:0] resp;

        id = ID_W'(3);
        addr = 32'h1000;
        len = 8'b0;
        size = 3'd2;

        exp_data = 32'h12345678;
        dut.poke_word(addr, exp_data);

        send_ar(id, addr, len, size);
        recv_r(resp_id, data, resp, last);
        
        assert (resp_id === ID_W'(3))
            else $fatal(1, "Incorrect response ID, expected 3 got %0d", resp_id);
        
        assert (resp === OKAY)
            else $fatal(1, "Incorrect response, expected OKAY (00) got %0b", resp);
        
        assert (data === 32'h12345678)
            else $fatal(1, "Incorrect data, expected %0h, got %0h", exp_data, data);
        
        assert (last === 1'b1)
            else $fatal(1, "Incorrect last bit, expected 1, got %0b", last);
        
        // Two-beat INCR burst
        id = ID_W'(4);
        addr = 32'h2000;
        len = 8'd1;
        size = 3'd2;

        dut.poke_word(addr, 32'hAAAAAAAA);
        dut.poke_word(addr + BYTE_LANES, 32'hBBBBBBBB);

        send_ar(id, addr, len, size);
        for (int i = 0; i < 2; ++i) begin
            recv_r(resp_id, data, resp, last);

            exp_data = (i == 0) ? 32'hAAAAAAAA : 32'hBBBBBBBB;

            assert (resp_id === id)
                else $fatal(1, "Incorrect response ID");

            assert (resp === OKAY)
                else $fatal(1, "Expected OKAY response");

            assert (data === exp_data)
                else $fatal(1, "Incorrect data at beat %0d", i);

            assert (last === (i == 1))
                else $fatal(1, "Incorrect RLAST at beat %0d", i);
        end

        $display("Two-beat write burst passed");

        // 16-beat INCR burst
        id = ID_W'(5);
        addr = 32'h3000;
        len = 8'd15;
        size = 3'd2;

        for (int i = 0; i < 16; ++i) begin
            dut.poke_word(addr + i * BYTE_LANES, {BYTE_LANES{8'(i)}});
        end

        send_ar(id, addr, len, size);
        
        for (int i = 0; i < 16; ++i) begin
            exp_data = {BYTE_LANES{8'(i)}};
            recv_r(resp_id, data, resp, last);

            assert (resp_id === id)
                else $fatal(1, "Incorrect response ID, expected %0d got %0d", id, resp_id);
            
            assert (resp === OKAY)
                else $fatal(1, "Incorrect response, expected OKAY (00) got %0b", resp);
            
            assert (data === {BYTE_LANES{8'(i)}})
                else $fatal(1, "Incorrect data, expected %0h, got %0h", exp_data, data);
            
            assert (last === (i == 15))
                else $fatal(1, "Incorrect last bit, expected 1, got %0b", last);
        end
        
        $display("16-beat read burst passed");

        // 256 beat INCR burst
        id = ID_W'(6);
        addr = 32'h4000;
        len = 8'd255;
        size = 3'd2;

        for (int i = 0; i < 256; ++i) begin
            dut.poke_word(addr + i * BYTE_LANES, {BYTE_LANES{8'(i)}});
        end

        send_ar(id, addr, len, size);
        
        for (int i = 0; i < 256; ++i) begin
            exp_data = {BYTE_LANES{8'(i)}};
            recv_r(resp_id, data, resp, last);

            assert (resp_id === id)
                else $fatal(1, "Incorrect response ID, expected %0d got %0d", id, resp_id);
            
            assert (resp === OKAY)
                else $fatal(1, "Incorrect response, expected OKAY (00) got %0b", resp);
            
            assert (data === {BYTE_LANES{8'(i)}})
                else $fatal(1, "Incorrect data, expected %0h, got %0h", exp_data, data);
            
            assert (last === (i == 255))
                else $fatal(1, "Incorrect last bit, expected 1, got %0b", last);
        end

        $display("256-beat read burst passed");

        // aligned narrow byte reads
        id = ID_W'(8);
        addr = 32'h6000;
        len = 8'd255;
        size = 3'd0;

        for (int i = 0; i < 256; ++i) begin
            dut.poke_byte(addr + i, 8'(i));
        end

        send_ar(id, addr, len, size);
        
        for (int i = 0; i < 256; ++i) begin
            exp_data = '0;
            exp_data[(i % BYTE_LANES)*8 +: 8] = 8'(i);
            
            recv_r(resp_id, data, resp, last);

            assert (resp_id === id)
                else $fatal(1, "Incorrect response ID, expected %0d got %0d", id, resp_id);
            
            assert (resp === OKAY)
                else $fatal(1, "Incorrect response, expected OKAY (00) got %0b", resp);
            
            assert (data === exp_data)
                else $fatal(1, "Incorrect data, expected %0h, got %0h", exp_data, data);
            
            assert (last === (i == 255))
                else $fatal(1, "Incorrect last bit, expected 1, got %0b", last);
        end

        $display("Aligned narrow byte reads test passed");

        // aligned narrow half-word reads
        id = ID_W'(9);
        addr = 32'h7000;
        len = 8'd255;
        size = 3'd1;

        for (int i = 0; i < 512; ++i) begin
            dut.poke_byte(addr + i, 8'(i / 2));
        end

        send_ar(id, addr, len, size);
        
        for (int i = 0; i < 256; ++i) begin
            exp_data = '0;
            exp_data[((i * 2) % BYTE_LANES)*8 +: 16] = {2{8'(i)}};
            
            recv_r(resp_id, data, resp, last);

            assert (resp_id === id)
                else $fatal(1, "Incorrect response ID, expected %0d got %0d", id, resp_id);
            
            assert (resp === OKAY)
                else $fatal(1, "Incorrect response, expected OKAY (00) got %0b", resp);
            
            assert (data === exp_data)
                else $fatal(1, "Incorrect data, expected %0h, got %0h", exp_data, data);
            
            assert (last === (i == 255))
                else $fatal(1, "Incorrect last bit, expected 1, got %0b", last);
        end

        $display("Aligned narrow half-word reads test passed");

        // Unaligned full-width read
        id = ID_W'(10);
        addr = 32'h8001;
        len = 8'd3;
        size = 3'd2;

        dut.poke_word(32'h8000, 32'h11111111);
        dut.poke_word(32'h8004, 32'h22222222);
        dut.poke_word(32'h8008, 32'h33333333);
        dut.poke_word(32'h800C, 32'h44444444);

        send_ar(id, addr, len, size);

        for (int i = 0; i < 4; ++i) begin
            recv_r(resp_id, data, resp, last);

            case (i)
                0: exp_data = 32'h11111100;
                1: exp_data = 32'h22222222;
                2: exp_data = 32'h33333333;
                3: exp_data = 32'h44444444;
            endcase

            assert (resp_id === id)
                else $fatal(1, "Incorrect response ID");

            assert (resp === OKAY)
                else $fatal(1, "Expected OKAY response");

            assert (data === exp_data)
                else $fatal(1, "Beat %0d: expected %h, got %h",
                            i, exp_data, data);

            assert (last === (i == 3))
                else $fatal(1, "Incorrect RLAST at beat %0d", i);
        end

        $display("Unaligned full-width read test passed");

        // Unaligned halfword read
        id = ID_W'(11);
        addr = 32'h9001;
        len = 8'd3;
        size = 3'd1;

        dut.poke_word(32'h9000, 32'h22221111);
        dut.poke_word(32'h9004, 32'h44443333);

        send_ar(id, addr, len, size);

        for (int i = 0; i < 4; ++i) begin
            recv_r(resp_id, data, resp, last);

            case (i)
                0: exp_data = 32'h00001100;
                1: exp_data = 32'h22220000;
                2: exp_data = 32'h00003333;
                3: exp_data = 32'h44440000;
            endcase

            assert (resp_id === id)
                else $fatal(1, "Incorrect response ID");

            assert (resp === OKAY)
                else $fatal(1, "Expected OKAY response");

            assert (data === exp_data)
                else $fatal(1, "Beat %0d: expected %h, got %h",
                            i, exp_data, data);

            assert (last === (i == 3))
                else $fatal(1, "Incorrect RLAST at beat %0d", i);
        end

        $display("Unaligned half-word read test passed");

        // R channel backpressure
        id = ID_W'(14);
        addr = 32'hC000;
        len = 8'd0;
        size = 3'd2;

        exp_data = 32'hAAAAAAAA;
        dut.poke_word(addr, exp_data);
        
        rready = 1'b0;
        send_ar(id, addr, len, size);

        wait (rvalid === 1'b1);

        repeat (10) begin
            @(negedge clk);

            assert (rvalid === 1'b1)
                else $fatal(1, "RVALID dropped during backpressure");

            assert (rid === id)
                else $fatal(1, "RID incorrect during backpressure");

            assert (rresp === OKAY)
                else $fatal(1, "RRESP incorrect during backpressure");
            
            assert (rdata === exp_data)
                else $fatal("RDATA incorrect during backpressure");
            
            assert (rlast === 1'b1)
                else $fatal("RLAST incorrect during backpressure");
        end

        recv_r(resp_id, data, resp, last);

        assert (resp_id === id)
            else $fatal(1, "Incorrect response ID");

        assert (resp === OKAY)
            else $fatal(1, "Expected OKAY response");

        assert (data === exp_data)
            else $fatal(1, "Expected data %h, got %h",
                        exp_data, data);

        assert (last === 1'b1)
            else $fatal(1, "Incorrect RLAST");

        $display("R channel backpressure passed");

        // Multiple outstanding reads
        addr = 32'hD000;
        len = 8'd0;
        size = 3'd2;

        for (int i = 0; i < 5; ++i) begin
            dut.poke_word(addr + i * BYTE_LANES, {BYTE_LANES{8'(i + 1)}});
        end

        rready = 1'b0;

        for (int i = 0; i < 4; ++i) begin
            send_ar(ID_W'(i), addr + i * BYTE_LANES, len, size);
        end

        assert (arready === 1'b0)
            else $fatal(1, "ARREADY asserted at maximum capacity");

        recv_r(resp_id, data, resp, last);

        assert (resp_id === ID_W'(0))
            else $fatal(1, "Incorrect response ID");

        assert (resp === OKAY)
            else $fatal(1, "Expected OKAY response");

        assert (data === {BYTE_LANES{8'd1}})
            else $fatal(1, "Incorrect data for first transaction");

        assert (last === 1'b1)
            else $fatal(1, "Incorrect RLAST");

        wait (arready)

        send_ar(ID_W'(4), addr + 4 * BYTE_LANES, len, size);

        assert (arready === 1'b0)
            else $fatal(1, "ARREADY asserted at maximum capacity");

        for (int i = 1; i < 5; ++i) begin
            recv_r(resp_id, data, resp, last);

            exp_data = {BYTE_LANES{8'(i + 1)}};

            assert (resp_id === ID_W'(i))
                else $fatal(1, "Incorrect response ordering");

            assert (resp === OKAY)
                else $fatal(1, "Expected OKAY response");

            assert (data === exp_data)
                else $fatal(1, "Expected data %h, got %h",
                            exp_data, data);

            assert (last === 1'b1)
                else $fatal(1, "Incorrect RLAST");
        end

        $display("Multiple outstanding reads passed");
    endtask

    task automatic test_read_throughput();
        logic [ADDR_W-1:0] addr;
        logic [7:0] len;
        logic [2:0] size;

        logic [DATA_W-1:0] exp_data;

        addr = 32'hE000;
        len = 8'd3;
        size = 3'd2;

        for (int i = 0; i < 8; ++i) begin
            dut.poke_word(addr + i * BYTE_LANES, {BYTE_LANES{8'(i + 1)}});
        end

        rready = 1'b0;

        send_ar(ID_W'(1), addr, len, size);
        send_ar(ID_W'(2), addr + 4 * BYTE_LANES, len, size);

        wait (rvalid === 1'b1);

        @(negedge clk);
        rready = 1'b1;

        for (int i = 0; i < 8; ++i) begin
            @(posedge clk);
            exp_data = {BYTE_LANES{8'(i + 1)}};

            assert (rvalid === 1'b1)
                else $fatal(1, "Unexpected bubble at beat %0d", i);

            assert (rid === ((i < 4) ? ID_W'(1) : ID_W'(2)))
                else $fatal(1, "Incorrect RID at beat %0d", i);

            assert (rresp === OKAY)
                else $fatal(1, "Incorrect RRESP at beat %0d", i);

            assert (rdata === exp_data)
                else $fatal(1, "Beat %0d: expected %h, got %h",
                            i, exp_data, rdata);

            assert (rlast === ((i == 3) || (i == 7)))
                else $fatal(1, "Incorrect RLAST at beat %0d", i);
        end

        @(negedge clk);
        rready = 1'b0;

        assert (rvalid === 1'b0)
            else $fatal(1, "RVALID remained asserted after both bursts");

        $display("Bubble-free read throughput passed");
    endtask

    task automatic test_concurrent_rw();
        logic [ADDR_W-1:0] rd_addr, wr_addr;
        logic [ID_W-1:0] resp_id, read_id;
        logic [1:0] resp, read_resp;
        logic [DATA_W-1:0] data, exp_data;
        logic last;

        rd_addr = 32'h1000;
        wr_addr = 32'h2000;

        for (int i = 0; i < 16; ++i) begin
            dut.poke_word(rd_addr + i * BYTE_LANES, {BYTE_LANES{8'(i + 1)}});
        end

        fork
            begin
                fork
                    send_aw(ID_W'(1), wr_addr, 8'd15, 3'd2);
                    begin
                        for (int i = 0; i < 16; ++i) begin
                            send_w({BYTE_LANES{8'(i + 100)}},
                                '1, i == 15);
                        end
                    end
                join

                recv_b(resp_id, resp);

                assert (resp_id === ID_W'(1))
                    else $fatal(1, "Incorrect BID");

                assert (resp === OKAY)
                    else $fatal(1, "Expected OKAY BRESP");
            end

            begin
                send_ar(ID_W'(2), rd_addr, 8'd15, 3'd2);

                for (int i = 0; i < 16; ++i) begin
                    recv_r(read_id, data, read_resp, last);

                    exp_data = {BYTE_LANES{8'(i + 1)}};

                    assert (read_id === ID_W'(2))
                        else $fatal(1, "Incorrect RID");

                    assert (read_resp === OKAY)
                        else $fatal(1, "Expected OKAY RRESP");

                    assert (data === exp_data)
                        else $fatal(1, "Incorrect read data at beat %0d", i);

                    assert (last === (i == 15))
                        else $fatal(1, "Incorrect RLAST");
                end
            end
        join

        for (int i = 0; i < 16; ++i) begin
            assert (dut.peek_word(wr_addr + i * BYTE_LANES) === {BYTE_LANES{8'(i + 100)}})
                else $fatal(1, "Incorrect written data at beat %0d", i);
        end

        $display("Concurrent reads and writes passed");
    endtask

    task automatic test_errors();
        logic [ID_W-1:0] id;
        logic [ADDR_W-1:0] addr;
        logic [7:0] len;
        logic [2:0] size;

        logic [DATA_W-1:0] data, exp_data;
        logic [BYTE_LANES-1:0] strb;
        logic last;

        logic [ID_W-1:0] resp_id;
        logic [1:0] resp;
        
        // Single-beat write error
        id = ID_W'(3);
        addr = 32'h0004;
        len = 8'b0;
        size = 3'd2;

        dut.poke_word(addr, 32'hAAAAAAAA);

        data = 32'h12345678;
        strb = '1;
        last = 1'b1;

        fork
            send_aw(id, addr, len, size);
            send_w(data, strb, last);
        join

        recv_b(resp_id, resp);
        
        assert (resp_id === ID_W'(3))
            else $fatal(1, "Incorrect response ID, expected 3 got %0d", resp_id);
        
        assert (resp === SLVERR)
            else $fatal(1, "Incorrect response, expected SLVERR (10) got %0b", resp);
        
        assert (dut.peek_word(addr) === 32'hAAAAAAAA)
            else $fatal(1, "Incorrect memory contents, expected %h got %h",
                        32'hAAAAAAAA, dut.peek_word(addr));
        
        $display("Single-beat write error test passes");
        
        // Single-beat read error
        send_ar(id, addr, len, size);
        recv_r(resp_id, data, resp, last);
        exp_data = '0;

        assert (resp_id === ID_W'(3))
            else $fatal(1, "Incorrect response ID, expected 3 got %0d", resp_id);
        
        assert (resp === SLVERR)
            else $fatal(1, "Incorrect response, expected SLVERR (10) got %0b", resp);
        
        assert (data === '0)
            else $fatal(1, "Incorrect data returned, expected %h got %h",
                        '0, data);
        
        assert (last === 1'b1)
            else $fatal(1, "Incorrect last bit, expected 1 got %b", last);

        $display("Single-beat read error test passes");

        // Mid-burst write error test
        id = ID_W'(4);
        addr = 32'h0000;
        len = 8'd3;
        size = 3'd2;

        dut.poke_word(addr + 4, 32'hAAAAAAAA);
        dut.poke_word(addr + 8, 32'hBBBBBBBB);

        data = 32'h12345678;
        strb = '1;
        last = 1'b1;

        fork
            send_aw(id, addr, len, size);
            begin
                send_w(32'h11111111, strb, 1'b0);
                send_w(32'h22222222, strb, 1'b0);
                send_w(32'h33333333, strb, 1'b0);
                send_w(32'h44444444, strb, 1'b1);
            end
        join

        recv_b(resp_id, resp);
        
        assert (resp_id === ID_W'(4))
            else $fatal(1, "Incorrect response ID, expected 4 got %0d", resp_id);
        
        assert (resp === SLVERR)
            else $fatal(1, "Incorrect response, expected SLVERR (10) got %0b", resp);
        
        assert (dut.peek_word(addr) === 32'h11111111)
            else $fatal(1, "Incorrect memory contents for beat 0, expected %h got %h",
                        32'h11111111, dut.peek_word(addr));
        
        assert (dut.peek_word(addr + 4) === 32'hAAAAAAAA)
            else $fatal(1, "Incorrect memory contents for beat 1, expected %h got %h",
                        32'hAAAAAAAA, dut.peek_word(addr));
        
        assert (dut.peek_word(addr + 8) === 32'hBBBBBBBB)
            else $fatal(1, "Incorrect memory contents for beat 2, expected %h got %h",
                        32'hBBBBBBBB, dut.peek_word(addr));
        
        assert (dut.peek_word(addr + 12) === 32'h44444444)
            else $fatal(1, "Incorrect memory contents for beat 3, expected %h got %h",
                        32'h44444444, dut.peek_word(addr));
        
        $display("Mid-burst write error test passes");
        
        // Mid-burst read error test
        send_ar(id, addr, len, size);
        
        for (int i = 0; i < 4; ++i) begin
            logic [1:0] exp_resp;

            recv_r(resp_id, data, resp, last);
            exp_data = (i == 1 || i == 2) ? '0 :
                        (i == 0) ? 32'h11111111 :
                        32'h44444444;
            
            exp_resp = (i == 1 || i == 2) ? SLVERR : OKAY;

            assert (resp_id === ID_W'(4))
                else $fatal(1, "Incorrect response ID, expected 4 got %0d", resp_id);
            
            assert (resp === exp_resp)
                else $fatal(1, "Incorrect response, expected %0b got %0b", exp_resp, resp);
            
            assert (data === exp_data)
                else $fatal(1, "Incorrect data returned, expected %h got %h",
                            exp_data, data);
            
            assert (last === (i == 3))
                else $fatal(1, "Incorrect last bit, expected %0b got %b", (i == 3), last);
        end
        $display("Mid-burst read error test passes");

        // Out-of-bounds write error test
        id = ID_W'(5);
        addr = ADDR_W'(MEM_BYTES);
        len = 8'd0;
        size = 3'd2;

        data = 32'h12345678;
        strb = '1;
        last = 1'b1;

        fork
            send_aw(id, addr, len, size);
            send_w(data, strb, last);
        join

        recv_b(resp_id, resp);
        
        assert (resp_id === ID_W'(5))
            else $fatal(1, "Incorrect response ID, expected 5 got %0d", resp_id);
        
        assert (resp === SLVERR)
            else $fatal(1, "Incorrect response, expected SLVERR (10) got %0b", resp);
        
        $display("Out-of-bounds write error test passes");
        
        // Single-beat read error
        send_ar(id, addr, len, size);
        recv_r(resp_id, data, resp, last);
        exp_data = '0;

        assert (resp_id === ID_W'(5))
            else $fatal(1, "Incorrect response ID, expected 5 got %0d", resp_id);
        
        assert (resp === SLVERR)
            else $fatal(1, "Incorrect response, expected SLVERR (10) got %0b", resp);
        
        assert (data === '0)
            else $fatal(1, "Incorrect data returned, expected %h got %h",
                        exp_data, data);
        
        assert (last === 1'b1)
            else $fatal(1, "Incorrect last bit, expected 1 got %b", last);

        $display("Out-of-bounds read error test passes");
    endtask

    initial begin
        clk = 1'b0;
        rstn = 1'b0;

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

        arvalid = 1'b0;
        arid = '0;
        araddr = '0;
        arlen = '0;
        arsize = '0;
        arburst = '0;

        rready = 1'b0;

        test_reset();
        test_write();
        test_read();
        if (!RANDOM_LATENCY)
            test_read_throughput();
        test_concurrent_rw();
        if (ERR_ENABLE)
            test_errors();

        $display("All tests passed");
        $finish;
    end

    initial begin
        repeat (100_000) @(posedge clk);
        $fatal(1, "TIMEOUT after 100,000 cycles");
    end
endmodule
