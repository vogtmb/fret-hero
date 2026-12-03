// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// sync_2ff.v  --  two-flip-flop synchronizer
// ----------------------------------------------------------------------------
// PURPOSE
//   Buttons and switches change at random times, not lined up with our clock.
//   If a flip-flop samples a signal exactly while it is changing, its output
//   can hover between 0 and 1 for a moment ("metastability") and different
//   parts of the circuit may see different values. Passing the signal through
//   two flip-flops in a row gives the first one a whole clock period to settle
//   before anything else looks at it. This is the standard fix.
//
// USE
//   Every signal that comes from outside the clock domain (KEY, SW, and later
//   anything crossing between the video and audio clocks) goes through one of
//   these before any logic uses it.
//
// PARAMETERS
//   WIDTH  number of independent bits to synchronize.
//          NOTE: only safe for bits that do not need to change together.
//          (A multi-bit NUMBER crossing clock domains needs cdc_handshake,
//          added in stage 5.)
//
// PORTS
//   clk    in   destination clock
//   d      in   asynchronous input(s)
//   q      out  synchronized copy, delayed by 2 clock cycles
// ============================================================================
module sync_2ff #(
    parameter WIDTH = 1
) (
    input  wire             clk,
    input  wire [WIDTH-1:0] d,
    output wire [WIDTH-1:0] q
);

    reg [WIDTH-1:0] stage1;   // may go metastable; nothing else reads this
    reg [WIDTH-1:0] stage2;   // settled, safe to use

    initial begin
        stage1 = {WIDTH{1'b0}};
        stage2 = {WIDTH{1'b0}};
    end

    // No reset on purpose: the reset signal itself comes through one of these.
    always @(posedge clk) begin
        stage1 <= d;
        stage2 <= stage1;
    end

    assign q = stage2;

endmodule
