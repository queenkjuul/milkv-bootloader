#!/usr/bin/python3
import logging
import re


class GadgetParser:
    @staticmethod
    def parse_size(size):
        units = {"B": 1, "K": 2 ** 10, "M": 2 **
                 20, "G": 2 ** 30, "T": 2 ** 40}
        size = size.upper()
        logging.debug("parsing size %s" % size)
        if not re.match(r" ", size):
            size = re.sub(r"([BKMGT])", r" \1", size)
            try:
                number, unit = [string.strip() for string in size.split()]
            except ValueError:
                number = size
                unit = "B"

        ret = int(float(number) * units[unit])

        return ret

    def parse(self):
        try:
            volumes = _load_gadget_volumes(self.gadget)
        except Exception:
            logging.error(self.gadget + " is not a valid file")
        
        if not volumes:
            raise ValueError(self.gadget + " no volumes defined")
        
        volume = next(iter(volumes.values()))
        schema = volume.get("schema", "")
        if schema == "emmc":
            self.storage = "emmc"

        parts = []
        have_root = False
        for struct in volume.get("structure", []):
            p = dict()
            size = struct["size"]
            byte_size = GadgetParser.parse_size(size)
            p["part_size"] = int(byte_size)
            
            p["file_size"] = 0
            p["file_name"] = ""
            p["mountpoint"] = None
            p["type"] = struct.get("type") or None
            p["options"] = None
            
            role = struct["role"]
            if role == "system-data":
                p["label"] = "ROOTFS"
                have_root = True
            else: 
                p["label"] = struct.get("filesystem-label") or struct.get("name") or ""
            
            parts.append(p)
        
        # ubuntu-image allows for implicit root partitions,
        # where no system-data partition is defined in gadget.yaml,
        # and instead, one is created automatically.
        # we only actually care about the root partition's number,
        # so dummy data to hand to the FSBL builder will suffice.
        # (ubuntu-image always puts the root after the last-defined,
        # as far as I can tell)
        if not have_root:
            parts.append(dict(
                label="ROOTFS",
                root_fs=True,
                part_size=0,
                file_size=0,
                file_name="",
                mountpoint=None,
                type="",
                options=None
            ))
                    
        if self.storage == "emmc":
            self.__calEmmcOffset(parts)
        elif self.storage == "spinor":
            self.__calNorOffset(parts)
        elif self.storage == "spinand":
            self.__calNandOffset(parts)
        elif self.storage == "sd":
            self.__calNandOffset(parts)
        elif self.storage == "none":
            self.__calNandOffset(parts)

        else:
            logging.error("Unknown storage type")
            raise ValueError(self.storage)
        
        for p in parts:
            self.parts[p["label"]] = p
        return parts

    def __calEmmcOffset(self, parts):
        # EMMC will program gpt in the beggining of the emmc, start from 8192
        start = 0
        for p in parts:
            p["offset"] = start
            start += p["part_size"]

    def __calNandOffset(self, parts):
        start = 0
        for p in parts:
            p["offset"] = start
            start += p["part_size"]

    def __calNorOffset(self, parts):
        start = 0
        for p in parts:
            p["offset"] = start
            start += p["part_size"]
            
        
    def getStorage(self):
        return self.storage
        
    def __init__(self, xml):
        self.gadget = xml
        self.storage = "sd"
        self.parts = dict()


def _load_gadget_volumes(path):
    """Parse the subset of YAML used by ubuntu-image gadget.yaml.

    I tried. I really tried. I did not want to use a vibe coded solution here.
    But Ubuntu ships yq as a snap (which I was using to convert YAML>XML) and 
    the snap can't run in the ubuntu-image container.
    
    No problem. Install python3-yaml. It's there on every platform I support for building.
    Nope. Installing it on the host doesn't make it present in the container,
    and idk how to override that.
    
    I just want to move on. So, here is clanker code to parse just the
    microscopic subset of YAML that corresponds to the six-field subset of
    the Ubuntu Gadget spec that we actually care about.
    """
    with open(path) as f:
        raw_lines = f.readlines()

    lines = []
    for raw in raw_lines:
        stripped = raw.strip()
        if not stripped or stripped.startswith('#'):
            continue
        indent = len(raw) - len(raw.lstrip())
        lines.append((indent, stripped))

    def unquote(s):
        s = s.strip()
        if len(s) >= 2 and s[0] == s[-1] and s[0] in ('"', "'"):
            return s[1:-1]
        return s

    # Locate the top-level "volumes:" key.
    i = 0
    while i < len(lines) and lines[i][1] != 'volumes:':
        i += 1
    if i >= len(lines):
        return {}
    i += 1
    if i >= len(lines):
        return {}

    volumes = {}
    vol_indent = lines[i][0]

    while i < len(lines) and lines[i][0] == vol_indent:
        header = lines[i][1]
        if not header.endswith(':'):
            raise ValueError(f"expected volume name, got {header!r}")
        vol_name = unquote(header[:-1])
        volume = {"structure": []}
        i += 1

        while i < len(lines) and lines[i][0] > vol_indent:
            field_indent = lines[i][0]
            field_line = lines[i][1]

            if field_line == 'structure:':
                i += 1
                if (i < len(lines)
                        and lines[i][0] > field_indent
                        and lines[i][1].startswith('- ')):
                    item_indent = lines[i][0]
                    while (i < len(lines)
                           and lines[i][0] == item_indent
                           and lines[i][1].startswith('- ')):
                        after_dash = lines[i][1][2:].strip()
                        struct = {}
                        if after_dash:
                            k, _, v = after_dash.partition(':')
                            struct[k.strip()] = unquote(v)
                        i += 1
                        while i < len(lines) and lines[i][0] > item_indent:
                            k, _, v = lines[i][1].partition(':')
                            struct[k.strip()] = unquote(v)
                            i += 1
                        volume["structure"].append(struct)
            else:
                k, _, v = field_line.partition(':')
                volume[k.strip()] = unquote(v)
                i += 1

        volumes[vol_name] = volume

    return volumes
