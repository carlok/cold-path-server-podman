#!/usr/bin/env bash
# Build the cold-path-server image.
#   CPS_REF=master ./scripts/build.sh [extra podman build args...]
set -euo pipefail

cd "$(dirname "$0")/.."

IMAGE="${IMAGE:-cold-path-server}"
TAG="${TAG:-latest}"
CPS_REF="${CPS_REF:-master}"
CPS_REPO="${CPS_REPO:-https://github.com/jalhund/cold-path-server}"

exec podman build \
    --tag "${IMAGE}:${TAG}" \
    --build-arg "CPS_REF=${CPS_REF}" \
    --build-arg "CPS_REPO=${CPS_REPO}" \
    "$@" \
    .
