TOP ?= dma_read_engine
SEED ?= 1
RANDOM_LATENCY ?= 0
ERR_ENABLE ?= 0

.PHONY: engine_sim test_engine reg_sim test clean

engine_sim:
	verilator --binary --sv --timing --assert \
		--Wall --Wno-fatal --Wno-BLKSEQ \
		-GRANDOM_LATENCY=$(RANDOM_LATENCY) \
		-GERR_ENABLE=$(ERR_ENABLE) \
		rtl/dma_pkg.sv \
		rtl/$(TOP).sv \
		../../common/tb/axi4_mem_model.sv \
		tb/$(TOP)_tb.sv \
		-top-module $(TOP)_tb
	./obj_dir/V$(TOP)_tb +verilator+seed+$(SEED)

test_engine:
	$(MAKE) engine_sim TOP=$(TOP) RANDOM_LATENCY=0 ERR_ENABLE=0
	$(MAKE) engine_sim TOP=$(TOP) RANDOM_LATENCY=0 ERR_ENABLE=1
	$(MAKE) engine_sim TOP=$(TOP) RANDOM_LATENCY=1 ERR_ENABLE=0
	$(MAKE) engine_sim TOP=$(TOP) RANDOM_LATENCY=1 ERR_ENABLE=1

reg_sim:
	verilator --binary --sv --timing --assert \
		--Wall --Wno-fatal --Wno-BLKSEQ \
		../../common/rtl/skid_buffer.sv \
		rtl/$(TOP).sv \
		tb/$(TOP)_tb.sv \
		-top-module $(TOP)_tb
	./obj_dir/V$(TOP)_tb +verilator+seed+$(SEED)

top_sim:
	verilator --binary --sv --timing --assert \
	--Wall --Wno-fatal --Wno-BLKSEQ \
	-GRANDOM_LATENCY=$(RANDOM_LATENCY) \
	-GERR_ENABLE=$(ERR_ENABLE) \
	rtl/dma_pkg.sv $$(find rtl -name "*.sv" ! -name "dma_pkg.sv") \
	$$(find ../../common/rtl -name "*.sv") \
	../../common/tb/axi4_mem_model.sv \
	tb/dma_top_tb.sv \
	-top-module dma_top_tb
	./obj_dir/Vdma_top_tb +verilator+seed+$(SEED)

test_top:
	$(MAKE) top_sim RANDOM_LATENCY=0 ERR_ENABLE=0
	$(MAKE) top_sim RANDOM_LATENCY=0 ERR_ENABLE=1
	$(MAKE) top_sim RANDOM_LATENCY=1 ERR_ENABLE=0
	$(MAKE) top_sim RANDOM_LATENCY=1 ERR_ENABLE=1

test:
	$(MAKE) test_engine TOP=dma_read_engine
	$(MAKE) test_engine TOP=dma_write_engine
	$(MAKE) reg_sim TOP=dma_regs
	$(MAKE) test_top TOP=dma_top

clean:
	rm -rf obj_dir