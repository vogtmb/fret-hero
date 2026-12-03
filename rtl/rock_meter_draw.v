// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// rock_meter_draw.v  --  draws the rock meter
// ----------------------------------------------------------------------------
// A vertical bar to the right of the highway. Same idea as the note
// renderer: for the pixel being drawn, answer "am I inside the bar, and is
// this part of the bar filled?"
//
//   The bar fills from the bottom in proportion to rock (0..63).
//   Red when low, yellow in the middle, green when high.
//
// PORTS
//   x, y   in   pixel being drawn
//   show   in   1 = draw the meter
//   rock   in   0..63
//   on     out  1 = this pixel belongs to the meter
//   rgb    out  its color
// ============================================================================
module rock_meter_draw #(
    parameter BAR_Y0  = 80,     // top of the bar
    parameter BAR_H   = 320,    // height of the bar
    parameter BAR_X0  = 528,    // left edge of the bar (centered under "ROCK")
    parameter BAR_W   = 32,
    parameter BORDER  = 2
) (
    input  wire [9:0]  x,
    input  wire [9:0]  y,
    input  wire        show,
    input  wire [5:0]  rock,
    output reg         on,
    output reg  [23:0] rgb
);
    localparam [23:0] COL_BORDER = 24'hA0_A0_A0,
                      COL_EMPTY  = 24'h20_20_20,
                      COL_RED    = 24'hE8_00_00,
                      COL_YELLOW = 24'hE8_D8_00,
                      COL_GREEN  = 24'h00_C8_00;

    wire in_bar = (y >= BAR_Y0) && (y < BAR_Y0 + BAR_H) &&
                  (x >= BAR_X0) && (x < BAR_X0 + BAR_W);

    wire on_border = (y < BAR_Y0 + BORDER) || (y >= BAR_Y0 + BAR_H - BORDER) ||
                     (x < BAR_X0 + BORDER) || (x >= BAR_X0 + BAR_W - BORDER);

    // height of this pixel above the bottom of the bar (0 = bottom row)
    wire [9:0] h = (BAR_Y0 + BAR_H - 1) - y;

    // rock 0..63 -> 0..315 pixels: rock * 5 = rock * 4 + rock
    wire [9:0] fill_px = {2'b00, rock, 2'b00} + {4'd0, rock};

    wire [23:0] fill_color = (rock < 6'd16) ? COL_RED :
                             (rock < 6'd40) ? COL_YELLOW : COL_GREEN;

    always @(*) begin
        on  = 1'b0;
        rgb = 24'h00_00_00;
        if (show && in_bar) begin
            on = 1'b1;
            if (on_border)        rgb = COL_BORDER;
            else if (h < fill_px) rgb = fill_color;
            else                  rgb = COL_EMPTY;
        end
    end
endmodule
