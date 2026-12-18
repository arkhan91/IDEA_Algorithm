`timescale 1ns/1ps

module tb_idea_pipelined;
  logic clk;
  logic rst_n;
  logic valid_in;
  logic [127:0] a;
  logic [15:0] x1;
  logic [15:0] x2;
  logic [15:0] x3;
  logic [15:0] x4;
  logic valid_out;
  logic [15:0] y1;
  logic [15:0] y2;
  logic [15:0] y3;
  logic [15:0] y4;

  Idea_pipelined dut (
      .clk(clk),
      .rst_n(rst_n),
      .valid_in(valid_in),
      .a(a),
      .x1(x1),
      .x2(x2),
      .x3(x3),
      .x4(x4),
      .valid_out(valid_out),
      .y1(y1),
      .y2(y2),
      .y3(y3),
      .y4(y4));

  always #5 clk = ~clk;

  task automatic run_vector(
      input logic [127:0] test_key,
      input logic [63:0] test_plaintext,
      input logic [63:0] expected);
    begin
      @(negedge clk);
      a = test_key;
      x1 = test_plaintext[63:48];
      x2 = test_plaintext[47:32];
      x3 = test_plaintext[31:16];
      x4 = test_plaintext[15:0];
      valid_in = 1'b1;
      @(posedge clk);
      @(negedge clk);
      valid_in = 1'b0;

      repeat (9) begin
        @(posedge clk);
        #1;
      end

      if (!valid_out) begin
        $display("FAIL: pipeline valid_out did not assert");
        $fatal(1);
      end

      if ({y1, y2, y3, y4} !== expected) begin
        $display("FAIL: expected=%016h received=%04h%04h%04h%04h",
                 expected, y1, y2, y3, y4);
        $fatal(1);
      end

      $display("PASS: pipeline vector %032h / %016h -> %016h",
               test_key, test_plaintext, expected);
    end
  endtask

  initial begin
    clk = 1'b0;
    rst_n = 1'b0;
    valid_in = 1'b0;
    a = '0;
    x1 = '0;
    x2 = '0;
    x3 = '0;
    x4 = '0;
    repeat (4) @(posedge clk);
    rst_n = 1'b1;

    run_vector(
        128'h00010002000300040005000600070008,
        64'h0000000100020003,
        64'h11FBED2B01986DE5);

    run_vector(
        128'h00000000000000000000000000000000,
        64'h0000000000000000,
        64'h0001000100000000);

    $display("PASS: pipelined IDEA functional tests");
    $finish;
  end
endmodule
