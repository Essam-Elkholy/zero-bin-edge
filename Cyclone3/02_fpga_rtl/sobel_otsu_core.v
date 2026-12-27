// sobel_otsu_core.v
// The complete streaming core without any host interface:
//   median -> Sobel + direction -> NMS -> zero-bin-gated Otsu (applied to the NEXT frame).
//
// Input : in_sof (pulse, or together with nothing else) starts a frame; then IMG_WIDTH*IMG_HEIGHT
//         pixels in raster order, one per clock while in_ready = 1.
// Output: one result per input pixel in the same order. The result at (x,y) belongs to the image
//         position (x-3,y-3); it is 0 while x < 6 or y < 6.
// After the last pixel the core drains, sweeps the histogram and clears it (in_ready = 0).
// A start-of-frame in the middle of a frame discards the incomplete histogram.
module sobel_otsu_core #(
    parameter IMG_WIDTH  = 160,
    parameter IMG_HEIGHT = 120
)(
    input  wire       clk,
    input  wire       rst_n,
    output wire       in_ready,
    input  wire       in_sof,
    input  wire       in_valid,
    input  wire [7:0] in_data,
    output wire       out_valid,
    output wire [7:0] out_mag,        // thinned magnitude
    output wire       out_edge,       // out_mag >= threshold of the previous frame
    output wire [7:0] threshold,      // currently applied threshold
    output reg        frame_done      // pulse: threshold of the completed frame is valid
);
    localparam [5:0] DRAIN_CLKS = 6'd47;            // 48 clocks, more than the pipeline depth
    localparam [2:0] S_RUN = 3'd0, S_DRAIN = 3'd1, S_START = 3'd2, S_WAIT1 = 3'd3, S_WAIT = 3'd4;

    reg  [2:0] fstate;
    reg  [5:0] drain_cnt;
    reg  [9:0] x, y;
    reg        partial, otsu_start, otsu_discard;
    wire       otsu_busy;

    assign in_ready = (fstate == S_RUN) && !otsu_busy;
    wire accept = in_ready && in_valid && !in_sof;
    wire last   = (x == IMG_WIDTH - 1) && (y == IMG_HEIGHT - 1);

    reg        pv;
    reg  [7:0] pd;
    reg  [9:0] px, py;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fstate <= S_RUN; drain_cnt <= 6'd0; partial <= 1'b0; frame_done <= 1'b0;
            otsu_start <= 1'b0; otsu_discard <= 1'b0;
            x <= 10'd0; y <= 10'd0; px <= 10'd0; py <= 10'd0; pd <= 8'd0; pv <= 1'b0;
        end else begin
            otsu_start <= 1'b0; otsu_discard <= 1'b0; frame_done <= 1'b0;
            pv <= accept; pd <= in_data; px <= x; py <= y;
            case (fstate)
                S_RUN: begin
                    if (in_ready && in_sof) begin
                        x <= 10'd0; y <= 10'd0;
                        if (x != 10'd0 || y != 10'd0) begin
                            partial <= 1'b1; drain_cnt <= DRAIN_CLKS; fstate <= S_DRAIN;
                        end
                    end else if (accept) begin
                        x <= (x == IMG_WIDTH - 1) ? 10'd0 : x + 10'd1;
                        if (x == IMG_WIDTH - 1) y <= last ? 10'd0 : y + 10'd1;
                        if (last) begin
                            partial <= 1'b0; drain_cnt <= DRAIN_CLKS; fstate <= S_DRAIN;
                        end
                    end
                end
                S_DRAIN: begin
                    drain_cnt <= drain_cnt - 6'd1;
                    if (drain_cnt == 6'd0) fstate <= S_START;
                end
                S_START: begin otsu_start <= !partial; otsu_discard <= partial; fstate <= S_WAIT1; end
                S_WAIT1: fstate <= S_WAIT;                      // busy rises one clock after the pulse
                S_WAIT:  if (!otsu_busy) begin frame_done <= !partial; fstate <= S_RUN; end
                default: fstate <= S_RUN;
            endcase
        end
    end

    // ---------------- stage 1: 3x3 median ----------------
    wire       av, ab; wire [9:0] ax, ay;
    wire [7:0] a11, a12, a13, a21, a22, a23, a31, a32, a33;
    line_buffer_3x3 #(.IMG_WIDTH(IMG_WIDTH), .DATA_BITS(8), .MARGIN(2)) u_win_median (
        .clk(clk), .rst_n(rst_n), .in_valid(pv), .in_data(pd), .in_x(px), .in_y(py),
        .win_valid(av), .is_border(ab), .win_x(ax), .win_y(ay),
        .p11(a11), .p12(a12), .p13(a13), .p21(a21), .p22(a22), .p23(a23), .p31(a31), .p32(a32), .p33(a33));

    wire       mv, mb; wire [9:0] mx, my; wire [7:0] med;
    median_3x3 u_median (
        .clk(clk), .rst_n(rst_n), .in_valid(av), .in_border(ab), .in_x(ax), .in_y(ay),
        .p11(a11), .p12(a12), .p13(a13), .p21(a21), .p22(a22), .p23(a23), .p31(a31), .p32(a32), .p33(a33),
        .out_valid(mv), .out_border(mb), .out_x(mx), .out_y(my), .out_med(med));

    // ---------------- stage 2: Sobel magnitude and direction ----------------
    wire       bv, bb; wire [9:0] bx, by;
    wire [7:0] b11, b12, b13, b21, b22, b23, b31, b32, b33;
    line_buffer_3x3 #(.IMG_WIDTH(IMG_WIDTH), .DATA_BITS(8), .MARGIN(4)) u_win_sobel (
        .clk(clk), .rst_n(rst_n), .in_valid(mv), .in_data(med), .in_x(mx), .in_y(my),
        .win_valid(bv), .is_border(bb), .win_x(bx), .win_y(by),
        .p11(b11), .p12(b12), .p13(b13), .p21(b21), .p22(b22), .p23(b23), .p31(b31), .p32(b32), .p33(b33));

    wire       sv; wire [9:0] sx, sy; wire [7:0] mag; wire [1:0] dir;
    sobel_kernel u_sobel (
        .clk(clk), .rst_n(rst_n), .in_valid(bv), .in_border(bb), .in_x(bx), .in_y(by),
        .p11(b11), .p12(b12), .p13(b13), .p21(b21), .p23(b23), .p31(b31), .p32(b32), .p33(b33),
        .out_valid(sv), .out_x(sx), .out_y(sy), .out_mag(mag), .out_dir(dir));

    // ---------------- stages 3 and 5: thinning and binarization ----------------
    nms_thinning #(.IMG_WIDTH(IMG_WIDTH)) u_nms (
        .clk(clk), .rst_n(rst_n), .in_valid(sv), .in_x(sx), .in_y(sy), .in_mag(mag), .in_dir(dir),
        .threshold(threshold), .out_valid(out_valid), .thinned_mag(out_mag), .edge_bin(out_edge));

    // ---------------- stage 4: Otsu threshold for the next frame ----------------
    otsu_dynamic_threshold u_otsu (
        .clk(clk), .rst_n(rst_n), .start(otsu_start), .discard(otsu_discard), .busy(otsu_busy),
        .grad_valid(out_valid), .grad_in(out_mag), .otsu_threshold(threshold));
endmodule
