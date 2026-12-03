// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// divider.v  --  unsigned integer division, one quotient bit per clock
// ----------------------------------------------------------------------------
// PURPOSE
//   Used once per song for "percent of notes hit" = hits*100 / total.
//   Verilog's "/" on two signals makes a very large, slow circuit. This is
//   long division exactly as done on paper, in binary: bring down one bit,
//   see if the divisor fits, write a 1 or a 0. It takes N clocks, which is
//   nothing for a number shown on a results screen.
//
// PORTS
//   start     in   pulse: begin dividend / divisor
//   dividend  in   N bits
//   divisor   in   D bits (0 gives a quotient of all ones; caller avoids it)
//   quotient  out  N bits, valid when done = 1
//   done      out  1 when idle / finished
// ============================================================================
module divider #(
    parameter N = 17,
    parameter D = 10
) (
    input  wire         clk,
    input  wire         rst,
    input  wire         start,
    input  wire [N-1:0] dividend,
    input  wire [D-1:0] divisor,
    output reg  [N-1:0] quotient,
    output reg          done
);
    reg [D-1:0] rem;          // running remainder (always < divisor)
    reg [D-1:0] dvsr;         // divisor, captured at start
    reg [5:0]   count;        // bits left to process

    // remainder with the next dividend bit "brought down"
    wire [D:0] rem_shift = {rem, quotient[N-1]};
    wire       fits      = (rem_shift >= {1'b0, dvsr});
    wire [D:0] rem_sub   = rem_shift - {1'b0, dvsr};

    always @(posedge clk) begin
        if (rst) begin
            quotient <= {N{1'b0}};
            rem      <= {D{1'b0}};
            dvsr     <= {D{1'b0}};
            count    <= 6'd0;
            done     <= 1'b1;
        end else if (start) begin
            quotient <= dividend;       // dividend bits leave from the top,
            rem      <= {D{1'b0}};      // quotient bits enter at the bottom
            dvsr     <= divisor;
            count    <= N;
            done     <= 1'b0;
        end else if (count != 6'd0) begin
            rem      <= fits ? rem_sub[D-1:0] : rem_shift[D-1:0];
            quotient <= {quotient[N-2:0], fits};
            count    <= count - 6'd1;
            if (count == 6'd1) done <= 1'b1;
        end
    end
endmodule
