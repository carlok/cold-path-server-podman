IMAGE ?= cold-path-server
TAG   ?= latest
NAME  ?= cold-path-server
CPS_REF ?= master

export IMAGE TAG NAME CPS_REF

.PHONY: help build rebuild run stop restart logs shell verify ps status clean distclean

help:
	@echo "make build      - build the image (CPS_REF=master to pin upstream)"
	@echo "make rebuild    - build without cache (picks up new upstream commits)"
	@echo "make run        - (re)start the container, state in ./data"
	@echo "make stop       - stop and remove the container"
	@echo "make restart    - stop + run (use after editing data/server_settings.lua)"
	@echo "make logs       - follow the server log"
	@echo "make shell      - shell inside the running container"
	@echo "make status     - who is connected right now"
	@echo "make verify     - check LuaJIT can load socket and ssl"
	@echo "make clean      - remove container and image"
	@echo "make distclean  - clean + delete ./data (destroys server state)"

build:
	./scripts/build.sh

rebuild:
	./scripts/build.sh --no-cache

run:
	./scripts/run.sh

stop:
	podman rm --force --ignore $(NAME)

restart: stop run

logs:
	podman logs -f $(NAME)

shell:
	podman exec -it $(NAME) bash

ps:
	podman ps --filter name=$(NAME)

status:
	@podman ps --filter name=$(NAME) --format 'container: {{.Status}}  {{.Ports}}'
	@echo '--- established TCP sessions ---'
	@lsof -nP -iTCP:$(shell grep -oE 'server_port[[:space:]]*=[[:space:]]*[0-9]+' data/server_settings.lua 2>/dev/null | grep -oE '[0-9]+' | head -1) -sTCP:ESTABLISHED 2>/dev/null | tail -n +2 | awk '{print $$9}' || true
	@echo '--- recent joins / leaves / kicks ---'
	@podman logs $(NAME) 2>&1 | grep -aiE 'Registered player|Player disconnected|Kick client' | tail -10 || true

verify:
	podman run --rm $(IMAGE):$(TAG) luajit -e 'print("socket", require("socket")._VERSION); require("ssl"); print("ssl ok")'

clean: stop
	podman rmi --ignore $(IMAGE):$(TAG)

distclean: clean
	rm -rf data
