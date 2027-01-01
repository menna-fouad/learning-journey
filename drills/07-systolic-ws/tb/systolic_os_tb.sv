`timescale 1ns/1ps
module systolic_ws_tb #(
    parameter P = 4,
    parameter DATA_W = 8,
    parameter ACC_W = 32,
    parameter DIM_W = 16,
    parameter bit RANDOM_STALLS = 1'b1
);
    logic clk, rstn;
    always #5 clk = ~clk;

    logic start;
    logic [DIM_W-1:0] m, n, k;

    logic busy, done;

    logic signed [DATA_W-1:0] weight_in [P];
    logic weight_valid, weight_ready;

    logic signed [DATA_W-1:0] a_in [P];
    logic input_valid, input_ready;

    logic [DIM_W-1:0] tile_m, tile_n, tile_k;
    logic [$clog2(P+1)-1:0] row_active, col_active, k_active;

    logic signed [ACC_W-1:0] c_out [P][P];
    logic tile_valid, tile_ready;

    systolic_ws #(
        .P(P),
        .DATA_W(DATA_W),
        .ACC_W(ACC_W),
        .DIM_W(DIM_W)
    ) dut (.*);

    int file;
    int num_cases;
    int scan_result;

    int m_tiles, n_tiles, k_tiles;
    int expected_rows, expected_cols, expected_k;

    logic signed [ACC_W-1:0] expected [P][P];
    logic expect_output;

    always @(posedge clk) begin
        if (rstn && tile_valid && !expect_output)
            $fatal(1, "Premature output tile");
    end

    task automatic check_output(
        input int t,
        input int r,
        input int c
    );
        assert (tile_valid && busy && !input_ready && !weight_ready && !done)
            else $fatal(1, "Incorrect output control signals");

        assert (tile_m == r && tile_n == c && tile_k == k_tiles - 1)
            else $fatal(1, "Case %0d: Incorrect output tile coordinates", t);

        assert (row_active == expected_rows && col_active == expected_cols)
            else $fatal(1, "Case %0d: Incorrect active dimensions", t);

        for (int i = 0; i < expected_rows; i++) begin
            for (int j = 0; j < expected_cols; j++) begin
                assert (c_out[i][j] === expected[i][j])
                    else $fatal(1, "Case %0d: Tile[%0d][%0d] C[%0d][%0d]: expected %0d, got %0d",
                                    t, r, c, i, j, expected[i][j], c_out[i][j]);
            end
        end
    endtask

    initial begin
        clk = 1'b0;
        rstn = 1'b0;
        start = 1'b0;

        weight_valid = 1'b0;
        input_valid = 1'b0;
        tile_ready = 1'b0;
        expect_output = 1'b0;

        m = '0;
        n = '0;
        k = '0;

        weight_in = '{default: '0};
        a_in = '{default: '0};

        repeat (12) @(negedge clk);
        rstn = 1'b1;

        file = $fopen("vectors.txt", "r");

        if (file == 0)
            $fatal(1, "Failed to open vectors.txt");

        if ($fscanf(file, "%d", num_cases) != 1)
            $fatal(1, "Failed to read case count");

        // Test case loop
        for (int t = 0; t < num_cases; t++) begin
            scan_result = $fscanf(file, "%d %d %d", m, n, k);

            if (scan_result != 3)
                $fatal(1, "Malformed case header");

            if (m == 0 || n == 0 || k == 0)
                $fatal(1, "Invalid matrix dimensions");

            m_tiles = (m - 1) / P + 1;
            n_tiles = (n - 1) / P + 1;
            k_tiles = (k - 1) / P + 1;

            // Start operation
            @(negedge clk);
            start = 1'b1;

            @(negedge clk);
            start = 1'b0;

            assert (busy)
                else $fatal(1, "Case %0d: DUT did not accept start", t);

            for (int r = 0; r < m_tiles; r++) begin
                for (int c = 0; c < n_tiles; c++) begin
                    expected_rows = (P < (m - r * P)) ?
                                    P : m - r * P;

                    expected_cols = (P < (n - c * P)) ?
                                    P : n - c * P;

                    for (int kt = 0; kt < k_tiles; kt++) begin
                        expected_k = (P < k - kt * P) ?
                                      P : k - kt * P;

                        while (weight_ready !== 1'b1)
                            @(negedge clk);

                        assert (tile_m == r && tile_n == c && tile_k == kt)
                            else $fatal(1, "Case %0d: Incorrect tile coordinates", t);

                        assert (row_active == expected_rows &&
                                col_active == expected_cols &&
                                k_active == expected_k)
                            else $fatal(1, "Case %0d: Incorrect active dimensions", t);

                        // Load P weight rows
                        for (int w = 0; w < P; w++) begin
                            @(negedge clk);
                            weight_valid = 1'b0;

                            if (RANDOM_STALLS)
                                repeat ($urandom_range(3, 0))
                                    @(negedge clk);

                            for (int j = 0; j < P; j++) begin
                                if ($fscanf(file, "%d", weight_in[j]) != 1)
                                    $fatal(1, "Failed to read weight");
                            end

                            weight_valid = 1'b1;

                            do begin
                                @(posedge clk);
                            end while (weight_ready !== 1'b1);
                        end

                        @(negedge clk);
                        weight_valid = 1'b0;

                        // Stream active input examples
                        for (int a = 0; a < expected_rows; a++) begin
                            @(negedge clk);
                            input_valid = 1'b0;

                            if (RANDOM_STALLS)
                                repeat ($urandom_range(3, 0))
                                    @(negedge clk);

                            for (int j = 0; j < P; j++) begin
                                if ($fscanf(file, "%d", a_in[j]) != 1)
                                    $fatal(1, "Failed to read activation");
                            end

                            input_valid = 1'b1;

                            do begin
                                @(posedge clk);
                            end while (input_ready !== 1'b1);
                        end

                        @(negedge clk);
                        input_valid = 1'b0;

                        // Only expect output after final K tile
                        expect_output = (kt == k_tiles - 1);
                    end

                    // Wait for completed output tile
                    while (tile_valid !== 1'b1)
                        @(negedge clk);

                    // Read expected output tile
                    for (int i = 0; i < P; i++) begin
                        for (int j = 0; j < P; j++) begin
                            if ($fscanf(file, "%d", expected[i][j]) != 1)
                                $fatal(1, "Failed to read expected result");
                        end
                    end

                    check_output(t, r, c);

                    // Randomized output backpressure
                    if (RANDOM_STALLS) begin
                        repeat ($urandom_range(5, 0)) begin
                            @(negedge clk);
                            check_output(t, r, c);
                        end
                    end

                    // Accept completed tile
                    @(negedge clk);
                    tile_ready = 1'b1;

                    @(posedge clk);
                    #1;

                    assert (done ===
                        ((r == m_tiles - 1) && (c == n_tiles - 1)))
                        else $fatal(1,
                            "Case %0d: Incorrect done signal", t);

                    @(negedge clk);
                    tile_ready = 1'b0;
                    expect_output = 1'b0;
                end
            end

            assert (busy === 1'b0)
                else $fatal(1, "Case %0d: DUT remained busy", t);

            @(posedge clk);
            #1;

            assert (done === 1'b0)
                else $fatal(1, "Done remained asserted");

            $display("PASS: Case %0d (M=%0d, N=%0d, K=%0d)",
                     t, m, n, k);
        end

        $fclose(file);

        $display("PASS: All %0d cases", num_cases);
        $finish;
    end

    // Global timeout
    initial begin
        #10_000_000;
        $fatal(1, "Simulation timeout");
    end
endmodule
