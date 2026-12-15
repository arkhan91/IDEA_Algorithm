module addop
  import idea_pkg::*;
(
    input  logic [15:0] x,
    input  logic [15:0] z,
    output logic [15:0] y);
  assign y = idea_add(x, z);
endmodule

module xorop
  import idea_pkg::*;
(
    input  logic [15:0] x,
    input  logic [15:0] z,
    output logic [15:0] y);
  assign y = idea_xor(x, z);
endmodule

module mulop
  import idea_pkg::*;
(
    input  logic [15:0] a,
    input  logic [15:0] b,
    output logic [15:0] o);
  assign o = idea_multiply(a, b);
endmodule
