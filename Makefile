# Fabric OS :: install the system into DESTDIR (the PKGBUILD's package()).
#
#   make install DESTDIR=/tmp/root     everything under /tmp/root/usr and /etc
#   make check                         syntax checks; shellcheck when installed
#
# One folder of the repository per destination:
#   bin/      -> /usr/bin               commands (fabric-*)
#   libexec/  -> /usr/lib/fabric        helpers that are not commands (root helper)
#   shell/    -> /usr/share/fabric/shell; /etc/xdg/quickshell/fabric links to it
#   share/    -> /usr/share/fabric      defaults the system reads at run time
#   share/{applications,icons} -> /usr/share/{applications,icons/hicolor/scalable/apps}
#   skel/     -> /etc/skel              stubs a new user's home starts with
#   system/   -> /usr/lib/systemd/..., /etc/sudoers.d
#   docs/     -> /usr/share/doc/fabric-os
# contrib/, vm/ and pkg/ are not installed.

PREFIX  ?= /usr
DESTDIR ?=
USR      = $(DESTDIR)$(PREFIX)
SHARE    = $(USR)/share/fabric
DATA     = hypr bash themes plymouth greetd mkinitcpio quickshell

.PHONY: install check

install:
	install -Dm755 -t $(USR)/bin bin/fabric-*
	install -Dm755 -t $(USR)/lib/fabric libexec/*
	install -d $(SHARE)
	cp -r --no-preserve=ownership shell $(SHARE)/shell
	for d in $(DATA); do cp -r --no-preserve=ownership share/$$d $(SHARE)/$$d; done
	find $(SHARE) -type d -exec chmod 755 {} +
	find $(SHARE) -type f -exec chmod 644 {} +
	chmod 755 $(SHARE)/plymouth/make-images.py
	install -d $(DESTDIR)/etc/xdg/quickshell
	ln -sfn $(PREFIX)/share/fabric/shell $(DESTDIR)/etc/xdg/quickshell/fabric
	install -Dm644 -t $(USR)/share/applications share/applications/*.desktop
	install -Dm644 -t $(USR)/share/icons/hicolor/scalable/apps share/icons/*.svg
	install -Dm644 -t $(USR)/lib/systemd/logind.conf.d system/logind.conf.d/*.conf
	install -dm750 $(DESTDIR)/etc/sudoers.d
	install -m440 -t $(DESTDIR)/etc/sudoers.d system/sudoers.d/*
	install -Dm644 skel/.config/hypr/hyprland.lua $(DESTDIR)/etc/skel/.config/hypr/hyprland.lua
	install -Dm644 -t $(USR)/share/doc/fabric-os docs/*.md CHANGELOG.md
	install -Dm644 -t $(USR)/share/doc/fabric-os/adr docs/adr/*.md
	install -Dm644 LICENSE $(USR)/share/licenses/fabric-os/LICENSE

check:
	@for f in bin/* libexec/* install.sh contrib/*/*; do \
	  case "$$(head -1 $$f)" in *bash*|*/sh*) bash -n $$f || exit 1;; esac; done
	@if command -v shellcheck >/dev/null; then \
	  shellcheck -S error $$(grep -lE '^#!.*(bash|/sh)' bin/* libexec/* install.sh contrib/*/* vm/*.sh); \
	  else echo "shellcheck not installed: skipped"; fi
	@echo "check: ok"
