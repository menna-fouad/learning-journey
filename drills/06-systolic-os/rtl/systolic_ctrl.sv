`timescale 1ns/1ps
module systolic_ctrl #(
    parameter P = 4,
    parameter DIM_W = 16
)(
    input logic clk,
    input logic rstn,

    // Operation request
    input logic start,
    input logic unsigned [DIM_W-1:0] m,
    input logic unsigned [DIM_W-1:0] n,
    input logic unsigned [DIM_W-1:0] k,

    output logic busy,
    output logic done,

    // Input stream handshake
    input logic input_valid,
    output logic input_ready,

    // Control signals to skew network
    output logic skew_valid,
    output logic skew_first,
    output logic skew_last,

    // PE control and completion
    output logic pe_active [P][P],
    input logic pe_done [P][P],

    // Output tile information
    output logic [DIM_W-1:0] tile_row,
    output logic [DIM_W-1:0] tile_col,

    output logic [$clog2(P+1)-1:0] row_active,
    output logic [$clog2(P+1)-1:0] col_active,

    // Output handshake
    output logic tile_valid,
    input logic tile_ready
);
    typedef enum logic [1:0] {
        IDLE,
        STREAM,
        DRAIN,
        OUTPUT
    } state_t;

    state_t state, next_state;

    logic [DIM_W-1:0] m_reg, n_reg, k_reg;
    logic [DIM_W-1:0] k_count;

    logic [DIM_W-1:0] tile_rows, tile_cols;
    logic [DIM_W-1:0] row_start, col_start;

    logic input_fire, output_fire;
    logic last_tile;

    always_comb begin
        row_start = tile_row * P;
        col_start = tile_col * P;

        row_active = P < (m_reg - row_start) ? P : m_reg - row_start;
        col_active = P < (n_reg - col_start) ? P : n_reg - col_start;

        for (int i = 0; i < P; ++i) begin
            for (int j = 0; j < P; ++j) begin
                pe_active[i][j] = busy && (i < row_active) && (j < col_active);
            end
        end
    end

    assign busy = (state != IDLE);
    assign input_ready = (state == STREAM);
    assign input_fire = input_valid && input_ready;
    assign skew_valid = input_fire;
    assign skew_first = input_fire && (k_count == '0);
    assign skew_last = input_fire && (k_count == k_reg - 1);
    assign tile_valid = (state == OUTPUT);
    assign output_fire = tile_valid && tile_ready;
    assign last_tile = (tile_row == tile_rows - 1) &&
                        (tile_col == tile_cols - 1);

    always_comb begin
        case (state)
            IDLE : next_state = start ? STREAM : IDLE;

            STREAM : next_state = skew_last ? DRAIN : STREAM;

            DRAIN : next_state = pe_done[row_active - 1][col_active - 1] ?
                                  OUTPUT : DRAIN;
            
            OUTPUT : begin
                if (output_fire)
                    next_state = last_tile ? IDLE : STREAM;
                else
                    next_state = OUTPUT;
            end

            default : next_state = IDLE;
        endcase
    end

    always_ff @(posedge clk) begin
        if (!rstn) begin
            m_reg <= '0;
            n_reg <= '0;
            k_reg <= '0;

            tile_rows <= '0;
            tile_cols <= '0;

            tile_row <= '0;
            tile_col <= '0;

            k_count <= '0;
            done <= '0;
            state <= IDLE;
        end else begin
            if (start && !busy) begin
                m_reg <= m;
                n_reg <= n;
                k_reg <= k;

                tile_rows <= (m - 1) / P + 1;
                tile_cols <= (n - 1) / P + 1;

                tile_row <= '0;
                tile_col <= '0;
            end

            if ((start && !busy) || output_fire)
                k_count <= '0;
            else if (input_fire)
                k_count <= k_count + 1;
            
            if (output_fire && !last_tile) begin
                if (tile_col == tile_cols - 1) begin
                    tile_col <= '0;
                    tile_row <= tile_row + 1;
                end else begin
                    tile_col <= tile_col + 1;
                end
            end

            if (output_fire && last_tile)
                done <= 1'b1;
            else
                done <= 1'b0;

            state <= next_state;
        end
    end
endmodule
