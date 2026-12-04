WOW_DIR ?= /games/World of Warcraft
FOREVER := $(WOW_DIR)/_forever_
ADDONS := $(FOREVER)/Interface/AddOns
PYTHON ?= python3

PAYLOAD ?= TEST123
KEYS ?= 4
MODE ?= click
SLOT ?= A
CHUNK_SIZE ?= 200
SEQ ?= 1
COUNT ?= 64
MARKET ?= eu:pve:horde
ITEMS ?= i:2589,1234,50,2
SERVER ?= http://127.0.0.1:8080
DB_URL ?= postgres://tradepost:tradepost@localhost:5432/tradepost?sslmode=disable
DB_NAMESPACE ?= tradepost
DB_POD ?= tradepost-postgres-0
DB_NAME ?= tradepost
DB_USER ?= tradepost
BACKUP_DIR ?= backups
BACKUP_FILE ?=
KEY ?= CTRL-ALT-SHIFT-F1
COMMAND ?= ACTIONBUTTON1
ACCOUNT ?=
ACCOUNT_ARG := $(if $(ACCOUNT),--account $(ACCOUNT),)
VERSION ?= $(shell git describe --tags --always --dirty 2>/dev/null || echo 0.1.0)
COMPANION_LDFLAGS := -s -w -X main.version=$(VERSION)
WINDOWS_LDFLAGS := $(COMPANION_LDFLAGS) -H=windowsgui

PROBE_ADDONS := TradePostProbe TPProbeDataA TPProbeDataB TPProbeDataC TPProbeDataD

.PHONY: help addon-install addon-update addon-uninstall ring-install ring-uninstall ring-write db-up db-down db-backup db-restore server-build server-run server-test companion-build companion-build-windows icon windows-icon release-windows companion-install companion-enroll companion-run companion-test go-lint probe-install probe-uninstall probe-show probe-bind probe-ring probe-meta probe-set probe-clear probe-reset probe-restore lint test check

help:
	@echo "TradePost"
	@echo
	@echo "  make addon-install          install TradePost + TradePost_Data"
	@echo
	@echo "  make addon-update           update the addon code only (keeps data)"
	@echo "  make addon-uninstall        remove the real addon"
	@echo "  make ring-install           generate COUNT LoadOnDemand ring slots"
	@echo "  make ring-uninstall         remove generated ring slots"
	@echo "  make ring-write             write one test slot (MARKET, ITEMS, SEQ)"
	@echo
	@echo "  make db-up / db-down        local Postgres for the server"
	@echo "  make db-backup              pg_dump the cluster Postgres (kubectl)"
	@echo "  make db-restore             restore BACKUP_FILE (CONFIRM is set)"
	@echo "  make server-run             run the API on :8080"
	@echo "  make server-test            go test the API"
	@echo "  make companion-build        build dist/tradepost (host platform)"
	@echo "  make companion-build-windows build dist/tradepost.exe"
	@echo "  make icon                   regenerate brand icons from the SVG source"
	@echo "  make windows-icon           embed the icon in the Windows executable"
	@echo "  make release-windows        package the Windows companion zip"
	@echo "  make companion-install      install addon + COUNT slots via tradepost"
	@echo "  make companion-enroll       enroll this machine with SERVER"
	@echo "  make companion-run          run tradepost + dashboard :8787"
	@echo
	@echo "  make probe-install          copy the probe addons into $(ADDONS)"
	@echo "  make probe-uninstall        remove the probe addons"
	@echo "  make probe-show             show the current TPD1 mailbox lines"
	@echo "  make probe-bind             write PAYLOAD to the bindings mailbox"
	@echo "  make probe-ring             rewrite LoadOnDemand slot SLOT with PAYLOAD"
	@echo "  make probe-meta             rewrite X-TP-Data in slot SLOT with PAYLOAD"
	@echo "  make probe-set              write a known-valid binding (KEY=COMMAND)"
	@echo "  make probe-clear            remove TPD1 lines from the bindings file"
	@echo "  make probe-reset            remove all probe/reserved binding lines"
	@echo "  make probe-restore          restore the newest bindings backup"
	@echo "  make go-lint                gofmt + go vet"
	@echo "  make test                   run the Python unit tests"
	@echo "  make check                  all local checks"
	@echo
	@echo "Variables: WOW_DIR=$(WOW_DIR) ACCOUNT=$(ACCOUNT) COUNT=$(COUNT) MARKET=$(MARKET) ITEMS=$(ITEMS) KEYS=$(KEYS) SLOT=$(SLOT)"

addon-install:
	@test -d "$(FOREVER)" || (echo "WoW Forever not found at $(FOREVER); set WOW_DIR" >&2; exit 1)
	@mkdir -p "$(ADDONS)"
	@rm -rf "$(ADDONS)/TradePost" "$(ADDONS)/TradePost_Data" "$(ADDONS)/TradePost_LiveData"
	@cp -R addon/TradePost "$(ADDONS)/TradePost"
	@cp -R data-addon/TradePost_Data "$(ADDONS)/TradePost_Data"
	@cp -R data-addon/TradePost_LiveData "$(ADDONS)/TradePost_LiveData"
	@echo "Installed TradePost into $(ADDONS)"
	@echo "Restart WoW, then /reload and /tradepost status."

ring-install:
	@$(PYTHON) tools/ring/gen_slots.py --wow "$(WOW_DIR)" --count $(COUNT) --force

ring-uninstall:
	@$(PYTHON) tools/ring/gen_slots.py --wow "$(WOW_DIR)" --count $(COUNT) --remove

ring-write:
	@$(PYTHON) tools/ring/write_slot.py --wow "$(WOW_DIR)" --count $(COUNT) --market "$(MARKET)" --seq $(SEQ) --items "$(ITEMS)" --write

db-up:
	@docker compose -f server/docker-compose.yml up -d
	@echo "Postgres on localhost:5432 (tradepost/tradepost)"

db-down:
	@docker compose -f server/docker-compose.yml down

db-backup:
	@NAMESPACE="$(DB_NAMESPACE)" POD="$(DB_POD)" DB_NAME="$(DB_NAME)" DB_USER="$(DB_USER)" \
	  BACKUP_DIR="$(BACKUP_DIR)" ./deploy/backup/backup.sh

db-restore:
	@test -n "$(BACKUP_FILE)" || (echo "set BACKUP_FILE=path/to/dump.sql.gz" >&2; exit 1)
	@CONFIRM=yes NAMESPACE="$(DB_NAMESPACE)" POD="$(DB_POD)" DB_NAME="$(DB_NAME)" DB_USER="$(DB_USER)" \
	  ./deploy/backup/restore.sh "$(BACKUP_FILE)"

server-build:
	@mkdir -p dist
	@cd server && go build -o ../dist/tradepostd ./cmd/tradepostd

server-run:
	@cd server && TRADEPOST_DATABASE_URL="$(DB_URL)" TRADEPOST_ADDR=":8080" go run ./cmd/tradepostd

server-test:
	@cd server && go test ./...

companion-build:
	@mkdir -p dist
	@cd companion && go build -trimpath -ldflags "$(COMPANION_LDFLAGS)" -o ../dist/tradepost ./cmd/tradepost

companion-build-windows:
	@mkdir -p dist
	@cd companion && CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build -trimpath -ldflags "$(WINDOWS_LDFLAGS)" -o ../dist/tradepost.exe ./cmd/tradepost

icon:
	@tools/assets/render_icon.sh
	@$(MAKE) windows-icon

windows-icon:
	@go run github.com/akavel/rsrc@latest -arch amd64 -ico assets/tradepost-icon.ico -o companion/cmd/tradepost/rsrc_windows_amd64.syso

release-windows: companion-build-windows
	@$(PYTHON) tools/release/package_windows.py --version "$(VERSION)" --binary dist/tradepost.exe

companion-install: companion-build
	@dist/tradepost install --source "$(CURDIR)" --wow "$(WOW_DIR)" --count $(COUNT)

companion-enroll: companion-build
	@dist/tradepost enroll --server "$(SERVER)" --wow "$(WOW_DIR)" --market "$(MARKET)" --count $(COUNT)

companion-run: companion-build
	@dist/tradepost run

companion-test:
	@cd companion && go test ./...

go-lint:
	@cd server && test -z "$$(gofmt -l .)" && go vet ./...
	@cd companion && test -z "$$(gofmt -l .)" && go vet ./...
	@cd companion && CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build ./...

addon-update:
	@test -d "$(FOREVER)" || (echo "WoW Forever not found at $(FOREVER); set WOW_DIR" >&2; exit 1)
	@rm -rf "$(ADDONS)/TradePost" "$(ADDONS)/TradePost_LiveData"
	@cp -R addon/TradePost "$(ADDONS)/TradePost"
	@cp -R data-addon/TradePost_LiveData "$(ADDONS)/TradePost_LiveData"
	@echo "Updated $(ADDONS)/TradePost and TradePost_LiveData (data addon untouched)"

addon-uninstall:
	@rm -rf "$(ADDONS)/TradePost" "$(ADDONS)/TradePost_Data" "$(ADDONS)/TradePost_LiveData"
	@echo "Removed TradePost"

probe-install:
	@test -d "$(FOREVER)" || (echo "WoW Forever not found at $(FOREVER); set WOW_DIR" >&2; exit 1)
	@mkdir -p "$(ADDONS)"
	@for addon in $(PROBE_ADDONS); do rm -rf "$(ADDONS)/$$addon"; done
	@for addon in $(PROBE_ADDONS); do cp -R "probe/$$addon" "$(ADDONS)/"; done
	@echo "Installed probe addons into $(ADDONS)"
	@echo "Restart WoW (new addons are only noticed at startup), then /reload."

probe-uninstall:
	@for addon in $(PROBE_ADDONS); do rm -rf "$(ADDONS)/$$addon"; done
	@echo "Removed probe addons from $(ADDONS)"

probe-show:
	@$(PYTHON) tools/probe/rewrite_bindings.py --wow "$(WOW_DIR)" $(ACCOUNT_ARG) --show

probe-bind:
	@$(PYTHON) tools/probe/rewrite_bindings.py --wow "$(WOW_DIR)" $(ACCOUNT_ARG) --payload "$(PAYLOAD)" --keys $(KEYS) --mode $(MODE) --chunk-size $(CHUNK_SIZE) --seq $(SEQ) --write

probe-ring:
	@$(PYTHON) tools/probe/write_slot.py --wow "$(WOW_DIR)" --slot "$(SLOT)" --payload "$(PAYLOAD)" --write

probe-meta:
	@$(PYTHON) tools/probe/write_toc.py --wow "$(WOW_DIR)" --addon "TPProbeData$(SLOT)" --payload "$(PAYLOAD)" --write

probe-set:
	@$(PYTHON) tools/probe/set_binding.py --wow "$(WOW_DIR)" $(ACCOUNT_ARG) --key "$(KEY)" --command "$(COMMAND)" --write

probe-reset:
	@$(PYTHON) tools/probe/reset_probe.py --wow "$(WOW_DIR)" $(ACCOUNT_ARG) --write

probe-clear:
	@$(PYTHON) tools/probe/rewrite_bindings.py --wow "$(WOW_DIR)" $(ACCOUNT_ARG) --clear --write

probe-restore:
	@$(PYTHON) tools/probe/rewrite_bindings.py --wow "$(WOW_DIR)" $(ACCOUNT_ARG) --restore

lint:
	@$(PYTHON) -m py_compile tools/*/*.py
	@if command -v luac5.1 >/dev/null 2>&1; then luac5.1 -p probe/*/*.lua addon/*/*.lua data-addon/*/*.lua; else luac -p probe/*/*.lua addon/*/*.lua data-addon/*/*.lua; fi
	@echo "syntax ok"

test:
	@$(PYTHON) -m unittest discover -s tools/probe -p 'test_*.py' -v

check: lint test go-lint server-test companion-test
