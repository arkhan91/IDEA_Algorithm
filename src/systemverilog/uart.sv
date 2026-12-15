module uart_rx #(
    parameter int CLOCKS_PER_BIT = 868
) (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       serial_in,
    output logic [7:0] data,
    output logic       valid);

  localparam int CLOCK_COUNT_WIDTH = $clog2(CLOCKS_PER_BIT);
  localparam logic [CLOCK_COUNT_WIDTH-1:0] HALF_CLOCK =
      CLOCK_COUNT_WIDTH'(CLOCKS_PER_BIT / 2);
  localparam logic [CLOCK_COUNT_WIDTH-1:0] LAST_CLOCK =
      CLOCK_COUNT_WIDTH'(CLOCKS_PER_BIT - 1);

  typedef enum logic [1:0] {
    RX_IDLE,
    RX_START,
    RX_DATA,
    RX_STOP
  } state_t;

  state_t state;
  logic [CLOCK_COUNT_WIDTH-1:0] clock_count;
  logic [2:0] bit_index;
  logic serial_sync_1;
  logic serial_sync_2;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state <= RX_IDLE;
      clock_count <= '0;
      bit_index <= '0;
      data <= 8'd0;
      valid <= 1'b0;
      serial_sync_1 <= 1'b1;
      serial_sync_2 <= 1'b1;
    end else begin
      serial_sync_1 <= serial_in;
      serial_sync_2 <= serial_sync_1;
      valid <= 1'b0;

      case (state)
        RX_IDLE: begin
          clock_count <= '0;
          bit_index <= '0;
          if (!serial_sync_2)
            state <= RX_START;
        end

        RX_START: begin
          if (clock_count == HALF_CLOCK) begin
            clock_count <= '0;
            if (!serial_sync_2) begin
              state <= RX_DATA;
            end else begin
              state <= RX_IDLE;
            end
          end else begin
            clock_count <= clock_count + 1'b1;
          end
        end

        RX_DATA: begin
          if (clock_count == LAST_CLOCK) begin
            clock_count <= '0;
            data[bit_index] <= serial_sync_2;
            if (bit_index == 3'd7) begin
              bit_index <= '0;
              state <= RX_STOP;
            end else begin
              bit_index <= bit_index + 1'b1;
            end
          end else begin
            clock_count <= clock_count + 1'b1;
          end
        end

        RX_STOP: begin
          if (clock_count == LAST_CLOCK) begin
            clock_count <= '0;
            valid <= serial_sync_2;
            state <= RX_IDLE;
          end else begin
            clock_count <= clock_count + 1'b1;
          end
        end

        default: state <= RX_IDLE;
      endcase
    end
  end
endmodule

module uart_tx #(
    parameter int CLOCKS_PER_BIT = 868
) (
    input  logic       clk,
    input  logic       rst_n,
    input  logic [7:0] data,
    input  logic       valid,
    output logic       ready,
    output logic       serial_out);

  localparam int CLOCK_COUNT_WIDTH = $clog2(CLOCKS_PER_BIT);
  localparam logic [CLOCK_COUNT_WIDTH-1:0] LAST_CLOCK =
      CLOCK_COUNT_WIDTH'(CLOCKS_PER_BIT - 1);

  typedef enum logic [1:0] {
    TX_IDLE,
    TX_START,
    TX_DATA,
    TX_STOP
  } state_t;

  state_t state;
  logic [CLOCK_COUNT_WIDTH-1:0] clock_count;
  logic [2:0] bit_index;
  logic [7:0] shift_data;

  assign ready = (state == TX_IDLE);
  assign serial_out =
      (state == TX_START) ? 1'b0 :
      (state == TX_DATA)  ? shift_data[bit_index] :
      1'b1;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state <= TX_IDLE;
      clock_count <= '0;
      bit_index <= '0;
      shift_data <= 8'd0;
    end else begin
      case (state)
        TX_IDLE: begin
          clock_count <= '0;
          if (valid) begin
            shift_data <= data;
            bit_index <= '0;
            state <= TX_START;
          end
        end

        TX_START: begin
          if (clock_count == LAST_CLOCK) begin
            clock_count <= '0;
            state <= TX_DATA;
          end else begin
            clock_count <= clock_count + 1'b1;
          end
        end

        TX_DATA: begin
          if (clock_count == LAST_CLOCK) begin
            clock_count <= '0;
            if (bit_index == 3'd7) begin
              bit_index <= '0;
              state <= TX_STOP;
            end else begin
              bit_index <= bit_index + 1'b1;
            end
          end else begin
            clock_count <= clock_count + 1'b1;
          end
        end

        TX_STOP: begin
          if (clock_count == LAST_CLOCK) begin
            clock_count <= '0;
            state <= TX_IDLE;
          end else begin
            clock_count <= clock_count + 1'b1;
          end
        end

        default: state <= TX_IDLE;
      endcase
    end
  end
endmodule
