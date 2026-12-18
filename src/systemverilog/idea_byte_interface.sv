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
    WAIT_PIPELINE,
    SEND_OUTPUT
  } state_t;

  state_t state;
  logic [4:0]  rx_count;
  logic [2:0]  tx_count;
  logic [63:0] plaintext;
  logic [127:0] key;
  logic [63:0] result;
  logic pipeline_valid;
  logic pipeline_valid_out;
  logic [15:0] pipeline_y1;
  logic [15:0] pipeline_y2;
  logic [15:0] pipeline_y3;
  logic [15:0] pipeline_y4;

  assign rx_ready = (state == RECEIVE_FRAME);
  assign busy = (state != RECEIVE_FRAME);
  assign tx_valid = (state == SEND_OUTPUT);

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

  Idea_pipelined pipeline (
      .clk(clk),
      .rst_n(rst_n),
      .valid_in(pipeline_valid),
      .a(key),
      .x1(plaintext[63:48]),
      .x2(plaintext[47:32]),
      .x3(plaintext[31:16]),
      .x4(plaintext[15:0]),
      .valid_out(pipeline_valid_out),
      .y1(pipeline_y1),
      .y2(pipeline_y2),
      .y3(pipeline_y3),
      .y4(pipeline_y4));

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state <= RECEIVE_FRAME;
      rx_count <= 5'd0;
      tx_count <= 3'd0;
      plaintext <= 64'd0;
      key <= 128'd0;
      result <= 64'd0;
      pipeline_valid <= 1'b0;
    end else begin
      pipeline_valid <= 1'b0;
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
              state <= COMPUTE;
            end else begin
              rx_count <= rx_count + 1'b1;
            end
          end
        end

        COMPUTE: begin
          pipeline_valid <= 1'b1;
          state <= WAIT_PIPELINE;
        end

        WAIT_PIPELINE: begin
          if (pipeline_valid_out) begin
            result <= {
                pipeline_y1,
                pipeline_y2,
                pipeline_y3,
                pipeline_y4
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
