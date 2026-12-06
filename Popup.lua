local _, ns = ...

local type = type
local C_Timer = C_Timer
local IsControlKeyDown = IsControlKeyDown

local WIDTH, HEIGHT = 620, 96
local CLOSE_DELAY = 0.6
local LINK_COLOR = { 0.55, 0.75, 1.0 }
local HINT_COLOR = { 0.62, 0.62, 0.62 }
local DONE_COLOR = { 0.20, 0.90, 0.60 }

local popup

-- A text box is the only reliable way to get text onto the system clipboard:
-- the client's CopyToClipboard is not dependable, while Ctrl+C on a focused
-- EditBox always is.
local function CreatePopup()
	local frame = CreateFrame("Frame", "ArmoryCheckLinkPopup", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	frame:SetSize(WIDTH, HEIGHT)
	frame:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
	frame:SetFrameStrata("DIALOG")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:Hide()

	if frame.SetBackdrop then
		frame:SetBackdrop({
			bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
			edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
			tile = true,
			tileSize = 32,
			edgeSize = 24,
			insets = { left = 8, right = 8, top = 8, bottom = 8 },
		})
		frame:SetBackdropColor(0.05, 0.05, 0.06, 0.96)
	end

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", 16, -14)
	title:SetText(ns.Strings.POPUP_TITLE)

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -4, -4)
	close:SetScript("OnClick", function()
		frame:Hide()
	end)
	-- Deliberately not in UISpecialFrames: CloseSpecialWindows reads the named
	-- global from secure code, and a frame created here taints that read. ESC
	-- closes from the focused link box and from the close button instead.

	-- The link well reads as text to copy rather than a field to fill in.
	local well = CreateFrame("Frame", nil, frame, BackdropTemplateMixin and "BackdropTemplate" or nil)
	well:SetPoint("TOPLEFT", 16, -38)
	well:SetPoint("TOPRIGHT", -16, -38)
	well:SetHeight(28)
	well:SetFrameLevel(frame:GetFrameLevel() + 1)
	if well.SetBackdrop then
		well:SetBackdrop({
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			edgeSize = 8,
			insets = { left = 2, right = 2, top = 2, bottom = 2 },
		})
		well:SetBackdropColor(0, 0, 0, 0.6)
		well:SetBackdropBorderColor(1, 1, 1, 0.2)
	end

	local box = CreateFrame("EditBox", nil, well)
	box:SetPoint("TOPLEFT", 8, -1)
	box:SetPoint("BOTTOMRIGHT", -8, 1)
	box:SetAutoFocus(false)
	box:SetFontObject(GameFontHighlight)
	box:SetTextColor(LINK_COLOR[1], LINK_COLOR[2], LINK_COLOR[3])
	box:SetHighlightColor(0.20, 0.85, 0.55, 0.35)
	box:SetJustifyH("LEFT")
	box:SetJustifyV("MIDDLE")
	box:SetTextInsets(2, 2, 0, 0)
	box:EnableMouse(true)

	local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	hint:SetPoint("TOP", well, "BOTTOM", 0, -8)
	hint:SetTextColor(HINT_COLOR[1], HINT_COLOR[2], HINT_COLOR[3])
	hint:SetText(ns.Strings.POPUP_HINT)

	local function SelectAll()
		box:SetFocus()
		box:HighlightText()
	end

	-- The unit popup closes right after the click and can take keyboard focus
	-- with it, so select again on the next frame, once the menu is gone.
	local function SelectAllSoon()
		C_Timer.After(0, function()
			if frame:IsShown() then
				SelectAll()
			end
		end)
	end

	box:SetScript("OnEditFocusGained", function(self)
		self:HighlightText()
	end)
	box:SetScript("OnMouseUp", SelectAllSoon)
	box:SetScript("OnEscapePressed", function()
		frame:Hide()
	end)
	box:SetScript("OnEnterPressed", function()
		frame:Hide()
	end)
	-- Read-only: typing, pasting, and cutting restore the link and re-select it.
	box:SetScript("OnChar", function(self)
		self:SetText(self.link or "")
		self:HighlightText()
	end)
	box:SetScript("OnTextChanged", function(self, userInput)
		if userInput then
			self:SetText(self.link or "")
			self:HighlightText()
		end
	end)
	box:SetScript("OnKeyUp", function(_, key)
		if key == "C" and IsControlKeyDown() then
			hint:SetText(ns.Strings.POPUP_COPIED)
			hint:SetTextColor(DONE_COLOR[1], DONE_COLOR[2], DONE_COLOR[3])
			-- The client copies on key down, so the clipboard already has the
			-- link by now. Close after the confirmation, unless another link
			-- replaced this one first.
			local token = {}
			frame.closeToken = token
			C_Timer.After(CLOSE_DELAY, function()
				if frame.closeToken == token then
					frame:Hide()
				end
			end)
		end
	end)
	frame:SetScript("OnMouseDown", SelectAll)
	frame:SetScript("OnHide", function()
		box:ClearFocus()
	end)

	frame.box, frame.hint = box, hint
	return frame
end

function ns.GetArmoryLinkPopup()
	if not popup then
		popup = CreatePopup()
	end
	return popup
end

-- Shows the link selected in a copy window so the player can press Ctrl+C.
function ns.ShowArmoryLink(url)
	if type(url) ~= "string" or url == "" then
		return
	end

	local frame = ns.GetArmoryLinkPopup()
	frame.closeToken = nil
	frame.box.link = url
	frame.box:SetText(url)
	frame.hint:SetText(ns.Strings.POPUP_HINT)
	frame.hint:SetTextColor(HINT_COLOR[1], HINT_COLOR[2], HINT_COLOR[3])
	frame:Show()
	frame.box:SetFocus()
	frame.box:HighlightText()

	C_Timer.After(0, function()
		if frame:IsShown() then
			frame.box:SetFocus()
			frame.box:HighlightText()
		end
	end)
end
