module uart_tx (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       tx_en_i,
    input  logic       tx_start_i,
    input  logic [7:0] tx_data_i,
    input  logic       tx_bit_tick_i,
    output logic       uart_tx_o,
    output logic       tx_busy_o
);

    typedef enum logic [1:0] {
        TX_IDLE  = 2'd0,
        TX_START = 2'd1,
        TX_DATA  = 2'd2,
        TX_STOP  = 2'd3
    } tx_state_t;

    tx_state_t  state;
    logic [7:0] shift_reg;
    logic [2:0] bit_idx;

    assign tx_busy_o = (state != TX_IDLE);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= TX_IDLE;
            shift_reg <= 8'd0;
            bit_idx   <= 3'd0;
            uart_tx_o <= 1'b1;
        end else begin
            case (state)
                TX_IDLE: begin
                    uart_tx_o <= 1'b1;
                    if (tx_start_i && tx_en_i) begin
                        shift_reg <= tx_data_i;
                        bit_idx   <= 3'd0;
                        uart_tx_o <= 1'b0;
                        state     <= TX_START;
                    end
                end

                TX_START: begin
                    if (tx_bit_tick_i) begin
                        uart_tx_o <= shift_reg[0];
                        shift_reg <= {1'b0, shift_reg[7:1]};
                        bit_idx   <= 3'd0;
                        state     <= TX_DATA;
                    end
                end

                TX_DATA: begin
                    if (tx_bit_tick_i) begin
                        if (bit_idx == 3'd7) begin
                            uart_tx_o <= 1'b1;
                            state     <= TX_STOP;
                        end else begin
                            uart_tx_o <= shift_reg[0];
                            shift_reg <= {1'b0, shift_reg[7:1]};
                            bit_idx   <= bit_idx + 3'd1;
                        end
                    end
                end

                TX_STOP: begin
                    if (tx_bit_tick_i) begin
                        uart_tx_o <= 1'b1;
                        state     <= TX_IDLE;
                    end
                end

                default: begin
                    uart_tx_o <= 1'b1;
                    state     <= TX_IDLE;
                end
            endcase
        end
    end

endmodule
