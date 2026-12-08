#!/usr/bin/env bash
# Build the API image from the current commit and push it to Artifact Registry.
# The tag is the short git SHA, so /health reports the commit that is actually deployed.
set -euo pipefail

PROJECT_ID="${PROJECT_ID:-meridian-payments-517108}"
REGION="${REGION:-europe-north1}"
REPO="${REPO:-meridian}"
IMAGE_NAME="${IMAGE_NAME:-meridian-api}"

cd "$(git rev-parse --show-toplevel)"

# The image must match a commit exactly: refuse to build from a dirty tree.
if [[ -n "$(git status --porcelain -- app/)" ]]; then
  echo "error: app/ has uncommitted changes; commit them first" >&2
  exit 1
fi

SHA="$(git rev-parse --short HEAD)"
IMAGE="${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO}/${IMAGE_NAME}:${SHA}"

gcloud auth configure-docker "${REGION}-docker.pkg.dev" --quiet >/dev/null

# Cloud Run runs linux/amd64; build for it explicitly (developer laptops may be arm64).
docker build --platform linux/amd64 -t "${IMAGE}" app/
docker push "${IMAGE}"

echo "image=${IMAGE}"
echo "image_tag=${SHA}"
