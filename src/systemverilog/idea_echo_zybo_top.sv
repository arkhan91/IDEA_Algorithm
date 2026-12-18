module idea_echo_zybo_top (
    input  logic clk,
    input  logic reset_button,
    input  logic pmod_uart_rx_in,
    output logic pmod_uart_tx_out,
    output logic busy_led);

    logic clock_seen;

  assign pmod_uart_tx_out = pmod_uart_rx_in;
    assign busy_led = reset_button | ~clock_seen;

    always_ff @(posedge clk) begin
      clock_seen <= pmod_uart_rx_in;
    end
endmodule
