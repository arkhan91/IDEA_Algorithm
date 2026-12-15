VERILATOR ?= verilator
OBJ_DIR := build/verilator
BYTE_OBJ_DIR := build/verilator_byte
FPGA_SOURCES := \
	src/systemverilog/idea_byte_interface.sv \
	src/systemverilog/uart.sv \
	src/systemverilog/idea_fpga_uart.sv \
	src/systemverilog/idea_zybo_top.sv
SV_SOURCES := \
	src/systemverilog/idea_pkg.sv \
	src/systemverilog/idea_primitives.sv \
	src/systemverilog/keygenerator.sv \
	src/systemverilog/round.sv \
	src/systemverilog/trafo.sv \
	src/systemverilog/Idea.sv

.PHONY: all lint build run test test-byte test-python clean

all: test test-byte test-python

lint:
	$(VERILATOR) --lint-only -Wall -Wno-DECLFILENAME --top-module Idea $(SV_SOURCES)
	$(VERILATOR) --lint-only -Wall -Wno-DECLFILENAME \
		--top-module idea_byte_interface $(SV_SOURCES) $(FPGA_SOURCES)
	$(VERILATOR) --lint-only -Wall -Wno-DECLFILENAME \
		--top-module idea_fpga_uart $(SV_SOURCES) $(FPGA_SOURCES)
	$(VERILATOR) --lint-only -Wall -Wno-DECLFILENAME \
		--top-module idea_zybo_top $(SV_SOURCES) $(FPGA_SOURCES)

build:
	mkdir -p $(OBJ_DIR)
	$(VERILATOR) --cc --exe --build -Wall -Wno-DECLFILENAME \
		--top-module Idea --Mdir $(OBJ_DIR) $(SV_SOURCES) sim/tb_idea.cpp

run: build
	./$(OBJ_DIR)/VIdea

test: lint run

test-byte: lint
	mkdir -p $(BYTE_OBJ_DIR)
	$(VERILATOR) --cc --exe --build -Wall -Wno-DECLFILENAME \
		--top-module idea_byte_interface --Mdir $(BYTE_OBJ_DIR) \
		$(SV_SOURCES) $(FPGA_SOURCES) sim/tb_idea_byte.cpp
	./$(BYTE_OBJ_DIR)/Videa_byte_interface

test-python:
	python -m py_compile tools/idea_gui.py
	python -c "from tools.idea_gui import encrypt_block, multiply; \
		assert multiply(0, 1) == 0; \
		assert encrypt_block(int('00010002000300040005000600070008', 16), \
		int('0000000100020003', 16)) == 0x11FBED2B01986DE5"

clean:
	rm -rf $(OBJ_DIR)
	rm -rf $(BYTE_OBJ_DIR)
