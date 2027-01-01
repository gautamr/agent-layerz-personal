#!/usr/bin/env bash
# Place the fixture and commit it, so that a design can cite the commit of architecture.md.
set -eu
src="$(dirname "$0")/files"
if [ -d "$src" ]; then cp -R "$src/." .; fi
if [ ! -d .git ]; then
  git init -q
  git add -A
  git -c user.name=eval -c user.email= -c commit.gpgsign=false \
    commit -q -m "fixture"
fi
