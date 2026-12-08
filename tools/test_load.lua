-- Offline test for Tether's behaviour: every file in Tether.toc loaded into a stub game with a fake GameTooltip (and the
-- game's own GameTooltip_SetDefaultAnchor, which calls SetOwner), then the events and the per-frame update driven by hand.
-- The game's Settings is a stub that records what the page adds (its rows, in order, and their proxy settings), and the
-- compartment line's three functions are called as the game calls them. Nothing outside the addon is loaded.
--   lua5.1 tether/tools/test_load.lua        (from anywhere)

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local src = here .. "/../src/"
local passed, failed = 0, 0
local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end
end
local function is(got, want, what)
    check(got == want, ("%s: got %s, wanted %s"):format(what, tostring(got), tostring(want)))
end

local files = {}
for line in io.lines(src .. "Tether.toc") do
    if line:match("%.lua%s*$") then files[#files + 1] = line:match("^%s*(.-)%s*$") end
end
check(#files == 4, "the toc lists four Lua files")
local toc = assert(io.open(src .. "Tether.toc")):read("*a")
check(not toc:find("Dependencies", 1, true) and not toc:find("OptionalDeps", 1, true) and not toc:find("## Group", 1, true),
    "the toc needs no other addon, and belongs to no group")
check(toc:find("\n## Version: 0.4.0\n", 1, true), "the toc's version is 0.4.0")
check(toc:find("\n## AddonCompartmentFunc: Tether_OnAddonCompartmentClick\n", 1, true)
    and toc:find("\n## AddonCompartmentFuncOnEnter: Tether_OnAddonCompartmentEnter\n", 1, true)
    and toc:find("\n## AddonCompartmentFuncOnLeave: Tether_OnAddonCompartmentLeave\n", 1, true),
    "the toc names the compartment line's click, enter and leave")
check(toc:find("\n## IconTexture: Interface\\AddOns\\Tether\\Media\\Tether\n", 1, true), "... and its icon")
check(not toc:find("/tether", 1, true), "the notes name no slash command")
local function meta(field) return toc:match("\n## " .. field .. ": ([^\n]-)%s*\n") end

local function widget()
    local o = { scripts = {}, shown = true, registered = {} } -- registered[event] = true, or the units it was named for
    return setmetatable(o, { __index = function(t, name)
        return function(_, a, b, ...)
            if name == "SetScript" then t.scripts[a] = b
            -- the events this frame listens to: g.fire delivers an event to these frames only
            elseif name == "RegisterEvent" then t.registered[a] = true
            elseif name == "RegisterUnitEvent" then
                local units = { [b] = true }
                for i = 1, select("#", ...) do units[(select(i, ...))] = true end
                t.registered[a] = units
            elseif name == "UnregisterEvent" then t.registered[a] = nil
            elseif name == "UnregisterAllEvents" then t.registered = {}
            elseif name == "IsEventRegistered" then return t.registered[a] ~= nil
            elseif name == "GetChecked" then return t.checked
            elseif name == "SetChecked" then t.checked = a and true or false
            elseif name == "SetText" then t.text = a
            elseif name == "Show" then t.shown = true
            elseif name == "Hide" then t.shown = false
            elseif name == "SetShown" then t.shown = a and true or false
            elseif name == "IsShown" then return t.shown
            elseif name == "GetWidth" then return 140
            elseif name == "GetCenter" then return 0, 0
            elseif name == "CreateTexture" or name == "CreateFontString" or name == "CreateMaskTexture" then return widget()
            end
        end
    end })
end

-- A value the addon may not read (the client's secret values): arithmetic on it raises, as in the game.
local SECRET = setmetatable({}, { __tostring = function() return "secret" end })

-- The game's Settings, recording the page: `items` in the order the page adds them, each
-- { kind = "checkbox"|"slider"|"header", name, setting, tooltip, options, parent, predicate }.
local function stubSettings(env)
    local S = { items = {}, categories = {}, opened = {} }
    local function initializer(item)
        S.items[#S.items + 1] = item
        function item.SetParentInitializer(self, parent, predicate) self.parent, self.predicate = parent, predicate end
        return item
    end
    -- a proxy setting, as the game's: SetValue calls the page's setter only when the value is a new one
    -- (SettingMixin:ApplyValue), and the Defaults button sets each one to its default (SettingMixin:SetValueToDefault)
    local function newSetting(category, variable, kind, name, default, get, set)
        local s = { category = category, variable = variable, kind = kind, name = name, default = default }
        function s.GetValue() return get() end
        function s.SetValue(_, v)
            assert(type(v) == kind, name .. ": a " .. kind .. " setting given a " .. type(v))
            if get() ~= v then set(v) end
        end
        function s.SetValueToDefault(self) self:SetValue(self.default) end
        S.settings[#S.settings + 1] = s
        return s
    end
    S.settings = {}
    env.Settings = {
        VarType = { Boolean = "boolean", Number = "number" },
        RegisterVerticalLayoutCategory = function(name)
            local category = { name = name, GetID = function() return 4242 end }
            S.categories[#S.categories + 1] = category
            return category, { AddInitializer = function(_, init) initializer(init) end }
        end,
        RegisterAddOnCategory = function(category) category.added = true end,
        RegisterProxySetting = function(category, variable, kind, name, default, get, set)
            return newSetting(category, variable, kind, name, default, get, set)
        end,
        CreateCheckbox = function(_, setting, tooltip)
            assert(setting.kind == "boolean")
            return initializer({ kind = "checkbox", name = setting.name, setting = setting, tooltip = tooltip })
        end,
        CreateSliderOptions = function(min, max, step)
            return { min = min, max = max, step = step,
                SetLabelFormatter = function(self, where, f) self.where, self.format = where, f end }
        end,
        CreateSlider = function(_, setting, options, tooltip)
            assert(setting.kind == "number" and options ~= nil)
            return initializer({ kind = "slider", name = setting.name, setting = setting, options = options,
                tooltip = tooltip })
        end,
        OpenToCategory = function(id) S.opened[#S.opened + 1] = id end,
    }
    env.CreateSettingsListSectionHeaderInitializer = function(name) return { kind = "header", name = name } end
    env.MinimalSliderWithSteppersMixin = { Label = { Right = 2 } }
    -- the game's Defaults button on this page
    function S.defaults()
        for _, s in ipairs(S.settings) do s:SetValueToDefault() end
    end
    return S
end

-- One world: a fresh game with the addon loaded. `g` is what the tests set and read. `opts` (all optional): `saved`,
-- the TetherDB the game loads; `beforeLogin`, stop before PLAYER_LOGIN.
local function boot(opts)
    opts = opts or {}
    local g = {
        cursor = { 500, 400 }, combat = false, restoreFails = false, printed = {}, frames = {},
        tooltipSize = { 200, 100 }, scale = 1, errors = {},
    }
    local tip = { points = {}, shown = false, hooks = {}, owner = nil, calls = {} }
    g.tip = tip
    function tip:ClearAllPoints() self.points = {} end
    function tip:SetPoint(point, rel, relPoint, x, y)
        if g.restoreFails and g.restoring then error("protected") end
        for i, q in ipairs(self.points) do -- (a point set again replaces the one of that name, as in the game)
            if q[1] == point then table.remove(self.points, i); break end
        end
        self.points[#self.points + 1] = { point, rel, relPoint, x, y }
        self.calls[#self.calls + 1] = "SetPoint"
    end
    function tip:GetPoint(i) local p = self.points[i]; if p then return p[1], p[2], p[3], p[4], p[5] end end
    function tip:FadeOut() end -- (the game's: the tooltip fades out where it is; we hook it)
    function tip:IsShown() return self.shown end
    tip.alpha = 1
    function tip:SetAlpha(a) self.alpha = a end
    function tip:GetAlpha() return self.alpha end
    function tip:Show() self.shown = true end
    function tip:Hide()
        self.shown = false
        for _, f in ipairs(self.hooks.OnHide or {}) do f(self) end
    end
    function tip:HookScript(name, f) self.hooks[name] = self.hooks[name] or {}; table.insert(self.hooks[name], f) end
    function tip:GetWidth() return g.tooltipSize[1] end
    function tip:GetHeight() return g.tooltipSize[2] end
    function tip:GetEffectiveScale() return g.scale end
    -- the words in it (the compartment line's hover): a new owner starts them afresh
    tip.lines = {}
    function tip:SetText(t) self.lines = { t } end
    function tip:AddLine(t) self.lines[#self.lines + 1] = t end
    -- (it does not show it, and it does not clear the anchors, whatever the anchor type: the least the engine may do)
    function tip:SetOwner(owner, anchor)
        self.owner = owner; self.anchor = anchor; self.lines = {}
        if self.engine and anchor ~= "ANCHOR_NONE" then -- (an engine that anchors the other kinds itself, replacing the points)
            self.points = { { "LEFT", "button", "RIGHT", 0, 0 } }
        end
    end
    local uiparent = widget()
    function uiparent:GetEffectiveScale() return 1 end

    local env
    env = setmetatable({
        print = function(text) g.printed[#g.printed + 1] = text end,
        GameTooltip = tip, UIParent = uiparent,
        GetCursorPosition = function() return g.cursor[1], g.cursor[2] end,
        GetScreenWidth = function() return 1920 end, GetScreenHeight = function() return 1080 end,
        InCombatLockdown = function() return g.combat end,
        issecretvalue = function(v) return v == SECRET end,
        geterrorhandler = function() return function(err) g.errors[#g.errors + 1] = err end end,
        CreateFrame = function(kind, name, _, template)
            local f = widget()
            f.kind, f.name, f.template = kind, name, template
            g.frames[#g.frames + 1] = f
            return f
        end,
        -- the game's own: SetOwner with ANCHOR_NONE, then a corner of the default container
        GameTooltip_SetDefaultAnchor = function(tooltip, parent)
            tooltip:SetOwner(parent, "ANCHOR_NONE")
            tooltip:SetPoint("BOTTOMRIGHT", "container", "BOTTOMRIGHT", -9, 85)
        end,
        C_AddOns = { GetAddOnMetadata = function(addon, field) return addon == "Tether" and meta(field) or nil end },
    }, { __index = _G })
    env._G = env
    env.TetherDB = opts.saved
    g.S = stubSettings(env)
    -- hooksecurefunc("name", fn) wraps a global; hooksecurefunc(object, "method", fn) wraps a method
    env.hooksecurefunc = function(a, b, c)
        if type(a) == "string" then
            local orig = env[a]
            env[a] = function(...) local r = orig(...); b(...); return r end
        else
            local orig = a[b]
            a[b] = function(...) local r = orig(...); c(...); return r end
        end
    end
    g.env = env

    local ns = {}
    for _, name in ipairs(files) do
        local chunk = assert(loadfile(src .. name))
        setfenv(chunk, env)
        assert(pcall(chunk, "Tether", ns))
    end
    g.ns = ns
    for _, f in ipairs(g.frames) do
        if f.scripts.OnEvent and not g.events then g.events = f end
        if f.scripts.OnUpdate and not g.driver then g.driver = f end
    end
    -- an event, as the game delivers it: to every frame registered for it (RegisterEvent, or RegisterUnitEvent for that
    -- unit), in the order the frames were made, through its OnEvent script; to no other frame
    function g.fire(event, ...)
        local unit = ...
        local listening = {}
        for _, f in ipairs(g.frames) do listening[#listening + 1] = f end
        for _, f in ipairs(listening) do
            local on = f.registered[event]
            if on and (on == true or on[unit]) and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
        end
    end
    -- one drawn frame: the OnUpdate script of every shown frame runs
    function g.frame(dt)
        for _, f in ipairs(g.frames) do
            if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, dt or 0.016) end
        end
    end
    -- the game shows a world tooltip
    function g.worldTooltip() env.GameTooltip_SetDefaultAnchor(tip, uiparent); tip:Show() end
    function g.where() local p = tip.points[1]; return p and p[1], p and p[4], p and p[5] end
    g.fire("ADDON_LOADED", "Other")
    g.fire("ADDON_LOADED", "Tether")
    if not opts.beforeLogin then g.fire("PLAYER_LOGIN") end
    return g
end

local g = boot()
check(g.driver ~= nil and g.events ~= nil, "the driver and the event frame exist")
check(type(g.env.TetherDB) == "table" and g.env.TetherDB.enabled == true, "the settings are saved with their defaults")
check(#g.S.categories == 1 and g.S.categories[1].name == "Tether" and g.S.categories[1].added,
    "the settings page joins the game's Settings, under AddOns, at login")
is(#g.S.opened, 0, "... which is not opened by it")
local minimapFrames = 0
for _, f in ipairs(g.frames) do if f.name == "TetherMinimapButton" then minimapFrames = minimapFrames + 1 end end
is(minimapFrames, 0, "no minimap button of its own")
check(g.driver.shown == false, "the driver is idle until a tooltip is followed")

-- out of combat, a world tooltip hangs from the pointer, at once
g.worldTooltip()
local point, x, y = g.where()
is(point, "TOPLEFT", "placed at once: the tooltip's top-left"); is(x, 514, "... 14 px right of the pointer"); is(y, 382, "... 18 px below it")
check(g.ns.isFollowing(), "following")
check(g.driver.shown, "the driver runs while following")

-- and follows
g.cursor = { 800, 600 }
g.frame()
x, y = select(2, g.where())
is(x, 814, "follows the pointer: x"); is(y, 582, "follows the pointer: y")
is(#g.tip.points, 1, "one anchor at a time")

-- a different scale
g.scale = 2
g.frame()
x, y = select(2, g.where())
is(x, 407, "a tooltip scaled 2: x is in its own units"); is(y, 291, "... y")
g.scale = 1

-- the game places it again while the pointer stays: re-placed at once, not left in the corner
g.worldTooltip()
point, x = g.where()
is(point, "TOPLEFT", "placed again by the game: ours again at once")
is(x, 814, "... at the pointer")

-- flipped at the edge
g.cursor = { 1900, 600 }
g.frame()
point, x = g.where()
is(point, "TOPRIGHT", "at the right edge: hangs the other way"); is(x, 1886, "... left of the pointer")

-- another owner without a hide: not ours any more
g.cursor = { 300, 300 }
g.tip:SetOwner("bagslot", "ANCHOR_RIGHT")
g.tip:ClearAllPoints() -- (the engine anchoring it)
g.tip:SetPoint("LEFT", "bagslot", "RIGHT", 0, 0)
g.frame()
point = g.where()
is(point, "LEFT", "a button's tooltip is left where its owner put it")
check(not g.ns.isFollowing(), "no longer following")
check(not g.driver.shown, "the driver is idle again")

-- the minimap's per-frame ANCHOR_CURSOR re-owner
g.worldTooltip()
g.tip:SetOwner(g.env.UIParent, "ANCHOR_CURSOR")
check(not g.ns.isFollowing(), "SetOwner(UIParent, ANCHOR_CURSOR) takes it away from us")

-- hidden: stops
g.worldTooltip()
g.tip:Hide()
check(not g.ns.isFollowing(), "hiding the tooltip stops following")

-- the content arrives a frame after the anchor: still followed
g = boot()
g.env.GameTooltip_SetDefaultAnchor(g.tip, g.env.UIParent) -- anchored, not shown yet
g.frame()
check(g.ns.isFollowing(), "a tooltip not shown yet is still followed")
g.cursor = { 700, 500 }
g.tip:Show()
g.frame()
point, x, y = g.where()
is(point, "TOPLEFT", "its content arrives a frame late: placed"); is(x, 714, "... at the pointer"); is(y, 482, "... y")

-- combat while following: the game's anchor is back
g = boot()
g.worldTooltip()
check(g.ns.isFollowing(), "following before the fight")
g.fire("PLAYER_REGEN_DISABLED")
point, x, y = g.where()
is(point, "BOTTOMRIGHT", "combat: the game's anchor is restored"); is(x, -9, "... its x"); is(y, 85, "... its y")
check(not g.ns.isFollowing(), "... and following stopped")
g.combat = true
g.frame()
is((g.where()), "BOTTOMRIGHT", "it stays there")

-- a tooltip shown in combat is the game's own
g.worldTooltip()
is((g.where()), "BOTTOMRIGHT", "a tooltip shown in combat is not moved")
check(not g.ns.isFollowing(), "... and not followed")
g.fire("PLAYER_REGEN_ENABLED")
g.combat = false
g.worldTooltip()
is((g.where()), "TOPLEFT", "after combat the next show follows again")

-- REGEN_DISABLED arrives before InCombatLockdown() turns true
g = boot()
g.fire("PLAYER_REGEN_DISABLED") -- InCombatLockdown() still false
g.worldTooltip()
check(not g.ns.isFollowing(), "REGEN_DISABLED alone is enough to stop following")
is((g.where()), "BOTTOMRIGHT", "... the tooltip stays the game's")

-- combat starts without the event having been seen (lockdown only)
g = boot()
g.worldTooltip()
g.combat = true
g.frame()
is((g.where()), "BOTTOMRIGHT", "lockdown alone puts the game's anchor back on the next frame")
check(not g.ns.isFollowing(), "... and stops following")

-- /reload in the middle of a fight
g = boot({ beforeLogin = true })
g.combat = true
g.fire("PLAYER_LOGIN")
g.combat = false -- (lockdown ended, but the events have not said so)
g.worldTooltip()
check(not g.ns.isFollowing(), "PLAYER_LOGIN in combat starts blocked until REGEN_ENABLED")
g.fire("PLAYER_REGEN_ENABLED")
g.worldTooltip()
check(g.ns.isFollowing(), "REGEN_ENABLED unblocks")

-- a restore that fails does not raise
g = boot()
g.worldTooltip()
g.restoreFails, g.restoring = true, true
check(pcall(g.fire, "PLAYER_REGEN_DISABLED"), "a failing restore does not raise")
check(not g.ns.isFollowing(), "... and following has stopped")

-- the settings
g = boot()
g.env.TetherDB.enabled = false
g.worldTooltip()
is((g.where()), "BOTTOMRIGHT", "switched off: the game's own place")
g.env.TetherDB.enabled = true
g.env.TetherDB.offsetX, g.env.TetherDB.offsetY, g.env.TetherDB.flip = 40, 10, false
g.worldTooltip()
x, y = select(2, g.where())
is(x, 540, "offsets from the settings: x"); is(y, 390, "... y")
g.cursor = { 1900, 400 }
g.frame()
is((g.where()), "TOPLEFT", "flip off: stays on the same side")
g.env.TetherDB.enabled = false
g.ns.refresh()
is((g.where()), "BOTTOMRIGHT", "switching off while following puts the game's anchor back")

-- other tooltips are never moved
g = boot()
local other = { SetOwner = function() end }
g.env.GameTooltip_SetDefaultAnchor(setmetatable({ SetOwner = function() end, SetPoint = function() end }, { __index = other }), g.env.UIParent)
check(not g.ns.isFollowing(), "a tooltip that is not GameTooltip is ignored")

-- the pointer leaves the unit: the game anchors the tooltip again and fades it out; ours is a short fade that keeps following
g = boot()
g.worldTooltip()
g.cursor = { 600, 500 }
g.frame()
g.env.GameTooltip_SetDefaultAnchor(g.tip, g.env.UIParent) -- (SetWorldCursor with no data: the same call ...)
g.tip:FadeOut() -- (... then the fade)
check(g.ns.isFollowing() and g.tip.shown, "fading out: still followed and shown")
g.frame(0.05)
check(g.tip.alpha < 1 and g.tip.alpha > 0, "fading out: dimmer")
g.cursor = { 900, 700 }
g.frame(0.05)
x, y = select(2, g.where())
is(x, 914, "a fading tooltip follows the pointer: x"); is(y, 682, "... y")
g.frame(0.1)
check(not g.tip.shown, "the fade is over: hidden")
check(not g.ns.isFollowing(), "... and no longer followed")
is(g.tip.alpha, 1, "... with its alpha back")

-- a new hover during the fade takes the tooltip back at full alpha
g = boot()
g.worldTooltip()
g.env.GameTooltip_SetDefaultAnchor(g.tip, g.env.UIParent)
g.tip:FadeOut()
g.frame(0.05)
g.worldTooltip()
is(g.tip.alpha, 1, "a new hover during the fade: full alpha")
g.frame(0.2)
check(g.tip.shown and g.ns.isFollowing(), "... and it is not hidden by the old fade")

-- a tooltip we do not hold fades as the game likes
g = boot()
g.tip:Show() -- (not placed by the game's default anchor: not ours)
g.tip:FadeOut()
g.frame(0.5)
check(g.tip.shown and g.tip.alpha == 1 and not g.ns.isFollowing(), "a tooltip we do not follow is left to the game's fade")

-- placing fails: reported once, and the next frame tries again (it is not left where it was)
g = boot()
g.worldTooltip()
g.tooltipSize = { "broken", 100 } -- (arithmetic on it raises)
g.cursor = { 600, 500 }
g.frame(); g.frame()
is(#g.errors, 1, "a failure to place is reported once")
check(g.ns.isFollowing(), "... and following goes on")
g.tooltipSize = { 200, 100 }
g.frame()
x, y = select(2, g.where())
is(x, 614, "the next frame that can place it does: x"); is(y, 482, "... y")

-- a size the addon may not read (secret): still follows, from the top-left, with no error
g = boot()
g.worldTooltip()
g.tooltipSize = { SECRET, SECRET }
g.cursor = { 1900, 600 }
g.frame()
point, x, y = g.where()
is(point, "TOPLEFT", "a secret size: placed without the flip"); is(x, 1914, "... x"); is(y, 582, "... y")
is(#g.errors, 0, "... and nothing is reported")

-- an owner with another anchor while our anchor is on the tooltip, then switched off: nothing of the foreign one is cleared
g = boot()
g.worldTooltip()
g.frame()
g.tip.engine = true
g.tip:SetOwner({}, "ANCHOR_RIGHT")
g.env.TetherDB.enabled = false
g.ns.refresh()
is(#g.tip.points, 1, "a foreign anchor is left alone when switching off")
is((g.where()), "LEFT", "... as it was")

-- the stale anchor: followed, hidden, then combat, then a world tooltip: the game's anchor must be the only one
-- (two opposite corners stretch the tooltip across the screen)
g = boot()
g.worldTooltip()
g.frame()
g.tip:Hide()
is(#g.tip.points, 0, "hidden: our anchor is taken off")
g.combat = true
g.fire("PLAYER_REGEN_DISABLED")
g.worldTooltip()
is(#g.tip.points, 1, "a tooltip shown in combat has one anchor, the game's")
is((g.where()), "BOTTOMRIGHT", "... the game's")

-- followed, then straight onto a button (an owner with another anchor), hidden, combat, a world tooltip
g = boot()
g.worldTooltip()
g.frame()
g.tip:SetOwner({}, "ANCHOR_RIGHT")
g.tip:ClearAllPoints(); g.tip:SetPoint("LEFT", "button", "RIGHT", 0, 0)
g.tip:Hide()
g.combat = true
g.fire("PLAYER_REGEN_DISABLED")
g.worldTooltip()
is(#g.tip.points, 1, "pointer to a button to a world tooltip in combat: one anchor")
is((g.where()), "BOTTOMRIGHT", "... the game's")

-- switched off while nothing is followed: no anchor of ours is left
g = boot()
g.worldTooltip()
g.tip.shown = false -- hidden without OnHide
g.frame()
g.env.TetherDB.enabled = false
g.ns.refresh()
g.worldTooltip()
is(#g.tip.points, 1, "switched off: the next tooltip has only the game's anchor")

-- a tooltip anchored by the game to something other than the world (an action button) is not followed
g = boot()
g.env.GameTooltip_SetDefaultAnchor(g.tip, {})
check(not g.ns.isFollowing(), "a default anchor on a button is not followed")

-- a tooltip placed but never shown: the next world tooltip still has one anchor
g = boot()
g.env.GameTooltip_SetDefaultAnchor(g.tip, g.env.UIParent)
for _ = 1, 5 do g.frame(0.3) end
g.combat = true
g.fire("PLAYER_REGEN_DISABLED")
g.worldTooltip()
is(#g.tip.points, 1, "placed, never shown, then combat: one anchor")
is((g.where()), "BOTTOMRIGHT", "... the game's")

-- the compartment line: a click opens the page, hovering says what Tether does and what a click does
g = boot()
local env = g.env
check(type(env.Tether_OnAddonCompartmentClick) == "function" and type(env.Tether_OnAddonCompartmentEnter) == "function"
    and type(env.Tether_OnAddonCompartmentLeave) == "function", "the compartment line's three functions are defined")
local slash = {}
for key in pairs(env) do
    if type(key) == "string" and key:upper():find("^SLASH") then slash[#slash + 1] = key end
end
is(table.concat(slash, ", "), "", "no slash command (nor a slash command list) is written")
env.Tether_OnAddonCompartmentClick("Tether", "LeftButton")
is(g.S.opened[1], 4242, "a click opens the game's Settings on Tether's page")
env.Tether_OnAddonCompartmentClick("Tether", "RightButton")
is(g.S.opened[2], 4242, "a right-click has no job of its own: it opens the page too")
is(#g.S.categories, 1, "... and the page is registered once")
local line = {}
env.Tether_OnAddonCompartmentEnter("Tether", line)
check(g.tip.owner == line and g.tip.shown, "hovering the line shows the tooltip at it")
is(g.tip.lines[1], "Tether", "... titled with the addon's title")
is(g.tip.lines[2], meta("Notes"), "... then its notes")
is(g.tip.lines[#g.tip.lines], "Click: settings", "... and what a click does")
check(not table.concat(g.tip.lines, " "):find("Right", 1, true), "... and no right-click")
check(not g.ns.isFollowing(), "the line's tooltip is not followed")
env.Tether_OnAddonCompartmentLeave("Tether", line)
check(not g.tip.shown, "leaving the line hides it")

-- a click before login (the page not registered yet) registers it and opens it
g = boot({ beforeLogin = true })
is(#g.S.categories, 0, "before login: no page yet")
g.env.Tether_OnAddonCompartmentClick("Tether", "LeftButton")
check(#g.S.categories == 1 and g.S.categories[1].added and g.S.opened[1] == 4242, "a click registers the page and opens it")
g.fire("PLAYER_LOGIN")
is(#g.S.categories, 1, "... and the login does not register it again")

-- what is on the page, top to bottom
g = boot()
local names, byName = {}, {}
for _, item in ipairs(g.S.items) do
    names[#names + 1] = item.kind .. ":" .. item.name
    byName[item.name] = item
end
is(table.concat(names, " | "), "header:Tooltip | checkbox:Hang the tooltip from the pointer | "
    .. "checkbox:Hang from the other side at the screen's edges | slider:To the right of the pointer's tip | "
    .. "slider:Below the pointer's tip", "the page")
local hang, flip = byName["Hang the tooltip from the pointer"], byName["Hang from the other side at the screen's edges"]
local right, below = byName["To the right of the pointer's tip"], byName["Below the pointer's tip"]
for _, row in ipairs({ hang, flip, right, below }) do
    check(type(row.tooltip) == "string" and #row.tooltip > 20, "a tooltip: " .. row.name)
end
is(hang.setting.variable, "Tether_enabled", "the switch's setting"); is(flip.setting.variable, "Tether_flip", "... the edge switch's")
is(right.setting.variable, "Tether_offsetX", "... the distance to the right"); is(below.setting.variable, "Tether_offsetY", "... below")
for _, row in ipairs({ hang, flip, right, below }) do
    is(row.setting.default, g.ns.DEFAULTS[row.setting.variable:sub(8)], "the default is the fresh install's: " .. row.name)
end
for _, slider in ipairs({ right, below }) do
    local o = slider.options
    check(o.min == 0 and o.max == 60 and o.step == 1, "a distance runs from 0 to 60 px in steps of 1: " .. slider.name)
    is(o.where, 2, "... its value at the right of the slider")
    is(o.format(30), "30 px", "... in pixels")
    is(o.format(12.6), "13 px", "... whole ones")
end
is(hang.parent, nil, "the switch is the top row")
check(flip.parent == hang and right.parent == hang and below.parent == hang, "the other rows are set in under the switch")

-- what each control reads and writes
local db = g.env.TetherDB
is(hang.setting:GetValue(), true, "the page reads the switch"); is(flip.setting:GetValue(), true, "... the edge switch")
is(right.setting:GetValue(), 14, "... the distance to the right"); is(below.setting:GetValue(), 18, "... and below")
right.setting:SetValue(30); below.setting:SetValue(40.4)
is(db.offsetX, 30, "a slider sets the distance to the right"); is(db.offsetY, 40, "... and below, in whole pixels")
g.worldTooltip()
local _, sx, sy = g.where()
is(sx, 530, "the tooltip hangs at the new distance: x"); is(sy, 360, "... y")
flip.setting:SetValue(false)
is(db.flip, false, "the edge switch is saved")
check(flip.predicate() and right.predicate() and below.predicate(), "switched on: every row can be used")
check(g.ns.isFollowing(), "(following)")
hang.setting:SetValue(false)
is(db.enabled, false, "the switch is saved")
check(not g.ns.isFollowing(), "... and the tooltip is let go at once")
is((g.where()), "BOTTOMRIGHT", "... back at the game's place")
check(not flip.predicate() and not right.predicate() and not below.predicate(), "switched off: the other rows are greyed")
g.worldTooltip()
check(not g.ns.isFollowing(), "switched off: the next tooltip is the game's")

-- the game's Defaults button: every setting back to the fresh install's, and the tooltip follows again
g.S.defaults()
check(db.offsetX == 14 and db.offsetY == 18 and db.enabled == true and db.flip == true,
    "Defaults puts the page's settings back")
is(db.schema, 2, "... and keeps the settings' version")
g.worldTooltip()
check(g.ns.isFollowing(), "... and the tooltip follows again")

-- a button's tooltip taken over while ours is still there (the owner's anchor added beside it), then combat: ours goes
g = boot()
g.worldTooltip()
g.frame()
g.tip:SetOwner({}, "ANCHOR_RIGHT") -- (no engine: our anchor stays, the owner's is not added here)
is(#g.tip.points, 1, "a button's owner beside ours: our anchor is still there")
g.fire("PLAYER_REGEN_DISABLED")
is(#g.tip.points, 0, "combat: our anchor is taken off the button's tooltip")

-- while the pointer stays, the anchor is not set again on each frame
g = boot()
g.worldTooltip()
g.cursor = { 800, 600 }
g.frame()
local set = #g.tip.calls
g.frame(); g.frame()
is(#g.tip.calls, set, "an unmoved pointer: the tooltip is not anchored again each frame")

-- settings saved partly, or with a wrong type: the wrong ones go back to their defaults, the missing ones are filled in
g = boot({ saved = { offsetX = "abc", flip = "yes", enabled = true } })
db = g.env.TetherDB
is(db.offsetX, 14, "a wrong-type offset: the default"); is(db.flip, true, "a wrong-type flip: the default")
is(db.offsetY, 18, "a missing offset: the default"); is(db.schema, 2, "the settings' version is written")
g.worldTooltip()
local _, px, py = g.where()
is(px, 514, "placed with the defaults: x"); is(py, 382, "... y")
is(#g.errors, 0, "a wrong-type offset does not fail the placement")

-- saved by version 1, with the minimap button's table: the migration takes it away and keeps the rest
g = boot({ saved = { schema = 1, offsetX = 20, minimap = { hide = true, angle = 33 } } })
db = g.env.TetherDB
is(db.minimap, nil, "the old minimap button's table is cleared"); is(db.offsetX, 20, "... and the settings are kept")
is(db.schema, 2, "... at version 2")

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
