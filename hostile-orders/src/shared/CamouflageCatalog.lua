local Arsenal = require(if script then script.Parent.Arsenal else "./Arsenal")
local Zombies = require(if script then script.Parent.ZombiesCatalog else "./ZombiesCatalog")

local CamouflageCatalog = { DefaultId = "default" }
local optionsByWeapon = {}
local lookupByWeapon = {}

local function option(id, name, requirement)
	return table.freeze({ id = id, name = name, requirement = requirement })
end

local default = option(CamouflageCatalog.DefaultId, "Standard finish", "Available from the start.")
local blackout = option("camouflage.blackout", "Blackout", "Earn Platinum in all nine original weapon categories.")
for _, weapon in Arsenal.Weapons do
	local id = weapon.id
	local options = {
		default,
		option("camouflage.bronze." .. id, "Bronze", "Earn 50 multiplayer eliminations with this weapon."),
		option("camouflage.silver." .. id, "Silver", "Earn 100 multiplayer eliminations and 25 completed-match role events."),
		option("camouflage.gold." .. id, "Gold", "Earn 250 multiplayer eliminations and 50 completed-match role events."),
		option("camouflage.platinum." .. weapon.category, "Platinum", "Earn Gold on all five original weapons in this category."),
		blackout,
	}
	for _, tier in Zombies.Mastery do
		local name = string.gsub(tier.id, "^%l", string.upper):gsub("_(%l)", function(initial)
			return " " .. string.upper(initial)
		end)
		table.insert(options, option(
			"camouflage.zombies." .. tier.id .. "." .. id,
			name,
			string.format("Earn %d Zombies eliminations with this weapon.", tier.kills)
		))
	end
	local lookup = {}
	for _, item in options do
		lookup[item.id] = item
	end
	optionsByWeapon[id] = table.freeze(options)
	lookupByWeapon[id] = table.freeze(lookup)
end

function CamouflageCatalog.options(weaponId)
	return if type(weaponId) == "string" then optionsByWeapon[weaponId] else nil
end

function CamouflageCatalog.get(weaponId, camouflageId)
	local lookup = type(weaponId) == "string" and lookupByWeapon[weaponId]
	return if lookup and type(camouflageId) == "string" then lookup[camouflageId] else nil
end

function CamouflageCatalog.canEquip(ownedCosmetics, weaponId, camouflageId)
	if not CamouflageCatalog.get(weaponId, camouflageId) then
		return false
	end
	return camouflageId == CamouflageCatalog.DefaultId
		or (type(ownedCosmetics) == "table" and ownedCosmetics[camouflageId] == true)
end

function CamouflageCatalog.equipped(profile, weaponId)
	if type(weaponId) ~= "string" or not profile or type(profile.equippedCosmetics) ~= "table" then
		return nil
	end
	local selected = profile.equippedCosmetics[weaponId]
	if selected ~= CamouflageCatalog.DefaultId and CamouflageCatalog.canEquip(profile.ownedCosmetics, weaponId, selected) then
		return selected
	end
	return nil
end

return table.freeze(CamouflageCatalog)
