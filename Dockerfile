# Talos system extension that ships the CRIU binary.
#
# CRIU is built on Alpine (musl, which CRIU's upstream CI covers). The binary is
# then made self-contained: its shared libraries and the musl dynamic loader are
# copied to /usr/local/lib/criu, and the ELF interpreter and RUNPATH are rewritten
# to point there. It therefore does not depend on which libraries Talos ships.

ARG ALPINE_VERSION=3.24

FROM alpine:${ALPINE_VERSION} AS build
ARG CRIU_VERSION=4.3.1

# Upstream scripts/build/Dockerfile.alpine deps, plus perl (arm/aarch64 syscall
# table generator) and patchelf.
RUN apk add --no-cache \
      bash build-base coreutils git gnutls-dev libaio-dev libbsd-dev libcap-dev \
      libnet-dev libnl3-dev linux-headers nftables-dev patchelf perl pkgconf \
      protobuf-c-dev protobuf-dev py3-protobuf python3 util-linux-dev

RUN git clone --depth 1 --branch "v${CRIU_VERSION}" \
      https://github.com/checkpoint-restore/criu /src
WORKDIR /src
RUN make -j"$(nproc)" criu

# Assemble the extension rootfs (bundle libs, patchelf); see the script.
COPY --chmod=0755 scripts/assemble-rootfs.sh /usr/local/bin/assemble-rootfs.sh
RUN assemble-rootfs.sh criu/criu /out/rootfs

COPY manifest.yaml /tmp/manifest.yaml
RUN sed "s/@CRIU_VERSION@/${CRIU_VERSION}/" /tmp/manifest.yaml > /out/manifest.yaml

# Prove the binary is self-contained: run it in an otherwise empty filesystem
# laid out exactly as Talos will see it.
FROM scratch AS verify
COPY --from=build /out/rootfs /
RUN ["/usr/local/bin/criu", "--version"]

FROM scratch
COPY --from=build /out/manifest.yaml /manifest.yaml
COPY --from=verify /usr /rootfs/usr
