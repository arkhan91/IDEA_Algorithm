module Idea
  import idea_pkg::*;
(
    input  logic [127:0] a,
    input  logic [15:0] x1,
    input  logic [15:0] x2,
    input  logic [15:0] x3,
    input  logic [15:0] x4,
    output logic [15:0] y1,
    output logic [15:0] y2,
    output logic [15:0] y3,
    output logic [15:0] y4);
  logic [15:0] subkey [0:NUM_SUBKEYS-1];
  logic [15:0] round_x1 [0:8];
  logic [15:0] round_x2 [0:8];
  logic [15:0] round_x3 [0:8];
  logic [15:0] round_x4 [0:8];

  keygenerator schedule (
      .a(a),
      .subkey(subkey));

  assign round_x1[0] = x1;
  assign round_x2[0] = x2;
  assign round_x3[0] = x3;
  assign round_x4[0] = x4;

  for (genvar round_index = 0; round_index < 8; round_index++) begin : rounds
    idea_round round_instance (
        .z1(subkey[(round_index * 6) + 0]),
        .z2(subkey[(round_index * 6) + 1]),
        .z3(subkey[(round_index * 6) + 2]),
        .z4(subkey[(round_index * 6) + 3]),
        .z5(subkey[(round_index * 6) + 4]),
        .z6(subkey[(round_index * 6) + 5]),
        .x1(round_x1[round_index]),
        .x2(round_x2[round_index]),
        .x3(round_x3[round_index]),
        .x4(round_x4[round_index]),
        .y1(round_x1[round_index + 1]),
        .y2(round_x2[round_index + 1]),
        .y3(round_x3[round_index + 1]),
        .y4(round_x4[round_index + 1]));
  end

  idea_transform output_transform (
      .z1(subkey[48]),
      .z2(subkey[49]),
      .z3(subkey[50]),
      .z4(subkey[51]),
      .x1(round_x1[8]),
      .x2(round_x2[8]),
      .x3(round_x3[8]),
      .x4(round_x4[8]),
      .y1(y1),
      .y2(y2),
      .y3(y3),
      .y4(y4));
endmodule
