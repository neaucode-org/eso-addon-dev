-- Offline test: load the add-on's files in manifest order under engine stand-ins, fire its load event, run /fb.
--   luajit -joff projects/foobar-addon/test/run.lua      (from the repository root, or with any working directory)
local here = (arg and arg[0] or ""):match("^(.*)/test/run%.lua$") or "."
local src = here .. "/src/"

local failures = 0
local function check(cond, what)
    if not cond then failures = failures + 1; print("FAIL " .. what) end
end

-- Stand-ins: only what the add-on touches, each recording what it was asked.
local handlers = {}
EVENT_MANAGER = {
    RegisterForEvent = function(_, name, event, fn)
        local key = name .. "/" .. tostring(event)
        assert(handlers[key] == nil, "a second handler for " .. key .. " is rejected by the game")
        handlers[key] = fn
    end,
    UnregisterForEvent = function(_, name, event) handlers[name .. "/" .. tostring(event)] = nil end,
}
EVENT_ADD_ON_LOADED, EVENT_PLAYER_ACTIVATED = 65536, 131072
SLASH_COMMANDS = {}
local saved = {}
ZO_SavedVars = {
    NewAccountWide = function(_, name, version, namespace, defaults)
        saved[name] = saved[name] or {}
        return setmetatable(saved[name], { __index = defaults })
    end,
}
local lines = {}
LibConsoleLogger = { Log = function(_, text) lines[#lines + 1] = text end }

-- The manifest's file list, in order.
local files = {}
for line in io.lines(src .. "FooBar.addon") do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^##") then files[#files + 1] = line end
end
for _, f in ipairs(files) do
    assert(loadfile(src .. f))()
end

handlers["FooBar/" .. EVENT_ADD_ON_LOADED](EVENT_ADD_ON_LOADED, "SomeOtherAddOn")
check(SLASH_COMMANDS["/fb"] == nil, "another add-on's load event leaves FooBar alone")
handlers["FooBar/" .. EVENT_ADD_ON_LOADED](EVENT_ADD_ON_LOADED, "FooBar")
check(type(SLASH_COMMANDS["/fb"]) == "function", "the load event registers /fb")
check(handlers["FooBar/" .. EVENT_ADD_ON_LOADED] == nil, "the load handler unregisters itself")
check(lines[#lines] == "[FooBar] Loaded v0.0.6", "it logs its load")

SLASH_COMMANDS["/fb"]("test hello world")
check(lines[#lines] == "Received arguments: hello world", "/fb test logs its arguments")
SLASH_COMMANDS["/fb"]("nope")
check(lines[#lines] == "[FooBar] Unknown command: nope", "an unknown command says so")

print(failures == 0 and "ok" or (failures .. " failed"))
os.exit(failures == 0 and 0 or 1)
