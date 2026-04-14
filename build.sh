#!/bin/bash
# Build DZ Flashback 2019 using KickAssembler 5.x
# https://theweb.dk/KickAssembler/
#
# Usage:
#   ./build.sh                              # uses KickAss.jar in current dir
#   KICKASS=/path/to/KickAss.jar ./build.sh # explicit path

KICKASS="${KICKASS:-KickAss.jar}"
java -jar "$KICKASS" Darkzone_V7.asm
