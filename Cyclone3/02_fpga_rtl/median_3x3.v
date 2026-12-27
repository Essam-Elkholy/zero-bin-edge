// median_3x3.v
// Exact median of nine with the classical 19-comparator network, 3 clocks:
//   1. sort each column                      3 x 3 comparators
//   2. max of minima, median of medians, min of maxima   2 + 3 + 2
//   3. median of the three survivors         3
module median_3x3 (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       in_valid, in_border,
    input  wire [9:0] in_x, in_y,
    input  wire [7:0] p11, p12, p13, p21, p22, p23, p31, p32, p33,
    output reg        out_valid, out_border,
    output reg  [9:0] out_x, out_y,
    output reg  [7:0] out_med
);
    function [7:0] min2(input [7:0] a, input [7:0] b); min2 = (a < b) ? a : b; endfunction
    function [7:0] max2(input [7:0] a, input [7:0] b); max2 = (a < b) ? b : a; endfunction

    // Sort three values: compare (a,b), then (max,c), then (min, lower of the second pair).
    function [23:0] sort3(input [7:0] a, input [7:0] b, input [7:0] c);
        reg [7:0] lo, hi, mid;
        begin
            lo    = min2(a, b);
            hi    = max2(a, b);
            mid   = min2(hi, c);
            sort3 = {max2(hi, c), max2(lo, mid), min2(lo, mid)};   // {max, median, min}
        end
    endfunction

    reg  [23:0] c1, c2, c3;
    reg  [7:0]  max_of_min, med_of_med, min_of_max;
    wire [23:0] meds  = sort3(c1[15:8], c2[15:8], c3[15:8]);
    wire [23:0] last3 = sort3(max_of_min, med_of_med, min_of_max);

    always @(posedge clk) begin
        c1 <= sort3(p11, p21, p31);
        c2 <= sort3(p12, p22, p32);
        c3 <= sort3(p13, p23, p33);
        max_of_min <= max2(max2(c1[7:0], c2[7:0]), c3[7:0]);
        med_of_med <= meds[15:8];
        min_of_max <= min2(min2(c1[23:16], c2[23:16]), c3[23:16]);
        out_med    <= last3[15:8];
    end

    reg       v1, v2, b1, b2;
    reg [9:0] x1, x2, y1, y2;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            v1 <= 1'b0; v2 <= 1'b0; out_valid <= 1'b0;
            b1 <= 1'b1; b2 <= 1'b1; out_border <= 1'b1;
            x1 <= 10'd0; x2 <= 10'd0; out_x <= 10'd0;
            y1 <= 10'd0; y2 <= 10'd0; out_y <= 10'd0;
        end else begin
            v1 <= in_valid;  v2 <= v1; out_valid  <= v2;
            b1 <= in_border; b2 <= b1; out_border <= b2;
            x1 <= in_x;      x2 <= x1; out_x      <= x2;
            y1 <= in_y;      y2 <= y1; out_y      <= y2;
        end
    end
endmodule
