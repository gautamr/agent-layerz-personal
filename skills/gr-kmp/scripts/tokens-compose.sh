#!/usr/bin/env bash
# Generate typed Kotlin design tokens for Compose (Jetpack and Compose Multiplatform) from W3C
# Design Tokens (DTCG 2025.10) JSON files, such as an export of Figma variables.
#
#   tokens-compose.sh --out designsystem/src/commonMain/kotlin/.../Tokens.kt \
#                     --package com.example.designsystem.tokens \
#                     [--mode light=light.json --mode dark=dark.json] [--prefix App] [--rem 16] \
#                     [--check] core.json [more.json ...]
#
# Base files merge in order (later wins). Each --mode file merges over the base to give one token
# set per mode, and every mode must define the same tokens. Aliases ("{color.brand.500}") resolve
# per mode. Tokens that differ between modes become properties of an @Immutable data class
# (`<Prefix><Group>Theme`) with one instance per mode, provided by `<Prefix>TokenTheme(mode)`
# through a staticCompositionLocalOf and read as `<Prefix>Tokens.<group>Theme`; every other token
# is a property of `object <Prefix><Group>Tokens`. A name that starts with a digit or is a Kotlin
# keyword is prefixed with its group (`space.4` -> AppSpaceTokens.space4).
#
# Types: color (hex, srgb and display-p3 objects; others through their hex fallback) -> Color;
# dimension (px, rem) -> Dp; number -> Float; duration -> kotlin.time.Duration; fontWeight ->
# FontWeight (any 1..1000); fontFamily -> String; cubicBezier -> CubicBezierEasing; typography ->
# TextStyle (sizes in sp, numeric line height in em) plus a `<name>FontFamily` String constant,
# because Compose font families are resources; shadow -> List<<Prefix>Shadow> (a generated data
# class, inset kept); border -> BorderStroke. gradient, strokeStyle and transition are reported
# and skipped. Errors (unknown alias, alias cycle, modes that disagree, a name that maps twice)
# exit 1 and write nothing.
#
# --check writes nothing and exits 1 when the file on disk differs from what would be generated.
#
# Offline, standard-library python3 only; reads only the files named and writes only --out.
set -euo pipefail
here=$(cd -P "$(dirname "$0")" && pwd -P)
[ $# -ge 1 ] || { echo "usage: tokens-compose.sh --out FILE.kt --package PKG [--mode name=file.json ...] [--prefix App] [--rem 16] [--check] tokens.json ..." >&2; exit 2; }
for arg in "$@"; do
  case "$arg" in *://*) echo "tokens-compose: give local files, not URLs." >&2; exit 2 ;; esac
done
command -v python3 >/dev/null 2>&1 || { echo "tokens-compose: needs python3." >&2; exit 2; }
exec python3 -I "$here/lib/tokens_kotlin.py" "$@"
