// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// bg_decor.v  --  small music notes drifting in the background
// ----------------------------------------------------------------------------
// PURPOSE
//   Decoration only. Scatters dim music-note symbols over the empty parts of
//   the screen and lets them float slowly upward. fret_hero_core draws them
//   under everything else and only where nothing else is (not on the
//   highway, not behind text).
//
// HOW IT WORKS
//   Same trick as the rest of the video: no stored picture. The screen is a
//   grid of 16x16 cells. For the cell a pixel is in, a "hash" (a fixed
//   scrambling calculation) turns the cell's column and row into a random-
//   looking 8-bit number. The same cell always gives the same number, so
//   the pattern is stable, but neighbouring cells give unrelated numbers.
//       low 4 bits == 0   -> this cell holds a note (about 1 cell in 16)
//       bit 4             -> which of two note shapes
//       bits 6:5          -> which of four colors
//   To make the notes drift, 'scroll' is added to y before working out the
//   cell, so the whole pattern slides up as scroll counts up.
//
// PORTS
//   x, y     in   pixel being drawn
//   scroll   in   drift offset in pixels (the core counts it up slowly)
//   on       out  1 = this pixel is part of a background note
//   rgb      out  its color
// ============================================================================
module bg_decor (
    input  wire [9:0]  x,
    input  wire [9:0]  y,
    input  wire [9:0]  scroll,
    output wire        on,
    output reg  [23:0] rgb
);
    wire [9:0] ys   = y + scroll;       // wraps every 1024 pixels: seamless
    wire [5:0] dcol = x[9:4];
    wire [5:0] drow = ys[9:4];

    // ---- the hash: multiply, add, square, then fold the bits together ----
    wire [15:0] a = dcol * 16'd73 + drow * 16'd151 + 16'd17;
    wire [15:0] b = a * a;
    wire [7:0]  h = b[12:5] ^ {3'b000, b[15:11]} ^ {2'b00, dcol} ^ {drow, 2'b00};

    wire has_note = (h[3:0] == 4'd0);
    wire shape    = h[4];

    // ---- the two 8x8 shapes, one byte per row, bit 7 = leftmost dot ----
    reg [7:0] dots;
    always @(*) begin
        if (shape == 1'b0) begin
            case (ys[3:1])              // single eighth note
                3'd0:    dots = 8'b00001000;
                3'd1:    dots = 8'b00001100;
                3'd2:    dots = 8'b00001010;
                3'd3:    dots = 8'b00001010;
                3'd4:    dots = 8'b00001000;
                3'd5:    dots = 8'b01111000;
                3'd6:    dots = 8'b11111000;
                default: dots = 8'b01110000;
            endcase
        end else begin
            case (ys[3:1])              // two beamed notes
                3'd0:    dots = 8'b00111111;
                3'd1:    dots = 8'b00100001;
                3'd2:    dots = 8'b00100001;
                3'd3:    dots = 8'b00100001;
                3'd4:    dots = 8'b01100011;
                3'd5:    dots = 8'b11100111;
                3'd6:    dots = 8'b01000010;
                default: dots = 8'b00000000;
            endcase
        end
    end

    assign on = has_note && dots[3'd7 - x[3:1]];

    // dim versions of the four lane colors, so they stay in the background
    always @(*) begin
        case (h[6:5])
            2'd0:    rgb = 24'h00_48_00;
            2'd1:    rgb = 24'h50_00_00;
            2'd2:    rgb = 24'h50_48_00;
            default: rgb = 24'h00_28_58;
        endcase
    end
endmodule
