// ---------------------------------------------------------------------------
// ahb_mux2 — 2:1 AHB arbiter/mux in front of the AE350 customized DDR bridge.
//
// Port 0 is the AE350 A25 data-memory AHB master (the existing DDR_H* signals).
// Port 1 is the fabric DMA master produced by wb_ahb_master (plus a level
// request/grant handshake).  The mux presents a single AHB master to the
// existing gw_ahb_ddr3_top slave port.
//
// Policy: the CPU port (0) has priority.  Port 1 is granted only when port 0
// has no transfer in flight (HTRANS == IDLE) and the bridge is ready.  The
// grant is held for the whole AHB transaction (address + data phase) as
// signalled by p1_req, so a burst on either port is never cut mid-transfer.
// Because the bridge serializes one beat at a time and the fabric DMA issues
// single beats, a CPU burst merely delays (never corrupts) a DMA transfer.
//
// Bus protocol: the non-granted master sees HREADY=0, which makes it hold its
// address/control, exactly as required by AMBA AHB.
//
// ---------------------------------------------------------------------------
`default_nettype none

module ahb_mux2 (
    input  wire        clk,
    input  wire        rst_n,

    // Port 0: AE350 CPU master side (inputs driven by the SoC).
    input  wire [31:0] p0_haddr,
    input  wire [2:0]  p0_hburst,
    input  wire [3:0]  p0_hprot,
    input  wire [2:0]  p0_hsize,
    input  wire [1:0]  p0_htrans,
    input  wire [63:0] p0_hwdata,
    input  wire        p0_hwrite,
    output wire [63:0] p0_hrdata,
    output wire        p0_hready,
    output wire        p0_hresp,

    // Port 1: fabric DMA bridge master side.
    input  wire [31:0] p1_haddr,
    input  wire [2:0]  p1_hburst,
    input  wire [3:0]  p1_hprot,
    input  wire [2:0]  p1_hsize,
    input  wire [1:0]  p1_htrans,
    input  wire [63:0] p1_hwdata,
    input  wire        p1_hwrite,
    input  wire        p1_req,
    output wire        p1_grant,
    output wire [63:0] p1_hrdata,
    output wire        p1_hready,
    output wire        p1_hresp,

    // Single AHB master to the DDR bridge (gw_ahb_ddr3_top slave port).
    output wire [31:0] s_haddr,
    output wire [2:0]  s_hburst,
    output wire [3:0]  s_hprot,
    output wire [2:0]  s_hsize,
    output wire [1:0]  s_htrans,
    output wire [63:0] s_hwdata,
    output wire        s_hwrite,
    input  wire [63:0] s_hrdata,
    input  wire        s_hready,
    input  wire        s_hresp
);

    reg grant1;

    // Port 0 is active while it presents a transfer or while the bridge is
    // still finishing one.  Port 1 holds the bus for its whole transaction.
    wire p0_active = (p0_htrans != 2'b00);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            grant1 <= 1'b0;
        end else if (!grant1) begin
            if (p1_req && !p0_active && s_hready)
                grant1 <= 1'b1;
        end else begin
            if (!p1_req)
                grant1 <= 1'b0;
        end
    end

    assign s_haddr  = grant1 ? p1_haddr  : p0_haddr;
    assign s_hburst = grant1 ? p1_hburst : p0_hburst;
    assign s_hprot  = grant1 ? p1_hprot  : p0_hprot;
    assign s_hsize  = grant1 ? p1_hsize  : p0_hsize;
    assign s_htrans = grant1 ? p1_htrans : p0_htrans;
    assign s_hwdata = grant1 ? p1_hwdata : p0_hwdata;
    assign s_hwrite = grant1 ? p1_hwrite : p0_hwrite;

    assign p0_hrdata = s_hrdata;
    assign p0_hresp  = grant1 ? 1'b0 : s_hresp;
    assign p0_hready = grant1 ? 1'b0 : s_hready;

    assign p1_hrdata = s_hrdata;
    assign p1_hresp  = grant1 ? s_hresp : 1'b0;
    assign p1_hready = grant1 ? s_hready : 1'b0;

    assign p1_grant = grant1;

endmodule

`default_nettype wire
