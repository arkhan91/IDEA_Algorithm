#include "VIdea_pipelined.h"
#include "verilated.h"

#include <array>
#include <cstdint>
#include <iostream>

namespace {

void tick(VIdea_pipelined& dut) {
  dut.clk = 0;
  dut.eval();
  dut.clk = 1;
  dut.eval();
}

uint64_t run_vector(
    VIdea_pipelined& dut,
    uint64_t key_high,
    uint64_t key_low,
    uint64_t plaintext) {
  dut.a[0] = static_cast<uint32_t>(key_low);
  dut.a[1] = static_cast<uint32_t>(key_low >> 32);
  dut.a[2] = static_cast<uint32_t>(key_high);
  dut.a[3] = static_cast<uint32_t>(key_high >> 32);
  dut.x1 = static_cast<uint16_t>(plaintext >> 48);
  dut.x2 = static_cast<uint16_t>(plaintext >> 32);
  dut.x3 = static_cast<uint16_t>(plaintext >> 16);
  dut.x4 = static_cast<uint16_t>(plaintext);
  dut.valid_in = 1;
  tick(dut);
  dut.valid_in = 0;

  for (unsigned cycle = 0; cycle < 12 && !dut.valid_out; ++cycle)
    tick(dut);

  if (!dut.valid_out) {
    std::cerr << "Pipeline valid_out did not assert\n";
    return UINT64_MAX;
  }

  return (static_cast<uint64_t>(dut.y1) << 48)
       | (static_cast<uint64_t>(dut.y2) << 32)
       | (static_cast<uint64_t>(dut.y3) << 16)
       | static_cast<uint64_t>(dut.y4);
}

}  // namespace

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  VIdea_pipelined dut;

  dut.clk = 0;
  dut.rst_n = 0;
  dut.valid_in = 0;
  tick(dut);
  dut.rst_n = 1;
  tick(dut);

  const uint64_t standard =
      run_vector(dut, 0x0001000200030004ULL, 0x0005000600070008ULL,
                 0x0000000100020003ULL);
  if (standard != 0x11FBED2B01986DE5ULL) {
    std::cerr << "Standard pipeline mismatch: got "
              << std::hex << standard << '\n';
    return 1;
  }

  const uint64_t zero =
      run_vector(dut, 0, 0, 0);
  if (zero != 0x0001000100000000ULL) {
    std::cerr << "Zero pipeline mismatch: got "
              << std::hex << zero << '\n';
    return 1;
  }

  std::cout << "PASS: pipelined IDEA Verilator functional vectors\n";
  dut.final();
  return 0;
}
