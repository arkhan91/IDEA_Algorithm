module idea_transform
  import idea_pkg::*;
(
    input  logic [15:0] z1,
    input  logic [15:0] z2,
    input  logic [15:0] z3,
    input  logic [15:0] z4,
    input  logic [15:0] x1,
    input  logic [15:0] x2,
    input  logic [15:0] x3,
    input  logic [15:0] x4,
    output logic [15:0] y1,
    output logic [15:0] y2,
    output logic [15:0] y3,
    output logic [15:0] y4);
  assign y1 = idea_multiply(x1, z1);
  assign y2 = idea_add(x3, z2);
  assign y3 = idea_add(x2, z3);
  assign y4 = idea_multiply(x4, z4);
endmodule

module trafo (
    input  logic [15:0] z1,
    input  logic [15:0] z2,
    input  logic [15:0] z3,
    input  logic [15:0] z4,
    input  logic [15:0] x1,
    input  logic [15:0] x2,
    input  logic [15:0] x3,
    input  logic [15:0] x4,
    output logic [15:0] y1,
    output logic [15:0] y2,
    output logic [15:0] y3,
    output logic [15:0] y4);
  idea_transform implementation (.*);
endmodule
