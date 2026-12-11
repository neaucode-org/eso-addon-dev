---@type LibConsoleLogger
local CL = LibConsoleLogger

local SlashCommandActions = {}

---@param remaining string Remaining arguments
local function HandleTest(remaining)
    CL:Log("Example debug text")
    if remaining and remaining ~= "" then
        CL:Log(string.format("Received arguments: %s", remaining))
    end
end

---@param args string Raw command arguments
function SlashCommandActions.HandleCommand(args)
    local command, remaining = FooBar.SlashCommandUtils.ParseCommand(args)

    if command == "test" then
        HandleTest(remaining)
    else
        CL:Log(string.format("[%s] Unknown command: %s", FooBar.name, command))
    end
end

FooBar.SlashCommandActions = SlashCommandActions
