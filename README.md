# Talos system extension: CRIU

Ships `/usr/local/bin/criu` onto Talos nodes so runc can checkpoint containers
(kubelet `ContainerCheckpoint`).

## How it is built

- CRIU is built from source on Alpine (musl). Alpine >= 3.24 is required, since
  3.22's headers lack `STATX_ATTR_MOUNT_ROOT`, which CRIU 4.3 needs.
- Talos manifests have no field for runtime library dependencies (`depends:`
  only exists for extension *services*). The binary is therefore made
  self-contained: every shared library plus the musl loader is copied to
  `/usr/local/lib/criu`, and `patchelf` points the ELF interpreter and RUNPATH
  there. It never touches the host's `/usr/lib`, so Talos library changes
  cannot break it.
- A `FROM scratch` verify stage runs `criu --version` in an empty filesystem.
  If any library were missing, the build would fail.

Resulting layout:

```
/manifest.yaml
/rootfs/usr/local/bin/criu
/rootfs/usr/local/lib/criu/{ld-musl-x86_64.so.1, lib*.so.*}
```

## Build and push

```sh
make build                                   # local amd64 image
make push REGISTRY=<registry> PLATFORM=linux/amd64,linux/arm64
```

CI (`.github/workflows/build.yaml`) builds linux/amd64 on every push and PR.
Pushing a tag `v<criu-version>` (e.g. `v4.3.1`) runs a separate `publish` job,
the only one with `packages: write`, which pushes
`ghcr.io/<owner>/talos-criu-extension:<criu-version>`. arm64 is not built in
CI yet, but `make build PLATFORM=linux/arm64` works locally.

Equivalent raw command:

```sh
REGISTRY=<registry reachable from where you run imager>
docker buildx build --platform linux/amd64 \
  --build-arg CRIU_VERSION=4.3.1 \
  -t $REGISTRY/talos-criu-extension:4.3.1 --push .
```

For arm64 nodes, add `--platform linux/arm64`. The loader glob handles
`ld-musl-aarch64`.

## Install on nodes

Image Factory only accepts official extensions, so build an installer with
`imager`. **Include every extension the nodes already run**, because the
installer replaces the whole extension set. On sirk that is crun and
kata-containers. Get their exact image refs with:

```sh
talosctl -n <node> get extensions -o yaml   # or check the schematic you used
```

```sh
TALOS=v1.14.6
docker run --rm -t -v "$PWD/_out:/out" ghcr.io/siderolabs/imager:$TALOS installer \
  --arch amd64 \
  --system-extension-image ghcr.io/siderolabs/crun:<tag> \
  --system-extension-image ghcr.io/siderolabs/kata-containers:<tag> \
  --system-extension-image $REGISTRY/talos-criu-extension:4.3.1
docker load -i _out/installer-amd64.tar      # prints the loaded image tag
docker tag <loaded-tag> $REGISTRY/talos-installer:$TALOS-criu
docker push $REGISTRY/talos-installer:$TALOS-criu

talosctl -n <node> upgrade --image $REGISTRY/talos-installer:$TALOS-criu   # one node at a time
```

If you build from an Image Factory schematic, you can pass
`--base-installer-image factory.talos.dev/installer/<schematic>:$TALOS`
instead of listing the official extensions again.

## Verify

```sh
talosctl -n <node> get extensions          # criu 4.3.1 listed
talosctl -n <node> ls /usr/local/bin       # criu present
```

Then trigger a kubelet checkpoint. runc finds `criu` via `PATH`, and Talos's
containerd `PATH` includes `/usr/local/bin`. If the checkpoint fails with
"criu not found", check that `PATH`.

## Caveats

- `criu check` needs a privileged shell on the host. Talos has none, so the
  first real checkpoint is the effective test. Kernel support
  (`CONFIG_CHECKPOINT_RESTORE`, etc.) comes from the Talos kernel, not from
  this extension.
- `/etc/criu/default.conf` cannot be shipped (`/etc` is not an allowed
  extension path). Pass any CRIU options through runc/containerd.
