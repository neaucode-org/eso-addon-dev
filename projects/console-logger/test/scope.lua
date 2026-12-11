-- luajit test/scope.lua : a line's scope is its "[Name] " tag; the selected scope filters the log dialog, the
-- chat mirror and Export, while every scope keeps being buffered
local S = dofile("test/eso_stub.lua")
local function names(items) local out = {}; for i = 1, #items do out[i] = items[i].name end; return table.concat(out, ",") end

local L, W, save = S.uiLoad()
L:SetEnabled(true)
W.SetUrl("192.168.1.50:7878")
save()
L, W, save = S.uiLoad() -- an enabled load, so the buffer opens with the library's own "UI loaded" marker

-- For registers a scope before it has logged a line
local alpha, beta = L:For("Alpha"), L:For("Beta")
assert(table.concat(L:GetScopes(), ",") == "Alpha,Beta,Errors,LibConsoleLogger", "registered scopes: " .. table.concat(L:GetScopes(), ","))
assert(L:GetScope() == "", "no scope selected at first")

-- every scope is buffered; a scope reads as its own lines plus the library's markers
alpha:Buffer("a1"); beta:Log("b1"); alpha:Buffer("a2"); L:Log("plain"); L:Log("[Gamma] by hand"); beta:Log("b2", { k = "v" })
assert(#W.BufferGetLines() == 8, "all lines: " .. #W.BufferGetLines())
local lines = W.BufferGetLines("Alpha")
assert(#lines == 3 and lines[1]:find("UI loaded") and lines[2] == "[Alpha] a1" and lines[3] == "[Alpha] a2", "Alpha's view: " .. table.concat(lines, " | "))
assert(#W.BufferGetLines("Beta") == 4, "a table logged by Beta is tagged line by line: " .. table.concat(W.BufferGetLines("Beta"), " | "))
assert(#W.BufferGetLines("Gamma") == 2, "a hand-written tag is a scope")
assert(table.concat(L:GetScopes(), ",") == "Alpha,Beta,Errors,Gamma,LibConsoleLogger", "scopes with lines: " .. table.concat(L:GetScopes(), ","))
assert(#S.chat == 5, "with no scope selected every Log line reaches chat: " .. #S.chat)

-- the settings row lists the scopes each time it is set up, and selects one
local scopeRow = S.row("Scope")
assert(scopeRow.type == LibHarvensAddonSettings.ST_DROPDOWN and names(scopeRow.items()) == "All scopes,Alpha,Beta,Errors,Gamma,LibConsoleLogger", names(scopeRow.items()))
assert(scopeRow.getFunction() == "All scopes")
L:For("Late")
assert(names(scopeRow.items()) == "All scopes,Alpha,Beta,Errors,Gamma,Late,LibConsoleLogger", "a scope registered later is listed")
scopeRow.setFunction(nil, "Beta", scopeRow.items()[3])
assert(L:GetScope() == "Beta" and scopeRow.getFunction() == "Beta", "selected: " .. L:GetScope())

-- chat shows the selected scope only; the others are still buffered
S.chat = {}
alpha:Log("a3"); beta:Log("b3"); L:Log("plain 2")
assert(#S.chat == 1 and S.chat[1] == "[Beta] b3", "chat under Beta: " .. table.concat(S.chat, " | "))
assert(#W.BufferGetLines() == 11, "every scope still buffered: " .. #W.BufferGetLines())

-- the log dialog shows the selected scope, and says so
L.LogDialog:RefreshLogs(false)
assert(S.shown:find("^Scope: Beta") and S.shown:find("[Beta] b3", 1, true) and not S.shown:find("[Alpha]", 1, true), "dialog under Beta: " .. S.shown)

-- Export sends the selected scope (with the markers) and takes only its lines out of the buffer
assert(L:Export() == true)
local sent = S.deliver()
assert(sent:find("UI loaded") and sent:find("[Beta] b1\n", 1, true) and sent:find("[Beta] b3\n", 1, true), "Beta exported: " .. sent)
assert(not sent:find("Alpha") and not sent:find("plain") and not sent:find("Gamma"), "nothing else exported: " .. sent)
assert(#W.BufferGetLines() == 7 and #W.BufferGetLines("Beta") == 1, "only Beta's lines left the buffer: " .. table.concat(W.BufferGetLines(), " | "))
local ok, reason = L:Export()
assert(ok == false and reason == "empty", "a scope with nothing buffered exports nothing")
assert(W.GetLastStatus():find("Nothing buffered for scope Beta"), "and says why: " .. tostring(W.GetLastStatus()))

-- the selection and the trimmed buffer are what the game saves; a selected scope stays listed without lines
save()
L, W, save = S.uiLoad()
assert(L:GetScope() == "Beta", "selection survives a UI load")
assert(table.concat(L:GetScopes(), ",") == "Alpha,Beta,Errors,Gamma,LibConsoleLogger", "scopes of saved lines listed before any For: " .. table.concat(L:GetScopes(), ","))
assert(#W.BufferGetLines() == 8 and #W.BufferGetLines("Alpha") == 5, "exported lines stay gone: " .. table.concat(W.BufferGetLines(), " | "))

-- back to all scopes: the dialog drops its heading, Export sends and empties everything
S.row("Scope").setFunction(nil, "All scopes", S.row("Scope").items()[1])
assert(L:GetScope() == "")
L.LogDialog:RefreshLogs(false)
assert(not S.shown:find("^Scope:") and S.shown:find("[Alpha] a1", 1, true) and S.shown:find("plain", 1, true), "dialog under all scopes: " .. S.shown)
assert(L:Export() == true)
sent = S.deliver()
assert(sent:find("[Alpha] a3\n", 1, true) and sent:find("plain 2\n", 1, true) and sent:find("[Gamma] by hand\n", 1, true), "everything exported: " .. sent)
assert(W.BufferCount() == 0, "and the buffer is empty")

-- Clear empties every scope whatever is selected
L:For("Alpha"):Buffer("a4"); L:For("Beta"):Buffer("b4")
L:SetScope("Alpha")
L:Clear()
assert(W.BufferCount() == 0, "Clear is not scoped")
print("SCOPE TESTS PASSED")
