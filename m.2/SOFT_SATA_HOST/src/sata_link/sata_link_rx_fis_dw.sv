module sata_link_rx_fis_dw (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        s_valid,
    input  wire [63:0] s_data,
    input  wire [1:0]  s_mask,
    input  wire        s_last,
    input  wire        s_err,
    output wire        s_ready,

    output wire        m_valid,
    output wire [31:0] m_data,
    output wire        m_last,
    output reg         m_err,
    input  wire        m_ready
);

    reg        active;
    reg [31:0] lo;
    reg [31:0] hi;
    reg [1:0]  mask_q;
    reg        last_q;
    reg        phase;

    assign s_ready = rst_n && (!active || (active && phase && m_ready));
    assign m_valid = active && mask_q[phase];
    assign m_data  = phase ? hi : lo;
    assign m_last  = active && mask_q[phase] && last_q
                   && (phase || !mask_q[1]);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            active <= 1'b0;
            lo     <= 32'd0;
            hi     <= 32'd0;
            mask_q <= 2'b00;
            last_q <= 1'b0;
            phase  <= 1'b0;
            m_err  <= 1'b0;
        end else begin
            if (s_err)
                m_err <= 1'b1;
            else if (m_ready)
                m_err <= 1'b0;

            if (!active) begin
                if (s_valid) begin
                    active <= 1'b1;
                    lo     <= s_data[31:0];
                    hi     <= s_data[63:32];
                    mask_q <= s_mask;
                    last_q <= s_last;
                    phase  <= 1'b0;
                end
            end else if (mask_q == 2'b00) begin
                active <= 1'b0;
                phase  <= 1'b0;
            end else if (m_ready) begin
                if (!phase && mask_q[1]) begin
                    phase <= 1'b1;
                end else if (phase && s_valid) begin
                    active <= 1'b1;
                    lo     <= s_data[31:0];
                    hi     <= s_data[63:32];
                    mask_q <= s_mask;
                    last_q <= s_last;
                    phase  <= 1'b0;
                end else begin
                    active <= 1'b0;
                    phase  <= 1'b0;
                end
            end
        end
    end

endmodule
