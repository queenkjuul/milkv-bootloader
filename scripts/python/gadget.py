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
            statement = "distro_bootpart=%d" % (i+1)
            if not args.output:
                print(statement)
                return
            elif os.path.isdir(args.output):
                with open(os.path.join(args.output, "distro_bootpart"), "w") as out:
                    out.write(statement)
            elif os.path.isfile(args.output):
                try:
                    with open(args.output) as env:
                        data = env.readlines()
                except FileNotFoundError:
                    data = []

                found = False
                for n, line in enumerate(data):
                    if line.startswith("distro_bootpart"):
                        # keep the original line's trailing newline
                        nl = "\n" if line.endswith("\n") else ""
                        data[n] = statement + nl
                        found = True
                        break
                if not found:
                    if data and not data[-1].endswith("\n"):
                        data[-1] += "\n"
                    data.append(statement + "\n")

                with open(args.output, "w") as env:
                    env.writelines(data)
                return


if __name__ == "__main__":
    main()
