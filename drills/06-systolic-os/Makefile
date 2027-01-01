P ?= 2
DATA_W ?= 8
ACC_W ?= 32
DIM_W ?= 16
SEED ?= 42
PERIOD ?= 10
TOP ?= systolic_os
TB ?= systolic_os_tb

.PHONY: all vectors sim test clean

all: sim

vectors:
	PYTHONPATH=tb python3 -c "from gen_vectors import gen_vectors; gen_vectors(p=$(P), acc_w=$(ACC_W), seed=$(SEED))"

sim: vectors
	xvlog --sv $$(find rtl -name "*.sv") ../05-mac-pe/rtl/mac_pe_d.sv tb/$(TB).sv
	xvlog "$(XILINX_VIVADO)/data/verilog/src/glbl.v"
	xelab $(TB) glbl \
		-L unisims_ver \
		-generic_top "P=$(P)" \
		-generic_top "DATA_W=$(DATA_W)" \
		-generic_top "ACC_W=$(ACC_W)" \
		-generic_top "DIM_W=$(DIM_W)" \
		-s mac_pe_sim
	xsim mac_pe_sim -runall
	rm -f vectors.txt

test:
	@if command -v xvlog >/dev/null 2>&1; then \
		$(MAKE) sim P=2 && \
		$(MAKE) sim P=4 && \
		$(MAKE) sim P=8; \
	else \
		echo "SKIP: Drill 06 requires Vivado XSIM"; \
	fi

synth:
	vivado -mode batch -nojournal -nolog \
		-source ../../scripts/synth.tcl \
		-tclargs $(TOP) $(CURDIR) $(PERIOD) \
		P=$(P) DATA_W=$(DATA_W) ACC_W=$(ACC_W) DIM_W=$(DIM_W)

clean:
	rm -rf obj_dir tb/__pycache__ .Xil xsim.dir
	rm -f vectors.txt *.jou *.log *.pb
