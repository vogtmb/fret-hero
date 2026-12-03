// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// edge_detect.v  --  one-clock pulse when a signal goes from 0 to 1
// ----------------------------------------------------------------------------
// PURPOSE
//   A held button is 1 for millions of clocks. The game wants to know the
//   moment it was PRESSED, exactly once. This remembers last clock's value
//   and outputs 1 only on the clock where "now is 1 and before was 0".
//
// PORTS
//   clk   in   clock
//   rst   in   synchronous reset
//   d     in   WIDTH independent signals (already synchronized)
//   rise  out  1 for one clock per 0->1 change, per bit
// ============================================================================
module edge_detect #(
    parameter WIDTH = 1
) (
    input  wire             clk,
    input  wire             rst,
    input  wire [WIDTH-1:0] d,
    output wire [WIDTH-1:0] rise
);
    reg [WIDTH-1:0] d_q;   // value of d one clock ago

    always @(posedge clk) begin
        if (rst) d_q <= {WIDTH{1'b1}};   // so a button held during reset is not a "press"
        else     d_q <= d;
    end

    assign rise = d & ~d_q;
endmodule
