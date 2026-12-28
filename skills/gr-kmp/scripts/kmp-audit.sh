#!/usr/bin/env bash
# Static audit of a Kotlin Multiplatform / Compose Multiplatform repository: Gradle toolchain,
# version catalog, plugins (AGP 9 built-in Kotlin, the KMP Android library plugin, kapt), dynamic
# and snapshot versions, repositories, locking, deprecated and paid libraries, module boundaries,
# the Android app (Play target level, signing, R8, secrets in build config, environments) and its
# manifest (cleartext, backup, exported components, foreground-service types, App Links,
# policy-restricted permissions), 16 KB alignment of native libraries, the iOS app (usage strings
# for APIs the code uses, privacy manifest), secrets, generated-token drift, tests per module and
# per target, CI, and a signal index of Kotlin and Compose patterns for the reading passes.
#
#   kmp-audit.sh DIR [APK_OR_AAB]
#
# DIR is the Gradle build root (the folder with settings.gradle.kts). The optional APK or AAB is a
# built artefact whose 64-bit native libraries are checked for 16 KB ELF and zip alignment.
#
# Settings (environment):
#   GR_KMP_SIGNAL_LIMIT   locations printed per signal (default 8, at most 50)
#
# Read-only and offline: python3 parses the files and never runs Gradle, Kotlin, Xcode, git or
# anything else from the project, so it is safe on code nobody has reviewed. `.env` files and
# local.properties are never opened. Secret-looking values are printed redacted.
#
# Output: FINDINGS (check ID, severity, location, message), SIGNALS (candidates, not findings),
# INVENTORY and NOT CHECKED. IDs match references/smells.md. Exit 0 with a report, 2 for bad input.
set -euo pipefail
here=$(cd -P "$(dirname "$0")" && pwd -P)
[ $# -ge 1 ] && [ $# -le 2 ] || { echo "usage: kmp-audit.sh DIR [APK_OR_AAB]" >&2; exit 2; }
d="$1"
art="${2:-}"
case "$d" in -*) echo "kmp-audit: options are not accepted; give one project folder." >&2; exit 2 ;; esac
case "$d" in *://*) echo "kmp-audit: give a local folder, not a URL." >&2; exit 2 ;; esac
[ -d "$d" ] && [ -r "$d" ] || { echo "kmp-audit: cannot read the folder given." >&2; exit 2; }
if [ -n "$art" ]; then
  case "$art" in -*|*://*) echo "kmp-audit: the second argument must be a local .apk or .aab file." >&2; exit 2 ;; esac
  case "$art" in *.apk|*.aab) ;; *) echo "kmp-audit: the second argument must be a local .apk or .aab file." >&2; exit 2 ;; esac
  [ -f "$art" ] && [ -r "$art" ] || { echo "kmp-audit: cannot read the artefact given." >&2; exit 2; }
  art="$(cd -P "$(dirname "$art")" && pwd -P)/$(basename "$art")"
fi
limit="${GR_KMP_SIGNAL_LIMIT:-8}"
printf '%s' "$limit" | grep -Eq '^[0-9]{1,2}$' && [ "$limit" -ge 1 ] && [ "$limit" -le 50 ] \
  || { echo "kmp-audit: GR_KMP_SIGNAL_LIMIT must be a number from 1 to 50." >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "kmp-audit: needs python3." >&2; exit 2; }
root="$(cd -P "$d" && pwd -P)"
exec python3 -I "$here/lib/kmp_audit.py" "$root" "$limit" "$art"
