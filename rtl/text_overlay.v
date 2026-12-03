// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// text_overlay.v  --  all the words and numbers on screen
// ----------------------------------------------------------------------------
// RUBRIC: part of the "challenging peripheral" (VGA).
//
// PURPOSE
//   Draws text on top of everything else: the rules page, the title menu,
//   the score/streak/
//   multiplier readout during play, the countdown, PAUSED and the results.
//
// HOW IT WORKS
//   The 640x480 screen is treated as a grid of 16x16-pixel cells:
//   40 columns by 30 rows. Characters are 8x8 dots, drawn at double size.
//       col  = x / 16      row  = y / 16        which cell
//       x[3:1], y[3:1]                           which dot inside the cell
//   Step 1: a big "if" list decides WHICH CHARACTER (if any) belongs in this
//           cell, depending on the game state.          -> ch, color
//   Step 2: font_rom gives that character's row of 8 dots.
//   Step 3: pick the one dot for this pixel. If it is set, text_on = 1.
//
//   Strings are written directly as Verilog string constants. put() places
//   one at a starting column and returns the letter for the current column
//   (or a space if this column is outside the string). Numbers arrive as BCD digits (from
//   bin2bcd), and a digit d is printed as the character "0" + d.
//
// PORTS
//   x, y         in   pixel being drawn
//   state        in   game state (same encoding as game_fsm)
//   song         in   selected song (0..3)
//   countdown    in   3, 2 or 1 during the countdown
//   score_bcd    in   6 digits
//   streak_bcd   in   4 digits (current streak in play, best streak on results)
//   pct_bcd      in   3 digits, percent of notes hit
//   mult         in   multiplier 1..4
//   cell_used    out  1 = this character cell holds a letter (used to keep
//                     the background decoration from showing behind text)
//   text_on      out  1 = this pixel is part of a letter
//   text_rgb     out  the letter's color
// ============================================================================
module text_overlay (
    input  wire [9:0]  x,
    input  wire [9:0]  y,
    input  wire [2:0]  state,
    input  wire [1:0]  song,
    input  wire [1:0]  countdown,
    input  wire [23:0] score_bcd,
    input  wire [15:0] streak_bcd,
    input  wire [11:0] pct_bcd,
    input  wire [2:0]  mult,
    output wire        cell_used,
    output wire        text_on,
    output wire [23:0] text_rgb
);
    localparam [2:0] S_TITLE   = 3'd0,
                     S_CLEAR   = 3'd1,
                     S_COUNT   = 3'd2,
                     S_PLAY    = 3'd3,
                     S_PAUSE   = 3'd4,
                     S_FAILED  = 3'd5,
                     S_RESULTS = 3'd6,
                     S_RULES   = 3'd7;

    localparam [23:0] WHITE  = 24'hFF_FF_FF,
                      GREY   = 24'h90_90_90,
                      YELLOW = 24'hFF_E0_00,
                      GREEN  = 24'h20_E0_20,
                      RED    = 24'hFF_30_30;

    localparam [7:0] BLANK = 8'h20;     // ASCII space

    // n-th character (0 = leftmost) of a string of length 'len'.
    // A string constant is stored with its LAST letter in bits [7:0], so
    // letter n from the left sits (len-1-n) bytes up. Up to 40 characters.
    function [7:0] str_char;
        input [8*40-1:0] s;
        input [5:0]      len;
        input [5:0]      n;
        reg   [5:0]      k;
        begin
            k        = len - 6'd1 - n;
            str_char = s[{k, 3'b000} +: 8];
        end
    endfunction

    // The character of string 's' (length 'len', first letter in column
    // 'start') that falls in column 'c'; a space if c is outside the string.
    function [7:0] put;
        input [8*40-1:0] s;
        input [5:0]      len;
        input [5:0]      start;
        input [5:0]      c;
        begin
            if (c >= start && c < start + len)
                put = str_char(s, len, c - start);
            else
                put = 8'h20;
        end
    endfunction

    // n-th digit (0 = leftmost) of a BCD number with 'digits' digits,
    // returned as an ASCII character.
    function [7:0] bcd_char;
        input [23:0] b;
        input [2:0]  digits;
        input [5:0]  n;
        reg   [2:0]  k;
        begin
            k        = digits - 3'd1 - n[2:0];
            bcd_char = 8'h30 + {4'd0, b[{k, 2'b00} +: 4]};
        end
    endfunction

    wire [5:0] col = x[9:4];     // 0..39 on screen
    wire [4:0] row = y[8:4];     // 0..29 on screen

    // percent with leading zeros blanked: "  7%", " 87%", "100%"
    wire [3:0] pct_h = pct_bcd[11:8];
    wire [3:0] pct_t = pct_bcd[7:4];
    wire [3:0] pct_o = pct_bcd[3:0];

    reg [7:0]  ch;
    reg [23:0] color;

    always @(*) begin
        ch    = BLANK;
        color = WHITE;

        case (state)
            // --------------------------------------------------------
            S_RULES: begin
                if (row == 5'd2) begin ch = put("HOW TO PLAY", 6'd11, 6'd14, col); color = YELLOW; end
                if (row == 5'd5) begin ch = put("PRESS A FRET AS ITS NOTE CROSSES", 6'd32, 6'd3, col); color = WHITE; end
                if (row == 5'd6) begin ch = put("THE WHITE LINE.", 6'd15, 6'd3, col); color = WHITE; end
                if (row == 5'd8) begin ch = put("KEY3 GREEN     KEY2 RED", 6'd23, 6'd3, col); color = GREY; end
                if (row == 5'd9) begin ch = put("KEY1 YELLOW    KEY0 BLUE", 6'd24, 6'd3, col); color = GREY; end
                if (row == 5'd11) begin ch = put("10 IN A ROW RAISES THE MULTIPLIER,", 6'd34, 6'd3, col); color = WHITE; end
                if (row == 5'd12) begin ch = put("UP TO 4x. A MISS RESETS IT.", 6'd27, 6'd3, col); color = WHITE; end
                if (row == 5'd14) begin ch = put("MISSES DRAIN THE ROCK METER.", 6'd28, 6'd3, col); color = WHITE; end
                if (row == 5'd15) begin ch = put("IF IT EMPTIES, THE SONG ENDS.", 6'd29, 6'd3, col); color = WHITE; end
                if (row == 5'd17) begin ch = put("A MISS ALSO MUTES THE MELODY", 6'd28, 6'd3, col); color = WHITE; end
                if (row == 5'd18) begin ch = put("UNTIL YOUR NEXT HIT.", 6'd20, 6'd3, col); color = WHITE; end
                if (row == 5'd22) begin ch = put("SW8 PAUSE      SW9 RESET", 6'd24, 6'd3, col); color = GREY; end
                if (row == 5'd26) begin ch = put("PRESS ANY FRET", 6'd14, 6'd13, col); color = YELLOW; end
            end

            // --------------------------------------------------------
            S_TITLE: begin
                if (row == 5'd4) begin ch = put("FRET HERO", 6'd9, 6'd15, col); color = YELLOW; end
                if (row == 5'd9) begin
                    color = (song == 2'd0) ? GREEN : GREY;
                    ch = put("ODE TO JOY", 6'd10, 6'd10, col);
                    if (col >= 6'd26) ch = put("EASY", 6'd4, 6'd26, col);
                    if (col == 6'd8 && song == 2'd0) ch = ">";
                end
                if (row == 5'd11) begin
                    color = (song == 2'd1) ? GREEN : GREY;
                    ch = put("FUR ELISE", 6'd9, 6'd10, col);
                    if (col >= 6'd26) ch = put("MEDIUM", 6'd6, 6'd26, col);
                    if (col == 6'd8 && song == 2'd1) ch = ">";
                end
                if (row == 5'd13) begin
                    color = (song == 2'd2) ? GREEN : GREY;
                    ch = put("MOUNTAIN KING", 6'd13, 6'd10, col);
                    if (col >= 6'd26) ch = put("HARD", 6'd4, 6'd26, col);
                    if (col == 6'd8 && song == 2'd2) ch = ">";
                end
                if (row == 5'd15) begin
                    color = (song == 2'd3) ? GREEN : GREY;
                    ch = put("BUMBLEBEE", 6'd9, 6'd10, col);
                    if (col >= 6'd26) ch = put("EXPERT", 6'd6, 6'd26, col);
                    if (col == 6'd8 && song == 2'd3) ch = ">";
                end
                if (row == 5'd20) begin ch = put("SW1 AND SW0 PICK THE SONG", 6'd25, 6'd7, col); color = GREY; end
                if (row == 5'd22) begin ch = put("PRESS ANY FRET", 6'd14, 6'd13, col); end
            end

            // --------------------------------------------------------
            S_COUNT, S_PLAY, S_PAUSE: begin
                // left of the highway: score, streak, multiplier
                if (row == 5'd3) begin ch = put("SCORE", 6'd5, 6'd2, col);  color = GREY; end
                if (row == 5'd4 && col >= 6'd2 && col < 6'd8)
                    ch = bcd_char(score_bcd, 3'd6, col - 6'd2);

                if (row == 5'd8) begin ch = put("STREAK", 6'd6, 6'd2, col); color = GREY; end
                if (row == 5'd9 && col >= 6'd2 && col < 6'd6)
                    ch = bcd_char({8'd0, streak_bcd}, 3'd4, col - 6'd2);

                if (row == 5'd13) begin ch = put("MULT", 6'd4, 6'd2, col);  color = GREY; end
                if (row == 5'd14) begin
                    color = YELLOW;
                    if (col == 6'd2) ch = 8'h30 + {5'd0, mult};
                    if (col == 6'd3) ch = "x";
                end

                // right of the highway: label above the rock meter
                if (row == 5'd3) begin ch = put("ROCK", 6'd4, 6'd32, col); color = GREY; end

                // on the highway
                if (state == S_COUNT) begin
                    if (row == 5'd11) ch = put("GET READY", 6'd9, 6'd15, col);
                    if (row == 5'd13 && col == 6'd19) begin
                        ch = 8'h30 + {6'd0, countdown};         color = YELLOW;
                    end
                end
                if (state == S_PAUSE) begin
                    if (row == 5'd13) begin ch = put("PAUSED", 6'd6, 6'd17, col); color = YELLOW; end
                end
            end

            // --------------------------------------------------------
            S_FAILED, S_RESULTS: begin
                if (row == 5'd5) begin
                    if (state == S_FAILED) begin
                        ch = put("SONG FAILED", 6'd11, 6'd14, col);     color = RED;
                    end else begin
                        ch = put("SONG COMPLETE!", 6'd14, 6'd13, col);  color = GREEN;
                    end
                end

                if (row == 5'd10) begin
                    if (col < 6'd20) begin
                        ch = put("SCORE", 6'd5, 6'd11, col);            color = GREY;
                    end
                    if (col >= 6'd23 && col < 6'd29)
                        ch = bcd_char(score_bcd, 3'd6, col - 6'd23);
                end
                if (row == 5'd12) begin
                    if (col < 6'd23) begin
                        ch = put("BEST STREAK", 6'd11, 6'd11, col);     color = GREY;
                    end
                    if (col >= 6'd25 && col < 6'd29)
                        ch = bcd_char({8'd0, streak_bcd}, 3'd4, col - 6'd25);
                end
                if (row == 5'd14) begin
                    if (col < 6'd23) begin
                        ch = put("NOTES HIT", 6'd9, 6'd11, col);        color = GREY;
                    end
                    if (col == 6'd25 && pct_h != 4'd0)
                        ch = 8'h30 + {4'd0, pct_h};
                    if (col == 6'd26 && (pct_h != 4'd0 || pct_t != 4'd0))
                        ch = 8'h30 + {4'd0, pct_t};
                    if (col == 6'd27) ch = 8'h30 + {4'd0, pct_o};
                    if (col == 6'd28) ch = "%";
                end
                if (row == 5'd21) ch = put("PRESS ANY FRET", 6'd14, 6'd13, col);
            end

            default: begin
                ch = BLANK;        // S_CLEAR lasts 41 microseconds: no text
            end
        endcase
    end

    // ---- look up the dots and pick this pixel's dot ----
    wire [7:0] dots;

    font_rom u_font (
        .addr ({ch[6:0], y[3:1]}),
        .data (dots)
    );

    // bit 7 is the leftmost dot; x[3:1] counts dots from the left
    wire dot = dots[3'd7 - x[3:1]];

    wire on_screen = (x < 10'd640) && (y < 10'd480);

    assign cell_used = (ch != BLANK) && on_screen;
    assign text_on   = dot && on_screen;
    assign text_rgb  = color;
endmodule
