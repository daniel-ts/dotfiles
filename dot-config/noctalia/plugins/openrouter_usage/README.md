# OpenRouter Usage (Noctalia plugin)

A small Noctalia bar widget that shows **today's OpenRouter spend** and the
**remaining account balance**, with a details panel on left click.

```
[⚡] $0.60 · $4.70     <- bar (glyph + today · remaining)
```

Left click opens the panel: balance with a used/credits progress bar,
today / week / month / total usage, optional key limit, key label, timestamp
and an "Activity öffnen" button.

## Files

| File | Entry | Purpose |
| --- | --- | --- |
| `plugin.toml` | – | manifest, settings, entries |
| `service.luau` | `poller` | reads the key from libsecret, polls the API, publishes a snapshot |
| `widget.luau` | `bar` | bar widget rendering + tooltip |
| `panel.luau` | `details` | details panel |
| `install.sh` | – | registers source, enables plugin, adds the bar widget |
| `translations/{de,en}.json` | – | UI strings and settings labels |

## API key

The key is read at runtime from **libsecret / KeePassXC Secret Service**:

```sh
secret-tool lookup user noctalia host ortr-mgmt
```

That matches a KeePassXC entry with custom attributes `user` = `noctalia` and
`host` = `ortr-mgmt` (the entry password is the key). KeePassXC exposes entries
through the Secret Service only while the database is unlocked and
*Tools → Settings → Secret Service → Enable* (or *Enable browser integration*)
is on.

Any other attribute set works too: set **libsecret attributes** under
**Settings → Plugins → OpenRouter Usage** as `name=value` pairs separated by
spaces. The key never lands in a config file or in git.

The plugin is built for a **read-only management key**. A management key does
not spend anything itself: `GET /api/v1/key` flags it with
`is_management_key: true`, so the service adds `GET /api/v1/keys` and sums
`usage_daily` / `usage_weekly` / `usage_monthly` / `usage` across all keys.
The balance still comes from `GET /api/v1/credits`. A normal key (no
management flag) is read straight from `/api/v1/key`.

## Install (as the desktop user)

```sh
bash ~/dotfiles/dot-config/noctalia/plugins/openrouter_usage/install.sh
```

What it does:

1. `noctalia msg plugins source add dotnoctalia path ~/dotfiles/dot-config/noctalia/plugins`
2. Detects the bar name from `noctalia msg config-get bar.order` (read-only;
   aborts before changing anything if no bar is found).
3. `noctalia msg plugins enable dan/openrouter_usage`, then
   `noctalia msg config-set widget.openrouter_usage.type '"dan/openrouter_usage:bar"'`
   (retried up to 10 s until the shell accepts the type).
4. Appends `openrouter_usage` to `bar.<name>.end` via `config-set`.
5. Checks `secret-tool lookup user noctalia host ortr-mgmt` and prints the
   hint if the entry is not reachable.

Manual alternative for step 3: **Settings → Bar → Add widget → OpenRouter Usage**.

Remove the widget again:

```sh
./uninstall.sh                     # removes widget, bar entry, source
# or just hide it:
noctalia msg config-set 'widget.openrouter_usage.enabled' false
```

## Data sources

Both requests use `Authorization: Bearer <key>` (key from libsecret, never from argv/URL/logs):

- `GET https://openrouter.ai/api/v1/credits` → `total_credits`, `total_usage`
  → **Restguthaben** = `total_credits - total_usage`
- `GET https://openrouter.ai/api/v1/key` → `usage_daily`, `usage_weekly`,
  `usage_monthly`, `usage`, `byok_usage`, `limit`, `limit_remaining`, `label`,
  `is_management_key`
- `GET https://openrouter.ai/api/v1/keys?include_disabled=true&offset=N`
  (management keys only) → per-key usage, summed for the day/week/month/total;
  paginated in 100-key pages until a short page returns

Refresh interval: default 300 s (setting `refresh_seconds`, 30–3600).
Values are cached in the plugin data dir (`cache.json`), so the widget shows
the last known numbers immediately after a shell restart. On errors the last
numbers stay visible, the glyph turns `error` and the tooltip/panel name the
cause.

- Balance < $1.00 → values are tinted `error`.
- Missing key → tooltip "Kein Key in libsecret gefunden", panel shows the
  `secret-tool store` hint with the configured attributes.
- HTTP 401/403 → key is dropped from memory and re-read from libsecret on the
  next poll.

## Manual control

```sh
noctalia msg plugin dan/openrouter_usage:poller all refresh   # force an immediate refresh
```

## Development / tests

The Luau entry scripts are tested locally with the official `luau` CLI
(https://github.com/luau-lang/luau releases, e.g. `luau-ubuntu.zip`) against a
stubbed Noctalia API. The harness lives next to this plugin. Generated runners
go to a temp dir so the worktree stays clean:

```sh
cd tests
P=..; LUAU=/path/to/luau                 # luau is usually not in PATH
cat stubs.luau $P/service.luau test_service.luau > /tmp/run_service.luau && $LUAU /tmp/run_service.luau
cat stubs.luau $P/widget.luau  test_widget.luau  > /tmp/run_widget.luau  && $LUAU /tmp/run_widget.luau
cat stubs.luau $P/panel.luau   test_panel.luau   > /tmp/run_panel.luau   && $LUAU /tmp/run_panel.luau
```

Syntax + manifest: `noctalia plugins lint ..`. The `tests/` folder is ignored
by the plugin loader (only manifest entries are loaded).
