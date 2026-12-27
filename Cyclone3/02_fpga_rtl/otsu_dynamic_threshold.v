// otsu_dynamic_threshold.v
// Zero-bin-gated Otsu threshold with exact integer ranking and no divider.
//
// Accumulation: one M9K histogram (256 x 19 bit); only nonzero magnitudes are counted, so H[0]
// never enters the moments. Back-to-back equal bins are handled by forwarding.
//
// Sweep: for every split t = 1..254 with two non-empty classes
//     D = Ns*S0 - W0*ST,   B = W0*W1,   score = D^2 / B
// is ranked by  D^2 * B_best > D_best^2 * B.  D^2 (44 steps) and both cross products (36 steps,
// in parallel) use MSB-first shift-and-add. Ties keep the smallest t.
//     T = max(t_best + 1, MIN_THRESH);  without a valid split the previous T is kept.
//
// Cost: 85 clocks per valid split, 2 per skipped split, then 256 clocks to clear the RAM.
// Widths hold for frames up to 320 x 240: Ns < 2^17, ST < 2^25, B < 2^31, |D| < 2^39.
module otsu_dynamic_threshold #(
    parameter [7:0] DEFAULT_THRESH = 8'd40,
    parameter [7:0] MIN_THRESH     = 8'd10
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       start,       // pulse after the last pixel has drained: run the sweep
    input  wire       discard,     // pulse: clear the histogram, keep the threshold
    output wire       busy,        // 1 = histogram not ready for new pixels
    input  wire       grad_valid,
    input  wire [7:0] grad_in,
    output reg  [7:0] otsu_threshold
);
    localparam [3:0] ST_CLEAR = 4'd0, ST_ACCUM = 4'd1, ST_LATCH = 4'd2, ST_CALC_DB = 4'd3,
                     ST_SUB_D = 4'd4, ST_SQ_D  = 4'd5, ST_CROSS_MUL = 4'd6, ST_EVAL = 4'd7,
                     ST_NEXT  = 4'd8;
    reg [3:0] state;
    assign busy = (state != ST_ACCUM);

    // ---------------- histogram RAM ----------------
    (* ramstyle = "M9K, no_rw_check" *) reg [18:0] hist_ram [0:255];
    reg  [18:0] ram_q;
    reg  [7:0]  bin_k;
    wire        valid_nz = grad_valid && (grad_in != 8'd0) && (state == ST_ACCUM);

    reg         v1, v2;            // read-modify-write pipeline
    reg  [7:0]  g1, g2;
    reg  [18:0] last_cnt;
    wire [18:0] base    = (v2 && (g1 == g2)) ? last_cnt : ram_q;
    wire [18:0] new_cnt = base + 19'd1;

    wire [7:0]  ram_raddr = (state == ST_ACCUM) ? (start ? 8'd1 : grad_in) : bin_k + 8'd1;
    wire        ram_we    = (state == ST_CLEAR) || v1;
    wire [7:0]  ram_waddr = (state == ST_CLEAR) ? bin_k : g1;
    wire [18:0] ram_wdata = (state == ST_CLEAR) ? 19'd0 : new_cnt;
    wire        ram_re    = (state == ST_ACCUM) || (state == ST_NEXT);
    always @(posedge clk) begin
        if (ram_we) hist_ram[ram_waddr] <= ram_wdata;
        if (ram_re) ram_q <= hist_ram[ram_raddr];
    end

    // ---------------- sweep datapath ----------------
    reg  [18:0] total_pixels, w0;
    reg  [26:0] total_moment, sum0;
    wire [18:0] w1     = total_pixels - w0;
    wire [26:0] kh     = bin_k * ram_q;            // embedded multipliers: k*H[k], and below
    reg  [45:0] prod_ns_s0, prod_w0_st;            // Ns*S0, W0*ST
    reg  [35:0] cur_b, best_b;                     // W0*W1
    reg  [43:0] abs_d, mul_d;
    reg  [87:0] cur_d2, best_d2;
    reg  [123:0] cross_cur, cross_best;            // D^2*B_best, D_best^2*B
    reg  [35:0] mul_best_b, mul_cur_b;
    reg  [5:0]  step;
    reg  [7:0]  best_k;
    reg         has_best;

    wire [8:0] t_plus_1  = {1'b0, best_k} + 9'd1;
    wire [7:0] clamped_T = (t_plus_1 < {1'b0, MIN_THRESH}) ? MIN_THRESH : t_plus_1[7:0];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= ST_CLEAR; bin_k <= 8'd0; step <= 6'd0;
            v1 <= 1'b0; v2 <= 1'b0; g1 <= 8'd0; g2 <= 8'd0; last_cnt <= 19'd0;
            total_pixels <= 19'd0; total_moment <= 27'd0; w0 <= 19'd0; sum0 <= 27'd0;
            prod_ns_s0 <= 46'd0; prod_w0_st <= 46'd0; cur_b <= 36'd0; best_b <= 36'd0;
            abs_d <= 44'd0; mul_d <= 44'd0; cur_d2 <= 88'd0; best_d2 <= 88'd0;
            cross_cur <= 124'd0; cross_best <= 124'd0; mul_best_b <= 36'd0; mul_cur_b <= 36'd0;
            best_k <= 8'd0; has_best <= 1'b0;
            otsu_threshold <= DEFAULT_THRESH;
        end else begin
            v1 <= valid_nz; g1 <= grad_in;
            v2 <= v1;       g2 <= g1;
            if (v1) begin
                last_cnt     <= new_cnt;
                total_pixels <= total_pixels + 19'd1;
                total_moment <= total_moment + {19'd0, g1};
            end

            case (state)
                ST_CLEAR: begin
                    total_pixels <= 19'd0; total_moment <= 27'd0;
                    bin_k <= bin_k + 8'd1;
                    if (bin_k == 8'd255) state <= ST_ACCUM;
                end

                ST_ACCUM: begin
                    w0 <= 19'd0; sum0 <= 27'd0; has_best <= 1'b0;
                    if (discard)    begin bin_k <= 8'd0; state <= ST_CLEAR; end
                    else if (start) begin bin_k <= 8'd1; state <= ST_LATCH; end   // bin 1 is being read
                end

                ST_LATCH: begin                                 // ram_q = H[bin_k]
                    w0    <= w0 + ram_q;
                    sum0  <= sum0 + kh;
                    state <= ST_CALC_DB;
                end

                ST_CALC_DB: begin
                    prod_ns_s0 <= total_pixels * sum0;
                    prod_w0_st <= w0 * total_moment;
                    cur_b      <= w0 * w1;
                    state      <= (w0 == 19'd0 || w1 == 19'd0) ? ST_NEXT : ST_SUB_D;
                end

                ST_SUB_D: begin
                    abs_d  <= (prod_ns_s0 >= prod_w0_st) ? prod_ns_s0 - prod_w0_st : prod_w0_st - prod_ns_s0;
                    mul_d  <= (prod_ns_s0 >= prod_w0_st) ? prod_ns_s0 - prod_w0_st : prod_w0_st - prod_ns_s0;
                    cur_d2 <= 88'd0;
                    step   <= 6'd43;
                    state  <= ST_SQ_D;
                end

                ST_SQ_D: begin
                    cur_d2     <= {cur_d2[86:0], 1'b0} + (mul_d[43] ? {44'd0, abs_d} : 88'd0);
                    mul_d      <= {mul_d[42:0], 1'b0};
                    step       <= step - 6'd1;
                    cross_cur  <= 124'd0; cross_best <= 124'd0;
                    mul_best_b <= best_b; mul_cur_b  <= cur_b;
                    if (step == 6'd0) begin step <= 6'd35; state <= ST_CROSS_MUL; end
                end

                ST_CROSS_MUL: begin
                    cross_cur  <= {cross_cur[122:0],  1'b0} + (mul_best_b[35] ? {36'd0, cur_d2}  : 124'd0);
                    cross_best <= {cross_best[122:0], 1'b0} + (mul_cur_b[35]  ? {36'd0, best_d2} : 124'd0);
                    mul_best_b <= {mul_best_b[34:0], 1'b0};
                    mul_cur_b  <= {mul_cur_b[34:0],  1'b0};
                    step       <= step - 6'd1;
                    if (step == 6'd0) state <= ST_EVAL;
                end

                ST_EVAL: begin
                    if (!has_best || cross_cur > cross_best) begin
                        has_best <= 1'b1;
                        best_k   <= bin_k;
                        best_d2  <= cur_d2;
                        best_b   <= cur_b;
                    end
                    state <= ST_NEXT;
                end

                ST_NEXT: begin                                  // H[bin_k + 1] is being read
                    bin_k <= bin_k + 8'd1;
                    if (bin_k == 8'd254) begin
                        if (has_best) otsu_threshold <= clamped_T;
                        bin_k <= 8'd0;
                        state <= ST_CLEAR;
                    end else state <= ST_LATCH;
                end

                default: begin bin_k <= 8'd0; state <= ST_CLEAR; end
            endcase
        end
    end
endmodule
