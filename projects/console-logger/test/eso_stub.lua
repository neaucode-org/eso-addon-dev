-- test/eso_stub.lua : the parts of the game the library touches, enough to run it through whole UI loads.
-- local S = dofile("test/eso_stub.lua"); local L, W, save = S.uiLoad()
local function d() end
_G.d = d

local S = {
    disk = nil,    -- what the game keeps between UI loads: the saved variables, as plain data
    chat = {},     -- system messages sent to chat this load
    opened = {},   -- URLs the library asked the browser to open this load
    handlers = {}, -- event handlers registered this load, by event
    settings = {}, -- rows given to the settings panel this load
    shown = nil,   -- the text last set on the log dialog
    later = {},    -- callbacks queued with zo_callLater this load, by id
    laterId = 0,
    screen = nil,  -- the screen log's control this load: hidden, anchor, header, lines (each { text, r, g, b })
    updates = {},  -- functions registered with RegisterForUpdate this load, by name: { fn, ms }
    clockMs = 1000, -- the game's clock
}

local function serialize(v)
    if type(v) ~= "table" then return v end
    assert(getmetatable(v) == nil, "saved table carries a metatable")
    local out = {}
    for k, val in pairs(v) do out[serialize(k)] = serialize(val) end
    return out
end

---The longest string anywhere in what the game would save, keys included: the game saves none of 2000 bytes.
---@return number bytes
function S.longestSavedString()
    local longest = 0
    local function walk(v)
        if type(v) == "string" then
            if #v > longest then longest = #v end
        elseif type(v) == "table" then
            for k, val in pairs(v) do walk(k); walk(val) end
        end
    end
    walk(S.disk)
    return longest
end

local order = {}
for line in io.lines("src/LibConsoleLogger.addon") do if line:match("^%S+%.lua$") then order[#order + 1] = line end end

---One UI load: a fresh Lua state for the library, the saved variables read from S.disk, ADD_ON_LOADED fired.
---@return table L the library
---@return table W its WebExport module
---@return fun() save write the saved variables out, as the game does at a loading screen
function S.uiLoad()
    LibConsoleLogger = nil
    S.chat, S.opened, S.handlers, S.settings, S.shown = {}, {}, {}, {}, nil
    local store = S.disk and serialize(S.disk) or {}
    EVENT_ADD_ON_LOADED, EVENT_WEB_BROWSER_OPENED, EVENT_WEB_BROWSER_CLOSED, EVENT_LUA_ERROR = 1, 2, 3, 4
    EVENT_MANAGER = {
        RegisterForEvent = function(_, _, event, fn) S.handlers[event] = fn end,
        UnregisterForEvent = function(_, _, event) S.handlers[event] = nil end,
        RegisterForUpdate = function(_, name, ms, fn) S.updates[name] = { fn = fn, ms = ms } end,
        UnregisterForUpdate = function(_, name) S.updates[name] = nil end,
    }
    S.updates = {}
    TOPLEFT, TOPRIGHT, BOTTOMLEFT, BOTTOMRIGHT = 3, 9, 6, 12
    GuiRoot = {}
    ZO_SavedVars = { NewAccountWide = function(_, _, _, _, defaults)
        for k, v in pairs(defaults) do if store[k] == nil then store[k] = v end end
        return setmetatable({}, { __index = store, __newindex = function(_, k, v) store[k] = v end })
    end }
    S.clockMs = 1000
    GetGameTimeMilliseconds = function() return S.clockMs end
    GetTimeStamp = function() return 1794700000 end
    S.later, S.laterId = {}, 0
    zo_callLater = function(fn, ms)
        S.laterId = S.laterId + 1
        S.later[S.laterId] = { fn = fn, ms = ms or 0 }
        return S.laterId
    end
    zo_removeCallLater = function(id) S.later[id] = nil end
    CHAT_ROUTER = { AddSystemMessage = function(_, message) S.chat[#S.chat + 1] = message end }
    RequestOpenUnsafeURL = function(url) S.opened[#S.opened + 1] = url end
    -- the settings library: a panel that keeps the rows it is given, and the name it was added under (the
    -- name the console's add-on settings list shows and sorts by)
    S.addonName = nil
    LibHarvensAddonSettings = { ST_SECTION = 1, ST_CHECKBOX = 2, ST_SLIDER = 3, ST_BUTTON = 4, ST_LABEL = 5, ST_DROPDOWN = 6,
        AddAddon = function(_, name)
            S.addonName = name
            return { AddSetting = function(_, row) S.settings[#S.settings + 1] = row end }
        end }
    -- the log dialog's control: every child is the control itself, and it remembers the text it is given
    ZO_Object = { Subclass = function() local class = {}; class.__index = class; return class end,
        New = function(class) return setmetatable({}, class) end }
    ZO_FadeSceneFragment = { New = function() return {} end }
    GAMEPAD_DIALOGS = { CUSTOM = 1, PARAMETRIC = 2 }
    ZO_Dialogs_RegisterCustomDialog = function() end
    zo_strformat = tostring
    for _, f in ipairs(order) do assert(loadfile("src/" .. f))() end
    local control = {}
    control.GetNamedChild = function() return control end
    control.SetText = function(_, text) S.shown = text end
    control.IsHidden = function() return false end
    control.SetScrollIndicatorEnabled = function() end
    LibConsoleLoggerLogDialog_OnInitialized(control)
    -- the screen log's control: hidden as its XML has it, a header label and the game's text buffer of lines.
    -- A userdata, as every control the engine hands out is: a guard that asks for a table fails here too.
    local function Control(methods)
        local proxy = newproxy(true)
        getmetatable(proxy).__index = methods
        return proxy
    end
    local screen = { hidden = true, anchor = nil, header = nil, lines = {}, fade = nil, buffer = nil }
    S.screen = screen
    local headerLabel = Control({ SetText = function(_, text) screen.header = text end })
    local buffer = Control({
        AddMessage = function(_, text, r, g, b) screen.lines[#screen.lines + 1] = { text = text, r = r, g = g, b = b } end,
        Clear = function() screen.lines = {} end,
        SetLineFade = function(_, begin, duration) screen.fade = { begin, duration } end,
    })
    screen.buffer = buffer
    LibConsoleLoggerScreenLog_OnInitialized(Control({
        GetNamedChild = function(_, name) return name == "Header" and headerLabel or name == "Lines" and buffer or nil end,
        SetHidden = function(_, hidden) screen.hidden = hidden end,
        ClearAnchors = function() screen.anchor = nil end,
        SetAnchor = function(_, point, to, relative, x, y) screen.anchor = { point, to, relative, x, y } end,
    }))
    S.handlers[EVENT_ADD_ON_LOADED](EVENT_ADD_ON_LOADED, "LibConsoleLogger")
    return LibConsoleLogger, LibConsoleLogger.WebExport, function() S.disk = serialize(store) end
end

---The game fires an event.
function S.fire(event, ...)
    assert(S.handlers[event], "a handler is registered for event " .. tostring(event))(event, ...)
end

---The settings row with this label.
function S.row(label)
    for i = 1, #S.settings do if S.settings[i].label == label then return S.settings[i] end end
    error("no settings row " .. label)
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local function decode(b64)
    local out, bits, n = {}, 0, 0
    for c in b64:gmatch("[%w%-_]") do
        bits = bits * 64 + (B64:find(c, 1, true) - 1)
        n = n + 6
        if n >= 8 then
            n = n - 8
            out[#out + 1] = string.char(math.floor(bits / 2 ^ n))
            bits = bits % 2 ^ n
        end
    end
    return table.concat(out)
end

---What a receiver makes of one request. Text sent as it is ("d") is decoded here; a packed chunk ("z") goes
---through the receiver that serves a real export (src/log_receiver.py --decode, python3), so the tests read
---the wire the way the Mac does.
---@param url string
---@return string
function S.receive(url)
    if not url:find("?z=", 1, true) then
        return decode(url:match("%?d=(.+)$"))
    end
    local path = os.tmpname()
    local file = assert(io.open(path, "w"))
    file:write(url, "\n")
    file:close()
    local pipe = assert(io.popen("python3 src/log_receiver.py --decode < '" .. path .. "'", "r"))
    local out = pipe:read("*a")
    pipe:close()
    os.remove(path)
    return out
end

---Time passes: the queued callbacks due within maxMs run (a callback queues the next chunk 25 ms after the
---browser closes; the wait for the browser to open is 10 s).
---@param maxMs number
function S.pass(maxMs)
    local due = {}
    for id, entry in pairs(S.later) do
        if entry.ms <= maxMs then due[#due + 1] = id end
    end
    table.sort(due)
    for _, id in ipairs(due) do
        local entry = S.later[id]
        if entry then
            S.later[id] = nil
            entry.fn(id)
        end
    end
end

---The browser opens and the user closes it: one export chunk delivered, and the next one asked for.
---Returns what a receiver decodes.
---@return string
function S.deliver()
    local url = assert(S.opened[#S.opened], "an export opened the browser")
    S.fire(EVENT_WEB_BROWSER_OPENED)
    S.fire(EVENT_WEB_BROWSER_CLOSED)
    S.pass(1000)
    return S.receive(url)
end

return S
