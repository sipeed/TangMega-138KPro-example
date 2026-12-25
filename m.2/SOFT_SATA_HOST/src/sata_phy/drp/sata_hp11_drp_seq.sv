module sata_hp11_drp_seq #(
    // Integrated targets use 6750 (terminal compare 6749); 14 bits also
    // covers the 12500 default.  Do not exceed 16384.
    parameter integer TIMEOUT_CYCLES = 12500,
    // DROP-only relock release-word override.  Table 12's ROM row already
    // holds the vendor static export value 0x000A2213; table 11's raw vendor
    // task ROM row holds 0x00060000.  Both relock release rows use this
    // parameter so the 3G and 1.5G relock paths share the same runtime value.
    parameter [31:0] RELOCK_RELEASE_WORD = 32'h000A2213
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,
    input  wire        cancel,
    input  wire [3:0]  table_id,
    input  wire        enable,
    output reg         busy,
    output reg         done,
    output reg         error,
    output reg         timeout,
    output reg         seq_commit,
    output wire        commit_t12,
    output reg  [8:0]  index,
    output reg  [23:0] drp_addr,
    output reg         drp_wren,
    output reg  [31:0] drp_wrdata,
    output wire [7:0]  drp_strb,
    output wire        drp_rden,
    input  wire        drp_ready,
    input  wire        drp_rdvld,
    input  wire [31:0] drp_rddata,
    input  wire        drp_resp
);

localparam [1:0] ST_IDLE   = 2'd0;
localparam [1:0] ST_LOOKUP = 2'd1;
localparam [1:0] ST_ARM    = 2'd2;
localparam [1:0] ST_WRITE  = 2'd3;
localparam [13:0] TIMEOUT_LAST = (TIMEOUT_CYCLES > 1) ?
                                  (TIMEOUT_CYCLES - 1) : 14'd0;

reg [1:0]  st;
reg [3:0]  tbl;
reg [13:0] wait_count;
wire [8:0] tbl_len;
wire [23:0] tbl_addr;
wire [31:0] tbl_data;
wire       tbl_valid;
wire       start_table_valid;
wire       relword_row;
wire [31:0] wr_data_eff;

assign start_table_valid = (table_id == 4'd0) || (table_id == 4'd2)
                       || (table_id == 4'd3) || (table_id == 4'd5)
                       || (table_id == 4'd6) || (table_id == 4'd7)
                       || (table_id == 4'd8)
                       || (table_id == 4'd9)
                       || (table_id == 4'd10)
                       || (table_id == 4'd11)
                       || (table_id == 4'd12);
assign drp_strb   = 8'hff;
assign drp_rden   = 1'b0;
// Table-12-qualified commit from the sequencer's own latched table.
assign commit_t12 = seq_commit && (tbl == 4'd12);
// Only the relock release rows are overridable: table 12
// (0x908000, 0x000A2213, entry index 377) and table 11
// (0x908000, 0x00060000, entry index 4); every other row is the ROM value
// unchanged.
assign relword_row = ((tbl == 4'd12) && (tbl_addr == 24'h908000)
                   && (tbl_data == 32'h000A2213))
                  || ((tbl == 4'd11) && (tbl_addr == 24'h908000)
                   && (tbl_data == 32'h00060000));
assign wr_data_eff = relword_row ? RELOCK_RELEASE_WORD : tbl_data;

sata_csr_tables u_tbl (
    .clk       (clk),
    .table_sel (tbl),
    .index     (index),
    .addr      (tbl_addr),
    .data      (tbl_data),
    .len       (tbl_len),
    .valid     (tbl_valid)
);

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        st         <= ST_IDLE;
        tbl        <= 4'd0;
        wait_count <= 14'd0;
        index      <= 9'd0;
        busy       <= 1'b0;
        done       <= 1'b0;
        error      <= 1'b0;
        timeout    <= 1'b0;
        seq_commit <= 1'b0;
        drp_addr   <= 24'b0;
        drp_wren   <= 1'b0;
        drp_wrdata <= 32'b0;
    end else begin
        done  <= 1'b0;
        error <= 1'b0;
        seq_commit <= 1'b0;
        // Request outputs are registers.  Every non-holding path returns them
        // to zero; only the qualified ARM -> WRITE edge below loads a request.
        drp_addr   <= 24'b0;
        drp_wren   <= 1'b0;
        drp_wrdata <= 32'b0;

        case (st)
            ST_IDLE: begin
                busy <= 1'b0;
                if (start) begin
                    tbl        <= table_id;
                    index      <= 9'd0;
                    wait_count <= 14'd0;
                    timeout    <= 1'b0;
                    if (enable && start_table_valid) begin
                        busy  <= 1'b1;
                        error <= 1'b0;
                        st    <= ST_LOOKUP;
                    end else begin
                        done  <= 1'b1;
                        error <= 1'b1;
                        st    <= ST_IDLE;
                    end
                end
            end

            // One registered ROM read cycle.  table_sel/index are stable
            // here, so ST_ARM sees the matching row.
            ST_LOOKUP: begin
                if (cancel || !enable) begin
                    st         <= ST_IDLE;
                    busy       <= 1'b0;
                    done       <= 1'b1;
                    error      <= 1'b1;
                    timeout    <= 1'b0;
                    wait_count <= 14'd0;
                end else begin
                    st <= ST_ARM;
                end
            end

            // Re-arm with the request low. A late ready is ignored here and
            // cannot be consumed as completion of the next table entry.
            ST_ARM: begin
                if (cancel || !enable) begin
                    st         <= ST_IDLE;
                    busy       <= 1'b0;
                    done       <= 1'b1;
                    error      <= 1'b1;
                    timeout    <= 1'b0;
                    wait_count <= 14'd0;
                end else if (drp_ready) begin
                    if (wait_count >= TIMEOUT_LAST) begin
                        st         <= ST_IDLE;
                        busy       <= 1'b0;
                        done       <= 1'b1;
                        error      <= 1'b1;
                        timeout    <= 1'b1;
                        wait_count <= 14'd0;
                    end else begin
                        wait_count <= wait_count + 14'd1;
                    end
                end else if (!tbl_valid || (tbl_len == 9'd0)) begin
                    st         <= ST_IDLE;
                    busy       <= 1'b0;
                    done       <= 1'b1;
                    error      <= 1'b1;
                    timeout    <= 1'b0;
                    wait_count <= 14'd0;
                end else begin
                    wait_count <= 14'd0;
                    st         <= ST_WRITE;
                    drp_addr   <= tbl_addr;
                    drp_wren   <= 1'b1;
                    drp_wrdata <= wr_data_eff;
                end
            end

            ST_WRITE: begin
                if (cancel || !enable) begin
                    st           <= ST_IDLE;
                    busy         <= 1'b0;
                    done         <= 1'b1;
                    error        <= 1'b1;
                    timeout      <= 1'b0;
                    wait_count   <= 14'd0;
                end else if (!tbl_valid || (tbl_len == 9'd0)) begin
                    st         <= ST_IDLE;
                    busy       <= 1'b0;
                    done       <= 1'b1;
                    error      <= 1'b1;
                    timeout    <= 1'b0;
                    wait_count <= 14'd0;
                end else if (drp_ready) begin
                    wait_count <= 14'd0;
                    if (drp_resp) begin
                        st      <= ST_IDLE;
                        busy    <= 1'b0;
                        done    <= 1'b1;
                        error   <= 1'b1;
                        timeout <= 1'b0;
                    end else if (index + 9'd1 >= tbl_len) begin
                        st      <= ST_IDLE;
                        busy    <= 1'b0;
                        done  <= 1'b1;
                        error <= 1'b0;
                        timeout <= 1'b0;
                        seq_commit <= 1'b1;
                    end else begin
                        index <= index + 9'd1;
                        st    <= ST_LOOKUP;
                    end
                end else if (wait_count >= TIMEOUT_LAST) begin
                    st         <= ST_IDLE;
                    busy       <= 1'b0;
                    done       <= 1'b1;
                    error      <= 1'b1;
                    timeout    <= 1'b1;
                    wait_count <= 14'd0;
                end else begin
                    wait_count <= wait_count + 14'd1;
                    // Hold the complete request through the accepting ready
                    // edge; all exit branches take the sequential zero default.
                    drp_addr   <= drp_addr;
                    drp_wren   <= drp_wren;
                    drp_wrdata <= drp_wrdata;
                end
            end

            default: begin
                st         <= ST_IDLE;
                busy       <= 1'b0;
                done       <= 1'b1;
                error      <= 1'b1;
                timeout    <= 1'b0;
                index        <= 9'd0;
                wait_count   <= 14'd0;
            end
        endcase
    end
end

// Read-data inputs are present for interface symmetry; the replay is write-only.
wire _unused_read = &{1'b0, drp_rdvld, drp_rddata};

endmodule
