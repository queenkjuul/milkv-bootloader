COLOUR_GREEN=\n\033[0;32m
COLOUR_RED=\033[0;31m
COLOUR_BLUE=\033[0;34m
END_COLOUR=\033[0m\n

red:=$(shell tput setaf 1)
blue:=$(shell tput setaf 4)
reset:=$(shell tput sgr0)

PWD ?= $(shell pwd)

TEXT_BASE ?= 2149580832 # 0x80200020 in decimal
BOOT_DEV ?= mmc0:2
ROOT_DEV ?= /dev/mmcblk0p2

# input
SCRIPTDIR := $(PWD)/scripts
CONFIGDIR := $(PWD)/configs
PYTHONDIR := $(SCRIPTDIR)/python

# output
BUILDDIR ?= $(PWD)/build
DISTDIR ?= $(PWD)/dist/$(TARGET)
INSTALLDIR := $(PWD)/install

UBOOT_SRC ?= https://github.com/u-boot/u-boot.git
UBOOT_TAG ?= v2026.10
UBOOT_REF ?= 
SBI_SRC ?= https://github.com/riscv-software-src/opensbi.git
SBI_TAG ?= v1.9
FIPTOOL_SRC ?= https://github.com/sophgo/fiptool.git

CROSS_COMPILE ?= riscv64-linux-gnu-

BOARD_NOT_REQUIRED := clean distclean duo duo256 duos duos-emmc licheervnano duo-gadget duo256-gadget duos-gadget
BOARD_REQUIRED := $(if $(MAKECMDGOALS),$(filter-out $(BOARD_NOT_REQUIRED),$(MAKECMDGOALS)),__default__)
ifneq ($(BOARD_REQUIRED),)
ifndef TARGET
$(error $(red)TARGET is not set$(reset))
endif

ifneq ("$(wildcard $(CONFIGDIR)/$(TARGET)/settings.mk)","")
include $(CONFIGDIR)/$(TARGET)/settings.mk
else
$(error $(red)Target $(TARGET) not supported$(reset))
endif
ifeq ($(TARGET),duo)
DEFCONFIG = milkv_duo_defconfig
else ifeq ($(TARGET),duo256)
DEFCONFIG = milkv_duo_256m_defconfig
else ifeq ($(TARGET),duos)
DEFCONFIG = milkv_duos_defconfig
else ifeq ($(target),licheervnano)
DEFCONFIG = sipeed_licheerv_nano_defconfig
endif

$(info $(blue)Target: $(TARGET)$(reset))
$(info $(blue)Storage: $(STORAGE_TYPE)$(reset))
$(info $(blue)U-Boot Config: $(DEFCONFIG)$(reset))

$(shell mkdir -p $(BUILDDIR) $(DISTDIR))
ifneq ($(GADGET_YAML),)
$(shell mkdir -p $(INSTALLDIR))
endif

endif

NPROCS := $(shell nproc)

$(BUILDDIR)/uboot-prepare-checkout-stamp:
	@echo "$(COLOUR_GREEN)Checking out U-Boot for $(TARGET)$(END_COLOUR)"
	@mkdir -p $(BUILDDIR)
ifeq ($(UBOOT_TAG),)
	@git clone $(UBOOT_SRC) $(BUILDDIR)/u-boot
else
	@git clone --depth 1 --branch $(UBOOT_TAG) $(UBOOT_SRC) $(BUILDDIR)/u-boot
endif
ifneq ($(UBOOT_REF),)
	@cd $(BUILDDIR)/u-boot && git checkout $(UBOOT_REF)
endif
	@touch $@

$(BUILDDIR)/uboot-prepare-patch-stamp: $(BUILDDIR)/uboot-prepare-checkout-stamp
	@echo "$(COLOUR_GREEN)Patching U-Boot for $(TARGET)$(END_COLOUR)"
	@$(foreach file, $(wildcard $(CONFIGDIR)/common/patches/u-boot/*.patch), cd $(BUILDDIR)/u-boot && git apply --ignore-whitespace $(file) || exit 1;)
	@$(foreach file, $(wildcard $(CONFIGDIR)/$(TARGET)/patches/u-boot/*.patch), cd $(BUILDDIR)/u-boot && git apply --ignore-whitespace $(file) || exit 1;)
	@touch $@

$(BUILDDIR)/uboot-prepare-configure-stamp: $(BUILDDIR)/uboot-prepare-patch-stamp
	@echo "$(COLOUR_GREEN)Configuring U-Boot for $(TARGET)$(END_COLOUR)"
	@cd $(BUILDDIR)/u-boot && $(MAKE) CROSS_COMPILE=$(CROSS_COMPILE) $(DEFCONFIG)

$(BUILDDIR)/uboot-compile-stamp: $(BUILDDIR)/uboot-prepare-configure-stamp
	@echo "$(COLOUR_GREEN)Building U-Boot for $(TARGET)$(END_COLOUR)"
	@cd $(BUILDDIR)/u-boot && $(MAKE) CROSS_COMPILE=$(CROSS_COMPILE)
	@cd $(BUILDDIR)/u-boot && $(MAKE) CROSS_COMPILE=$(CROSS_COMPILE) u-boot-initial-env
	@cp $(BUILDDIR)/u-boot/u-boot.bin $(BUILDDIR)
	@cp $(BUILDDIR)/u-boot/u-boot.dtb $(BUILDDIR)
ifneq ($(DISTRO_BOOTPART),)
	@echo "distro_bootpart=$(DISTRO_BOOTPART)" >> $(BUILDDIR)/u-boot/u-boot-initial-env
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
	@echo "$(COLOUR_GREEN)Checking out OpenSBI for $(TARGET)$(END_COLOUR)"
	@mkdir -p $(BUILDDIR)
	@git clone $(SBI_SRC) $(BUILDDIR)/opensbi
	@cd $(BUILDDIR)/opensbi && git checkout $(SBI_REF)
	@touch $@

$(BUILDDIR)/opensbi-prepare-patch-stamp: $(BUILDDIR)/opensbi-prepare-checkout-stamp
	@echo "$(COLOUR_GREEN)Patching OpenSBI for $(TARGET)$(END_COLOUR)"
	@$(foreach file, $(wildcard $(CONFIGDIR)/common/patches/opensbi/*.patch), cd $(BUILDDIR)/opensbi && git apply --ignore-whitespace $(file) || exit 1;)
	@$(foreach file, $(wildcard $(CONFIGDIR)/$(TARGET)/patches/opensbi/*.patch), cd $(BUILDDIR)/opensbi && git apply --ignore-whitespace $(file) || exit 1;)
	@touch $@

$(BUILDDIR)/opensbi-compile-stamp: $(BUILDDIR)/opensbi-prepare-patch-stamp $(BUILDDIR)/uboot-compile-stamp
	@echo "$(COLOUR_GREEN)Building OpenSBI for $(TARGET)$(END_COLOUR)"
	@cd $(BUILDDIR)/opensbi && CROSS_COMPILE=$(CROSS_COMPILE) make PLATFORM=generic OPENSBI_PATH=$(BUILDDIR)/opensbi FW_FDT_PATH=$(BUILDDIR)/u-boot.dtb
	@cp $(BUILDDIR)/opensbi/build/platform/generic/firmware/fw_dynamic.bin $(BUILDDIR) 
	@touch $@

opensbi-prep: $(BUILDDIR)/opensbi-prepare-patch-stamp

opensbi: $(BUILDDIR)/opensbi-compile-stamp

opensbi-clean:
	@rm -rf $(BUILDDIR)/opensbi
	@rm -f $(BUILDDIR)/opensbi-*-stamp


$(BUILDDIR)/fiptool-prepare-checkout-stamp:
	@echo "$(COLOUR_GREEN)Checking out fiptool$(END_COLOUR)"
	@git clone --depth 1 $(FIPTOOL_SRC) $(BUILDDIR)/fiptool
	@touch $@

$(BUILDDIR)/fiptool-prepare-patch-stamp: $(BUILDDIR)/fiptool-prepare-checkout-stamp $(BUILDDIR)/opensbi-compile-stamp $(BUILDDIR)/uboot-compile-stamp
	@echo "$(COLOUR_GREEN)Patching fiptool for $(TARGET)$(END_COLOUR)"
	@$(foreach file, $(wildcard $(CONFIGDIR)/common/patches/fiptool/*.patch), cd $(BUILDDIR)/fiptool && git apply --ignore-whitespace $(file) || exit 1;)
	@$(foreach file, $(wildcard $(CONFIGDIR)/$(TARGET)/patches/fiptool/*.patch), cd $(BUILDDIR)/fiptool && git apply --ignore-whitespace $(file) || exit 1;)
	@touch $@

$(BUILDDIR)/fiptool-compile-fip-stamp: $(BUILDDIR)/fiptool-prepare-patch-stamp $(BUILDDIR)/opensbi-compile-stamp $(BUILDDIR)/uboot-compile-stamp
	@echo "$(COLOUR_GREEN)Building fip.bin for $(TARGET)$(END_COLOUR)"
	@cd $(BUILDDIR)/fiptool && ./fiptool \
	--fsbl ./data/fsbl/$(CHIP).bin \
	--opensbi $(BUILDDIR)/fw_dynamic.bin \
	--uboot $(BUILDDIR)/u-boot/u-boot.bin \
	--rtos $(BUILDDIR)/fiptool/data/cvirtos.bin \
	--text-base $(TEXT_BASE)
	@cp $(BUILDDIR)/fiptool/fip.bin $(DISTDIR)/fip.bin

fip-prep: $(BUILDDIR)/fiptool-prepare-patch-stamp

fip: $(BUILDDIR)/fiptool-compile-fip-stamp

fip-clean:
	@rm -rf $(BUILDDIR)/fiptool || true
	@rm -rf $(BUILDDIR)/fiptool-*-stamp


duo:
	$(MAKE) TARGET=duo fip

duo256:
	$(MAKE) TARGET=duo256 fip

duos:
	$(MAKE) TARGET=duos fip

duos-emmc:
	$(MAKE) TARGET=duos-emmc fip

licheervnano:
	$(MAKE) TARGET=licheervnano fip

prep-gadget:
	$(MAKE) TARGET=$(TARGET) GADGET_YAML=$(CONFIGDIR)/common/gadget.yaml fip
	@mkdir -p $(INSTALLDIR)/meta
	@cp $(CONFIGDIR)/common/cloud-init/* $(INSTALLDIR)/
	@cp $(CONFIGDIR)/common/gadget.yaml $(INSTALLDIR)/meta/
	@cp $(CONFIGDIR)/$(TARGET)/snap.yaml $(INSTALLDIR)/meta/snap.yaml
	@cp $(DISTDIR)/fip.bin $(DISTDIR)/u-boot-initial-env $(DISTDIR)/uboot.env $(INSTALLDIR)/

duo-gadget: TARGET=duo
duo-gadget: prep-gadget

duo256-gadget: TARGET=duo256
duo256-gadget: prep-gadget

duos-gadget: TARGET=duos
duos-gadget: prep-gadget

clean:
	@rm -rf $(BUILDDIR)

distclean: clean
	@test -d /dist && rm -rf /dist || true
	@test -d $(PWD)/dist && rm -rf $(PWD)/dist || true
	@test -d $(INSTALLDIR) && rm -rf $(INSTALLDIR) || true

.PHONY: clean distclean \
	duo duo-gadget \
	duo256 duo256-gadget \
	duos duos-emmc duos-gadget duos-emmc-gadget \
	fip fip-clean fip-prep \
	opensbi opensbi-clean opensbi-prep \
	uboot uboot-clean uboot-prep \
	prep-gadget
