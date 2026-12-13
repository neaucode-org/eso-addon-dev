-- luajit test/screenlog.lua : the newest lines drawn on the screen, so that a recording of the game holds the last
-- thing logged before a crash (a crash writes no saved variables: the buffer's last lines go with it). The owner,
-- 2026-12-12: "you could display a terminal of logs on screen at all times, such that I can turn on game recording,
-- and when it crashes I can know what the latest thing happening was by looking at the video".
local S = dofile("test/eso_stub.lua")

local failed = {}
local function check(ok, what)
    print((ok and "ok   " or "FAIL ") .. what)
    if not ok then failed[#failed + 1] = what end
end
local function texts()
    local out = {}
    for i, line in ipairs(S.screen.lines) do out[i] = line.text end
    return table.concat(out, " || ")
end

local L, W, save = S.uiLoad()
L:SetEnabled(true)
local row = S.row("Show log on screen")
local items = row.items
local function choose(name)
    for i = 1, #items do
        if items[i].name == name then return row.setFunction(nil, name, items[i]) end
    end
    error("no item " .. name)
end

-- 1. off as installed: nothing shows, nothing is drawn, nothing runs
check(row.type == LibHarvensAddonSettings.ST_DROPDOWN and #items == 5 and items[1].name == "Off",
    "the row is a dropdown of Off and four corners (" .. #items .. " items, first " .. tostring(items[1].name) .. ")")
check(row.getFunction() == "Off" and S.screen.hidden == true, "off as installed: the control is hidden")
L:For("Alpha"):Buffer("before it was on")
check(#S.screen.lines == 0 and next(S.updates) == nil, "off: a line logged draws nothing and no update is registered")
check(S.screen.fade and S.screen.fade[1] == 0 and S.screen.fade[2] == 0, "its lines never fade")

-- 2. switched on: it shows in the corner chosen, with the buffer's newest lines first and a header
for i = 1, 14 do L:For("Alpha"):Buffer("old " .. i) end
choose("Top right")
check(S.screen.hidden == false, "switched on: the control shows")
check(S.screen.anchor and S.screen.anchor[1] == TOPRIGHT and S.screen.anchor[2] == GuiRoot and S.screen.anchor[3] == TOPRIGHT
    and S.screen.anchor[4] == -16 and S.screen.anchor[5] == 16, "anchored to the screen's top right corner, 16 in")
check(#S.screen.lines == 10 and S.screen.lines[10].text == "[Alpha] old 14" and S.screen.lines[1].text == "[Alpha] old 5",
    "the buffer's newest 10 lines are drawn first: " .. texts())
check(S.screen.lines[1].r < 1, "and grey: they were logged before it showed")
check(row.getFunction() == "Top right", "the row reads back the corner")
local update = S.updates.LibConsoleLoggerScreenLog
check(update ~= nil and update.ms == 250, "the header is written four times a second")
check(type(S.screen.header) == "string" and S.screen.header:find("game clock 1.0 s", 1, true) ~= nil
    and S.screen.header:find("scene none", 1, true) ~= nil, "the header at once: " .. tostring(S.screen.header))

-- 3. a line logged is drawn in the same call, with the game's clock in front
S.clockMs = 61500
L:For("Alpha"):Buffer("the trader opened")
local last = S.screen.lines[#S.screen.lines]
check(last.text == "61.5 [Alpha] the trader opened" and last.r == 1, "a line is drawn as it is logged, clock first: " .. last.text)
L:For("Beta"):Log("through Log too")
check(S.screen.lines[#S.screen.lines].text == "61.5 [Beta] through Log too", "Log draws as Buffer does")

-- 4. the header follows the game: clock, scene, memory
SCENE_MANAGER = { GetCurrentScene = function() return { GetName = function() return "gamepad_trading_house" end } end }
GetTotalUserAddOnMemoryPoolUsageMB = function() return 61.234 end
S.clockMs = 62000
update.fn()
check(S.screen.header:find("game clock 62.0 s | scene gamepad_trading_house | add-on memory 61.2 MB", 1, true) ~= nil,
    "the header after a tick: " .. S.screen.header)
check(S.screen.header:find("LOGGING IS OFF", 1, true) == nil, "with logging on it says nothing of logging")

-- 5. a long line is cut, never inside a character
local long = string.rep("é", 400)
L:For("Alpha"):Buffer(long)
last = S.screen.lines[#S.screen.lines].text
local body = last:match("^62%.0 %[Alpha%] (.*) %.%.%.$")
check(#last < 250 and body ~= nil and #body % 2 == 0 and body == string.rep("é", #body / 2),
    "a long line is cut to about two rows, between two characters, and ends \" ...\" (" .. #last .. " bytes)")

-- 6. the selected scope filters the screen as it filters chat and the dialog
L:SetScope("Beta")
local before = #S.screen.lines
L:For("Alpha"):Buffer("not shown"); L:For("Beta"):Buffer("shown")
check(#S.screen.lines == before + 1 and S.screen.lines[#S.screen.lines].text == "62.0 [Beta] shown", "under scope Beta only Beta's lines are drawn")
L:SetScope("")

-- 7. logging switched off: nothing new is drawn, and the header says why
L:SetEnabled(false)
before = #S.screen.lines
L:For("Alpha"):Buffer("dropped")
update.fn()
check(#S.screen.lines == before and S.screen.header:find("LOGGING IS OFF", 1, true) ~= nil, "logging off: no line, and the header says so")
L:SetEnabled(true)
L:For("Alpha"):Buffer("kept across the load")

-- 8. the choice is saved: the next UI load shows it at once, the saved buffer's newest lines first
save()
L, W, save = S.uiLoad()
check(S.screen.hidden == false and S.screen.anchor and S.screen.anchor[1] == TOPRIGHT, "after a UI load it shows where it was")
check(#S.screen.lines == 2 and S.screen.lines[1].text == "[Alpha] kept across the load"
    and S.screen.lines[2].text:find("UI loaded", 1, true) ~= nil, "with the saved buffer's lines and this load's marker: " .. texts())
check(S.updates.LibConsoleLoggerScreenLog ~= nil, "and its header runs")

-- 9. moved to another corner: no second set of earlier lines
row = S.row("Show log on screen"); items = row.items
before = #S.screen.lines
choose("Bottom left")
check(S.screen.anchor[1] == BOTTOMLEFT and S.screen.anchor[4] == 16 and S.screen.anchor[5] == -16 and #S.screen.lines == before,
    "moved to the bottom left, its lines as they were")

-- 10. switched off: hidden, the update gone, nothing drawn
choose("Off")
before = #S.screen.lines
L:For("Alpha"):Buffer("after off")
check(S.screen.hidden == true and S.updates.LibConsoleLoggerScreenLog == nil and #S.screen.lines == before,
    "switched off: hidden, no update, no line drawn")
save()
L, W, save = S.uiLoad()
check(S.screen.hidden == true and next(S.updates) == nil, "and off stays off across a UI load")
check(S.longestSavedString() < 2000, "nothing saved is 2000 bytes or more")

-- 11. a draw that throws ends nobody's call: the line is buffered, the log on screen goes off and says why
row = S.row("Show log on screen"); items = row.items
choose("Top left")
check(S.screen.hidden == false, "on again")
local add = getmetatable(S.screen.buffer).__index
add.AddMessage = function() error("the engine refused") end
local ok = pcall(function() L:For("Alpha"):Buffer("logged while the draw throws") end)
local kept = W.BufferGetLines()
check(ok, "the add-on's call returns")
check(kept[#kept - 1] == "[Alpha] logged while the draw throws", "its line is in the buffer: " .. tostring(kept[#kept - 1]))
check(kept[#kept]:find("the log on screen is switched off until the next UI load: a line failed", 1, true) ~= nil
    and kept[#kept]:find("the engine refused", 1, true) ~= nil, "one line says why: " .. kept[#kept])
check(S.screen.hidden == true and S.updates.LibConsoleLoggerScreenLog == nil, "it is off: hidden, no update")
local count = #kept
L:For("Alpha"):Buffer("the next line")
check(#W.BufferGetLines() == count + 1, "the next line is buffered and nothing more is said")
choose("Top right")
check(S.screen.hidden == true, "and it stays off for this UI load, whatever the row is set to")

if #failed > 0 then
    error(#failed .. " screen log checks failed:\n  " .. table.concat(failed, "\n  "), 0)
end
print("SCREEN LOG TESTS PASSED")
