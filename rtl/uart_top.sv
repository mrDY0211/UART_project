module uart_top #(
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

    input  logic        uart_rx_i,
    output logic        uart_tx_o
);

    logic        tx_en;
    logic        rx_en;
    logic        tx_start;
    logic [7:0]  tx_data;
    logic        tx_busy;
    logic        tx_bit_tick;

    logic        rx_start_edge;
    logic        rx_busy;
    logic        rx_oversample_tick;
    logic [7:0]  rx_data;
    logic        rx_done;

    logic [15:0] baud_div_active;

    uart_apb_slave #(
        .CLK_FREQ_HZ  (CLK_FREQ_HZ),
        .DEFAULT_BAUD (DEFAULT_BAUD)
    ) u_uart_apb_slave (
        .PCLK              (PCLK),
        .PRESETn           (PRESETn),
        .PSEL              (PSEL),
        .PENABLE           (PENABLE),
        .PWRITE            (PWRITE),
        .PADDR             (PADDR),
        .PWDATA            (PWDATA),
        .PRDATA            (PRDATA),
        .PREADY            (PREADY),
        .PSLVERR           (PSLVERR),
        .tx_en_o           (tx_en),
        .rx_en_o           (rx_en),
        .tx_start_o        (tx_start),
        .tx_data_o         (tx_data),
        .tx_busy_i         (tx_busy),
        .rx_data_i         (rx_data),
        .rx_done_i         (rx_done),
        .rx_busy_i         (rx_busy),
        .rx_start_edge_i   (rx_start_edge),
        .baud_div_active_o (baud_div_active)
    );

    baud_gen u_baud_gen (
        .clk                  (PCLK),
        .rst_n                (PRESETn),
        .baud_div_i           (baud_div_active),
        .tx_start_i           (tx_start),
        .tx_busy_i            (tx_busy),
        .rx_start_edge_i      (rx_start_edge),
        .rx_busy_i            (rx_busy),
        .tx_bit_tick_o        (tx_bit_tick),
        .rx_oversample_tick_o (rx_oversample_tick)
    );

    uart_tx u_uart_tx (
        .clk           (PCLK),
        .rst_n         (PRESETn),
        .tx_en_i       (tx_en),
        .tx_start_i    (tx_start),
        .tx_data_i     (tx_data),
        .tx_bit_tick_i (tx_bit_tick),
        .uart_tx_o     (uart_tx_o),
        .tx_busy_o     (tx_busy)
    );

    uart_rx u_uart_rx (
        .clk                  (PCLK),
        .rst_n                (PRESETn),
        .rx_en_i              (rx_en),
        .uart_rx_i            (uart_rx_i),
        .rx_oversample_tick_i (rx_oversample_tick),
        .rx_start_edge_o      (rx_start_edge),
        .rx_busy_o            (rx_busy),
        .rx_data_o            (rx_data),
        .rx_done_o            (rx_done)
    );

endmodule
