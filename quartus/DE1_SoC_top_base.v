// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// DE1_SoC_top_base.v  --  top level for the DE1-SoC, FPGA only (no HPS)
// ----------------------------------------------------------------------------
// PURPOSE
//   The only file that knows the board's pin names. It makes the clock and
//   wires the pins to fret_hero_core. No game logic lives here.
//
//   Port names are Terasic's standard DE1-SoC names, so they match the pin
//   assignments in fret_hero.qsf.
// ============================================================================
module DE1_SoC_top_base (
    input  wire        CLOCK_50,

    input  wire [3:0]  KEY,          // active low (pressed = 0)
    input  wire [9:0]  SW,
    output wire [9:0]  LEDR,

    output wire [6:0]  HEX0,         // active-low segments
    output wire [6:0]  HEX1,
    output wire [6:0]  HEX2,
    output wire [6:0]  HEX3,
    output wire [6:0]  HEX4,
    output wire [6:0]  HEX5,

    output wire [7:0]  VGA_R,
    output wire [7:0]  VGA_G,
    output wire [7:0]  VGA_B,
    output wire        VGA_HS,
    output wire        VGA_VS,
    output wire        VGA_CLK,      // pixel clock for the ADV7123 video DAC
    output wire        VGA_BLANK_N,  // 0 = DAC outputs black
    output wire        VGA_SYNC_N,   // sync-on-green; unused, held low

    output wire        AUD_XCK,      // codec master clock, 12.5 MHz
    output wire        AUD_BCLK,     // bit clock
    output wire        AUD_DACLRCK,  // left/right clock
    output wire        AUD_DACDAT,   // serial audio data to the DAC

    output wire        FPGA_I2C_SCLK,
    inout  wire        FPGA_I2C_SDAT
);

    wire clk_25;
    wire unused_locked;

    clock_gen u_clocks (
        .clk_50 (CLOCK_50),
        .clk_25 (clk_25),
        .locked (unused_locked)
    );

    // I2C data is "open drain": a device may pull the wire low or let go of
    // it, but never drives it high (a resistor on the board pulls it up).
    // 1'bz means "let go".
    wire i2c_sda_oe;
    assign FPGA_I2C_SDAT = i2c_sda_oe ? 1'b0 : 1'bz;

    fret_hero_core u_core (
        .clk         (clk_25),
        .key_n       (KEY),
        .sw          (SW),

        .vga_r       (VGA_R),
        .vga_g       (VGA_G),
        .vga_b       (VGA_B),
        .vga_hs      (VGA_HS),
        .vga_vs      (VGA_VS),
        .vga_blank_n (VGA_BLANK_N),

        .aud_xck     (AUD_XCK),
        .aud_bclk    (AUD_BCLK),
        .aud_daclrck (AUD_DACLRCK),
        .aud_dacdat  (AUD_DACDAT),
        .i2c_scl     (FPGA_I2C_SCLK),
        .i2c_sda_oe  (i2c_sda_oe),
        .i2c_sda_in  (FPGA_I2C_SDAT),

        .ledr        (LEDR),
        .hex0        (HEX0),
        .hex1        (HEX1),
        .hex2        (HEX2),
        .hex3        (HEX3),
        .hex4        (HEX4),
        .hex5        (HEX5)
    );

    // The video DAC samples R, G, B on each rising edge of VGA_CLK.
    assign VGA_CLK    = clk_25;
    assign VGA_SYNC_N = 1'b0;

endmodule
