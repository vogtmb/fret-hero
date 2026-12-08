// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// score_logic.v  --  notes hit, notes judged, and the rock meter
// ----------------------------------------------------------------------------
// RUBRIC: part of the "challenging algorithm".
//
// RULES
//   hits        +1 for every note hit (this is the score)
//   total       +1 for every note judged (hit or missed)
//   rock meter  0..63, starts at 32. +ROCK_HIT per hit, -ROCK_MISS per miss.
//               Reaching 0 = you lose (game_fsm watches rock_empty).
//               Finishing the song with rock > 0 = you win.
//
//   Two lanes can be hit or missed on the same clock (chords), so everything
//   works with COUNTS of events (0..4), not single pulses.
//
// PORTS
//   clear        in   1 = reset everything (held on the title screen)
//   hit_mask     in   pulse, bit per lane hit
//   miss_mask    in   pulse, bit per lane missed
//   hits         out  notes hit, 0..1023
//   total        out  notes judged, 0..1023
//   rock         out  rock meter, 0..63
//   rock_empty   out  rock == 0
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
    output reg  [9:0]  hits,
    output reg  [9:0]  total,
    output reg  [5:0]  rock,
    output wire        rock_empty
);
    // how many bits of a 4-bit mask are 1 (0..4): three small adders
    function [2:0] popcount;
        input [3:0] v;
        begin
            popcount = {2'b00, v[0]} + {2'b00, v[1]} + {2'b00, v[2]} + {2'b00, v[3]};
        end
    endfunction

    wire [2:0] n_hit  = popcount(hit_mask);
    wire [2:0] n_miss = popcount(miss_mask);

    // ---- rock meter, computed 9 bits wide so it cannot wrap below 0 ----
    wire [8:0] rock_gain = {3'b000, rock} + n_hit * ROCK_HIT;
    wire [8:0] rock_loss = n_miss * ROCK_MISS;
    wire [8:0] rock_diff = rock_gain - rock_loss;

    assign rock_empty = (rock == 6'd0);

    always @(posedge clk) begin
        if (rst || clear) begin
            hits  <= 10'd0;
            total <= 10'd0;
            rock  <= ROCK_START;
        end else begin
            hits  <= hits  + {7'd0, n_hit};
            total <= total + {7'd0, n_hit} + {7'd0, n_miss};

            // rock meter, clamped to 0..63
            if (rock_gain <= rock_loss)      rock <= 6'd0;
            else if (rock_diff > 9'd63)      rock <= 6'd63;
            else                             rock <= rock_diff[5:0];
        end
    end
endmodule
