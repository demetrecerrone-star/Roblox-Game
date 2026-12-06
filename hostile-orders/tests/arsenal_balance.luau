local Arsenal = require("../src/shared/Arsenal")
local Config = require("../src/shared/Config")
local Progression = require("../src/shared/Progression")
local approved = require("./fixtures/arsenal_approved")
local ratingNames = { "damage", "fireRate", "accuracy", "range", "control", "mobility", "handling", "reload" }
local buildsTested, impactSamples, policiesTested = 0, 0, 0

local function near(actual, expected, message)
	assert(math.abs(actual - expected) < 0.000001, message)
end

assert(Config.StandardHealth == 100 and Config.HardcoreHealth == 30, "unexpected playlist health")
assert(Config.RegenDelay == 5 and Config.RegenPerSecond == 20, "unexpected Standard recovery")
assert(#Arsenal.Weapons == 45 and #Arsenal.Attachments == 40 and #Arsenal.AttachmentCategories == 8)

local expectedVariants = {}
for index, category in ipairs(approved.attachments) do
	assert(Arsenal.AttachmentCategories[index] == category[1], "attachment category order")
	for variant = 1, 5 do
		local id = string.format("attachment.%s.%02d", category[1], variant)
		local item = assert(Arsenal.getAttachment(id), id)
		local increase, decrease = string.match(category[variant + 1], "(%w+)/(%w+)")
		assert(item.improvement == increase and item.tradeOff == decrease, id .. " effect order")
		assert(item.improvementPoints == (variant == 5 and 3 or 5), id .. " improvement")
		assert(item.tradeOffPoints == (variant == 5 and 2 or 3), id .. " trade-off")
		assert((item.capacityBonus > 0) == (increase == "capacity"), id .. " capacity modifier")
		expectedVariants[id] = { increase, decrease, variant == 5 and 3 or 5, variant == 5 and 2 or 3 }
	end
end

local detachedMagazines = {
	["weapon.shotgun.01"] = true,
	["weapon.shotgun.03"] = true,
	["weapon.shotgun.05"] = true,
	["weapon.pistol.03"] = true,
}

local function expectedCompatibility(weapon, item)
	if weapon.category == "melee" then
		return false
	end
	if weapon.category == "launcher" then
		return item.category == "optics" and item.variant <= 3
	end
	if weapon.category == "pistol" and (item.category == "underbarrels" or item.category == "stocks") then
		return false
	end
	return not (detachedMagazines[weapon.id] and item.category == "magazines")
end

local function testShot(weapon, distance, expectedBodyDamage)
	-- Synthetic full-contact shots isolate the shared server's damage math.
	-- In an actual match launchers enter the runtime's separate blast path.
	local bodyDamage = Arsenal.damagePerHit(weapon, distance, false) * weapon.pellets
	local headDamage = Arsenal.damagePerHit(weapon, distance, true) * weapon.pellets
	near(bodyDamage, expectedBodyDamage, weapon.id .. " body damage")
	near(headDamage, bodyDamage * (weapon.category == "melee" and 1 or 1.25), weapon.id .. " head damage")
	if weapon.category == "shotgun" then
		near(Arsenal.damagePerHit(weapon, distance, false), bodyDamage / 6, weapon.id .. " one-hit share")
	end
	for _, damage in ipairs({ bodyDamage, headDamage }) do
		local previous
		for _, health in ipairs({ Config.StandardHealth, Config.HardcoreHealth }) do
			local hits = math.ceil(health / damage - 0.00000001)
			assert(hits >= 1 and hits <= 30, weapon.id .. " non-viable synthetic damage")
			assert((hits - 1) * damage < health and hits * damage >= health - 0.000001, weapon.id .. " threshold")
			if previous then
				assert(hits <= previous, weapon.id .. " reversed playlist health result")
			end
			previous = hits
			impactSamples += 1
		end
	end
end

local function assessBuild(weapon, ids)
	local stats = Arsenal.getWeaponStats(weapon.id, ids)
	local expectedRatings = table.clone(weapon.ratings)
	local capacity = weapon.capacity
	for _, id in ipairs(ids) do
		local rule = assert(expectedVariants[id], id)
		local bonus = Arsenal.getAttachment(id).capacityBonus
		if rule[1] == "capacity" then
			capacity += math.ceil(weapon.capacity * bonus)
		else
			expectedRatings[rule[1]] += rule[3]
		end
		expectedRatings[rule[2]] -= rule[4]
	end
	for k, expected in pairs(expectedRatings) do
		if type(expected) == "number" then
			expected = math.clamp(expected, 0, 100)
		end
		assert(stats.ratings[k] == expected, weapon.id .. " unexpected " .. k)
	end
	assert(stats.damage == weapon.damage and stats.minDamage == weapon.minDamage, weapon.id .. " attachment damage drift")
	assert(stats.fireInterval == weapon.fireInterval and stats.fireMode == weapon.fireMode, weapon.id .. " attachment cadence drift")
	assert(stats.fireInterval > 0 and stats.range > 0 and stats.minDamage > 0 and stats.damage >= stats.minDamage)
	assert(stats.pellets == (weapon.category == "shotgun" and 6 or 1))
	assert(stats.capacity == capacity and stats.reloadDuration >= 0 and stats.reserve >= 0, weapon.id .. " ammo constraints")
	if weapon.capacity > 0 then
		near(stats.reserve / stats.capacity, weapon.reserve / weapon.capacity, weapon.id .. " reserve ratio")
	end
	near(stats.effectiveRange, stats.range * 0.26, weapon.id .. " full-damage boundary")
	local midpoint = (stats.range + stats.effectiveRange) * 0.5
	testShot(stats, 0, stats.damage)
	testShot(stats, stats.effectiveRange, stats.damage)
	testShot(stats, midpoint, (stats.damage + stats.minDamage) * 0.5)
	testShot(stats, stats.range, stats.minDamage)
	buildsTested += 1
end

local perkProfile = assert(Progression.reconcile({ schemaVersion = 1, playerRank = 100 }))
local baseClass = Arsenal.getPreset("class.assault")
local defaultProfile = assert(Progression.reconcile(nil))
assert(Progression.validateLoadout(defaultProfile, baseClass, "mode.tdm.standard"))
local function validInModes(weapon, ids, expected)
	local class = table.clone(baseClass)
	if Arsenal.isPrimary(weapon) then
		class.primaryId = weapon.id
	else
		class.secondaryId = weapon.id
	end
	class.attachments = { [weapon.id] = ids }
	for _, mode in ipairs({ "mode.tdm.standard", "mode.tdm.hardcore" }) do
		local validated = Progression.validateLoadout(perkProfile, class, mode)
		assert((validated ~= nil) == expected, weapon.id .. " unexpected build eligibility in " .. mode)
		if validated then
			assert(#validated.attachments[weapon.id] == #ids, weapon.id .. " altered validated build")
		end
		policiesTested += 1
	end
end

for index, source in ipairs(approved.weapons) do
	local weapon = Arsenal.Weapons[index]
	assert(weapon.id == source[1] and weapon.displayName == source[2], "approved roster order/name")
	assert(weapon.unlockRank == source[3] and weapon.capacity == source[4] and weapon.reloadDuration == source[5], weapon.id .. " rank/ammo/reload")
	assert(weapon.description == source[7] and weapon.presentation == source[8], weapon.id .. " design role/presentation brief")
	for ratingIndex, expected in ipairs(source[6]) do
		assert(weapon.ratingVector[ratingIndex] == expected and weapon.ratings[ratingNames[ratingIndex]] == expected, weapon.id .. " approved rating")
	end
	assert(weapon.balanceVersion == 1, weapon.id .. " balance baseline changed; review role expectations")

	perkProfile.weaponProgressById[weapon.id] = { level = 30, xp = 0 }
	validInModes(weapon, {}, true)
	assessBuild(weapon, {})
	local categories = {}
	local compatible = {}
	for _, item in ipairs(Arsenal.Attachments) do
		if expectedCompatibility(weapon, item) then
			compatible[#compatible + 1] = item.id
			local options = categories[item.category] or {}
			categories[item.category] = options
			options[#options + 1] = item.id
		else
			assert(Arsenal.getAttachmentUnlockRank(weapon.id, item.id) == nil, weapon.id .. " incompatible unlock")
		end
	end
	assert(#weapon.compatibleAttachmentIds == #compatible, weapon.id .. " compatibility size")
	for order, id in ipairs(compatible) do
		assert(id == weapon.compatibleAttachmentIds[order], weapon.id .. " attachment order")
		local unlock = 2 + math.floor(28 * (order - 1) / math.max(1, #compatible - 1))
		assert(Arsenal.getAttachmentUnlockRank(weapon.id, id) == unlock, weapon.id .. " unlock rank")
		validInModes(weapon, { id }, true)
		assessBuild(weapon, { id })
	end

	local chosen = {}
	for _, category in ipairs(Arsenal.AttachmentCategories) do
		local options = categories[category]
		if options then
			chosen[#chosen + 1] = options[index % #options + 1]
			if #chosen >= 2 and #chosen <= Arsenal.MaximumAttachments then
				validInModes(weapon, chosen, true)
				assessBuild(weapon, chosen)
			elseif #chosen == Arsenal.MaximumAttachments + 1 then
				validInModes(weapon, chosen, false)
				local truncated = table.clone(chosen)
				table.remove(truncated)
				local actual = Arsenal.getWeaponStats(weapon.id, chosen)
				local allowed = Arsenal.getWeaponStats(weapon.id, truncated)
				assert(actual.capacity == allowed.capacity and actual.range == allowed.range, "sixth attachment applied")
				for name, value in pairs(actual.ratings) do
					assert(value == allowed.ratings[name], "sixth attachment affected rating")
				end
				break
			end
		end
	end
	if #compatible > 1 then
		validInModes(weapon, { compatible[1], compatible[2] }, false)
	end
end

local function weapon(category, index)
	return assert(Arsenal.getWeapon(string.format("weapon.%s.%02d", category, index)))
end

for _, category in ipairs(Arsenal.WeaponCategories) do
	for item = 2, 5 do
		local later = weapon(category, item)
		for previous = 1, item - 1 do
			local before = weapon(category, previous)
			local better, worse = false, false
			for _, stat in ipairs(ratingNames) do
				local old, new = before.ratings[stat], later.ratings[stat]
				if type(old) == "number" and type(new) == "number" then
					worse = worse or new < old
					better = better or new > old
				end
			end
			assert(not better or worse, later.id .. " strictly dominates an earlier rating vector")
		end
	end
end

assert(weapon("ar", 2).fireInterval < weapon("ar", 1).fireInterval and weapon("ar", 2).damage < weapon("ar", 1).damage)
assert(weapon("ar", 4).fireMode == "burst" and weapon("ar", 4).burstSize == 3)
assert(weapon("smg", 2).fireInterval < weapon("smg", 1).fireInterval and weapon("smg", 5).capacity > weapon("smg", 1).capacity)
assert(weapon("shotgun", 3).damage > weapon("shotgun", 1).damage and weapon("shotgun", 3).capacity < weapon("shotgun", 1).capacity)
assert(weapon("shotgun", 4).automatic and weapon("shotgun", 5).range > weapon("shotgun", 1).range)
assert(weapon("lmg", 5).capacity > weapon("lmg", 1).capacity and weapon("lmg", 4).reloadDuration < weapon("lmg", 1).reloadDuration)
assert(weapon("marksman", 5).range > weapon("marksman", 1).range and weapon("marksman", 2).fireInterval < weapon("marksman", 1).fireInterval)
assert(weapon("sniper", 3).damage > weapon("sniper", 1).damage and weapon("sniper", 4).capacity > weapon("sniper", 1).capacity)
assert(weapon("pistol", 4).automatic and weapon("pistol", 4).damage < weapon("pistol", 1).damage)
assert(weapon("launcher", 3).damage > weapon("launcher", 1).damage and weapon("launcher", 4).range > weapon("launcher", 1).range)
assert(weapon("melee", 5).damage == weapon("melee", 1).damage and weapon("melee", 5).fireInterval == weapon("melee", 1).fireInterval)

print(string.format("Verified balance version 1 for 45 approved weapons, 40 variants, %d builds, %d mode eligibility checks and %d synthetic impact samples",
	buildsTested, policiesTested, impactSamples))
