// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// chart_rom.v  --  all four song charts, stored in on-chip memory
// ----------------------------------------------------------------------------
// PURPOSE
//   Read-only memory holding the four songs. Filled at compile time from
//   data/charts.mem, which tools/chart2mif.py generates from charts/*.txt.
//
// ADDRESS   {song (2 bits), row (10 bits)}  -> 4096 words
// WORD FORMAT (11 bits, one chart row = one 16th note)
//   [10]    blue note
//   [9]     yellow note
//   [8]     red note
//   [7]     green note          so word[7 + L] = "lane L has a note"
//   [6:0]   melody pitch written by the chart tool. Not used by the
//           hardware yet; it is there so sound can be added later.
//
// TIMING
//   Synchronous read: q shows the word for 'addr' ONE CLOCK after addr
//   changes. (This is what lets Quartus use a block RAM instead of logic.)
//
// The design uses two copies of this ROM (renderer, judge) so that each
// reader can look at a different row without taking turns.
// ============================================================================
module chart_rom (
    input  wire        clk,
    input  wire [11:0] addr,
    output reg  [10:0] q
);
    reg [10:0] mem [0:4095];

    // Path is relative to the Quartus project folder (quartus/) and to the
    // simulation folder (sim/); both sit one level below the project root.
    initial $readmemh("../data/charts.mem", mem);

    always @(posedge clk) begin
        q <= mem[addr];
    end
endmodule
