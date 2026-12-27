// line_buffer_3x3.v
// Two line RAMs and a 3x3 window that ENDS at the accepted sample: p33 = (x,y), p11 = (x-2,y-2).
// Accepts one sample per clock or any slower rate. Latency: 2 clocks.
// is_border = 1 while x < MARGIN or y < MARGIN, i.e. while the window still contains samples that
// are not available. Cascaded stages use MARGIN = 2, 4, 6.
module line_buffer_3x3 #(
    parameter IMG_WIDTH = 160,
    parameter DATA_BITS = 8,
    parameter MARGIN    = 2
)(
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 in_valid,
    input  wire [DATA_BITS-1:0] in_data,
    input  wire [9:0]           in_x, in_y,
    output reg                  win_valid,
    output reg                  is_border,
    output reg  [9:0]           win_x, win_y,
    output reg  [DATA_BITS-1:0] p11, p12, p13, p21, p22, p23, p31, p32, p33
);
    (* ramstyle = "M9K" *) reg [DATA_BITS-1:0] line_ram0 [0:IMG_WIDTH-1];  // row y-2
    (* ramstyle = "M9K" *) reg [DATA_BITS-1:0] line_ram1 [0:IMG_WIDTH-1];  // row y-1

    reg [DATA_BITS-1:0] ram0_q, ram1_q, data_d1;
    reg                 valid_d1;
    reg [9:0]           x_d1, y_d1;

    // A read of column x+1 and the write of column x never share an address.
    always @(posedge clk) begin
        if (in_valid) begin
            ram0_q <= line_ram0[in_x];
            ram1_q <= line_ram1[in_x];
        end
    end
    always @(posedge clk) begin
        if (valid_d1) begin
            line_ram0[x_d1] <= ram1_q;
            line_ram1[x_d1] <= data_d1;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_d1 <= 1'b0; win_valid <= 1'b0; is_border <= 1'b1;
            x_d1 <= 10'd0; y_d1 <= 10'd0; win_x <= 10'd0; win_y <= 10'd0;
        end else begin
            valid_d1  <= in_valid;
            x_d1      <= in_x;
            y_d1      <= in_y;
            win_valid <= valid_d1;
            if (valid_d1) begin
                win_x     <= x_d1;
                win_y     <= y_d1;
                is_border <= (x_d1 < MARGIN) || (y_d1 < MARGIN);
            end
        end
    end

    // Data registers need no reset: every use is qualified by win_valid and is_border.
    always @(posedge clk) begin
        data_d1 <= in_data;
        if (valid_d1) begin
            p11 <= p12; p12 <= p13; p13 <= ram0_q;
            p21 <= p22; p22 <= p23; p23 <= ram1_q;
            p31 <= p32; p32 <= p33; p33 <= data_d1;
        end
    end
endmodule
