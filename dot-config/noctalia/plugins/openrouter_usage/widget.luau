--!nonstrict
-- OpenRouter usage bar widget ([[widget]] entry).
--
-- Renders today's spend and the remaining credit balance from the snapshot the
-- service publishes, with a tooltip breakdown. Left click opens the details
-- panel.

local SNAPSHOT_KEY = "or.snapshot"
local PANEL_ID = "dan/openrouter_usage:details"

local snap = noctalia.state.get(SNAPSHOT_KEY)

local function money(v)
  if type(v) ~= "number" then
    return "—"
  end
  return string.format("$%.2f", v)
end

local function clock(ts)
  if type(ts) ~= "number" then
    return nil
  end
  return os.date("%H:%M", ts)
end

local function hasData()
  return type(snap) == "table" and type(snap.daily) == "number"
end

local function buildTooltip()
  local rows = {}
  if hasData() then
    table.insert(rows, { key = noctalia.tr("tip.today"), value = money(snap.daily) })
    table.insert(rows, { key = noctalia.tr("tip.week"), value = money(snap.weekly) })
    table.insert(rows, { key = noctalia.tr("tip.month"), value = money(snap.monthly) })
    table.insert(rows, { key = noctalia.tr("tip.total"), value = money(snap.total) })
    if type(snap.remaining) == "number" then
      table.insert(rows, { key = noctalia.tr("tip.remaining"), value = money(snap.remaining) })
    end
    if type(snap.limit) == "number" then
      table.insert(rows, { key = noctalia.tr("tip.limit"), value = money(snap.limit_remaining) .. " / " .. money(snap.limit) })
    end
    local t = clock(snap.ts)
    if t then
      table.insert(rows, { key = noctalia.tr("tip.updated"), value = t })
    end
  end
  if type(snap) == "table" and type(snap.error) == "string" then
    table.insert(rows, { key = noctalia.tr("tip.error"), value = snap.error })
  end
  if #rows == 0 then
    return noctalia.tr("widget.loading")
  end
  return rows
end

local function render()
  local glyph = "currency-dollar"

  if hasData() then
    local low = type(snap.remaining) == "number" and snap.remaining < 1.0
    local failed = type(snap.error) == "string"
    local accent = low and "error" or nil
    local glyphColor = failed and "error" or nil

    if barWidget.isVertical() then
      barWidget.render(ui.column({ align = "center" }, {
        ui.glyph({ name = glyph, color = glyphColor }),
        ui.label({ text = money(snap.daily), fontSize = 11, color = accent }),
      }))
    else
      local text = money(snap.daily)
      if type(snap.remaining) == "number" then
        text = text .. " · " .. money(snap.remaining)
      end
      barWidget.render(ui.row({ gap = 6, align = "center" }, {
        ui.glyph({ name = glyph, color = glyphColor }),
        ui.label({ text = text, color = accent }),
      }))
    end
  else
    barWidget.render(ui.row({ gap = 6, align = "center" }, {
      ui.glyph({ name = glyph, color = "error" }),
      ui.label({ text = "—" }),
    }))
  end

  barWidget.setTooltip(buildTooltip())
end

-- update() is the initial-load hook; the watcher drives later changes.
function update()
  noctalia.setUpdateInterval(300000)
  render()
end

noctalia.state.watch(SNAPSHOT_KEY, function(value)
  snap = value
  render()
end)

function onClick()
  noctalia.togglePanel(PANEL_ID)
end
