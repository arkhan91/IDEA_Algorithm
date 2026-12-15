#include "Videa_byte_interface.h"
#include "verilated.h"

#include <array>
#include <cstdint>
#include <iostream>

namespace {

void tick(Videa_byte_interface& dut) {
  dut.clk = 0;
  dut.eval();
  dut.clk = 1;
  dut.eval();
}

std::array<uint8_t, 8> run_vector(
    Videa_byte_interface& dut,
    const std::array<uint8_t, 8>& plaintext,
    const std::array<uint8_t, 16>& key) {
  std::array<uint8_t, 24> request{};
  for (unsigned index = 0; index < plaintext.size(); ++index)
    request[index] = plaintext[index];
  for (unsigned index = 0; index < key.size(); ++index)
    request[plaintext.size() + index] = key[index];

  dut.tx_ready = 0;
  for (const uint8_t byte : request) {
    if (!dut.rx_ready) {
      std::cerr << "Interface unexpectedly busy while receiving a frame\n";
      return {};
    }
    dut.rx_data = byte;
    dut.rx_valid = 1;
    tick(dut);
  }
  dut.rx_valid = 0;
  tick(dut);

  std::array<uint8_t, 8> response{};
  for (uint8_t& byte : response) {
    while (!dut.tx_valid)
      tick(dut);
    byte = dut.tx_data;
    dut.tx_ready = 1;
    tick(dut);
    dut.tx_ready = 0;
  }

  if (dut.busy || !dut.rx_ready) {
    std::cerr << "Interface did not become ready after the response\n";
    return {};
  }
  return response;
}

}  // namespace

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  Videa_byte_interface dut;

  dut.clk = 0;
  dut.rst_n = 0;
  dut.rx_data = 0;
  dut.rx_valid = 0;
  dut.tx_ready = 0;
  tick(dut);
  dut.rst_n = 1;
  tick(dut);

  const std::array<uint8_t, 8> plaintext{
      0x00, 0x00, 0x00, 0x01, 0x00, 0x02, 0x00, 0x03};
  const std::array<uint8_t, 16> key{
      0x00, 0x01, 0x00, 0x02, 0x00, 0x03, 0x00, 0x04,
      0x00, 0x05, 0x00, 0x06, 0x00, 0x07, 0x00, 0x08};
  const std::array<uint8_t, 8> expected{
      0x11, 0xfb, 0xed, 0x2b, 0x01, 0x98, 0x6d, 0xe5};

  const auto actual = run_vector(dut, plaintext, key);
  if (actual != expected) {
    std::cerr << "Byte-interface ciphertext mismatch\n";
    return 1;
  }

  const auto repeated = run_vector(dut, plaintext, key);
  if (repeated != expected) {
    std::cerr << "Repeated byte-interface transaction failed\n";
    return 1;
  }

  std::cout << "PASS: byte-interface plaintext/key frame matched IDEA ciphertext\n";
  dut.final();
  return 0;
}
