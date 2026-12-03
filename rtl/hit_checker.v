// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// hit_checker.v  --  decides hit / miss / wrong press
// ----------------------------------------------------------------------------
// RUBRIC: part of the "challenging algorithm".
//
// THE IDEA
//   Lane notes are only allowed on EVEN chart rows (the chart tool enforces
//   this). Even rows are 64 ticks apart, so time can be cut into 64-tick
//   "slots", each centered on one even row:
//
//        slot k covers ticks  64k-32 ... 64k+31,  centered on row 2k
//
//   At any moment exactly ONE row can be judged: the center row of the
//   current slot (the "candidate" row). No searching is needed.
//
//       jp     = pos + 32           shifted position
//       slot   = jp / 64            which slot we are in   (= jp[14:6])
//       o      = jp mod 64          0..63, 32 = exactly on the note (= jp[5:0])
//       window = |o - 32| <= HIT_WINDOW
//
//   Dividing by 64 is free in hardware: it is just taking the upper bits.
//   HIT_WINDOW is in ticks, at most 30. One tick is 4.7 ms at 100 BPM, so
//   the default 20 gives about +/-94 ms at 100 BPM and +/-72 ms at 130 BPM.
//
// RULES
//   HIT        a fret is pressed inside the window, the candidate row has a
//              note in that lane, and that note was not already hit.
//   MISS       the window closes and a note in it was never hit.
//   WRONG      a press that hits nothing. Breaks the streak only.
//
// PORTS
//   clk, rst      in   clock, synchronous reset
//   clear         in   song is starting: forget everything
//   enable        in   1 while the game is in PLAY (judging on)
//   pos           in   song position in ticks (from beat_counter)
//   fret_press    in   1-clock pulse per lane when a fret goes down
//   cand_row      out  row to look up in the judge's chart ROM
//   cand_word     in   that ROM's output (valid 1 clock after cand_row)
//   hit_mask      out  1-clock pulse, bit per lane hit
//   miss_mask     out  1-clock pulse, bit per lane missed (when window closes)
//   wrong_press     out  1-clock pulse
//   flag_we/addr/data  out  write to hit_flags so hit notes disappear
// ============================================================================
module hit_checker #(
    parameter HIT_WINDOW = 20      // ticks either side of the note, max 30
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        clear,
    input  wire        enable,
    input  wire [14:0] pos,
    input  wire [3:0]  fret_press,

    output wire [9:0]  cand_row,
    input  wire [10:0] cand_word,

    output reg  [3:0]  hit_mask,
    output reg  [3:0]  miss_mask,
    output reg         wrong_press,

    output reg         flag_we,
    output reg  [9:0]  flag_addr,
    output reg  [3:0]  flag_data
);
    // ---- where are we relative to the nearest even row? ----
    wire [15:0] jp   = {1'b0, pos} + 16'd32;
    wire [8:0]  slot = jp[14:6];
    wire [5:0]  o    = jp[5:0];

    assign cand_row = {slot, 1'b0};          // slot k is centered on row 2k

    wire in_window = (o >= 6'd32 - HIT_WINDOW) && (o <= 6'd32 + HIT_WINDOW);

    // the four lane bits of the candidate row (bit 0 = green)
    wire [3:0] cand_notes = cand_word[10:7];

    reg  [3:0] done;          // lanes of the candidate row already hit

    // A lane is hit if: pressed now, has a note, not already hit, and we are
    // inside the window while judging is on. Bitwise AND does all 4 lanes
    // at once.
    wire [3:0] hits_now = fret_press & cand_notes & ~done & {4{in_window & enable}};

    // every press that did not hit something is a wrong press
    wire wrong_now = |(fret_press & ~hits_now);

    reg        in_window_q;   // in_window one clock ago (to see it close)
    reg [8:0]  slot_q;        // slot one clock ago (to see it change)

    always @(posedge clk) begin
        // pulses default to 0
        hit_mask  <= 4'b0000;
        miss_mask <= 4'b0000;
        wrong_press <= 1'b0;
        flag_we   <= 1'b0;

        if (rst || clear) begin
            done        <= 4'b0000;
            in_window_q <= 1'b0;
            slot_q      <= 9'd0;
            flag_addr   <= 10'd0;
            flag_data   <= 4'b0000;
        end else begin
            in_window_q <= in_window;
            slot_q      <= slot;

            if (enable) begin
                // ---- hits ----
                if (hits_now != 4'b0000) begin
                    done      <= done | hits_now;
                    hit_mask  <= hits_now;
                    flag_we   <= 1'b1;            // make the note vanish
                    flag_addr <= cand_row;
                    flag_data <= done | hits_now;
                end
                wrong_press <= wrong_now;

                // ---- window just closed: anything left over is a miss ----
                if (in_window_q && !in_window)
                    miss_mask <= cand_notes & ~done;
            end

            // ---- new slot: new candidate row, nothing hit in it yet ----
            // (Placed last so it wins. A hit cannot happen on this clock,
            //  because the first tick of a slot is outside the window.)
            if (slot != slot_q)
                done <= 4'b0000;
        end
    end
endmodule
