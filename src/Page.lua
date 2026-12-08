-- Page: Tether's page in the game's own Settings (Options > AddOns > Tether), built from the game's own controls (a
-- vertical layout, as the game's own pages), and its line in the game's Addon Compartment. Top to bottom:
--
--   Tooltip   Hang the tooltip from the pointer (the switch); then, set in under it and greyed while it is off: the edge
--             switch and the two distances from the pointer's tip (0 to 60 px)
--
-- Each control reads and writes a saved setting (Tether.lua) as it is clicked. The game's Defaults button puts each one
-- back to Tether.DEFAULTS (the proxy settings' defaults: they are every setting the page has).
--
--   Tether.registerSettings()   adds the page (at login: Follow.lua; and from a click on the compartment line)
--   Tether.openSettings()       opens it

local _, Tether = ...

local OFFSET = { min = 0, max = 60, step = 1 } -- pixels

-- The other rows are greyed while the tooltip does not hang from the pointer: they say how it hangs.
local function on() return Tether.db().enabled == true end

local category -- the page, once registered

-- A setting the page's controls read and write through `get` and `set` (Settings.RegisterProxySetting).
local function setting(key, name, kind, get, set)
    return Settings.RegisterProxySetting(category, "Tether_" .. key, kind, name, Tether.DEFAULTS[key], get, set)
end

local function switch(key, name, tooltip, set)
    local s = setting(key, name, Settings.VarType.Boolean,
        function() return Tether.db()[key] == true end,
        function(value)
            Tether.db()[key] = value and true or false
            if set then set() end
        end)
    return Settings.CreateCheckbox(category, s, tooltip)
end

local function distance(key, name, tooltip)
    local s = setting(key, name, Settings.VarType.Number,
        function() return Tether.db()[key] end,
        function(value) Tether.db()[key] = math.floor((tonumber(value) or 0) + 0.5) end)
    local options = Settings.CreateSliderOptions(OFFSET.min, OFFSET.max, OFFSET.step)
    options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
        return ("%d px"):format(math.floor((tonumber(value) or 0) + 0.5))
    end)
    return Settings.CreateSlider(category, s, options, tooltip)
end

local function build()
    local layout
    category, layout = Settings.RegisterVerticalLayoutCategory("Tether")

    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Tooltip"))
    local hang = switch("enabled", "Hang the tooltip from the pointer",
        "The tooltip for a unit or object under the pointer, and the others the game puts in its default corner, " ..
            "hangs from the pointer, its top-left corner at the pointer's bottom-right. Tooltips of buttons and bag " ..
            "items stay where they are. In combat the game's own place is used.",
        function() Tether.refresh() end) -- (Follow.lua: switched off, the tooltip is let go at once)
    local rows = {
        switch("flip", "Hang from the other side at the screen's edges",
            "Near the right edge the tooltip hangs to the left of the pointer, near the bottom edge above it, so it " ..
                "never covers the pointer. Off: the game slides it back onto the screen."),
        distance("offsetX", "To the right of the pointer's tip",
            "How far to the right of the pointer's tip the tooltip's corner is."),
        distance("offsetY", "Below the pointer's tip",
            "How far below the pointer's tip the tooltip's corner is."),
    }
    for _, row in ipairs(rows) do row:SetParentInitializer(hang, on) end

    Settings.RegisterAddOnCategory(category)
end

-- At login (PLAYER_LOGIN, in Follow.lua), once the saved settings are there.
function Tether.registerSettings()
    if category or not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
    build()
end

-- The game will not open its Settings for an addon in combat (ShowUIPanel refuses and says an addon was blocked), so a
-- click in combat opens the page once combat ends.
local combatWait
local function openWhenFree(id)
    if not (InCombatLockdown and InCombatLockdown() == true) then return Settings.OpenToCategory(id) end
    if not combatWait then
        combatWait = CreateFrame("Frame")
        combatWait:SetScript("OnEvent", function(self)
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            if self.id then Settings.OpenToCategory(self.id) end
        end)
    end
    combatWait.id = id
    combatWait:RegisterEvent("PLAYER_REGEN_ENABLED")
    print("|cff55ff55Tether|r settings open when combat ends")
end

function Tether.openSettings()
    if category then openWhenFree(category:GetID()) end
end

--------------------------------------------------------------------------------
-- The line in the game's Addon Compartment (the TOC names these three): a click opens the page; hovering says what the
-- addon does (its Notes) and what a click does.
--------------------------------------------------------------------------------

function Tether_OnAddonCompartmentClick()
    Tether.registerSettings() -- (normally done already, at login)
    Tether.openSettings()
end

function Tether_OnAddonCompartmentEnter(addonName, line)
    local meta = C_AddOns and C_AddOns.GetAddOnMetadata
    GameTooltip:SetOwner(line, "ANCHOR_LEFT")
    GameTooltip:SetText(meta and meta(addonName, "Title") or addonName)
    local notes = meta and meta(addonName, "Notes")
    if notes then GameTooltip:AddLine(notes, 1, 1, 1, true) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click: settings", 1, 0.82, 0)
    GameTooltip:Show()
end

function Tether_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end
