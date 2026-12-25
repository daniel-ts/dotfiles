-- Service test driver
local function countCalls(pred)
  local n = 0
  for _, c in ipairs(STUB.asyncCalls) do
    if pred(c) then n = n + 1 end
  end
  return n
end

local function isSecret(c) return type(c) == "table" and c[1] == "secret-tool" end
local function isHttp(c) return type(c) == "table" and type(c.url) == "string" end

-- 1) first update triggers a fetch
update()
local snap = STUB.stateData["or.snapshot"]
STUB.assertEq("snapshot exists", type(snap), "table")
STUB.assertEq("daily", string.format("%.6f", snap.daily), "0.601179")
STUB.assertEq("remaining", string.format("%.6f", snap.remaining), "4.696384")
STUB.assertEq("limit is nil", snap.limit, nil)
STUB.assertEq("label", snap.label, "sk-or-v1-878...033")
STUB.assertEq("no error", snap.error, nil)
STUB.assertEq("cache written", STUB.files["/fake/plugin-data/cache.json"], "encoded")

-- secret-tool argv contract
local secret = nil
for _, c in ipairs(STUB.asyncCalls) do
  if isSecret(c) then secret = c end
end
STUB.assertEq("secret argv", table.concat(secret, " "), "secret-tool lookup user noctalia host ortr-mgmt")

-- 2) http calls used the bearer token
local authHeaders = 0
for _, c in ipairs(STUB.asyncCalls) do
  if isHttp(c) and c.headers then
    for _, h in ipairs(c.headers) do
      if h == "Authorization: Bearer sk-or-test-key" then authHeaders = authHeaders + 1 end
    end
  end
end
STUB.assertEq("bearer header count", authHeaders, 2)

-- 3) no refetch before interval, refetch after, key cached
local httpBefore = countCalls(isHttp)
update()
STUB.assertEq("no refetch before due", countCalls(isHttp), httpBefore)

STUB.now = STUB.now + 300000
update()
STUB.assertEq("refetch after interval", countCalls(isHttp), httpBefore + 2)
STUB.assertEq("secret-tool only called once", countCalls(isSecret), 1)

-- 4) manual refresh via state watcher
local httpBefore2 = countCalls(isHttp)
noctalia.state.set("or.refresh", 123)
STUB.assertEq("manual refresh fetched", countCalls(isHttp), httpBefore2 + 2)

-- 5) auth failure keeps last data, reports error, drops cached key
STUB.httpMode = "auth_fail"
STUB.now = STUB.now + 300000
update()
snap = STUB.stateData["or.snapshot"]
STUB.assertEq("auth error text", snap.error, "API-Key ungültig oder widerrufen")
STUB.assertEq("stale data kept", snap.daily, 0.601178935)
STUB.httpMode = "ok"
STUB.now = STUB.now + 300000
update()
STUB.assertEq("key re-read after auth failure", countCalls(isSecret), 2)
STUB.assertEq("recovered", STUB.stateData["or.snapshot"].error, nil)

-- 6) missing key in keyring (attributes changed -> key cache dropped)
STUB.settings.secret_attributes = "user=someone"
onConfigChanged()
STUB.secretMode = "missing"
STUB.now = STUB.now + 300000
update()
snap = STUB.stateData["or.snapshot"]
STUB.assertEq("no key error", snap.error, "Kein Key in libsecret gefunden")
STUB.settings.secret_attributes = "user=noctalia host=ortr-mgmt"
onConfigChanged()
STUB.secretMode = "ok"
STUB.now = STUB.now + 300000
update()
STUB.assertEq("recovered again", STUB.stateData["or.snapshot"].error, nil)

-- 7) key with limit
STUB.httpMode = "limit"
STUB.now = STUB.now + 300000
update()
snap = STUB.stateData["or.snapshot"]
STUB.assertEq("limit", snap.limit, 10)
STUB.assertEq("limit remaining", snap.limit_remaining, 7.5)
STUB.httpMode = "ok"

-- 8) http 500 error
STUB.httpMode = "http_500"
STUB.now = STUB.now + 300000
update()
STUB.assertEq("http error text", STUB.stateData["or.snapshot"].error, "HTTP-Fehler 500")
STUB.httpMode = "ok"

-- 8b) transport failure: ok=false, status=0 -> network message, not "HTTP-Fehler 0"
STUB.httpMode = "network_fail"
STUB.now = STUB.now + 300000
update()
STUB.assertEq("network error text", STUB.stateData["or.snapshot"].error, "Netzwerkfehler")
STUB.httpMode = "ok"

-- 9) config change sets nextDue and re-reads settings
STUB.settings.refresh_seconds = 60
STUB.settings.secret_attributes = "service=other"
onConfigChanged()
local httpBefore3 = countCalls(isHttp)
update()
STUB.assertEq("config change refetch", countCalls(isHttp), httpBefore3 + 2)
local lastSecret = nil
for _, c in ipairs(STUB.asyncCalls) do
  if isSecret(c) then lastSecret = c end
end
STUB.assertEq("new secret attrs", table.concat(lastSecret, " "), "secret-tool lookup service other")

-- 10) IPC refresh
local httpBefore4 = countCalls(isHttp)
onIpc("refresh")
STUB.assertEq("ipc refresh fetched", countCalls(isHttp), httpBefore4 + 2)


-- 10b) management key: usage summed across /api/v1/keys (paginated; 2 keys here)
STUB.httpMode = "management"
STUB.now = STUB.now + 300000
local httpBeforeMgmt = countCalls(isHttp)
update()
snap = STUB.stateData["or.snapshot"]
STUB.assertEq("mgmt fetched keys", countCalls(isHttp), httpBeforeMgmt + 3)
STUB.assertEq("mgmt daily sum", string.format("%.6f", snap.daily), "0.300000")
STUB.assertEq("mgmt weekly sum", string.format("%.6f", snap.weekly), "0.600000")
STUB.assertEq("mgmt monthly sum", string.format("%.6f", snap.monthly), "0.900000")
STUB.assertEq("mgmt total sum", string.format("%.6f", snap.total), "3.000000")
STUB.assertEq("mgmt flag", snap.management, true)
STUB.httpMode = "ok"

if FAILED and FAILED > 0 then
  print("SERVICE TEST FAILURES: " .. FAILED)
else
  print("SERVICE TESTS PASSED")
end
