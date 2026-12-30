#!/bin/sh
# Build a bootable x86_64 No Problem OS ISO inside Alpine Linux.
set -eu
K=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
V=$(cut -d. -f1,2 /etc/alpine-release)
R="https://dl-cdn.alpinelinux.org/alpine/v$V"

apk add --no-cache alpine-sdk alpine-conf syslinux xorriso squashfs-tools grub grub-efi mtools dosfstools fakeroot git
abuild-keygen -i -a -n

# Alpine's mkimage profiles are maintained in aports.
git clone --depth=1 --branch "$V-stable" https://gitlab.alpinelinux.org/alpine/aports.git /tmp/aports
install -m755 "$K/mkimg.noproblem.sh" "$K/genapkovl-noproblem.sh" /tmp/aports/scripts/
cd /tmp/aports/scripts
NP_DIR="$K" sh mkimage.sh --tag "$V" --arch x86_64 --profile noproblem \
  --outdir "$K/out" --repository "$R/main" --repository "$R/community"

set -- "$K"/out/*.iso
[ -f "$1" ] || { echo "ERROR: mkimage completed without producing an ISO" >&2; exit 1; }
echo "Built ISO: $1"
