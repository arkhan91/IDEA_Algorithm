module idea_byte_interface
  import idea_pkg::*;
(
    input  logic       clk,
    input  logic       rst_n,
    input  logic [7:0] rx_data,
    input  logic       rx_valid,
    output logic       rx_ready,
    output logic [7:0] tx_data,
    output logic       tx_valid,
    input  logic       tx_ready,
    output logic       busy);

  typedef enum logic [1:0] {
    RECEIVE_FRAME,
    COMPUTE,
    SEND_OUTPUT
  } state_t;

  state_t state;
  logic [4:0]  rx_count;
  logic [2:0]  tx_count;
  logic [3:0]  round_index;
  logic [63:0] plaintext;
  logic [127:0] key;
  logic [63:0] result;
  logic [15:0] round_word_1;
  logic [15:0] round_word_2;
  logic [15:0] round_word_3;
  logic [15:0] round_word_4;
  logic [15:0] next_word_1;
  logic [15:0] next_word_2;
  logic [15:0] next_word_3;
  logic [15:0] next_word_4;
  logic [15:0] final_word_1;
  logic [15:0] final_word_2;
  logic [15:0] final_word_3;
  logic [15:0] final_word_4;
  logic [15:0] subkey [0:NUM_SUBKEYS-1];
  logic [5:0] round_subkey_base;

  assign rx_ready = (state == RECEIVE_FRAME);
  assign busy = (state != RECEIVE_FRAME);
  assign tx_valid = (state == SEND_OUTPUT);
  assign round_subkey_base =
      (round_index < 4'd8) ? ({2'b0, round_index} * 6'd6) : 6'd0;

  always_comb begin
    unique case (tx_count)
      3'd0: tx_data = result[63:56];
      3'd1: tx_data = result[55:48];
      3'd2: tx_data = result[47:40];
      3'd3: tx_data = result[39:32];
      3'd4: tx_data = result[31:24];
      3'd5: tx_data = result[23:16];
      3'd6: tx_data = result[15:8];
      3'd7: tx_data = result[7:0];
    endcase
  end

  keygenerator schedule (
      .a(key),
      .subkey(subkey));

  idea_round active_round (
      .z1(subkey[round_subkey_base + 0]),
      .z2(subkey[round_subkey_base + 1]),
      .z3(subkey[round_subkey_base + 2]),
      .z4(subkey[round_subkey_base + 3]),
      .z5(subkey[round_subkey_base + 4]),
      .z6(subkey[round_subkey_base + 5]),
      .x1(round_word_1),
      .x2(round_word_2),
      .x3(round_word_3),
      .x4(round_word_4),
      .y1(next_word_1),
      .y2(next_word_2),
      .y3(next_word_3),
      .y4(next_word_4));

  idea_transform output_transform (
      .z1(subkey[48]),
      .z2(subkey[49]),
      .z3(subkey[50]),
      .z4(subkey[51]),
      .x1(round_word_1),
      .x2(round_word_2),
      .x3(round_word_3),
      .x4(round_word_4),
      .y1(final_word_1),
      .y2(final_word_2),
      .y3(final_word_3),
      .y4(final_word_4));

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state <= RECEIVE_FRAME;
      rx_count <= 5'd0;
      tx_count <= 3'd0;
      round_index <= 4'd0;
      plaintext <= 64'd0;
      key <= 128'd0;
      result <= 64'd0;
      round_word_1 <= 16'd0;
      round_word_2 <= 16'd0;
      round_word_3 <= 16'd0;
      round_word_4 <= 16'd0;
    end else begin
      case (state)
        RECEIVE_FRAME: begin
          if (rx_valid) begin
            if (rx_count < 5'd8) begin
              plaintext <= {plaintext[55:0], rx_data};
            end else begin
              key <= {key[119:0], rx_data};
            end

            if (rx_count == 5'd23) begin
              rx_count <= 5'd0;
              round_index <= 4'd0;
              round_word_1 <= plaintext[63:48];
              round_word_2 <= plaintext[47:32];
              round_word_3 <= plaintext[31:16];
              round_word_4 <= plaintext[15:0];
              state <= COMPUTE;
            end else begin
              rx_count <= rx_count + 1'b1;
            end
          end
        end

        COMPUTE: begin
          if (round_index < 4'd8) begin
            round_word_1 <= next_word_1;
            round_word_2 <= next_word_2;
            round_word_3 <= next_word_3;
            round_word_4 <= next_word_4;
            round_index <= round_index + 1'b1;
          end else begin
            result <= {
                final_word_1,
                final_word_2,
                final_word_3,
                final_word_4
            };
            tx_count <= 3'd0;
            state <= SEND_OUTPUT;
          end
        end

        SEND_OUTPUT: begin
          if (tx_ready) begin
            if (tx_count == 3'd7) begin
              tx_count <= 3'd0;
              state <= RECEIVE_FRAME;
            end else begin
              tx_count <= tx_count + 1'b1;
            end
          end
        end

        default: state <= RECEIVE_FRAME;
      endcase
    end
  end
endmodule
