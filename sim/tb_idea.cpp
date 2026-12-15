#include "VIdea.h"
#include "verilated.h"

#include <array>
#include <cstdint>
#include <iomanip>
#include <iostream>
#include <string>

namespace {

constexpr uint32_t kModulus = 0x10001U;

uint16_t mul(uint16_t lhs, uint16_t rhs) {
  const uint32_t left = lhs == 0 ? 0x10000U : lhs;
  const uint32_t right = rhs == 0 ? 0x10000U : rhs;
  return static_cast<uint16_t>(
      (static_cast<uint64_t>(left) * right) % kModulus);
}

std::array<uint16_t, 52> expand_key(__uint128_t key) {
  std::array<uint16_t, 52> result{};
  unsigned output = 0;
  while (output < result.size()) {
    for (int word = 7; word >= 0 && output < result.size(); --word) {
      result[output++] = static_cast<uint16_t>(key >> (word * 16));
    }

    key = (key << 25) | (key >> 103);
  }
  return result;
}

std::array<uint16_t, 4> encrypt_reference(
    __uint128_t key, const std::array<uint16_t, 4>& block) {
  const auto subkey = expand_key(key);
  auto x = block;

  for (int round = 0; round < 8; ++round) {
    const unsigned base = round * 6;
    const uint16_t a = mul(x[0], subkey[base]);
    const uint16_t b = static_cast<uint16_t>(x[1] + subkey[base + 1]);
    const uint16_t c = static_cast<uint16_t>(x[2] + subkey[base + 2]);
    const uint16_t d = mul(x[3], subkey[base + 3]);
    const uint16_t e = static_cast<uint16_t>(a ^ c);
    const uint16_t f = static_cast<uint16_t>(b ^ d);
    const uint16_t g = mul(e, subkey[base + 4]);
    const uint16_t first_sum = static_cast<uint16_t>(f + g);
    const uint16_t h = mul(first_sum, subkey[base + 5]);
    const uint16_t i = static_cast<uint16_t>(g + h);

    x = {
        static_cast<uint16_t>(a ^ h),
        static_cast<uint16_t>(c ^ h),
        static_cast<uint16_t>(b ^ i),
        static_cast<uint16_t>(d ^ i),
    };
  }

  return {
      mul(x[0], subkey[48]),
      static_cast<uint16_t>(x[2] + subkey[49]),
      static_cast<uint16_t>(x[1] + subkey[50]),
      mul(x[3], subkey[51]),
  };
}

void apply_key(VIdea& dut, __uint128_t key) {
  dut.a[0] = static_cast<uint32_t>(key);
  dut.a[1] = static_cast<uint32_t>(key >> 32);
  dut.a[2] = static_cast<uint32_t>(key >> 64);
  dut.a[3] = static_cast<uint32_t>(key >> 96);
}

bool check_vector(
    VIdea& dut,
    __uint128_t key,
    const std::array<uint16_t, 4>& input,
    const std::array<uint16_t, 4>* expected = nullptr) {
  apply_key(dut, key);
  dut.x1 = input[0];
  dut.x2 = input[1];
  dut.x3 = input[2];
  dut.x4 = input[3];
  dut.eval();

  const std::array<uint16_t, 4> actual{dut.y1, dut.y2, dut.y3, dut.y4};
  const auto reference = expected == nullptr
      ? encrypt_reference(key, input)
      : *expected;
  if (actual == reference)
    return true;

  std::cerr << std::hex << std::setfill('0')
            << "Mismatch for key "
            << std::setw(16) << static_cast<uint64_t>(key >> 64)
            << std::setw(16) << static_cast<uint64_t>(key)
            << ", input " << std::setw(4) << input[0] << ' '
            << std::setw(4) << input[1] << ' '
            << std::setw(4) << input[2] << ' '
            << std::setw(4) << input[3]
            << ", expected " << std::setw(4) << reference[0] << ' '
            << std::setw(4) << reference[1] << ' '
            << std::setw(4) << reference[2] << ' '
            << std::setw(4) << reference[3]
            << ", got " << std::setw(4) << actual[0] << ' '
            << std::setw(4) << actual[1] << ' '
            << std::setw(4) << actual[2] << ' '
            << std::setw(4) << actual[3] << '\n';
  return false;
}

__uint128_t next_random(__uint128_t& state) {
  state ^= state << 13;
  state ^= state >> 7;
  state ^= state << 17;
  return state;
}

}  // namespace

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  VIdea dut;
  unsigned tests = 0;

  // Known IDEA encryption vector.
  const __uint128_t standard_key =
      (__uint128_t{0x0001000200030004ULL} << 64) |
      0x0005000600070008ULL;
  const std::array<uint16_t, 4> standard_output{
      0x11fb, 0xed2b, 0x0198, 0x6de5};
  if (!check_vector(
          dut, standard_key, {0x0000, 0x0001, 0x0002, 0x0003},
          &standard_output))
    return 1;
  ++tests;

  const std::array<std::array<uint16_t, 4>, 5> edge_blocks{{
      {0x0000, 0x0000, 0x0000, 0x0000},
      {0xffff, 0xffff, 0xffff, 0xffff},
      {0x0000, 0xffff, 0x0000, 0xffff},
      {0x8000, 0x0001, 0xffff, 0x0000},
      {0xffec, 0xbbec, 0x1134, 0x0003},
  }};
  for (const auto& block : edge_blocks) {
    if (!check_vector(dut, 0, block))
      return 1;
    if (!check_vector(dut, ~__uint128_t{0}, block))
      return 1;
    ++tests += 2;
  }

  __uint128_t state =
      (__uint128_t{0x243f6a8885a308d3ULL} << 64) |
      0x13198a2e03707344ULL;
  for (unsigned index = 0; index < 2000; ++index) {
    const __uint128_t key = next_random(state);
    const __uint128_t plain = next_random(state);
    const std::array<uint16_t, 4> block{
        static_cast<uint16_t>(plain >> 48),
        static_cast<uint16_t>(plain >> 32),
        static_cast<uint16_t>(plain >> 16),
        static_cast<uint16_t>(plain),
    };
    if (!check_vector(dut, key, block))
      return 1;
    ++tests;
  }

  std::cout << "PASS: " << tests << " IDEA vectors matched the reference model\n";
  dut.final();
  return 0;
}
