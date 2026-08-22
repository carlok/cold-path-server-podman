# cold-path-server-podman

Runs the [Cold Path](https://github.com/jalhund/cold-path-server) multiplayer
game server in a Podman container, so you don't have to install LuaJIT,
LuaSocket and LuaSec on the host.

The upstream sources are **not** vendored here — the image build downloads them
from GitHub. This repo only holds the container plumbing.

## Quickstart

```bash
make build
make run
make logs
```

The server listens on TCP 5555 and its state lives in `./data` (git-ignored).

## Everyday commands

| Command | What it does |
| --- | --- |
| `make build` | Build the image |
| `make rebuild` | Build without cache — use this to pick up new upstream commits |
| `make run` | (Re)start the container |
| `make stop` | Stop and remove the container |
| `make restart` | `stop` + `run`, e.g. after editing config |
| `make logs` | Follow the server output |
| `make status` | Container state, established client sessions, recent joins/leaves/kicks |
| `make shell` | Shell inside the running container |
| `make verify` | Check LuaJIT can load `socket` and `ssl` |
| `make clean` | Remove container and image |
| `make distclean` | Also delete `./data` — **destroys server state** |

## Configuration

Everything you'll want to change lives in `./data`, seeded from the image on
first run:

- `data/server_settings.lua` — server name, `server_port`, `time_to_turn`,
  `verify_uuid`, welcome message, difficulty
- `data/admins.dat` — admin UUIDs
- `data/banned.dat`, `data/banned_ip.dat` — ban lists
- `data/verification_server` — license verification endpoint (`ip:port`)
- `data/db/` — persistent plugin data (flatdb, used by the `essentials` plugin)
- `data/logs/`, `data/log`, `data/server_crash` — logs and crash traces

Edit, then `make restart`. If you change `server_port`, `scripts/run.sh` reads
the new value out of `server_settings.lua` and publishes that port — no need to
edit anything else.

Upstream's detailed configuration guide:
[EN](https://book.denismakhortov.com/server/summary) ·
[RU](https://book.denismakhortov.com/v/ru/server/summary)

## Known limitations

Things that behave differently here than on a bare-metal VPS, and things upstream
simply doesn't do in console mode. None of them are bugs in this setup.

**Client IPs are NAT'd away.** Every client reaches the server through the podman
bridge, so the server records `10.88.0.x` instead of the real LAN address. Two
consequences:

- `/banip` writes that bridge address to `banned_ip.dat`, which would ban *every*
  client at once. Don't use it. `/ban` bans by UUID and `unique_id`
  (`plugins/essentials.lua:68`) and works correctly.
- `Client connected from …` in the log is not useful for telling players apart.
  Use the UUID in the `Registered player` line, or `make status`, which reads the
  real peer addresses from the host side.

**The server never appears in the LAN server list.** Upstream strips the UDP
modules for the console server — `environment.lua` sets `udp_server = {}`, and the
broadcast at `server.lua:752` only runs when `HOST_IS_PLAYER`, which is false in
console mode. Auto-discovery is dead by design; direct connection (`ip:port`) is
the only way in.

**The server name is invisible on a direct connection.** `name` in
`server_settings.lua` is only sent in reply to a `get_server_info` probe, which the
server-list browser sends and then gets kicked with `no_message`
(`server.lua:529`). The direct-connection path goes straight to `introduce`, so the
client shows the IP or "Unknown server". You can verify the name is being served:

```bash
printf 'get_server_info`{"server_ip":"127.0.0.1"}\n' | nc -w 3 127.0.0.1 5555
```

To confirm in-game which server you're on, use the welcome message
(`server_settings.plugin.welcome`), which the `essentials` plugin posts to chat on
join, or `/players`.

**There is no authentication.** Registration checks name, UUID and game version
only, and `verify_uuid` is false by default. Anyone who can reach the published
port can join. On a home LAN that means every device on your network; from the
internet, nothing, unless you forward the port on your router. The server does not
announce itself anywhere — getting into the global browser requires contacting the
game developer.

**Version gate.** `SERVER_VERSION` in `server_settings.lua` must match the client's
major version or the server kicks with *"Your game version is too old or new"*
(`server.lua:353`). Upstream only publishes `master`, so if the Play Store build
moves ahead you may have to wait for upstream to catch up.

**`podman logs` used to lag by minutes.** LuaJIT block-buffers stdout when it is a
pipe, so log lines sat unflushed inside the process while the server was clearly
running. The entrypoint now starts it as `luajit -e 'io.stdout:setvbuf("line")'
start.lua`. If you ever see the log go quiet while players are plainly connected,
check `data/players.dat` and `data/chat.dat` first — those are written with
open/append/close and are always current.

**`make restart` discards the podman log.** The container is removed and recreated,
so `podman logs` starts empty. Durable history lives in `./data`: `chat.dat`,
`players.dat`, `error.dat` (written by `scripts/utils/logger.lua` for every type
marked `file = true` in `core/server/server_data/log_config.lua`) and `log` from
`debug_log()`.

**The restart loop hides fast crash loops.** If `start.lua` dies immediately the
entrypoint will respawn it once a second forever. `make logs` shows the traceback;
`RESTART_LOOP=0` runs it once so it stays dead.

**Builds track a moving target.** `CPS_REF` defaults to `master` and layers are
cached, so `make build` may reuse an old download. Use `make rebuild` to refetch,
or pin `CPS_REF` to a commit sha for reproducibility.

## Build knobs

```bash
CPS_REF=master make build          # any branch, tag or commit sha
IMAGE=cps TAG=dev make build run   # alternative image name/tag
PORT=6000 ./scripts/run.sh         # override the published port
DATA_DIR=/somewhere ./scripts/run.sh
TZ=UTC ./scripts/run.sh          # defaults to the host timezone
```

## Playing over the internet

The container publishes the port on the Mac. To let players outside your LAN
join, forward that TCP port on your router to this machine and hand out your
public IP with the port. On the LAN, the Mac's local IP plus the port is enough.

## Implementation notes

- Base image is `debian:bookworm-slim` with the distro `luajit`, `lua-socket`
  and `lua-sec` packages. `LUA_PATH`/`LUA_CPATH` are set explicitly in the
  Containerfile because LuaJIT's built-in search paths don't cover Debian's
  multiarch module directories.
- The container process runs as root *inside* the container. Under rootless
  Podman that maps to your own uid on the host, which is what keeps `./data`
  editable from the Mac. Don't run this image rootful without adapting that.
- `entrypoint.sh` symlinks the persistent *files* into `/data`, but `db/` and
  `logs/` are bind-mounted as real directories: flatdb probes its directory with
  `os.rename("./db/", "./db/")`, which fails with `ENOTDIR` through a symlink.
- The entrypoint reproduces upstream's `start.sh` restart loop, but writes to
  stdout so `podman logs` works. Set `RESTART_LOOP=0` to run the server once.
- Log timestamps follow the host timezone: `scripts/run.sh` reads it from
  `/etc/localtime` and passes it as `TZ`. Override with `TZ=UTC ./scripts/run.sh`.
- `plugins_manager.lua` shells out to `find`, which is why the image needs a
  full base rather than a scratch/distroless one.
