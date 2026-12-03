// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// clock_gen.v  --  Fret Hero clock generation (STAGE 1 VERSION)
// ----------------------------------------------------------------------------
// PURPOSE
//   Turns the board's 50 MHz oscillator into the 25 MHz "pixel clock" that
//   640x480 @ 60 Hz VGA needs. (The exact standard is 25.175 MHz; 25.000 MHz
//   is 0.7% slow, which every monitor we have tried accepts.)
//
// HOW IT WORKS
//   A single flip-flop that toggles on every rising edge of the 50 MHz clock.
//   Toggling once per 20 ns gives a full period of 40 ns = 25 MHz.
//
// WHY THIS IS TEMPORARY
//   In stage 5 (audio) we also need a 12.288 MHz clock for the WM8731 codec,
//   which cannot be made by simple division. At that point the INSIDE of this
//   module is replaced by a Quartus PLL IP. The port list stays the same, so
//   nothing else in the design has to change.
//
// PORTS
//   clk_50  in   50 MHz board oscillator (CLOCK_50)
//   clk_25  out  25 MHz pixel clock; ALL video and game logic runs on this
//   locked  out  high once clk_25 is stable (always 1 here; the PLL version
//                will drive it for real, so downstream logic already uses it)
//
// NOTE: there is deliberately NO reset on the divider. The rest of the design
//   uses synchronous resets, which only work while the clock is running. If
//   reset stopped the clock, nothing could ever be reset.
// ============================================================================
module clock_gen (
    input  wire clk_50,
    output reg  clk_25,
    output wire locked
);

    // FPGA flip-flops power up to a known value; this makes simulation match.
    initial clk_25 = 1'b0;

    always @(posedge clk_50) begin
        clk_25 <= ~clk_25;
    end

    assign locked = 1'b1;

endmodule
