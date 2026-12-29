# signed_lib.sh – sourced by build_ai.sh and build_listener.sh.
# The package can carry ready-built helper programs in Console/signed/, signed with IYLAV's Apple Developer ID and
# checked by Apple (helpers_sign.sh makes them). They are used only when all of this is true; else the helper is built here:
#   - made from exactly the source file in this package (signed/SHAS: "<name> <SHA-256 of the source>")
#   - the signature is whole and belongs to IYLAV's own Apple team (signed/TEAM)
#   - built for this Mac's processor
#   signed_ok NAME SOURCE PROGRAM [EXECUTABLE]
SG="$(cd "$(dirname "$0")/.." && pwd)/signed"
signed_ok() {
  [ -e "$3" ] && [ -s "$SG/TEAM" ] && [ -s "$SG/SHAS" ] || return 1
  sg_t=$(tr -d ' \r\n' < "$SG/TEAM"); case "$sg_t" in ""|*[!A-Z0-9]*) return 1 ;; esac
  sg_s=$(shasum -a 256 "$2" | cut -d' ' -f1)
  grep -qx "$1 $sg_s" "$SG/SHAS" || return 1
  file -b "${4:-$3}" | grep -q "$(uname -m)" || return 1
  /usr/bin/codesign --verify --strict -R="anchor apple generic and certificate leaf[subject.OU] = \"$sg_t\"" "$3" 2>/dev/null
}
