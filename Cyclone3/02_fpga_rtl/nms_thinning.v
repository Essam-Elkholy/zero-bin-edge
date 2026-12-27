// nms_thinning.v
// Directional non-maximum suppression on packed {dir, mag} words and comparison with the cutoff
// latched from the previous frame. A sample survives if it is >= BOTH directional neighbours.
// Latency: 3 clocks (window 2, decision 1).
module nms_thinning #(
    parameter IMG_WIDTH = 160
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       in_valid,
    input  wire [9:0] in_x, in_y,
    input  wire [7:0] in_mag,
    input  wire [1:0] in_dir,
    input  wire [7:0] threshold,
    output reg        out_valid,
    output reg  [7:0] thinned_mag,
    output reg        edge_bin
);
    wire       wv, wb;
    wire [9:0] w11, w12, w13, w21, w22, w23, w31, w32, w33;
    line_buffer_3x3 #(.IMG_WIDTH(IMG_WIDTH), .DATA_BITS(10), .MARGIN(6)) u_window (
        .clk(clk), .rst_n(rst_n), .in_valid(in_valid), .in_data({in_dir, in_mag}),
        .in_x(in_x), .in_y(in_y), .win_valid(wv), .is_border(wb), .win_x(), .win_y(),
        .p11(w11), .p12(w12), .p13(w13), .p21(w21), .p22(w22), .p23(w23),
        .p31(w31), .p32(w32), .p33(w33));

    reg [7:0] n1, n2;
    always @* begin
        case (w22[9:8])
            2'd0:    begin n1 = w21[7:0]; n2 = w23[7:0]; end   // H: left, right
            2'd1:    begin n1 = w12[7:0]; n2 = w32[7:0]; end   // V: top, bottom
            2'd2:    begin n1 = w13[7:0]; n2 = w31[7:0]; end   // D45: top-right, bottom-left
            default: begin n1 = w11[7:0]; n2 = w33[7:0]; end   // D135: top-left, bottom-right
        endcase
    end
    wire       keep = !wb && (w22[7:0] >= n1) && (w22[7:0] >= n2);
    wire [7:0] thin = keep ? w22[7:0] : 8'd0;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_valid <= 1'b0; thinned_mag <= 8'd0; edge_bin <= 1'b0;
        end else begin
            out_valid   <= wv;
            thinned_mag <= thin;
            edge_bin    <= keep && (w22[7:0] >= threshold);     // threshold is never 0
        end
    end
endmodule
