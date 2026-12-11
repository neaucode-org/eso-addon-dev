-- FooBarState.lua: Pure data initialization
-- Creates the initial state structure (defaults).

local FooBarState = {}

function FooBarState.Create()
    ---@type FooBarState
    return {
        savedVars = {},
    }
end

FooBar.State = FooBarState
