# Bootloader for the Milk-V Duo Series

This repo contains scripts for building the bootloader binaries for Milk-V Duo series SBCs. This means:

1. Fetching the vendor sources for [OpenSBI](https://github.com/sophgo/opensbi/tree/sg200x-dev), [U-Boot](https://github.com/sophgo/u-boot-2021.10/), and the [First-Stage Bootloader (FSBL)](https://github.com/sophgo/fsbl)
2. Applying necessary patches, including:
   - Fixes for building the entire FSBL with a modern GCC toolchain
   - U-Boot environment save/load from @Fishwaldo
   - U-Boot distroboot enablement, originally from @Fishwaldo and updated by Armbian
3. Building all 3 into a `fip.bin` and accompanying `uboot.env`

## History and Branches

This is repo is a fork from [`sophgo-sg200x-debian`](https://github.com/fishwaldo/sophgo-sg200x-debian), but makes drastic deletions to remove the legacy kernel and debian packaging steps.

Some of the original repo is preserved here in the following branches:

- `master` is @Fishwaldo's master branch as-is
- `legacy-duo` applies only changes to bring `master` working with the up to date vendor sources, add the Duo 64M as a bootloader target, and enable building outside of Docker with a modern GCC toolchain
- `bootloader`,`main` rips out all of the Linux and Debian code, tweaks the file output directories, and adds Ubuntu Gadget Snap support.

### LicheeRV Nano

The original repo by @Fishwaldo supported the LicheeRV Nano SBC. All of that original code is left in place, and the FSBL patch from @Fishwaldo has been rebased to the latest vendor source, but it is otherwise broken: the device tree is out-of-date for the vendor sources. But the RV Nano has upstream U-Boot support; you can just use that entirely. Maybe I should do that for the Milk-Vs...

https://docs.u-boot-project.org/en/v2026.07/board/sophgo/licheerv_nano.html

## Usage

Patched to work with "modern" toolchains but only specifically tested (so far) on Ubuntu 22.04 (GCC 11) and Debian 13 (trixie) (GCC 14).

You need:

- `gcc-riscv64-linux-gnu`
- `git`
- `build-essentials`
- `u-boot-tools`
- `python3`
- `bison`
- `flex`

For Ubuntu Gadget Snap support, you also need:

- `yq`

There are a handful of options:

```shell
BOARD=duos|duo256|duo # | licheervnano is untested; required
OVERDRIVE=y|n # default y, 1050MHz vs 850MHz
STORAGE_TYPE=sd|emmc # default sd, only valid for duos
GADGET_YAML=/path/to/gadget.yaml # WIP, use gadget snap partition layout for u-boot env
CROSS_COMPILE=/path/to/riscv64-linux-gnu- # default is riscv64-linux-gnu-
                                          # assumes the standard GCC riscv64 toolchain is in PATH. Set your own prefix as necessary.

BUILDDIR=/path/to/build # default is /builder/build in Docker, and $PWD/build otherwise. 
                        # BUILDDIR is where sources are downloaded and intermediate binaries are kept
DISTDIR=/path/to/dist # default is /dist/$BOARD in Docker and $PWD/dist/$BOARD/ otherwise.
                      # DISTDIR is where the final product files are placed: fip.bin, uboot.env, u-boot-initial-env
# You can override which git branch/commit to check out for each vendor source repo with:
UBOOT_REF
SBI_REF
FSBL_REF
```

and a handful of targets:

```shell
make BOARD=... [OPTIONS...] fsbl
make BOARD=... distclean      # remove everything for BOARD, including built binaries
make BOARD=... clean          # remove everything for BOARD except built binaries
make BOARD=... fsbl           # builds everything into a fip.bin
make BOARD=... uboot          # build only u-boot for BOARD
make BOARD=... opensbi        # build only OpenSBI for BOARD
make BOARD=... fsbl-clean     # remove fsbl sources+artifacts
make BOARD=... opensbi-clean  # remove opensbi sources+artifacts
make BOARD=... uboot-clean    # remove u-boot sources+artifacts
```

### Docker

While the sources have been patched to work on modern toolchains, you may still want to use Docker. A Trixie-based image with all the prerequisites preinstalled is provided. You can use the cloud image `queenkjuul/milkv-bootloader-builder` or you can build a `builder` image locally with `./build_docker.sh`:

```shell
docker --rm -v $PWD:/builder queenkjuul/milkv-bootloader-builder make BOARD=duo fsbl
# or
./build_docker.sh
docker --rm -v $PWD:/builder builder make BOARD=duo256 fsbl
```

## A Word on Partitions

The bootloader wants to know the intended partition layout at build time. The patches here enable U-Boot distroboot, which does not have any strict partition layout requirements: it will search for a partition marked as bootable, and load the boot menu from there. Thus it is not actually strictly necessary for this information to be present at build time. If no partition is marked as bootable, though, the boot will fail. You can instead provide a `distro_bootpart` environment variable to set a fixed boot partition number when no bootable partition is present. Add the value to `u-boot-initial-env` after a build and rebuild the environment:

```shell
cd dist/BOARD
echo "distro_bootpart=2" >> u-boot-initial-env
mkenvimage -s 0x20000 -o uboot.env u-boot-initial-env
```

You can edit the `partition.xml` file for each board before building to define an alternate partition layout. Alternatively, you can provide an Ubuntu `gadget.yaml` (using the `GADGET_YAML` make var) which defines a partition layout. During the build, `partition.xml`/`gadget.yaml` will be used to define the default kernel `root=` argument but not the `distro_bootpart` variable.
