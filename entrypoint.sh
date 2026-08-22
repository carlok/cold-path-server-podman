#!/bin/sh
# Seed persistent state into /data on first run, point the server's relative
# paths at it, then run the upstream crash-restart loop with output on stdout.
set -eu

APP=/opt/cold-path-server
DEFAULTS=/opt/defaults
DATA=/data

# Files the server reads or writes at runtime. These are symlinked into /data.
# The *.dat log files come from scripts/utils/logger.lua, which appends to
# "<type>.dat" in the working directory for every type marked file = true in
# core/server/server_data/log_config.lua.
PERSIST_FILES="admins.dat banned.dat banned_ip.dat server_settings.lua verification_server
               chat.dat players.dat error.dat game_data.json"

# Directories the server reads or writes. These stay real directories in the
# app tree and are bind-mounted from the host by scripts/run.sh: flatdb probes
# db/ with os.rename("./db/", "./db/"), which fails with ENOTDIR on a symlink.
PERSIST_DIRS="db logs"

mkdir -p "$DATA"

for item in $PERSIST_FILES; do
    if [ ! -e "$DATA/$item" ]; then
        if [ -e "$DEFAULTS/$item" ]; then
            cp -a "$DEFAULTS/$item" "$DATA/$item"
        else
            : > "$DATA/$item"
        fi
    fi
    rm -rf "${APP:?}/$item"
    ln -s "$DATA/$item" "$APP/$item"
done

for item in $PERSIST_DIRS; do
    mkdir -p "$APP/$item"
    # Empty means either a fresh bind mount or a fresh image: seed the defaults.
    if [ -d "$DEFAULTS/$item" ] && [ -z "$(ls -A "$APP/$item")" ]; then
        cp -a "$DEFAULTS/$item/." "$APP/$item/"
    fi
done

# environment.lua's debug_log() and start.lua's crash handler open these
# relative to the working directory.
for item in log server_crash; do
    [ -e "$DATA/$item" ] || : > "$DATA/$item"
    rm -f "$APP/$item"
    ln -s "$DATA/$item" "$APP/$item"
done

cd "$APP"

if [ "$#" -gt 0 ]; then
    exec "$@"
fi

# LuaJIT block-buffers stdout when it is a pipe rather than a terminal, which
# holds log lines back from `podman logs` for minutes. Force line buffering.
LINEBUF='io.stdout:setvbuf("line")'

if [ "${RESTART_LOOP:-1}" = "0" ]; then
    exec luajit -e "$LINEBUF" start.lua
fi

# Mirrors upstream start.sh, but logs to stdout so `podman logs` sees them.
while :; do
    echo "Start server"
    luajit -e "$LINEBUF" start.lua || echo "Server exited with status $? - restarting"
    sleep 1
done
