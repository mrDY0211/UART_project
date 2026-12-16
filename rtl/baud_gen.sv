module baud_gen (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [15:0] baud_div_i,
    input  logic        tx_start_i,
    input  logic        tx_busy_i,
    input  logic        rx_start_edge_i,
    input  logic        rx_busy_i,
    output logic        tx_bit_tick_o,
    output logic        rx_oversample_tick_o
);

    logic [15:0] eff_baud_div;
    logic [19:0] tx_bit_period;
    logic [19:0] tx_cnt;
    logic [15:0] rx_cnt;

    assign eff_baud_div  = (baud_div_i == 16'd0) ? 16'd1 : baud_div_i;
    assign tx_bit_period = {eff_baud_div, 4'b0000};

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_cnt <= 20'd0;
        end else if (tx_start_i) begin
            tx_cnt <= 20'd0;
        end else if (tx_busy_i) begin
            if (tx_cnt >= tx_bit_period - 20'd1) begin
                tx_cnt <= 20'd0;
            end else begin
                tx_cnt <= tx_cnt + 20'd1;
            end
        end else begin
            tx_cnt <= 20'd0;
        end
    end

    assign tx_bit_tick_o = tx_busy_i && (tx_cnt == tx_bit_period - 20'd1);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_cnt <= 16'd0;
        end else if (rx_start_edge_i) begin
            rx_cnt <= 16'd0;
        end else if (rx_busy_i) begin
            if (rx_cnt >= eff_baud_div - 16'd1) begin
                rx_cnt <= 16'd0;
            end else begin
                rx_cnt <= rx_cnt + 16'd1;
            end
        end else begin
            rx_cnt <= 16'd0;
        end
    end

    assign rx_oversample_tick_o = rx_busy_i && (rx_cnt == eff_baud_div - 16'd1);

endmodule
