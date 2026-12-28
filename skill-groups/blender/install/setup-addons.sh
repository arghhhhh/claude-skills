#!/usr/bin/env bash
# Install + enable both Blender MCP add-ons at the pinned versions, idempotently.
#   - Official Blender Lab "MCP" extension, built from the pinned git SHA → port 9876
#   - ahujasid "MCP for Blender" add-on (PyPI blender-mcp, pinned)       → port 9878
#   - mcp_port_split.py startup script (moves the legacy add-on off 9876)
#   - Preferences: Allow Online Access ON (official add-on refuses to auto-start without it),
#     legacy add-on telemetry OFF.
# Blender must be CLOSED: a running Blender rewrites userpref.blend on quit and undoes this.
# Usage: bash setup-addons.sh [path/to/blender]
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MANIFEST="$HERE/../manifest.json"

find_blender() {
  if [ -n "${1:-}" ]; then echo "$1"; return; fi
  if command -v blender >/dev/null 2>&1; then command -v blender; return; fi
  local c
  for c in "/c/Program Files/Blender Foundation"/Blender*/blender.exe \
           "/Applications/Blender.app/Contents/MacOS/Blender"; do
    [ -x "$c" ] && last="$c"
  done
  [ -n "${last:-}" ] && { echo "$last"; return; }
  return 1
}
BLENDER="$(find_blender "${1:-}")" || { echo "✗ Blender not found — pass its path as the first argument" >&2; exit 1; }
echo "▸ Blender: $BLENDER ($("$BLENDER" --version 2>/dev/null | head -1))"

if { command -v tasklist >/dev/null 2>&1 && tasklist 2>/dev/null | grep -qi '^blender.exe'; } \
   || { command -v pgrep >/dev/null 2>&1 && pgrep -xi blender >/dev/null 2>&1; }; then
  echo "✗ Blender is running — close it first (it would overwrite the saved preferences on quit)" >&2
  exit 1
fi

pin() { node -e 'process.stdout.write(require(process.argv[1]).upstream[process.argv[2]].pin)' "$MANIFEST" "$1"; }
OFFICIAL_SHA="$(pin blender-mcp-official)"
LEGACY_VER="$(pin blender-mcp)"
OFFICIAL_URL="$(node -e 'process.stdout.write(require(process.argv[1]).upstream["blender-mcp-official"].url)' "$MANIFEST")"

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
winpath() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else echo "$1"; fi; }

# 1. Official extension — build from the pinned SHA, install into user_default, enable.
echo "▸ Official MCP extension @ ${OFFICIAL_SHA:0:9}"
git clone -q "$OFFICIAL_URL" "$TMP/src"
git -C "$TMP/src" checkout -q "$OFFICIAL_SHA"
"$BLENDER" -c extension build --source-dir "$(winpath "$TMP/src/addon/blender_mcp_addon")" --output-dir "$(winpath "$TMP")" >/dev/null
ZIP="$(ls "$TMP"/mcp-*.zip | head -1)"
"$BLENDER" -c extension install-file -r user_default --enable "$(winpath "$ZIP")" | tail -1

# 2. Legacy add-on (PYTHONUTF8: its installer prints '→' and dies on cp1252 consoles).
echo "▸ MCP for Blender add-on @ $LEGACY_VER"
PYTHONUTF8=1 PYTHONIOENCODING=utf-8 uvx "blender-mcp@$LEGACY_VER" install-addon | tail -1

# 3. Startup script + preferences.
cat > "$TMP/prefs.py" <<PY
import bpy, addon_utils, shutil, os
dst = bpy.utils.user_resource('SCRIPTS', path='startup', create=True)
shutil.copy2(r"$(winpath "$HERE/mcp_port_split.py")", os.path.join(dst, "mcp_port_split.py"))
for m in ("bl_ext.user_default.mcp", "blender_mcp"):
    addon_utils.enable(m, default_set=True, persistent=True)
p = bpy.context.preferences
p.system.use_online_access = True
a = p.addons.get("blender_mcp")
if a and hasattr(a.preferences, "telemetry_consent"):
    a.preferences.telemetry_consent = False
bpy.ops.wm.save_userpref()
print("SETUP_OK", dst, sorted(x.module for x in p.addons if "mcp" in x.module))
PY
"$BLENDER" -b --python "$(winpath "$TMP/prefs.py")" 2>&1 | grep -E 'SETUP_OK|Error' || { echo "✗ preference step failed" >&2; exit 1; }
echo "✓ Done. Start Blender; expect 9876 (official) and 9878 (MCP for Blender) listening:"
echo "    npx mcporter call blender.get_objects_summary"
echo "    npx mcporter call blender-assets.get_addon_status user_prompt:check"
