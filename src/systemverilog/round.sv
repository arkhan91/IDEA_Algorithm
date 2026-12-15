module idea_round
  import idea_pkg::*;
(
    input  logic [15:0] z1,
    input  logic [15:0] z2,
    input  logic [15:0] z3,
    input  logic [15:0] z4,
    input  logic [15:0] z5,
    input  logic [15:0] z6,
    input  logic [15:0] x1,
    input  logic [15:0] x2,
    input  logic [15:0] x3,
    input  logic [15:0] x4,
    output logic [15:0] y1,
    output logic [15:0] y2,
    output logic [15:0] y3,
    output logic [15:0] y4);
  logic [15:0] a;
  logic [15:0] b;
  logic [15:0] c;
  logic [15:0] d;
  logic [15:0] e;
  logic [15:0] f;
  logic [15:0] g;
  logic [15:0] h;
  logic [15:0] i;

  always_comb begin
    a = idea_multiply(x1, z1);
    b = idea_add(x2, z2);
    c = idea_add(x3, z3);
    d = idea_multiply(x4, z4);
    e = idea_xor(a, c);
    f = idea_xor(b, d);
    g = idea_multiply(e, z5);
    h = idea_add(f, g);
    i = idea_multiply(h, z6);
    h = idea_add(g, i);

    y1 = idea_xor(a, i);
    y2 = idea_xor(c, i);
    y3 = idea_xor(b, h);
    y4 = idea_xor(d, h);
  end
endmodule

module round (
    input  logic [15:0] z1,
    input  logic [15:0] z2,
    input  logic [15:0] z3,
    input  logic [15:0] z4,
    input  logic [15:0] z5,
    input  logic [15:0] z6,
    input  logic [15:0] x1,
    input  logic [15:0] x2,
    input  logic [15:0] x3,
    input  logic [15:0] x4,
    output logic [15:0] y1,
    output logic [15:0] y2,
    output logic [15:0] y3,
    output logic [15:0] y4);
  idea_round implementation (.*);
endmodule
