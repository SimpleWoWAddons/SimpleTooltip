local _, ns = ...

---------------------------------------------------------------------------
-- Moving frames the Edit Mode way
--
-- While Blizzard's Edit Mode is open (or the addon is unlocked), every
-- registered frame gets Edit Mode's blue selection box and can be dragged.
-- Red lines show what it will snap to, and it snaps when dropped, the same
-- way EditModeMagnetismManager does (Blizzard_EditMode/Shared/EditModeUtil.lua):
-- screen edges and centre, the Edit Mode grid (when shown), our other frames
-- and Blizzard's Edit Mode frames. Edit Mode's own "Snap" checkbox is
-- respected, and Shift always places freely.
--
-- Blizzard's Edit Mode state is only ever read here. Registering our frames
-- with it or writing to its tables would taint it and could block actions.
-- Shared between the Tikals addons; keep the copies the same.
--
-- All coordinates are in UIParent units.
---------------------------------------------------------------------------
local DEFAULT_RANGE = 8 -- screen pixels, same as Edit Mode
local LINE_COLOR = { 1, 0, 0, 1 }
local LINE_THICKNESS = 1.5
local PADDING = 2

-- Blizzard's selection box layout (EditModeSystemSelectionLayout in
-- EditModeSystemTemplates.lua).
local SELECTION_LAYOUT = {
	TopRightCorner    = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = 8 },
	TopLeftCorner     = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = 8 },
	BottomLeftCorner  = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = -8 },
	BottomRightCorner = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = -8 },
	TopEdge    = { atlas = "_%s-NineSlice-EdgeTop" },
	BottomEdge = { atlas = "_%s-NineSlice-EdgeBottom" },
	LeftEdge   = { atlas = "!%s-NineSlice-EdgeLeft" },
	RightEdge  = { atlas = "!%s-NineSlice-EdgeRight" },
	Center     = { atlas = "%s-NineSlice-Center", x = -8, y = 8, x1 = 8, y1 = -8 },
}
local HIGHLIGHT_KIT = "editmode-actionbar-highlight"
local SELECTED_KIT = "editmode-actionbar-selected"

ns.unlocked = false -- the addon's own Unlock checkbox / slash command
ns.editMode = false -- Blizzard's Edit Mode is open
ns.movers = {}

local inCombat = false

-- A region's left, right, bottom, top in UIParent units.
local function Rect(region)
	local left, bottom, width, height = region:GetRect()
	if not left then return nil end
	local s = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return left * s, (left + width) * s, bottom * s, (bottom + height) * s
end

local function Range()
	local range = EditModeMagnetismManager and EditModeMagnetismManager.magnetismRange or DEFAULT_RANGE
	return range / UIParent:GetEffectiveScale()
end

function ns.IsEditModeActive()
	return EditModeManagerFrame ~= nil and EditModeManagerFrame.IsEditModeActive ~= nil
		and EditModeManagerFrame:IsEditModeActive() or false
end

function ns.IsMovable()
	return ns.unlocked or ns.editMode
end

function ns.IsSnapEnabled()
	if IsShiftKeyDown() then return false end
	if ns.editMode and EditModeManagerFrame and EditModeManagerFrame.IsSnapEnabled then
		return EditModeManagerFrame:IsSnapEnabled() and true or false
	end
	return true
end

---------------------------------------------------------------------------
-- Finding the snap
---------------------------------------------------------------------------
-- Best candidate on one axis: my edges (low, high, centre) against a target
-- value. which is "low", "high", "center" or "any" (try all three).
local function Closest(best, mine, value, which, range)
	local function try(edge)
		local delta = value - mine[edge]
		local dist = math.abs(delta)
		if dist <= range and (not best or dist < best.dist) then
			best = { delta = delta, dist = dist, line = value }
		end
	end
	if which == "any" then
		try("low"); try("high"); try("center")
	else
		try(which)
	end
	return best
end

-- Other frames to snap to: our other movers and Blizzard's Edit Mode frames.
local function ForEachTarget(mover, fn)
	for _, other in ipairs(ns.movers) do
		if other ~= mover and other:IsVisible() then
			local l, r, b, t = Rect(other)
			if l then fn(l, r, b, t) end
		end
	end
	local frames = EditModeManagerFrame and EditModeManagerFrame.registeredSystemFrames
	if type(frames) == "table" then
		for _, frame in ipairs(frames) do
			if frame.IsVisible and frame:IsVisible() and frame.Selection then
				local l, r, b, t = Rect(frame.Selection)
				if l and r > l and t > b then fn(l, r, b, t) end
			end
		end
	end
end

-- The x and y snaps (each nil or { delta, line }) for a mover being dragged.
local function FindSnap(mover)
	local l, r, b, t = Rect(mover)
	if not l then return nil, nil end
	local range = Range()
	local mx = { low = l, high = r, center = (l + r) / 2 }
	local my = { low = b, high = t, center = (b + t) / 2 }
	local x, y

	-- Screen edges and centre (like GetTopLevelParentCheckPoints).
	local sl, sr, sb, st = Rect(UIParent)
	local scx, scy = (sl + sr) / 2, (sb + st) / 2
	x = Closest(x, mx, sl, "low", range)
	x = Closest(x, mx, sr, "high", range)
	x = Closest(x, mx, scx, "any", range)
	y = Closest(y, my, sb, "low", range)
	y = Closest(y, my, st, "high", range)
	y = Closest(y, my, scy, "any", range)

	-- Edit Mode grid lines, when the grid is shown.
	local grid = EditModeMagnetismManager and EditModeMagnetismManager.magneticGridLines
	if ns.editMode and type(grid) == "table" and EditModeManagerFrame.Grid
		and EditModeManagerFrame.Grid:IsShown() then
		for _, value in pairs(grid.vertical or {}) do x = Closest(x, mx, value, "any", range) end
		for _, value in pairs(grid.horizontal or {}) do y = Closest(y, my, value, "any", range) end
	end

	-- Other frames, but only those close on the other axis.
	ForEachTarget(mover, function(fl, fr, fb, ft)
		if b <= ft + range and t >= fb - range then
			x = Closest(x, mx, fr, "low", range)  -- my left against their right
			x = Closest(x, mx, fl, "high", range) -- my right against their left
			x = Closest(x, mx, fl, "low", range)  -- left edges line up
			x = Closest(x, mx, fr, "high", range) -- right edges line up
			x = Closest(x, mx, (fl + fr) / 2, "center", range)
		end
		if l <= fr + range and r >= fl - range then
			y = Closest(y, my, ft, "low", range)  -- my bottom against their top
			y = Closest(y, my, fb, "high", range) -- my top against their bottom
			y = Closest(y, my, fb, "low", range)
			y = Closest(y, my, ft, "high", range)
			y = Closest(y, my, (fb + ft) / 2, "center", range)
		end
	end)

	return x, y
end

---------------------------------------------------------------------------
-- Preview lines while dragging
---------------------------------------------------------------------------
local overlay, vLine, hLine, dragging

local function CreateOverlay()
	overlay = CreateFrame("Frame", nil, UIParent)
	overlay:SetAllPoints()
	overlay:SetFrameStrata("DIALOG")
	local function line()
		local l = overlay:CreateLine(nil, "OVERLAY")
		l:SetColorTexture(unpack(LINE_COLOR))
		l:SetThickness(LINE_THICKNESS)
		l:Hide()
		return l
	end
	vLine, hLine = line(), line()
	overlay:Hide()
	overlay:SetScript("OnUpdate", function()
		if not dragging then overlay:Hide() return end
		local x, y
		if ns.IsSnapEnabled() then x, y = FindSnap(dragging) end
		local ol, _, ob = Rect(overlay)
		if x then
			vLine:SetStartPoint("BOTTOMLEFT", overlay, x.line - ol, 0)
			vLine:SetEndPoint("TOPLEFT", overlay, x.line - ol, 0)
		end
		vLine:SetShown(x ~= nil)
		if y then
			hLine:SetStartPoint("BOTTOMLEFT", overlay, 0, y.line - ob)
			hLine:SetEndPoint("BOTTOMRIGHT", overlay, 0, y.line - ob)
		end
		hLine:SetShown(y ~= nil)
	end)
end

---------------------------------------------------------------------------
-- Movers (the selection box over a frame)
---------------------------------------------------------------------------
local function SetSelected(mover, selected)
	local kit = selected and SELECTED_KIT or HIGHLIGHT_KIT
	if mover.kit ~= kit then
		NineSliceUtil.ApplyLayout(mover, SELECTION_LAYOUT, kit)
		mover.kit = kit
	end
	mover.label:SetShown(selected or mover:IsMouseOver())
end

local function StartDrag(mover)
	if not ns.IsMovable() or (mover.protected and InCombatLockdown()) then return end
	mover.target:StartMoving()
	mover.dragging = true
	SetSelected(mover, true)
	if not overlay then CreateOverlay() end
	dragging = mover
	overlay:Show()
end

-- Drop: snap like Edit Mode does, then let the addon save the position.
local function StopDrag(mover)
	if not mover.dragging then return end
	mover.dragging = false
	local target = mover.target
	target:StopMovingOrSizing()
	dragging = nil
	if overlay then
		vLine:Hide()
		hLine:Hide()
		overlay:Hide()
	end
	SetSelected(mover, false)

	local snapX, snapY
	if ns.IsSnapEnabled() then snapX, snapY = FindSnap(mover) end

	-- Snap deltas are in UIParent units; point offsets are in the target's own.
	local ratio = target:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local point, _, relPoint, x, y = target:GetPoint(1)
	if snapX then x = x + snapX.delta / ratio end
	if snapY then y = y + snapY.delta / ratio end
	x, y = math.floor(x + 0.5), math.floor(y + 0.5)
	target:ClearAllPoints()
	target:SetPoint(point, UIParent, relPoint, x, y)
	if mover.onMoved then mover.onMoved(target, point, relPoint, x, y) end
end

-- Make target movable the Edit Mode way.
-- opts.name:        label and tooltip title
-- opts.onMoved:     function(target, point, relPoint, x, y) to save the spot
-- opts.protected:   target is or holds secure frames: no moving in combat
-- opts.isAvailable: optional function; the box only shows while it's true
function ns.AddMover(target, opts)
	target:SetMovable(true)
	target:SetClampedToScreen(true)

	local m = CreateFrame("Frame", nil, UIParent)
	m:SetFrameStrata("DIALOG")
	m:SetPoint("TOPLEFT", target, "TOPLEFT", -PADDING, PADDING)
	m:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", PADDING, -PADDING)
	m:EnableMouse(true)
	m:RegisterForDrag("LeftButton")
	m:Hide()
	m.target = target
	m.onMoved = opts.onMoved
	m.protected = opts.protected
	m.isAvailable = opts.isAvailable

	m.label = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	m.label:SetPoint("CENTER")
	m.label:SetText(opts.name)

	m:SetScript("OnDragStart", StartDrag)
	m:SetScript("OnDragStop", StopDrag)
	m:SetScript("OnHide", StopDrag)
	m:SetScript("OnMouseUp", function(_, button)
		if button == "RightButton" and ns.unlocked and not ns.editMode then ns.SetUnlocked(false) end
	end)
	m:SetScript("OnEnter", function(self)
		self.label:Show()
		GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
		GameTooltip:SetText(opts.name)
		GameTooltip:AddLine("Drag to move. Hold Shift to place freely.", 1, 1, 1)
		if not ns.editMode then GameTooltip:AddLine("Right-click to lock.", 1, 1, 1) end
		GameTooltip:Show()
	end)
	m:SetScript("OnLeave", function(self)
		if not self.dragging then self.label:Hide() end
		GameTooltip_Hide()
	end)

	SetSelected(m, false)
	ns.movers[#ns.movers + 1] = m
	return m
end

function ns.UpdateMovers()
	local movable = ns.IsMovable()
	for _, m in ipairs(ns.movers) do
		local show = movable and not (m.protected and inCombat)
			and (not m.isAvailable or m.isAvailable())
		m:SetShown(show)
	end
	if ns.OnMovableChanged then ns.OnMovableChanged(movable) end
end

---------------------------------------------------------------------------
-- Following Edit Mode (public callbacks only) and combat
---------------------------------------------------------------------------
function ns.InitEditMode()
	if EventRegistry and EventRegistry.RegisterCallback then
		EventRegistry:RegisterCallback("EditMode.Enter", function()
			ns.editMode = true
			ns.UpdateMovers()
		end, ns)
		EventRegistry:RegisterCallback("EditMode.Exit", function()
			ns.editMode = false
			ns.UpdateMovers()
		end, ns)
	end
	ns.editMode = ns.IsEditModeActive()
	inCombat = InCombatLockdown()

	-- PLAYER_REGEN_DISABLED comes just before the lockdown, in time to drop
	-- frames that hold secure buttons.
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_REGEN_DISABLED")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:SetScript("OnEvent", function(_, event)
		inCombat = event == "PLAYER_REGEN_DISABLED"
		ns.UpdateMovers()
	end)
	ns.UpdateMovers()
end
