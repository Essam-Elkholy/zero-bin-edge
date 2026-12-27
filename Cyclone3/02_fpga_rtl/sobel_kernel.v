// sobel_kernel.v
// L1 Sobel magnitude and direction, 3 clocks, no multipliers and no divider.
//   Gx = right - left, Gy = top - bottom,  G = min(255, (|Gx| + |Gy|) >> 1)
//   dir: 0 = H (12|Gy| <= 5|Gx|), 1 = V (12|Gx| <= 5|Gy|), 2 = D45 (GxGy >= 0), 3 = D135
module sobel_kernel (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       in_valid, in_border,
    input  wire [9:0] in_x, in_y,
    input  wire [7:0] p11, p12, p13, p21, p23, p31, p32, p33,
    output reg        out_valid,
    output reg  [9:0] out_x, out_y,
    output reg  [7:0] out_mag,
    output reg  [1:0] out_dir
);
    reg [10:0] gx_pos, gx_neg, gy_pos, gy_neg, ax, ay;
    reg        gx_lt0, gy_lt0;

    wire [11:0] sum  = {1'b0, ax} + {1'b0, ay};
    wire [14:0] ax5  = {2'b00, ax, 2'b00} + {4'b0000, ax};          // 4a + a
    wire [14:0] ay5  = {2'b00, ay, 2'b00} + {4'b0000, ay};
    wire [14:0] ax12 = {1'b0, ax, 3'b000} + {2'b00, ax, 2'b00};     // 8a + 4a
    wire [14:0] ay12 = {1'b0, ay, 3'b000} + {2'b00, ay, 2'b00};

    reg       v1, v2, b1, b2;
    reg [9:0] x1, x2, y1, y2;

    always @(posedge clk) begin
        // stage 1: partial sums
        gx_pos <= {3'd0, p13} + {2'd0, p23, 1'b0} + {3'd0, p33};
        gx_neg <= {3'd0, p11} + {2'd0, p21, 1'b0} + {3'd0, p31};
        gy_pos <= {3'd0, p11} + {2'd0, p12, 1'b0} + {3'd0, p13};
        gy_neg <= {3'd0, p31} + {2'd0, p32, 1'b0} + {3'd0, p33};
        // stage 2: absolute values and signs
        gx_lt0 <= gx_pos < gx_neg;
        gy_lt0 <= gy_pos < gy_neg;
        ax     <= (gx_pos < gx_neg) ? gx_neg - gx_pos : gx_pos - gx_neg;
        ay     <= (gy_pos < gy_neg) ? gy_neg - gy_pos : gy_pos - gy_neg;
        // stage 3: clipped magnitude and direction (a zero component is always caught by H or V)
        out_mag <= b2 ? 8'd0 : (sum[11:9] != 3'd0) ? 8'd255 : sum[8:1];
        out_dir <= (ay12 <= ax5) ? 2'd0 : (ax12 <= ay5) ? 2'd1 : (gx_lt0 == gy_lt0) ? 2'd2 : 2'd3;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            v1 <= 1'b0; v2 <= 1'b0; out_valid <= 1'b0;
            b1 <= 1'b1; b2 <= 1'b1;
            x1 <= 10'd0; x2 <= 10'd0; out_x <= 10'd0;
            y1 <= 10'd0; y2 <= 10'd0; out_y <= 10'd0;
        end else begin
            v1 <= in_valid;  v2 <= v1; out_valid <= v2;
            b1 <= in_border; b2 <= b1;
            x1 <= in_x;      x2 <= x1; out_x <= x2;
            y1 <= in_y;      y2 <= y1; out_y <= y2;
        end
    end
endmodule
