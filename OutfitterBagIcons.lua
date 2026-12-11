local ICON_SIZE, ICON_GAP, ICON_INSET = 10, 1, 1
local followedFrames = {}
local refreshPending = false

local function UpdateButton(button, bagFrame)
	local icons = button.OutfitterSetIcons
	local bag = button.GetBagID and button:GetBagID() or button.bagID or bagFrame:GetID()
	local slot = button:GetID()
	local item

	if Outfitter:IsInitialized() and not Outfitter.Settings.Options.DisableBagIcons
	and type(bag) == "number" and bag >= 0
	and bag <= Outfitter.NUM_TOTAL_EQUIPPED_BAG_SLOTS and slot then
		item = Outfitter:GetBagItemInfo(bag, slot)
	end

	local count = 0
	if item and item.ItemSlotName then
		for _, category in ipairs(Outfitter.cCategoryOrder) do
			for _, outfit in ipairs(Outfitter.Settings.Outfits[category] or {}) do
				if outfit:OutfitUsesItem(item) then
					count = count + 1
					if not icons then
						icons = {}
						button.OutfitterSetIcons = icons
					end
					if not icons[count] then
						icons[count] = button:CreateTexture(nil, "OVERLAY", nil, 7)
						icons[count]:SetSize(ICON_SIZE, ICON_SIZE)
					end
					local icon = icons[count]
					local columns = math.max(1, math.floor((button:GetWidth() - 2 * ICON_INSET + ICON_GAP) / (ICON_SIZE + ICON_GAP)))
					icon:ClearAllPoints()
					icon:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT",
						ICON_INSET + ((count - 1) % columns) * (ICON_SIZE + ICON_GAP),
						ICON_INSET + math.floor((count - 1) / columns) * (ICON_SIZE + ICON_GAP))
					icon:SetTexture(Outfitter.OutfitBar:GetOutfitTexture(outfit))
					icon:Show()
				end
			end
		end
	end

	for index = count + 1, #(icons or {}) do
		icons[index]:Hide()
	end
end

local function UpdateBag(frame)
	if not frame:IsShown() then return end

	if frame.Items then
		for _, button in ipairs(frame.Items) do
			UpdateButton(button, frame)
		end
	elseif frame.EnumerateValidItems then
		for _, button in frame:EnumerateValidItems() do
			UpdateButton(button, frame)
		end
	else
		local name = frame:GetName()
		for index = 1, frame.size or 0 do
			local button = name and _G[name.."Item"..index]
			if button then UpdateButton(button, frame) end
		end
	end
end

local function FollowBag(frame)
	if not frame or followedFrames[frame] then return end
	followedFrames[frame] = true
	local method = frame.UpdateItems and "UpdateItems" or frame.Update and "Update"
	if method then
		hooksecurefunc(frame, method, UpdateBag)
	end
	frame:HookScript("OnShow", UpdateBag)
end

local function FollowBags()
	FollowBag(ContainerFrameCombinedBags)
	for index = 1, NUM_TOTAL_BAG_FRAMES or NUM_CONTAINER_FRAMES or 13 do
		FollowBag(_G["ContainerFrame"..index])
	end
end

local function Refresh()
	refreshPending = false
	FollowBags()
	for frame in pairs(followedFrames) do
		UpdateBag(frame)
	end
end

function Outfitter:SetShowBagIcons(show)
	self.Settings.Options.DisableBagIcons = not show or nil
	Refresh()
end

local function QueueRefresh()
	if not refreshPending then
		refreshPending = true
		C_Timer.After(0, Refresh)
	end
end

for _, event in ipairs({"OUTFITTER_INIT", "ADD_OUTFIT", "DELETE_OUTFIT", "EDIT_OUTFIT", "DID_RENAME_OUTFIT"}) do
	Outfitter:RegisterOutfitEvent(event, QueueRefresh)
end

Outfitter.EventLib:RegisterCustomEvent("OUTFITTER_BAGS_CHANGED", QueueRefresh)
Outfitter.EventLib:RegisterCustomEvent("OUTFITTER_INVENTORY_CHANGED", QueueRefresh)

if ContainerFrame_Update then
	hooksecurefunc("ContainerFrame_Update", UpdateBag)
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_LOGIN")
watcher:RegisterEvent("ADDON_LOADED")
watcher:RegisterEvent("BAG_UPDATE_DELAYED")
watcher:RegisterEvent("GET_ITEM_INFO_RECEIVED")
watcher:RegisterEvent("EQUIPMENT_SETS_CHANGED")
watcher:SetScript("OnEvent", QueueRefresh)
