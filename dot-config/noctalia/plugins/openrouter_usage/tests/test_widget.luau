-- Widget test driver
local function renderedTexts()
  return STUB.collectTexts(STUB.rendered)
end

-- 1) empty state
STUB.stateData["or.snapshot"] = nil
update()
STUB.assertEq("placeholder dash", table.concat(renderedTexts(), ","), "—")
STUB.assertEq("tooltip is loading string", STUB.tooltips[#STUB.tooltips], "Lade …")

-- 2) full snapshot
noctalia.state.set("or.snapshot", {
  ts = 1700000000,
  daily = 0.601178935,
  weekly = 2.144711403,
  monthly = 2.249642678,
  total = 43.210099643,
  byok = 4.7537,
  total_credits = 50,
  total_usage = 45.303615923,
  remaining = 4.696384077,
  limit = nil,
  label = "sk-or-v1-878...033",
  error = nil,
})
STUB.assertEq("compact text", table.concat(renderedTexts(), " "), "$0.60 · $4.70")

local tip = STUB.tooltips[#STUB.tooltips]
STUB.assertEq("tooltip rows", #tip, 6) -- today, week, month, total, remaining, updated
STUB.assertEq("tooltip today key", tip[1].key, "Heute")
STUB.assertEq("tooltip today value", tip[1].value, "$0.60")
STUB.assertEq("tooltip remaining", tip[5].value, "$4.70")
STUB.assertEq("tooltip updated key", tip[6].key, "Stand")

-- 3) low balance uses error color, glyph normal
STUB.stateData["or.snapshot"] = nil
noctalia.state.set("or.snapshot", {
  ts = 1700000000, daily = 0.05, weekly = 1, monthly = 1, total = 1,
  remaining = 0.42, error = nil,
})
local labelNode = STUB.rendered.children[2]
STUB.assertEq("low balance color", labelNode.props.color, "error")

-- 4) stale error: error text in tooltip and error glyph color
noctalia.state.set("or.snapshot", {
  ts = 1700000000, daily = 0.05, weekly = 1, monthly = 1, total = 1,
  remaining = 9.99, error = "Netzwerkfehler",
})
tip = STUB.tooltips[#STUB.tooltips]
local last = tip[#tip]
STUB.assertEq("error row key", last.key, "Fehler")
STUB.assertEq("error row value", last.value, "Netzwerkfehler")
STUB.assertEq("error glyph color", STUB.rendered.children[1].props.color, "error")

-- 5) vertical bar shows glyph + daily only
STUB.vertical = true
noctalia.state.set("or.snapshot", {
  ts = 1700000000, daily = 0.6, weekly = 1, monthly = 1, total = 1, remaining = 4.7,
})
STUB.assertEq("vertical kind", STUB.rendered.kind, "column")
STUB.assertEq("vertical texts", table.concat(renderedTexts(), " "), "$0.60")
STUB.vertical = false

-- 6) click opens the panel
onClick()
STUB.assertEq("toggled panel id", STUB.toggledPanel, "dan/openrouter_usage:details")

if FAILED and FAILED > 0 then
  print("WIDGET TEST FAILURES: " .. FAILED)
else
  print("WIDGET TESTS PASSED")
end
