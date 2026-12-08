-- Follow: makes the game's default-placed tooltip (the one for units and objects under the pointer) hang from the pointer,
-- and puts it back where the game wants it in combat.
--
-- How: the game places such a tooltip with GameTooltip_SetDefaultAnchor (global, called by name from SetWorldCursor), which
-- begins with GameTooltip:SetOwner(parent, "ANCHOR_NONE"). We hook that function after it ran: the tooltip is
-- anchored by the game, we remember that anchor, and move it to the pointer on every frame until
--   - it gets another owner (SetOwner runs again: a bag slot, a button, the minimap's per-frame ANCHOR_CURSOR): not ours;
--   - it hides; or
--   - combat starts: the remembered anchor is put back.
-- Tooltips the game places any other way are never touched, nor are the other tooltip frames. (The tooltip of something the
-- game places in that corner with UIParent as the parent follows as well: the world's, and a few others such as the
-- minimap's zoom buttons.)
--
-- No state is stored on GameTooltip (this client has secret values: a field of ours on a Blizzard frame could make its
-- own tooltip code fail in combat); the state is the locals below, and the per-frame work is on a frame of ours that is
-- only shown while a tooltip is being followed. The only changes to the tooltip are secure post-hooks: its SetOwner
-- method, its FadeOut method (the short fade) and its OnHide script.

local _, Tether = ...
local Place = Tether.Place

local following = false -- GameTooltip is placed by us: the driver runs, every frame, until it hides, gets another owner, or combat
local ours = false      -- our anchor is on GameTooltip (the game's SetDefaultAnchor adds one and never clears: ours would stretch it)
local saved             -- the anchor the game gave it: { point, relativeTo, relativePoint, x, y }
local FADE = 0.15       -- seconds a tooltip takes to fade out once the pointer has left the thing
local fading = 0        -- seconds of that fade left (0: not fading)
local dimmed = false    -- we have lowered the tooltip's alpha: it goes back to 1 when we let go
local reported = false  -- a failure to place has been reported (once a session; the next frame tries again)
local inCombat = false  -- PLAYER_REGEN_DISABLED comes just before InCombatLockdown() turns true, so both are asked
local loaded = false    -- the saved settings are there (ADDON_LOADED)
local settings          -- the saved settings table (Tether.db(), once loaded: it is kept in place, so this stays valid)
local at                -- where the tooltip was last put by us: { point, x, y } (nil: not put since it was let go)

local driver = CreateFrame("Frame")
driver:Hide()

local function blocked() return inCombat or InCombatLockdown() end

local function stop()
    following, saved, fading, at = false, nil, 0, nil
    if dimmed then dimmed = false; GameTooltip:SetAlpha(1) end
    driver:Hide()
end

-- Take our anchor off the tooltip, so that the game's own is the only one. (A second anchor in the opposite corner makes
-- the frame stretch between the two: the oversized tooltip.)
local function release()
    if not ours then return end
    ours, at = false, nil
    pcall(GameTooltip.ClearAllPoints, GameTooltip)
end

-- Move the tooltip to the pointer. The anchor is only set again when it has moved: most frames it has not.
local function place()
    local tip = GameTooltip
    local cx, cy = GetCursorPosition()
    local w, h = tip:GetWidth(), tip:GetHeight()
    if issecretvalue(w) or issecretvalue(h) then w, h = 0, 0 end -- (a size we may not read: placed without the flip)
    if not (cx and cy and w and h) then return end
    local scale, uiScale = tip:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local point, x, y = Place.compute(cx, cy, w * scale, h * scale, GetScreenWidth() * uiScale, GetScreenHeight() * uiScale,
        settings.offsetX, settings.offsetY, settings.flip)
    x, y = x / scale, y / scale
    if at and at[1] == point and at[2] == x and at[3] == y then return end
    tip:ClearAllPoints()
    tip:SetPoint(point, UIParent, "BOTTOMLEFT", x, y)
    ours = true
    at = { point, x, y }
end

-- Stop following and put the game's anchor back (combat began, or the addon was switched off). A failure is let go: the
-- game anchors the tooltip afresh at its next show.
local function restore()
    local anchor = saved
    stop()
    release()
    if anchor and anchor[1] then
        pcall(function()
            GameTooltip:ClearAllPoints()
            GameTooltip:SetPoint(anchor[1], anchor[2], anchor[3], anchor[4], anchor[5])
        end)
    end
end

-- Place it, and report a failure once rather than on every frame; the next frame tries again.
local function follow()
    local ok, err = pcall(place)
    if not ok and not reported then
        reported = true
        geterrorhandler()(err)
    end
end

driver:SetScript("OnUpdate", function(_, elapsed)
    if not following then return stop() end
    if blocked() then return restore() end
    follow()
    if fading > 0 then -- the fade is ours: the tooltip follows the pointer while it dims, then goes
        fading = fading - (elapsed or 0)
        if fading <= 0 then return GameTooltip:Hide() end -- (OnHide lets go and puts the alpha back)
        dimmed = true
        GameTooltip:SetAlpha(fading / FADE)
    end
end)

-- The game placed the tooltip (WORLD_CURSOR_TOOLTIP_UPDATE: the pointer came onto a thing, or left it).
if hooksecurefunc and GameTooltip_SetDefaultAnchor then
    hooksecurefunc("GameTooltip_SetDefaultAnchor", function(tooltip, parent)
        if tooltip ~= GameTooltip or parent ~= UIParent then return end -- the world's tooltip, not a button's (35 callers)
        stop() -- (SetOwner has just done this too: this is for a game that does not call it)
        if not loaded or not Tether.db().enabled or blocked() then return end
        saved = { GameTooltip:GetPoint(1) }
        following = true
        driver:Show()
        follow() -- now, so that no frame shows it in the game's corner
    end)
end

-- Any new owner takes the tooltip out of our hands. (GameTooltip_SetDefaultAnchor calls SetOwner first, so this clears the
-- state before the hook above sets it again.)
-- Our anchor is taken off here, after the game's SetOwner and before its SetPoint, so the game's is the only one. Only for
-- ANCHOR_NONE: any other owner is anchored by the engine, and clearing would remove that. (Whether the engine replaces our
-- anchor then is not known, so `ours` stays set: the tooltip's hiding takes it off.)
if hooksecurefunc and GameTooltip.SetOwner then
    hooksecurefunc(GameTooltip, "SetOwner", function(_, _, anchor)
        stop()
        if anchor == "ANCHOR_NONE" then
            release()
        elseif ours then
            -- another kind of owner: ours is still there only if the first anchor is the one we set (UIParent's bottom left)
            -- (a point we may not read counts as not ours: a failure here must not reach the game's SetOwner)
            local ok, same = pcall(function()
                local _, relativeTo, relativePoint = GameTooltip:GetPoint(1)
                return relativeTo == UIParent and relativePoint == "BOTTOMLEFT"
            end)
            if not (ok and same) then ours = false end
        end
    end)
end

-- The pointer left the thing: the game places the tooltip once more and fades it out, at its own pace, where it is. A
-- tooltip left behind like that looks stuck, so ours is a short fade that keeps following. (A tooltip we do not hold is
-- the game's: it fades as it likes.)
if GameTooltip.FadeOut then
    hooksecurefunc(GameTooltip, "FadeOut", function()
        if following then fading = FADE end
    end)
end

if GameTooltip.HookScript then GameTooltip:HookScript("OnHide", function() stop() release() end) end

-- The settings page: switching off puts the tooltip back at once.
function Tether.refresh()
    if (following or ours) and not Tether.db().enabled then restore() end
end

function Tether.isFollowing() return following end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

local events = CreateFrame("Frame")
Tether.frame = events

local handlers = {}

function handlers.ADDON_LOADED(name)
    if name ~= "Tether" then return end
    events:UnregisterEvent("ADDON_LOADED") -- (first: a failure below must not leave it to run again)
    settings = Tether.db()
    loaded = true
end

function handlers.PLAYER_LOGIN()
    inCombat = InCombatLockdown() and true or false -- a /reload in the middle of a fight
    Tether.registerSettings() -- (Page.lua: the saved settings are there by now)
end

function handlers.PLAYER_REGEN_DISABLED()
    inCombat = true
    if following then restore() elseif ours then release() end -- (ours left by a button's tooltip: taken off)
end

function handlers.PLAYER_REGEN_ENABLED()
    inCombat = false
end

for event in pairs(handlers) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
