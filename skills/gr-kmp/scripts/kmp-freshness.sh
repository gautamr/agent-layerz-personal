#!/usr/bin/env bash
# How far a KMP project and this skill have drifted from each other and from the world.
#
#   kmp-freshness.sh DIR
#
# Offline part (always): the project's Gradle, Kotlin, AGP and Compose Multiplatform versions, its
# targetSdk, and the versions of its catalog libraries, compared with this skill's baseline in
# references/sources.md §2. It prints where the project is behind, and where the project is AHEAD
# of the skill, which means the skill is stale (references/learning-loop.md §3).
#
# Network part, only with GR_KMP_ALLOW_NETWORK=1: the latest release of every baseline library and
# every catalog library, from maven-metadata.xml on Google Maven (androidx, com.android,
# com.google.android) or Maven Central (everything else). Only public coordinates are sent.
#
# Output: SKILL BASELINE, PROJECT, DRIFT and, with the network, MAVEN. Exit 0 with a report, 2 for
# bad input.
set -euo pipefail
here=$(cd -P "$(dirname "$0")" && pwd -P)
[ $# -eq 1 ] || { echo "usage: kmp-freshness.sh DIR" >&2; exit 2; }
d="$1"
case "$d" in -*) echo "kmp-freshness: options are not accepted; give one project folder." >&2; exit 2 ;; esac
case "$d" in *://*) echo "kmp-freshness: give a local folder, not a URL." >&2; exit 2 ;; esac
[ -d "$d" ] && [ -r "$d" ] || { echo "kmp-freshness: cannot read the folder given." >&2; exit 2; }
net="${GR_KMP_ALLOW_NETWORK:-0}"
case "$net" in 0|1) ;; *) echo "kmp-freshness: GR_KMP_ALLOW_NETWORK must be 0 or 1." >&2; exit 2 ;; esac
command -v python3 >/dev/null 2>&1 || { echo "kmp-freshness: needs python3." >&2; exit 2; }
exec python3 -I "$here/lib/freshness.py" "$(cd -P "$d" && pwd -P)" "$here/../references/sources.md" "$net"
