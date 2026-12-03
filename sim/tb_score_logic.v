// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// tb_score_logic.v -- self-checking testbench for score_logic
// Checks: multiplier steps at streaks of 10/20/30, streak reset on a miss
// and on a wrong press, score arithmetic, chords, rock meter clamping at 63
// and the fail condition at 0, hit/total counters.
// (ROCK_START 32, ROCK_HIT 2, ROCK_MISS 3 = the defaults.)
// ============================================================================
`timescale 1ns/1ps
module tb_score_logic;
    reg clk = 0, rst = 1, clear = 0;
    reg  [3:0] hit_mask = 0, miss_mask = 0;
    reg        wrong_press = 0;
    wire [19:0] score;
    wire [9:0]  streak, best_streak, hits, total;
    wire [2:0]  mult;
    wire [5:0]  rock;
    wire        rock_empty;
    integer errors = 0, k;

    score_logic dut (.clk(clk), .rst(rst), .clear(clear),
        .hit_mask(hit_mask), .miss_mask(miss_mask), .wrong_press(wrong_press),
        .score(score), .streak(streak), .best_streak(best_streak), .mult(mult),
        .rock(rock), .rock_empty(rock_empty), .hits(hits), .total(total));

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
        expect_eq("start mult", mult, 1);

        for (k = 0; k < 10; k = k + 1) hit;           // 10 hits at 1x
        expect_eq("score after 10", score, 500);
        expect_eq("streak 10", streak, 10);
        expect_eq("mult at 10", mult, 2);

        for (k = 0; k < 10; k = k + 1) hit;           // 10 hits at 2x
        expect_eq("score after 20", score, 1500);
        expect_eq("mult at 20", mult, 3);

        for (k = 0; k < 10; k = k + 1) hit;           // 10 hits at 3x
        expect_eq("score after 30", score, 3000);
        expect_eq("mult at 30", mult, 4);

        hit;                                          // 50 x 4
        expect_eq("score at 4x", score, 3200);
        expect_eq("rock clamps at 63", rock, 63);

        miss;
        expect_eq("streak after miss", streak, 0);
        expect_eq("best streak", best_streak, 31);
        expect_eq("rock after miss", rock, 60);
        expect_eq("mult after miss", mult, 1);

        // chord: two hits on one clock, 2 x 50 x 1
        @(negedge clk); hit_mask = 4'b0110; @(negedge clk); hit_mask = 0; @(negedge clk);
        expect_eq("chord score", score, 3300);
        expect_eq("chord streak", streak, 2);

        // wrong_press breaks the streak but not the rock meter
        @(negedge clk); wrong_press = 1; @(negedge clk); wrong_press = 0; @(negedge clk);
        expect_eq("streak after wrong_press", streak, 0);
        expect_eq("rock after wrong_press", rock, 63);

        for (k = 0; k < 20; k = k + 1) miss;          // 63 - 60 -> 3 left
        expect_eq("rock nearly empty", rock, 3);
        expect_eq("not failed yet", rock_empty, 0);
        miss;
        expect_eq("rock empty", rock, 0);
        expect_eq("rock_empty flag", rock_empty, 1);
        miss;
        expect_eq("rock stays at 0", rock, 0);

        expect_eq("hits", hits, 33);
        expect_eq("total", total, 33 + 23);

        if (errors == 0) $display("PASS: tb_score_logic");
        else             $display("FAIL: tb_score_logic (%0d errors)", errors);
        $finish;
    end
endmodule
