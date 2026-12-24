# UART with AMBA APB3 Slave for Zynq-7000

Synthesizable SystemVerilog UART (8N1) peripheral with an AMBA APB3 slave interface, targeting **Xilinx Zynq-7000 (`xc7z020clg400-2`)** in **AMD Vivado 2026.2**.

## Repository Structure

```text
.
├── rtl/
│   ├── baud_gen.sv        # Dual phase-aligned TX (1x) & RX (16x) baud generator
│   ├── uart_tx.sv         # 8N1 LSB-first UART transmitter
│   ├── uart_rx.sv         # 8N1 LSB-first UART receiver (2-FF sync, mid-bit sampling)
│   ├── uart_apb_slave.sv  # AMBA APB3 slave interface, register file, wait-state & RX buffer
│   └── uart_top.sv        # Top-level module for Vivado IP Packager / Block Design
├── sim/
│   └── tb_uart.sv         # Self-checking SystemVerilog testbench (30 checks)
├── project_1.xpr          # Vivado 2026.2 project file
├── .gitignore
└── README.md
```

## Register Map (`PADDR[31:0]`, decodes `PADDR[11:0]` word-aligned offsets)

| Offset | Register | Access | Description |
| :--- | :--- | :--- | :--- |
| `0x00` | `CTRL` | R/W | `[0]` `TX_EN`, `[1]` `RX_EN` |
| `0x04` | `STATUS` | R | `[0]` `TX_READY`, `[1]` `RX_VALID`, `[2]` `RX_OVERRUN` |
| `0x08` | `TXDATA` | W | `[7:0]` TX byte (APB wait-state when `TX_EN=1` and TX busy) |
| `0x0C` | `RXDATA` | R | `[7:0]` RX byte (read clears `RX_VALID` & `RX_OVERRUN`) |
| `0x10` | `BAUD_DIV` | R/W | `[15:0]` 16x oversampling divider (default `54` @ 100 MHz / 115200 baud) |

## Getting Started

### 1. Clone the repository

```bash
git clone <repository-url>
cd project_1
```

### 2. Open and Simulate in Vivado GUI

1. Launch **AMD Vivado 2026.2** and open `project_1.xpr`.
2. Ensure `rtl/*.sv` are added as Design Sources (top module: `uart_top`) and `sim/tb_uart.sv` is added as Simulation Source (top module: `tb_uart`).
3. Run **Flow Navigator → Simulation → Run Simulation → Run Behavioral Simulation**.
4. In the Tcl Console, run `run all` to execute all 30 self-checking assertions (`30 PASSED, 0 FAILED`).

### 3. Simulate via Vivado XSim CLI

```powershell
mkdir sim_work
cd sim_work
xvlog --sv ..\rtl\baud_gen.sv ..\rtl\uart_tx.sv ..\rtl\uart_rx.sv ..\rtl\uart_apb_slave.sv ..\rtl\uart_top.sv ..\sim\tb_uart.sv
xelab -debug typical tb_uart -s tb_uart_sim
xsim tb_uart_sim -runall
```
