module uart_apb_slave #(
    parameter int unsigned CLK_FREQ_HZ  = 100_000_000,
    parameter int unsigned DEFAULT_BAUD = 115200
) (
    input  logic        PCLK,
    input  logic        PRESETn,
    input  logic        PSEL,
    input  logic        PENABLE,
    input  logic        PWRITE,
    input  logic [31:0] PADDR,
    input  logic [31:0] PWDATA,
    output logic [31:0] PRDATA,
    output logic        PREADY,
    output logic        PSLVERR,

    output logic        tx_en_o,
    output logic        rx_en_o,
    output logic        tx_start_o,
    output logic [7:0]  tx_data_o,
    input  logic        tx_busy_i,
    input  logic [7:0]  rx_data_i,
    input  logic        rx_done_i,
    input  logic        rx_busy_i,
    input  logic        rx_start_edge_i,
    output logic [15:0] baud_div_active_o
);

    localparam logic [11:0] ADDR_CTRL     = 12'h000;
    localparam logic [11:0] ADDR_STATUS   = 12'h004;
    localparam logic [11:0] ADDR_TXDATA   = 12'h008;
    localparam logic [11:0] ADDR_RXDATA   = 12'h00C;
    localparam logic [11:0] ADDR_BAUD_DIV = 12'h010;

    localparam logic [15:0] DEFAULT_BAUD_DIV =
        16'((CLK_FREQ_HZ + (8 * DEFAULT_BAUD)) / (16 * DEFAULT_BAUD));

    logic        tx_en_reg;
    logic        rx_en_reg;
    logic [7:0]  rx_data_reg;
    logic        rx_valid_reg;
    logic        rx_overrun_reg;
    logic [15:0] baud_div_shadow;
    logic [15:0] baud_div_active;

    logic apb_access;
    logic txdata_wr_access;
    logic apb_xfer_done;
    logic rxdata_rd_done;
    logic tx_ready_flag;

    assign tx_en_o           = tx_en_reg;
    assign rx_en_o           = rx_en_reg;
    assign baud_div_active_o = baud_div_active;
    assign tx_ready_flag     = tx_en_reg && !tx_busy_i;

    assign PSLVERR = 1'b0;

    assign apb_access       = PSEL && PENABLE;
    assign txdata_wr_access = apb_access && PWRITE && (PADDR[11:0] == ADDR_TXDATA);

    assign PREADY = (txdata_wr_access && tx_en_reg && tx_busy_i) ? 1'b0 : 1'b1;

    assign apb_xfer_done  = apb_access && PREADY;
    assign rxdata_rd_done = apb_xfer_done && !PWRITE && (PADDR[11:0] == ADDR_RXDATA);

    assign tx_start_o = txdata_wr_access && tx_en_reg && !tx_busy_i;
    assign tx_data_o  = PWDATA[7:0];

    always_comb begin
        PRDATA = 32'd0;
        if (PSEL && !PWRITE) begin
            case (PADDR[11:0])
                ADDR_CTRL:     PRDATA = {30'd0, rx_en_reg, tx_en_reg};
                ADDR_STATUS:   PRDATA = {29'd0, rx_overrun_reg, rx_valid_reg, tx_ready_flag};
                ADDR_RXDATA:   PRDATA = {24'd0, rx_data_reg};
                ADDR_BAUD_DIV: PRDATA = {16'd0, baud_div_shadow};
                default:       PRDATA = 32'd0;
            endcase
        end
    end

    always_ff @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            tx_en_reg       <= 1'b0;
            rx_en_reg       <= 1'b0;
            baud_div_shadow <= DEFAULT_BAUD_DIV;
            baud_div_active <= DEFAULT_BAUD_DIV;
        end else begin
            if (apb_xfer_done && PWRITE) begin
                case (PADDR[11:0])
                    ADDR_CTRL: begin
                        tx_en_reg <= PWDATA[0];
                        rx_en_reg <= PWDATA[1];
                    end
                    ADDR_BAUD_DIV: begin
                        baud_div_shadow <= PWDATA[15:0];
                    end
                    default: ;
                endcase
            end

            if (!tx_busy_i && !rx_busy_i && !tx_start_o && !rx_start_edge_i) begin
                baud_div_active <= baud_div_shadow;
            end
        end
    end

    always_ff @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            rx_data_reg    <= 8'd0;
            rx_valid_reg   <= 1'b0;
            rx_overrun_reg <= 1'b0;
        end else begin
            case ({rx_done_i, rxdata_rd_done})
                2'b11: begin
                    rx_data_reg    <= rx_data_i;
                    rx_valid_reg   <= 1'b1;
                    rx_overrun_reg <= 1'b0;
                end
                2'b10: begin
                    if (!rx_valid_reg) begin
                        rx_data_reg  <= rx_data_i;
                        rx_valid_reg <= 1'b1;
                    end else begin
                        rx_overrun_reg <= 1'b1;
                    end
                end
                2'b01: begin
                    rx_valid_reg   <= 1'b0;
                    rx_overrun_reg <= 1'b0;
                end
                default: ;
            endcase
        end
    end

endmodule
