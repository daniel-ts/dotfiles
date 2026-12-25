-- Panel test driver
local SNAP_FULL = {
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
}

-- 1) open with data
noctalia.state.set("or.snapshot", SNAP_FULL)
onOpen()
local texts = STUB.collectTexts(STUB.panelRendered)
local joined = table.concat(texts, " | ")
STUB.assertContains("panel shows balance", texts, "$4.70")
STUB.assertContains("panel shows today", texts, "Tagesverbrauch")
STUB.assertContains("panel shows today value", texts, "$0.60")
STUB.assertContains("panel shows week value", texts, "$2.14")
STUB.assertContains("panel shows month value", texts, "$2.25")
STUB.assertContains("panel shows total", texts, "$43.21")
STUB.assertContains("panel shows BYOK", texts, "$4.75")
STUB.assertContains("panel shows used/total", texts, "$45.30 / $50.00")
STUB.assertContains("panel shows key label", texts, "sk-or-v1-878...033")
STUB.assertContains("panel shows updated", texts, "Stand:")

local refreshBtns = STUB.findButton(STUB.panelRendered, "refresh")
STUB.assertEq("refresh button", #refreshBtns, 1)
local actBtns = STUB.findButton(STUB.panelRendered, "Activity öffnen")
STUB.assertEq("activity button", #actBtns, 1)

-- 2) refresh button handler triggers the service
onRefresh()
STUB.assertEq("refresh key set", type(STUB.stateData["or.refresh"]), "number")

-- 3) open activity calls xdg-open
STUB.asyncCalls = {}
onOpenActivity()
STUB.assertEq("xdg-open argv", table.concat(STUB.asyncCalls[1], " "), "xdg-open https://openrouter.ai/activity")

-- 4) error state with no data
STUB.stateData["or.snapshot"] = nil
noctalia.state.set("or.snapshot", { error = "Kein Key in libsecret gefunden" })
texts = STUB.collectTexts(STUB.panelRendered)
joined = table.concat(texts, " | ")
STUB.assertContains("error shown", texts, "Kein Key in libsecret gefunden")
STUB.assertContains("key hint shown", texts, "secret-tool store")
STUB.assertContains("loading label", texts, "Lade Daten …")

-- 5) limit shown when present
noctalia.state.set("or.snapshot", {
  ts = 1700000000, daily = 0.1, weekly = 0.5, monthly = 2.5, total = 2.5,
  total_credits = 50, total_usage = 47.5, remaining = 2.5,
  limit = 10, limit_remaining = 7.5, label = "sk-or-limit", error = nil,
})
texts = STUB.collectTexts(STUB.panelRendered)
STUB.assertContains("limit row", texts, "Key-Limit")
STUB.assertContains("limit value", texts, "$10.00")
STUB.assertContains("limit remaining", texts, "$7.50")

-- 6) closed panel: close button sets flag, state change after close does not render
onCloseClicked()
STUB.assertEq("panel closed", STUB.panelClosed, true)
local lastTree = STUB.panelRendered
noctalia.state.set("or.snapshot", SNAP_FULL)
STUB.assertEq("no render while closed", STUB.panelRendered, lastTree)

if FAILED and FAILED > 0 then
  print("PANEL TEST FAILURES: " .. FAILED)
else
  print("PANEL TESTS PASSED")
end
