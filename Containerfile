# syntax=docker/dockerfile:1

# ---------------------------------------------------------------------------
# Stage 1: fetch the upstream server sources
# ---------------------------------------------------------------------------
FROM docker.io/library/debian:bookworm-slim AS fetch

ARG CPS_REPO=https://github.com/jalhund/cold-path-server
ARG CPS_REF=master

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl ca-certificates \
 && rm -rf /var/lib/apt/lists/*

RUN mkdir -p /src \
 && curl -fsSL "${CPS_REPO}/archive/${CPS_REF}.tar.gz" \
    | tar xz -C /src --strip-components=1 \
 && rm -f /src/*.bat /src/convert_to_global.lua \
 && test -f /src/start.lua

# ---------------------------------------------------------------------------
# Stage 2: runtime
# ---------------------------------------------------------------------------
FROM docker.io/library/debian:bookworm-slim

# luajit      - the interpreter start.lua runs under (Lua 5.1 ABI)
# lua-socket  - "socket" / "mime", required by environment.lua
# lua-sec     - "ssl", required by environment.lua (and the verifier plugin)
# tini        - PID 1 so signals and zombies are handled
# findutils is already in the base image; plugins_manager.lua shells out to find
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      luajit \
      lua-socket \
      lua-sec \
      ca-certificates \
      tini \
 && rm -rf /var/lib/apt/lists/*

# LuaJIT's compiled-in search paths do not necessarily cover Debian's multiarch
# module directories, so make them explicit. The trailing ;; keeps the defaults.
ENV LUA_PATH="/usr/share/lua/5.1/?.lua;/usr/share/lua/5.1/?/init.lua;;" \
    LUA_CPATH="/usr/lib/aarch64-linux-gnu/lua/5.1/?.so;/usr/lib/x86_64-linux-gnu/lua/5.1/?.so;/usr/lib/lua/5.1/?.so;;"

# Pristine copy used to seed /data on first run
COPY --from=fetch /src /opt/defaults
COPY --from=fetch /src /opt/cold-path-server

COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# Every path in the server is relative to the source root
WORKDIR /opt/cold-path-server

EXPOSE 5555/tcp
VOLUME /data

ENTRYPOINT ["/usr/bin/tini", "--", "/entrypoint.sh"]
