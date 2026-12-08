local failures = 0
local function Check(condition, message)
	if not condition then
		failures = failures + 1
		print("FAIL [riding] " .. message)
	end
end

_G.W = nil
local W = dofile("tests/wow.lua")
W.expansionLevel, W.projectId = 0, 18
dofile("tests/fakes.lua")
local env = W.env
W.itemDB[1020] = { "Carrot", "INVTYPE_TRINKET", "Armor", "Miscellaneous", 4, 0, 2, 40 }
W.equipped = { [8] = 1005, [13] = 1014 }
W.bags = { [0] = { [1] = { id = 1006, count = 1 }, [2] = { id = 1020, count = 1 } } }

W.LoadToc("OutfitterForever.toc")
W.Fire("ADDON_LOADED", W.addonName)
W.Fire("VARIABLES_LOADED")
W.loggedIn = true
W.Fire("PLAYER_LOGIN")
W.Fire("PLAYER_ENTERING_WORLD", true, false)
W.Fire("BAG_UPDATE", 0)
W.Fire("UNIT_INVENTORY_CHANGED", "player")
W.Tick(5)
local O = env.Outfitter

local travel = O:NewEmptyOutfit("travel")
travel:AddItem("FeetSlot", O:GetItemInfoFromLink(W.ItemLink(1006)))
travel:AddItem("Trinket0Slot", O:GetItemInfoFromLink(W.ItemLink(1020)))
O:AddOutfit(travel)
O:SetScriptID(travel, "Riding")
O:SetScriptEnabled(travel, true)

local function Mount()
	W.mounted = true
	W.Fire("UNIT_AURA", "player")
	W.Tick(3)
end
local function CheckTravel(message)
	Check(O:WearingOutfit(travel) and W.equipped[8] == 1006 and W.equipped[13] == 1020, message)
end
local function CheckNormal(message)
	Check(not O:WearingOutfit(travel) and W.equipped[8] == 1005 and W.equipped[13] == 1014, message)
end

Mount()
CheckTravel("mounting equips the riding boots and trinket")
W.Fire("ZONE_CHANGED_NEW_AREA")
W.Tick(3)
CheckTravel("changing zones while mounted keeps the travel outfit")

-- A loading screen can leave the outfit on even though its dismount state was already cleared.
W.mounted = false
O.SpecialState.Riding = false
W.Fire("PLAYER_ENTERING_WORLD", false, false)
W.Tick(5)
CheckNormal("a loading screen while unmounted restores both previous items")

Mount()
CheckTravel("mounting again restores the travel outfit")
W.mounted = false
O.SpecialState.Riding = false
W.Fire("ZONE_CHANGED_NEW_AREA")
W.Tick(3)
CheckNormal("a zone change also corrects a missed dismount")

Mount()
W.instance = "party"
W.Fire("PLAYER_ENTERING_WORLD", false, false)
W.Tick(5)
CheckNormal("entering a dungeon while mounted removes both travel items")
W.Fire("ZONE_CHANGED_NEW_AREA")
W.Tick(3)
CheckNormal("subsequent dungeon zone changes keep travel items off")

W.instance = nil
W.mounted = false
W.Fire("UNIT_AURA", "player")
W.Tick(3)
Mount()
W.instance = "raid"
W.Fire("ZONE_CHANGED_NEW_AREA")
W.Tick(3)
CheckNormal("entering a raid while mounted removes both travel items")

W.instance = nil
W.mounted = false
W.Fire("UNIT_AURA", "player")
W.Tick(3)
Mount()
W.combat = true
W.Fire("PLAYER_REGEN_DISABLED")
W.instance = "party"
W.Fire("PLAYER_ENTERING_WORLD", false, false)
W.Tick(3)
Check(W.equipped[8] == 1006 and W.equipped[13] == 1020,
	"riding items stay equipped during combat")
W.combat = false
W.Fire("PLAYER_REGEN_ENABLED")
W.Tick(1.6)
CheckNormal("entering a dungeon in combat removes travel items after combat")

W.instance = nil
W.mounted = false
W.Fire("UNIT_AURA", "player")
W.Tick(3)
Mount()
travel.CombatDisabled = true
W.combat = true
W.Fire("PLAYER_REGEN_DISABLED")
W.instance = "party"
W.Fire("PLAYER_ENTERING_WORLD", false, false)
W.Tick(3)
CheckTravel("an outfit disabled in combat waits until combat ends")
W.combat = false
W.Fire("PLAYER_REGEN_ENABLED")
W.Tick(1.6)
CheckNormal("combat end rechecks a riding script that was disabled in combat")
travel.CombatDisabled = nil

W.instance = nil
W.mounted = false
W.Fire("UNIT_AURA", "player")
W.Tick(3)
travel.ScriptSettings.UnequipDelay = 30
Mount()
W.combat = true
W.Fire("PLAYER_REGEN_DISABLED")
W.mounted = false
W.Fire("UNIT_AURA", "player")
O:UpdateMountedState()
W.instance = "party"
W.Fire("ZONE_CHANGED_NEW_AREA")
W.Tick(3)
W.combat = false
W.Fire("PLAYER_REGEN_ENABLED")
W.Tick(1.6)
CheckNormal("a dismount delay does not keep riding items on after combat in a dungeon")
travel.ScriptSettings.UnequipDelay = 0

W.instance = nil
W.mounted = false
W.Fire("UNIT_AURA", "player")
W.Tick(3)
travel.ScriptSettings.StayEquippedWhileFalling = true
W.Fakes.IsFalling = function() return W.falling or false end
Mount()
W.falling = true
W.mounted = false
W.Fire("UNIT_AURA", "player")
W.Tick(2)
CheckTravel("the falling option keeps the travel outfit on while falling")
W.instance = "party"
W.Fire("ZONE_CHANGED_NEW_AREA")
W.Tick(3)
CheckNormal("entering a dungeon removes the travel outfit even while falling")

W.instance = nil
W.falling = false
W.Fire("ZONE_CHANGED_NEW_AREA")
W.Tick(3)
Mount()
W.falling = true
W.mounted = false
W.Fire("UNIT_AURA", "player")
W.Tick(0.2)
Mount()
W.falling = false
W.Tick(3)
CheckTravel("remounting cancels a pending falling-related unequip")

W.mounted = false
W.Fire("UNIT_AURA", "player")
W.Tick(3)
travel.ScriptSettings.StayEquippedWhileFalling = false
travel.ScriptSettings.DisableInstance = false
W.instance = "party"
Mount()
CheckTravel("turning off the dungeon restriction still allows the riding outfit")
W.mounted = false
W.Fire("UNIT_AURA", "player")
W.Tick(3)
CheckNormal("dismounting still removes the outfit when the dungeon restriction is off")

W.instance = nil
W.Fire("ZONE_CHANGED_NEW_AREA")
W.Tick(3)
travel.ScriptSettings.DisableInstance = true
travel.ScriptSettings.UnequipDelay = 30
Mount()
W.mounted = false
O:UpdateMountedState()
O:SetUpdateDelay(W.time, 60)
local otherDelay = O.LastEquipmentUpdateTime
W.instance = "party"
W.Fire("ZONE_CHANGED_NEW_AREA")
Check(O.LastEquipmentUpdateTime == otherDelay, "entering a dungeon preserves a later delay from another outfit")

for _, message in ipairs(W.errors) do Check(false, "Lua error: " .. message:sub(1, 300)) end
return failures
