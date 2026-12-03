// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// beat_counter.v  --  the one clock that the whole game keeps time with
// ----------------------------------------------------------------------------
// RUBRIC: core of the "challenging algorithm".
//
// PURPOSE
//   Keeps the song position. The notes on screen, the hit judging and the
//   melody ALL read this one counter, so they cannot drift apart.
//
// UNITS
//   A chart ROW is one 16th note. Each row is split into 32 TICKS, so
//       pos[14:5] = row number      (0..1023)
//       pos[4:0]  = tick inside the row (0..31)
//   The renderer moves notes exactly 1 pixel per tick, so a row is 32 pixels
//   tall on screen. That is why the 32 is fixed and not a parameter.
//
// HOW THE TEMPO IS MADE (fractional divider)
//   ticks per second = BPM * 4 rows/beat * 32 ticks/row / 60 = BPM * 32 / 15
//   We cannot divide 25,000,000 by a number that depends on BPM without a
//   divider circuit, so instead: every clock add (BPM * 32) to an
//   accumulator. Whenever it reaches (CLK_HZ * 15), subtract that and count
//   one tick. Over time the tick rate is exactly BPM*32/15 per second.
//   Example, 100 BPM: 213.3 ticks/s, 6.67 rows/s.
//
// PORTS
//   clk       in   25 MHz
//   rst       in   synchronous reset
//   clear     in   1 = go back to position 0 (start of a song)
//   run       in   1 = time advances; 0 = frozen (pause, menus)
//   bpm       in   tempo of the current song, 40..255
//   tick      out  1-clock pulse each time pos increases
//   row_tick  out  1-clock pulse (together with tick) when a new row begins
//   pos       out  song position in ticks. When tick=1, pos is already new.
// ============================================================================
module beat_counter #(
    parameter CLK_HZ = 25000000
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        clear,
    input  wire        run,
    input  wire [7:0]  bpm,
    output reg         tick,
    output reg         row_tick,
    output reg  [14:0] pos
);
    localparam [31:0] LIMIT = CLK_HZ * 15;

    reg  [31:0] acc;
    wire [31:0] inc = {19'd0, bpm, 5'd0};   // bpm * 32
    wire [31:0] sum = acc + inc;

    always @(posedge clk) begin
        tick     <= 1'b0;    // pulses: 0 unless set below
        row_tick <= 1'b0;

        if (rst || clear) begin
            acc <= 32'd0;
            pos <= 15'd0;
        end else if (run) begin
            if (sum >= LIMIT) begin
                acc  <= sum - LIMIT;        // keep the remainder: no drift
                tick <= 1'b1;
                if (pos != 15'h7FFF)        // never wrap back to the start
                    pos <= pos + 15'd1;
                row_tick <= (pos[4:0] == 5'd31);
            end else begin
                acc <= sum;
            end
        end
    end
endmodule
