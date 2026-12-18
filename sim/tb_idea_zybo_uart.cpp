#include "Videa_zybo_top.h"
#include "verilated.h"

#include <array>
#include <cstdint>
#include <iostream>

namespace {

constexpr unsigned kSourceClocksPerCoreBit = 542 * 4;

void tick(Videa_zybo_top& dut) {
  dut.clk = 0;
  dut.eval();
  dut.clk = 1;
  dut.eval();
}

void tick_many(Videa_zybo_top& dut, unsigned count) {
  for (unsigned index = 0; index < count; ++index)
    tick(dut);
}

void send_byte(Videa_zybo_top& dut, uint8_t value) {
  dut.pmod_uart_rx_in = 0;
  tick_many(dut, kSourceClocksPerCoreBit);
  for (unsigned bit = 0; bit < 8; ++bit) {
    dut.pmod_uart_rx_in = (value >> bit) & 1U;
    tick_many(dut, kSourceClocksPerCoreBit);
  }
  dut.pmod_uart_rx_in = 1;
  tick_many(dut, kSourceClocksPerCoreBit);
}

bool receive_byte(Videa_zybo_top& dut, uint8_t& value, unsigned timeout_ticks) {
  unsigned waited = 0;
  while (dut.pmod_uart_tx_out != 0) {
    tick(dut);
    if (++waited >= timeout_ticks)
      return false;
  }
  tick_many(dut, kSourceClocksPerCoreBit);

  value = 0;
  for (unsigned bit = 0; bit < 8; ++bit) {
    if (dut.pmod_uart_tx_out)
      value |= static_cast<uint8_t>(1U << bit);
    tick_many(dut, kSourceClocksPerCoreBit);
  }
  return true;
}

}  // namespace

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  Videa_zybo_top dut;

  dut.clk = 0;
  dut.reset_button = 1;
  dut.pmod_uart_rx_in = 1;
  tick_many(dut, 20);
  dut.reset_button = 0;
  tick_many(dut, 20);

  const std::array<uint8_t, 24> request{
      0x00, 0x00, 0x00, 0x01, 0x00, 0x02, 0x00, 0x03,
      0x00, 0x01, 0x00, 0x02, 0x00, 0x03, 0x00, 0x04,
      0x00, 0x05, 0x00, 0x06, 0x00, 0x07, 0x00, 0x08,
  };
  for (uint8_t byte : request)
    send_byte(dut, byte);

  const std::array<uint8_t, 8> expected{
      0x11, 0xfb, 0xed, 0x2b, 0x01, 0x98, 0x6d, 0xe5,
  };
  std::array<uint8_t, 8> actual{};
  for (unsigned index = 0; index < actual.size(); ++index) {
    if (!receive_byte(dut, actual[index], 500000)) {
      std::cerr << "Timeout waiting for Zybo UART response byte "
                << index << '\n';
      return 1;
    }
  }

  if (actual != expected) {
    std::cerr << "Zybo UART ciphertext mismatch\n";
    return 1;
  }

  std::cout << "PASS: Zybo top TX/RX known IDEA UART vector\n";
  dut.final();
  return 0;
}
