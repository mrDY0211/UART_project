module uart_rx (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       rx_en_i,
    input  logic       uart_rx_i,
    input  logic       rx_oversample_tick_i,
    output logic       rx_start_edge_o,
    output logic       rx_busy_o,
    output logic [7:0] rx_data_o,
    output logic       rx_done_o
);

    typedef enum logic [1:0] {
        RX_IDLE  = 2'd0,
        RX_START = 2'd1,
        RX_DATA  = 2'd2,
        RX_STOP  = 2'd3
    } rx_state_t;

    rx_state_t  state;
    logic       rx_sync1;
    logic       rx_sync2;
    logic       rx_prev;
    logic       falling_edge;
    logic [3:0] os_cnt;
    logic [2:0] bit_idx;
    logic [7:0] shift_reg;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_sync1 <= 1'b1;
            rx_sync2 <= 1'b1;
            rx_prev  <= 1'b1;
        end else begin
            rx_sync1 <= uart_rx_i;
            rx_sync2 <= rx_sync1;
            rx_prev  <= rx_sync2;
        end
    end

    assign falling_edge    = rx_prev && !rx_sync2;
    assign rx_start_edge_o = (state == RX_IDLE) && rx_en_i && falling_edge;
    assign rx_busy_o       = (state != RX_IDLE);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= RX_IDLE;
            os_cnt    <= 4'd0;
            bit_idx   <= 3'd0;
            shift_reg <= 8'd0;
            rx_data_o <= 8'd0;
            rx_done_o <= 1'b0;
        end else begin
            rx_done_o <= 1'b0;

            if (!rx_en_i) begin
                state   <= RX_IDLE;
                os_cnt  <= 4'd0;
                bit_idx <= 3'd0;
            end else begin
                case (state)
                    RX_IDLE: begin
                        if (falling_edge) begin
                            state  <= RX_START;
                            os_cnt <= 4'd0;
                        end
                    end

                    RX_START: begin
                        if (rx_oversample_tick_i) begin
                            if (os_cnt == 4'd7) begin
                                if (rx_sync2 == 1'b0) begin
                                    state   <= RX_DATA;
                                    os_cnt  <= 4'd0;
                                    bit_idx <= 3'd0;
                                end else begin
                                    state  <= RX_IDLE;
                                    os_cnt <= 4'd0;
                                end
                            end else begin
                                os_cnt <= os_cnt + 4'd1;
                            end
                        end
                    end

                    RX_DATA: begin
                        if (rx_oversample_tick_i) begin
                            if (os_cnt == 4'd15) begin
                                shift_reg[bit_idx] <= rx_sync2;
                                os_cnt <= 4'd0;
                                if (bit_idx == 3'd7) begin
                                    state <= RX_STOP;
                                end else begin
                                    bit_idx <= bit_idx + 3'd1;
                                end
                            end else begin
                                os_cnt <= os_cnt + 4'd1;
                            end
                        end
                    end

                    RX_STOP: begin
                        if (rx_oversample_tick_i) begin
                            if (os_cnt == 4'd15) begin
                                if (rx_sync2 == 1'b1) begin
                                    rx_data_o <= shift_reg;
                                    rx_done_o <= 1'b1;
                                end
                                state  <= RX_IDLE;
                                os_cnt <= 4'd0;
                            end else begin
                                os_cnt <= os_cnt + 4'd1;
                            end
                        end
                    end

                    default: begin
                        state  <= RX_IDLE;
                        os_cnt <= 4'd0;
                    end
                endcase
            end
        end
    end

endmodule
