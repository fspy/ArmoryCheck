-- Offline verification fixture for ArmoryCheck.
-- Run with: lua5.1 tests/test_addon.lua
--
-- The fixture provides only the client contracts the add-on uses and rejects
-- any other global, so a typo or a missing API fails here instead of in game.

local format = string.format
local root = os.getenv("ARMORYCHECK_ROOT")
if not root then
	root = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]+$") or "."
	root = root .. "/.."
end

local function define(name, value)
	_G[name] = value
	return value
end

local function noop() end

local frames = {}
local timers = {}
local function Fire(event, argument)
	for _, frame in ipairs(frames) do
		if frame.events[event] and frame.OnEvent then
			frame.OnEvent(frame, event, argument)
		end
	end
end

-- A widget records the handful of calls the add-on is expected to make.
-- Unlisted methods are accepted as no-ops so a template change does not need
-- a fixture change, while unknown *globals* still fail below.
local function NewWidget(kind, name, parent, template)
	local widget = {
		kind = kind,
		name = name,
		parent = parent,
		template = template,
		events = {},
		scripts = {},
		shown = true,
		text = "",
		focused = false,
		highlighted = false,
	}

	setmetatable(widget, {
		__index = function()
			return noop
		end,
	})

	function widget:RegisterEvent(event)
		self.events[event] = true
	end

	function widget:SetScript(script, handler)
		self.scripts[script] = handler
		if script == "OnEvent" then
			self.OnEvent = handler
		end
	end

	function widget:GetScript(script)
		return self.scripts[script]
	end

	function widget:Show()
		self.shown = true
	end

	function widget:Hide()
		self.shown = false
	end

	function widget:IsShown()
		return self.shown
	end

	function widget:IsVisible()
		return self.shown
	end

	function widget:SetText(text)
		self.text = tostring(text or "")
		self.highlighted = false
		local handler = self.scripts.OnTextChanged
		if handler then
			handler(self, false)
		end
	end

	function widget:GetText()
		return self.text
	end

	function widget:SetFocus()
		self.focused = true
	end

	function widget:ClearFocus()
		self.focused = false
	end

	function widget:HasFocus()
		return self.focused
	end

	function widget:HighlightText()
		self.highlighted = true
	end

	function widget:CreateFontString()
		return NewWidget("FontString", nil, self)
	end

	function widget:CreateTexture()
		return NewWidget("Texture", nil, self)
	end

	function widget:GetFrameLevel()
		return 1
	end

	function widget:GetName()
		return self.name
	end

	frames[#frames + 1] = widget
	return widget
end

define("CreateFrame", function(kind, name, parent, template)
	return NewWidget(kind, name, parent, template)
end)

define("CreateFromMixins", function(...)
	local out = {}
	for index = 1, select("#", ...) do
		for key, value in pairs((select(index, ...))) do
			out[key] = value
		end
	end
	return out
end)

-- Menu system
define("UnitPopupButtonBaseMixin", {})

local TopLevelMenuMixin = {}
function TopLevelMenuMixin:AssembleMenuEntries(contextData)
	local entries = {}
	for _, entry in ipairs(self:GetEntries() or {}) do
		entries[#entries + 1] = entry
	end
	return entries
end
define("UnitPopupTopLevelMenuMixin", TopLevelMenuMixin)
define("UnitPopupMenus", {})
define("UnitPopupManager", {
	RegisterMenu = function(self, which, menu)
		UnitPopupMenus[which] = menu
	end,
})

local FakeEntry = {}
local playerMenu = CreateFromMixins(TopLevelMenuMixin)
function playerMenu:GetEntries()
	return { FakeEntry }
end
UnitPopupMenus.PLAYER = playerMenu

-- UI contracts used by the copy window.
define("UIParent", CreateFrame("Frame", "UIParent"))
define("BackdropTemplateMixin", {})
define("GameFontNormal", {})
define("GameFontHighlight", {})
define("GameFontDisableSmall", {})
define("C_Timer", {
	After = function(_, callback)
		timers[#timers + 1] = callback
	end,
})

-- Runs queued C_Timer callbacks in order, including ones queued while running.
local function RunTimers()
	while timers[1] do
		local callback = table.remove(timers, 1)
		callback()
	end
end
local controlDown = false
define("IsControlKeyDown", function()
	return controlDown
end)

-- Client state
local unitNames = {}
local unitIsPlayer = true
local region = 1
local loadAddOnCalls = {}

define("UnitNameUnmodified", function(unit)
	local name = unitNames[unit]
	if name then
		return name[1], name[2]
	end
	return nil, nil
end)

define("UnitIsPlayer", function(unit)
	return unitIsPlayer
end)

define("GetCurrentRegion", function()
	return region
end)

define("C_AddOns", {
	LoadAddOn = function(name)
		loadAddOnCalls[#loadAddOnCalls + 1] = name
		return true
	end,
})

define("C_NameUtil", {
	ReplaceSurnameSeparatorWithLinkSeparator = function(fullName)
		return (fullName:gsub("%s+", "-"))
	end,
})

define("issecretvalue", function(value)
	return type(value) == "table" and value.__secret == true
end)

define("strlower", string.lower)

-- Fail on any global the fixture did not provide.
setmetatable(_G, {
	__index = function(_, key)
		error("add-on read undefined global: " .. tostring(key), 2)
	end,
})

-- Load the add-on files the way the client does.
local ns = {}
for _, file in ipairs({ "Core.lua", "Popup.lua", "UnitMenus.lua" }) do
	local chunk = assert(loadfile(root .. "/" .. file))
	chunk("ArmoryCheck", ns)
end

local function assertEqual(actual, expected, label)
	if actual ~= expected then
		error(format("%s: expected %q, got %q", label, tostring(expected), tostring(actual)), 2)
	end
end

-- Install when Blizzard_UnitPopup loads.
Fire("ADDON_LOADED", "Blizzard_UnitPopup")
assert(ns.InstallUnitPopup() == true, "install should succeed")
assert(playerMenu.AssembleMenuEntries ~= TopLevelMenuMixin.AssembleMenuEntries,
	"menu should be patched")

local BASE = "https://worldofwarcraft.blizzard.com/en-us/forever/us/armory"

local function popup()
	return ns.GetArmoryLinkPopup()
end

-- The clicked entry must show the link selected in the copy window; the
-- add-on must not depend on CopyToClipboard.
local function assertShownURL(expected, label)
	local frame = popup()
	assert(frame:IsShown(), label .. ": copy window shown")
	assertEqual(frame.box:GetText(), expected, label .. ": copy window text")
	assert(frame.box.focused, label .. ": copy box focused")
	assert(frame.box.highlighted, label .. ": copy window text selected")
end

local function assertHidden(label)
	assert(not popup():IsShown(), label .. ": copy window hidden")
end

-- Target frame right-click (player target).
unitNames.target = { "Ada", "Brightwood" }
unitIsPlayer = true
region = 1
local context = { unit = "target", which = "PLAYER" }
context.name, context.surname = UnitNameUnmodified("target")

local entries = playerMenu:AssembleMenuEntries(context)
assertEqual(#entries, 2, "built-in entry plus Armory entry")
assertEqual(entries[1], FakeEntry, "built-in entry preserved")

local button = entries[2]
assert(button:CanShow(context), "entry should show for a player target")
assertEqual(button:GetText(context), "Copy Armory Link", "button text")
button:OnClick(context)
assertShownURL(BASE .. "/character/ada-brightwood", "target URL")

-- The copy window is reused and its contents replaced on the next click.
local frame = popup()
assert(frame == popup(), "one copy window instance")

-- ESC closes it; the box is focused so the key reaches it.
frame.box.scripts.OnEscapePressed(frame.box)
assertHidden("after Escape")

-- Typing cannot overwrite the link: the box is read-only.
button:OnClick(context)
frame.box.scripts.OnChar(frame.box, "x")
assertEqual(frame.box:GetText(), BASE .. "/character/ada-brightwood", "typing restores the link")
assert(frame.box.highlighted, "typing re-selects the link")

-- Ctrl+C turns the hint green and the window closes itself shortly after.
assertEqual(frame.hint:GetText(), ns.Strings.POPUP_HINT, "copy hint")
controlDown = true
frame.box.scripts.OnKeyUp(frame.box, "C")
controlDown = false
assertEqual(frame.hint:GetText(), ns.Strings.POPUP_COPIED, "copied confirmation")
assert(frame:IsShown(), "window stays up for the confirmation")
RunTimers()
assertHidden("after Ctrl+C")

-- A pending auto-close is dropped when another link replaces the window.
button:OnClick(context)
controlDown = true
frame.box.scripts.OnKeyUp(frame.box, "C")
controlDown = false
button:OnClick(context)
RunTimers()
assert(frame:IsShown(), "new link survives a pending close")
assertEqual(frame.hint:GetText(), ns.Strings.POPUP_HINT, "hint reset on show")

-- Chat player name right-click (link name already uses a dash).
context = { name = "Ada-Brightwood", lineID = 11, chatType = "SAY" }
assert(button:CanShow(context), "entry should show for a chat player")
button:OnClick(context)
assertShownURL(BASE .. "/character/ada-brightwood", "chat URL")

-- Chat link that used a space instead of the link separator.
context = { name = "Ada Brightwood", lineID = 11, chatType = "SAY" }
button:OnClick(context)
assertShownURL(BASE .. "/character/ada-brightwood", "space-separated chat URL")

-- First name only falls back to the Armory search.
context = { name = "Ada", lineID = 11, chatType = "SAY" }
button:OnClick(context)
assertShownURL(BASE .. "?q=Ada", "search fallback URL")

-- Who list right-click: FRIEND menu with no chat line identity fields.
context = { which = "FRIEND", name = "Ada-Brightwood" }
assert(button:CanShow(context), "entry should show for the Who list")
button:OnClick(context)
assertShownURL(BASE .. "/character/ada-brightwood", "Who list URL")

-- Battle.net friends are not Forever characters.
context = { name = "Ada-Brightwood", lineID = 11, bnetIDAccount = 42 }
assertEqual(ns.GetArmoryLink(context), nil, "Battle.net context hidden")

-- Non-player target.
unitIsPlayer = false
context = { unit = "target" }
assertEqual(ns.GetArmoryLink(context), nil, "NPC target hidden")

-- A GUID in "unit" is not a unit token (PvP scoreboard).
unitIsPlayer = true
context = { unit = "Player-4618-00BCBDC7" }
assertEqual(ns.GetArmoryLink(context), nil, "GUID unit hidden")

-- Restricted (secret) identity never opens the copy window.
unitIsPlayer = true
popup():Hide()
context = { name = { __secret = true }, lineID = 11, chatType = "SAY" }
assertEqual(button:CanShow(context), false, "secret name hidden")
button:OnClick(context)
assertHidden("secret name")

-- Europe uses the en-gb / eu paths.
region = 3
unitNames.target = { "Ada", "Brightwood" }
context = { unit = "target" }
context.name, context.surname = UnitNameUnmodified("target")
assertEqual(ns.GetArmoryLink(context),
	"https://worldofwarcraft.blizzard.com/en-gb/forever/eu/armory/character/ada-brightwood",
	"EU URL")

-- Own character.
region = 1
unitNames.player = { "Rambleon", "Birdsong" }
context = { unit = "player" }
context.name, context.surname = UnitNameUnmodified("player")
assertEqual(ns.GetArmoryLink(context), BASE .. "/character/rambleon-birdsong", "self URL")

-- Menus registered after install are patched too.
local lateMenu = CreateFromMixins(TopLevelMenuMixin)
function lateMenu:GetEntries()
	return {}
end
UnitPopupManager:RegisterMenu("LATE", lateMenu)
assert(lateMenu.AssembleMenuEntries ~= TopLevelMenuMixin.AssembleMenuEntries,
	"late menu should be patched")

-- PLAYER_LOGIN forces UnitPopup to load.
Fire("PLAYER_LOGIN")
assertEqual(#loadAddOnCalls, 1, "one load call")
assertEqual(loadAddOnCalls[1], "Blizzard_UnitPopup", "loads Blizzard_UnitPopup")

print("ArmoryCheck: all offline checks passed")
