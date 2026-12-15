`ifndef IDEA_PKG_SV
`define IDEA_PKG_SV

package idea_pkg;
  localparam int NUM_SUBKEYS = 52;

  function automatic logic [15:0] idea_add(
      input logic [15:0] lhs,
      input logic [15:0] rhs);
    idea_add = lhs + rhs;
  endfunction

  function automatic logic [15:0] idea_xor(
      input logic [15:0] lhs,
      input logic [15:0] rhs);
    idea_xor = lhs ^ rhs;
  endfunction

  // Zero represents 2^16 in IDEA's multiplicative group modulo 2^16 + 1.
  // The low-minus-high reduction avoids a division operation in hardware.
  function automatic logic [15:0] idea_multiply(
      input logic [15:0] lhs,
      input logic [15:0] rhs);
    logic [16:0] multiplicand;
    logic [16:0] multiplier;
    logic [32:0] product;
    logic [15:0] low;
    logic [16:0] low_extended;
    logic [16:0] high;
    logic [16:0] reduced;
    begin
      multiplicand = (lhs == 16'h0000) ? 17'h10000 : {1'b0, lhs};
      multiplier   = (rhs == 16'h0000) ? 17'h10000 : {1'b0, rhs};
      product      = multiplicand * multiplier;
      low          = product[15:0];
      low_extended = {1'b0, low};
      high         = product[32:16];

      if (low_extended >= high)
        reduced = low_extended - high;
      else
        reduced = low_extended + 17'h10001 - high;

      idea_multiply = reduced[16] ? 16'h0000 : reduced[15:0];
    end
  endfunction
endpackage

`endif
