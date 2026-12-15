module idea_fpga_uart #(
    parameter int CLOCK_FREQUENCY_HZ = 100_000_000,
    parameter int BAUD_RATE = 115_200
) (
    input  logic clk,
    input  logic rst_n,
    input  logic uart_rx_in,
    output logic uart_tx_out,
    output logic busy);

  localparam int CLOCKS_PER_BIT = CLOCK_FREQUENCY_HZ / BAUD_RATE;

  logic [7:0] received_data;
  logic       received_valid;
  logic       receive_ready;
  logic [7:0] transmit_data;
  logic       transmit_valid;
  logic       transmit_ready;

  uart_rx #(
      .CLOCKS_PER_BIT(CLOCKS_PER_BIT)
  ) receiver (
      .clk(clk),
      .rst_n(rst_n),
      .serial_in(uart_rx_in),
      .data(received_data),
      .valid(received_valid));

  idea_byte_interface byte_interface (
      .clk(clk),
      .rst_n(rst_n),
      .rx_data(received_data),
      .rx_valid(received_valid && receive_ready),
      .rx_ready(receive_ready),
      .tx_data(transmit_data),
      .tx_valid(transmit_valid),
      .tx_ready(transmit_ready),
      .busy(busy));

  uart_tx #(
      .CLOCKS_PER_BIT(CLOCKS_PER_BIT)
  ) transmitter (
      .clk(clk),
      .rst_n(rst_n),
      .data(transmit_data),
      .valid(transmit_valid),
      .ready(transmit_ready),
      .serial_out(uart_tx_out));
endmodule
