local _, ns = ...

-- Tooltips currently placed by GameTooltip_SetDefaultAnchor. Only these are
-- moved; tooltips that a frame or addon anchors itself are left alone.
local anchored = {}
local hooked = {}
local inCombat = false

local function ShouldFollow()
	local db = ns.db
	return db.cursor and not (db.noCursorInCombat and inCombat)
end

---------------------------------------------------------------------------
-- Positions
---------------------------------------------------------------------------

-- Same corner choice as Blizzard's GameTooltip_SetDefaultAnchor, without the
-- SetOwner call (that would clear the tooltip's lines).
local function BlizzardAnchor(frame)
	local container = GameTooltipDefaultContainer or SharedTooltipDefaultContainer
	frame:ClearAllPoints()
	if not (container and container:GetNumPoints() > 0) then
		frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -17, 70)
		return
	end
	local point, _, _, offsetX, offsetY = container:GetPoint(1)
	offsetX, offsetY = offsetX or 0, offsetY or 0
	if not (point == "BOTTOMRIGHT" or point == "BOTTOMLEFT" or point == "TOPRIGHT" or point == "TOPLEFT") then
		if point == "TOP" or point == "BOTTOM" then
			point = offsetX > 0 and point .. "RIGHT" or point .. "LEFT"
		elseif point == "LEFT" or point == "RIGHT" then
			point = offsetY > 0 and "TOP" .. point or "BOTTOM" .. point
		else
			point = (offsetY > 0 and "TOP" or "BOTTOM") .. (offsetX > 0 and "RIGHT" or "LEFT")
		end
	end
	frame:SetPoint(point, container)
end

-- The dragged spot: a screen corner plus an offset in UIParent units.
local function CustomAnchor(frame)
	local corner, x, y = unpack(ns.db.point)
	local scale = frame:GetScale()
	frame:ClearAllPoints()
	frame:SetPoint(corner, UIParent, corner, x / scale, y / scale)
end

local function PlaceStatic(tooltip)
	if ns.db.position == "custom" then
		CustomAnchor(tooltip)
	else
		BlizzardAnchor(tooltip)
	end
end

-- Put the chosen part of the tooltip at the cursor plus the offset. If that
-- runs past an edge of the screen, flip to the other side of the cursor, then
-- clamp so the tooltip is always fully on screen.
local function PlaceAtCursor(tooltip)
	local db = ns.db
	local scale = tooltip:GetEffectiveScale()
	local cx, cy = GetCursorPosition()
	cx, cy = cx / scale, cy / scale
	local sw = GetScreenWidth() * UIParent:GetEffectiveScale() / scale
	local sh = GetScreenHeight() * UIParent:GetEffectiveScale() / scale
	local w, h = tooltip:GetWidth(), tooltip:GetHeight()
	local ox, oy = db.offsetX, db.offsetY
	local anchor = db.cursorAnchor

	local left
	if anchor:find("LEFT") then
		left = cx + ox
		if left + w > sw then left = cx - ox - w end
	elseif anchor:find("RIGHT") then
		left = cx + ox - w
		if left < 0 then left = cx - ox end
	else
		left = cx + ox - w / 2
	end

	local bottom
	if anchor:find("TOP") then
		bottom = cy + oy - h
		if bottom < 0 then bottom = cy - oy end
	else
		bottom = cy + oy
		if bottom + h > sh then bottom = cy - oy - h end
	end

	left = math.max(0, math.min(left, sw - w))
	bottom = math.max(0, math.min(bottom, sh - h))

	tooltip:ClearAllPoints()
	tooltip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
end

local function Place(tooltip)
	if ShouldFollow() then
		PlaceAtCursor(tooltip)
	elseif ns.db.position == "custom" or ns.db.cursor then
		PlaceStatic(tooltip)
	end
	-- position "default" and not on the cursor: Blizzard's anchor stays.
end

---------------------------------------------------------------------------
-- Hooks
---------------------------------------------------------------------------
local function OnUpdate(tooltip)
	if anchored[tooltip] and ShouldFollow() then PlaceAtCursor(tooltip) end
end

local function Forget(tooltip)
	anchored[tooltip] = nil
end

local function OnDefaultAnchor(tooltip)
	if not tooltip then return end
	if not hooked[tooltip] then
		hooked[tooltip] = true
		tooltip:HookScript("OnUpdate", OnUpdate)
		tooltip:HookScript("OnHide", Forget)
		-- Any later SetOwner means someone else decides where it goes.
		hooksecurefunc(tooltip, "SetOwner", Forget)
	end
	anchored[tooltip] = true
	Place(tooltip)
end

-- Re-place tooltips that are showing right now (settings or combat changed).
function ns.Apply()
	for tooltip in pairs(anchored) do
		if tooltip:IsShown() then
			if ShouldFollow() then
				PlaceAtCursor(tooltip)
			else
				PlaceStatic(tooltip)
			end
		end
	end
	ns.UpdatePlaceholder()
end

---------------------------------------------------------------------------
-- Placeholder: shows where the tooltip goes while Blizzard's Edit Mode is
-- open or the addon is unlocked, and is dragged like an Edit Mode frame
-- (see EditMode.lua).
---------------------------------------------------------------------------
local placeholder

-- Save against the nearest screen corner so the tooltip grows away from
-- that edge, like Blizzard's default spot does.
local function SavePlaceholder(frame)
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local left, right, top, bottom = frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom()
	local cx, cy = (left + right) / 2, (top + bottom) / 2
	local h = cx > sw / 2 and "RIGHT" or "LEFT"
	local v = cy > sh / 2 and "TOP" or "BOTTOM"
	local x = h == "RIGHT" and right - sw or left
	local y = v == "TOP" and top - sh or bottom
	ns.db.point = { v .. h, math.floor(x + 0.5), math.floor(y + 0.5) }
	ns.db.position = "custom"
	ns.Apply()
	ns.RefreshWindow()
end

local function CreatePlaceholder()
	local f = CreateFrame("Frame", "TikalsTooltipPlaceholder", UIParent, "TooltipBackdropTemplate")
	f:SetSize(220, 70)
	f:SetFrameStrata("DIALOG")
	f:Hide()

	local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOP", 0, -14)
	title:SetText("TikalsTooltip")
	local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hint:SetPoint("TOP", title, "BOTTOM", 0, -6)
	hint:SetText("The tooltip appears here")

	ns.AddMover(f, { name = "Tooltip", onMoved = SavePlaceholder })
	return f
end

function ns.UpdatePlaceholder()
	if not placeholder then return end
	if ns.IsMovable() then
		PlaceStatic(placeholder)
		placeholder:Show()
	else
		placeholder:Hide()
	end
end

-- Called by EditMode.lua when Edit Mode opens or closes, or on (un)lock.
function ns.OnMovableChanged()
	ns.UpdatePlaceholder()
end

---------------------------------------------------------------------------
-- Init
---------------------------------------------------------------------------
function ns.InitTooltip()
	hooksecurefunc("GameTooltip_SetDefaultAnchor", OnDefaultAnchor)
	placeholder = CreatePlaceholder()

	inCombat = InCombatLockdown() or UnitAffectingCombat("player") or false
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_REGEN_DISABLED")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:SetScript("OnEvent", function(_, event)
		inCombat = event == "PLAYER_REGEN_DISABLED"
		ns.Apply()
	end)
end
