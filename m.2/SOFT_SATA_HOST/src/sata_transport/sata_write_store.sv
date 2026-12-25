// Upload store and arm gate.
//
// The console writes 128 little-endian dwords into a host-side shadow and a
// dual-clock data RAM. The write engine reads the RAM asynchronously in the
// link word clock. Upload is complete only after every one of the 128 word
// slots has been written once. Arming never starts a write command; it only
// raises the level consumed by sata_write_cmd. Any upload clears the arm.

module sata_write_store (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        begin_up,
    input  wire        host_we,
    input  wire [15:0] host_waddr,
    input  wire [31:0] host_wdata,
    input  wire [15:0] host_raddr,
    output wire [31:0] host_rdata,
    output wire        host_raddr_ok,
    input  wire        arm_req,
    input  wire        start_ack,

    output wire        armed,
    output wire [31:0] token,
    output wire [7:0]  count,
    output wire        ready,
    output wire        error,
    output wire [31:0] status,

    input  wire        rx_clk,
    input  wire        rx_rst_n,
    input  wire [6:0]  engine_addr,
    output wire [31:0] engine_data,
    input  wire        engine_busy,
    input  wire        engine_issued,
    output wire        armed_rx
);

    reg [31:0] mem [0:127];
    reg [31:0] shadow [0:127];
    reg [127:0] valid;
    reg [31:0] token_q;
    reg [7:0]  count_q;
    reg        arm_q;
    reg        error_q;
    reg [5:0]  arm_consume;

    wire addr_ok = (host_waddr[15:7] == 9'd0);
    wire raddr_ok = (host_raddr[15:7] == 9'd0);
    wire raddr_valid = raddr_ok && valid[host_raddr[6:0]];
    assign host_raddr_ok = raddr_valid;
    assign host_rdata = raddr_valid ? shadow[host_raddr[6:0]] : 32'd0;
    assign engine_data = mem[engine_addr];
    assign token = token_q;

    wire [4:0]  tok_rot = host_waddr[4:0];
    wire [31:0] tok_word = (tok_rot == 5'd0) ? host_wdata :
                           ((host_wdata << tok_rot) |
                            (host_wdata >> (6'd32 - tok_rot)));

    wire ready_q = (count_q == 8'd128);
    assign armed = arm_q;
    assign count = count_q;
    assign ready = ready_q;
    assign error = error_q;

    reg busy_s1, busy_s2, issued_s1, issued_s2;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            busy_s1 <= 1'b0;
            busy_s2 <= 1'b0;
            issued_s1 <= 1'b0;
            issued_s2 <= 1'b0;
        end else begin
            busy_s1 <= engine_busy;
            busy_s2 <= busy_s1;
            issued_s1 <= engine_issued;
            issued_s2 <= issued_s1;
        end
    end

    wire upload_allowed = !arm_q && !busy_s2 && !issued_s2 && !begin_up;
    always @(posedge clk) begin
        if (host_we && addr_ok && upload_allowed) begin
            mem[host_waddr[6:0]] <= host_wdata;
            shadow[host_waddr[6:0]] <= host_wdata;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid <= 128'd0;
            count_q <= 8'd0;
            token_q <= 32'd0;
            arm_q <= 1'b0;
            error_q <= 1'b0;
            arm_consume <= 6'd0;
        end else begin
            if (begin_up) begin
                // A new generation is refused only while the engine is
                // actually busy.  `issued` is sticky evidence from a
                // completed/failed write; the console begin also clears
                // that engine status so an exact-backup restore upload can
                // be armed after a write failure.
                if (busy_s2) begin
                    error_q <= 1'b1;
                end else begin
                    valid <= 128'd0;
                    count_q <= 8'd0;
                    token_q <= 32'd0;
                    arm_q <= 1'b0;
                    error_q <= 1'b0;
                    arm_consume <= 6'd0;
                end
            end else begin
                if (host_we) begin
                    if (!upload_allowed || !addr_ok) begin
                        error_q <= 1'b1;
                    end else if (!valid[host_waddr[6:0]]) begin
                        valid[host_waddr[6:0]] <= 1'b1;
                        count_q <= count_q + 1'b1;
                        token_q <= token_q ^ tok_word;
                    end
                end
                if (arm_req) begin
                    if (ready_q && !busy_s2 && !issued_s2 && !error_q &&
                        !host_we && !begin_up)
                        arm_q <= 1'b1;
                    else
                        error_q <= 1'b1;
                end
                // Consume the arm only after the start pulse has crossed
                // into the rx domain and the engine has sampled it.  The
                // 32-cycle delay is > the 3FF CDC at the 18.75 MHz word
                // clock, so a correct token cannot self-reject.  The token
                // remains for the following FLUSH; a duplicate WRITE start
                // can no longer pass the console's armed check.
                if (start_ack)
                    arm_consume <= 6'd32;
                else if (arm_consume != 6'd0) begin
                    arm_consume <= arm_consume - 1'b1;
                    if (arm_consume == 6'd1)
                        arm_q <= 1'b0;
                end
            end
        end
    end

    reg arm_meta, arm_sync;
    always @(posedge rx_clk or negedge rx_rst_n) begin
        if (!rx_rst_n) begin
            arm_meta <= 1'b0;
            arm_sync <= 1'b0;
        end else begin
            arm_meta <= arm_q;
            arm_sync <= arm_meta;
        end
    end
    assign armed_rx = arm_sync;

    assign status = {16'h2C01, issued_s2, arm_q, ready_q, busy_s2,
                     error_q, 3'b000, count_q};

endmodule
