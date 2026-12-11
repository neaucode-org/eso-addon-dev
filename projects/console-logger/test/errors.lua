-- luajit test/errors.lua : the game's Lua errors are recorded under the Errors scope, and come along with
-- the selected scope unless "Include errors" is switched off
local S = dofile("test/eso_stub.lua")

local TRACE = "user:/AddOns/TravelWheel/TravelWheel.lua:42: attempt to index a nil value\nstack traceback:\n"
    .. "user:/AddOns/TravelWheel/TravelWheel.lua:42: in function 'Open'\n\t<Locals> self = [table:1] </Locals>"

-- logging disabled: an error is dropped, like every other line
local L, W, save = S.uiLoad()
S.fire(EVENT_LUA_ERROR, TRACE, 1)
assert(W.BufferCount() == 0, "nothing recorded while disabled")

L:SetEnabled(true)
W.SetUrl("192.168.1.50:7878")
save()
L, W, save = S.uiLoad()
assert(L:IsIncludingErrors() == true and S.row("Include errors").getFunction() == true, "errors are included by default")

-- an error is recorded line by line, each tagged, and never reaches chat
local wheel, other = L:For("TravelWheel"), L:For("Other")
wheel:Log("opening"); other:Log("noise")
S.chat = {}
S.fire(EVENT_LUA_ERROR, TRACE, 1)
local errors = W.BufferGetLines("Errors")
assert(#errors == 5 and errors[2] == "[Errors] user:/AddOns/TravelWheel/TravelWheel.lua:42: attempt to index a nil value"
    and errors[3] == "[Errors] stack traceback:", "error lines: " .. table.concat(errors, " | "))
assert(#S.chat == 0, "errors stay out of chat")

-- a repeating error is recorded once in full, then as a count at 10, 100, ...
for _ = 2, 250 do S.fire(EVENT_LUA_ERROR, TRACE, 1) end
errors = W.BufferGetLines("Errors")
assert(#errors == 7 and errors[6] == "[Errors] x10: user:/AddOns/TravelWheel/TravelWheel.lua:42: attempt to index a nil value"
    and errors[7]:find("^%[Errors%] x100: "), "250 repeats: " .. table.concat(errors, " | "))
-- a long stack trace is cut to its head
S.fire(EVENT_LUA_ERROR, "boom\n" .. string.rep("frame\n", 1000), 1)
errors = W.BufferGetLines("Errors")
assert(#errors < 200 and errors[#errors]:find(" %.%.%.$") and #table.concat(errors, "\n") < 4000, "long trace cut: " .. #errors .. " / " .. errors[#errors])
L:Clear()

-- with a scope selected the errors come along, in order with its lines; the other scopes do not
wheel:Buffer("w1"); other:Buffer("o1")
S.fire(EVENT_LUA_ERROR, "user:/AddOns/Other/Other.lua:1: nope", 1)
wheel:Buffer("w2")
L:SetScope("TravelWheel")
local view = table.concat(W.BufferGetLines(L:GetScope(), L:IsIncludingErrors()), " | ")
assert(view == "[TravelWheel] w1 | [Errors] user:/AddOns/Other/Other.lua:1: nope | [TravelWheel] w2", "scope with errors: " .. view)
L.LogDialog:RefreshLogs(false)
assert(S.shown:find("^Scope: TravelWheel %+ errors") and S.shown:find("[Errors] user", 1, true) and not S.shown:find("[Other]", 1, true), "dialog: " .. S.shown)

-- the checkbox takes them out of the view; they are still recorded
S.row("Include errors").setFunction(false)
assert(L:IsIncludingErrors() == false)
S.fire(EVENT_LUA_ERROR, "user:/AddOns/Other/Other.lua:2: again", 1)
view = table.concat(W.BufferGetLines(L:GetScope(), L:IsIncludingErrors()), " | ")
assert(view == "[TravelWheel] w1 | [TravelWheel] w2", "scope without errors: " .. view)
L.LogDialog:RefreshLogs(false)
assert(S.shown:find("^Scope: TravelWheel %(") and not S.shown:find("[Errors]", 1, true), "dialog without errors: " .. S.shown)
assert(#W.BufferGetLines("Errors") == 2, "errors still recorded while not included")

-- an export without errors sends and removes the scope only
assert(L:Export() == true)
local sent = S.deliver()
assert(sent == "[LibConsoleLogger] --- export 1 chunk 1/1 ---\n[TravelWheel] w1\n[TravelWheel] w2\n", "export without errors, under its chunk line: " .. sent)
assert(#W.BufferGetLines("Errors") == 2 and #W.BufferGetLines() == 3, "errors and the other scope stay buffered")

-- an export with errors sends them and removes them too, so the next export does not repeat them; the switch
-- is saved, and a scope with errors but no lines of its own still has something to send
S.row("Include errors").setFunction(true)
save()
L, W, save = S.uiLoad()
assert(L:IsIncludingErrors() == true and L:GetScope() == "TravelWheel", "the switch and the scope survive a UI load")
assert(L:Export() == true, "errors alone are worth an export")
sent = S.deliver()
assert(sent:find("[Errors] user:/AddOns/Other/Other.lua:1: nope\n", 1, true) and sent:find("Other.lua:2: again\n", 1, true)
    and sent:find("UI loaded") and not sent:find("[Other] o1", 1, true), "export with errors: " .. sent)
assert(#W.BufferGetLines("Errors") == 1 and #W.BufferGetLines("Other") == 2, "sent errors left the buffer, the other scope stayed: " .. table.concat(W.BufferGetLines(), " | "))
local ok, reason = L:Export()
assert(ok == false and reason == "empty", "nothing left for the scope")

-- an error raised while one is being recorded is dropped, and the handler itself never raises
local real = L.For
L.For = function(...) S.fire(EVENT_LUA_ERROR, "nested", 1); error("logger broke") end
S.fire(EVENT_LUA_ERROR, "outer", 1)
L.For = real
S.fire(EVENT_LUA_ERROR, "after", 1)
errors = W.BufferGetLines("Errors")
assert(errors[#errors] == "[Errors] after", "recording goes on after a failure inside the handler: " .. errors[#errors])
print("ERRORS TESTS PASSED")
