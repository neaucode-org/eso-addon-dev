-- luajit test/confirm.lua : the confirm trial (0.9.2). Where the add-ons' UI holds ConfirmOpenURL, 1.5 s after a
-- chunk is asked for and while no browser has opened, the game's own frame (DIRECTIONAL_INPUT's update running
-- ZO_MostRecentEventHandler.OnUpdate) calls it with the chunk's URL through pcall; a line says what happened. Where it
-- is not there, one line says so and nothing is called.
-- ZO_MostRecentEventHandler.OnUpdate is the game's own (libraries/zo_mostrecenteventhandler); DIRECTIONAL_INPUT is a
-- stand-in of the game's (libraries/zo_directionalinput/zo_directionalinput.lua: Activate :65-86 puts the object and
-- its control in two lists, OnUpdate :152-176 runs each object's UpdateDirectionalInput, last first, with `updating`
-- set, then the queued operations).
local S = dofile("test/eso_stub.lua")
local ESOUI = (os.getenv("ESOUI_SRC") or "../../env/reference/esoui/esoui") .. "/"

local function LoadGameFunction(path, first, size)
    local lines, inside = {}, false
    for line in io.lines(ESOUI .. path) do
        line = line:gsub("\r$", "")
        if line == first then inside = true end
        if inside then
            lines[#lines + 1] = line
            if line == "end" then break end
        end
    end
    assert(#lines == size, first .. " is no longer " .. size .. " lines in " .. path)
    return table.concat(lines, "\n")
end
local ON_UPDATE = LoadGameFunction("libraries/zo_mostrecenteventhandler/zo_mostrecenteventhandler.lua", "function ZO_MostRecentEventHandler:OnUpdate()", 6)

local function Game(confirm)
    local L, W = S.uiLoad()
    ZO_ClearNumericallyIndexedTable = function(t) for i = #t, 1, -1 do t[i] = nil end end
    ZO_MostRecentEventHandler = {}
    assert(loadstring(ON_UPDATE))()
    local input = { inputObjects = {}, inputControls = {}, queuedActivationOperations = {}, updating = false }
    function input:Activate(object, control)
        assert(not self.updating, "an activation while the update runs is queued in the game; not modelled")
        self.inputObjects[#self.inputObjects + 1] = object
        self.inputControls[#self.inputControls + 1] = control
    end
    function input:OnUpdate()
        self.updating = true
        for index = #self.inputObjects, 1, -1 do
            self.inputObjects[index]:UpdateDirectionalInput(0.016)
        end
        self.updating = false
    end
    DIRECTIONAL_INPUT = input
    ConfirmOpenURL = confirm
    IsProtectedFunction = function(name) return false end
    ESO_Dialogs = {}
    L:SetEnabled(true)
    W.SetUrl("192.168.0.191:7878")
    return L, W, input
end

---A frame: the game's directional input update, then every add-on update registered.
local function Frame(input)
    input:OnUpdate()
    local names = {}
    for name in pairs(S.updates) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local entry = S.updates[name]
        if entry then entry.fn() end
    end
end

local function Lines(W, pattern)
    local found = {}
    for _, line in ipairs(W.BufferGetLines(nil, true)) do
        if line:find(pattern, 1, true) then found[#found + 1] = line end
    end
    return found
end

-- 1. ConfirmOpenURL there: called by the game's frame with the chunk's URL, 1.5 s after the ask, once.
do
    local calls = {}
    local L, W, input = Game(function(url) calls[#calls + 1] = url end)
    for i = 1, 5 do L:Buffer("[Alpha] line " .. i) end
    assert(L:Export() == true)
    local url = assert(S.opened[#S.opened], "the chunk was asked for")
    S.pass(1000)
    assert(#input.inputObjects == 0, "nothing before 1.5 s")
    S.pass(1500)
    local probe = Lines(W, "confirm trial: ConfirmOpenURL")
    assert(#probe == 1 and probe[1]:find("ConfirmOpenURL function (protected: false)", 1, true), "one probe line: " .. tostring(probe[1]))
    assert(#input.inputObjects == 1, "at 1.5 s, one object on the game's directional input")
    assert(input.inputObjects[1].handlerFunction == pcall and input.inputObjects[1].UpdateDirectionalInput == ZO_MostRecentEventHandler.OnUpdate,
        "the game's OnUpdate, calling through pcall")
    Frame(input)
    assert(#calls == 1 and calls[1] == url, "the game's frame called ConfirmOpenURL once, with the chunk's URL")
    assert(#input.inputObjects == 0 and #input.inputControls == 0, "and the object is taken out again")
    assert(#Lines(W, "the game's frame called ConfirmOpenURL") == 1, "a line says it was called")
    S.fire(EVENT_WEB_BROWSER_OPENED)
    assert(#Lines(W, "the browser opened") == 1, "a line says when the browser opened after it")
    Frame(input)
    assert(#calls == 1, "not called again")
end

-- 2. The browser opened before 1.5 s (the player pressed Yes): nothing is called.
do
    local calls = 0
    local L, W, input = Game(function() calls = calls + 1 end)
    L:Buffer("[Alpha] one")
    assert(L:Export() == true)
    S.fire(EVENT_WEB_BROWSER_OPENED)
    S.pass(1500)
    Frame(input)
    assert(calls == 0 and #input.inputObjects == 0, "an open browser is not confirmed again")
end

-- 3. A refusal (the engine's private-function error) is caught by pcall: the frame goes on, the object goes.
do
    local L, W, input = Game(function() error("private function 'ConfirmOpenURL' from insecure code") end)
    L:Buffer("[Alpha] one")
    assert(L:Export() == true)
    S.pass(1500)
    local ok, err = pcall(Frame, input)
    assert(ok, "the game's update does not throw: " .. tostring(err))
    assert(not input.updating and #input.inputObjects == 0, "the update ends and the object is taken out")
    assert(#Lines(W, "the game's frame called ConfirmOpenURL") == 1, "the call was made (what it did shows in the browser opening or not)")
end

-- 4. ConfirmOpenURL not there: one line says so, nothing goes on the game's directional input.
do
    local L, W, input = Game(nil)
    L:Buffer("[Alpha] one")
    assert(L:Export() == true)
    S.pass(1500)
    local probe = Lines(W, "confirm trial: ConfirmOpenURL")
    assert(#probe == 1 and probe[1]:find("ConfirmOpenURL nil", 1, true), "the probe line says it is not there: " .. tostring(probe[1]))
    Frame(input)
    assert(#input.inputObjects == 0, "nothing activated")
    S.deliver()
    assert(#Lines(W, "confirm trial: ConfirmOpenURL") == 1, "the probe line once a UI load")
end

print("CONFIRM TESTS PASSED")
