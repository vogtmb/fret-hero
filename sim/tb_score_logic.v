// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// tb_score_logic.v -- self-checking testbench for score_logic
// Checks: hit and total counters, chords, rock meter clamping at 63,
// the lose condition at 0, and clear.
// (ROCK_START 32, ROCK_HIT 2, ROCK_MISS 3 = the defaults.)
// ============================================================================
`timescale 1ns/1ps
module tb_score_logic;
    reg clk = 0, rst = 1, clear = 0;
    reg  [3:0] hit_mask = 0, miss_mask = 0;
    wire [9:0] hits, total;
    wire [5:0] rock;
    wire       rock_empty;
    integer errors = 0, k;

    score_logic dut (.clk(clk), .rst(rst), .clear(clear),
        .hit_mask(hit_mask), .miss_mask(miss_mask),
        .hits(hits), .total(total), .rock(rock), .rock_empty(rock_empty));

    always #20 clk = ~clk;

    task expect_eq;
        input [255:0] name; input integer got; input integer want;
        begin
            if (got !== want) begin
                errors = errors + 1;
                $display("FAIL: %0s = %0d, expected %0d (time %0t)", name, got, want, $time);
            end
        end
    endtask

    task hit;    begin @(negedge clk); hit_mask = 4'b0001;  @(negedge clk); hit_mask = 0;  @(negedge clk); end endtask
    task miss;   begin @(negedge clk); miss_mask = 4'b0001; @(negedge clk); miss_mask = 0; @(negedge clk); end endtask

    initial begin
        repeat (3) @(posedge clk); rst <= 0; @(negedge clk);
        expect_eq("start rock", rock, 32);
        expect_eq("start hits", hits, 0);

        for (k = 0; k < 10; k = k + 1) hit;           // 32 + 20 = 52
        expect_eq("hits after 10", hits, 10);
        expect_eq("rock after 10 hits", rock, 52);
        for (k = 0; k < 10; k = k + 1) hit;           // would be 72: clamps
        expect_eq("rock clamps at 63", rock, 63);

        miss;
        expect_eq("rock after miss", rock, 60);

        // chord: two hits on one clock
        @(negedge clk); hit_mask = 4'b0110; @(negedge clk); hit_mask = 0; @(negedge clk);
        expect_eq("chord hits", hits, 22);
        expect_eq("rock after chord", rock, 63);

        for (k = 0; k < 20; k = k + 1) miss;          // 63 - 60 -> 3 left
        expect_eq("rock nearly empty", rock, 3);
        expect_eq("not lost yet", rock_empty, 0);
        miss;
        expect_eq("rock empty", rock, 0);
        expect_eq("rock_empty flag (lose)", rock_empty, 1);
        miss;
        expect_eq("rock stays at 0", rock, 0);

        expect_eq("hits", hits, 22);
        expect_eq("total", total, 22 + 23);

        // clear (title screen) starts the next song fresh
        @(negedge clk); clear = 1; @(negedge clk); clear = 0; @(negedge clk);
        expect_eq("hits after clear", hits, 0);
        expect_eq("total after clear", total, 0);
        expect_eq("rock after clear", rock, 32);

        if (errors == 0) $display("PASS: tb_score_logic");
        else             $display("FAIL: tb_score_logic (%0d errors)", errors);
        $finish;
    end
endmodule
