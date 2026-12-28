#!/usr/bin/env bash
# Two builds of one commit are the same files (acceptance H4). Not part of
# `make check`: makepkg refuses root and needs base-devel. check.yml runs it.
set -eu
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
umask 022; pkg/build.sh "$T/a" agents
sleep 2; umask 077; pkg/build.sh "$T/b" agents
for f in "$T"/a/*; do
  cmp "$f" "$T/b/${f##*/}" || { diff <(bsdtar -xOf "$f" .BUILDINFO) <(bsdtar -xOf "$T/b/${f##*/}" .BUILDINFO); echo "not reproducible: ${f##*/}"; exit 1; }
done
echo "reproducible: ok"
