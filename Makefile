VERILATOR ?= verilator
OBJ_DIR := build/verilator
SV_SOURCES := \
	src/systemverilog/idea_pkg.sv \
	src/systemverilog/idea_primitives.sv \
	src/systemverilog/keygenerator.sv \
	src/systemverilog/round.sv \
	src/systemverilog/trafo.sv \
	src/systemverilog/Idea.sv

.PHONY: all lint build run test clean

all: lint test

lint:
	$(VERILATOR) --lint-only -Wall -Wno-DECLFILENAME --top-module Idea $(SV_SOURCES)

build:
	mkdir -p $(OBJ_DIR)
	$(VERILATOR) --cc --exe --build -Wall -Wno-DECLFILENAME \
		--top-module Idea --Mdir $(OBJ_DIR) $(SV_SOURCES) sim/tb_idea.cpp

run: build
	./$(OBJ_DIR)/VIdea

test: lint run

clean:
	rm -rf $(OBJ_DIR)
