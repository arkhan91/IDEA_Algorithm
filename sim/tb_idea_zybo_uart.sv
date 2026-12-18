`timescale 1ns/1ps

module tb_idea_zybo_uart;
  localparam integer CORE_CLKS_PER_BIT = 542;
  localparam integer CORE_CLOCKS_PER_BIT = CORE_CLKS_PER_BIT * 4;

  logic clk;
  logic reset_button;
  logic pmod_uart_rx_in;
  wire pmod_uart_tx_out;
  wire busy_led;

  idea_zybo_top dut (
      .clk(clk),
      .reset_button(reset_button),
      .pmod_uart_rx_in(pmod_uart_rx_in),
      .pmod_uart_tx_out(pmod_uart_tx_out),
      .busy_led(busy_led));

  always #4 clk = ~clk;

  task automatic wait_core_bit;
    integer index;
    begin
      for (index = 0; index < CORE_CLOCKS_PER_BIT; index = index + 1)
        @(posedge clk);
    end
  endtask

  task automatic send_byte(input logic [7:0] value);
    integer bit_index;
    begin
      pmod_uart_rx_in = 1'b0;
      wait_core_bit();
      for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
        pmod_uart_rx_in = value[bit_index];
        wait_core_bit();
      end
      pmod_uart_rx_in = 1'b1;
      wait_core_bit();
    end
  endtask

  task automatic receive_byte(output logic [7:0] value);
    integer bit_index;
    begin
      while (pmod_uart_tx_out !== 1'b0)
        @(posedge clk);
      wait_core_bit();
      for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
        value[bit_index] = pmod_uart_tx_out;
        wait_core_bit();
      end
      while (pmod_uart_tx_out !== 1'b1)
        @(posedge clk);
    end
  endtask

  integer byte_index;
  logic [7:0] request [0:23];
  logic [7:0] response [0:7];
  logic [7:0] expected [0:7];

  initial begin
    clk = 1'b0;
    reset_button = 1'b1;
    pmod_uart_rx_in = 1'b1;
    repeat (20) @(posedge clk);
    reset_button = 1'b0;
    repeat (20) @(posedge clk);

    request[0]  = 8'h00; request[1]  = 8'h00;
    request[2]  = 8'h00; request[3]  = 8'h01;
    request[4]  = 8'h00; request[5]  = 8'h02;
    request[6]  = 8'h00; request[7]  = 8'h03;
    request[8]  = 8'h00; request[9]  = 8'h01;
    request[10] = 8'h00; request[11] = 8'h02;
    request[12] = 8'h00; request[13] = 8'h03;
    request[14] = 8'h00; request[15] = 8'h04;
    request[16] = 8'h00; request[17] = 8'h05;
    request[18] = 8'h00; request[19] = 8'h06;
    request[20] = 8'h00; request[21] = 8'h07;
    request[22] = 8'h00; request[23] = 8'h08;

    expected[0] = 8'h11; expected[1] = 8'hFB;
    expected[2] = 8'hED; expected[3] = 8'h2B;
    expected[4] = 8'h01; expected[5] = 8'h98;
    expected[6] = 8'h6D; expected[7] = 8'hE5;

    for (byte_index = 0; byte_index < 24; byte_index = byte_index + 1)
      send_byte(request[byte_index]);

    for (byte_index = 0; byte_index < 8; byte_index = byte_index + 1)
      receive_byte(response[byte_index]);

    for (byte_index = 0; byte_index < 8; byte_index = byte_index + 1) begin
      if (response[byte_index] !== expected[byte_index]) begin
        $display("FAIL: RX byte %0d got %02h expected %02h",
                 byte_index, response[byte_index], expected[byte_index]);
        $fatal(1);
      end
    end

    $display("PASS: Zybo UART TX/RX known IDEA vector");
    $finish;
  end
endmodule
