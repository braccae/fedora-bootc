# Fedora Bootc Custom Images

Custom Fedora/Bazzite bootc-based container images split out from the former
`coreos` repository (now `alma-bootc`).

## Images

### Workstation (`workstation.Containerfile`)
- **Base**: `ghcr.io/ublue-os/bazzite:stable-45`
- **Published**: `ghcr.io/braccae/workstation:latest`
- KDE Plasma desktop workstation with ZFS kernel modules, virtualization tools,
  development tools, KDE utilities, and Cloudflare WARP.

### Installer (`installer.Containerfile`)
- **Base**: `ghcr.io/braccae/workstation:latest` (overridable via `ARG installer_base`)
- **Published**: `ghcr.io/braccae/workstation:installer`
- Anaconda/dracut/grub2/lorax packages for ISO installer builds.

## ZFS kernel modules

The Bazzite ZFS kernel modules are built by `.github/workflows/container-kmods.yml`
and published as `ghcr.io/braccae/fedora-kmods:latest`. The workstation image
consumes `/zfs/bazzite/${TARGETARCH}` from that image via `install-zfs-kmods`.

## ThinkPad E14 Gen 6 touchscreen

The x86_64 images compile `acpi/SSDT-TOUCH.dsl` with `iasl` at build time and
embed `/usr/lib/dracut/acpi-tables/SSDT-TOUCH.aml` in the early initramfs via
the dracut drop-in `acpi/50-acpi-touchscreen.conf`. The SSDT only activates for
the G2Touch panel (`2A94:A846`) and is skipped on other architectures.

## Local builds

```bash
# Build the Bazzite workstation image
podman build -f workstation.Containerfile -t localhost/workstation:latest .

# Build the installer image against the local workstation image
podman build -f installer.Containerfile \
  --build-arg installer_base=localhost/workstation:latest \
  -t localhost/workstation:installer .
```

The Containerfiles bind-mount `build/justfile`, `build/scripts/`, `repos/`, and
the relevant `rootfs/` overlays from this repository.

## CI

Workflows under `.github/workflows/` build and publish:
- `container-workstation.yml` -> `ghcr.io/braccae/workstation:latest`
- `container-installer.yml` -> `ghcr.io/braccae/workstation:installer`
- `container-kmods.yml` -> `ghcr.io/braccae/fedora-kmods:latest`
- `update-zfs.yml` -> automated OpenZFS version update PRs
- `retry-failed.yml` -> retries failed workflow runs
