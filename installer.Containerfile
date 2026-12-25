ARG installer_base=ghcr.io/braccae/workstation:latest
FROM $installer_base
ARG TARGETARCH

# --- Anaconda, dracut, grub2, and lorax packages for ISO installer builds ---
RUN --mount=type=bind,source=build/justfile,target=/tmp/build.justfile \
    --mount=type=bind,source=acpi,target=/tmp/acpi \
    just -f /tmp/build.justfile install-anaconda && \
    just -f /tmp/build.justfile install-touchscreen-ssdt /tmp/acpi "${TARGETARCH}" && \
    just -f /tmp/build.justfile cleanup-dnf