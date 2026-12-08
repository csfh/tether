-- Tether: the world tooltip hangs from the mouse pointer and follows it; in combat it is the game's own again.
--   Tether.lua    this file: the namespace and the saved settings
--   Place.lua     where the tooltip goes for a pointer position (pure: no game calls; tools/test_place.lua)
--   Follow.lua    hooks the game's default tooltip anchor, follows the pointer, steps aside in combat; the events
--   Page.lua      its page in the game's Settings (the game's own controls) and its line in the game's Addon Compartment
-- Every file of the addon receives the same table as its second argument (`local _, Tether = ...`); it is also the
-- global `Tether`.

local _, Tether = ...
_G.Tether = Tether

-- Saved in TetherDB. Offsets are screen pixels from the pointer's hot spot (its top-left tip) to the tooltip's corner.
-- `schema` is the version of the saved layout: MIGRATIONS[n] takes settings from version n to n + 1.
Tether.DEFAULTS = {
    schema = 2,
    enabled = true,
    offsetX = 14,  -- to the right of the pointer's tip: about the arrow's width
    offsetY = 18,  -- below it: about the arrow's height
    flip = true,   -- at the right and bottom screen edges, hang from the other side so the tooltip never covers the pointer
}

local MIGRATIONS = {
    -- 1 to 2: the minimap button gave way to Tether's line in the game's Addon Compartment; its place and switch go
    [1] = function(db) db.minimap = nil end,
}

-- A value of the wrong type (hand-edited, or corrupt) is put back to the default, as a missing one is.
local function fill(into, from)
    for key, value in pairs(from) do
        if type(value) == "table" then
            if type(into[key]) ~= "table" then into[key] = {} end
            fill(into[key], value)
        elseif type(into[key]) ~= type(value) then
            into[key] = value
        end
    end
end

-- The saved settings, with whatever is missing put in. Valid once the addon has loaded (ADDON_LOADED for "Tether").
function Tether.db()
    TetherDB = type(TetherDB) == "table" and TetherDB or {}
    local schema = type(TetherDB.schema) == "number" and TetherDB.schema or 1
    for version = schema, Tether.DEFAULTS.schema - 1 do
        if MIGRATIONS[version] then MIGRATIONS[version](TetherDB) end
    end
    if schema < Tether.DEFAULTS.schema then TetherDB.schema = Tether.DEFAULTS.schema end -- (a newer one is left as it is)
    fill(TetherDB, Tether.DEFAULTS)
    return TetherDB
end
