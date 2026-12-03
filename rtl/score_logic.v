// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// score_logic.v  --  streak, multiplier, score, rock meter, statistics
// ----------------------------------------------------------------------------
// RUBRIC: part of the "challenging algorithm".
//
// RULES
//   streak      +1 per note hit; back to 0 on a miss or a wrong press
//   multiplier  1x (streak 0-9), 2x (10-19), 3x (20-29), 4x (30+)
//   score       50 x multiplier per note hit
//               (stops at 999,999 so it always fits six digits)
//   rock meter  0..63, starts at 32. +ROCK_HIT per hit, -ROCK_MISS per miss.
//               Reaching 0 fails the song (game_fsm watches rock_empty).
//
//   Two lanes can hit or miss on the same clock (chords), so everything
//   works with COUNTS of events (0..4), not single pulses.
//
// PORTS
//   clear        in   song starting: reset everything
//   hit_mask     in   pulse, bit per lane hit
//   miss_mask    in   pulse, bit per lane missed
//   wrong_press    in   pulse
//   score        out  0..999,999
//   streak       out  current streak
//   best_streak  out  longest streak this song
//   mult         out  current multiplier, 1..4
//   rock         out  rock meter, 0..63
//   rock_empty   out  rock == 0
//   hits, total  out  notes hit, notes judged (for the percentage)
// ============================================================================
module score_logic #(
    parameter ROCK_START = 32,
    parameter ROCK_HIT   = 2,
    parameter ROCK_MISS  = 3
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        clear,
    input  wire [3:0]  hit_mask,
    input  wire [3:0]  miss_mask,
    input  wire        wrong_press,

    output reg  [19:0] score,
    output reg  [9:0]  streak,
    output reg  [9:0]  best_streak,
    output wire [2:0]  mult,
    output reg  [5:0]  rock,
    output wire        rock_empty,
    output reg  [9:0]  hits,
    output reg  [9:0]  total
);
    // how many bits of a 4-bit mask are 1 (0..4)
    function [2:0] popcount;
        input [3:0] v;
        begin
            popcount = {2'b00, v[0]} + {2'b00, v[1]} + {2'b00, v[2]} + {2'b00, v[3]};
        end
    endfunction

    wire [2:0] n_hit  = popcount(hit_mask);
    wire [2:0] n_miss = popcount(miss_mask);

    // ---- multiplier: a chain of comparisons ----
    assign mult = (streak < 10'd10) ? 3'd1 :
                  (streak < 10'd20) ? 3'd2 :
                  (streak < 10'd30) ? 3'd3 : 3'd4;

    // ---- points this clock: hits x multiplier x 50 (at most 4x4x50 = 800) ----
    wire [4:0]  hits_x_mult = n_hit * mult;
    wire [10:0] points      = hits_x_mult * 11'd50;
    wire [20:0] score_sum   = {1'b0, score} + {10'd0, points};

    // ---- rock meter, computed wide so it cannot wrap ----
    wire [8:0] rock_gain = {3'b000, rock} + n_hit * ROCK_HIT;
    wire [8:0] rock_loss = n_miss * ROCK_MISS;
    wire [8:0] rock_diff = rock_gain - rock_loss;

    wire [9:0] streak_sum = streak + {7'd0, n_hit};

    assign rock_empty = (rock == 6'd0);

    always @(posedge clk) begin
        if (rst || clear) begin
            score       <= 20'd0;
            streak      <= 10'd0;
            best_streak <= 10'd0;
            rock        <= ROCK_START;
            hits        <= 10'd0;
            total       <= 10'd0;
        end else begin
            // score, capped at six digits
            if (score_sum > 21'd999999) score <= 20'd999999;
            else                        score <= score_sum[19:0];

            // streak (a miss on the same clock as a hit still breaks it)
            if (n_miss != 3'd0 || wrong_press)
                streak <= 10'd0;
            else if (streak_sum < streak)       // would overflow: stay at max
                streak <= 10'h3FF;
            else
                streak <= streak_sum;

            if (streak > best_streak) best_streak <= streak;

            // rock meter, clamped to 0..63
            if (rock_gain <= rock_loss)      rock <= 6'd0;
            else if (rock_diff > 9'd63)      rock <= 6'd63;
            else                             rock <= rock_diff[5:0];

            // statistics
            hits  <= hits  + {7'd0, n_hit};
            total <= total + {7'd0, n_hit} + {7'd0, n_miss};
        end
    end
endmodule
