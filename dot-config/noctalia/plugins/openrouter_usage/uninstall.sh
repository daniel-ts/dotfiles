#!/usr/bin/env bash
# Removes the OpenRouter usage widget/plugin from the running Noctalia shell.
# Files in the dotfiles stay; delete the plugin folder yourself if you want
# them gone: rm -rf ~/dotfiles/dot-config/noctalia/plugins/openrouter_usage
# Run as the desktop user (dan), not root.
set -euo pipefail

PLUGIN_ID="dan/openrouter_usage"
WIDGET_KEY="openrouter_usage"
SOURCE_NAME="dotnoctalia"
STATE_DIR="${NOCTALIA_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}}/noctalia"
SETTINGS_FILE="$STATE_DIR/settings.toml"

say()  { printf '%s\n' "$*"; }
fail() { printf 'error: %s\n' "$*" >&2; exit 1; }

command -v noctalia >/dev/null || fail "noctalia binary not found"
noctalia msg status >/dev/null 2>&1 || fail "noctalia is not running (is the graphical session up?)"

# Single rolling backup of settings.toml (if present), before touching anything.
if [ -f "$SETTINGS_FILE" ]; then
  cp -a "$SETTINGS_FILE" "$SETTINGS_FILE.bak"
  say "== backed up $SETTINGS_FILE -> $SETTINGS_FILE.bak"
fi

# 1) Disable the plugin (stops the poller, removes its bar widget).
say "== disabling $PLUGIN_ID"
noctalia msg plugins disable "$PLUGIN_ID" 2>&1 || say "   (plugin was not enabled)"

# 2) Remove the widget from the lanes of every configured bar (same discovery
#    as install.sh: bar names come from bar.order).
say "== removing widget '$WIDGET_KEY' from bar lanes"
python3 - "$WIDGET_KEY" <<'PY'
import json, re, subprocess, sys

key = sys.argv[1]

def msg(*args):
    r = subprocess.run(["noctalia", "msg", *args], capture_output=True, text=True)
    return r.returncode, r.stdout.strip(), r.stderr.strip()

def parse_list(raw):
    try:
        v = json.loads(raw)
        if isinstance(v, list):
            return [str(x) for x in v]
    except Exception:
        pass
    items = re.findall(r'"([^"]+)"', raw) or re.findall(r"'([^']+)'", raw)
    return items or None

bars = []
rc, out, _ = msg("config-get", "bar.order")
if rc == 0:
    bars = parse_list(out) or []
for guess in ("default", "main"):
    if guess not in bars:
        bars.append(guess)

found = False
for bar_name in bars:
    for lane in ("start", "center", "end"):
        path = f"bar.{bar_name}.{lane}"
        rc, out, err = msg("config-get", path)
        if rc != 0:
            continue
        items = parse_list(out)
        if not items or key not in items:
            continue
        found = True
        items = [i for i in items if i != key]
        toml = "[" + ", ".join(json.dumps(i) for i in items) + "]"
        rc, out, err = msg("config-set", path, toml)
        if rc != 0:
            print(f"error: could not update {path}: {err or out}", file=sys.stderr)
            sys.exit(1)
        print("  ", path, "=", toml)

if not found:
    print("   widget not found in any bar lane (already gone)")
PY

# 3) Drop the local plugin source.
say "== removing plugin source '$SOURCE_NAME'"
noctalia msg plugins source remove "$SOURCE_NAME" 2>&1 || say "   (source was not registered)"

say ""
say "Done. The widget is gone."
say "Leftover [widget.$WIDGET_KEY] / [plugin_settings.\"$PLUGIN_ID\"] entries in"
say "settings.toml are harmless; remove them in Settings if you want a clean file."
say "To delete the plugin files as well:"
say "  rm -rf ~/dotfiles/dot-config/noctalia/plugins/openrouter_usage"
