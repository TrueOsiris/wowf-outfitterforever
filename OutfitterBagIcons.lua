local ICON_SIZE, ICON_GAP, ICON_INSET = 10, 1, 1
local ITEM_CACHE_LIMIT = 500
local NO_ICONS = {}
local followedFrames = {}
local refreshPending = false

-- The bags redraw often (quest progress, new items) and other addons' item lookups fire
-- GET_ITEM_INFO_RECEIVED all the time, so the icons are worked out once per item link and
-- each button remembers what it shows. Anything that can change the answer bumps generation.
local generation = 0
local texturesByLink = {}
local itemsByLink, numItemsByLink = {}, 0
local waitingForItemInfo = false

local function Invalidate()
	generation = generation + 1
	wipe(texturesByLink)
end

local function GetLinkItem(link)
	local item = itemsByLink[link]
	if item then return item end

	item = Outfitter:GetItemInfoFromLink(link)
	if not (item and item.InvType) then return end -- the game hasn't sent the item's data yet

	if numItemsByLink >= ITEM_CACHE_LIMIT then
		wipe(itemsByLink)
		numItemsByLink = 0
	end
	itemsByLink[link] = item
	numItemsByLink = numItemsByLink + 1
	return item
end

local function GetOutfitTextures(link)
	local textures = texturesByLink[link]
	if textures then return textures end

	textures = NO_ICONS
	if link:find("|Hitem:", 1, true) then
		local item = GetLinkItem(link)
		if not item then
			waitingForItemInfo = true
			return
		end
		if item.ItemSlotName then
			for _, category in ipairs(Outfitter.cCategoryOrder) do
				for _, outfit in ipairs(Outfitter.Settings.Outfits[category] or {}) do
					if outfit:OutfitUsesItem(item) then
						if textures == NO_ICONS then textures = {} end
						textures[#textures + 1] = Outfitter.OutfitBar:GetOutfitTexture(outfit)
					end
				end
			end
		end
	end

	texturesByLink[link] = textures
	return textures
end

local function UpdateButton(button, bagFrame)
	local bag = button.GetBagID and button:GetBagID() or button.bagID or bagFrame:GetID()
	local slot = button:GetID()
	local link

	if Outfitter:IsInitialized() and not Outfitter.Settings.Options.DisableBagIcons
	and type(bag) == "number" and bag >= 0
	and bag <= Outfitter.NUM_TOTAL_EQUIPPED_BAG_SLOTS and slot then
		link = C_Container.GetContainerItemLink(bag, slot)
	end

	if button.OutfitterGeneration == generation and button.OutfitterLink == link then
		return
	end

	local textures = link and GetOutfitTextures(link) or NO_ICONS
	if textures then
		button.OutfitterGeneration, button.OutfitterLink = generation, link
	else
		button.OutfitterGeneration, button.OutfitterLink = nil, nil
		textures = NO_ICONS
	end

	local icons = button.OutfitterSetIcons
	local count = #textures
	if count > 0 then
		if not icons then
			icons = {}
			button.OutfitterSetIcons = icons
		end
		local columns = math.max(1, math.floor((button:GetWidth() - 2 * ICON_INSET + ICON_GAP) / (ICON_SIZE + ICON_GAP)))
		for index, texture in ipairs(textures) do
			local icon = icons[index]
			if not icon then
				icon = button:CreateTexture(nil, "OVERLAY", nil, 7)
				icon:SetSize(ICON_SIZE, ICON_SIZE)
				icons[index] = icon
			end
			icon:ClearAllPoints()
			icon:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT",
				ICON_INSET + ((index - 1) % columns) * (ICON_SIZE + ICON_GAP),
				ICON_INSET + math.floor((index - 1) / columns) * (ICON_SIZE + ICON_GAP))
			icon:SetTexture(texture)
			icon:Show()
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
	waitingForItemInfo = false
	FollowBags()
	for frame in pairs(followedFrames) do
		UpdateBag(frame)
	end
end

local function QueueRefresh()
	if not refreshPending then
		refreshPending = true
		C_Timer.After(0, Refresh)
	end
end

local function InvalidateAndRefresh()
	Invalidate()
	QueueRefresh()
end

function Outfitter:SetShowBagIcons(show)
	self.Settings.Options.DisableBagIcons = not show or nil
	Invalidate()
	Refresh()
end

for _, event in ipairs({"OUTFITTER_INIT", "ADD_OUTFIT", "DELETE_OUTFIT", "EDIT_OUTFIT", "DID_RENAME_OUTFIT"}) do
	Outfitter:RegisterOutfitEvent(event, InvalidateAndRefresh)
end

-- Whether an outfit uses an item can depend on how many copies are in the bags and on you
Outfitter.EventLib:RegisterCustomEvent("OUTFITTER_BAGS_CHANGED", InvalidateAndRefresh)
Outfitter.EventLib:RegisterCustomEvent("OUTFITTER_INVENTORY_CHANGED", InvalidateAndRefresh)

if ContainerFrame_Update then
	hooksecurefunc("ContainerFrame_Update", UpdateBag)
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_LOGIN")
watcher:RegisterEvent("ADDON_LOADED")
watcher:RegisterEvent("BAG_UPDATE_DELAYED")
watcher:RegisterEvent("GET_ITEM_INFO_RECEIVED")
watcher:RegisterEvent("EQUIPMENT_SETS_CHANGED")
watcher:SetScript("OnEvent", function(_, event)
	if event == "GET_ITEM_INFO_RECEIVED" then
		if waitingForItemInfo then InvalidateAndRefresh() end
	elseif event == "EQUIPMENT_SETS_CHANGED" then
		InvalidateAndRefresh()
	else
		QueueRefresh()
	end
end)
