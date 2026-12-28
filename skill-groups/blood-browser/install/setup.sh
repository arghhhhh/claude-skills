#!/usr/bin/env bash
# Install Blood Browser at a pinned release and register its MCP server in mcporter as `blood`.
#   Windows (Git Bash): native CLI via the release install.ps1 (page commands only)
#                       + Linux build inside WSL (MCP, serve, CDP, agent) → mcporter runs it via wsl.exe
#   Linux / macOS:      release install.sh → ~/.local/bin/blood-browser
# Usage: setup.sh VERSION            install/refresh (idempotent; skips what is already at VERSION)
#        setup.sh --check VERSION    exit 0 only if everything is installed at VERSION and registered
# Env:   BLOOD_WSL_DISTRO=<name>     WSL distro to use (default: the default distro)
set -euo pipefail
export MSYS_NO_PATHCONV=1   # stop Git Bash rewriting /home/... args passed to wsl.exe

CHECK=0; [ "${1:-}" = "--check" ] && { CHECK=1; shift; }
VER="${1:?usage: setup.sh [--check] VERSION}"; VER="${VER#v}"; TAG="v$VER"
REL="https://github.com/context-dot-dev/blood-browser/releases/download/$TAG"
MCPORTER_CFG="$HOME/.mcporter/mcporter.json"
ok()   { echo "✓ $*"; }
warn() { echo "⚠ $*" >&2; }
fail() { echo "✗ $*" >&2; exit 1; }

case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) WIN=1 ;; *) WIN=0 ;; esac
# MSYS_NO_PATHCONV also stops conversion for node args, so hand node a native path.
[ "$WIN" = 1 ] && MCPORTER_CFG="$(cygpath -m "$MCPORTER_CFG")"

# Print "<command>\t<arg1>\t<arg2>..." of the current mcporter entry, or nothing.
mcp_entry() {
  [ -f "$MCPORTER_CFG" ] || return 0
  node -e 'const c=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));const e=(c.mcpServers||{}).blood;if(e)console.log([e.command,...(e.args||[])].join("\t"))' "$MCPORTER_CFG" 2>/dev/null || true
}
write_entry() { # COMMAND ARGS...
  mkdir -p "$(dirname "$MCPORTER_CFG")"
  node -e '
    const fs=require("fs"),p=process.argv[1];let c={};try{c=JSON.parse(fs.readFileSync(p,"utf8"))}catch(e){}
    c.mcpServers=c.mcpServers||{};
    const e={command:process.argv[2],args:process.argv.slice(3),lifecycle:"keep-alive",
             description:"Blood Browser (headless browser, MCP over stdio). Stateful: tabs persist across calls."};
    if(JSON.stringify(c.mcpServers.blood)!==JSON.stringify(e)){c.mcpServers.blood=e;fs.writeFileSync(p,JSON.stringify(c,null,2)+"\n");console.log("updated")}
    else console.log("unchanged")' "$MCPORTER_CFG" "$@"
}

if [ "$WIN" = 1 ]; then
  EXE="${LOCALAPPDATA:-$HOME/AppData/Local}/Programs/Blood Browser/blood-browser.exe"
  EXE="$(cygpath -u "$EXE")"
  have_native=""; [ -x "$EXE" ] && have_native="$("$EXE" version 2>/dev/null || true)"
  DISTRO="${BLOOD_WSL_DISTRO:-}"
  if command -v wsl.exe >/dev/null 2>&1; then
    if [ -z "$DISTRO" ]; then
      DISTRO="$(wsl.exe --exec sh -c 'printf %s "$WSL_DISTRO_NAME"' 2>/dev/null | tr -d '\r' || true)"
    fi
  fi
  wsl_bb() { wsl.exe -d "$DISTRO" --exec "$@"; }
  WSL_BIN=""; have_wsl=""
  if [ -n "$DISTRO" ]; then
    WSL_BIN="$(wsl_bb sh -c 'printf %s "$HOME/.local/bin/blood-browser"' | tr -d '\r')"
    have_wsl="$(wsl_bb "$WSL_BIN" version 2>/dev/null | tr -d '\r' || true)"
  fi

  if [ "$CHECK" = 1 ]; then
    [ "$have_native" = "blood-browser $VER" ] || fail "native CLI: '${have_native:-missing}', want $VER"
    [ -n "$DISTRO" ] || fail "no WSL distro — MCP/serve/agent unavailable"
    [ "$have_wsl" = "blood-browser $VER" ] || fail "WSL ($DISTRO): '${have_wsl:-missing}', want $VER"
    [ "$(mcp_entry)" = "$(printf 'wsl.exe\t-d\t%s\t--exec\t%s\tmcp' "$DISTRO" "$WSL_BIN")" ] || fail "mcporter 'blood' entry missing or stale"
    ok "blood-browser $VER: native + WSL ($DISTRO) + mcporter 'blood'"; exit 0
  fi

  if [ "$have_native" = "blood-browser $VER" ]; then ok "native CLI already $VER"
  else
    T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
    curl -fsSL --proto '=https' -o "$T/install.ps1" "$REL/install.ps1"
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$T/install.ps1")" -Version "$TAG" -AddToPath | tr -d '\r'
  fi
  if [ -z "$DISTRO" ]; then
    warn "WSL not available: only the native page commands work (no MCP, serve, CDP, agent). Install WSL 2 + Ubuntu and re-run."
    exit 0
  fi
  if [ "$have_wsl" = "blood-browser $VER" ]; then ok "WSL ($DISTRO) already $VER"
  else
    wsl_bb sh -c "set -e; t=\$(mktemp -d); curl -fsSL --proto '=https' -o \"\$t/install.sh\" '$REL/install.sh'; sh \"\$t/install.sh\" install --version '$TAG'; rm -rf \"\$t\""
  fi
  echo "▸ mcporter 'blood': $(write_entry wsl.exe -d "$DISTRO" --exec "$WSL_BIN" mcp)"
else
  BIN="$HOME/.local/bin/blood-browser"
  have="$("$BIN" version 2>/dev/null || true)"
  if [ "$CHECK" = 1 ]; then
    [ "$have" = "blood-browser $VER" ] || fail "'${have:-missing}', want $VER"
    [ "$(mcp_entry)" = "$(printf '%s\tmcp' "$BIN")" ] || fail "mcporter 'blood' entry missing or stale"
    ok "blood-browser $VER + mcporter 'blood'"; exit 0
  fi
  if [ "$have" = "blood-browser $VER" ]; then ok "already $VER"
  else
    T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
    curl -fsSL --proto '=https' -o "$T/install.sh" "$REL/install.sh"
    sh "$T/install.sh" install --version "$TAG"
  fi
  echo "▸ mcporter 'blood': $(write_entry "$BIN" mcp)"
fi
