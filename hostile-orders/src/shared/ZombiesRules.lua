local Catalog = require(if script then script.Parent.ZombiesCatalog else "./ZombiesCatalog")

local Rules = {}

local compositions = {
	{ lastRound = 3, weights = { 100, 0, 0, 0, 0, 0, 0 } },
	{ lastRound = 5, weights = { 80, 20, 0, 0, 0, 0, 0 } },
	{ lastRound = 7, weights = { 65, 25, 10, 0, 0, 0, 0 } },
	{ lastRound = 9, weights = { 55, 25, 10, 10, 0, 0, 0 } },
	{ lastRound = 11, weights = { 45, 25, 10, 10, 10, 0, 0 } },
	{ lastRound = 14, weights = { 40, 20, 10, 10, 10, 10, 0 } },
	{ lastRound = math.huge, weights = { 35, 20, 10, 10, 10, 10, 5 } },
}

local function roundComposition(round, special)
	for _, row in compositions do
		if round <= row.lastRound then
			local weights = table.clone(row.weights)
			if special then
				local shift = math.min(20, weights[1])
				local specialists = {}
				for index = 2, #weights do
					if Catalog.Enemies[index].unlockRound <= round then
						table.insert(specialists, index)
					end
				end
				weights[1] -= shift
				for point = 1, shift do
					local index = specialists[(point - 1) % #specialists + 1]
					weights[index] += 1
				end
			end
			return weights
		end
	end
end

function Rules.roundPlan(round, players)
	if type(round) ~= "number" or round < 1 or round % 1 ~= 0 or type(players) ~= "number"
		or players < 1 or players > 4 or players % 1 ~= 0 then
		return nil
	end

	local boss = round % 10 == 0
	local special = not boss and round % 5 == 0
	local regularTotal = math.ceil((6 + 3 * round) * (1 + 0.55 * (players - 1)))
	local adds = if boss then math.floor(regularTotal / 2) else regularTotal
	local weights = roundComposition(round, special)
	local counts = {}
	local remainders = {}
	local assigned = 0
	for index, weight in weights do
		local exact = adds * weight / 100
		counts[index] = math.floor(exact)
		assigned += counts[index]
		table.insert(remainders, { index = index, fraction = exact - counts[index] })
	end
	table.sort(remainders, function(a, b)
		if a.fraction == b.fraction then
			return a.index < b.index
		end
		return a.fraction > b.fraction
	end)
	for index = 1, adds - assigned do
		counts[remainders[index].index] += 1
	end
	counts[8] = if boss then 1 else 0

	return {
		round = round,
		kind = if boss then "Boss" elseif special then "Special" else "Standard",
		playerCount = players,
		regularTotal = regularTotal,
		total = adds + counts[8],
		concurrency = math.min(32, 12 + 5 * players),
		baseHealth = math.floor(100 * 1.10 ^ math.min(round - 1, 39) + 0.5),
		extractionEligible = round >= 10 and round % 5 == 0,
		counts = counts,
	}
end

function Rules.infectedStats(plan, enemy)
	local tier = math.min(5, math.floor((plan.round - 1) / 5))
	return {
		health = math.max(1, math.floor(plan.baseHealth * enemy.health + 0.5)),
		speed = enemy.speed + tier * 0.5,
		damage = enemy.damage + tier * 2,
	}
end

local function weightedChoice(entries, roll)
	if type(roll) ~= "number" or not (roll >= 0 and roll < 1) then
		return nil
	end
	local total = 0
	for _, entry in entries do
		total += entry.weight
	end
	local target = roll * total
	for _, entry in entries do
		target -= entry.weight
		if target < 0 then
			return entry
		end
	end
	return nil
end

function Rules.pickup(eligibilityRoll, typeRoll)
	if type(eligibilityRoll) ~= "number" or not (eligibilityRoll >= 0 and eligibilityRoll < Catalog.DropChance) then
		return nil
	end
	local chosen = weightedChoice(Catalog.Pickups, typeRoll)
	return if chosen then chosen.id else nil
end

function Rules.cacheTiers(weapons, excluded)
	local candidates = { {}, {}, {} }
	for _, weapon in weapons do
		local index = tonumber(string.match(weapon.id, "%.(%d%d)$"))
		if weapon.category ~= "melee" and index and index >= 1 and index <= 5 and not excluded[weapon.id] then
			local rarity = if index <= 2 then 1 elseif index <= 4 then 2 else 3
			table.insert(candidates[rarity], weapon.id)
		end
	end

	local tiers = {}
	local totalWeight = 0
	for index, rarity in Catalog.CacheRarities do
		if #candidates[index] > 0 then
			totalWeight += rarity.weight
			table.insert(tiers, { id = rarity.id, weight = rarity.weight, weaponIds = candidates[index] })
		end
	end
	for _, tier in tiers do
		tier.probability = tier.weight / totalWeight
	end
	return tiers
end

function Rules.cacheWeapon(tiers, rarityRoll, weaponRoll)
	if type(weaponRoll) ~= "number" or not (weaponRoll >= 0 and weaponRoll < 1) then
		return nil
	end
	local tier = weightedChoice(tiers, rarityRoll)
	if not tier then
		return nil
	end
	local index = math.min(#tier.weaponIds, math.floor(weaponRoll * #tier.weaponIds) + 1)
	return tier.weaponIds[index]
end

function Rules.zombiesMastery(kills)
	for index = #Catalog.Mastery, 1, -1 do
		if kills >= Catalog.Mastery[index].kills then
			return Catalog.Mastery[index].id
		end
	end
	return nil
end

return table.freeze(Rules)
