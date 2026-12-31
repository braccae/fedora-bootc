# Fedora Bootc Custom Images

Custom Fedora/Bazzite bootc-based container images split out from the former
`coreos` repository (now `alma-bootc`).

## Images

### Workstation (`workstation.Containerfile`)
- **Base**: `ghcr.io/ublue-os/bazzite:stable-45`
- **Published**: `ghcr.io/braccae/workstation:latest`
- KDE Plasma desktop workstation with ZFS kernel modules, virtualization tools,
  development tools, KDE utilities, Cloudflare WARP, and the OpenBao-backed
  `firewalld-dbus-rest` mTLS firewall API (dormant until enrolled).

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

## OpenBao host agent & `firewalld-dbus-rest` API

The workstation image carries the OpenBao host agent and the built-in
`firewalld-rest` service instance from `submodules/alma-bootc/rootfs/common`
(pinned to the alma-bootc commit that landed PR #101). `install-openbao`
installs the OpenBao agent helpers plus the `firewalld-rest` service template,
install template, enrollment command, sysusers entry, Polkit rule, and unit.
`install-firewalld-rest` installs `firewalld` and the pinned
[braccae/firewalld-rest](https://github.com/braccae/firewalld-rest) `v0.1.0`
release binary at `/usr/local/bin/firewalld-dbus-rest` (SHA256-verified for
`x86_64`/`aarch64`).

Image-side files:

| Path | Purpose |
| :--- | :--- |
| `/usr/local/bin/firewalld-dbus-rest` | Static daemon binary, `0755` |
| `/usr/lib/systemd/system/firewalld-dbus-rest.service` | Hardened daemon unit listening on `0.0.0.0:8443` with mTLS |
| `/usr/lib/sysusers.d/firewalld-rest.conf` | `fwrest` service account (UID/GID `2150`) |
| `/usr/lib/sysusers.d/openbao-agent.conf` | `openbao-agent-host` and `openbao-agent-firewalld-rest` |
| `/usr/share/polkit-1/rules.d/50-fwrest-firewalld.rules` | Grants only `fwrest` the required firewalld D-Bus actions |
| `/usr/share/openbao-agent/firewalld-rest-agent.hcl.in` | Agent template for the service PKI certificate |
| `/usr/share/openbao-agent/firewalld-rest-install.conf.in` | Install spec template for the certificate/key pair |
| `/usr/sbin/openbao-enroll-firewalld-rest` | In-image enrollment command |

Enabled units:

- `firewalld.service`
- `firewalld-dbus-rest.service`
- `openbao-agent@firewalld-rest.service`
- `openbao-cert-install@firewalld-rest.path` (`openbao-cert-install@firewalld-rest.service`
  is static and triggered by the path unit)

The daemon has `ConditionPathExists=` gates for
`/etc/pki/tls/certs/firewalld-rest.crt`,
`/etc/pki/tls/private/firewalld-rest.key`, and
`/etc/pki/ca-trust/source/anchors/openbao-root-ca.pem`, and the agent unit has
`ConditionPathExists=/etc/openbao-agent/firewalld-rest/agent.hcl` plus
`ExecCondition=check-enrolled`. The units therefore stay dormant until the host
is enrolled with `openbao-enroll-host` and the service instance is enrolled
with `openbao-enroll-firewalld-rest`.

OpenBao/PKI contract:

- Service instance: `firewalld-rest`
- PKI mount/role: `pki-service` / `firewalld-rest` (server EKU, SANs derived from
  `/run/openbao-agent/host/identity.json`)
- Certificate/key: `/etc/pki/tls/certs/firewalld-rest.crt` and
  `/etc/pki/tls/private/firewalld-rest.key` (`root:fwrest`, `0644`/`0640`)
- Client CA: `/etc/pki/ca-trust/source/anchors/openbao-root-ca.pem`
- Default allowed client identity: `network-tools-mcp.mesh.homelabb.cc`
  (override with a drop-in if needed)

Enroll after the host is enrolled:

```bash
sudo openbao-enroll-firewalld-rest \
  --address https://openbao.example.internal:8200 \
  --role-id-file /path/to/firewalld-rest-role-id \
  --secret-id-file /path/to/firewalld-rest-secret-id \
  --bootstrap-ca /path/to/openbao-endpoint-ca.pem
```

On renewal, `openbao-cert-install@firewalld-rest` validates the staged chain and
key, atomically installs the pair, and runs
`systemctl reload-or-restart firewalld-dbus-rest.service` (SIGHUP reloads the
certificate, key, and client CA). Inspect with
`sudo openbao-agent-status firewalld-rest` and
`systemctl status firewalld-dbus-rest.service`.

### Bazzite / Fedora specifics

- **firewalld package**: `ghcr.io/ublue-os/bazzite:stable-45` already ships
  `firewalld-2.5.2-1.fc45.noarch` and its systemd preset enables
  `firewalld.service`. The `install-firewalld-rest` recipe still runs
  `dnf install -y firewalld` idempotently so the image remains self-contained
  if a future Bazzite base drops it.
- **Firewall backend**: Bazzite uses the default nftables backend
  (`nftables-1.1.6-4.fc45` is installed; `iptables` is not) with
  `/etc/firewalld/firewalld.conf -> firewalld-workstation.conf`
  (`DefaultZone=FedoraWorkstation`, `FirewallBackend=nftables`,
  `CleanupOnExit=yes`, `FlushAllOnReload=yes`). The packaged
  `firewalld.service` only conflicts with the legacy `iptables`/`ip6tables`/
  `ebtables`/`ipset` services, none of which are installed in Bazzite, and it
  is already enabled in the base image. The daemon is allowed to manage
  `public,internal,dmz,trusted` only; it does not conflict with Bazzite's
  existing firewalld configuration. Restrict ingress to port `8443/tcp` to the
  `network-tools-mcp` host.
- **SELinux**: the Bazzite base ships `SELINUX=enforcing` and
  `SELINUXTYPE=targeted` in `/etc/selinux/config`, along with
  `selinux-policy-45.34-1.fc45` and `policycoreutils-3.11-2.fc45`. In this
  rootless build container selinuxfs is not exposed (`getenforce` reports
  `Disabled`), so the recipe's `restorecon` is best-effort and does not relabel
  build-time layers; OSTree applies labels on deployment. The policy file
  contexts (`matchpathcon`) resolve `/usr/local/bin/firewalld-dbus-rest` and
  `/usr/sbin/openbao-enroll-firewalld-rest` to `bin_t`, and
  `firewalld-dbus-rest.service` to `firewalld_unit_file_t`, so no custom SELinux
  policy module is required.
- **`/usr/local` layout and lint**: on Bazzite `/usr/local` is a dangling
  symlink to `../var/usrlocal` (`/var/usrlocal` is created by systemd tmpfiles).
  The recipe resolves the symlink before `install -d` and writes the binary at
  the documented `/usr/local/bin/firewalld-dbus-rest` path, which physically
  resides at `/var/usrlocal/bin/firewalld-dbus-rest`. Because of that `/var`
  location, `bootc container lint` lists `var/usrlocal/bin/firewalld-dbus-rest`
  in its `var-tmpfiles` warning alongside the pre-existing `openbao`
  container-trust and cloudflare-warp `/var` entries. Lint still passes
  (`Checks passed: 11`, `Checks skipped: 1`, `Warnings: 3`, exit 0).
- **Policy difference from Alma**: the Polkit rule and daemon arguments are
  copied verbatim from alma-bootc, but Fedora's firewalld uses
  `/usr/share/polkit-1/rules.d` for vendor rules (same path) and ships the
  `FedoraWorkstation` default zone rather than Alma's default zone set. No
  additional Fedora-specific policy file is needed; only `fwrest` is granted the
  `org.fedoraproject.FirewallD1.{all,info,config,config.info}` actions.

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
