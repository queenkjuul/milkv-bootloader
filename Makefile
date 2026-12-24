COLOUR_GREEN=\n\033[0;32m
COLOUR_RED=\033[0;31m
COLOUR_BLUE=\033[0;34m
END_COLOUR=\033[0m\n

red:=$(shell tput setaf 1)
blue:=$(shell tput setaf 4)
reset:=$(shell tput sgr0)

PWD ?= $(shell pwd)

TEXT_BASE ?= 2149580832 # 0x80200020 in decimal

# input
SCRIPTDIR := $(PWD)/scripts
CONFIGDIR := $(PWD)/configs
PYTHONDIR := $(SCRIPTDIR)/python

# output
BUILDDIR ?= $(PWD)/build
DISTDIR ?= $(PWD)/dist/$(TARGET)
INSTALLDIR := $(PWD)/install

UBOOT_SRC ?= https://github.com/u-boot/u-boot.git
UBOOT_TAG ?= v2027.01-rc4
SBI_SRC ?= https://github.com/riscv-software-src/opensbi.git
SBI_TAG ?= v1.9
FIPTOOL_SRC ?= https://github.com/sophgo/fiptool.git

CROSS_COMPILE ?= riscv64-linux-gnu-

BOARD_NOT_REQUIRED := clean distclean duo duo256m duos licheervnano duo-gadget duo256m-gadget duos-gadget uboot-clean opensbi-clean fip-clean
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

$(info $(blue)Target: $(TARGET)$(reset))
$(info $(blue)U-Boot Config: $(DEFCONFIG)$(reset))
$(info $(blue)Device Tree: $(DEV_TREE)$(reset))

$(shell mkdir -p $(BUILDDIR) $(DISTDIR))
ifneq ($(GADGET_YAML),)
$(shell mkdir -p $(INSTALLDIR))
endif

endif

NPROCS := $(shell nproc)

$(BUILDDIR)/uboot-prepare-checkout-stamp:
	@echo "$(COLOUR_GREEN)Checking out U-Boot for $(TARGET)$(END_COLOUR)"
	@git clone --depth 1 --branch $(UBOOT_TAG) $(UBOOT_SRC) $(BUILDDIR)/u-boot
	@touch $@

$(BUILDDIR)/uboot-prepare-patch-stamp: $(BUILDDIR)/uboot-prepare-checkout-stamp
	@echo "$(COLOUR_GREEN)Patching U-Boot for $(TARGET)$(END_COLOUR)"
	@$(foreach file, $(wildcard $(CONFIGDIR)/common/patches/u-boot/*.patch), cd $(BUILDDIR)/u-boot && git apply --ignore-whitespace $(file) || exit 1;)
	@$(foreach file, $(wildcard $(CONFIGDIR)/$(TARGET)/patches/u-boot/*.patch), cd $(BUILDDIR)/u-boot && git apply --ignore-whitespace $(file) || exit 1;)
	@touch $@

$(BUILDDIR)/uboot-prepare-configure-stamp: $(BUILDDIR)/uboot-prepare-patch-stamp
	@echo "$(COLOUR_GREEN)Configuring U-Boot for $(TARGET)$(END_COLOUR)"
	@cd $(BUILDDIR)/u-boot && $(MAKE) CROSS_COMPILE=$(CROSS_COMPILE) ARCH=$(ARCH) $(DEFCONFIG)
	@touch $@

$(BUILDDIR)/uboot-compile-stamp: $(BUILDDIR)/uboot-prepare-configure-stamp
	@echo "$(COLOUR_GREEN)Building U-Boot for $(TARGET)$(END_COLOUR)"
	@cd $(BUILDDIR)/u-boot && $(MAKE) -j$(NPROCS) CROSS_COMPILE=$(CROSS_COMPILE) ARCH=$(ARCH)
	@cd $(BUILDDIR)/u-boot && $(MAKE) CROSS_COMPILE=$(CROSS_COMPILE) ARCH=$(ARCH) u-boot-initial-env
ifneq ($(GADGET_YAML),)
	@python3 $(PYTHONDIR)/gadget.py $(GADGET_YAML) $(BUILDDIR)/u-boot/u-boot-initial-env
else
ifneq ($(BOOT_DEV),)
ifeq ($(TARGET),licheervnano)
	@sed -i '/^distro_bootpart=/d' $(BUILDDIR)/u-boot/u-boot-initial-env
	@echo distro_bootpart=$(shell echo $(BOOT_DEV) | cut -d ':' -f 2) >> $(BUILDDIR)/u-boot/u-boot-initial-env
else
	@sed -i '/^bootcmd=bootflow/d' $(BUILDDIR)/u-boot/u-boot-initial-env
	@echo "bootcmd=bootflow scan -lb $(BOOT_DEV)" >> $(BUILDDIR)/u-boot/u-boot-initial-env
endif
endif
ifneq ($(ROOT_DEV),)
	@sed -i '/^root=/d' $(BUILDDIR)/u-boot/u-boot-initial-env
	@echo "root=root=$(ROOT_DEV)" >> $(BUILDDIR)/u-boot/u-boot-initial-env
endif
endif
	@mkenvimage -s 0x20000 -o $(BUILDDIR)/uboot.env $(BUILDDIR)/u-boot/u-boot-initial-env
	@cp $(BUILDDIR)/uboot.env $(BUILDDIR)/u-boot/u-boot-initial-env $(DISTDIR)/
	@touch $@

uboot-prep: $(BUILDDIR)/uboot-prepare-configure-stamp

uboot: $(BUILDDIR)/uboot-compile-stamp

uboot-clean:
	@rm -rf $(BUILDDIR)/u-boot
	@rm -f $(BUILDDIR)/uboot-*-stamp


$(BUILDDIR)/opensbi-prepare-checkout-stamp:
	@echo "$(COLOUR_GREEN)Checking out OpenSBI for $(TARGET)$(END_COLOUR)"
	@git clone --depth 1 --branch $(SBI_TAG) $(SBI_SRC) $(BUILDDIR)/opensbi
	@touch $@

$(BUILDDIR)/opensbi-prepare-patch-stamp: $(BUILDDIR)/opensbi-prepare-checkout-stamp
	@echo "$(COLOUR_GREEN)Patching OpenSBI for $(TARGET)$(END_COLOUR)"
	@$(foreach file, $(wildcard $(CONFIGDIR)/common/patches/opensbi/*.patch), cd $(BUILDDIR)/opensbi && git apply --ignore-whitespace $(file) || exit 1;)
	@$(foreach file, $(wildcard $(CONFIGDIR)/$(TARGET)/patches/opensbi/*.patch), cd $(BUILDDIR)/opensbi && git apply --ignore-whitespace $(file) || exit 1;)
	@touch $@

$(BUILDDIR)/opensbi-compile-stamp: $(BUILDDIR)/opensbi-prepare-patch-stamp $(BUILDDIR)/uboot-compile-stamp
	@echo "$(COLOUR_GREEN)Building OpenSBI for $(TARGET)$(END_COLOUR)"
	@cd $(BUILDDIR)/opensbi && CROSS_COMPILE=$(CROSS_COMPILE) make -j$(NPROCS) PLATFORM=generic FW_FDT_PATH=$(BUILDDIR)/u-boot/dts/upstream/src/riscv/sophgo/$(DEV_TREE)
	@cp $(BUILDDIR)/opensbi/build/platform/generic/firmware/fw_dynamic.bin $(BUILDDIR)/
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

$(BUILDDIR)/fiptool-prepare-patch-stamp: $(BUILDDIR)/fiptool-prepare-checkout-stamp
	@echo "$(COLOUR_GREEN)Patching fiptool for $(TARGET)$(END_COLOUR)"
	@$(foreach file, $(wildcard $(CONFIGDIR)/common/patches/fiptool/*.patch), cd $(BUILDDIR)/fiptool && git apply --ignore-whitespace $(file) || exit 1;)
	@$(foreach file, $(wildcard $(CONFIGDIR)/$(TARGET)/patches/fiptool/*.patch), cd $(BUILDDIR)/fiptool && git apply --ignore-whitespace $(file) || exit 1;)
	@touch $@

$(BUILDDIR)/fiptool-compile-fip-stamp: $(BUILDDIR)/fiptool-prepare-patch-stamp $(BUILDDIR)/opensbi-compile-stamp $(BUILDDIR)/uboot-compile-stamp
	@echo "$(COLOUR_GREEN)Building fip.bin for $(TARGET)$(END_COLOUR)"
ifeq ($(TARGET),duo)
	@cd $(BUILDDIR)/fiptool && python3 ./fiptool \
	--fsbl ./data/fsbl/$(CHIP).bin \
	--rtos ./data/cvirtos.bin \
	--opensbi $(BUILDDIR)/fw_dynamic.bin \
	--uboot $(BUILDDIR)/u-boot/u-boot-dtb.bin
else
ifeq ($(TARGET),licheervnano)
	@cd $(BUILDDIR)/fiptool && python3 ./fiptool \
	--fsbl ./data/fsbl/$(CHIP).bin \
	--opensbi $(BUILDDIR)/fw_dynamic.bin \
	--uboot $(BUILDDIR)/u-boot/u-boot.bin \
	--rtos $(BUILDDIR)/fiptool/data/cvirtos.bin
else
	@cd $(BUILDDIR)/fiptool && python3 ./fiptool \
	--fsbl ./data/fsbl/$(CHIP).bin \
	--opensbi $(BUILDDIR)/fw_dynamic.bin \
	--uboot $(BUILDDIR)/u-boot/u-boot.bin \
	--rtos $(BUILDDIR)/fiptool/data/cvirtos.bin \
	--text-base $(TEXT_BASE)
endif
endif
	@cp $(BUILDDIR)/fiptool/fip.bin $(DISTDIR)/fip.bin

fip-prep: $(BUILDDIR)/fiptool-prepare-patch-stamp

fip: $(BUILDDIR)/fiptool-compile-fip-stamp

fip-clean:
	@rm -rf $(BUILDDIR)/fiptool || true
	@rm -rf $(BUILDDIR)/fiptool-*-stamp


duo:
	$(MAKE) TARGET=duo fip

duo256m:
	$(MAKE) TARGET=duo256m fip

duos:
	$(MAKE) TARGET=duos fip

licheervnano:
	$(MAKE) TARGET=licheervnano fip

prep-gadget:
	$(MAKE) TARGET=$(TARGET) GADGET_YAML=$(CONFIGDIR)/common/gadget.yaml fip
	@mkdir -p $(INSTALLDIR)/meta
	@cp $(CONFIGDIR)/common/gadget.yaml $(INSTALLDIR)/meta/
	@cp $(CONFIGDIR)/$(TARGET)/snap.yaml $(INSTALLDIR)/meta/snap.yaml
	@cp $(DISTDIR)/fip.bin $(DISTDIR)/u-boot-initial-env $(DISTDIR)/uboot.env $(INSTALLDIR)/

duo-gadget: TARGET=duo
duo-gadget: prep-gadget

duo256m-gadget: TARGET=duo256m
duo256m-gadget: prep-gadget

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
	duo256m duo256m-gadget \
	duos duos-gadget \
	fip fip-clean fip-prep \
	opensbi opensbi-clean opensbi-prep \
	uboot uboot-clean uboot-prep \
	prep-gadget
