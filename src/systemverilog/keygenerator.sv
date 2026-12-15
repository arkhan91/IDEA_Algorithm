module keygenerator
  import idea_pkg::*;
(
    input  logic [127:0] a,
    output logic [15:0] subkey [0:NUM_SUBKEYS-1]);
  logic [127:0] rotated_key;
  integer group;
  integer word_index;
  integer output_index;

  always_comb begin
    rotated_key = a;
    output_index = 0;

    for (group = 0; group < 7; group = group + 1) begin
      for (word_index = 0; word_index < 8; word_index = word_index + 1) begin
        if (output_index < NUM_SUBKEYS) begin
          subkey[output_index] =
              rotated_key[127 - (word_index * 16) -: 16];
          output_index = output_index + 1;
        end
      end
      rotated_key = {rotated_key[102:0], rotated_key[127:103]};
    end
  end
endmodule
