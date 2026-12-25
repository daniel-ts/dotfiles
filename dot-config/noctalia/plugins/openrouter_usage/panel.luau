--!nonstrict
-- OpenRouter usage details panel ([[panel]] entry).
--
-- Opened by left-clicking the bar widget. Shows the remaining credit balance,
-- today/week/month/total usage, the optional key limit and the data timestamp.

local SNAPSHOT_KEY = "or.snapshot"
local REFRESH_KEY = "or.refresh"
local ACTIVITY_URL = "https://openrouter.ai/activity"

local snap = noctalia.state.get(SNAPSHOT_KEY)
local isOpen = false

local function money(v)
  if type(v) ~= "number" then
    return "—"
  end
  return string.format("$%.2f", v)
end

local function hasData()
  return type(snap) == "table" and type(snap.daily) == "number"
end

local function statRow(label, value, color)
  return ui.row({ align = "center", justify = "space_between", gap = 8 }, {
    ui.label({ text = label, color = "on_surface_variant" }),
    ui.label({ text = value, color = color or "on_surface", fontWeight = "medium" }),
  })
end

local function render()
  if not isOpen then
    return
  end

  local header = ui.row({ align = "center", justify = "space_between", gap = 8 }, {
    ui.row({ align = "center", gap = 8 }, {
      ui.glyph({ name = "currency-dollar", size = 18, color = "primary" }),
      ui.label({ text = "OpenRouter", fontSize = 16, fontWeight = "bold" }),
    }),
    ui.row({ align = "center", gap = 4 }, {
      ui.button({
        glyph = "refresh",
        variant = "ghost",
        controlSize = "sm",
        tooltip = noctalia.tr("panel.refresh"),
        onClick = "onRefresh",
      }),
      ui.button({
        glyph = "close",
        variant = "ghost",
        controlSize = "sm",
        tooltip = noctalia.tr("panel.close"),
        onClick = "onCloseClicked",
      }),
    }),
  })

  local body = {}

  if hasData() then
    local remaining = snap.remaining
    local low = type(remaining) == "number" and remaining < 1.0

    -- Balance card with a used/credits progress bar.
    local card = {
      ui.label({
        text = noctalia.tr("panel.balance"),
        fontSize = 12,
        color = "on_surface_variant",
        textAlign = "center",
      }),
      ui.label({
        text = money(remaining),
        fontSize = 30,
        fontWeight = "bold",
        color = low and "error" or "primary",
        textAlign = "center",
      }),
    }
    if type(snap.total_credits) == "number" and snap.total_credits > 0 and type(snap.total_usage) == "number" then
      local used = math.clamp(snap.total_usage / snap.total_credits, 0, 1)
      table.insert(card, ui.progress({
        progress = used,
        height = 6,
        fill = low and "error" or "primary",
      }))
      table.insert(card, ui.label({
        text = money(snap.total_usage) .. " / " .. money(snap.total_credits),
        fontSize = 11,
        color = "on_surface_variant",
        textAlign = "center",
      }))
    end
    table.insert(body, ui.column({
      gap = 6,
      padding = 14,
      fill = "surface_container/0.4",
      radius = 10,
    }, card))

    -- Usage rows.
    local rows = {
      statRow(noctalia.tr("panel.today"), money(snap.daily)),
      statRow(noctalia.tr("panel.week"), money(snap.weekly)),
      statRow(noctalia.tr("panel.month"), money(snap.monthly)),
      statRow(noctalia.tr("panel.total"), money(snap.total)),
    }
    if type(snap.byok) == "number" and snap.byok > 0 then
      table.insert(rows, statRow(noctalia.tr("panel.byok"), money(snap.byok)))
    end
    if type(snap.limit) == "number" then
      table.insert(rows, statRow(noctalia.tr("panel.limit"), money(snap.limit)))
      table.insert(rows, statRow(noctalia.tr("panel.limit_remaining"), money(snap.limit_remaining)))
    end
    table.insert(body, ui.column({ gap = 10 }, rows))

    -- Footer metadata.
    local meta = {}
    if type(snap.ts) == "number" then
      table.insert(meta, ui.label({
        text = noctalia.tr("panel.updated") .. ": " .. os.date("%d.%m.%Y %H:%M", snap.ts),
        fontSize = 11,
        color = "on_surface_variant",
      }))
    end
    if type(snap.label) == "string" and snap.label ~= "" then
      table.insert(meta, ui.label({
        text = noctalia.tr("panel.key") .. ": " .. snap.label,
        fontSize = 11,
        color = "on_surface_variant",
      }))
    end
    if #meta > 0 then
      table.insert(body, ui.column({ gap = 4 }, meta))
    end
  else
    table.insert(body, ui.label({
      text = noctalia.tr("panel.loading"),
      color = "on_surface_variant",
      textAlign = "center",
    }))
  end

  if type(snap) == "table" and type(snap.error) == "string" and snap.error ~= "" then
    table.insert(body, ui.column({
      gap = 4,
      padding = 10,
      fill = "error/0.12",
      radius = 8,
    }, {
      ui.label({
        text = snap.error,
        color = "error",
        fontSize = 12,
      }),
    }))
    if snap.error == noctalia.tr("err.no_key") then
      table.insert(body, ui.label({
        text = noctalia.tr("panel.no_key_hint"),
        fontSize = 11,
        color = "on_surface_variant",
      }))
    end
  end

  table.insert(body, ui.row({ align = "center", justify = "end", gap = 8 }, {
    ui.button({
      text = noctalia.tr("panel.activity"),
      glyph = "external-link",
      variant = "secondary",
      controlSize = "sm",
      onClick = "onOpenActivity",
    }),
  }))

  panel.render(ui.column({ gap = 14, padding = 16, flexGrow = 1 }, {
    header,
    ui.scroll({ gap = 14, flexGrow = 1 }, body),
  }))
end

function onRefresh()
  noctalia.state.set(REFRESH_KEY, noctalia.nowMs())
end

function onCloseClicked()
  panel.close()
end

function onOpenActivity()
  noctalia.runAsync({ "xdg-open", ACTIVITY_URL })
end

function onOpen()
  isOpen = true
  snap = noctalia.state.get(SNAPSHOT_KEY)
  render()
end

function onClose()
  isOpen = false
end

noctalia.state.watch(SNAPSHOT_KEY, function(value)
  snap = value
  if isOpen then
    render()
  end
end)
