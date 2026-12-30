#!/usr/bin/env bash
# Generate typed Dart design tokens from W3C Design Tokens (DTCG 2025.10) JSON files, such as an
# export of Figma variables.
#
#   tokens-dart.sh --out lib/src/tokens/tokens.g.dart [--mode light=light.json --mode dark=dark.json]
#                  [--prefix App] [--rem 16] [--material material_ui|framework] [--check] core.json [more.json ...]
#
# Base files merge in order (later wins). Each --mode file merges over the base to give one token
# set per mode, and every mode must define the same tokens. Aliases ("{color.brand.500}") resolve
# per mode. A token whose value differs between modes becomes a field of a ThemeExtension class
# (`<Prefix><Group>Theme`, one const instance per mode, with copyWith and lerp); every other token
# becomes a `static const` of `abstract final class <Prefix><Group>Tokens`. The top-level group
# names the class, the rest of the path the member (`spacing.inset.md` -> AppSpacingTokens.insetMd).
#
# Types generated: color (hex, srgb and display-p3 objects; other spaces through their hex
# fallback), dimension (px, rem), number, duration, fontWeight, fontFamily, cubicBezier,
# typography, shadow (not inset), border. Others (gradient, strokeStyle, transition) are reported
# and skipped, never guessed. Errors (unknown alias, alias cycle, modes that disagree, a name that
# maps twice) exit 1 and write nothing.
#
# --check writes nothing and exits 1 when the file on disk differs from what would be generated:
# run it in CI so that token files and Dart code cannot drift.
#
# Offline, standard-library python3 only; reads only the files named and writes only --out.
set -euo pipefail
here=$(cd -P "$(dirname "$0")" && pwd -P)
[ $# -ge 1 ] || { echo "usage: tokens-dart.sh --out FILE.dart [--mode name=file.json ...] [--prefix App] [--rem 16] [--check] tokens.json ..." >&2; exit 2; }
for arg in "$@"; do
  case "$arg" in *://*) echo "tokens-dart: give local files, not URLs." >&2; exit 2 ;; esac
done
command -v python3 >/dev/null 2>&1 || { echo "tokens-dart: needs python3." >&2; exit 2; }
exec python3 -I "$here/lib/tokens_dart.py" "$@"
