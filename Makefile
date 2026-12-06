COLOUR_GREEN=\n\033[0;32m
COLOUR_RED=\033[0;31m
COLOUR_BLUE=\033[0;34m
END_COLOUR=\033[0m\n

red:=$(shell tput setaf 1)
blue:=$(shell tput setaf 4)
reset:=$(shell tput sgr0)

PWD ?= $(shell pwd)

# input
SCRIPTDIR := $(PWD)/scripts
CONFIGDIR := $(PWD)/configs
PYTHONDIR := $(SCRIPTDIR)/python

# output
BUILDDIR ?= $(PWD)/build
DISTDIR ?= $(PWD)/dist/$(BOARD)
INSTALLDIR := $(PWD)/install

UBOOT_SRC ?= https://github.com/sophgo/u-boot-2021.10.git
UBOOT_REF ?= 4da11f6bb3
SBI_SRC ?= -b sg200x-dev https://github.com/sophgo/opensbi.git
SBI_REF ?= 6766e9cc
FSBL_SRC ?= -b sg200x-dev https://github.com/sophgo/fsbl.git
FSBL_REF ?= 5a80c12

CROSS_COMPILE ?= riscv64-linux-gnu-

OVERDRIVE ?= y

include $(CONFIGDIR)/settings.mk

BOARD_NOT_REQUIRED := clean distclean duo duo256 duos duos-emmc licheervnano duo-gadget duo256-gadget duos-gadget
BOARD_REQUIRED := $(if $(MAKECMDGOALS),$(filter-out $(BOARD_NOT_REQUIRED),$(MAKECMDGOALS)),__default__)
ifneq ($(BOARD_REQUIRED),)
ifndef BOARD
$(error $(red)BOARD is not set$(reset))
endif

ifneq ("$(wildcard $(CONFIGDIR)/$(BOARD)/settings.mk)","")
include $(CONFIGDIR)/$(BOARD)/settings.mk
else
$(error $(red)Board $(BOARD) not supported$(reset))
endif

$(info $(blue)Board: $(BOARD)$(reset))
$(info $(blue)Storage: $(STORAGE_TYPE)$(reset))

$(shell mkdir -p $(BUILDDIR) $(DISTDIR) $(INSTALLDIR))

endif

NPROCS := $(shell nproc)

$(BUILDDIR)/uboot-prepare-checkout-stamp:
	@echo "$(COLOUR_GREEN)Checking out U-Boot for $(BOARD)$(END_COLOUR)"
	@mkdir -p $(BUILDDIR)
	@git clone $(UBOOT_SRC) $(BUILDDIR)/u-boot
	@cd $(BUILDDIR)/u-boot && git checkout $(UBOOT_REF)
	@touch $@

$(BUILDDIR)/uboot-prepare-patch-stamp: $(BUILDDIR)/uboot-prepare-checkout-stamp
	@echo "$(COLOUR_GREEN)Patching U-Boot for $(BOARD)$(END_COLOUR)"
	@$(foreach file, $(wildcard $(CONFIGDIR)/common/patches/u-boot/*.patch), cd $(BUILDDIR)/u-boot && git apply --ignore-whitespace $(file) || exit 1;)
	@$(foreach file, $(wildcard $(CONFIGDIR)/$(BOARD)/patches/u-boot/*.patch), cd $(BUILDDIR)/u-boot && git apply --ignore-whitespace $(file) || exit 1;)
	@cp $(CONFIGDIR)/$(BOARD)/u-boot/defconfig $(BUILDDIR)/u-boot/configs/$(BOARD)_defconfig
	@$(foreach file, $(wildcard $(CONFIGDIR)/common/dts/$(CHIP)/*), cp $(file) $(BUILDDIR)/u-boot/arch/riscv/dts/;)
	@$(foreach file, $(wildcard $(CONFIGDIR)/common/dts/$(CHIP)_$(ARCH)/*), cp $(file) $(BUILDDIR)/u-boot/arch/riscv/dts/;)
	@$(foreach file, $(wildcard $(CONFIGDIR)/$(BOARD)/dts/*), cp $(file) $(BUILDDIR)/u-boot/arch/riscv/dts/;)
	@cp $(CONFIGDIR)/$(BOARD)/u-boot/cvitek.h $(BUILDDIR)/u-boot/include/cvitek.h
	@cp $(CONFIGDIR)/$(BOARD)/u-boot/cvi_board_init.c $(BUILDDIR)/u-boot/board/cvitek/cvi_board_init.c
	@python3 $(PYTHONDIR)/mmap_conv.py --type h $(CONFIGDIR)/$(BOARD)/memmap.py $(BUILDDIR)/u-boot/include/cvi_board_memmap.h
ifeq ($(GADGET_YAML),)
	@python3 $(PYTHONDIR)/mkcvipart.py $(CONFIGDIR)/$(BOARD)/$(PARTITION_FILE) $(BUILDDIR)/u-boot/include/
else
	@python3 $(PYTHONDIR)/mkcvipart.py $(GADGET_YAML) $(BUILDDIR)/u-boot/include
endif
	@python3 $(PYTHONDIR)/mk_imgHeader.py $(CONFIGDIR)/$(BOARD)/$(PARTITION_FILE) $(BUILDDIR)/u-boot/include/ 
	@touch $@

$(BUILDDIR)/uboot-prepare-configure-stamp: $(BUILDDIR)/uboot-prepare-patch-stamp
	@echo "$(COLOUR_GREEN)Configuring U-Boot for $(BOARD)$(END_COLOUR)"
	@cd $(BUILDDIR)/u-boot/ && $(MAKE) -j$(NPROCS) BOARD=$(CHIP) CONFIG_USE_DEFAULT_ENV=y STORAGE_TYPE=$(STORAGE_TYPE) CHIP=$(UBOOT_CHIP) CVIBOARD=$(UBOOT_BOARD) CROSS_COMPILE=$(CROSS_COMPILE) $(BOARD)_defconfig
	@touch $@

$(BUILDDIR)/uboot-compile-stamp: $(BUILDDIR)/uboot-prepare-configure-stamp
	@echo "$(COLOUR_GREEN)Building U-Boot for $(BOARD)$(END_COLOUR)"
	@cd $(BUILDDIR)/u-boot/ && $(MAKE) -j$(NPROCS) BOARD=$(CHIP) CONFIG_USE_DEFAULT_ENV=y STORAGE_TYPE=$(STORAGE_TYPE) CHIP=$(UBOOT_CHIP) CVIBOARD=$(UBOOT_BOARD) CROSS_COMPILE=$(CROSS_COMPILE)
	@cd $(BUILDDIR)/u-boot/ && $(MAKE) -j$(NPROCS) BOARD=$(CHIP) CONFIG_USE_DEFAULT_ENV=y STORAGE_TYPE=$(STORAGE_TYPE) CHIP=$(UBOOT_CHIP) CVIBOARD=$(UBOOT_BOARD) CROSS_COMPILE=$(CROSS_COMPILE) u-boot-initial-env
	@cp $(BUILDDIR)/u-boot/u-boot.bin $(BUILDDIR)
	@cp $(BUILDDIR)/u-boot/u-boot.dtb $(BUILDDIR)
ifneq ($(DISTRO_BOOTPART),)
	@echo "distro_bootpart=$(DISTRO_BOOTPART)" >> $(BUILDDIR)/u-boot/u-boot-initial-env
else
ifneq ($(GADGET_YAML),)
	@python3 $(PYTHONDIR)/gadget.py $(GADGET_YAML) $(BUILDDIR)/u-boot/u-boot-initial-env
endif
endif
	@mkdir -p $(DISTDIR)
ifeq ($(STORAGE_TYPE),emmc)
	@mkdir -p $(DISTDIR)/emmc
	@cp $(BUILDDIR)/u-boot/u-boot-initial-env $(DISTDIR)/emmc/u-boot-initial-env
	@mkenvimage -s 0x20000 -o $(DISTDIR)/emmc/uboot.env $(DISTDIR)/emmc/u-boot-initial-env
else
	@cp $(BUILDDIR)/u-boot/u-boot-initial-env $(DISTDIR)/u-boot-initial-env
	@mkenvimage -s 0x20000 -o $(DISTDIR)/uboot.env $(DISTDIR)/u-boot-initial-env
endif
	@cp $(BUILDDIR)/u-boot/u-boot-initial-env $(BUILDDIR)
	@touch $@

uboot-prep: $(BUILDDIR)/uboot-prepare-configure-stamp

uboot: $(BUILDDIR)/uboot-compile-stamp

uboot-clean:
	@rm -rf $(BUILDDIR)/u-boot
	@rm -f $(BUILDDIR)/uboot-*-stamp


$(BUILDDIR)/opensbi-prepare-checkout-stamp:
	@echo "$(COLOUR_GREEN)Checking out OpenSBI for $(BOARD)$(END_COLOUR)"
	@mkdir -p $(BUILDDIR)
	@git clone $(SBI_SRC) $(BUILDDIR)/opensbi
	@cd $(BUILDDIR)/opensbi && git checkout $(SBI_REF)
	@touch $@

$(BUILDDIR)/opensbi-prepare-patch-stamp: $(BUILDDIR)/opensbi-prepare-checkout-stamp
	@echo "$(COLOUR_GREEN)Patching OpenSBI for $(BOARD)$(END_COLOUR)"
	@$(foreach file, $(wildcard $(CONFIGDIR)/common/patches/opensbi/*.patch), cd $(BUILDDIR)/opensbi && git apply --ignore-whitespace $(file) || exit 1;)
	@$(foreach file, $(wildcard $(CONFIGDIR)/$(BOARD)/patches/opensbi/*.patch), cd $(BUILDDIR)/opensbi && git apply --ignore-whitespace $(file) || exit 1;)
	@touch $@

$(BUILDDIR)/opensbi-compile-stamp: $(BUILDDIR)/opensbi-prepare-patch-stamp $(BUILDDIR)/uboot-compile-stamp
	@echo "$(COLOUR_GREEN)Building OpenSBI for $(BOARD)$(END_COLOUR)"
	@cd $(BUILDDIR)/opensbi && CROSS_COMPILE=$(CROSS_COMPILE) make PLATFORM=generic CHIP_ARCH=$(shell echo $(CHIP) | tr  '[:lower:]' '[:upper:]') OPENSBI_PATH=$(BUILDDIR)/opensbi FW_FDT_PATH=$(BUILDDIR)/u-boot.dtb
	@cp $(BUILDDIR)/opensbi/build/platform/generic/firmware/fw_dynamic.bin $(BUILDDIR) 
	@touch $@

opensbi-prep: $(BUILDDIR)/opensbi-prepare-patch-stamp

opensbi: $(BUILDDIR)/opensbi-compile-stamp

opensbi-clean:
	@rm -rf $(BUILDDIR)/opensbi
	@rm -f $(BUILDDIR)/opensbi-*-stamp


$(BUILDDIR)/fsbl-prepare-checkout-stamp:
	@echo "$(COLOUR_GREEN)Checking out FSBL for $(BOARD)$(END_COLOUR)"
	@mkdir -p $(BUILDDIR)
	@git clone $(FSBL_SRC) $(BUILDDIR)/fsbl
	@cd $(BUILDDIR)/fsbl && git checkout $(FSBL_REF)
	@touch $@

$(BUILDDIR)/fsbl-prepare-patch-stamp: $(BUILDDIR)/fsbl-prepare-checkout-stamp
	@echo "$(COLOUR_GREEN)Patching FSBL for $(BOARD)$(END_COLOUR)"
	@$(foreach file, $(wildcard $(CONFIGDIR)/common/patches/fsbl/*.patch), cd $(BUILDDIR)/fsbl && git apply --ignore-whitespace $(file) || exit 1;)
	@$(foreach file, $(wildcard $(CONFIGDIR)/$(BOARD)/patches/fsbl/*.patch), cd $(BUILDDIR)/fsbl && git apply --ignore-whitespace $(file) || exit 1;)
	@python3 $(PYTHONDIR)/mmap_conv.py --type h $(CONFIGDIR)/$(BOARD)/memmap.py $(BUILDDIR)/fsbl/plat/$(CHIP)/include/cvi_board_memmap.h
	@printf '\163\000\120\020\157\360\337\377' > $(BUILDDIR)/fsbl/blank.bin
	@touch $@

$(BUILDDIR)/fsbl-compile-stamp: $(BUILDDIR)/fsbl-prepare-patch-stamp $(BUILDDIR)/opensbi-compile-stamp $(BUILDDIR)/uboot-compile-stamp
	@echo "$(COLOUR_GREEN)Building FSBL for $(BOARD)$(END_COLOUR)"
ifeq ($(BOARD),duo)
	@cd $(BUILDDIR)/fsbl && OD_CLK_SEL=$(OVERDRIVE) $(MAKE) -j$(NPROCS) ARCH=$(ARCH) CHIP_ARCH=$(CHIP) BOOT_CPU=$(BOOT_CPU) DDR_CFG=$(DDR_CFG) RTOS_ENABLE_FREERTOS=y RTOS_DUMP_PRINT_SZ_IDX=17 BLCP_2ND_PATH=$(BUILDDIR)/fsbl/blank.bin LOADER_2ND_PATH=$(BUILDDIR)/u-boot.bin \
    CROSS_COMPILE=$(CROSS_COMPILE)
else
	@cd $(BUILDDIR)/fsbl && OD_CLK_SEL=$(OVERDRIVE) $(MAKE) -j$(NPROCS) ARCH=$(ARCH) CHIP_ARCH=$(CHIP) BOOT_CPU=$(BOOT_CPU) DDR_CFG=$(DDR_CFG) RTOS_ENABLE_FREERTOS=y BLCP_2ND_PATH=$(BUILDDIR)/fsbl/blank.bin LOADER_2ND_PATH=$(BUILDDIR)/u-boot.bin \
    CROSS_COMPILE=$(CROSS_COMPILE)
endif
	@cp $(BUILDDIR)/fsbl/build/$(CHIP)/fip.bin $(BUILDDIR)
	@mkdir -p $(DISTDIR)
ifeq ($(STORAGE_TYPE),emmc)
	@cp $(BUILDDIR)/fsbl/build/$(CHIP)/fip.bin $(DISTDIR)/fip-emmc.bin
else
	@cp $(BUILDDIR)/fsbl/build/$(CHIP)/fip.bin $(DISTDIR)/fip.bin
endif
	@touch $@

fsbl-prep: $(BUILDDIR)/fsbl-prepare-patch-stamp

fsbl: $(BUILDDIR)/fsbl-compile-stamp

fsbl-clean:
	@rm -rf $(BUILDDIR)/fsbl
	@rm -f $(BUILDDIR)/fsbl-*-stamp

duo:
	$(MAKE) BOARD=duo fsbl

duo256:
	$(MAKE) BOARD=duo256 fsbl

duos:
	$(MAKE) BOARD=duos fsbl

duos-emmc:
	$(MAKE) BOARD=duos-emmc fsbl

licheervnano:
	$(MAKE) BOARD=licheervnano fsbl

prep-gadget:
	$(MAKE) BOARD=$(BOARD) GADGET_YAML=$(CONFIGDIR)/common/gadget.yaml fsbl
	@mkdir -p $(INSTALLDIR)/meta
	@cp $(CONFIGDIR)/common/cloud-init/* $(INSTALLDIR)/
	@cp $(CONFIGDIR)/common/gadget.yaml $(INSTALLDIR)/meta/
	@cp $(CONFIGDIR)/$(BOARD)/snap.yaml $(INSTALLDIR)/meta/snap.yaml
	@cp $(DISTDIR)/fip.bin $(DISTDIR)/u-boot-initial-env $(DISTDIR)/uboot.env $(INSTALLDIR)/

duo-gadget: BOARD=duo
duo-gadget: prep-gadget

duo256-gadget: BOARD=duo256
duo256-gadget: prep-gadget

duos-gadget: BOARD=duos
duos-gadget: prep-gadget

clean:
	@rm -rf $(BUILDDIR)

distclean: clean
	@test -d /dist && rm -rf /dist || true
	@test -d $(PWD)/dist && rm -rf $(PWD)/dist || true
	@test -d $(INSTALLDIR) && rm -rf $(INSTALLDIR)

.PHONY: clean distclean \
	duo duo-gadget \
	duo256 duo256-gadget \
	duos duos-emmc duos-gadget duos-emmc-gadget \
	fsbl fsbl-clean fsbl-prep \
	opensbi opensbi-clean opensbi-prep \
	uboot uboot-clean uboot-prep \
	prep-gadget
