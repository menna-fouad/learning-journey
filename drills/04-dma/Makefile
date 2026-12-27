COMMON_RTL := ../../common/rtl
COMMON_TB := ../../common/tb

TOP ?= dma_top
TB ?= $(TOP)_tb
PERIOD ?= 10.0
SEED ?= 1

RANDOM_LATENCY ?= 0
ERR_ENABLE ?= 0
MAX_BURST ?= 16
FIFO_DEPTH ?= 16

RTL := rtl/dma_pkg.sv \
	   $$(find rtl -name "*.sv" ! -name "dma_pkg.sv") \
       $$(find $(COMMON_RTL) -name "*.sv")

PARAMS :=

ifneq ($(filter $(TB),dma_read_engine_tb dma_write_engine_tb dma_top_tb dma_perf_tb),)
    PARAMS += -GRANDOM_LATENCY=$(RANDOM_LATENCY)
    PARAMS += -GERR_ENABLE=$(ERR_ENABLE)
endif

ifeq ($(TB),dma_perf_tb)
    PARAMS += -GMAX_BURST=$(MAX_BURST)
    PARAMS += -GFIFO_DEPTH=$(FIFO_DEPTH)
endif

.PHONY: sim test_configs test synth clean

sim:
	verilator --binary --sv --timing --assert \
		--Wall --Wno-fatal -Wno-TIMESCALEMOD -Wno-EOFNEWLINE \
		-Wno-BLKSEQ -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM \
		$(PARAMS) \
		$(RTL) \
		$(COMMON_TB)/axi4_mem_model.sv \
		tb/$(TB).sv \
		-top-module $(TB)
	./obj_dir/V$(TB) +verilator+seed+$(SEED)

test_configs:
	$(MAKE) sim TB=$(TB) RANDOM_LATENCY=0 ERR_ENABLE=0
	$(MAKE) sim TB=$(TB) RANDOM_LATENCY=0 ERR_ENABLE=1
	$(MAKE) sim TB=$(TB) RANDOM_LATENCY=1 ERR_ENABLE=0
	$(MAKE) sim TB=$(TB) RANDOM_LATENCY=1 ERR_ENABLE=1

test:
	$(MAKE) test_configs TB=dma_read_engine_tb
	$(MAKE) test_configs TB=dma_write_engine_tb
	$(MAKE) sim TB=dma_regs_tb
	$(MAKE) test_configs TB=dma_top_tb

synth:
	vivado -mode batch -nojournal -nolog \
		-source ../../scripts/synth.tcl \
		-tclargs $(TOP) $(CURDIR) $(PERIOD)

clean:
	rm -rf obj_dir