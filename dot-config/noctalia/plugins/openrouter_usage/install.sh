#!/usr/bin/env bash
# Installs/activates the OpenRouter usage plugin in the running Noctalia shell.
# Safe to re-run. Run as the desktop user (dan), not root.
set -euo pipefail

PLUGIN_ID="dan/openrouter_usage"
WIDGET_KEY="openrouter_usage"
WIDGET_TYPE="dan/openrouter_usage:bar"
SOURCE_NAME="dotnoctalia"
SOURCE_PATH="$HOME/dotfiles/dot-config/noctalia/plugins"
SECRET_ATTRS="user=noctalia host=ortr-mgmt"

say()  { printf '%s\n' "$*"; }
fail() { printf 'error: %s\n' "$*" >&2; exit 1; }

command -v noctalia >/dev/null || fail "noctalia binary not found"
noctalia msg status >/dev/null 2>&1 || fail "noctalia is not running (is the graphical session up?)"

# 1) Find the bar before changing any state (read-only, fails early and cleanly).
#    Bars are named subtables under [bar.*] (e.g. [bar.default]); ask the shell
#    instead of guessing one.
BAR_NAME=$(python3 - <<'PY'
import json, re, subprocess, sys

def msg(*args):
    r = subprocess.run(["noctalia", "msg", *args], capture_output=True, text=True)
    return r.returncode, r.stdout.strip()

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
rc, out = msg("config-get", "bar.order")
if rc == 0:
    bars = parse_list(out) or []
for guess in ("default", "main"):
    if guess not in bars:
        bars.append(guess)
for name in bars:
    rc, out = msg("config-get", f"bar.{name}.end")
    if rc == 0 and parse_list(out) is not None:
        print(name)
        sys.exit(0)
print("error: no configured bar found (tried: " + ", ".join(bars) + "). " +
      "Add the widget manually: Settings -> Bar -> Add widget -> OpenRouter Usage.",
      file=sys.stderr)
sys.exit(1)
PY
) || fail "bar detection failed"
say "== 1/5 bar found: $BAR_NAME"

# 2) Register the dotfiles plugin folder as a local (path) source.
say "== 2/5 adding plugin source '$SOURCE_NAME' -> $SOURCE_PATH"
noctalia msg plugins source add "$SOURCE_NAME" path "$SOURCE_PATH" >/dev/null 2>&1 || \
  say "     (source already registered, continuing)"

# 3) Enable the plugin, then register the widget type. The widget type
#    "<author>/<plugin>:<entry>" only resolves once the plugin is enabled.
say "== 3/5 enabling $PLUGIN_ID"
noctalia msg plugins enable "$PLUGIN_ID" 2>&1 || fail "could not enable $PLUGIN_ID"

say "== 4/5 registering widget type $WIDGET_TYPE"
registered=0
for attempt in 1 2 3 4 5 6 7 8 9 10; do
  if noctalia msg plugins list 2>/dev/null | grep -q "$PLUGIN_ID"; then
    out=$(noctalia msg config-set widget."$WIDGET_KEY".type "\"$WIDGET_TYPE\"" 2>&1) && { registered=1; break; }
  fi
  sleep 1
done
if [ "$registered" != "1" ]; then
  say "   plugins list:"
  noctalia msg plugins list 2>&1 | sed 's/^/     /' | head -20
  fail "widget type '$WIDGET_TYPE' still not recognized by the shell (see list above)"
fi

# 4) Put the widget in the bar's end lane.
python3 - "$WIDGET_KEY" "$BAR_NAME" <<'PY'
import json, re, subprocess, sys

key, bar_name = sys.argv[1], sys.argv[2]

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

rc, out, err = msg("config-get", f"bar.{bar_name}.end")
items = parse_list(out) if rc == 0 else None
if items is None:
    print(f"error: could not read bar.{bar_name}.end: {err or out}", file=sys.stderr)
    sys.exit(1)

if key in items:
    print(f"   widget already present on bar.{bar_name}.end")
    sys.exit(0)

insert_at = len(items)
for anchor in ("session", "control-center"):
    if anchor in items:
        insert_at = min(insert_at, items.index(anchor))
items.insert(insert_at, key)

toml = "[" + ", ".join(json.dumps(i) for i in items) + "]"
rc, out, err = msg("config-set", f"bar.{bar_name}.end", toml)
if rc != 0:
    print(f"error: config-set bar.{bar_name}.end failed: {err or out}", file=sys.stderr)
    sys.exit(1)
print(f"   bar.{bar_name}.end =", toml)
PY
say "== 4/5 bar updated"

# 5) Check the libsecret entry (never echo the secret).
say "== 5/5 checking libsecret key"
if secret-tool lookup $SECRET_ATTRS >/dev/null 2>&1; then
  say "   key found ($SECRET_ATTRS)"
else
  say "   no key found under $SECRET_ATTRS."
  say "   Check KeePassXC is unlocked and Secret Service integration is enabled,"
  say "   and the entry has custom attributes user=noctalia and host=ortr-mgmt."
  say "   Using other attributes? Set them in Settings -> Plugins -> OpenRouter Usage."
fi

say ""
say "Done. The widget should appear in the bar within a moment."
say "Details panel: left-click the widget. Manual refresh: noctalia msg plugin dan/openrouter_usage:poller all refresh"
