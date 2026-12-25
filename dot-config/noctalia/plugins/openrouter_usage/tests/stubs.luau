-- Shared Noctalia API stubs for local Luau tests.
local STUB = {}

STUB.settings = {
  refresh_seconds = 300,
  secret_attributes = "user=noctalia host=ortr-mgmt",
}

STUB.now = 1000000
STUB.stateData = {}
STUB.watchers = {}
STUB.files = {}
STUB.snapshots = {}
STUB.logs = {}
STUB.tooltips = {}
STUB.renders = {}
STUB.notifications = {}
STUB.asyncCalls = {}
STUB.httpMode = "ok"
STUB.secretMode = "ok"
STUB.panelRendered = nil
STUB.panelClosed = false
STUB.panelOpened = false

noctalia = {}

function noctalia.getConfig(key)
  return STUB.settings[key]
end

function noctalia.log(msg)
  table.insert(STUB.logs, msg)
end

function noctalia.pluginDataDir()
  return "/fake/plugin-data"
end

function noctalia.readFile(path)
  return STUB.files[path]
end

function noctalia.writeFile(path, content)
  STUB.files[path] = content
  return true
end

function noctalia.nowMs()
  return STUB.now
end

function noctalia.setUpdateInterval(ms)
  STUB.updateInterval = ms
end

noctalia.string = {}
function noctalia.string.trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

noctalia.json = {}
function noctalia.json.decode(s)
  if s == "credits_payload" then
    return { data = { total_credits = 50, total_usage = 45.303615923 } }
  elseif s == "key_payload" then
    return { data = {
      label = "sk-or-v1-878...033",
      limit = nil,
      limit_remaining = nil,
      usage = 43.210099643,
      usage_daily = 0.601178935,
      usage_weekly = 2.144711403,
      usage_monthly = 2.249642678,
      byok_usage = 4.7537,
    } }
  elseif s == "key_payload_limit" then
    return { data = {
      label = "sk-or-limit",
      limit = 10,
      limit_remaining = 7.5,
      usage = 2.5,
      usage_daily = 0.1,
      usage_weekly = 0.5,
      usage_monthly = 2.5,
    } }
  elseif s == "key_payload_mgmt" then
    return { data = {
      label = "sk-or-mgmt",
      is_management_key = true,
      usage = 0,
      usage_daily = 0,
      usage_weekly = 0,
      usage_monthly = 0,
    } }
  elseif s == "keys_payload" then
    return { data = {
      { usage = 1.0, usage_daily = 0.1, usage_weekly = 0.2, usage_monthly = 0.3 },
      { usage = 2.0, usage_daily = 0.2, usage_weekly = 0.4, usage_monthly = 0.6 },
    } }
  elseif s == "badjson" then
    return "not a table"
  else
    -- cache file: return marker table
    return { daily = 1.5, weekly = 3, monthly = 4, total = 5, remaining = 9.99, ts = 999 }
  end
end

function noctalia.json.encode(v)
  return "encoded"
end

local deStrings = {
  ["err.no_key"] = "Kein Key in libsecret gefunden",
  ["err.auth"] = "API-Key ungültig oder widerrufen",
  ["err.network"] = "Netzwerkfehler",
  ["err.http"] = "HTTP-Fehler {status}",
  ["err.decode"] = "Antwort konnte nicht gelesen werden",
  ["widget.loading"] = "Lade …",
  ["tip.today"] = "Heute",
  ["tip.week"] = "Diese Woche",
  ["tip.month"] = "Dieser Monat",
  ["tip.total"] = "Gesamt (Key)",
  ["tip.remaining"] = "Restguthaben",
  ["tip.limit"] = "Key-Limit",
  ["tip.updated"] = "Stand",
  ["tip.error"] = "Fehler",
  ["panel.balance"] = "Restguthaben",
  ["panel.today"] = "Tagesverbrauch",
  ["panel.week"] = "Diese Woche",
  ["panel.month"] = "Dieser Monat",
  ["panel.total"] = "Gesamt (Key)",
  ["panel.byok"] = "BYOK",
  ["panel.limit"] = "Key-Limit",
  ["panel.limit_remaining"] = "Limit verbleibend",
  ["panel.updated"] = "Stand",
  ["panel.key"] = "API-Key",
  ["panel.refresh"] = "Aktualisieren",
  ["panel.close"] = "Schließen",
  ["panel.activity"] = "Activity öffnen",
  ["panel.loading"] = "Lade Daten …",
  ["panel.no_key_hint"] = "Key in libsecret ablegen (Attribute user=noctalia host=ortr-mgmt): printf '%s' \"sk-or-…\" | secret-tool store --label='OpenRouter API Key' user noctalia host ortr-mgmt",
}

function noctalia.tr(key, subst)
  local s = deStrings[key] or key
  if type(subst) == "table" then
    for k, v in pairs(subst) do
      s = s:gsub("{" .. tostring(k) .. "}", tostring(v))
    end
  end
  return s
end

function noctalia.runAsync(argv, cb, timeout)
  table.insert(STUB.asyncCalls, argv)
  local isSecret = type(argv) == "table" and argv[1] == "secret-tool"
  if isSecret and cb then
    if STUB.secretMode == "ok" then
      cb({ exitCode = 0, stdout = "sk-or-test-key\n", stderr = "" })
    elseif STUB.secretMode == "missing" then
      cb({ exitCode = 1, stdout = "", stderr = "not found" })
    end
    return true
  end
  if cb == nil then
    return true
  end
  cb({ exitCode = 0, stdout = "", stderr = "" })
  return true
end

function noctalia.http(req, cb)
  -- record headers so tests can assert the bearer token is passed
  table.insert(STUB.asyncCalls, req)
  local url = req.url
  local function isKeys() return url:find("/keys") ~= nil end
  local function isKey() return url:find("/key") ~= nil and not isKeys() end
  local function isCredits() return url:find("/credits") ~= nil end

  if STUB.httpMode == "network_fail" or req.url == "http://fail" then
    cb({ ok = false, status = 0, body = "" })
    return true
  end
  if STUB.httpMode == "auth_fail" then
    cb({ ok = false, status = 401, body = "{}" })
    return true
  end
  if STUB.httpMode == "http_500" then
    cb({ ok = false, status = 500, body = "" })
    return true
  end
  if isCredits() then
    cb({ ok = true, status = 200, body = "credits_payload" })
  elseif isKeys() then
    cb({ ok = true, status = 200, body = "keys_payload" })
  elseif isKey() then
    if STUB.httpMode == "management" then
      cb({ ok = true, status = 200, body = "key_payload_mgmt" })
      return true
    end
    if STUB.httpMode == "limit" then
      cb({ ok = true, status = 200, body = "key_payload_limit" })
    elseif STUB.httpMode == "garbage" then
      cb({ ok = true, status = 200, body = "badjson" })
    else
      cb({ ok = true, status = 200, body = "key_payload" })
    end
  else
    cb({ ok = true, status = 200, body = "{}" })
  end
  return true
end

noctalia.state = {}
function noctalia.state.set(key, value)
  STUB.stateData[key] = value
  STUB.snapshots[key] = value
  local fns = STUB.watchers[key]
  if fns then
    for _, fn in ipairs(fns) do
      fn(value)
    end
  end
end

function noctalia.state.get(key)
  return STUB.stateData[key]
end

function noctalia.state.watch(key, fn)
  if not STUB.watchers[key] then
    STUB.watchers[key] = {} end
  table.insert(STUB.watchers[key], fn)
end

function noctalia.togglePanel(id)
  STUB.toggledPanel = id
end

-- Declarative UI stubs: build a plain table tree.
STUB.makeUI = function(kind)
  return function(props, children)
    return { kind = kind, props = props or {}, children = children or {} }
  end
end

ui = {
  column = STUB.makeUI("column"),
  row = STUB.makeUI("row"),
  scroll = STUB.makeUI("scroll"),
  label = STUB.makeUI("label"),
  glyph = STUB.makeUI("glyph"),
  button = STUB.makeUI("button"),
  box = STUB.makeUI("box"),
  progress = STUB.makeUI("progress"),
  separator = STUB.makeUI("separator"),
  image = STUB.makeUI("image"),
  spacer = STUB.makeUI("spacer"),
}

barWidget = {}
function barWidget.render(tree)
  STUB.rendered = tree
  table.insert(STUB.renders, tree)
end
function barWidget.setTooltip(t)
  table.insert(STUB.tooltips, t)
end
function barWidget.setGlyph(g) STUB.glyph = g end
function barWidget.setText(t) STUB.text = t end
function barWidget.isVertical() return STUB.vertical == true end
function barWidget.clearTooltip() end

panel = {}
function panel.render(tree)
  STUB.panelRendered = tree
end
function panel.close()
  STUB.panelClosed = true
  -- mimic the host: closing the surface fires the onClose callback
  if onClose then onClose() end
end

-- Walk a ui tree and collect all label texts.
function STUB.collectTexts(node, out)
  out = out or {}
  if type(node) ~= "table" then return out end
  if node.kind == "label" and node.props and node.props.text then
    table.insert(out, node.props.text)
  end
  if node.children then
    for _, c in ipairs(node.children) do
      STUB.collectTexts(c, out)
    end
  end
  return out
end

function STUB.findButton(node, textOrGlyph, out)
  out = out or {}
  if type(node) ~= "table" then return out end
  if node.kind == "button" then
    local p = node.props or {}
    if p.text == textOrGlyph or p.glyph == textOrGlyph then
      table.insert(out, node)
    end
  end
  if node.children then
    for _, c in ipairs(node.children) do
      STUB.findButton(c, textOrGlyph, out)
    end
  end
  return out
end

function STUB.assertEq(name, got, want)
  local ok = got == want
  if not ok then
    print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    FAILED = (FAILED or 0) + 1
  else
    print(string.format("ok   %s = %s", name, tostring(got)))
  end
end

function STUB.assertContains(name, list, needle)
  local found = false
  for _, v in ipairs(list) do
    if tostring(v):find(needle, 1, true) then found = true end
  end
  if not found then
    print(string.format("FAIL %s: no %q in %s", name, needle, table.concat(list, " | ")))
    FAILED = (FAILED or 0) + 1
  else
    print(string.format("ok   %s contains %q", name, needle))
  end
end
