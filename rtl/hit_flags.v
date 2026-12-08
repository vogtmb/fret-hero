// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// hit_flags.v  --  remembers which notes have been hit, so they disappear
// ----------------------------------------------------------------------------
// PURPOSE
//   The renderer redraws every note from the chart ROM 60 times a second.
//   The ROM cannot change, so "this note was hit, stop drawing it" has to be
//   stored somewhere else. This is a small RAM with one 4-bit word per chart
//   row: bit L = 1 means the note in lane L of that row was hit.
//
// PORTS
//   clk     in   clock
//   we      in   write enable (hit checker, or the clear sweep on the title screen)
//   waddr   in   row to write
//   wdata   in   new 4-bit flag word for that row
//   raddr   in   row the renderer is asking about
//   rdata   out  its flags, one clock after raddr changes (synchronous read)
// ============================================================================
module hit_flags (
    input  wire       clk,
    input  wire       we,
    input  wire [9:0] waddr,
    input  wire [3:0] wdata,
    input  wire [9:0] raddr,
    output reg  [3:0] rdata
);
    reg [3:0] mem [0:1023];

    always @(posedge clk) begin
        if (we) mem[waddr] <= wdata;
        rdata <= mem[raddr];
    end
endmodule
