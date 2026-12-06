local _, ns = ...

local PATCHED = setmetatable({}, { __mode = "k" })
local ArmoryButton

local function CreateArmoryButton()
	if ArmoryButton then
		return ArmoryButton
	end

	ArmoryButton = CreateFromMixins(UnitPopupButtonBaseMixin)

	function ArmoryButton:GetText(contextData)
		return ns.Strings.COPY_LINK
	end

	function ArmoryButton:GetTooltipText(contextData)
		return ns.Strings.COPY_LINK_TOOLTIP
	end

	function ArmoryButton:CanShow(contextData)
		return ns.GetArmoryLink(contextData) ~= nil
	end

	function ArmoryButton:OnClick(contextData)
		local url = ns.GetArmoryLink(contextData)
		if url then
			ns.CopyArmoryLink(url)
		end
	end

	return ArmoryButton
end

local function PatchMenu(menu)
	if type(menu) ~= "table" or PATCHED[menu] then
		return
	end

	local assembleEntries = menu.AssembleMenuEntries
	if type(assembleEntries) ~= "function" then
		return
	end

	PATCHED[menu] = true

	menu.AssembleMenuEntries = function(self, contextData)
		local entries = assembleEntries(self, contextData)
		if type(entries) == "table" then
			entries[#entries + 1] = CreateArmoryButton()
		end
		return entries
	end
end

function ns.InstallUnitPopup()
	if type(UnitPopupMenus) ~= "table"
		or type(UnitPopupManager) ~= "table"
		or UnitPopupButtonBaseMixin == nil then
		return false
	end

	for _, menu in pairs(UnitPopupMenus) do
		PatchMenu(menu)
	end

	if not ns.RegisterMenuHooked then
		ns.RegisterMenuHooked = true

		local registerMenu = UnitPopupManager.RegisterMenu
		UnitPopupManager.RegisterMenu = function(self, which, menu)
			registerMenu(self, which, menu)
			PatchMenu(menu)
		end
	end

	return true
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:SetScript("OnEvent", function(self, event, addonName)
	if event == "ADDON_LOADED" then
		if addonName == "Blizzard_UnitPopup" then
			ns.InstallUnitPopup()
		end
	elseif event == "PLAYER_LOGIN" then
		-- UnitPopup can be loaded on demand by the client; make sure it is
		-- resident so the menu entry is ready for the first right-click.
		if C_AddOns and C_AddOns.LoadAddOn then
			C_AddOns.LoadAddOn("Blizzard_UnitPopup")
		end
		ns.InstallUnitPopup()
	end
end)
