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
        logic [1:0] offset;         // address offset within 4 bytes
        logic [10:0] max_bytes;     // how many useful bytes fit within the maximum burst length
        logic [12:0] boundary;      // how many bytes before reaching the next 4 KB boundary
        logic [10:0] burst_bytes;   // how many bytes actually get transferred in this burst
        logic [8:0] beats;          // how many beats for the bytes transferred

        offset = 2'(addr % 4);
        max_bytes = 11'(max_burst * 4 - offset);
        boundary = 13'(4096 - (addr % 4096));

        burst_bytes = (bytes_left < 32'(max_bytes) && bytes_left < 32'(boundary)) ? 11'(bytes_left) :
                      (13'(max_bytes) < boundary) ? max_bytes : 11'(boundary);

        beats = 9'((burst_bytes + 11'(offset) + 11'd3) / 11'd4);

        return '{beats : beats, burst_bytes : burst_bytes};
    endfunction
endpackage
