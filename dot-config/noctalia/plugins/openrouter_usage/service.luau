--!nonstrict
-- OpenRouter usage poller ([[service]] entry).
--
-- Reads the API key from libsecret (secret-tool lookup <attr> <value>), queries
--   GET https://openrouter.ai/api/v1/credits   -> total_credits, total_usage
--   GET https://openrouter.ai/api/v1/key       -> usage_daily/weekly/monthly, limit
-- and publishes one snapshot through noctalia.state, which the bar widget and
-- the details panel watch. The last good snapshot is cached in the plugin data
-- dir so the widget shows numbers immediately after a shell restart.

local SNAPSHOT_KEY = "or.snapshot"
local REFRESH_KEY = "or.refresh"
local CREDITS_URL = "https://openrouter.ai/api/v1/credits"
local KEY_URL = "https://openrouter.ai/api/v1/key"
local KEYS_URL = "https://openrouter.ai/api/v1/keys"

local refreshSeconds = noctalia.getConfig("refresh_seconds") or 300
local secretAttrs = noctalia.getConfig("secret_attributes") or "user=noctalia host=ortr-mgmt"

-- "user=noctalia host=ortr-mgmt" -> {"user", "noctalia", "host", "ortr-mgmt"}
-- so the lookup becomes: secret-tool lookup user noctalia host ortr-mgmt
local function parseAttrs(spec)
  local argv = {}
  if type(spec) == "string" then
    for token in string.gmatch(spec, "%S+") do
      local name, value = string.match(token, "^([^=]+)=(.*)$")
      if name and value then
        table.insert(argv, name)
        table.insert(argv, value)
      end
    end
  end
  if #argv == 0 then
    argv = { "service", "openrouter" }
  end
  return argv
end

local attrArgv = parseAttrs(secretAttrs)

local apiKey = nil
local snapshot = nil
local inFlight = false
local nextDue = 0

local RETRY_MS = 30000

local function num(v)
  if type(v) == "number" then
    return v
  end
  return nil
end

local function dataFile()
  local dir = noctalia.pluginDataDir()
  if type(dir) ~= "string" or dir == "" then
    return nil
  end
  return dir .. "/cache.json"
end

local function publish()
  if snapshot then
    noctalia.state.set(SNAPSHOT_KEY, snapshot)
  end
end

local function loadCache()
  local f = dataFile()
  if not f then
    return
  end
  local raw = noctalia.readFile(f)
  if type(raw) ~= "string" or raw == "" then
    return
  end
  local decoded = noctalia.json.decode(raw)
  if type(decoded) == "table" and type(decoded.daily) == "number" then
    decoded.error = nil
    snapshot = decoded
  end
end

local function saveCache()
  local f = dataFile()
  if not f or not snapshot then
    return
  end
  local ok, err = noctalia.writeFile(f, noctalia.json.encode(snapshot))
  if not ok then
    noctalia.log("openrouter: cache write failed: " .. tostring(err))
  end
end

local function setError(msg)
  if snapshot and type(snapshot.daily) == "number" then
    snapshot.error = msg
  else
    snapshot = { error = msg }
  end
  publish()
end

local function scheduleRetry()
  nextDue = noctalia.nowMs() + math.min(RETRY_MS, refreshSeconds * 1000)
end

local function finishError(msg, status)
  if status == 401 or status == 403 then
    -- the stored key may have been rotated; re-read libsecret next time
    apiKey = nil
  end
  setError(msg)
  scheduleRetry()
end

local function fetchKey(cb)
  if apiKey then
    cb(apiKey)
    return
  end
  local argv = { "secret-tool", "lookup" }
  for _, part in ipairs(attrArgv) do
    table.insert(argv, part)
  end
  local started = noctalia.runAsync(argv, function(res)
    if res and res.exitCode == 0 then
      local key = noctalia.string.trim(res.stdout or "")
      if key ~= "" then
        apiKey = key
        cb(key)
        return
      end
    end
    cb(nil, noctalia.tr("err.no_key"))
  end, 5000)
  if not started then
    cb(nil, noctalia.tr("err.no_key"))
  end
end

local function requestJson(url, key, cb)
  local started = noctalia.http({
    url = url,
    method = "GET",
    headers = { "Authorization: Bearer " .. key, "Accept: application/json" },
  }, function(res)
    if type(res) ~= "table" then
      cb(nil, noctalia.tr("err.network"), 0)
      return
    end
    local status = num(res.status) or 0
    if status == 401 or status == 403 then
      cb(nil, noctalia.tr("err.auth"), status)
      return
    end
    if not res.ok then
      if status == 0 then
        -- noctalia.http reports transport failures as ok=false, status=0
        cb(nil, noctalia.tr("err.network"), 0)
        return
      end
      cb(nil, noctalia.tr("err.http", { status = status }), status)
      return
    end
    local decoded = noctalia.json.decode(res.body or "")
    if type(decoded) ~= "table" or type(decoded.data) ~= "table" then
      cb(nil, noctalia.tr("err.decode"), status)
      return
    end
    cb(decoded.data, nil, status)
  end)
  if not started then
    cb(nil, noctalia.tr("err.network"), 0)
  end
end

local function fetch()
  if inFlight then
    return
  end
  inFlight = true

  fetchKey(function(key, keyErr)
    if not key then
      inFlight = false
      setError(keyErr)
      scheduleRetry()
      return
    end

    requestJson(CREDITS_URL, key, function(credits, cErr, cStatus)
      if not credits then
        inFlight = false
        finishError(cErr, cStatus)
        return
      end

      requestJson(KEY_URL, key, function(keyData, kErr, kStatus)
        if not keyData then
          inFlight = false
          finishError(kErr, kStatus)
          return
        end

        local totalCredits = num(credits.total_credits)
        local totalUsage = num(credits.total_usage)
        local remaining = nil
        if totalCredits and totalUsage then
          remaining = totalCredits - totalUsage
        end

        local function finish(keyInfo, daily, weekly, monthly, total)
          inFlight = false
          snapshot = {
            ts = os.time(),
            daily = daily,
            weekly = weekly,
            monthly = monthly,
            total = total,
            byok = num(keyInfo.byok_usage),
            total_credits = totalCredits,
            total_usage = totalUsage,
            remaining = remaining,
            limit = num(keyInfo.limit),
            limit_remaining = num(keyInfo.limit_remaining),
            label = type(keyInfo.label) == "string" and keyInfo.label or nil,
            management = keyInfo.is_management_key == true,
            error = nil,
          }
          publish()
          saveCache()
          nextDue = noctalia.nowMs() + refreshSeconds * 1000
        end

        if keyData.is_management_key == true then
          -- A management key does not spend itself. Daily/weekly/monthly usage
          -- lives on the individual keys, so sum them from /api/v1/keys.
          -- The endpoint is paginated (100 keys per page): walk offsets until
          -- a short page comes back. Cap at 50 pages to avoid unbounded loops.
          local acc = { daily = 0, weekly = 0, monthly = 0, total = 0 }
          local function loadPage(offset, pages)
            local url = KEYS_URL .. "?include_disabled=true&offset=" .. tostring(offset)
            requestJson(url, key, function(keysData, ksErr, ksStatus)
              if type(keysData) ~= "table" then
                inFlight = false
                finishError(ksErr, ksStatus)
                return
              end
              local n = 0
              for _, k in ipairs(keysData) do
                if type(k) == "table" then
                  n = n + 1
                  acc.daily = acc.daily + (num(k.usage_daily) or 0)
                  acc.weekly = acc.weekly + (num(k.usage_weekly) or 0)
                  acc.monthly = acc.monthly + (num(k.usage_monthly) or 0)
                  acc.total = acc.total + (num(k.usage) or 0)
                end
              end
              if n >= 100 and pages < 50 then
                loadPage(offset + n, pages + 1)
              else
                finish(keyData, acc.daily, acc.weekly, acc.monthly, acc.total)
              end
            end)
          end
          loadPage(0, 0)
        else
          finish(
            keyData,
            num(keyData.usage_daily) or 0,
            num(keyData.usage_weekly) or 0,
            num(keyData.usage_monthly) or 0,
            num(keyData.usage) or 0
          )
        end
      end)
    end)
  end)
end

noctalia.setUpdateInterval(5000)

loadCache()
publish()
nextDue = 0

noctalia.state.watch(REFRESH_KEY, function()
  if not inFlight then
    fetch()
  end
end)

function update()
  if noctalia.nowMs() >= nextDue then
    fetch()
  end
end

function onConfigChanged()
  refreshSeconds = noctalia.getConfig("refresh_seconds") or 300
  local newAttrs = noctalia.getConfig("secret_attributes") or "user=noctalia host=ortr-mgmt"
  if newAttrs ~= secretAttrs then
    secretAttrs = newAttrs
    attrArgv = parseAttrs(secretAttrs)
    apiKey = nil
  end
  nextDue = 0
end

-- noctalia msg plugin dan/openrouter_usage:poller all refresh
function onIpc(event)
  if event == "refresh" and not inFlight then
    fetch()
  end
end
