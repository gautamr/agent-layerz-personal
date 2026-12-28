#!/usr/bin/env bash
# How far a project and this skill have drifted from each other and from the world.
#
#   flutter-freshness.sh DIR
#
# Offline part (always): the project's pinned Flutter, Dart SDK constraints, Android targetSdk,
# AGP, Gradle and Kotlin, and the resolved versions of its direct dependencies (pubspec.lock),
# compared with this skill's baseline in references/sources.md §2. It prints where the project is
# behind the baseline and where the project is AHEAD of it: the second case means the skill is
# stale and is itself a lesson (references/learning-loop.md §3).
#
# Network part, only with GR_FLUTTER_ALLOW_NETWORK=1: for every direct dependency and every
# package the baseline names, the latest version, whether pub.dev marks it discontinued (and the
# replacement) from https://pub.dev/api/packages/<name> and /options. Only public package names
# are sent; no project file leaves the machine.
#
# Output: SKILL BASELINE, PROJECT, DRIFT (behind / ahead / major-behind), and with the network,
# PUB.DEV (latest, discontinued). Exit 0 with a report, 2 for bad input.
set -euo pipefail
here=$(cd -P "$(dirname "$0")" && pwd -P)
[ $# -eq 1 ] || { echo "usage: flutter-freshness.sh DIR" >&2; exit 2; }
d="$1"
case "$d" in -*) echo "flutter-freshness: options are not accepted; give one project folder." >&2; exit 2 ;; esac
case "$d" in *://*) echo "flutter-freshness: give a local folder, not a URL." >&2; exit 2 ;; esac
[ -d "$d" ] && [ -r "$d" ] || { echo "flutter-freshness: cannot read the folder given." >&2; exit 2; }
net="${GR_FLUTTER_ALLOW_NETWORK:-0}"
case "$net" in 0|1) ;; *) echo "flutter-freshness: GR_FLUTTER_ALLOW_NETWORK must be 0 or 1." >&2; exit 2 ;; esac
command -v python3 >/dev/null 2>&1 || { echo "flutter-freshness: needs python3." >&2; exit 2; }
exec python3 -I "$here/lib/freshness.py" "$(cd -P "$d" && pwd -P)" "$here/../references/sources.md" "$net"
