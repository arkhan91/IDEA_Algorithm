module idea_zybo_top (
    input  logic clk,
    input  logic reset_button,
    input  logic pmod_uart_rx_in,
    output logic pmod_uart_tx_out,
    output logic busy_led);

  logic rst_n;
    logic [1:0] clock_divider;
    logic core_clk;

  assign rst_n = ~reset_button;
    assign core_clk = clock_divider[1];

    always_ff @(posedge clk or negedge rst_n) begin
      if (!rst_n)
        clock_divider <= 2'd0;
      else
        clock_divider <= clock_divider + 2'd1;
    end

  idea_fpga_uart #(
        .CLOCK_FREQUENCY_HZ(31_250_000),
      .BAUD_RATE(57_600)
  ) fpga_uart (
      .clk(core_clk),
      .rst_n(rst_n),
      .uart_rx_in(pmod_uart_rx_in),
      .uart_tx_out(pmod_uart_tx_out),
      .busy(busy_led));
endmodule
