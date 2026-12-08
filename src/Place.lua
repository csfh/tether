-- Place: where the tooltip goes for a pointer position. Pure (no game calls), so tools/test_place.lua can check it.
--
-- Everything is in screen pixels with the origin at the bottom left, as GetCursorPosition gives it.

local _, Tether = ...
local Place = {}
Tether.Place = Place

-- The tooltip hangs from the pointer: its top-left corner `offX` right of and `offY` below the pointer's tip (cx, cy).
-- With `flip`, a tooltip of size w x h that would run off the right edge hangs by its top-RIGHT corner to the left of the
-- pointer instead, and one that would run off the bottom hangs by its BOTTOM corner above it; but only when the other side
-- has room, otherwise it stays (the game keeps it on the screen). Returns the anchor point on the tooltip and the
-- position of that point, for SetPoint(point, UIParent, "BOTTOMLEFT", x, y) (divide by the tooltip's scale).
function Place.compute(cx, cy, w, h, screenW, screenH, offX, offY, flip)
    local left = flip and cx + offX + w > screenW and cx - offX - w >= 0
    local above = flip and cy - offY - h < 0 and cy + offY + h <= screenH
    local point = (above and "BOTTOM" or "TOP") .. (left and "RIGHT" or "LEFT")
    return point, left and cx - offX or cx + offX, above and cy + offY or cy - offY
end
