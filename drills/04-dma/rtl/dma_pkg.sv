package dma_pkg;
    typedef struct packed {
        logic [8:0]  beats;
        logic [10:0] burst_bytes;
    } burst_plan;

    function automatic burst_plan plan_burst(
        input logic [31:0] addr,
        input logic [31:0] bytes_left,
        input logic [8:0] max_burst
    );
        logic [1:0] offset;
        logic [10:0] max_bytes;
        logic [12:0] boundary;
        logic [10:0] burst_bytes;
        logic [8:0] beats;

        logic [10:0] boundary_beats;
        logic [8:0] remaining_beats;

        offset = 2'(addr % 4);
        max_bytes = 11'(max_burst * 4 - offset);
        boundary = 13'(4096 - (addr % 4096));

        boundary_beats = 11'd1024 - 11'(addr[11:2]);
        remaining_beats = 9'((11'(bytes_left) + 11'(offset) + 11'd3) / 11'd4);

        if (bytes_left < 32'(max_bytes) && bytes_left < 32'(boundary)) begin
            burst_bytes = 11'(bytes_left);
            beats = remaining_beats;
        end else if (13'(max_bytes) < boundary) begin
            burst_bytes = max_bytes;
            beats = max_burst;
        end else begin
            burst_bytes = 11'(boundary);
            beats = 9'(boundary_beats);
        end

        return '{beats : beats, burst_bytes : burst_bytes};
    endfunction

    function automatic logic [3:0] calc_wstrb(
        input logic [31:0] start_addr,
        input logic [10:0] burst_bytes,
        input logic [7:0] beat_idx
    );
        logic [31:0] beat_addr;
        logic [31:0] end_addr;
        logic [3:0] wstrb;

        beat_addr = (start_addr / 32'd4) * 32'd4 + 32'(beat_idx) * 32'd4;
        end_addr = start_addr + 32'(burst_bytes) - 1;

        for (int i = 0; i < 4; ++i) begin
            logic [31:0] curr_addr;
            curr_addr = beat_addr + 32'(i);

            wstrb[i] = (curr_addr >= start_addr && curr_addr <= end_addr);
        end

        return wstrb;
    endfunction
endpackage
