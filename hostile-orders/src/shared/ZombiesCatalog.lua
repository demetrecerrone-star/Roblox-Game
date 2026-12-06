local function indexById(records)
	local result = {}
	for _, record in records do
		result[record.id] = record
	end
	return table.freeze(result)
end

local function freezeTree(value)
	for _, child in value do
		if type(child) == "table" and not table.isfrozen(child) then
			freezeTree(child)
		end
	end
	return table.freeze(value)
end

local enemies = freezeTree({
	{ id = "drifter", name = "Drifter", unlockRound = 1, health = 1, speed = 8, damage = 12 },
	{ id = "runner", name = "Runner", unlockRound = 4, health = 0.7, speed = 14, damage = 10 },
	{ id = "crawler", name = "Crawler", unlockRound = 6, health = 0.65, speed = 7, damage = 14 },
	{ id = "bulwark", name = "Bulwark", unlockRound = 8, health = 1.65, speed = 6, damage = 20 },
	{ id = "shrieker", name = "Shrieker", unlockRound = 10, health = 0.9, speed = 10, damage = 12 },
	{ id = "hazard", name = "Hazard", unlockRound = 12, health = 1.1, speed = 9, damage = 18 },
	{ id = "stalker", name = "Stalker", unlockRound = 15, health = 0.85, speed = 15, damage = 20 },
	{ id = "containment_brute", name = "Containment Brute", unlockRound = 10, health = 5, speed = 7, damage = 34 },
})

local maps = freezeTree({
	{
		id = "quarantine_zero",
		name = "Quarantine Zero",
		zones = { "Reception", "Treatment Wing", "Service Courtyard", "Administration", "Generator Room", "Containment Annex" },
		connections = { { 1, 2 }, { 1, 3 }, { 2, 3 }, { 2, 4 }, { 3, 5 }, { 4, 5 }, { 4, 6 }, { 5, 6 } },
		powerZone = 5,
		powerInteractions = { "Activate relay panel", "Start generator" },
		records = { "Intake Record", "Incident Report", "Containment Summary" },
		recordZones = { 2, 4, 6 },
		extractionZone = 3,
		objective = "Transmit the incident records",
		rewardId = "cosmetic.zombies.quarantine_zero.calling_card",
	},
	{
		id = "dead_freight",
		name = "Dead Freight",
		zones = { "Customs Office", "Cargo Yard", "Warehouse", "Maintenance Workshop", "Dock Shelter", "Control Building" },
		connections = { { 1, 2 }, { 1, 3 }, { 2, 4 }, { 2, 5 }, { 3, 4 }, { 3, 6 }, { 4, 5 }, { 5, 6 } },
		powerZone = 4,
		powerInteractions = { "Restore maintenance console", "Start terminal generator" },
		records = { "Inbound Manifest", "Transfer Manifest", "Departure Manifest" },
		recordZones = { 2, 3, 6 },
		extractionZone = 5,
		objective = "Secure the manifest and signal evacuation",
		rewardId = "cosmetic.zombies.dead_freight.emblem",
	},
	{
		id = "silent_ridge",
		name = "Silent Ridge",
		zones = { "Security Lodge", "Exterior Compound", "Barracks", "Radar Building", "Underground Operations", "Utility Wing" },
		connections = { { 1, 2 }, { 1, 3 }, { 2, 3 }, { 2, 4 }, { 3, 5 }, { 4, 5 }, { 4, 6 }, { 5, 6 } },
		powerZone = 6,
		powerInteractions = { "Enable utility switch", "Enable relay breaker" },
		records = { "Relay Log", "Shift Log", "Emergency Broadcast Log" },
		recordZones = { 3, 4, 5 },
		extractionZone = 2,
		objective = "Defend the relay during transmission",
		rewardId = "cosmetic.zombies.silent_ridge.outfit_accent",
	},
})

local upgrades = freezeTree({
	{ id = "trauma_kit", name = "Trauma Kit", price = 2500, extraHealth = 50 },
	{ id = "rapid_recovery", name = "Rapid Recovery", price = 2000, regenerationDelay = 4 },
	{ id = "quick_handling", name = "Quick Handling", price = 2500, reloadMultiplier = 0.8, swapMultiplier = 0.8 },
	{ id = "endurance", name = "Endurance", price = 2000, sprintBonus = 2, slideBonus = 0.12 },
	{ id = "team_medic", name = "Team Medic", price = 1500, reviveSeconds = 3 },
	{ id = "supply_harness", name = "Supply Harness", price = 3000, extraEquipment = 1, reserveMultiplier = 1.25 },
})

return freezeTree({
	Enemies = enemies,
	EnemyById = indexById(enemies),
	Maps = maps,
	MapById = indexById(maps),
	Upgrades = upgrades,
	UpgradeById = indexById(upgrades),
	Refits = {
		{ price = 5000, damageMultiplier = 2, ammoPrice = 400 },
		{ price = 10000, damageMultiplier = 4, ammoPrice = 550 },
		{ price = 20000, damageMultiplier = 8, ammoPrice = 750 },
	},
	Pickups = {
		{ id = "ammo_supply", name = "Ammo Supply", weight = 35 },
		{ id = "credit_bonus", name = "Credit Bonus", weight = 25 },
		{ id = "repair_kit", name = "Repair Kit", weight = 15 },
		{ id = "emergency_aid", name = "Emergency Aid", weight = 15 },
		{ id = "supply_charge", name = "Supply Charge", weight = 10 },
	},
	CacheRarities = {
		{ id = "common", weight = 60 },
		{ id = "uncommon", weight = 30 },
		{ id = "rare", weight = 10 },
	},
	Mastery = {
		{ id = "ash", name = "Ash", kills = 100 },
		{ id = "hazard", name = "Hazard", kills = 250 },
		{ id = "containment", name = "Containment", kills = 500 },
		{ id = "aftermath", name = "Aftermath", kills = 1000 },
		{ id = "last_stand", name = "Last Stand", kills = 2000 },
	},
	PlayerHealth = 150,
	StarterCredits = 500,
	StarterFirearm = "weapon.pistol.01",
	BaselineMelee = "weapon.melee.01",
	StarterLethal = "equipment.frag",
	StarterTactical = "equipment.flashbang",
	PreparationSeconds = 12,
	ExtractionSeconds = 60,
	VoteSeconds = 15,
	BleedoutSeconds = 30,
	ReviveSeconds = 4,
	ReviveProtectionSeconds = 1,
	ReconnectSeconds = 90,
	LateJoinCutoffRound = 5,
	RegenerationDelay = 6,
	DropChance = 0.08,
	DropCooldown = 20,
	MaxSurvivalUpgrades = 4,
	CachePrice = 950,
	EquipmentRefillPrice = 300,
	DoorPrices = { 750, 1250, 1750 },
	Reward = { basic = 100, special = 150, boss = 300, assist = 40, round = 100, repair = 10, repairCap = 60 },
	ZombiesXP = { round = 100, extraction = 500, firstQuest = 1000 },
	WeaponXP = { basic = 10, special = 25, boss = 50, roundCap = 500 },
})
