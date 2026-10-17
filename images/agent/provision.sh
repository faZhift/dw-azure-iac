#!/usr/bin/env bash
# Runs as root on the temporary image-build VM (images/agent/agent.pkr.hcl,
# stage 08e): security updates, the pinned toolchain baked into
# /opt/iaclab, then a vulnerability scan that fails the build on any
# critical vulnerability that already has a fix (owner, 2026-10-12), plus
# the software bill of materials (SBOM) for the evidence store.
#
# Inputs (from Packer): IMAGE_VERSION, BASE_IMAGE_VERSION; the toolchain
# folder (with versions.env) in /tmp/iaclab/toolchain.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

work=/tmp/iaclab
evidence="$work/evidence"
# shellcheck source=/dev/null
source "$work/toolchain/versions.env"

# The VM's first-boot setup also runs apt; wait for it to finish.
cloud-init status --wait > /dev/null || true

# ---- 1. Security updates: everything Canonical has released since the
# ---- base image. The pools no longer boot Canonical's "latest", so this
# ---- (and the monthly rebuild) is how agents get patched.
apt-get update -q
apt-get -y -q -o Dpkg::Options::=--force-confold full-upgrade
apt-get -y -q autoremove --purge
apt-get -q clean

# ---- 2. The toolchain, exactly as the pools install it (same script, same
# ---- pins and hashes), into /opt/iaclab, readable by the agent's user.
# uv's download cache goes in the work folder, not root's home: the
# packages are installed, so the cache would only be dead weight in the
# image (1.0.0 baked in /root/.cache/uv).
AGENT_TOOLSDIRECTORY=/opt UV_CACHE_DIR="$work/uv-cache"   bash "$work/toolchain/install-toolchain.sh" | grep -v '^##vso'
rm -rf "$work/uv-cache"
rm -rf /opt/iaclab/downloads
chmod -R a+rX /opt/iaclab
printf 'iaclab agent image %s (Canonical ubuntu-24_04-lts server-arm64 %s, built %s)\n' \
  "$IMAGE_VERSION" "$BASE_IMAGE_VERSION" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > /opt/iaclab/IMAGE

# ---- 3. Trivy: pinned and hash-checked like every other tool; used here
# ---- only, never left in the image.
trivy_dir="$work/trivy"
mkdir -p "$trivy_dir"
curl --fail --silent --show-error --location --retry 3 --output "$trivy_dir/trivy.tar.gz" \
  "https://github.com/aquasecurity/trivy/releases/download/v${TRIVY_VERSION}/trivy_${TRIVY_VERSION}_Linux-ARM64.tar.gz"
echo "$TRIVY_SHA256_LINUX_ARM64  $trivy_dir/trivy.tar.gz" | sha256sum --check --status \
  || { echo "SHA-256 mismatch for Trivy ${TRIVY_VERSION} - not used." >&2; exit 1; }
tar -xzf "$trivy_dir/trivy.tar.gz" -C "$trivy_dir" trivy
trivy="$trivy_dir/trivy"
export TRIVY_CACHE_DIR="$trivy_dir/cache"
skip=/proc,/sys,/dev,/run,/tmp,/mnt,/var/lib/waagent

# The whole file system: operating-system packages and everything in
# /opt/iaclab (Terraform, PowerShell, the Azure CLI and Checkov packages,
# Node.js and the npm it bundles).
"$trivy" rootfs --quiet --scanners vuln --skip-dirs "$skip" \
  --format json --output "$evidence/vulnerabilities.json" /
"$trivy" rootfs --quiet --skip-dirs "$skip" \
  --format cyclonedx --output "$evidence/sbom.cdx.json" /
"$trivy" --version > "$evidence/scanner.txt"
cp /opt/iaclab/IMAGE "$evidence/image.txt"

# The gate: a critical vulnerability with a fix available fails the build -
# nothing is published, the pools keep their current image.
"$trivy" rootfs --quiet --scanners vuln --skip-dirs "$skip" \
  --severity CRITICAL --ignore-unfixed --exit-code 1 --format table / \
  | tee "$evidence/critical-fixable.txt"

rm -rf "$trivy_dir"
echo "Image $IMAGE_VERSION provisioned and scanned: no fixable critical vulnerabilities."
