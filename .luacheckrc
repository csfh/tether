std = "lua51"
max_line_length = false

-- Callbacks take `self` (or a frame) they do not use; other unused arguments are still reported.
ignore = { "212/self" }

-- Written by the addon: its saved settings, and its line's functions in the game's Addon Compartment (the TOC names them).
globals = {
    "TetherDB",
    "Tether_OnAddonCompartmentClick", "Tether_OnAddonCompartmentEnter", "Tether_OnAddonCompartmentLeave",
}

-- The game's own, read by the addon.
read_globals = {
    -- frames and the tooltip
    "CreateFrame", "GameTooltip", "GameTooltip_SetDefaultAnchor", "UIParent",
    "GetCursorPosition", "GetScreenWidth", "GetScreenHeight",
    -- combat, secret values, hooks and errors
    "InCombatLockdown", "issecretvalue", "hooksecurefunc", "geterrorhandler",
    -- the game's Settings (the page) and the addon's metadata (the compartment line's hover)
    "Settings", "CreateSettingsListSectionHeaderInitializer", "MinimalSliderWithSteppersMixin", "C_AddOns",
}
