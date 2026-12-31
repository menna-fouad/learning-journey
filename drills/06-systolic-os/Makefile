P ?= 2
DATA_W ?= 8
ACC_W ?= 32

TOP = systolic_mesh_tb
TB = systolic_mesh_tb

PARAMS = -GP=$(P) -GDATA_W=$(DATA_W) -GACC_W=$(ACC_W)

.PHONY: all vectors sim test clean

all: sim

vectors:
	PYTHONPATH=tb python3 -c "from gen_vectors import gen_vectors; gen_vectors(p=$(P), acc_w=$(ACC_W), single_tile=True)"

sim: vectors
	verilator --binary --sv --timing --assert -Wall -Wno-fatal \
	$$(find rtl -name "*.sv") ../05-mac-pe/rtl/mac_pe_c.sv tb/$(TB).sv \
	--top-module $(TOP) \
	$(PARAMS) \
	&& ./obj_dir/V$(TB)
	rm -f vectors.txt

test:
	$(MAKE) sim P=2
	$(MAKE) sim P=4
	$(MAKE) sim P=8

clean:
	rm -rf obj_dir tb/__pycache__
	rm -f vectors.txt