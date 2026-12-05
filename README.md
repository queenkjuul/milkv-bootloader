# Bootloaders for the Milk-V Duo series

This repo exists to be a one-stop-shop for building bootloader binaries targeting the Milk-V Duo series of SBCs (64M/256M/S). It originated as a fork of [sophgo-sg200x-debian by @Fishwaldo](https://github.com/fishwaldo/sophgo-sg200x-debian) but in the default and main branches, everything except the bootloader code has been stripped out completely. Additionally, the `licheervnano` is no longer directly supported, as I have no hardware to test, though in theory the build target should still work.

A selection of patches originating from Armbian, @Fishwaldo, and myself provide several advantages over the vendor-provided builds:

- Compatibility with the standard GCC compiler toolchain
- U-Boot distroboot mode (auto-boots a bootable-flagged partition with a user-friendly menu)
- Default (and configurable) CPU0 overclock (1050MHz default, 850MHz selectable)
- Compatibility with mainline Linux device-tree filenames

## Building the Bootloader

It is now possible to build the bootloaders natively on Ubuntu 22.04 without using Docker. Install the `gcc-riscv64-linux-gnu` package, and ensure that you have the rest of the prerequisites listed in [the Dockerfile,](./scripts/Dockerfile) though most will be installed by default on an Ubuntu system.

To build a bootloader using a native cross-compiler, run:

```shell
make BOARD=duos fsbl
```

If you prefer to use Docker, you still can:

```
podman run --privileged -it --rm -v ./configs/:/configs -v ./image:/output -v ./scripts:/builder ghcr.io/fishwaldo/sophgo-sg200x-debian:master make BOARD=licheervnano BUILDDIR=/build image
```

Replace the licheervnano with the board you want to build for:
- duo256
- duos
- licheervnano

If you want to create a image for the DuoS with EMMC, you can add "STORAGE_TYPE=emmc" to the make command:
```
podman run --privileged -it --rm -v ./configs/:/configs -v ./image:/output -v ./scripts:/builder ghcr.io/fishwaldo/sophgo-sg200x-debian:master make BOARD=duos STORAGE_TYPE=emmc BUILDDIR=/build image
```
