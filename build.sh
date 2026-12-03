#!/bin/bash
# Build the pdx203 kernel + device tarball with the UBports generic adaptation tools.
set -xe
[ -d build ] || git clone -b main https://gitlab.com/ubports/porting/community-ports/halium-generic-adaptation-build-tools.git build
./build/build.sh "$@"
