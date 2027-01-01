module systolic_ctrl #(
    parameter P = 4,
    parameter DIM_W = 16,
    parameter IDX_DEPTH = (P > 1) ? $clog2(P) : 1
) (
    input logic clk,
    input logic rstn,

    // Operation request
    input logic start,
    input logic [DIM_W-1:0] m,
    input logic [DIM_W-1:0] n,
    input logic [DIM_W-1:0] k,

    output logic busy,
    output logic done,

    // Weight-loading handshake
    input logic weight_valid,
    output logic weight_ready,
    output logic [P-1:0] weight_load,

    // Activation handshake
    input logic input_valid,
    output logic input_ready,
    output logic [P-1:0] skew_valid,

    // Deskewed result validity
    input logic [P-1:0] psum_valid,

    // Partial-sum buffer control
    output logic buffer_en,
    output logic buffer_first,
    output logic [IDX_DEPTH-1:0] buffer_row_idx,

    // Tile coordinates
    output logic [DIM_W-1:0] tile_m,
    output logic [DIM_W-1:0] tile_n,
    output logic [DIM_W-1:0] tile_k,

    // Active tile dimensions
    output logic [$clog2(P+1)-1:0] row_active,
    output logic [$clog2(P+1)-1:0] col_active,
    output logic [$clog2(P+1)-1:0] k_active,

    // Output handshake
    output logic tile_valid,
    input logic tile_ready
);
    typedef enum logic [2:0] {
        IDLE,
        LOAD,
        STREAM,
        DRAIN,
        OUTPUT
    } state_t;

    state_t state, next_state;

    logic [DIM_W-1:0] m_reg, n_reg, k_reg;
    logic [DIM_W-1:0] m_tiles, n_tiles, k_tiles;

    logic [IDX_DEPTH-1:0] weight_count;
    logic [$clog2(P+1)-1:0] input_count, result_count;

    logic weight_fire, input_fire, result_fire, output_fire;
    logic last_k_tile, last_output_tile;

    always_comb begin
        row_active = (P < m_reg - tile_m * P) ?
                      P : m_reg - tile_m * P;

        col_active = (P < n_reg - tile_n * P) ?
                      P : n_reg - tile_n * P;

        k_active = (P < k_reg - tile_k * P) ?
                    P : k_reg - tile_k * P;
        
        weight_load = '0;
        if (weight_fire)
            weight_load[weight_count] = 1'b1;
    end

    assign busy = (state != IDLE);

    assign weight_ready = (state == LOAD);
    assign weight_fire = weight_valid && weight_ready;
    
    assign input_ready = (state == STREAM);
    assign input_fire = input_valid && input_ready;
    assign skew_valid = {P{input_fire}};
    
    assign result_fire = (&psum_valid) &&
                     ((state == STREAM) || (state == DRAIN));

    assign buffer_en = result_fire;
    assign buffer_first = (tile_k == '0);
    assign buffer_row_idx = IDX_DEPTH'(result_count);

    assign tile_valid = (state == OUTPUT);
    assign output_fire = tile_valid && tile_ready;
    assign last_k_tile = (tile_k == k_tiles - 1);
    assign last_output_tile = (tile_m == m_tiles - 1) &&
                            (tile_n == n_tiles - 1);

    always_comb begin
        case (state)
            IDLE : next_state = start ? LOAD : IDLE;

            LOAD : next_state = (weight_fire && weight_count == (P - 1)) ?
                                STREAM : LOAD;
            
            STREAM : next_state = (input_fire && input_count == (row_active - 1)) ?
                                  DRAIN : STREAM;
            
            DRAIN : begin
                if (result_fire && result_count == (row_active - 1))
                    next_state = last_k_tile ? OUTPUT : LOAD;
                else
                    next_state = DRAIN;
            end

            OUTPUT : begin
                if (output_fire)
                    next_state = last_output_tile ? IDLE : LOAD;
                else
                    next_state = OUTPUT;
            end

            default : next_state = IDLE;
        endcase
    end

    always_ff @(posedge clk) begin
        if (!rstn) begin
            state <= IDLE;
            done <= 1'b0;

            m_reg <= '0;
            n_reg <= '0;
            k_reg <= '0;

            m_tiles <= '0;
            n_tiles <= '0;
            k_tiles <= '0;

            tile_m <= '0;
            tile_n <= '0;
            tile_k <= '0;

            weight_count <= '0;
            input_count <= '0;
            result_count <= '0;
        end else begin
            state <= next_state;
            done <= output_fire && last_output_tile;

            if (start && !busy) begin
                m_reg <= m;
                n_reg <= n;
                k_reg <= k;

                m_tiles <= (m - 1) / P + 1;
                n_tiles <= (n - 1) / P + 1;
                k_tiles <= (k - 1) / P + 1;

                tile_m <= '0;
                tile_n <= '0;
                tile_k <= '0;

                weight_count <= '0;
                input_count <= '0;
                result_count <= '0;
            end else begin
                if (weight_fire) begin
                    if (weight_count == P - 1)
                        weight_count <= '0;
                    else
                        weight_count <= weight_count + 1'b1;
                end

                if (input_fire)
                    input_count <= input_count + 1'b1;

                if (result_fire)
                    result_count <= result_count + 1'b1;

                if (state == DRAIN && result_fire && result_count == (row_active - 1)) begin
                    weight_count <= '0;
                    input_count <= '0;
                    result_count <= '0;

                    if (!last_k_tile)
                        tile_k <= tile_k + 1'b1;
                end

                if (output_fire && !last_output_tile) begin
                    tile_k <= '0;

                    if (tile_n == n_tiles - 1) begin
                        tile_n <= '0;
                        tile_m <= tile_m + 1'b1;
                    end else begin
                        tile_n <= tile_n + 1'b1;
                    end
                end
            end
        end
    end
endmodule
