local _, ns = ...

local controls = {}

local function DB() return ns.db end

local function RefreshControls()
	for _, control in ipairs(controls) do control:Refresh() end
end

local function Changed()
	ns.Apply()
	RefreshControls() -- some controls grey out depending on others
end

local function Round(value, step)
	return math.floor(value / step + 0.5) * step
end

local function CursorOn() return DB().cursor end

local function SetControlEnabled(control, enabled)
	control:SetEnabled(enabled)
	control:SetAlpha(enabled and 1 or 0.4)
end

---------------------------------------------------------------------------
-- Widgets (same look as TikalsCastBars)
---------------------------------------------------------------------------
local function Label(parent, text, x, y, template)
	local fs = parent:CreateFontString(nil, "ARTWORK", template or "GameFontNormal")
	fs:SetPoint("TOPLEFT", x, y)
	fs:SetText(text)
	return fs
end

-- isEnabled (optional): greys the control out when it doesn't apply.
local function Checkbox(parent, text, key, x, y, isEnabled)
	local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	cb:SetSize(26, 26)
	cb:SetPoint("TOPLEFT", x, y)
	cb.Text:SetText(text)
	cb.Text:SetFontObject("GameFontHighlight")
	cb:SetScript("OnClick", function(self)
		DB()[key] = self:GetChecked()
		Changed()
	end)
	cb.Refresh = function()
		cb:SetChecked(DB()[key])
		SetControlEnabled(cb, not isEnabled or isEnabled())
	end
	controls[#controls + 1] = cb
	return cb
end

local sliderCount = 0
local function Slider(parent, text, key, min, max, step, fmt, x, y, isEnabled)
	sliderCount = sliderCount + 1
	local s = CreateFrame("Slider", "TikalsTooltipOptionsSlider" .. sliderCount, parent, "UISliderTemplateWithLabels")
	s:SetPoint("TOPLEFT", x + 24, y)
	s:SetSize(142, 17)
	s:SetMinMaxValues(min, max)
	s:SetValueStep(step)
	s:SetObeyStepOnDrag(true)
	s.Low:SetText(min)
	s.High:SetText(max)

	local function UpdateText(value)
		s.Text:SetFormattedText("%s: " .. fmt, text, value)
	end

	s:SetScript("OnValueChanged", function(_, value, userInput)
		value = Round(value, step)
		UpdateText(value)
		if not userInput then return end
		DB()[key] = value
		ns.Apply()
	end)

	-- - / + buttons step by one unit (ten with Shift held).
	local function StepButton(label, direction, point, relPoint, offsetX)
		local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
		b:SetSize(20, 20)
		b:SetPoint(point, s, relPoint, offsetX, 0)
		b:SetText(label)
		b:SetScript("OnClick", function()
			local amount = step * (IsShiftKeyDown() and 10 or 1)
			local value = Round(DB()[key] + direction * amount, step)
			value = math.max(min, math.min(max, value))
			DB()[key] = value
			s:SetValue(value)
			ns.Apply()
		end)
		return b
	end
	local minus = StepButton("-", -1, "RIGHT", "LEFT", -4)
	local plus = StepButton("+", 1, "LEFT", "RIGHT", 4)

	s.Refresh = function()
		s:SetValue(DB()[key])
		UpdateText(DB()[key])
		local enabled = not isEnabled or isEnabled()
		SetControlEnabled(s, enabled)
		SetControlEnabled(minus, enabled)
		SetControlEnabled(plus, enabled)
	end
	controls[#controls + 1] = s
	return s
end

-- options: list of { name = , value = }.
local function Dropdown(parent, text, key, options, x, y, isEnabled)
	local label = Label(parent, text, x, y, "GameFontNormalSmall")
	local dd = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
	dd:SetPoint("TOPLEFT", x, y - 14)
	dd:SetWidth(190)
	dd:SetupMenu(function(_, root)
		for _, opt in ipairs(options) do
			root:CreateRadio(opt.name,
				function() return DB()[key] == opt.value end,
				function()
					DB()[key] = opt.value
					Changed()
				end)
		end
	end)
	dd.Refresh = function()
		dd:GenerateMenu()
		local enabled = not isEnabled or isEnabled()
		SetControlEnabled(dd, enabled)
		label:SetAlpha(enabled and 1 or 0.4)
	end
	controls[#controls + 1] = dd
	return dd
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local COL1, COL2 = 18, 250
local TOP = -76

local POSITIONS = {
	{ name = "Blizzard default", value = "default" },
	{ name = "Custom (dragged)", value = "custom" },
}

local CURSOR_ANCHORS = {
	{ name = "Top left",     value = "TOPLEFT" },
	{ name = "Top",          value = "TOP" },
	{ name = "Top right",    value = "TOPRIGHT" },
	{ name = "Bottom left",  value = "BOTTOMLEFT" },
	{ name = "Bottom",       value = "BOTTOM" },
	{ name = "Bottom right", value = "BOTTOMRIGHT" },
}

local function BuildWindow()
	local f = CreateFrame("Frame", "TikalsTooltipOptions", UIParent, "BasicFrameTemplateWithInset")
	f:SetWidth(480)
	f:SetPoint("CENTER", 0, 40)
	f:SetFrameStrata("DIALOG")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f:Hide()
	tinsert(UISpecialFrames, f:GetName()) -- close with Escape

	local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	title:SetPoint("TOP", 0, -5)
	title:SetText("TikalsTooltip")

	-- Header: unlock
	local unlock = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
	unlock:SetSize(26, 26)
	unlock:SetPoint("TOPLEFT", COL1, -33)
	unlock.Text:SetText("Unlock tooltip (drag to move, or use Edit Mode)")
	unlock.Text:SetFontObject("GameFontHighlight")
	unlock:SetScript("OnClick", function(self) ns.SetUnlocked(self:GetChecked()) end)

	local bottom = 0 -- lowest y used, to size the window

	-- Column 1: position
	local y = TOP
	Label(f, "Position", COL1, y); y = y - 22
	Dropdown(f, "Tooltip position", "position", POSITIONS, COL1, y); y = y - 52
	local resetPos = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	resetPos:SetSize(140, 24)
	resetPos:SetPoint("TOPLEFT", COL1, y)
	resetPos:SetText("Reset position")
	resetPos:SetScript("OnClick", function()
		ns.ResetPosition()
		RefreshControls()
	end)
	y = y - 34
	local note = Label(f, "Drag the tooltip in Edit Mode or\nwhen unlocked to set a custom spot.\nWhen it's on the cursor, this is where\nit goes while attaching is off.", COL1, y, "GameFontDisableSmall")
	note:SetJustifyH("LEFT")
	y = y - 56
	bottom = math.min(bottom, y)

	-- Column 2: cursor
	y = TOP
	Label(f, "Cursor", COL2, y); y = y - 20
	Checkbox(f, "Attach to cursor", "cursor", COL2, y); y = y - 26
	Checkbox(f, "Don't attach in combat", "noCursorInCombat", COL2, y, CursorOn); y = y - 34
	Dropdown(f, "Tooltip corner at cursor", "cursorAnchor", CURSOR_ANCHORS, COL2, y, CursorOn); y = y - 64
	Slider(f, "Offset X", "offsetX", -100, 100, 1, "%d", COL2, y, CursorOn); y = y - 46
	Slider(f, "Offset Y", "offsetY", -100, 100, 1, "%d", COL2, y, CursorOn); y = y - 34
	bottom = math.min(bottom, y)

	-- Footer buttons
	local reset = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	reset:SetSize(140, 24)
	reset:SetPoint("BOTTOMLEFT", 18, 14)
	reset:SetText("Reset all")
	reset:SetScript("OnClick", function()
		ns.ResetAll()
		RefreshControls()
	end)

	local close = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	close:SetSize(90, 24)
	close:SetPoint("BOTTOMRIGHT", -18, 14)
	close:SetText(CLOSE)
	close:SetScript("OnClick", function() f:Hide() end)

	f:SetHeight(-bottom + 52)

	function f:Refresh()
		unlock:SetChecked(ns.unlocked)
		RefreshControls()
	end

	f:SetScript("OnShow", f.Refresh)

	return f
end

function ns.ToggleOptions()
	ns.optionsFrame = ns.optionsFrame or BuildWindow()
	ns.optionsFrame:SetShown(not ns.optionsFrame:IsShown())
end

---------------------------------------------------------------------------
-- Entry in Game Menu > Options > AddOns
---------------------------------------------------------------------------
function ns.CreateOptions()
	if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end

	local panel = CreateFrame("Frame")
	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText("TikalsTooltip")
	local desc = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
	desc:SetText("Move the game tooltip, or attach it to your cursor.\nYou can also type /ttt.")
	desc:SetJustifyH("LEFT")

	local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	open:SetSize(200, 26)
	open:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
	open:SetText("Open TikalsTooltip")
	open:SetScript("OnClick", function()
		if SettingsPanel and SettingsPanel:IsShown() then SettingsPanel:Close(true) end
		if not (ns.optionsFrame and ns.optionsFrame:IsShown()) then ns.ToggleOptions() end
	end)

	local category = Settings.RegisterCanvasLayoutCategory(panel, "TikalsTooltip")
	Settings.RegisterAddOnCategory(category)
end
