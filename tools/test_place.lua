-- Offline test for Place.compute: where the tooltip hangs for a pointer position (pure).
--   lua5.1 tether/tools/test_place.lua        (from anywhere)

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local passed, failed = 0, 0
local function is(got, want, what)
    if got == want then passed = passed + 1 else failed = failed + 1; print(("FAIL: %s: got %s, wanted %s"):format(what, tostring(got), tostring(want))) end
end

local Tether = {}
assert(loadfile(here .. "/../src/Place.lua"))("Tether", Tether)
local compute = Tether.Place.compute

local W, H = 1920, 1080
local function at(cx, cy, w, h, flip, offX, offY)
    return compute(cx, cy, w or 300, h or 200, W, H, offX or 14, offY or 18, flip ~= false)
end
local function check(label, cx, cy, wantPoint, wantX, wantY, w, h, flip)
    local point, x, y = at(cx, cy, w, h, flip)
    is(point, wantPoint, label .. ": point"); is(x, wantX, label .. ": x"); is(y, wantY, label .. ": y")
end

-- the tooltip's top-left corner at the pointer's bottom-right
check("middle of the screen", 960, 540, "TOPLEFT", 974, 522)
do
    local point, x, y = compute(100, 500, 300, 200, W, H, 30, 30, true)
    is(point, "TOPLEFT", "custom offsets: point"); is(x, 130, "custom offsets: x"); is(y, 470, "custom offsets: y")
end

-- right edge: hangs by its top-right corner to the left of the pointer
check("at the right edge", 1800, 540, "TOPRIGHT", 1786, 522)
check("just fits on the right", 1920 - 14 - 300, 540, "TOPLEFT", 1920 - 300, 522)
check("one pixel too far right", 1920 - 14 - 300 + 1, 540, "TOPRIGHT", 1920 - 300 - 14 + 1 - 14, 522)

-- bottom edge: hangs by its bottom corner above the pointer
check("at the bottom edge", 960, 100, "BOTTOMLEFT", 974, 118)
check("just fits below", 960, 18 + 200, "TOPLEFT", 974, 200)
check("one pixel too low", 960, 18 + 200 - 1, "BOTTOMLEFT", 974, 18 + 200 - 1 + 18)

-- bottom right corner: both
check("in the bottom right corner", 1850, 60, "BOTTOMRIGHT", 1836, 78)

-- no room on the other side either: it stays, and the game keeps it on the screen
check("too wide for either side", 600, 540, "TOPLEFT", 614, 522, 1000, 200)
check("too tall for either side", 960, 300, "TOPLEFT", 974, 282, 300, 900)

-- flip off: always the same corner, the game clamps
check("flip off, right edge", 1800, 540, "TOPLEFT", 1814, 522, nil, nil, false)
check("flip off, bottom edge", 960, 50, "TOPLEFT", 974, 32, nil, nil, false)

-- a tooltip larger than the screen does not fail
local ok = pcall(compute, 10, 10, 5000, 5000, W, H, 14, 18, true)
is(ok, true, "a tooltip larger than the screen")

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
