FROM debian:trixie
RUN apt update -y && apt install -y \
  gcc-riscv64-linux-gnu git build-essential \
  python3 python3-yaml \
  bison flex u-boot-tools
WORKDIR /builder

CMD /bin/bash
