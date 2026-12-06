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

local frames = {}
local function Fire(event, argument)
	for _, frame in ipairs(frames) do
		if frame.events[event] and frame.OnEvent then
			frame.OnEvent(frame, event, argument)
		end
	end
end

define("CreateFrame", function(kind)
	local frame = { events = {} }
	function frame:RegisterEvent(event)
		self.events[event] = true
	end
	function frame:SetScript(script, handler)
		self.OnEvent = handler
	end
	frames[#frames + 1] = frame
	return frame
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

-- Client state
local unitNames = {}
local unitIsPlayer = true
local region = 1
local lastCopied
local lastMessage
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

define("CopyToClipboard", function(text)
	lastCopied = text
end)

define("DEFAULT_CHAT_FRAME", {
	AddMessage = function(self, message)
		lastMessage = message
	end,
})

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
local core = assert(loadfile(root .. "/Core.lua"))
core("ArmoryCheck", ns)
local menus = assert(loadfile(root .. "/UnitMenus.lua"))
menus("ArmoryCheck", ns)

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
assertEqual(lastCopied, BASE .. "/character/ada-brightwood", "target URL")
assert(lastMessage and lastMessage:find("ada-brightwood", 1, true), "chat confirmation")

-- Chat player name right-click (link name already uses a dash).
lastCopied = nil
context = { name = "Ada-Brightwood", lineID = 11, chatType = "SAY" }
assert(button:CanShow(context), "entry should show for a chat player")
button:OnClick(context)
assertEqual(lastCopied, BASE .. "/character/ada-brightwood", "chat URL")

-- Chat link that used a space instead of the link separator.
lastCopied = nil
context = { name = "Ada Brightwood", lineID = 11, chatType = "SAY" }
button:OnClick(context)
assertEqual(lastCopied, BASE .. "/character/ada-brightwood", "space-separated chat URL")

-- First name only falls back to the Armory search.
lastCopied = nil
context = { name = "Ada", lineID = 11, chatType = "SAY" }
button:OnClick(context)
assertEqual(lastCopied, BASE .. "?q=Ada", "search fallback URL")

-- Who list right-click: FRIEND menu with no chat line identity fields.
lastCopied = nil
context = { which = "FRIEND", name = "Ada-Brightwood" }
assert(button:CanShow(context), "entry should show for the Who list")
button:OnClick(context)
assertEqual(lastCopied, BASE .. "/character/ada-brightwood", "Who list URL")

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

-- Restricted (secret) identity.
unitIsPlayer = true
lastCopied = nil
context = { name = { __secret = true }, lineID = 11, chatType = "SAY" }
assertEqual(button:CanShow(context), false, "secret name hidden")
button:OnClick(context)
assertEqual(lastCopied, nil, "secret name copies nothing")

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
