local failures = 0
local function Check(condition, message)
	if not condition then
		failures = failures + 1
		print("FAIL [bag icons] " .. message)
	end
end

_G.W = nil
local W = dofile("tests/wow.lua")
W.projectId, W.expansionLevel = 18, 0
dofile("tests/fakes.lua")
local env = W.env
W.equipped = {}
W.bags = { [0] = { [1] = { id = 1002, count = 1 }, [2] = { id = 1016, count = 1 } } }

rawset(env, "ContainerFrame_Update", false)
rawset(env, "NUM_TOTAL_BAG_FRAMES", 1)
local bag = W.NewFrame("Frame", "ContainerFrameCombinedBags", env.UIParent)
bag.UpdateItems = function() end
bag.Items = {}
for slot = 1, 2 do
	local button = W.NewFrame("Button", nil, bag, nil, slot)
	button:SetSize(36, 36)
	button.GetBagID = function() return 0 end
	bag.Items[slot] = button
end

W.LoadToc("OutfitterForever.toc")
W.Fire("ADDON_LOADED", W.addonName)
W.Fire("VARIABLES_LOADED")
W.loggedIn = true
W.Fire("PLAYER_LOGIN")
W.Fire("PLAYER_ENTERING_WORLD", true, false)
W.Fire("BAG_UPDATE", 0)
W.Tick(3)

local O, button = env.Outfitter, bag.Items[1]
local function Add(name, icon)
	local outfit = O:NewEmptyOutfit(name)
	outfit:AddItem("HeadSlot", O:GetItemInfoFromLink(W.ItemLink(1002)))
	outfit:SetIcon(icon)
	O:AddOutfit(outfit)
	return outfit
end
local function Shown(index)
	local icon = button.OutfitterSetIcons and button.OutfitterSetIcons[index]
	return icon and icon:IsShown()
end

local first = Add("Bag icon A", 111)
local second = Add("Bag icon B", 222)
W.Tick(0.2)
Check(Shown(1) and Shown(2) and not Shown(3), "an item in two outfits has two icons")
if Shown(1) and Shown(2) then
	local one, two = button.OutfitterSetIcons[1], button.OutfitterSetIcons[2]
	local p1, relative1, _, x1, y1 = one:GetPoint()
	local p2, relative2, _, x2, y2 = two:GetPoint()
	Check(one:GetTexture() == 111 and two:GetTexture() == 222, "each icon uses its outfit's chosen texture in list order")
	Check(p1 == "BOTTOMLEFT" and p2 == p1 and relative1 == button and relative2 == button and x2 > x1 and y2 == y1,
		"icons begin at the bottom left and go right")
end
Check(not bag.Items[2].OutfitterSetIcons, "an unrelated item gets no icons")

W.PlayerTogglesCharacter()
O:ToggleOutfitterFrame()
O:ShowPanel(2)
W.Tick(0.2)
local look = env.OutfitterFrame.Look
look.OptionsSwitch[3]:Click()
local switch = look.BagIcons
Check(switch and switch:IsVisible() and switch:IsOn(), "the Quick access option is on by default")
Check(switch.label:GetText() == O.cLookBagIcons, "the switch identifies the bag icons")
switch:Click()
Check(O.Settings.Options.DisableBagIcons == true and not switch:IsOn(), "turning the switch off saves the setting")
Check(not Shown(1) and not Shown(2), "turning it off immediately hides icons in an open bag")
local fakeContainer = W.Fakes.C_Container
local getContainerItemLink, reads = fakeContainer.GetContainerItemLink, 0
fakeContainer.GetContainerItemLink = function(...) reads = reads + 1 return getContainerItemLink(...) end
bag:UpdateItems()
fakeContainer.GetContainerItemLink = getContainerItemLink
Check(reads == 0 and not Shown(1), "redrawing while disabled neither reads items nor restores icons")
bag:Hide()
switch:Click()
Check(not O.Settings.Options.DisableBagIcons and switch:IsOn(), "turning the switch back on saves the setting")
bag:Show()
Check(Shown(1) and Shown(2), "reopening the bag shows both icons again")
switch:Click()
switch:Click()
Check(Shown(1) and Shown(2), "reenabling also restores icons immediately in an open bag")

local third = Add("Bag icon C", 333)
local fourth = Add("Bag icon D", 444)
W.Tick(0.2)
if Shown(4) then
	local _, _, _, x1, y1 = button.OutfitterSetIcons[1]:GetPoint()
	local _, _, _, x4, y4 = button.OutfitterSetIcons[4]:GetPoint()
	Check(x4 == x1 and y4 > y1, "extra icons wrap instead of running off the button")
else
	Check(false, "all four outfit icons are shown")
end

second:SetIcon(555)
O:DispatchOutfitEvent("EDIT_OUTFIT", second:GetName(), second)
W.Tick(0.2)
Check(button.OutfitterSetIcons[2]:GetTexture() == 555, "changing a set icon refreshes an open bag")

local firstItem = first:GetItem("HeadSlot")
local originalSubCode = firstItem.SubCode
firstItem.SubCode = (originalSubCode or 0) + 1
O:DispatchOutfitEvent("EDIT_OUTFIT", first:GetName(), first)
bag:UpdateItems()
Check(button.OutfitterSetIcons[1]:GetTexture() == 555 and not Shown(4),
	"redraw distinguishes variants of the same item ID")
firstItem.SubCode = originalSubCode
O:DispatchOutfitEvent("EDIT_OUTFIT", first:GetName(), first)
W.Tick(0.2)
Check(Shown(4) and button.OutfitterSetIcons[1]:GetTexture() == 111, "editing the outfit back restores its icon")

-- Redraws come often, so outfits are only checked again when something changed
local usesItem, checks = O._OutfitMethods.OutfitUsesItem, 0
O._OutfitMethods.OutfitUsesItem = function(...) checks = checks + 1 return usesItem(...) end
bag:UpdateItems()
Check(checks == 0 and Shown(4), "a redraw with nothing changed checks no outfits and keeps the icons")
W.Fire("GET_ITEM_INFO_RECEIVED", 99999, true)
W.Tick(0.2)
Check(checks == 0 and Shown(4), "another addon's item data arriving checks no outfits")
O:DispatchOutfitEvent("EDIT_OUTFIT", first:GetName(), first)
W.Tick(0.2)
Check(checks > 0 and Shown(4), "editing an outfit checks the bag items again")
O._OutfitMethods.OutfitUsesItem = usesItem

-- An item the game hasn't sent yet gets its icons once its data arrives
local lostHat = O:GetItemInfoFromLink(W.ItemLink(1019))
local hatOutfit = O:NewEmptyOutfit("Bag icon hat")
hatOutfit:AddItem("HeadSlot", lostHat)
hatOutfit:SetIcon(999)
O:AddOutfit(hatOutfit)
W.Tick(0.2)
local itemInfo = W.Fakes.C_Item.GetItemInfo
W.Fakes.C_Item.GetItemInfo = function(item, ...)
	if W.ItemIDFromLink(item) == 1019 then return nil end
	return itemInfo(item, ...)
end
local hatButton = bag.Items[2]
W.bags[0][2] = { id = 1019, count = 1 }
W.Fire("BAG_UPDATE", 0)
W.Fire("BAG_UPDATE_DELAYED")
W.Tick(0.5)
local function HatShown()
	local icon = hatButton.OutfitterSetIcons and hatButton.OutfitterSetIcons[1]
	return icon and icon:IsShown() and icon:GetTexture() == 999
end
Check(not HatShown(), "an item without data has no icons yet")
W.Fakes.C_Item.GetItemInfo = itemInfo
W.Fire("GET_ITEM_INFO_RECEIVED", 1019, true)
W.Tick(0.2)
Check(HatShown(), "the icons appear when the item's data arrives")
O:DeleteOutfit(hatOutfit)
W.bags[0][2] = { id = 1016, count = 1 }
W.Fire("BAG_UPDATE", 0)
W.Tick(0.5)
Check(not HatShown(), "the bag slot's next item doesn't keep the hat's icon")

local category = O:FindOutfit(first)
local server = setmetatable({
	Name = "Server outfit", StoredInEM = true,
	TemporaryItems = { HeadSlot = O:GetItemInfoFromLink(W.ItemLink(1002)) },
	GetIcon = function() return 777 end,
}, O._OutfitMetaTableEM)
table.insert(O.Settings.Outfits[category], server)
O:DispatchOutfitEvent("EDIT_OUTFIT", server.Name, server)
W.Tick(0.2)
Check(Shown(5) and button.OutfitterSetIcons[5]:GetTexture() == 777,
	"server-stored equipment sets also get an icon")
table.remove(O.Settings.Outfits[category])

W.bags[0][1] = { id = 1016, count = 1 }
bag:UpdateItems()
Check(not Shown(1) and not Shown(2), "reusing a button for another item hides the old icons")
W.bags[0][1] = { id = 1002, count = 1 }
W.Fire("BAG_UPDATE", 0)
W.Fire("BAG_UPDATE_DELAYED")
W.Tick(0.5)
Check(Shown(1) and Shown(4), "bag updates restore icons for the new occupant")
W.bags[0][1] = { id = 1016, count = 1 }
W.Fire("BAG_UPDATE", 0)
W.Tick(0.5)
Check(not Shown(1), "Outfitter's inventory synchronization refreshes the bag after its cache changes")
W.bags[0][1] = { id = 1002, count = 1 }
W.Fire("BAG_UPDATE", 0)
W.Tick(0.5)
Check(Shown(1), "the icons return after inventory synchronization")

O:DeleteOutfit(first)
O:DeleteOutfit(second)
O:DeleteOutfit(third)
O:DeleteOutfit(fourth)
W.Tick(0.2)
Check(not Shown(1), "deleting all the outfits removes their icons")

for _, message in ipairs(W.errors) do
	Check(false, "Lua error: " .. message)
end

-- Older bag frames redraw through a global function and name their buttons.
_G.W = nil
W = dofile("tests/wow.lua")
W.projectId, W.expansionLevel = 18, 0
dofile("tests/fakes.lua")
env = W.env
W.equipped = {}
W.bags = { [0] = { [1] = { id = 1002, count = 1 } } }
rawset(env, "ContainerFrame_Update", function() end)
rawset(env, "NUM_TOTAL_BAG_FRAMES", 1)
bag = W.NewFrame("Frame", "ContainerFrame1", env.UIParent)
bag:SetID(0)
bag.size = 1
button = W.NewFrame("Button", "ContainerFrame1Item1", bag, nil, 1)
button:SetSize(36, 36)

W.LoadToc("OutfitterForever.toc")
W.Fire("ADDON_LOADED", W.addonName)
W.Fire("VARIABLES_LOADED")
W.loggedIn = true
W.Fire("PLAYER_LOGIN")
W.Fire("PLAYER_ENTERING_WORLD", true, false)
W.Fire("BAG_UPDATE", 0)
W.Tick(3)
O = env.Outfitter
Add("Legacy bag", 888)
W.Tick(0.2)
Check(Shown(1) and button.OutfitterSetIcons[1]:GetTexture() == 888, "legacy bag buttons show icons")
W.bags[0][1] = nil
env.ContainerFrame_Update(bag)
Check(not Shown(1), "a legacy bag redraw clears a reused button")
for _, message in ipairs(W.errors) do
	Check(false, "legacy Lua error: " .. message)
end
return failures
