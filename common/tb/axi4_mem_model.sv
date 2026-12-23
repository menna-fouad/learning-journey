module axi4_mem_model # (
    // Interface and memory configuration
    parameter ADDR_W = 32,
    parameter DATA_W = 32,
    parameter ID_W = 4,
    parameter MEM_BYTES  = 65536,

    // Outstanding transactions
    parameter MAX_RD_OUTSTANDING = 4,
    parameter MAX_WR_OUTSTANDING = 4,

    // Random latency
    parameter MAX_READY_DELAY = 0,
    parameter MAX_RESP_DELAY  = 0,

    // Error injection
    parameter bit ERR_ENABLE = 0,
    parameter logic [ADDR_W-1:0] ERR_LO = '0,
    parameter logic [ADDR_W-1:0] ERR_HI = '0
) (
    input logic clk,
    input logic rstn,

    // AW channel
    input logic awvalid,
    output logic awready,
    input logic [ID_W-1:0] awid,
    input logic [ADDR_W-1:0] awaddr,
    input logic [7:0] awlen,
    input logic [2:0] awsize,
    input logic [1:0] awburst,

    // W channel
    input logic wvalid,
    output logic wready,
    input logic [DATA_W-1:0] wdata,
    input logic [(DATA_W/8)-1:0] wstrb,
    input logic wlast,

    // B channel
    output logic bvalid,
    input logic bready,
    output logic [ID_W-1:0] bid,
    output logic [1:0] bresp,

    // AR channel
    input logic arvalid,
    output logic arready,
    input logic [ID_W-1:0] arid,
    input logic [ADDR_W-1:0] araddr,
    input logic [7:0] arlen,
    input logic [2:0] arsize,
    input logic [1:0] arburst,

    // R channel
    output logic rvalid,
    input logic rready,
    output logic [ID_W-1:0] rid,
    output logic [1:0] rresp,
    output logic [DATA_W-1:0] rdata,
    output logic rlast
);
    localparam logic [1:0] OKAY = 2'b00;
    localparam logic [1:0] SLVERR = 2'b10;
    localparam int BYTE_LANES = DATA_W / 8;

    logic [7:0] mem [0:MEM_BYTES-1];

    initial begin
        if (ADDR_W < 15)
            $fatal(1, "ADDR_W must be at least 15");

        if ((DATA_W & (DATA_W - 1)) !== 0 || $clog2(DATA_W) < 3 || $clog2(DATA_W) > 10)
            $fatal(1, "DATA_W must be 8, 16, 32, 64, 128, 256, 512 or 1024");
        
        if (ID_W <= 0)
            $fatal(1, "ID_W must be positive");
        
        if (MEM_BYTES < BYTE_LANES)
            $fatal(1, "MEM_BYTES must be greater than or equal to BYTE_LANES");
        
        if (MAX_RD_OUTSTANDING <= 0)
            $fatal(1, "MAX_RD_OUTSTANDING must be greater than 0");
        
        if (MAX_WR_OUTSTANDING <= 0)
            $fatal(1, "MAX_WR_OUTSTANDING must be greater than 0");
        
        if (MAX_READY_DELAY < 0)
            $fatal(1, "MAX_READY_DELAY must be nonnegative");
        
        if (MAX_RESP_DELAY < 0)
            $fatal(1, "MAX_RESP_DELAY must be nonnegative");
        
        if (ERR_ENABLE && ERR_LO > ERR_HI)
            $fatal(1, "ERR_LOW must be less than or equal to ERR_HI");

        mem = '{default: '0};
    end

    typedef struct packed {
        logic [ID_W-1:0] id;
        logic [ADDR_W-1:0] addr;
        logic [7:0] len;
        logic [2:0] size;
        logic [1:0] burst;
    } axi_req_t;

    axi_req_t aw_queue[$];
    axi_req_t ar_queue[$];

    function automatic logic [ADDR_W-1:0] calc_beat_addr(
        input logic [ADDR_W-1:0] start_addr,
        input logic [2:0] size,
        input int unsigned beat_idx
    );
        int unsigned bytes_per_beat;
        logic [ADDR_W-1:0] aligned_addr;

        bytes_per_beat = 1 << size;
        aligned_addr = (start_addr / bytes_per_beat) * bytes_per_beat;

        if (beat_idx == 0)
            return start_addr;
        else
            return aligned_addr + beat_idx * bytes_per_beat;
    endfunction

    function automatic logic [BYTE_LANES-1:0] calc_lane_mask(
        input logic [ADDR_W-1:0] beat_addr,
        input logic [2:0] size
    );
        int unsigned bytes_per_beat;
        logic [ADDR_W-1:0] start_byte_addr, last_byte_addr;
        int unsigned first_lane, last_lane;
        logic [BYTE_LANES-1:0] lane_mask;

        bytes_per_beat = 1 << size;
        start_byte_addr = beat_addr;
        last_byte_addr = (beat_addr / bytes_per_beat) * bytes_per_beat + bytes_per_beat - 1;

        first_lane = start_byte_addr % BYTE_LANES;
        last_lane  = last_byte_addr % BYTE_LANES;

        lane_mask = '0;
        for (int i = 0; i < BYTE_LANES; ++i) begin
            if (i >= first_lane && i <= last_lane) begin
                lane_mask[i] = 1'b1;
            end
        end

        return lane_mask;
    endfunction

    function automatic bit mem_access_error(
        input logic [ADDR_W-1:0] addr
    );
        return (addr >= MEM_BYTES) || (ERR_ENABLE && addr >= ERR_LO && addr <= ERR_HI);
    endfunction

    task automatic validate_req(
        input logic [ADDR_W-1:0] addr,
        input logic [7:0] len,
        input logic [2:0] size,
        input logic [1:0] burst
    );
        int unsigned bytes_per_beat;
        logic [ADDR_W:0] aligned_addr;
        logic [ADDR_W:0] last_addr;

        bytes_per_beat = 1 << size;

        if (burst != 2'b01)
            $fatal(1, "Unsupported burst type: %b", burst);

        if (bytes_per_beat > BYTE_LANES)
            $fatal(1, "Transfer size exceeds bus width");

        aligned_addr = (addr / bytes_per_beat) * bytes_per_beat;
        last_addr = aligned_addr + (int'(len) + 1) * bytes_per_beat - 1;

        if (last_addr[ADDR_W])
            $fatal(1, "Burst exceeds address space");

        if (last_addr[ADDR_W:12] != aligned_addr[ADDR_W:12])
            $fatal(1, "Burst crosses 4 KB boundary");
    endtask

    // Writes
    axi_req_t active_wr;
    logic wr_active;
    int unsigned wr_beat_idx;
    int unsigned wr_outstanding;

    logic wr_error;

    int unsigned aw_delay, w_delay, b_delay;
    logic b_pending;

    assign awready = rstn && (wr_outstanding < MAX_WR_OUTSTANDING) && (aw_delay == 0);
    assign wready = rstn && wr_active && !bvalid && !b_pending && (w_delay == 0);

    always @(posedge clk) begin
        logic [ADDR_W-1:0] beat_addr;
        logic [ADDR_W-1:0] bus_addr;
        logic [BYTE_LANES-1:0] lane_mask;
        logic beat_error;
        int unsigned random_delay;
        logic aw_fire, w_fire, b_fire;

        if (!rstn) begin
            aw_queue.delete();

            active_wr = '0;
            wr_active <= 1'b0;
            wr_beat_idx = 0;
            wr_outstanding <= 0;
            beat_error = 1'b0;
            wr_error = 1'b0;

            aw_delay <= 0;
            w_delay <= 0;
            b_delay <= 0;
            b_pending <= 1'b0;

            bvalid <= 1'b0;
            bid <= '0;
            bresp <= '0;
        end else begin
            aw_fire = awvalid && awready;
            w_fire = wvalid && wready;
            b_fire = bvalid && bready;

            if (aw_fire) begin
                aw_delay <= $urandom_range(MAX_READY_DELAY, 0);
            end else if (aw_delay != 0) begin
                aw_delay <= aw_delay - 1;
            end

            if (w_fire) begin
                w_delay <= $urandom_range(MAX_READY_DELAY, 0);
            end else if (w_delay != 0) begin
                w_delay <= w_delay - 1;
            end

            case ({aw_fire, b_fire})
                2'b10: wr_outstanding <= wr_outstanding + 1;
                2'b01: wr_outstanding <= wr_outstanding - 1;
                default: ;
            endcase

            if (aw_fire) begin
                validate_req(awaddr, awlen, awsize, awburst);

                aw_queue.push_back('{
                    id: awid,
                    addr: awaddr,
                    len: awlen,
                    size: awsize,
                    burst: awburst
                });
            end

            if (b_fire) begin
                bvalid <= 1'b0;
            end

            if (b_pending) begin
                if (b_delay == 1) begin
                    b_delay <= 0;
                    b_pending <= 1'b0;
                    bvalid <= 1'b1;
                end else begin
                    b_delay <= b_delay - 1;
                end
            end

            if (w_fire) begin
                beat_addr = calc_beat_addr(active_wr.addr, active_wr.size, wr_beat_idx);
                bus_addr = (beat_addr / BYTE_LANES) * BYTE_LANES;
                lane_mask = calc_lane_mask(beat_addr, active_wr.size);

                if (|(wstrb & ~lane_mask))
                    $fatal(1, "Illegal WSTRB: %b, legal mask: %b", wstrb, lane_mask);

                if (wlast !== (wr_beat_idx == int'(active_wr.len)))
                    $fatal(1, "Incorrect WLAST at beat %0d", wr_beat_idx);

                beat_error = 1'b0;

                for (int i = 0; i < BYTE_LANES; i++) begin
                    if (wstrb[i] && mem_access_error(bus_addr + i))
                        beat_error = 1'b1;
                end

                if (beat_error)
                    wr_error = 1'b1;

                if (!beat_error) begin
                    for (int i = 0; i < BYTE_LANES; i++) begin
                        if (wstrb[i] && lane_mask[i]) begin
                            mem[bus_addr + i] = wdata[i*8 +: 8];
                        end
                    end
                end

                if (wr_beat_idx == int'(active_wr.len)) begin
                    bid <= active_wr.id;
                    bresp <= wr_error ? SLVERR : OKAY;

                    random_delay = $urandom_range(MAX_RESP_DELAY, 0);

                    b_delay <= random_delay;
                    b_pending <= (random_delay != 0);
                    bvalid <= (random_delay == 0);

                    wr_active <= 1'b0;
                    wr_beat_idx = 0;
                end else begin
                    wr_beat_idx++;
                end
            end

            if ((!wr_active || (w_fire && wlast)) && aw_queue.size() != 0) begin
                active_wr = aw_queue.pop_front();
                wr_active <= 1'b1;
                wr_beat_idx = 0;
                beat_error = 1'b0;
                wr_error = 1'b0;
            end
        end
    end

    // Reads
    axi_req_t active_rd;
    logic rd_active;
    int unsigned rd_beat_idx;
    int unsigned rd_outstanding;

    int unsigned ar_delay, r_delay;
    logic r_pending;

    assign arready = rstn &&
                    (rd_outstanding < MAX_RD_OUTSTANDING) &&
                    (ar_delay == 0);

    always @(posedge clk) begin
        logic [ADDR_W-1:0] beat_addr;
        logic [ADDR_W-1:0] bus_addr;
        logic [BYTE_LANES-1:0] lane_mask;
        logic [DATA_W-1:0] beat_data;
        logic beat_error;
        int unsigned random_delay;
        logic ar_fire, r_fire;

        if (!rstn) begin
            ar_queue.delete();

            active_rd = '0;
            rd_active = 1'b0;
            rd_beat_idx = 0;
            rd_outstanding <= 0;

            ar_delay <= 0;
            r_delay <= 0;
            r_pending <= 1'b0;

            rvalid <= 1'b0;
            rid <= '0;
            rdata <= '0;
            rresp <= '0;
            rlast <= 1'b0;
        end else begin
            ar_fire = arvalid && arready;
            r_fire = rvalid && rready;

            if (ar_fire) begin
                ar_delay <= $urandom_range(MAX_READY_DELAY, 0);
            end else if (ar_delay != 0) begin
                ar_delay <= ar_delay - 1;
            end

            case ({ar_fire, (r_fire && rlast)})
                2'b10: rd_outstanding <= rd_outstanding + 1;
                2'b01: rd_outstanding <= rd_outstanding - 1;
                default: ;
            endcase

            if (ar_fire) begin
                validate_req(araddr, arlen, arsize, arburst);

                ar_queue.push_back('{
                    id: arid,
                    addr: araddr,
                    len: arlen,
                    size: arsize,
                    burst: arburst
                });
            end

            if (r_fire) begin
                rvalid <= 1'b0;

                if (rlast) begin
                    rd_active = 1'b0;
                    rd_beat_idx = 0;
                end else begin
                    rd_beat_idx++;
                end
            end

            if (r_pending) begin
                if (r_delay == 1) begin
                    r_delay <= 0;
                    r_pending <= 1'b0;
                    rvalid <= 1'b1;
                end else begin
                    r_delay <= r_delay - 1;
                end
            end

            if (!rd_active && ar_queue.size() != 0) begin
                rd_active = 1'b1;
                active_rd = ar_queue.pop_front();
                rd_beat_idx = 0;
            end

            if (rd_active && !r_pending && (!rvalid || rready)) begin
                beat_addr = calc_beat_addr(active_rd.addr, active_rd.size, rd_beat_idx);
                bus_addr = (beat_addr / BYTE_LANES) * BYTE_LANES;
                lane_mask = calc_lane_mask(beat_addr, active_rd.size);

                beat_error = 1'b0;

                for (int i = 0; i < BYTE_LANES; i++) begin
                    if (lane_mask[i] && mem_access_error(bus_addr + i))
                        beat_error = 1'b1;
                end

                beat_data = '0;

                if (!beat_error) begin
                    for (int i = 0; i < BYTE_LANES; i++) begin
                        if (lane_mask[i]) begin
                            beat_data[i*8 +: 8] = mem[bus_addr + i];
                        end
                    end
                end

                random_delay = $urandom_range(MAX_RESP_DELAY, 0);

                r_delay <= random_delay;
                r_pending <= (random_delay != 0);
                rvalid <= (random_delay == 0);

                rid <= active_rd.id;
                rlast <= (rd_beat_idx == int'(active_rd.len));
                rdata <= beat_data;
                rresp <= beat_error ? SLVERR : OKAY;
            end
        end
    end

    assert property (@(posedge clk) disable iff (!rstn)
        awvalid && !awready |=> awvalid && $stable({awid, awaddr, awlen, awsize, awburst}))
        else $fatal(1, "AW channel stability violation");

    assert property (@(posedge clk) disable iff (!rstn)
        wvalid && !wready |=>  wvalid && $stable({wdata, wstrb, wlast}))
        else $fatal(1, "W channel stability violation");

    assert property (@(posedge clk) disable iff (!rstn)
        bvalid && !bready |=> bvalid && $stable({bid, bresp}))
        else $fatal(1, "B channel stability violation");

    assert property (@(posedge clk) disable iff (!rstn)
        arvalid && !arready |=> arvalid && $stable({arid, araddr, arlen, arsize, arburst}))
        else $fatal(1, "AR channel stability violation");

    assert property (@(posedge clk) disable iff (!rstn)
        rvalid && !rready |=> rvalid && $stable({rid, rdata, rresp, rlast}))
        else $fatal(1, "R channel stability violation");

    function automatic logic [7:0] peek_byte(
        input logic [ADDR_W-1:0] addr
    );
        if (addr >= MEM_BYTES)
            $fatal(1, "peek_byte: Address 0x%h out of bounds", addr);

        return mem[addr];
    endfunction

    task automatic poke_byte(
        input logic [ADDR_W-1:0] addr,
        input logic [7:0] data
    );
        if (addr >= MEM_BYTES)
            $fatal(1, "poke_byte: Address 0x%h out of bounds", addr);

        mem[addr] = data;
    endtask

    function automatic logic [DATA_W-1:0] peek_word(
        input logic [ADDR_W-1:0] start_addr
    );
        logic [DATA_W-1:0] word;

        if (start_addr > MEM_BYTES - BYTE_LANES)
            $fatal(1, "peek_word: Address 0x%h out of bounds", start_addr);

        for (int i = 0; i < BYTE_LANES; ++i) begin
            word[i*8 +: 8] = mem[start_addr + i];
        end

        return word;
    endfunction

    task automatic poke_word(
        input logic [ADDR_W-1:0] start_addr,
        input logic [DATA_W-1:0] data
    );
        if (start_addr > MEM_BYTES - BYTE_LANES)
            $fatal(1, "poke_word: Address 0x%h out of bounds", start_addr);

        for (int i = 0; i < BYTE_LANES; ++i) begin
            mem[start_addr + i] = data[i*8 +: 8];
        end
    endtask

    task automatic fill_random(
        input logic [ADDR_W-1:0] start_addr,
        input int unsigned num_bytes
    );
        if (start_addr > MEM_BYTES - num_bytes)
            $fatal(1, "fill_random: Address 0x%h and %0d bytes out of bounds", start_addr, num_bytes);
        
        for (int i = 0; i < num_bytes; ++i) begin
            mem[start_addr + i] = 8'($urandom_range(255, 0));
        end
    endtask
endmodule
