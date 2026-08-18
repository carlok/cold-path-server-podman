#!/usr/bin/env bash
# (Re)start the server container with ./data bind-mounted for state and config.
set -euo pipefail

cd "$(dirname "$0")/.."

IMAGE="${IMAGE:-cold-path-server}"
TAG="${TAG:-latest}"
NAME="${NAME:-cold-path-server}"
DATA_DIR="${DATA_DIR:-$PWD/data}"

mkdir -p "$DATA_DIR" "$DATA_DIR/db" "$DATA_DIR/logs"

# Follow the port the server actually binds, which comes from server_settings.lua
# once it has been seeded into ./data.
PORT="${PORT:-}"
if [[ -z "$PORT" && -f "$DATA_DIR/server_settings.lua" ]]; then
    PORT="$(grep -oE 'server_port[[:space:]]*=[[:space:]]*[0-9]+' "$DATA_DIR/server_settings.lua" \
            | grep -oE '[0-9]+' | head -1 || true)"
fi
PORT="${PORT:-5555}"

podman rm --force --ignore "$NAME" >/dev/null

podman run \
    --detach \
    --name "$NAME" \
    --restart unless-stopped \
    --publish "${PORT}:${PORT}/tcp" \
    --volume "${DATA_DIR}:/data:Z" \
    --volume "${DATA_DIR}/db:/opt/cold-path-server/db:Z" \
    --volume "${DATA_DIR}/logs:/opt/cold-path-server/logs:Z" \
    "${IMAGE}:${TAG}"

echo "Running: $NAME on tcp/${PORT}, state in ${DATA_DIR}"
echo "Logs:    podman logs -f $NAME"
