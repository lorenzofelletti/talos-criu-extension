#!/bin/sh
# Assemble the extension rootfs from a built CRIU binary.
#
# Copies the binary and every shared library it needs, plus the musl loader,
# into <out>/usr/local/{bin,lib/criu}. Then rewrites the ELF interpreter and
# RUNPATH so everything loads only from /usr/local/lib/criu.
#
# Usage: assemble-rootfs.sh <criu-binary> <rootfs-dir>
set -eu

src="$1"
rootfs="$2"
libdir=/usr/local/lib/criu

bin="$rootfs/usr/local/bin"
lib="$rootfs$libdir"
mkdir -p "$bin" "$lib"

install -m 0755 "$src" "$bin/criu"

loader="$(ls /lib/ld-musl-*.so.1)"
cp -L "$loader" "$lib/"

# musl's libc and loader are the same file; ldd lists it as the loader path.
ldd "$src" | awk '/=>/ {print $3}' | while read -r so; do
  [ "$(readlink -f "$so")" = "$(readlink -f "$loader")" ] && continue
  cp -L "$so" "$lib/"
done

for so in "$lib"/*.so*; do
  case "$so" in */ld-musl-*) continue ;; esac
  patchelf --set-rpath "$libdir" "$so"
done

patchelf --set-interpreter "$libdir/$(basename "$loader")" \
         --set-rpath "$libdir" "$bin/criu"
