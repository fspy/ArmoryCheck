local ADDON_NAME, ns = ...

local issecretvalue = issecretvalue
local lower = strlower or string.lower
local format = string.format
local type = type

ns.Strings = {
	COPY_LINK = "Copy Armory Link",
	COPY_LINK_TOOLTIP = "Copies this character's Blizzard Armory URL.",
	COPIED = "Armory link copied to clipboard:",
}

-- Forever has no realms. The Armory identifies a character by its two names,
-- lowercased and joined with a dash: /forever/{region}/armory/character/{first}-{surname}.
local ARMORY_HOST = "https://worldofwarcraft.blizzard.com/%s/forever/%s/armory";

-- GetCurrentRegion(): 1 = Americas & Oceania, 2 = Korea, 3 = Europe, 4 = Taiwan, 5 = China.
local REGION_SLUGS = {
	[1] = "us",
	[2] = "kr",
	[3] = "eu",
	[4] = "tw",
}

local function UrlEncode(value)
	return (value:gsub("[^%w%-%._~]", function(char)
		return format("%%%02X", string.byte(char))
	end))
end

function ns.GetRegionSlug()
	local region = GetCurrentRegion()
	return REGION_SLUGS[region] or "us"
end

function ns.GetArmoryLanguage()
	-- Blizzard publishes the Forever Armory under these two locale paths.
	-- The region segment is what selects US/EU/KR/TW, so keep the locale fixed.
	if ns.GetRegionSlug() == "eu" then
		return "en-gb"
	end
	return "en-us"
end

local function ToLinkName(fullName)
	local replace = C_NameUtil and C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator
	if replace then
		return replace(fullName)
	end
	return (fullName:gsub("%s+", "-"))
end

-- Returns "First-Surname" or nil when no surname is available.
function ns.GetCharacterLinkName(name, surname)
	if type(name) ~= "string" or name == "" then
		return nil
	end
	if surname ~= nil and type(surname) ~= "string" then
		return nil
	end

	local fullName
	if surname and surname ~= "" then
		fullName = name .. " " .. surname
	else
		-- Chat links use "First-Surname"; accept a space as well.
		local firstName, secondName = name:match("^([^%s%-]+)[%s%-](.+)$")
		if not firstName or secondName == "" then
			return nil
		end
		fullName = firstName .. " " .. secondName
	end

	return ToLinkName(fullName)
end

function ns.GetArmoryCharacterURL(linkName)
	return format(
		"%s/character/%s",
		format(ARMORY_HOST, ns.GetArmoryLanguage(), ns.GetRegionSlug()),
		UrlEncode(lower(linkName))
	)
end

function ns.GetArmorySearchURL(name)
	return format(
		"%s?q=%s",
		format(ARMORY_HOST, ns.GetArmoryLanguage(), ns.GetRegionSlug()),
		UrlEncode(name)
	)
end

-- Menus whose contextData is a World of Warcraft character even when the
-- identity fields below are absent (for example the Who list).
local CHARACTER_MENUS = {
	FRIEND = true,
	FRIEND_OFFLINE = true,
	GUILD = true,
	GUILD_OFFLINE = true,
	CHAT_ROSTER = true,
	COMMUNITIES_WOW_MEMBER = true,
	COMMUNITIES_GUILD_MEMBER = true,
	RECENT_ALLY = true,
	RECENT_ALLY_OFFLINE = true,
	NEIGHBORHOOD_ROSTER = true,
}

local function HasCharacterSource(contextData)
	return CHARACTER_MENUS[contextData.which] == true
		or contextData.lineID ~= nil
		or contextData.chatType ~= nil
		or contextData.guid ~= nil
		or contextData.friendsList ~= nil
		or contextData.clubMemberInfo ~= nil
		or contextData.communityClubID ~= nil
		or contextData.recentAllyData ~= nil
		or contextData.isGuildMember ~= nil
end

-- Builds the Armory URL for a UnitPopup context. Returns nil when the context
-- does not identify a player character or its identity is restricted.
function ns.GetArmoryLink(contextData)
	if type(contextData) ~= "table" then
		return nil
	end

	-- Battle.net friends and Discord users are not Forever characters.
	if contextData.bnetIDAccount ~= nil or contextData.accountInfo ~= nil then
		return nil
	end

	if contextData.unit ~= nil then
		-- Some menus put a GUID in "unit" (for example the PvP scoreboard).
		-- Only pass real unit tokens to the unit API.
		if type(contextData.unit) ~= "string"
			or not contextData.unit:match("^%a+%d*$")
			or not UnitIsPlayer(contextData.unit) then
			return nil
		end
	elseif not HasCharacterSource(contextData) then
		return nil
	end

	local name, surname = contextData.name, contextData.surname
	if issecretvalue and (issecretvalue(name) or issecretvalue(surname)) then
		return nil
	end
	if type(name) ~= "string" or name == "" then
		return nil
	end

	local linkName = ns.GetCharacterLinkName(name, surname)
	if linkName then
		return ns.GetArmoryCharacterURL(linkName)
	end

	-- Surname unavailable (for example a first-name-only group member): the
	-- Armory search still resolves the character by first name.
	return ns.GetArmorySearchURL(name)
end

function ns.CopyArmoryLink(url)
	CopyToClipboard(url)
	if DEFAULT_CHAT_FRAME then
		DEFAULT_CHAT_FRAME:AddMessage(format("|cff33ff99%s|r: %s %s", ADDON_NAME, ns.Strings.COPIED, url))
	end
end
