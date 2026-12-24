`timescale 1ns / 1ps

module tb_uart;

    localparam int unsigned CLK_FREQ_HZ  = 100_000_000;
    localparam int unsigned DEFAULT_BAUD = 115200;
    localparam int unsigned EXP_DEF_DIV  = (CLK_FREQ_HZ + (8 * DEFAULT_BAUD)) / (16 * DEFAULT_BAUD);
    localparam time         CLK_PERIOD   = 10ns;

    localparam logic [31:0] ADDR_CTRL     = 32'h43C0_0000;
    localparam logic [31:0] ADDR_STATUS   = 32'h43C0_0004;
    localparam logic [31:0] ADDR_TXDATA   = 32'h43C0_0008;
    localparam logic [31:0] ADDR_RXDATA   = 32'h43C0_000C;
    localparam logic [31:0] ADDR_BAUD_DIV = 32'h43C0_0010;

    logic        PCLK;
    logic        PRESETn;
    logic        PSEL;
    logic        PENABLE;
    logic        PWRITE;
    logic [31:0] PADDR;
    logic [31:0] PWDATA;
    logic [31:0] PRDATA;
    logic        PREADY;
    logic        PSLVERR;
    logic        uart_rx_i;
    logic        uart_tx_o;

    int pass_count = 0;
    int fail_count = 0;

    initial begin
        PCLK = 1'b0;
        forever #(CLK_PERIOD / 2) PCLK = ~PCLK;
    end

    uart_top #(
        .CLK_FREQ_HZ  (CLK_FREQ_HZ),
        .DEFAULT_BAUD (DEFAULT_BAUD)
    ) dut (
        .PCLK      (PCLK),
        .PRESETn   (PRESETn),
        .PSEL      (PSEL),
        .PENABLE   (PENABLE),
        .PWRITE    (PWRITE),
        .PADDR     (PADDR),
        .PWDATA    (PWDATA),
        .PRDATA    (PRDATA),
        .PREADY    (PREADY),
        .PSLVERR   (PSLVERR),
        .uart_rx_i (uart_rx_i),
        .uart_tx_o (uart_tx_o)
    );

    task automatic check_result(input string name, input logic cond);
        if (cond) begin
            pass_count++;
            $display("[PASS] %s", name);
        end else begin
            fail_count++;
            $display("[FAIL] %s (time=%0t)", name, $time);
        end
    endtask

    task automatic apply_reset();
        PRESETn   = 1'b0;
        PSEL      = 1'b0;
        PENABLE   = 1'b0;
        PWRITE    = 1'b0;
        PADDR     = 32'h0000_0000;
        PWDATA    = 32'h0;
        uart_rx_i = 1'b1;
        repeat (5) @(posedge PCLK);
        PRESETn = 1'b1;
        @(posedge PCLK);
    endtask

    task automatic apb_write(
        input  logic [31:0] addr,
        input  logic [31:0] data,
        output int          wait_cycles
    );
        wait_cycles = 0;
        @(posedge PCLK);
        PSEL    <= 1'b1;
        PENABLE <= 1'b0;
        PWRITE  <= 1'b1;
        PADDR   <= addr;
        PWDATA  <= data;

        @(posedge PCLK);
        PENABLE <= 1'b1;

        @(posedge PCLK);
        while (!PREADY) begin
            wait_cycles++;
            @(posedge PCLK);
        end

        PSEL    <= 1'b0;
        PENABLE <= 1'b0;
        PWRITE  <= 1'b0;
    endtask

    task automatic apb_read(
        input  logic [31:0] addr,
        output logic [31:0] data
    );
        @(posedge PCLK);
        PSEL    <= 1'b1;
        PENABLE <= 1'b0;
        PWRITE  <= 1'b0;
        PADDR   <= addr;

        @(posedge PCLK);
        PENABLE <= 1'b1;

        @(posedge PCLK);
        while (!PREADY) begin
            @(posedge PCLK);
        end
        data = PRDATA;

        PSEL    <= 1'b0;
        PENABLE <= 1'b0;
    endtask

    task automatic uart_send_byte(
        input logic [7:0] data,
        input int         bit_clks,
        input logic       stop_bit_val = 1'b1
    );
        int i;
        uart_rx_i = 1'b0;
        repeat (bit_clks) @(posedge PCLK);
        for (i = 0; i < 8; i++) begin
            uart_rx_i = data[i];
            repeat (bit_clks) @(posedge PCLK);
        end
        uart_rx_i = stop_bit_val;
        repeat (bit_clks) @(posedge PCLK);
        uart_rx_i = 1'b1;
    endtask

    task automatic uart_capture_byte(
        input  int         bit_clks,
        output logic [7:0] data,
        output logic       frame_ok
    );
        int i;
        int start_clks;
        frame_ok = 1'b1;
        data     = 8'h00;

        @(negedge uart_tx_o);
        start_clks = 0;
        while (uart_tx_o == 1'b0 && start_clks < bit_clks + 5) begin
            @(posedge PCLK);
            start_clks++;
        end
    endtask

    task automatic uart_receive_and_check(
        input  int         bit_clks,
        input  logic [7:0] exp_data,
        output logic       ok
    );
        int i;
        logic [7:0] rx_byte;
        ok = 1'b1;

        wait (uart_tx_o == 1'b0);
        repeat (bit_clks / 2) @(posedge PCLK);
        if (uart_tx_o !== 1'b0) ok = 1'b0;

        for (i = 0; i < 8; i++) begin
            repeat (bit_clks) @(posedge PCLK);
            rx_byte[i] = uart_tx_o;
        end

        repeat (bit_clks) @(posedge PCLK);
        if (uart_tx_o !== 1'b1) ok = 1'b0;

        if (rx_byte !== exp_data) ok = 1'b0;
    endtask

    initial begin
        logic [31:0] rdata;
        int          waits;
        logic        ok;
        logic [7:0]  cap_byte;
        int          bit_clks;
        int          tx_low_cnt;
        logic        saw_rx_done_match;

        apply_reset();

        apb_read(ADDR_CTRL, rdata);
        check_result("Test 1a: Reset CTRL == 0", rdata === 32'h0);
        apb_read(ADDR_STATUS, rdata);
        check_result("Test 1b: Reset STATUS == 0", rdata === 32'h0);
        apb_read(ADDR_RXDATA, rdata);
        check_result("Test 1c: Reset RXDATA == 0", rdata === 32'h0);
        apb_read(ADDR_BAUD_DIV, rdata);
        check_result("Test 1d: Reset BAUD_DIV == 54", rdata === EXP_DEF_DIV);
        check_result("Test 1e: Reset uart_tx_o == 1", uart_tx_o === 1'b1);

        apb_write(ADDR_CTRL, 32'hFFFF_FFFF, waits);
        apb_read(ADDR_CTRL, rdata);
        check_result("Test 2: CTRL write/readback & mask", rdata === 32'h0000_0003);

        apb_write(ADDR_BAUD_DIV, 32'hFFFF_0004, waits);
        apb_read(ADDR_BAUD_DIV, rdata);
        check_result("Test 3: BAUD_DIV write/readback & mask", rdata === 32'h0000_0004);
        bit_clks = 16 * 4;

        fork
            begin
                apb_write(ADDR_TXDATA, 32'h0000_00A5, waits);
            end
            begin
                uart_receive_and_check(bit_clks, 8'hA5, ok);
            end
        join
        check_result("Test 4: TX 8N1 LSB-first frame (0xA5)", ok && (waits == 0));

        repeat (bit_clks) @(posedge PCLK);

        uart_send_byte(8'h3C, bit_clks, 1'b1);
        repeat (4) @(posedge PCLK);
        apb_read(ADDR_STATUS, rdata);
        check_result("Test 5a: STATUS.RX_VALID == 1 after RX", rdata[1] === 1'b1);
        apb_read(ADDR_RXDATA, rdata);
        check_result("Test 5b: RXDATA == 0x3C", rdata[7:0] === 8'h3C);
        apb_read(ADDR_STATUS, rdata);
        check_result("Test 5c: RX_VALID cleared after RXDATA read", rdata[1] === 1'b0);

        uart_rx_i = 1'b0;
        repeat (10) @(posedge PCLK);
        uart_rx_i = 1'b1;
        repeat (bit_clks * 2) @(posedge PCLK);
        apb_read(ADDR_STATUS, rdata);
        check_result("Test 6: Invalid START bit rejected", rdata[1] === 1'b0);

        uart_send_byte(8'h5A, bit_clks, 1'b0);
        repeat (10) @(posedge PCLK);
        apb_read(ADDR_STATUS, rdata);
        check_result("Test 7: Invalid STOP bit rejected", rdata[1] === 1'b0);

        fork
            begin
                apb_write(ADDR_TXDATA, 32'h0000_0055, waits);
            end
            begin
                uart_receive_and_check(bit_clks, 8'h55, ok);
            end
            begin
                repeat (13) @(posedge PCLK);
                uart_send_byte(8'hC3, bit_clks, 1'b1);
            end
        join
        repeat (20) @(posedge PCLK);
        apb_read(ADDR_RXDATA, rdata);
        check_result("Test 8: Simultaneous full-duplex TX & RX", ok && (rdata[7:0] === 8'hC3));

        apb_write(ADDR_TXDATA, 32'h0000_0012, waits);
        fork
            begin
                apb_write(ADDR_TXDATA, 32'h0000_0034, waits);
            end
            begin
                uart_receive_and_check(bit_clks, 8'h12, ok);
                if (!ok) fail_count++;
                uart_receive_and_check(bit_clks, 8'h34, ok);
            end
        join
        check_result("Test 9: TXDATA while busy inserts APB wait states", waits > 0);
        repeat (bit_clks * 2) @(posedge PCLK);
        check_result("Test 10: No duplicate TX after wait state", (ok === 1'b1) && (uart_tx_o === 1'b1) && (dut.u_uart_tx.tx_busy_o === 1'b0));

        apb_write(ADDR_CTRL, 32'h0000_0002, waits);
        apb_write(ADDR_TXDATA, 32'h0000_00AA, waits);
        check_result("Test 11a: TXDATA with TX_EN=0 has 0 wait states", waits == 0);
        repeat (bit_clks) @(posedge PCLK);
        check_result("Test 11b: TXDATA with TX_EN=0 does not transmit", (uart_tx_o === 1'b1) && (dut.u_uart_tx.tx_busy_o === 1'b0));
        apb_write(ADDR_CTRL, 32'h0000_0003, waits);

        uart_send_byte(8'h11, bit_clks, 1'b1);
        uart_send_byte(8'h22, bit_clks, 1'b1);
        repeat (4) @(posedge PCLK);
        apb_read(ADDR_STATUS, rdata);
        check_result("Test 12a: RX_VALID & RX_OVERRUN set", (rdata[1] === 1'b1) && (rdata[2] === 1'b1));
        apb_read(ADDR_RXDATA, rdata);
        check_result("Test 12b: Old byte (0x11) retained on overrun", rdata[7:0] === 8'h11);
        apb_read(ADDR_STATUS, rdata);
        check_result("Test 12c: RX_VALID & RX_OVERRUN cleared on read", (rdata[1] === 1'b0) && (rdata[2] === 1'b0));

        uart_send_byte(8'h33, bit_clks, 1'b1);
        repeat (4) @(posedge PCLK);
        fork
            begin
                uart_send_byte(8'h44, bit_clks, 1'b1);
            end
            begin
                wait (dut.rx_done === 1'b1);
            end
        join_none
        wait (dut.u_uart_rx.state == 2'd3 && dut.u_uart_rx.os_cnt == 4'd15 && dut.rx_oversample_tick == 1'b1);
        PSEL    <= 1'b1;
        PENABLE <= 1'b0;
        PWRITE  <= 1'b0;
        PADDR   <= ADDR_RXDATA;
        @(posedge PCLK);
        PENABLE <= 1'b1;
        #1;
        saw_rx_done_match = dut.rx_done;
        @(posedge PCLK);
        rdata = PRDATA;
        PSEL    <= 1'b0;
        PENABLE <= 1'b0;

        check_result("Test 13a: Simultaneous RXDATA read & rx_done aligned", saw_rx_done_match === 1'b1);
        check_result("Test 13b: Simultaneous read returns old byte (0x33)", rdata[7:0] === 8'h33);
        apb_read(ADDR_STATUS, rdata);
        check_result("Test 13c: RX_VALID=1 & RX_OVERRUN=0 after simultaneous", (rdata[1] === 1'b1) && (rdata[2] === 1'b0));
        apb_read(ADDR_RXDATA, rdata);
        check_result("Test 13d: New byte (0x44) stored in RXDATA", rdata[7:0] === 8'h44);

        fork
            begin
                uart_send_byte(8'h77, bit_clks, 1'b1);
            end
            begin
                repeat (bit_clks * 3) @(posedge PCLK);
                apb_write(ADDR_CTRL, 32'h0000_0001, waits);
            end
        join
        repeat (4) @(posedge PCLK);
        apb_read(ADDR_STATUS, rdata);
        check_result("Test 14: RX_EN=0 mid-frame aborts without RX_VALID", rdata[1] === 1'b0);
        apb_write(ADDR_CTRL, 32'h0000_0003, waits);

        apb_write(ADDR_TXDATA, 32'h0000_0099, waits);
        fork
            begin
                uart_receive_and_check(bit_clks, 8'h99, ok);
            end
            begin
                repeat (bit_clks * 2) @(posedge PCLK);
                apb_write(ADDR_CTRL, 32'h0000_0002, waits);
                apb_read(ADDR_STATUS, rdata);
                if (rdata[0] !== 1'b0) fail_count++;
            end
        join
        check_result("Test 15: TX_EN=0 mid-frame finishes current frame (0x99)", ok === 1'b1);
        apb_write(ADDR_CTRL, 32'h0000_0003, waits);

        apb_write(ADDR_TXDATA, 32'h0000_006D, waits);
        fork
            begin
                uart_receive_and_check(bit_clks, 8'h6D, ok);
            end
            begin
                repeat (bit_clks * 2) @(posedge PCLK);
                apb_write(ADDR_BAUD_DIV, 32'h0000_0008, waits);
            end
        join
        check_result("Test 16a: Active TX frame unaffected by mid-frame BAUD_DIV write", ok === 1'b1);
        repeat (bit_clks) @(posedge PCLK);
        fork
            begin
                apb_write(ADDR_TXDATA, 32'h0000_00B2, waits);
            end
            begin
                uart_receive_and_check(16 * 8, 8'hB2, ok);
            end
        join
        check_result("Test 16b: New BAUD_DIV=8 takes effect after idle", ok === 1'b1);
        repeat (16 * 8) @(posedge PCLK);

        apb_write(ADDR_BAUD_DIV, 32'h0000_0004, waits);
        repeat (2) @(posedge PCLK);
        bit_clks = 64;

        fork
            begin
                logic [7:0] echo_buf [0:3];
                logic       rx_ok;
                uart_receive_and_check(bit_clks, "A", rx_ok);
                if (!rx_ok) fail_count++;
                uart_receive_and_check(bit_clks, "B", rx_ok);
                if (!rx_ok) fail_count++;
                uart_receive_and_check(bit_clks, "C", rx_ok);
                if (!rx_ok) fail_count++;

                echo_buf[0] = "A";
                echo_buf[1] = "B";
                echo_buf[2] = "C";
                echo_buf[3] = "Z";
                for (int k = 0; k < 4; k++) begin
                    uart_send_byte(echo_buf[k], bit_clks, 1'b1);
                end
            end

            begin
                logic [7:0] tx_str [0:2];
                logic [7:0] rx_str [0:3];
                tx_str[0] = "A";
                tx_str[1] = "B";
                tx_str[2] = "C";

                for (int k = 0; k < 3; k++) begin
                    apb_write(ADDR_TXDATA, {24'd0, tx_str[k]}, waits);
                end

                for (int k = 0; k < 4; k++) begin
                    do begin
                        apb_read(ADDR_STATUS, rdata);
                    end while (rdata[1] == 1'b0);
                    apb_read(ADDR_RXDATA, rdata);
                    rx_str[k] = rdata[7:0];
                end

                check_result("Test 17: End-to-end ABC -> ABCZ",
                    (rx_str[0] == "A") && (rx_str[1] == "B") &&
                    (rx_str[2] == "C") && (rx_str[3] == "Z"));
            end
        join

        $display("==================================================");
        $display("Simulation Complete: %0d PASSED, %0d FAILED", pass_count, fail_count);
        $display("==================================================");
        if (fail_count != 0) begin
            $fatal(1, "One or more tests failed.");
        end
        $finish;
    end

endmodule
