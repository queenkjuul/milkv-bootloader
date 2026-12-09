#!/usr/bin/env python3
import argparse
import os

from GadgetParser import GadgetParser


def parse_args():
    parser = argparse.ArgumentParser(
        description="Locate the root partition in a gadget.yaml and set it as the distro_bootpart in a u-boot env file"
    )
    parser.add_argument("gadget", help="path to gadget.yaml")
    parser.add_argument(
        "output", help="if directory, writes output/distro_bootpart;if file, replaces or adds distro_bootpart", nargs="?", default=None)
    args = parser.parse_args()
    return args


def main():
    args = parse_args()
    parser = GadgetParser(args.gadget)
    parts = parser.parse()
    for i, p in enumerate(parts):
        if p["label"] == "ROOTFS":
            mmc_dev = 0 if parser.getStorage() == "sd" else 1
            boot_dev = "mmc%d:%d" % (mmc_dev, (i+1))
            root_dev = "/dev/mmcblk%dp%d" % (mmc_dev, (i+1))
            boot_cmd = "bootflow scan -lb "+boot_dev
            if not args.output:
                print(i+1)
                return
            elif os.path.isdir(args.output):
                with open(os.path.join(args.output, "parts.mk"), "w") as out:
                    out.write("BOOT_DEV := "+boot_dev+"\n")
                    out.write("ROOT_DEV := "+root_dev+"\n")
            elif os.path.isfile(args.output):
                try:
                    with open(args.output) as env:
                        data = env.readlines()
                except FileNotFoundError:
                    data = []

                found = False
                for n, line in enumerate(data):
                    if line.startswith("bootcmd"):
                        # keep the original line's trailing newline
                        nl = "\n" if line.endswith("\n") else ""
                        trimmed = line.replace("\n", "")
                        data[n] = trimmed + " " + boot_dev + nl
                        found = True
                        break
                if not found:
                    if data and not data[-1].endswith("\n"):
                        data[-1] += "\n"
                    data.append(boot_cmd + "\n")

                data.append("root=root="+root_dev+"\n")

                with open(args.output, "w") as env:
                    env.writelines(data)
                return


if __name__ == "__main__":
    main()
