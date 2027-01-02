local ADDON, ns = ...

---------------------------------------------------------------------------
-- Saved variables
---------------------------------------------------------------------------
ns.defaults = {
	position = "default",   -- "default" (Blizzard / Edit Mode) or "custom" (dragged)
	point = { "BOTTOMRIGHT", -95, 110 }, -- corner of the screen and offset from it
	cursor = false,         -- attach the tooltip to the cursor
	cursorAnchor = "BOTTOMLEFT", -- which part of the tooltip sits at the cursor
	offsetX = 20,
	offsetY = 20,
	noCursorInCombat = true,
}

local function CopyDefaults(src, dst)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			CopyDefaults(v, dst[k])
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
	return dst
end
ns.CopyDefaults = CopyDefaults

local function RefreshWindow()
	if ns.optionsFrame and ns.optionsFrame.Refresh then ns.optionsFrame:Refresh() end
end
ns.RefreshWindow = RefreshWindow

function ns.ResetPosition()
	ns.db.position = ns.defaults.position
	ns.db.point = CopyDefaults(ns.defaults.point, {})
	ns.Apply()
end

function ns.ResetAll()
	wipe(ns.db)
	CopyDefaults(ns.defaults, ns.db)
	ns.Apply()
end

---------------------------------------------------------------------------
-- Move mode (Blizzard's Edit Mode also unlocks; see EditMode.lua)
---------------------------------------------------------------------------
function ns.SetUnlocked(unlocked)
	ns.unlocked = unlocked
	ns.UpdateMovers()
	RefreshWindow()
end

---------------------------------------------------------------------------
-- Init & slash command
---------------------------------------------------------------------------
function ns.Print(msg)
	print("|cff66bbffTikalsTooltip|r: " .. msg)
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" and arg1 == ADDON then
		TikalsTooltipDB = TikalsTooltipDB or {}
		ns.db = CopyDefaults(ns.defaults, TikalsTooltipDB)
		self:UnregisterEvent("ADDON_LOADED")
	elseif event == "PLAYER_LOGIN" then
		ns.InitTooltip()
		ns.InitEditMode()
		ns.CreateOptions()
	end
end)

SLASH_TIKALSTOOLTIP1 = "/ttt"
SLASH_TIKALSTOOLTIP2 = "/tikalstooltip"
SlashCmdList.TIKALSTOOLTIP = function(msg)
	local cmd = (msg or ""):lower():match("^(%S*)")
	if cmd == "unlock" or cmd == "move" then
		ns.SetUnlocked(true)
		ns.Print("Tooltip unlocked. Drag it to move (it snaps like Edit Mode, hold Shift to place freely), /ttt lock when done.")
	elseif cmd == "lock" then
		ns.SetUnlocked(false)
		ns.Print("Tooltip locked.")
	elseif cmd == "reset" then
		ns.ResetAll()
		RefreshWindow()
		ns.Print("Settings reset.")
	elseif cmd == "" or cmd == "config" or cmd == "options" then
		ns.ToggleOptions()
	else
		ns.Print("Commands: /ttt (options), /ttt unlock, /ttt lock, /ttt reset")
	end
end
