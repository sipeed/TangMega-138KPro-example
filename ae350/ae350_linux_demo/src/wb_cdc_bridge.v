// wb_cdc_bridge — classic Wishbone clock-domain-crossing bridge, single
// outstanding, data-stable-before-toggle handshake.

`default_nettype none

module wb_cdc_bridge #(
    parameter integer ADDR_W = 30
) (
    // ---- Domain A: glue / Extended-AHB HCLK (source).  Wishbone slave. ----
    input  wire              clk_a,
    input  wire              rst_n_a,
    input  wire [ADDR_W-1:0] s_adr,
    input  wire [31:0]       s_dat_w,
    input  wire [3:0]        s_sel,
    input  wire              s_cyc,
    input  wire              s_stb,
    input  wire              s_we,
    output reg  [31:0]       s_dat_r,
    output wire              s_ack,
    output wire              s_err,

    // ---- Domain B: DDR data memory / DDR_HCLK (destination).  WB master. ----
    input  wire              clk_b,
    input  wire              rst_n_b,
    output reg  [ADDR_W-1:0] m_adr,
    output reg  [31:0]       m_dat_w,
    output reg  [3:0]        m_sel,
    output reg               m_cyc,
    output reg               m_stb,
    output reg               m_we,
    input  wire [31:0]       m_dat_r,
    input  wire              m_ack,
    input  wire              m_err
);

    localparam [1:0] A_IDLE    = 2'd0;
    localparam [1:0] A_WAIT    = 2'd1;
    // A_ACK is a ONE-cycle state: s_ack is high only while a_state==A_ACK.
    localparam [1:0] A_ACK     = 2'd2;
    localparam [1:0] A_CAPTURE = 2'd3;

    reg [1:0]        a_state;
    // Input pipeline: registered copy of the source command bus.
    reg [ADDR_W-1:0] in_adr_q;
    reg [31:0]       in_dat_w_q;
    reg [3:0]        in_sel_q;
    reg              in_we_q;
    reg [ADDR_W-1:0] cmd_adr_a;
    reg [31:0]       cmd_dat_a;
    reg [3:0]        cmd_sel_a;
    reg              cmd_we_a;
    reg              req_tgl_a;
    reg              ack_seen_a;
    reg              resp_err_a;
    (* syn_preserve = 1, syn_keep = 1 *) reg        ack_sync1_a;
    (* syn_preserve = 1, syn_keep = 1 *) reg        ack_sync2_a;
    (* syn_preserve = 1, syn_keep = 1 *) reg [1:0]  b_ready_sync_a;
    reg              b_ready_d_a;
    (* syn_preserve = 1, syn_keep = 1 *) reg [1:0]  b_armed_sync_a;

    wire a_req    = s_cyc & s_stb;
    wire b_ready_a = b_ready_sync_a[1];
    wire b_armed_a = b_armed_sync_a[1];
    wire b_reset_event_a = b_ready_d_a & ~b_ready_a;

    assign s_ack = (a_state == A_ACK);
    assign s_err = s_ack & resp_err_a;

    // Synchronize the B-domain response toggle and B reset into A.
    always @(posedge clk_a or negedge rst_n_a) begin
        if (!rst_n_a) begin
            ack_sync1_a    <= 1'b0;
            ack_sync2_a    <= 1'b0;
            b_ready_sync_a <= 2'b00;
            b_ready_d_a    <= 1'b0;
            b_armed_sync_a <= 2'b00;
        end else begin
            ack_sync1_a    <= ack_tgl_b;
            ack_sync2_a    <= ack_sync1_a;
            b_ready_sync_a <= {b_ready_sync_a[0], rst_n_b};
            b_ready_d_a    <= b_ready_a;
            b_armed_sync_a <= {b_armed_sync_a[0], b_armed_b};
        end
    end

    always @(posedge clk_a or negedge rst_n_a) begin
        if (!rst_n_a) begin
            in_adr_q   <= {ADDR_W{1'b0}};
            in_dat_w_q <= 32'b0;
            in_sel_q   <= 4'b0;
            in_we_q    <= 1'b0;
        end else begin
            in_adr_q   <= s_adr;
            in_dat_w_q <= s_dat_w;
            in_sel_q   <= s_sel;
            in_we_q    <= s_we;
        end
    end

    always @(posedge clk_a or negedge rst_n_a) begin
        if (!rst_n_a) begin
            a_state   <= A_IDLE;
            cmd_adr_a <= {ADDR_W{1'b0}};
            cmd_dat_a <= 32'b0;
            cmd_sel_a <= 4'b0;
            cmd_we_a  <= 1'b0;
            req_tgl_a <= 1'b0;
            ack_seen_a <= 1'b0;
            s_dat_r   <= 32'b0;
            resp_err_a <= 1'b0;
        end else begin
            case (a_state)
                A_IDLE: begin
                    ack_seen_a <= ack_sync2_a;
                    if (a_req && b_ready_a && b_armed_a) begin
                        a_state <= A_CAPTURE;
                    end
                end

                A_CAPTURE: begin
                    if (!b_ready_a || !b_armed_a) begin
                        s_dat_r    <= 32'b0;
                        resp_err_a <= 1'b1;
                        a_state    <= A_ACK;
                    end else begin
                        cmd_adr_a <= in_adr_q;
                        cmd_dat_a <= in_dat_w_q;
                        cmd_sel_a <= in_sel_q;
                        cmd_we_a  <= in_we_q;
                        req_tgl_a <= ~req_tgl_a;
                        resp_err_a <= 1'b0;
                        a_state   <= A_WAIT;
                    end
                end

                A_WAIT: begin
                    if (b_reset_event_a) begin
                        s_dat_r  <= 32'b0;
                        resp_err_a <= 1'b1;
                        a_state  <= A_ACK;
                    end else if (ack_sync2_a != ack_seen_a) begin
                        ack_seen_a <= ack_sync2_a;
                        // B held this word stable since it toggled the ack.
                        s_dat_r    <= resp_dat_b;
                        resp_err_a <= resp_err_b;
                        a_state    <= A_ACK;
                    end
                end

                A_ACK: begin
                    a_state <= A_IDLE;
                end

                default: a_state <= A_IDLE;
            endcase
        end
    end

    localparam [1:0] B_IDLE = 2'd0;
    localparam [1:0] B_ACT  = 2'd1;

    reg [1:0]        b_state;
    reg [ADDR_W-1:0] cmd_adr_b;
    reg [31:0]       cmd_dat_b;
    reg [3:0]        cmd_sel_b;
    reg              cmd_we_b;
    (* syn_preserve = 1, syn_keep = 1 *) reg        req_sync1_b;
    (* syn_preserve = 1, syn_keep = 1 *) reg        req_sync2_b;
    reg              req_seen_b;
    reg              ack_tgl_b;
    reg [31:0]       resp_dat_b;
    reg              resp_err_b;
    (* syn_preserve = 1, syn_keep = 1 *) reg [1:0]  a_rst_sync_b;
    reg        [1:0] b_warm_b;

    wire b_req_edge   = (req_sync2_b != req_seen_b);
    // Armed only after the request/reset synchronizers have settled post-reset.
    wire b_edge_armed = (b_warm_b == 2'b11);
    wire b_armed_b    = b_edge_armed;

    always @(posedge clk_b or negedge rst_n_b) begin
        if (!rst_n_b) begin
            req_sync1_b  <= 1'b0;
            req_sync2_b  <= 1'b0;
            a_rst_sync_b <= 2'b00;
        end else begin
            req_sync1_b  <= req_tgl_a;
            req_sync2_b  <= req_sync1_b;
            a_rst_sync_b <= {a_rst_sync_b[0], rst_n_a};
        end
    end

    always @(posedge clk_b or negedge rst_n_b) begin
        if (!rst_n_b)
            b_warm_b <= 2'b00;
        else if (!b_edge_armed)
            b_warm_b <= b_warm_b + 1'b1;
    end

    always @(posedge clk_b or negedge rst_n_b) begin
        if (!rst_n_b) begin
            b_state    <= B_IDLE;
            cmd_adr_b  <= {ADDR_W{1'b0}};
            cmd_dat_b  <= 32'b0;
            cmd_sel_b  <= 4'b0;
            cmd_we_b   <= 1'b0;
            ack_tgl_b  <= 1'b0;
            resp_dat_b <= 32'b0;
            resp_err_b <= 1'b0;
            m_adr      <= {ADDR_W{1'b0}};
            m_dat_w    <= 32'b0;
            m_sel      <= 4'b0;
            m_cyc      <= 1'b0;
            m_stb      <= 1'b0;
            m_we       <= 1'b0;
        end else begin
            case (b_state)
                B_IDLE: begin
                    m_cyc <= 1'b0;
                    m_stb <= 1'b0;
                    if (!a_rst_sync_b[1] || !b_edge_armed) begin
                        req_seen_b <= req_sync2_b;
                    end else if (b_req_edge) begin
                        req_seen_b <= req_sync2_b;
                        cmd_adr_b  <= cmd_adr_a;
                        cmd_dat_b  <= cmd_dat_a;
                        cmd_sel_b  <= cmd_sel_a;
                        cmd_we_b   <= cmd_we_a;
                        // Drive the B-domain WB master from the held register.
                        m_adr      <= cmd_adr_a;
                        m_dat_w    <= cmd_dat_a;
                        m_sel      <= cmd_sel_a;
                        m_we       <= cmd_we_a;
                        m_cyc      <= 1'b1;
                        m_stb      <= 1'b1;
                        b_state    <= B_ACT;
                    end
                end

                B_ACT: begin
                    if (m_ack || m_err) begin
                        // Capture and hold the response for A to sample.
                        resp_dat_b <= m_dat_r;
                        resp_err_b <= m_err;
                        m_cyc      <= 1'b0;
                        m_stb      <= 1'b0;
                        ack_tgl_b  <= ~ack_tgl_b;
                        b_state    <= B_IDLE;
                    end
                end

                default: b_state <= B_IDLE;
            endcase
        end
    end

endmodule

`default_nettype wire
