# syntax=docker/dockerfile:1
#
# The Dev Container: the shared `ansible` build container
# (https://github.com/drehtuer/BuildContainers) plus the three tools
# only this repository needs. Everything else comes from that image (QEMU
# and cloud-image-utils for the testlab VM, asciidoctor, kramdoc,
# gitleaks, the Docker CLI, gh, Node.js, uv), from uv.lock (Ansible,
# the linters, molecule) or from package-lock.json (Antora).
#
# CI runs in the same `ansible` image without this layer: no tool here
# is used by a check, only by scripts run by hand here, and CI never
# holds a secret to look up.
#
# Pinned by digest; Renovate proposes the next one in its
# "build container" pull request, together with the workflows.
FROM ghcr.io/drehtuer/ansible:latest@sha256:1a42c111bc6384ce8d6a0068ecc10b4ab9324053c5b26dc30f940d56940450dc

# Installing needs root; the image goes back to builder at the end.
USER root

ARG DEBIAN_FRONTEND=noninteractive

# DL3008: apt packages are deliberately not pinned, like the image's
# own; a rebuild picks up Ubuntu's security updates.
# hadolint ignore=DL3008
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
        # Renders a peer configuration as a QR code
        # (roles/wireguard/scripts/show-peer.sh --qr), which is how a
        # phone gets one without anybody typing 44 base64 characters.
        qrencode \
        # `wg genkey`/`wg pubkey`/`wg genpsk`, for the key material
        # roles/wireguard/scripts/ generates on the controller rather
        # than on the target - the server's own key and the
        # configuration of any peer that cannot generate its own (a
        # Windows box, a phone). The tunnel is never brought up here;
        # only the tools are needed.
        wireguard-tools \
        # keepassxc-cli, to read and write the KeePass database that
        # holds this repository's secrets and keys, kept apart from any
        # private one and mounted at ~/keepass (devcontainer.json).
        # -minimal is the build without browser integration and the
        # network features: nothing here needs them, and the CLI is
        # the same.
        keepassxc-minimal \
 && rm -rf /var/lib/apt/lists/*

USER builder
