`timescale 1ns/1ps
module sync_fifo_tb;
    localparam W = 32;
    localparam DEPTH = 16;
    localparam PTR_W = $clog2(DEPTH) + 1;

    logic clk, rstn;
    always #5 clk = ~clk;

    logic wr_en, wr_ready;
    logic [W-1:0] wr_data;

    logic rd_en, rd_valid;
    logic [W-1:0] rd_data;

    logic full, empty;
    logic [$clog2(DEPTH):0] count;

    sync_fifo #(.W(W), .DEPTH(DEPTH)) dut (.*);

    logic [W-1:0] model_queue[$];

    task automatic step(
        input logic wr,
        input logic rd,
        input logic [W-1:0] data
    );
        logic exp_full, exp_empty;
        logic exp_wr_ready, exp_rd_valid;
        logic exp_wr_fire, exp_rd_fire;
        logic [W-1:0] exp_rd_data;

        @(negedge clk);
        rd_en = rd;
        wr_en = wr;
        wr_data = data;

        #1;

        // expected outputs before clock edge
        exp_full = (model_queue.size() == DEPTH);
        exp_empty = (model_queue.size() == 0);
        exp_wr_ready = !exp_full || rd;
        exp_rd_valid = !exp_empty || wr;

        exp_wr_fire = wr && exp_wr_ready;
        exp_rd_fire = rd && exp_rd_valid;

        // Check outputs before updating the model
        assert (full === exp_full)
            else $fatal(1, "Full mismatch");

        assert (empty === exp_empty)
            else $fatal(1, "Empty mismatch");

        assert (wr_ready === exp_wr_ready)
            else $fatal(1, "Write ready mismatch");

        assert (rd_valid === exp_rd_valid)
            else $fatal(1, "Read valid mismatch");

        assert (count === PTR_W'(model_queue.size()))
            else $fatal(1, "Count mismatch");

        if (exp_rd_valid) begin
            exp_rd_data = exp_empty ? data : model_queue[0];

            assert (rd_data === exp_rd_data)
                else $fatal(1, "Read data mismatch");
        end

        @(posedge clk);

        // Update reference model
        if (exp_wr_fire)
            model_queue.push_back(data);

        if (exp_rd_fire)
            exp_rd_data = model_queue.pop_front();

        #1; // expected values after clock edge
        exp_full = (model_queue.size() == DEPTH);
        exp_empty = (model_queue.size() == 0);
        exp_wr_ready = !exp_full || rd;
        exp_rd_valid = !exp_empty || wr;

        exp_wr_fire = wr && exp_wr_ready;
        exp_rd_fire = rd && exp_rd_valid;

        // Check updated occupancy
        assert (count === PTR_W'(model_queue.size()))
            else $fatal(1, "Updated count mismatch");

        assert (full === exp_full)
            else $fatal(1, "Updated full mismatch");

        assert (empty === exp_empty)
            else $fatal(1, "Updated empty mismatch");
        
        assert (wr_ready === exp_wr_ready)
            else $fatal(1, "Post-transfer write ready mismatch");

        assert (rd_valid === exp_rd_valid)
            else $fatal(1, "Post-transfer read valid mismatch");

        if (exp_rd_valid) begin
            exp_rd_data = exp_empty ? data : model_queue[0];

            assert (rd_data === exp_rd_data)
                else $fatal(1, "Post-transfer read data mismatch");
        end
    endtask

    real p = 0.75;
    initial begin
        logic read, write;
        logic [W-1:0] write_data;

        clk = 1'b0;
        rstn = 1'b0;
        wr_en = 1'b0;
        rd_en = 1'b0;
        wr_data = '0;
        model_queue.delete();

        repeat (3) @(posedge clk);
        
        @(negedge clk); rstn = 1;
        #1;

        assert (empty && !full && count == 0)
            else $fatal(1, "Reset occupancy mismatch");

        assert (wr_ready && !rd_valid)
            else $fatal(1, "Reset handshake mismatch");

        $display("Test one write then one read");
        step(1, 0, 32'h12345678);
        step(0, 0, '0);
        step(0, 1, '0);

        $display("Test fill and drain FIFO");
        for (int i = 0; i < DEPTH; i++)
            step(1, 0, W'(i));

        // Attempt write while full
        step(1, 0, 32'hDEADBEEF);

        // Drain
        repeat (DEPTH) step(0, 1, '0);

        // Attempt read while empty
        step(0, 1, '0);

        $display("Test pointer wrap-around");
        step(1, 0, 32'hAAAAAAAA);

        for (int i = 0; i < 20 * DEPTH; i++)
            step(1, 1, W'(i));

        step(0, 1, '0);

        $display("Test simultaneous read and write when FIFO is partially occupied");
        step(1, 0, 32'hAA);
        step(1, 0, 32'hBB);

        step(1, 1, 32'hCC);
        step(1, 1, 32'hDD);

        // Drain
        repeat (2) step(0, 1, '0);

        $display("Test simultaneous read and write when FIFO is full");
        for (int i = 0; i < DEPTH; i++)
            step(1, 0, W'(i));

        step(1, 1, 32'hAAAAAAAA);
        step(1, 1, 32'hBBBBBBBB);

        repeat (DEPTH) step(0, 1, '0); // drain

        $display("Test simultaneous read and write when FIFO is empty");
        step(1, 1, 32'h12345678);
        step(1, 1, 32'h87654321);

        step(1, 0, 32'hAAAAAAAA);

        for (int i = 0; i < 20 * DEPTH; i++)
            step(1, 1, W'(i));

        step(0, 1, '0);

        $display("Randomized stimulus");
        repeat (10_000) begin
            read = $urandom_range(0, 999) < int'(p * 1000);     // read 75% of the time
            write = $urandom_range(0, 999) < int'(p * 1000);    // write 75% of the time
            write_data = W'($urandom());
            step(write, read, write_data);
        end

        // Drain FIFO
        while (model_queue.size() != 0)
            step(0, 1, '0);
        
        $display("PASS: All directed and randomized FIFO tests passed");
        $finish;
    end

    initial begin
        repeat(100_000) @(posedge clk);
        $fatal(1, "TIMEOUT after 100,000 cycles");
    end
endmodule
