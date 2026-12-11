#!/usr/bin/env bash
# Download trivy-db from GHCR with curl, split it into 50 MB chunks,
# and save the chunks in ./trivy/ with today's date in the filename.
#
# Output (example for 2026-12-11):
#   trivy/trivy-db-2026-12-11.tar.gz.part-000
#   trivy/trivy-db-2026-12-11.tar.gz.part-001
#   ...
#   trivy/trivy-db-2026-12-11.sha256      (checksum of the full archive)
#
# Reassemble later with:
#   cat trivy/trivy-db-2026-12-11.tar.gz.part-* > trivy-db.tar.gz
#   sha256sum -c trivy/trivy-db-2026-12-11.sha256
set -euo pipefail

REPO=aquasecurity/trivy-db
TAG=2
CHUNK_SIZE=50M
OUT_DIR=trivy
DATE=$(date +%F)                       # YYYY-MM-DD
BASENAME="trivy-db-${DATE}.tar.gz"

mkdir -p "$OUT_DIR"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# 1. Anonymous pull token
TOKEN=$(curl -fsS "https://ghcr.io/token?scope=repository:${REPO}:pull" | jq -r .token)

# 2. Layer digest from the OCI manifest
DIGEST=$(curl -fsS \
  -H "Authorization: Bearer ${TOKEN}" \
  -H "Accept: application/vnd.oci.image.manifest.v1+json" \
  "https://ghcr.io/v2/${REPO}/manifests/${TAG}" \
  | jq -r '.layers[] | select(.mediaType=="application/vnd.aquasec.trivy.db.layer.v1.tar+gzip") | .digest')

# 3. Download the blob
curl -fL \
  -H "Authorization: Bearer ${TOKEN}" \
  -o "${TMP}/${BASENAME}" \
  "https://ghcr.io/v2/${REPO}/blobs/${DIGEST}"

# 4. Verify the download against the registry digest
echo "${DIGEST#sha256:}  ${TMP}/${BASENAME}" | sha256sum -c --quiet

# 5. Write a checksum file for verifying after reassembly
( cd "$TMP" && sha256sum "$BASENAME" ) > "${OUT_DIR}/trivy-db-${DATE}.sha256"

# 6. Split into 50 MB chunks with numeric suffixes (part-000, part-001, ...)
split -b "$CHUNK_SIZE" -d -a 3 "${TMP}/${BASENAME}" "${OUT_DIR}/${BASENAME}.part-"

ls -lh "$OUT_DIR"/"trivy-db-${DATE}"*