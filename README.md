# Bootloaders for the Milk-V Duo series

This repo exists to be a one-stop-shop for building bootloader binaries targeting the Milk-V Duo series of SBCs (64M/256M/S). It originated as a fork of [sophgo-sg200x-debian by @Fishwaldo](https://github.com/fishwaldo/sophgo-sg200x-debian) but in the default and main branches, everything except the bootloader code has been stripped out completely. Additionally, the `licheervnano` is no longer directly supported, as I have no hardware to test, though in theory the build target should still work.

This branch pulls only the mainline upstream sources for OpenSBI and U-Boot when building for Duo or Duo 256M. For Duo S, the pending patches from the U-Boot mailing list (as of December 2026) are applied to enable Duo S support.

As for the vendor-supplied FSBL, a selection of patches originating from Armbian (@lukaszsobala), @Fishwaldo, and myself are applied that allow the FSBL to build with a modern GCC toolchain (tested on Ubuntu 22.04 and Debian 13 (trixie)).

## Branches and History

- `master` is @Fishwaldo's master branch as-is
- `legacy-duo` applies only changes to bring `master` working with the up to date vendor sources, add the Duo 64M as a bootloader target, and enable building outside of Docker with a modern GCC toolchain
- `bootloader`,`main` rips out all of the Linux and Debian code, tweaks the file output directories, and adds Ubuntu Gadget Snap support.

### LicheeRV Nano

The original repo by @Fishwaldo supported the LicheeRV Nano SBC. All of that original code is left in place, and the FSBL patch from @Fishwaldo has been rebased to the latest vendor source, but it is otherwise broken: the device tree is out-of-date for the vendor sources. But the RV Nano has upstream U-Boot support; you can just use that entirely. Maybe I should do that for the Milk-Vs...

https://docs.u-boot-project.org/en/v2026.07/board/sophgo/licheerv_nano.html

## Usage

Patched to work with "modern" toolchains but only specifically tested (so far) on Ubuntu 22.04 (GCC 11) and Debian 13 (trixie) (GCC 14).

You need these Debian prerequisites (or your distro's equivalents):

- `gcc-riscv64-linux-gnu`
- `git`
- `build-essentials`
- `u-boot-tools`
- `python3`
- `bison`
- `flex`

There are a handful of options:

```shell
TARGET=duos|duo256|duo  # | licheervnano is untested; required
OVERDRIVE=y|n           # default y, 1050MHz vs 850MHz
STORAGE_TYPE=sd|emmc    # default sd, only valid for duos

GADGET_YAML=/path/to/gadget.yaml  # optional:
                                  # Use gadget snap partition layout for u-boot env.

DISTRO_BOOTPART=p # number, optional; 
                  # if omitted, it stays undefined, and you should 
                  # mark a partition as bootable yourself
                  # UNLESS using gadget.yaml, in which case
                  # it gets set to the root partition from gadget.yaml

CROSS_COMPILE=riscv64-compiler-prefix- # default is riscv64-linux-gnu-

BUILDDIR=/path/to/build # default is $PWD/build 
                        # BUILDDIR is where sources are downloaded 
                        # and intermediate binaries are kept
DISTDIR=/path/to/dist   # default is $PWD/dist/$TARGET
                        # DISTDIR is where the final product files are placed: 
                        # fip.bin, uboot.env, u-boot-initial-env

# You can override the get fetch step with:
UBOOT_SRC # git url; default github.com/u-boot/u-boot.git
UBOOT_TAG # git tag or branch, optional;
          # Only the provided tag/branch will be cloned
UBOOT_REF # git ref (branch/commit/tag), optional;
          # checked out after clone
SBI_SRC   # default github.com/opensbi/opensbi.git
SBI_TAG
SBI_REF
FSBL_SRC  # github.com/sophgo/fsbl.git
FSBL_TAG
FSBL_REF
```

If you prefer to use Docker, you still can:

```shell
# build the fsbl for a given board
make [OPTIONS...] duo
make [OPTIONS...] duo256
make [OPTIONS...] duos
make [OPTIONS...] duos-emmc
# build the Ubuntu Gadget Snap for a given board
make duo-gadget               
make duo256-gadget
make duos-gadget
# remove files
make distclean                # remove everything, including built binaries
make clean                    # remove everything except built binaries

# build things individually
make TARGET=... [OPTIONS...] fsbl
make TARGET=... fsbl           # builds everything into a fip.bin
make TARGET=... uboot          # build only u-boot for TARGET
make TARGET=... opensbi        # build only OpenSBI for TARGET
# remove things individually
make TARGET=... fsbl-clean     # remove fsbl sources+artifacts
make TARGET=... opensbi-clean  # remove opensbi sources+artifacts
make TARGET=... uboot-clean    # remove u-boot sources+artifacts
```

Output is copied to `./dist/$TARGET` unless `DISTDIR` is set otherwise. Gadget targets build the gadget snap directly into `./install` as expected by `ubuntu-image`.

### Docker

While the sources have been patched to work on modern toolchains, you may still want to use Docker. A Trixie-based image with all the prerequisites preinstalled is provided. You can use the cloud image `queenkjuul/milkv-bootloader-builder` or you can build a `builder` image locally with `./build_docker.sh`:

```shell
docker --rm -v $PWD:/builder queenkjuul/milkv-bootloader-builder make TARGET=duo fsbl
# or
./build_docker.sh
docker --rm -v $PWD:/builder builder make TARGET=duo256 fsbl
```

## A Word on Partitions

The bootloader wants to know the intended partition layout at build time. The patches here enable U-Boot distroboot, which does not have any strict partition layout requirements: it will search for a partition marked as bootable, and load the boot menu from there. Thus it is not actually strictly necessary for this information to be present at build time. If no partition is marked as bootable, though, the boot will fail. You can instead provide a `DISTRO_BOOTPART` make variable to set a fixed boot partition number when no bootable partition is present.

You can edit the `partition.xml` file for each board before building to define an alternate partition layout. Alternatively, you can provide an Ubuntu `gadget.yaml` (using the `GADGET_YAML` make var) which defines a partition layout. During the build, `partition.xml`/`gadget.yaml` will be used to define the default kernel `root=` argument but not the `distro_bootpart` variable.

## U-Boot Environment

To update the U-Boot environment, edit `/boot/firmware/u-boot-initial-env` as necessary, then run:

```shell
mkenvimage -s 0x20000 -o /boot/firmware/uboot.env /boot/firmware/u-boot-initial-env
```

Or you can do this on the build system before building your disk image using the dist/u-boot-initial-env file instead.
