module idea_zybo_top (
    input  logic clk,
    input  logic reset_button,
    input  logic pmod_uart_rx_in,
    output logic pmod_uart_tx_out,
    output logic busy_led);

  logic rst_n;

  assign rst_n = ~reset_button;

  idea_fpga_uart #(
      .CLOCK_FREQUENCY_HZ(125_000_000),
      .BAUD_RATE(115_200)
  ) fpga_uart (
      .clk(clk),
      .rst_n(rst_n),
      .uart_rx_in(pmod_uart_rx_in),
      .uart_tx_out(pmod_uart_tx_out),
      .busy(busy_led));
endmodule
