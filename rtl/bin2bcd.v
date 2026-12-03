// ============================================================================
// Generated with AI assistance (Claude, Anthropic); see Citations on the project wiki.
// bin2bcd.v  --  binary number -> decimal digits ("double dabble")
// ----------------------------------------------------------------------------
// PURPOSE
//   The score is stored in binary, but the HEX displays and the screen need
//   separate decimal digits. Dividing by 10 repeatedly would need divider
//   circuits; this classic shift-and-add-3 method needs only small adders.
//
// HOW IT WORKS
//   Shift the binary number left into a row of 4-bit decimal digits, one bit
//   per clock. Before each shift, any digit that is 5 or more gets 3 added.
//   (Doubling a digit >= 5 would overflow past 9; the +3 turns that into a
//   proper carry into the next digit.) After WIDTH shifts the digits are the
//   decimal value.
//
//   Free-running: it converts 'bin' over and over, so 'bcd' is always at
//   most WIDTH+1 clocks out of date. Nobody can see a 1-microsecond lag.
//
// PARAMETERS  WIDTH = bits of the binary input, DIGITS = decimal digits out
// PORTS       bin in, bcd out (DIGITS x 4 bits, most significant digit first)
// ============================================================================
module bin2bcd #(
    parameter WIDTH  = 20,
    parameter DIGITS = 6
) (
    input  wire                clk,
    input  wire                rst,
    input  wire [WIDTH-1:0]    bin,
    output reg  [4*DIGITS-1:0] bcd
);
    reg [WIDTH-1:0]    bin_work;    // bits still to shift in
    reg [4*DIGITS-1:0] bcd_work;    // digits being built
    reg [5:0]          count;       // shifts left to do; 0 = load next number

    // "add 3 to every digit that is 5 or more"
    reg [4*DIGITS-1:0] bcd_adj;
    integer i;
    always @(*) begin
        bcd_adj = bcd_work;
        for (i = 0; i < DIGITS; i = i + 1) begin
            if (bcd_adj[4*i +: 4] >= 4'd5)
                bcd_adj[4*i +: 4] = bcd_adj[4*i +: 4] + 4'd3;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            bcd      <= {(4*DIGITS){1'b0}};
            bcd_work <= {(4*DIGITS){1'b0}};
            bin_work <= {WIDTH{1'b0}};
            count    <= 6'd0;
        end else if (count == 6'd0) begin
            bcd      <= bcd_work;               // publish the finished result
            bin_work <= bin;                    // and start on the next one
            bcd_work <= {(4*DIGITS){1'b0}};
            count    <= WIDTH;
        end else begin
            {bcd_work, bin_work} <= {bcd_adj, bin_work} << 1;
            count    <= count - 6'd1;
        end
    end
endmodule
