#!/bin/sh
docker run --privileged -it --rm -v ./configs/:/configs -v ./image:/output -v ./scripts:/builder builder make BUILDDIR=/build BOARD=duos image
