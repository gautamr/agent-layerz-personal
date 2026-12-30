#!/usr/bin/env bash
# Static audit of a Flutter app or Dart workspace: packages and pins, analysis options, Android
# Gradle and manifest settings (Play target level, signing, cleartext, backup, exported components,
# foreground-service types, App Links, policy-restricted permissions, 16 KB native alignment),
# secrets, architecture boundaries, generated-token drift, tests and CI, and a signal index of code
# patterns for the reading passes to confirm or dismiss.
#
#   flutter-audit.sh DIR [APK_OR_AAB]
#
# DIR is the repository or app folder (a pub workspace root is best). The optional APK or AAB is
# a built artefact whose 64-bit native libraries (engine and plugins) are checked for 16 KB ELF
# and zip alignment.
#
# Settings (environment):
#   GR_FLUTTER_SIGNAL_LIMIT   locations printed per signal (default 8, at most 50)
#
# Read-only and offline: python3 parses the files and never runs flutter, dart, gradle, git or
# anything else from the project, so it is safe on code nobody has reviewed. `.env` files are
# never opened. Secret-looking values are printed redacted (first four characters and length).
#
# Output: FINDINGS (check ID, severity, location, message), SIGNALS (pattern counts with
# locations: candidates, not findings), INVENTORY (packages, Android toolchain, stack, tests, CI)
# and NOT CHECKED. IDs match references/smells.md. Exit 0 with a report, 2 for bad input.
set -euo pipefail
here=$(cd -P "$(dirname "$0")" && pwd -P)
[ $# -ge 1 ] && [ $# -le 2 ] || { echo "usage: flutter-audit.sh DIR [APK_OR_AAB]" >&2; exit 2; }
d="$1"
art="${2:-}"
case "$d" in -*) echo "flutter-audit: options are not accepted; give one project folder." >&2; exit 2 ;; esac
case "$d" in *://*) echo "flutter-audit: give a local folder, not a URL." >&2; exit 2 ;; esac
[ -d "$d" ] && [ -r "$d" ] || { echo "flutter-audit: cannot read the folder given." >&2; exit 2; }
if [ -n "$art" ]; then
  case "$art" in -*|*://*) echo "flutter-audit: the second argument must be a local .apk or .aab file." >&2; exit 2 ;; esac
  case "$art" in *.apk|*.aab) ;; *) echo "flutter-audit: the second argument must be a local .apk or .aab file." >&2; exit 2 ;; esac
  [ -f "$art" ] && [ -r "$art" ] || { echo "flutter-audit: cannot read the artefact given." >&2; exit 2; }
  art="$(cd -P "$(dirname "$art")" && pwd -P)/$(basename "$art")"
fi
limit="${GR_FLUTTER_SIGNAL_LIMIT:-8}"
printf '%s' "$limit" | grep -Eq '^[0-9]{1,2}$' && [ "$limit" -ge 1 ] && [ "$limit" -le 50 ] \
  || { echo "flutter-audit: GR_FLUTTER_SIGNAL_LIMIT must be a number from 1 to 50." >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "flutter-audit: needs python3." >&2; exit 2; }
root="$(cd -P "$d" && pwd -P)"
exec python3 -I "$here/lib/flutter_audit.py" "$root" "$limit" "$art"
