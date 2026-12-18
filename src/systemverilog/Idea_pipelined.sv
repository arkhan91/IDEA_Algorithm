module Idea_pipelined
  import idea_pkg::*;
(
    input  logic        clk,
    input  logic        rst_n,
    input  logic        valid_in,
    input  logic [127:0] a,
    input  logic [15:0] x1,
    input  logic [15:0] x2,
    input  logic [15:0] x3,
    input  logic [15:0] x4,
    output logic        valid_out,
    output logic [15:0] y1,
    output logic [15:0] y2,
    output logic [15:0] y3,
    output logic [15:0] y4);

  logic [15:0] subkey [0:NUM_SUBKEYS-1];
  logic [15:0] subkey_pipe [0:8][0:NUM_SUBKEYS-1];
  logic [15:0] stage_x1 [0:8];
  logic [15:0] stage_x2 [0:8];
  logic [15:0] stage_x3 [0:8];
  logic [15:0] stage_x4 [0:8];
  logic [15:0] round_y1 [0:7];
  logic [15:0] round_y2 [0:7];
  logic [15:0] round_y3 [0:7];
  logic [15:0] round_y4 [0:7];
  logic [8:0] pipeline_valid;

  keygenerator schedule (
      .a(a),
      .subkey(subkey));

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      pipeline_valid <= '0;
      stage_x1[0] <= '0;
      stage_x2[0] <= '0;
      stage_x3[0] <= '0;
      stage_x4[0] <= '0;
      for (integer stage = 0; stage < 8; stage = stage + 1) begin
        stage_x1[stage + 1] <= '0;
        stage_x2[stage + 1] <= '0;
        stage_x3[stage + 1] <= '0;
        stage_x4[stage + 1] <= '0;
        for (integer subkey_index = 0;
             subkey_index < NUM_SUBKEYS;
             subkey_index = subkey_index + 1) begin
          subkey_pipe[stage][subkey_index] <= '0;
        end
      end
      for (integer subkey_index = 0;
           subkey_index < NUM_SUBKEYS;
           subkey_index = subkey_index + 1) begin
        subkey_pipe[8][subkey_index] <= '0;
      end
    end else begin
      pipeline_valid[0] <= valid_in;
      stage_x1[0] <= x1;
      stage_x2[0] <= x2;
      stage_x3[0] <= x3;
      stage_x4[0] <= x4;
      for (integer subkey_index = 0;
           subkey_index < NUM_SUBKEYS;
           subkey_index = subkey_index + 1) begin
        subkey_pipe[0][subkey_index] <= subkey[subkey_index];
      end

      for (integer stage = 0; stage < 8; stage = stage + 1) begin
        pipeline_valid[stage + 1] <= pipeline_valid[stage];
        stage_x1[stage + 1] <= round_y1[stage];
        stage_x2[stage + 1] <= round_y2[stage];
        stage_x3[stage + 1] <= round_y3[stage];
        stage_x4[stage + 1] <= round_y4[stage];
        for (integer subkey_index = 0;
             subkey_index < NUM_SUBKEYS;
             subkey_index = subkey_index + 1) begin
          subkey_pipe[stage + 1][subkey_index] <=
              subkey_pipe[stage][subkey_index];
        end
      end
    end
  end

  for (genvar round_index = 0; round_index < 8; round_index++) begin : rounds
    idea_round round_instance (
        .z1(subkey_pipe[round_index][(round_index * 6) + 0]),
        .z2(subkey_pipe[round_index][(round_index * 6) + 1]),
        .z3(subkey_pipe[round_index][(round_index * 6) + 2]),
        .z4(subkey_pipe[round_index][(round_index * 6) + 3]),
        .z5(subkey_pipe[round_index][(round_index * 6) + 4]),
        .z6(subkey_pipe[round_index][(round_index * 6) + 5]),
        .x1(stage_x1[round_index]),
        .x2(stage_x2[round_index]),
        .x3(stage_x3[round_index]),
        .x4(stage_x4[round_index]),
        .y1(round_y1[round_index]),
        .y2(round_y2[round_index]),
        .y3(round_y3[round_index]),
        .y4(round_y4[round_index]));
  end

  idea_transform output_transform (
      .z1(subkey_pipe[8][48]),
      .z2(subkey_pipe[8][49]),
      .z3(subkey_pipe[8][50]),
      .z4(subkey_pipe[8][51]),
      .x1(stage_x1[8]),
      .x2(stage_x2[8]),
      .x3(stage_x3[8]),
      .x4(stage_x4[8]),
      .y1(y1),
      .y2(y2),
      .y3(y3),
      .y4(y4));

  assign valid_out = pipeline_valid[8];
endmodule
