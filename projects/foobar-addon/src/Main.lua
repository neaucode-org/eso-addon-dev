---@type LibConsoleLogger
local CL = LibConsoleLogger

local FooBar = FooBar

local function Initialize()
    local State = FooBar.State

    FooBar.state = State.Create()
    FooBar.state.savedVars = ZO_SavedVars:NewAccountWide(
        FooBar.savedVarsName,
        FooBar.savedVarsVersion,
        nil,
        FooBar.state.savedVars
    )

    SLASH_COMMANDS["/fb"] = FooBar.SlashCommandActions.HandleCommand

    EVENT_MANAGER:RegisterForEvent(FooBar.name, EVENT_PLAYER_ACTIVATED, function(_eventId, initial)
        CL:Log(string.format("[%s] Player loaded", FooBar.name))
    end)

    CL:Log(string.format("[%s] Loaded v%s", FooBar.name, FooBar.version))
end

EVENT_MANAGER:RegisterForEvent(FooBar.name, EVENT_ADD_ON_LOADED, function(_eventId, addonName)
    if addonName == FooBar.name then
        Initialize()
        EVENT_MANAGER:UnregisterForEvent(FooBar.name, EVENT_ADD_ON_LOADED)
    end
end)
