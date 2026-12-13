-- luajit test/settings.lua : the settings page. Its entry in the console's add-on settings list reads "Console Logger",
-- so it sorts near the top (before "Cooldown Tracker"); its first control is the export button, above every submenu,
-- so opening the page and pressing confirm once starts an export; every control the page had is still on it.
-- The owner, 2026-12-07: "I want to go to the add-on settings for console logger and just click a button and start
-- the export, 99% of the time."
local S = dofile("test/eso_stub.lua")

local L, W = S.uiLoad()
local LAS = LibHarvensAddonSettings

local function label(row)
    local text = row.label
    if type(text) == "function" then text = text() end
    return tostring(text)
end

local function kind(row)
    for name, value in pairs(LAS) do
        if type(name) == "string" and name:match("^ST_") and value == row.type then return name end
    end
    return "?"
end

-- The page in order, as the report lists it.
local lines = {}
for i, row in ipairs(S.settings) do lines[i] = string.format("  %2d %-12s %s", i, kind(row), label(row)) end
print("registered as: " .. tostring(S.addonName))
print("controls in order:\n" .. table.concat(lines, "\n"))

-- What the console shows when the page opens. LibHarvensAddonSettings 2.2.0 (Console/Settings.lua, SetupSections and
-- CreateControls) gives every row after a section to that section, a submenu entered with confirm; the page itself
-- lists the rows before the first section, then the sections.
local top, inSection = {}, false
for _, row in ipairs(S.settings) do
    if row.type == LAS.ST_SECTION then
        inSection = true
        top[#top + 1] = row
    elseif not inSection then
        top[#top + 1] = row
    end
end
local topLines = {}
for i, row in ipairs(top) do topLines[i] = string.format("  %2d %-12s %s", i, kind(row), label(row)) end
print("page as it opens on the console:\n" .. table.concat(topLines, "\n"))

local failed = {}
local function check(ok, what)
    print((ok and "ok   " or "FAIL ") .. what)
    if not ok then failed[#failed + 1] = what end
end

-- 1. the name in the add-on settings list
check(S.addonName == "Console Logger", "the add-on settings list shows \"Console Logger\" (got " .. tostring(S.addonName) .. ")")
check(tostring(S.addonName) < "Cooldown Tracker", "it sorts before \"Cooldown Tracker\" (the list sorts names with <)")

-- 2. the export button is the first control, above every submenu
local first = S.settings[1]
check(first ~= nil and first.type == LAS.ST_BUTTON and label(first) == "Export buffered logs",
    "the first control is the export button (got " .. (first and (kind(first) .. " " .. label(first)) or "none") .. ")")
local exportAt, firstSectionAt
for i, row in ipairs(S.settings) do
    if not exportAt and row.type == LAS.ST_BUTTON and label(row) == "Export buffered logs" then exportAt = i end
    if not firstSectionAt and row.type == LAS.ST_SECTION then firstSectionAt = i end
end
check(exportAt ~= nil and firstSectionAt ~= nil and exportAt < firstSectionAt,
    "the export button comes before every submenu (export at " .. tostring(exportAt) .. ", first submenu at " .. tostring(firstSectionAt) .. ")")
check(top[1] ~= nil and top[1].type == LAS.ST_BUTTON and label(top[1]) == "Export buffered logs",
    "the page opens on the export button")

-- 3. pressing it once starts an export
L:SetEnabled(true)
W.SetUrl("192.168.1.50:7878")
L:Log("a line to export")
local exportRow = S.settings[exportAt or 1]
exportRow.clickHandler()
check(#S.opened == 1 and S.opened[1]:find("^http://192%.168%.1%.50:7878/?%?") ~= nil,
    "pressing it once opens the first chunk of an export (" .. #S.opened .. " opened)")

-- 4. nothing the page had is gone: every control of 0.8.0 but the renamed "Export" submenu is still there, once,
-- and the one row added since: where the log shows on the screen (0.9.0)
local wanted = {
    "DROPDOWN Show log on screen",
    "SECTION Past exports", "SECTION For addon developers",
    "CHECKBOX Enable logging", "CHECKBOX Log to chat", "SLIDER Buffer size", "BUTTON Export URL", "LABEL How it works",
    "CHECKBOX Compress exports", "DROPDOWN Scope", "CHECKBOX Include errors", "BUTTON View logs",
    "BUTTON Export buffered logs", "BUTTON Clear buffered logs", "DROPDOWN Past export", "DROPDOWN Chunks to send again",
    "BUTTON Send past export again", "LABEL Call this library from your addon's Lua code. Select this row for usage instructions.",
}
local have, sections = {}, 0
for _, row in ipairs(S.settings) do
    local key = kind(row):gsub("^ST_", "") .. " " .. label(row):match("^[^:]*")
    have[key] = (have[key] or 0) + 1
    if row.type == LAS.ST_SECTION then sections = sections + 1 end
end
for _, key in ipairs(wanted) do check(have[key] == 1, "still on the page, once: " .. key) end
check(sections == 3, "three submenus, as before (" .. sections .. ")")
check(#S.settings == #wanted + 1, "no control added or lost: " .. #S.settings .. " rows")

if #failed > 0 then
    error(#failed .. " settings checks failed:\n  " .. table.concat(failed, "\n  "), 0)
end
print("SETTINGS TESTS PASSED")
