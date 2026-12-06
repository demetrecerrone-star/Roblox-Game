local Arsenal = require("../src/shared/Arsenal")
local Camouflage = require("../src/shared/CamouflageCatalog")
local Zombies = require("../src/shared/ZombiesCatalog")

local ids = {}
for _, weapon in Arsenal.Weapons do
	local options = Camouflage.options(weapon.id)
	assert(#options == 6 + #Zombies.Mastery)
	assert(options[1].id == Camouflage.DefaultId)
	assert(Camouflage.canEquip({}, weapon.id, Camouflage.DefaultId))
	for _, item in options do
		assert(Camouflage.get(weapon.id, item.id) == item)
		if item.id ~= Camouflage.DefaultId then
			assert(not Camouflage.canEquip({}, weapon.id, item.id))
			assert(Camouflage.canEquip({ [item.id] = true }, weapon.id, item.id))
			ids[item.id] = true
		end
	end
end
assert(ids["camouflage.blackout"])
assert(not Camouflage.canEquip({}, "weapon.fake", Camouflage.DefaultId))
assert(not Camouflage.canEquip({}, {}, Camouflage.DefaultId))
assert(not Camouflage.canEquip({}, "weapon.ar.01", {}))

local bronze = "camouflage.bronze.weapon.ar.01"
local platinum = "camouflage.platinum.ar"
local ash = "camouflage.zombies.ash.weapon.pistol.01"
local owned = { [bronze] = true, [platinum] = true, [ash] = true }
assert(Camouflage.canEquip(owned, "weapon.ar.01", bronze))
assert(not Camouflage.canEquip(owned, "weapon.ar.02", bronze))
assert(Camouflage.canEquip(owned, "weapon.ar.02", platinum))
assert(not Camouflage.canEquip(owned, "weapon.smg.01", platinum))
assert(not Camouflage.canEquip(owned, "weapon.ar.01", ash))
assert(Camouflage.canEquip(owned, "weapon.pistol.01", ash))

local profile = { ownedCosmetics = owned, equippedCosmetics = { ["weapon.ar.01"] = bronze, ["weapon.smg.01"] = platinum } }
assert(Camouflage.equipped(profile, "weapon.ar.01") == bronze)
assert(Camouflage.equipped(profile, "weapon.smg.01") == nil)
assert(Camouflage.equipped(profile, "weapon.ar.02") == nil)
assert(Camouflage.equipped({ equippedCosmetics = "corrupt" }, "weapon.ar.01") == nil)
print("Camouflage eligibility, default fallbacks, and all 45 weapon catalogs passed.")
