# Bootloaders for the Milk-V Duo series (RISC-V)

This repo exists to be a one-stop-shop for building bootloader binaries targeting the Milk-V Duo series of SBCs (64M/256M/S). It originated as a fork of [sophgo-sg200x-debian by @Fishwaldo](https://github.com/fishwaldo/sophgo-sg200x-debian) but in the default and main branches, everything except the bootloader code has been stripped out completely. Additionally, the `licheervnano` is no longer directly supported, ~~as I have no hardware to test, though in theory the build target should still work.~~ turns out, I do have a licheeRV nano laying around, so I'll get around to testing that eventually.

This branch pulls only the mainline upstream sources for OpenSBI and U-Boot when building for Duo or Duo 256M. For Duo S, the pending patches from the U-Boot mailing list (as of December 2026) are applied to enable Duo S support.

Rather than build the FSBL from source, we simply use the pre-built FSBL from the vendor `fiptool` repo instead, as this is the method officially recommended in the U-Boot docs.

## Branches and History

- `master` is @Fishwaldo's master branch as-is
- `legacy-duo` applies only changes to bring `master` working with the up to date vendor sources, add the Duo 64M as a bootloader target, and enable building outside of Docker with a modern GCC toolchain
- `bootloader`,`main` rips out all of the Linux and Debian code, tweaks the file output directories, and adds Ubuntu Gadget Snap support.

### LicheeRV Nano

The original repo by @Fishwaldo supported the LicheeRV Nano SBC, building the FSBL from source. This repo uses all mainline sources, but the mainline LicheeRV Nano U-Boot configuration is mostly carried over from the older vendor sources, and so differs from the Duo 256M (which is also a Sophgo SG2002). To ease compatibility with mainstream distros (like my [`alpine-sophgo` project](https://github.com/queenkjuul/alpine-sophgo)) the U-Boot memory map for the LicheeRV Nano has been modifed to match the Duo 256M, but the actual boot scripts and `bootcmd` are unaltered; [see the section on partitioning](#a-word-on-partitions) for details.

https://docs.u-boot-project.org/en/v2026.07/board/sophgo/licheerv_nano.html

## Deviations from Mainline Sources

This repo applies a number of patches to U-Boot. This summary is incomplete, and you should investigate the patches yourself at [`configs/common/patches/u-boot`](./configs/common/patches/u-boot/). The Milk-V Duo S patches are taken from the U-Boot mailing list. Of the changes newly introduced by this repo, the most notable is the [already mentioned change](#licheerv-nano) to the LicheeRV Nano memory map. Additionally, U-Boot is configured to load its environment from the first SD partition (`mmc0:1`), and FDT Overlay support is enabled.

## Usage

Patched to work with "modern" toolchains but only specifically tested (so far) on:

- Ubuntu 22.04 (GCC 11)
- Ubuntu 24.04 (GCC 13)
- Debian 13 (trixie) (GCC 14)
- Ubuntu 26.10 (GCC 15)
- Alpine 3.25* (GCC 15)

*See [the notes on Alpine](#alpine-linux)

You need these Debian prerequisites (or your distro's equivalents):

- `gcc-riscv64-linux-gnu`
- `git`
- `build-essentials`
- `u-boot-tools`
- `python3`
- `bison`
- `flex`
- `libssl-dev`
- `libgnutls28-dev`

There are a handful of options:

```shell
TARGET=duos|duo256m|duo  # | licheervnano is untested; required
BOOT_DEV=mmcX:Y         # optional; overwritten by gadget.yaml if present
ROOT_DEV=/dev/mmcblkXpY # optional; overwritten by gadget.yaml if present
GADGET_YAML=/path/to/gadget.yaml  # optional:
                                  # determines BOOT_DEV and ROOT_DEV
                                  # from the Ubuntu Gadget Snap spec
                                  
CROSS_COMPILE=riscv64-compiler-prefix- # default is riscv64-linux-gnu-

BUILDDIR=/path/to/build # default is $PWD/build 
                        # BUILDDIR is where sources are downloaded 
                        # and intermediate binaries are kept
DISTDIR=/path/to/dist   # default is $PWD/dist/$TARGET
                        # DISTDIR is where the final product files are placed: 
                        # fip.bin, uboot.env, u-boot-initial-env

# You can override the git fetch step with:
UBOOT_SRC # git url; default github.com/u-boot/u-boot.git
UBOOT_TAG # git tag or branch, optional;
          # Only the provided tag/branch will be cloned
SBI_SRC   
SBI_TAG
```

And a dozen or so targets...

```shell
# build the fsbl for a given board
make [OPTIONS...] duo
make [OPTIONS...] duo256m
make [OPTIONS...] duos
make [OPTIONS...] duos-emmc
make [OPTIONS...] licheervnano
# build the Ubuntu Gadget Snap for a given board
make duo-gadget               
make duo256m-gadget
make duos-gadget
# remove files
make distclean                # remove everything, including built binaries
make clean                    # remove everything except built binaries

# build things individually
make TARGET=... [OPTIONS...] fip
make TARGET=... fip            # builds everything into a fip.bin
make TARGET=... uboot          # build only u-boot for TARGET
make TARGET=... opensbi        # build only OpenSBI for TARGET
# remove things individually
make TARGET=... fip-clean      # remove fiptool sources
make TARGET=... opensbi-clean  # remove opensbi sources+artifacts
make TARGET=... uboot-clean    # remove u-boot sources+artifacts
```

Output is copied to `./dist/$TARGET` unless `DISTDIR` is set otherwise. Gadget targets build the gadget snap directly into `./install` as expected by `ubuntu-image`.

### Docker

While the sources have been patched to work on modern toolchains, you may still want to use Docker. A Trixie-based image with all the prerequisites preinstalled is provided. You can use the cloud image `queenkjuul/milkv-bootloader-builder` or you can build a `builder` image locally with `./build_docker.sh`:

```shell
docker --rm -v $PWD:/builder queenkjuul/milkv-bootloader-builder make TARGET=duo fip
# or
./build_docker.sh
docker --rm -v $PWD:/builder builder make TARGET=duo256m fip
```

### Alpine Linux

Alpine does not ship a compiler that is compatible by default. Instead, you must build a cross-toolchain from source. You need to set up `abuild`, then clone the `gitlab.alpinelinux.org/alpine/aports` repo, then run `aports/scripts/bootstrap.sh riscv64`. Note that this process needs at least 64GB of virtual memory (RAM+Swap), does not work in docker, and can take several hours.

## Ubuntu "Gadget Snap" Support

This repo can be used to build an Ubuntu Gadget Snap used for building "Classic" Ubuntu images. It is similar in spirit to Canonical's [`snap-pi` repo](https://git.launchpad.net/snap-pi/tree/?h=classic) but the mechanisms are a bit different. In practice, though, it can be used in much the same way as part of an `ubuntu-image` image definition. Specify this repo as the gadget source in your image definition YAML, and then specify the target for your board:

```yaml
gadget:
  url: "https://github.com/queenkjuul/milkv-bootloader"
  type: "git"
  target: "duo256m-gadget"
```

`ubuntu-image` provides a very simple way of building custom Ubuntu images on Ubuntu hosts. See [the `ubuntu-image` docs](https://canonical-subiquity.readthedocs-hosted.com/en/latest/howto/ubuntu-image-classic-examples.html) for more information, or check out the example image definitions in the [`milkv-duo-ubuntu` repo](https://github.com/queenkjuul/milkv-bootloader/tree/main/ubuntu-duos.yaml) or the the [`discodeck` project](https://github.com/queenkjuul/discodeck/tree/main/packaging/milkv). Do note that this repo is not designed for and is not tested with building Ubuntu Core (Snap-based) images, only Classic (.deb-based) images.

The full [`ubuntu-image` image definition spec can be found here](https://git.launchpad.net/ubuntu-image/tree/internal/imagedefinition/README.rst).

`configs/common/gadget.yaml` defines the partition layout used for images built using this gadget Snap. It defines two partitions, one for the bootloader and one for the root filesystem:

- 128MB FAT `/dev/mmcblk0p1 -> /boot/firmware`
- 2GB ext4 `/dev/mmcblk0p2 -> /`

If modifying `gadget.yaml`, ensure you keep the filesystem roles and labels consistent with your image definition's `fstab`.

## A Word on Partitions

The vendor FSBL build stage would read a file called `partitions.xml` that defined a storage medium layout, with one `ROOTFS` partition and an optional `BOOTFS` partition (but required in practice for SD card images). It would then use these values to pre-populate the U-Boot environment with a `root=/dev/$ROOTFS` variable used on the kernel command line and then would look to `$ROOTFS` to load the kernel itself.

Upstream U-Boot uses "distroboot" by default, which scans the partition table for a partition marked as "bootable," and then looks for an `extlinux.conf` file on that partition, which contains the configuration for a boot menu. It then also assumes that `extlinux.conf` contains the kernel command line including the `root=` argument.

Since kernels built for the vendor bootloader expect to receive a `root=` argument from U-Boot (like the kernel packages in [`milkv-duo-ubuntu`](https://github.com/queenkjuul/milkv-duo-ubuntu)), the `ROOT_DEV` argument can be provided. For example,

```shell
ROOT_DEV=/dev/mmcblk0p2
```

would be the equivalent of the vendor default.

Similarly, a `BOOT_DEV` variable can be provided which specifies the device which "distroboot" should search for `extlinux.conf` on. `ubuntu-image` cannot mark a partition as bootable during its build process, so we can instead specify one in the U-Boot environment. This uses a U-Boot device identifier, for example:

```text
mmc0:2
```

would be the equivalent of the vendor default.

A minor note: the mechanisms for passing `BOOT_DEV` vary slightly between the Duo series and the LicheeRV Nano. Duos use the `bootflow scan -lb $BOOT_DEV` format (where `$BOOT_DEV` is optional) while LicheeRV Nano reads the `$distro_bootpart=X` value where X is the partition number. If you define `BOOT_DEV`, the build scripts here will adapt it to the LicheeRV format as necessary. In other words, always define `BOOT_DEV` as a full U-Boot device ID like `mmc1:3`.

These same variables should provide a mechanism for building your own eMMC image for Duo S, but this is untested. If you are running an Ubuntu Gadget Snap build, `BOOT_DEV` and `ROOT_DEV` are automatically populated based on the values in `gadget.yaml`.

## U-Boot Environment

To update the U-Boot environment, edit `/boot/firmware/u-boot-initial-env` as necessary, then run:

```shell
mkenvimage -s 0x20000 -o /boot/firmware/uboot.env /boot/firmware/u-boot-initial-env
```

Or you can do this on the build system before building your disk image using the dist/u-boot-initial-env file instead.
