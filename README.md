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

## Build knobs

```bash
CPS_REF=master make build          # any branch, tag or commit sha
IMAGE=cps TAG=dev make build run   # alternative image name/tag
PORT=6000 ./scripts/run.sh         # override the published port
DATA_DIR=/somewhere ./scripts/run.sh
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
- Clients all appear to the server as the podman bridge address (e.g. `10.88.0.x`)
  rather than their real LAN address, because the published port is NAT'd. The
  `Client connected from` log line and the `/banip` command are affected by this;
  use `make status` or `lsof -nP -iTCP:5555` on the host to see real peer IPs.
- `plugins_manager.lua` shells out to `find`, which is why the image needs a
  full base rather than a scratch/distroless one.
