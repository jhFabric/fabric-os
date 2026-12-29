# Fabric OS :: install the system into DESTDIR (the PKGBUILD's package()).
#
#   make install DESTDIR=/tmp/root     everything under /tmp/root/usr and /etc
#   make install-plugin P=weather DESTDIR=…   one plugin (package fabric-plugin-<id>)
#   make check                         syntax checks; shellcheck and qmllint when installed
#
# One folder of the repository per destination:
#   bin/      -> /usr/bin               commands (fabric-*)
#   libexec/  -> /usr/lib/fabric        helpers that are not commands (root helper)
#   shell/    -> /usr/share/fabric/shell; /etc/xdg/quickshell/fabric links to it
#   share/    -> /usr/share/fabric      defaults the system reads at run time
#                    (share/python: modules for plugins written in Python,
#                    such as fabric_legend, the legend for GTK apps)
#   share/{applications,icons} -> /usr/share/{applications,icons/hicolor/scalable/apps}
#                    (applications/ also holds hyprland-mimeapps.list, the default apps)
#   skel/     -> /etc/skel              stubs a new user's home starts with
#                    (share/logind and share/sudoers: fabric-setup's modules
#                    power, splash and snapshots place them in /etc)
#   system/   -> /usr/lib/systemd/..., /etc/profile.d,
#                /usr/share/libalpm/hooks
#   share/initcpio -> /usr/share/fabric/initcpio, not /usr/lib/initcpio:
#                fabric-setup places the hooks in /etc/initcpio
#                (libexec/fabric-initcpio-sync), so an update rebuilds the
#                boot images only when a hook changed
#   docs/     -> /usr/share/doc/fabric-os
#   plugins/<id>/ -> /usr/share/fabric/plugins/<id>; its bin/, applications/
#                    and hicolor/ go where the core's do, nautilus/ to
#                    nautilus-python's extensions, dbus/ to D-Bus's session
#                    services
# contrib/, vm/ and pkg/ are not installed.

QMLLINT ?= /usr/lib/qt6/bin/qmllint
PREFIX  ?= /usr
DESTDIR ?=
USR      = $(DESTDIR)$(PREFIX)
SHARE    = $(USR)/share/fabric
DATA     = config hypr bash themes plymouth mkinitcpio initcpio logind sudoers quickshell keys python sh

# The login screen is the package fabric-greeter (install-greeter).
GREETER  = libexec/fabric-greeter libexec/fabric-greeter-sessions

# The catalogue the root helper and every account read. OUT and PLUGINS let
# the tests build it with this same rule.
PLUGINS ?= plugins
define PLUGIN_INDEX
jq -s 'map({key: .id, value: {name, tier: (.tier // "addon"), fromCore: (.fromCore // false), installOnUpdate: (.installOnUpdate // false), requires: (.requires // []), renamedFrom: (.renamedFrom // []), description, offer: (if .offer then . as $$p | def path($$ids): {items: [.items[] | select(.id == $$ids[0]) | . as $$row | del(.items) + (if ($$ids | length) > 1 then ($$row | path($$ids[1:])) else {items: [{id: "install", label: "Install", icon: "󰇚", description: $$p.offer, action: ("fabric-dialog fabric-plugin act on " + $$p.id)}]} end)]}; (.menu | path($$p.setup.menu / ".")) else null end)} | del(.offer | nulls)}) | from_entries' $(PLUGINS)/*/plugin.json
endef

.PHONY: install install-greeter install-plugin plugin-index check

plugin-index:
	@test -n "$(OUT)" || { echo "make plugin-index OUT=<file> [PLUGINS=<folder>]"; exit 1; }
	@$(PLUGIN_INDEX) >$(OUT)

install:
	install -Dm755 -t $(USR)/bin bin/fabric-*
	install -Dm755 -t $(USR)/lib/fabric $(filter-out $(GREETER),$(wildcard libexec/*))
	install -d $(SHARE)
	cp -r --no-preserve=ownership shell $(SHARE)/shell
	rm $(SHARE)/shell/greeter.qml
	for d in $(DATA); do cp -r --no-preserve=ownership share/$$d $(SHARE)/$$d; done
	find $(SHARE) -name "*.pyc" -delete
	find $(SHARE) -type d -name __pycache__ -empty -delete
	find $(SHARE) -type d -exec chmod 755 {} +
	find $(SHARE) -type f -exec chmod 644 {} +
	chmod 755 $(SHARE)/plymouth/make-images.py
	$(PLUGIN_INDEX) >$(SHARE)/plugin-index.json
	chmod 644 $(SHARE)/plugin-index.json
	install -d $(DESTDIR)/etc/xdg/quickshell
	ln -sfn $(PREFIX)/share/fabric/shell $(DESTDIR)/etc/xdg/quickshell/fabric
	$(if $(wildcard share/applications/*.desktop),install -Dm644 -t $(USR)/share/applications share/applications/*.desktop)
	install -Dm644 share/applications/fabric-mimeapps.list $(USR)/share/applications/fabric-mimeapps.list
	install -Dm644 -t $(USR)/share/wayland-sessions share/wayland-sessions/fabric.desktop
	$(if $(wildcard share/icons/*.svg),install -Dm644 -t $(USR)/share/icons/hicolor/scalable/apps share/icons/*.svg)
	install -Dm644 -t $(USR)/lib/systemd/system system/systemd/*.service
	install -Dm644 -t $(USR)/lib/systemd/user system/systemd-user/*.service system/systemd-user/*.timer system/systemd-user/*.target
	install -Dm644 -t $(USR)/share/libalpm/hooks system/libalpm-hooks/*.hook
	install -Dm644 -t $(DESTDIR)/etc/profile.d system/profile.d/*.sh
	install -Dm644 -t $(USR)/share/doc/fabric-os docs/*.md CHANGELOG.md
	install -Dm644 -t $(USR)/share/doc/fabric-os/adr docs/adr/*.md
	install -Dm644 -t $(USR)/share/doc/fabric-os/internals docs/internals/*.md
	python3 docs/gen-reference.py . $(USR)/share/doc/fabric-os
	install -d $(USR)/share/doc/fabric-os/wiki
	cp -r --no-preserve=ownership docs/wiki/OS docs/wiki/Philosophy $(USR)/share/doc/fabric-os/wiki/
	python3 docs/wiki/gen-plugin-pages.py . $(USR)/share/doc/fabric-os/wiki/OS/Fabric-Plugins
	find $(USR)/share/doc/fabric-os -type d -exec chmod 755 {} +
	find $(USR)/share/doc/fabric-os -type f -exec chmod 644 {} +
	install -Dm644 LICENSE $(USR)/share/licenses/fabric-os/LICENSE

install-greeter:
	install -Dm755 -t $(USR)/lib/fabric $(GREETER)
	install -Dm644 -t $(SHARE)/greetd share/greetd/*
	install -Dm644 -t $(SHARE)/shell shell/greeter.qml
	install -Dm644 LICENSE $(USR)/share/licenses/fabric-greeter/LICENSE

PLUGIN = plugins/$(P)
install-plugin:
	@test -n "$(P)" -a -f $(PLUGIN)/plugin.json || { echo "make install-plugin P=<id>: no plugins/$(P)/plugin.json"; exit 1; }
	install -d $(SHARE)/plugins/$(P)
	find $(PLUGIN) -maxdepth 1 -type f -exec install -m644 -t $(SHARE)/plugins/$(P) {} +
	if [ -n "$$(ls -A $(PLUGIN)/bin 2>/dev/null)" ]; then install -Dm755 -t $(USR)/bin $(PLUGIN)/bin/*; fi
	if [ -n "$$(ls -A $(PLUGIN)/applications 2>/dev/null)" ]; then install -Dm644 -t $(USR)/share/applications $(PLUGIN)/applications/*.desktop; fi
	if [ -n "$$(ls -A $(PLUGIN)/hicolor 2>/dev/null)" ]; then install -Dm644 -t $(USR)/share/icons/hicolor/scalable/apps $(PLUGIN)/hicolor/*.svg; fi
	if [ -n "$$(ls -A $(PLUGIN)/nautilus 2>/dev/null)" ]; then install -Dm644 -t $(USR)/share/nautilus-python/extensions $(PLUGIN)/nautilus/*.py; fi
	if [ -n "$$(ls -A $(PLUGIN)/dbus 2>/dev/null)" ]; then install -Dm644 -t $(USR)/share/dbus-1/services $(PLUGIN)/dbus/*.service; fi

check:
	@python3 tests/plugin-schema.py
	@for f in plugins/*/plugin.json; do jq -e '((.tier // "addon") | IN("core", "addon")) and (.installOnUpdate == null or .installOnUpdate == false or (.installOnUpdate == true and .tier == "core"))' $$f >/dev/null || { echo "$$f: tier is core or addon (ADR 0010)"; exit 1; }; \
	  for r in $$(jq -r '.requires // [] | .[]' $$f); do [ -f plugins/$$r/plugin.json ] || { echo "$$f: requires unknown plugin $$r"; exit 1; }; done; \
	  h=$$(jq -r '.hypr // empty' $$f); [ -z "$$h" ] || [ -f "$$(dirname $$f)/$$h" ] || { echo "$$f: hypr file $$h missing"; exit 1; }; \
	  jq -e '(.setup != null) or ([.. | objects | select(.needsSetup)] | length == 0)' $$f >/dev/null || { echo "$$f: needsSetup needs a setup"; exit 1; }; done
	@jq -es 'map(.id) as $$ids | [.[].renamedFrom // [] | .[]] as $$old | ($$old | length) == ($$old | unique | length) and ($$ids - $$old) == $$ids and all(.[]; (.package.replaces // []) as $$r | all(.renamedFrom // [] | .[]; . as $$o | ($$o | test("^[a-z0-9][a-z0-9-]{0,39}$$")) and ($$r | index("fabric-plugin-" + $$o)) != null))' \
	  plugins/*/plugin.json >/dev/null || { echo "renamedFrom: former ids are unique, no longer in use and named in package.replaces"; exit 1; }
	@for d in plugins/*/; do id=$$(basename $$d); \
	  [ "$$(jq -r .id $$d/plugin.json)" = "$$id" ] || { echo "$$d: plugin.json id is not $$id"; exit 1; }; done
	@for f in bin/* libexec/* install.sh pkg/build.sh pkg/extras.sh pkg/publish.sh pkg/publish-quickshell.sh contrib/*/* $(wildcard plugins/*/bin/*); do \
	  case "$$(head -1 $$f)" in *bash*|*/sh*) bash -n $$f || exit 1;; esac; done
	@if command -v shellcheck >/dev/null; then \
	  shellcheck -S warning share/sh/*.sh $$(grep -lE '^#!.*(bash|/sh)' bin/* libexec/* install.sh tests/*.sh pkg/build.sh pkg/extras.sh pkg/publish.sh pkg/publish-quickshell.sh contrib/*/* vm/*.sh $(wildcard plugins/*/bin/*)); \
	  else echo "shellcheck missing: sudo pacman -S shellcheck (ADR 0007)"; exit 1; fi
	@FABRIC_SH=share/sh bash tests/fabric-sh.sh
	@python3 tests/help.py
	@bash tests/agents.sh
	@bash tests/update.sh
	@bash tests/quickshell.sh
	@fakeroot bash tests/publish.sh
	@bash tests/packages.sh
	@python3 tests/welcome.py
	@python3 tests/settings.py
	@python3 tests/install-prerequisites.py
	@python3 tests/fabric-setup-repo.py
	@python3 tests/fabric-setup-modules.py
	@python3 tests/repo-sync-real.py
	@FABRIC_SH=share/sh bash tests/plugin-adopt.sh
	@python3 tests/keybindings.py
	@python3 tests/theme.py
	@python3 -B tests/vm-graphics.py
	@python3 tests/session.py
	@python3 tests/lock.py
	@python3 tests/lock-hold.py
	@python3 tests/handover.py
	@python3 tests/monitor.py
	@python3 tests/network.py
	@dbus-run-session -- python3 tests/bluetooth-agent.py
	@bash tests/users.sh
	@python3 tests/nvidia-resume.py
	@dbus-run-session -- python3 tests/sleep-bus.py
	@python3 tests/config.py
	@python3 tests/config-check.py
	@python3 tests/names.py
	@python3 tests/docs.py
	@python3 tests/core-parts.py
	@python3 tests/greeter-sessions.py
	@python3 tests/bar.py
	@python3 tests/toggles.py
	@python3 tests/plugins.py
	@bash tests/backups.sh
	@python3 tests/directory-umask.py
	@if [ -x $(QMLLINT) ]; then \
	  for f in $$(find shell plugins -name '*.qml'); do \
	    $(QMLLINT) -I shell $$f >/dev/null 2>&1 || { $(QMLLINT) -I shell $$f 2>&1 | grep -E '^Error' ; echo "qmllint: $$f"; exit 1; }; done; \
	  else echo "qmllint missing at $(QMLLINT): sudo pacman -S qt6-declarative (ADR 0007)"; exit 1; fi
	@echo "check: ok"
