local Arsenal = {}
local fullDamageFraction = 0.26
local headshotMultiplier = 1.25

local ratingNames = { "damage", "fireRate", "accuracy", "range", "control", "mobility", "handling", "reload" }
local weaponRows = {
	-- Rookwell Industrial
	{ id = "weapon.ar.01", displayName = "RDX-4 Sentinel", category = "ar", unlockRank = 1, capacity = 30, reloadDuration = 2.3,
		ratingVector = { 60, 70, 75, 65, 72, 65, 68, 70 }, description = "Balanced starter; matte black angular frame.", presentation = "crisp report; conventional reload" },
	{ id = "weapon.ar.02", displayName = "Kestrel AR-9", category = "ar", unlockRank = 12, capacity = 30, reloadDuration = 2.0,
		ratingVector = { 45, 92, 60, 52, 55, 80, 82, 76 }, description = "Fast firing; compact graphite silhouette.", presentation = "light rapid report; brisk reload" },
	{ id = "weapon.ar.03", displayName = "Vanguard VX-7", category = "ar", unlockRank = 28, capacity = 25, reloadDuration = 2.8,
		ratingVector = { 85, 48, 65, 78, 48, 45, 50, 52 }, description = "Heavy hitting; bulky bronze-accented frame.", presentation = "deep report; deliberate reload" },
	{ id = "weapon.ar.04", displayName = "Manticore B3", category = "ar", unlockRank = 46, capacity = 30, reloadDuration = 2.5,
		ratingVector = { 70, 65, 88, 76, 80, 55, 60, 65 }, description = "Three-round burst; tan squared frame.", presentation = "distinct burst cadence; steady reload" },
	{ id = "weapon.ar.05", displayName = "Aegis CR-12", category = "ar", unlockRank = 72, capacity = 30, reloadDuration = 2.6,
		ratingVector = { 65, 58, 94, 85, 88, 48, 55, 60 }, description = "Precision automatic; elongated charcoal silhouette.", presentation = "clean report; measured reload" },
	-- Kestrel Fabrication
	{ id = "weapon.smg.01", displayName = "Viper SM-5", category = "smg", unlockRank = 1, capacity = 30, reloadDuration = 1.9,
		ratingVector = { 45, 80, 65, 40, 70, 88, 85, 82 }, description = "Balanced; compact black frame.", presentation = "snappy; quick reload" },
	{ id = "weapon.smg.02", displayName = "Wraith K9", category = "smg", unlockRank = 16, capacity = 32, reloadDuration = 2.0,
		ratingVector = { 35, 98, 52, 32, 45, 90, 90, 80 }, description = "Rapid fire; narrow slate frame.", presentation = "rapid chatter; quick reload" },
	{ id = "weapon.smg.03", displayName = "Raptor C45", category = "smg", unlockRank = 34, capacity = 25, reloadDuration = 2.3,
		ratingVector = { 65, 60, 62, 45, 52, 78, 76, 70 }, description = "Heavy hitting; broad dark receiver.", presentation = "low punch; deliberate reload" },
	{ id = "weapon.smg.04", displayName = "Spectre MP-8", category = "smg", unlockRank = 58, capacity = 25, reloadDuration = 1.7,
		ratingVector = { 40, 85, 68, 38, 65, 98, 96, 90 }, description = "Mobile; light gray compact frame.", presentation = "light snap; agile reload" },
	{ id = "weapon.smg.05", displayName = "Jackal X90", category = "smg", unlockRank = 84, capacity = 50, reloadDuration = 2.9,
		ratingVector = { 43, 78, 65, 43, 68, 72, 70, 55 }, description = "Sustained fire; wide charcoal silhouette.", presentation = "rolling chatter; extended reload" },
	-- Bastion Works
	{ id = "weapon.shotgun.01", displayName = "Bastion SG-12", category = "shotgun", unlockRank = 1, capacity = 6, reloadDuration = 3.5,
		ratingVector = { 88, 30, 55, 25, 55, 65, 65, 55 }, description = "Pump action; black and walnut accents.", presentation = "heavy boom; pump cycle" },
	{ id = "weapon.shotgun.02", displayName = "Bulldog S8", category = "shotgun", unlockRank = 20, capacity = 8, reloadDuration = 3.1,
		ratingVector = { 72, 58, 48, 23, 48, 63, 65, 62 }, description = "Semi-auto; squat graphite frame.", presentation = "sharp boom; semi-auto cycle" },
	{ id = "weapon.shotgun.03", displayName = "Hammerfall D2", category = "shotgun", unlockRank = 38, capacity = 2, reloadDuration = 2.8,
		ratingVector = { 98, 42, 50, 22, 35, 70, 72, 45 }, description = "Double barrel; dark steel and wood.", presentation = "paired thunder; break-open animation" },
	{ id = "weapon.shotgun.04", displayName = "Reaper AX-12", category = "shotgun", unlockRank = 62, capacity = 10, reloadDuration = 3.4,
		ratingVector = { 60, 80, 42, 20, 35, 52, 50, 50 }, description = "Automatic; blocky black frame.", presentation = "rapid booms; heavy reload" },
	{ id = "weapon.shotgun.05", displayName = "Ironclad M7", category = "shotgun", unlockRank = 88, capacity = 6, reloadDuration = 3.3,
		ratingVector = { 82, 35, 78, 45, 65, 50, 55, 58 }, description = "Tight spread; long gray silhouette.", presentation = "focused boom; measured cycle" },
	-- Atlas Heavy Systems
	{ id = "weapon.lmg.01", displayName = "Atlas MG-6", category = "lmg", unlockRank = 1, capacity = 60, reloadDuration = 4.5,
		ratingVector = { 65, 72, 65, 70, 65, 42, 40, 40 }, description = "Balanced; broad black frame.", presentation = "rolling report; heavy reload" },
	{ id = "weapon.lmg.02", displayName = "Titan M240X", category = "lmg", unlockRank = 24, capacity = 75, reloadDuration = 5.2,
		ratingVector = { 85, 50, 65, 80, 48, 30, 30, 30 }, description = "Heavy hitting; bronze-gray body.", presentation = "deep cadence; slow reload" },
	{ id = "weapon.lmg.03", displayName = "Cyclone MG-9", category = "lmg", unlockRank = 42, capacity = 75, reloadDuration = 4.9,
		ratingVector = { 50, 96, 50, 60, 40, 38, 35, 35 }, description = "Rapid fire; angular dark body.", presentation = "rapid roar; heavy reload" },
	{ id = "weapon.lmg.04", displayName = "Nomad L86", category = "lmg", unlockRank = 66, capacity = 45, reloadDuration = 3.5,
		ratingVector = { 55, 75, 72, 60, 70, 65, 62, 58 }, description = "Mobile; slim olive frame.", presentation = "light cadence; brisk reload" },
	{ id = "weapon.lmg.05", displayName = "Juggernaut HMG-8", category = "lmg", unlockRank = 92, capacity = 100, reloadDuration = 6.0,
		ratingVector = { 72, 65, 60, 75, 58, 20, 20, 18 }, description = "High capacity; massive graphite body.", presentation = "heavy roar; extended reload" },
	-- Falcon Precision
	{ id = "weapon.marksman.01", displayName = "Longbow MR-7", category = "marksman", unlockRank = 8, capacity = 15, reloadDuration = 2.6,
		ratingVector = { 72, 45, 85, 80, 72, 58, 60, 65 }, description = "Balanced semi-auto; gray conventional frame.", presentation = "crisp single report; steady reload" },
	{ id = "weapon.marksman.02", displayName = "Falcon DMR-14", category = "marksman", unlockRank = 26, capacity = 20, reloadDuration = 2.3,
		ratingVector = { 60, 65, 80, 70, 68, 65, 70, 72 }, description = "Fast follow-up; slim tan frame.", presentation = "light report; quick reload" },
	{ id = "weapon.marksman.03", displayName = "Raven BR-6", category = "marksman", unlockRank = 44, capacity = 10, reloadDuration = 3.0,
		ratingVector = { 88, 32, 78, 85, 45, 42, 45, 50 }, description = "Heavy hitting; broad black frame.", presentation = "deep report; deliberate reload" },
	{ id = "weapon.marksman.04", displayName = "Outrider MK-9", category = "marksman", unlockRank = 68, capacity = 15, reloadDuration = 2.1,
		ratingVector = { 65, 52, 82, 72, 72, 82, 85, 80 }, description = "Mobile; compact olive silhouette.", presentation = "sharp report; agile reload" },
	{ id = "weapon.marksman.05", displayName = "Vigilant PR-20", category = "marksman", unlockRank = 94, capacity = 10, reloadDuration = 2.9,
		ratingVector = { 78, 35, 98, 95, 85, 40, 45, 55 }, description = "Long-range precision; elongated slate frame.", presentation = "clean report; measured reload" },
	-- Sovereign Optics & Arms
	{ id = "weapon.sniper.01", displayName = "Watchman SR-8", category = "sniper", unlockRank = 1, capacity = 5, reloadDuration = 3.2,
		ratingVector = { 90, 25, 90, 90, 65, 45, 48, 55 }, description = "Balanced bolt action; black frame.", presentation = "deep crack; bolt cycle" },
	{ id = "weapon.sniper.02", displayName = "Ghostline S12", category = "sniper", unlockRank = 30, capacity = 5, reloadDuration = 2.6,
		ratingVector = { 80, 35, 85, 80, 60, 72, 82, 72 }, description = "Fast handling; slim gray frame.", presentation = "light crack; quick cycle" },
	{ id = "weapon.sniper.03", displayName = "Widowmaker B50", category = "sniper", unlockRank = 50, capacity = 5, reloadDuration = 4.5,
		ratingVector = { 100, 12, 88, 98, 35, 20, 25, 30 }, description = "Heavy damage; oversized bronze-black frame.", presentation = "thunderous report; slow cycle" },
	{ id = "weapon.sniper.04", displayName = "Phantom SR-16", category = "sniper", unlockRank = 76, capacity = 10, reloadDuration = 3.1,
		ratingVector = { 75, 55, 86, 85, 55, 45, 50, 58 }, description = "Semi-auto; angular charcoal frame.", presentation = "sharp report; semi-auto cycle" },
	{ id = "weapon.sniper.05", displayName = "Sovereign XR-99", category = "sniper", unlockRank = 96, capacity = 5, reloadDuration = 4.0,
		ratingVector = { 95, 18, 100, 100, 75, 22, 28, 40 }, description = "Heavy precision; long slate silhouette.", presentation = "resonant crack; deliberate cycle" },
	-- Harrow Equipment Division
	{ id = "weapon.pistol.01", displayName = "Sidewinder P9", category = "pistol", unlockRank = 1, capacity = 15, reloadDuration = 1.5,
		ratingVector = { 35, 55, 65, 30, 75, 95, 95, 90 }, description = "Balanced; black compact body.", presentation = "crisp snap; quick reload" },
	{ id = "weapon.pistol.02", displayName = "Cobra X17", category = "pistol", unlockRank = 14, capacity = 17, reloadDuration = 1.4,
		ratingVector = { 30, 72, 62, 28, 65, 98, 98, 95 }, description = "Fast handling; slim gray body.", presentation = "light snap; agile reload" },
	{ id = "weapon.pistol.03", displayName = "Marshal R6", category = "pistol", unlockRank = 36, capacity = 6, reloadDuration = 2.8,
		ratingVector = { 75, 30, 78, 45, 40, 80, 75, 45 }, description = "Heavy revolver; brushed steel.", presentation = "deep crack; cylinder animation" },
	{ id = "weapon.pistol.04", displayName = "Hornet AP-9", category = "pistol", unlockRank = 60, capacity = 20, reloadDuration = 1.9,
		ratingVector = { 25, 95, 45, 22, 35, 90, 90, 80 }, description = "Automatic; squared graphite body.", presentation = "rapid chatter; brisk reload" },
	{ id = "weapon.pistol.05", displayName = "Executioner H50", category = "pistol", unlockRank = 86, capacity = 7, reloadDuration = 2.4,
		ratingVector = { 85, 22, 85, 55, 30, 72, 65, 60 }, description = "Heavy precision; broad dark steel.", presentation = "heavy report; measured reload" },
	-- Breaker Defense Systems
	{ id = "weapon.launcher.01", displayName = "Breaker L1", category = "launcher", unlockRank = 10, capacity = 1, reloadDuration = 3.8,
		ratingVector = { 85, 12, 60, 65, 45, 45, 40, 35 }, description = "Balanced single-shot; olive tube silhouette.", presentation = "low thump; heavy reload" },
	{ id = "weapon.launcher.02", displayName = "Havoc GL-6", category = "launcher", unlockRank = 32, capacity = 6, reloadDuration = 4.5,
		ratingVector = { 55, 45, 50, 45, 45, 50, 48, 30 }, description = "Multiple shots; squat gray silhouette.", presentation = "soft thumps; extended reload" },
	{ id = "weapon.launcher.03", displayName = "Bunker Buster X4", category = "launcher", unlockRank = 54, capacity = 1, reloadDuration = 5.0,
		ratingVector = { 100, 8, 55, 60, 30, 22, 25, 20 }, description = "Heavy explosive; bulky tan frame.", presentation = "deep thump; slow reload" },
	{ id = "weapon.launcher.04", displayName = "Interceptor L9", category = "launcher", unlockRank = 78, capacity = 1, reloadDuration = 3.3,
		ratingVector = { 70, 15, 90, 85, 60, 48, 50, 45 }, description = "Precision; slim black frame.", presentation = "clean thump; measured reload" },
	{ id = "weapon.launcher.05", displayName = "Thunderstrike M2", category = "launcher", unlockRank = 98, capacity = 2, reloadDuration = 4.8,
		ratingVector = { 78, 28, 55, 55, 35, 30, 35, 25 }, description = "Twin-shot; paired graphite silhouette.", presentation = "paired thumps; heavy reload" },
	-- Blackthorn Field Gear
	{ id = "weapon.melee.01", displayName = "Fang M1", category = "melee", unlockRank = 1, capacity = 0, reloadDuration = 0,
		ratingVector = { 65, 70, 80, 20, false, 95, 90, false }, description = "Balanced knife; black grip.", presentation = "short swish; balanced strike" },
	{ id = "weapon.melee.02", displayName = "Blackthorn K2", category = "melee", unlockRank = 22, capacity = 0, reloadDuration = 0,
		ratingVector = { 50, 95, 80, 15, false, 100, 98, false }, description = "Fast dagger; narrow gray blade.", presentation = "light swish; quick strike" },
	{ id = "weapon.melee.03", displayName = "Breach T7", category = "melee", unlockRank = 48, capacity = 0, reloadDuration = 0,
		ratingVector = { 90, 40, 65, 25, false, 75, 65, false }, description = "Heavy tomahawk; dark steel head.", presentation = "heavy swish; slow strike" },
	{ id = "weapon.melee.04", displayName = "Ironfang M9", category = "melee", unlockRank = 80, capacity = 0, reloadDuration = 0,
		ratingVector = { 75, 55, 70, 35, false, 80, 75, false }, description = "Extended reach machete; broad steel blade.", presentation = "broad swish; sweeping strike" },
	{ id = "weapon.melee.05", displayName = "Reckoning X100", category = "melee", unlockRank = 100, capacity = 0, reloadDuration = 0,
		ratingVector = { 65, 70, 80, 20, false, 95, 90, false }, description = "Status blade; engraved matte-black finish.", presentation = "distinct swish; signature strike" },
}

-- Initial in-game balance. Distances are Roblox studs and ratings are abstract.
local balance = {
	ar = { damage = 26, drop = 0.66, range = 290, cadence = 0.13, reserve = 3, mode = "auto" },
	smg = { damage = 21, drop = 0.52, range = 175, cadence = 0.10, reserve = 3, mode = "auto" },
	shotgun = { damage = 76, drop = 0.20, range = 92, cadence = 0.66, reserve = 4, mode = "semi", pellets = 6 },
	lmg = { damage = 28, drop = 0.67, range = 310, cadence = 0.15, reserve = 2, mode = "auto" },
	marksman = { damage = 44, drop = 0.80, range = 350, cadence = 0.31, reserve = 4, mode = "semi" },
	sniper = { damage = 78, drop = 0.86, range = 435, cadence = 0.85, reserve = 4, mode = "semi" },
	pistol = { damage = 24, drop = 0.51, range = 160, cadence = 0.23, reserve = 3, mode = "semi" },
	launcher = { damage = 78, drop = 0.76, range = 225, cadence = 0.83, reserve = 2, mode = "semi" },
	melee = { damage = 68, drop = 1, range = 7, cadence = 0.64, reserve = 0, mode = "semi" },
}
local fireModes = {
	["weapon.ar.04"] = "burst",
	["weapon.shotgun.04"] = "auto",
	["weapon.pistol.04"] = "auto",
}
Arsenal.WeaponCategories = table.freeze({ "ar", "smg", "shotgun", "lmg", "marksman", "sniper", "pistol", "launcher", "melee" })
Arsenal.AttachmentCategories = table.freeze({
	"optics", "muzzles", "barrels", "underbarrels", "magazines", "stocks", "rear-grips", "lasers",
})
Arsenal.PerkCategories = table.freeze({ "mobility", "combat", "survival" })
Arsenal.MaximumAttachments = 5

local attachmentRows = {
	optics = {
		{ "Reflex", "accuracy", "handling" }, { "Holographic", "range", "mobility" },
		{ "Low Zoom", "accuracy", "mobility" }, { "Medium Zoom", "range", "handling" },
		{ "High Zoom", "accuracy", "reload" },
	},
	muzzles = {
		{ "Quiet", "control", "handling" }, { "Flash Reduction", "handling", "range" },
		{ "Stability", "control", "mobility" }, { "Handling", "accuracy", "handling" },
		{ "Balanced", "control", "range" },
	},
	barrels = {
		{ "Compact", "mobility", "range" }, { "Light", "handling", "control" },
		{ "Standard Variant", "accuracy", "mobility" }, { "Stability", "control", "handling" },
		{ "Range", "range", "mobility" },
	},
	underbarrels = {
		{ "Vertical", "control", "mobility" }, { "Angled", "handling", "control" },
		{ "Compact", "mobility", "accuracy" }, { "Stability", "accuracy", "handling" },
		{ "Balanced", "control", "handling" },
	},
	magazines = {
		{ "Light", "handling", "reload" }, { "Quick Reload", "reload", "mobility" },
		{ "Extended", "capacity", "handling", 0.15 }, { "Heavy Extended", "capacity", "mobility", 0.3 },
		{ "Balanced", "reload", "handling" },
	},
	stocks = {
		{ "Light", "mobility", "control" }, { "Tactical", "handling", "range" },
		{ "Heavy", "control", "mobility" }, { "Compact", "handling", "accuracy" },
		{ "Balanced", "control", "handling" },
	},
	["rear-grips"] = {
		{ "Quickdraw", "handling", "control" }, { "Textured", "control", "handling" },
		{ "Stability", "accuracy", "mobility" }, { "Light", "mobility", "control" },
		{ "Balanced", "handling", "accuracy" },
	},
	lasers = {
		{ "Hip Fire", "accuracy", "handling" }, { "Aiming", "handling", "range" },
		{ "Handling", "mobility", "accuracy" }, { "Balanced", "accuracy", "mobility" },
		{ "Compact", "handling", "control" },
	},
}

local attachments = {}
local attachmentsById = {}
for _, category in ipairs(Arsenal.AttachmentCategories) do
	for index, row in ipairs(attachmentRows[category]) do
		local id = string.format("attachment.%s.%02d", category, index)
		local item = table.freeze({
			id = id,
			displayName = row[1],
			category = category,
			variant = index,
			improvement = row[2],
			improvementPoints = index == 5 and 3 or 5,
			tradeOff = row[3],
			tradeOffPoints = index == 5 and 2 or 3,
			capacityBonus = row[4] or 0,
		})
		attachments[#attachments + 1] = item
		attachmentsById[id] = item
	end
end

local nonDetachable = {
	["weapon.shotgun.01"] = true,
	["weapon.shotgun.03"] = true,
	["weapon.shotgun.05"] = true,
	["weapon.pistol.03"] = true,
}

local function isCompatible(weapon, attachment)
	local category = attachment.category
	if weapon.category == "melee" then
		return false
	end
	if weapon.category == "launcher" then
		return category == "optics" and attachment.variant <= 3
	end
	if weapon.category == "pistol" and (category == "stocks" or category == "underbarrels") then
		return false
	end
	return not (category == "magazines" and nonDetachable[weapon.id])
end

local weaponsById = {}
for index, weapon in ipairs(weaponRows) do
	local template = balance[weapon.category]
	local ratings = {}
	for position, name in ipairs(ratingNames) do
		ratings[name] = weapon.ratingVector[position]
	end
	weapon.ratingVector = table.freeze(weapon.ratingVector)
	weapon.ratings = table.freeze(ratings)
	weapon.damage = math.round(template.damage * (0.70 + ratings.damage / 245))
	weapon.minDamage = math.round(weapon.damage * template.drop)
	weapon.range = math.round(template.range * (0.80 + ratings.range / 300))
	weapon.effectiveRange = weapon.range * fullDamageFraction
	weapon.reserve = weapon.capacity * template.reserve
	weapon.fireInterval = template.cadence * (1.35 - ratings.fireRate / 170)
	weapon.fireMode = fireModes[weapon.id] or template.mode
	weapon.automatic = weapon.fireMode == "auto"
	weapon.burstSize = weapon.fireMode == "burst" and 3 or 1
	weapon.pellets = template.pellets or 1
	weapon.visualAssetId = string.format("WPN-%02d", index)
	weapon.animationSetId = weapon.id .. ".animations"
	weapon.audioSetId = weapon.id .. ".audio"
	weapon.masteryTrackId = weapon.id .. ".mastery"
	weapon.balanceVersion = 1

	local compatible, unlockRanks = {}, {}
	for _, attachment in ipairs(attachments) do
		if isCompatible(weapon, attachment) then
			compatible[#compatible + 1] = attachment.id
		end
	end
	for position, id in ipairs(compatible) do
		unlockRanks[id] = 2 + math.floor(28 * (position - 1) / math.max(1, #compatible - 1))
	end
	weapon.compatibleAttachmentIds = table.freeze(compatible)
	weapon.attachmentUnlockRanks = table.freeze(unlockRanks)
	weaponsById[weapon.id] = table.freeze(weapon)
end

local perks = {
	{ id = "perk.fleetfoot", displayName = "Fleetfoot", category = "mobility", unlockRank = 1, sprintMultiplier = 1.05 },
	{ id = "perk.parkour", displayName = "Parkour", category = "mobility", unlockRank = 11, traversalSpeed = 1.20 },
	{ id = "perk.quiet-step", displayName = "Quiet Step", category = "mobility", unlockRank = 25, footstepsVolume = 0.65 },
	{ id = "perk.momentum", displayName = "Momentum", category = "mobility", unlockRank = 47, slideDuration = 1.15 },
	{ id = "perk.traverse", displayName = "Traverse", category = "mobility", unlockRank = 69, wallRunDuration = 1.20 },
	{ id = "perk.quick-hands", displayName = "Quick Hands", category = "combat", unlockRank = 1, swapSpeed = 1.15 },
	{ id = "perk.ready-up", displayName = "Ready Up", category = "combat", unlockRank = 13, aimSpeed = 1.10 },
	{ id = "perk.rapid-load", displayName = "Rapid Load", category = "combat", unlockRank = 29, reloadSpeed = 1.15 },
	{ id = "perk.steady-aim", displayName = "Steady Aim", category = "combat", unlockRank = 51, hipAccuracy = 1.10 },
	{ id = "perk.composure", displayName = "Composure", category = "combat", unlockRank = 73, visualFlinch = 0.8 },
	{ id = "perk.fortitude", displayName = "Fortitude", category = "survival", unlockRank = 1, explosiveDamage = 0.85 },
	{ id = "perk.clear-head", displayName = "Clear Head", category = "survival", unlockRank = 15, impairmentDuration = 0.75 },
	{ id = "perk.recovery", displayName = "Recovery", category = "survival", unlockRank = 33, regenerationDelay = 4, hardcoreImpairmentDuration = 0.90 },
	{ id = "perk.field-awareness", displayName = "Field Awareness", category = "survival", unlockRank = 55, equipmentWarning = true },
	{ id = "perk.resilience", displayName = "Resilience", category = "survival", unlockRank = 77, environmentalDamageDuration = 0.75 },
}

local equipment = {
	{ id = "equipment.frag", displayName = "Frag Grenade", category = "lethal", unlockRank = 1, maxDamage = 100 },
	{ id = "equipment.sticky", displayName = "Sticky Grenade", category = "lethal", unlockRank = 17, maxDamage = 100 },
	{ id = "equipment.throwing-knife", displayName = "Throwing Knife", category = "lethal", unlockRank = 35, maxDamage = 100 },
	{ id = "equipment.proximity-mine", displayName = "Proximity Mine", category = "lethal", unlockRank = 57, maxDamage = 80 },
	{ id = "equipment.incendiary", displayName = "Incendiary Grenade", category = "lethal", unlockRank = 81, maxDamage = 75, duration = 3 },
	{ id = "equipment.flashbang", displayName = "Flashbang", category = "tactical", unlockRank = 1, duration = 1.5 },
	{ id = "equipment.smoke", displayName = "Smoke Grenade", category = "tactical", unlockRank = 19, duration = 7 },
	{ id = "equipment.stun", displayName = "Stun Grenade", category = "tactical", unlockRank = 37, duration = 2, speedMultiplier = 0.8 },
	{ id = "equipment.decoy", displayName = "Decoy Grenade", category = "tactical", unlockRank = 59, duration = 6 },
	{ id = "equipment.stim", displayName = "Stim Shot", category = "tactical", unlockRank = 83, duration = 2, maxHealing = 35, unavailableInHardcore = true },
}

local function freezeCatalog(items)
	local byId = {}
	for _, item in ipairs(items) do
		byId[item.id] = table.freeze(item)
	end
	return table.freeze(items), table.freeze(byId)
end

Arsenal.Weapons = table.freeze(weaponRows)
Arsenal.WeaponsById = table.freeze(weaponsById)
Arsenal.Attachments = table.freeze(attachments)
Arsenal.AttachmentsById = table.freeze(attachmentsById)
Arsenal.Perks, Arsenal.PerksById = freezeCatalog(perks)
Arsenal.Equipment, Arsenal.EquipmentById = freezeCatalog(equipment)

local presetPerks = table.freeze({ "perk.fleetfoot", "perk.quick-hands", "perk.fortitude" })
local presetAttachments = table.freeze({})
local presets = {
	{ id = "class.assault", displayName = "Assault", primaryId = "weapon.ar.01" },
	{ id = "class.vanguard", displayName = "Vanguard", primaryId = "weapon.smg.01" },
	{ id = "class.enforcer", displayName = "Enforcer", primaryId = "weapon.shotgun.01" },
	{ id = "class.support", displayName = "Support", primaryId = "weapon.lmg.01" },
	{ id = "class.recon", displayName = "Recon", primaryId = "weapon.sniper.01" },
}
for _, preset in ipairs(presets) do
	preset.secondaryId = "weapon.pistol.01"
	preset.lethalId = "equipment.frag"
	preset.tacticalId = "equipment.flashbang"
	preset.perkIds = presetPerks
	preset.attachments = presetAttachments
end
Arsenal.Presets, Arsenal.PresetsById = freezeCatalog(presets)

function Arsenal.getWeapon(id)
	return Arsenal.WeaponsById[id]
end

function Arsenal.getAttachment(id)
	return Arsenal.AttachmentsById[id]
end

function Arsenal.getPerk(id)
	return Arsenal.PerksById[id]
end

function Arsenal.getEquipment(id)
	return Arsenal.EquipmentById[id]
end

function Arsenal.getPreset(id)
	return Arsenal.PresetsById[id]
end

function Arsenal.getAttachmentUnlockRank(weaponId, attachmentId)
	local weapon = Arsenal.getWeapon(weaponId)
	return weapon and weapon.attachmentUnlockRanks[attachmentId]
end

function Arsenal.isPrimary(weapon)
	return weapon.category ~= "pistol" and weapon.category ~= "launcher" and weapon.category ~= "melee"
end

function Arsenal.isEquipmentAllowed(equipmentRecord, modeId)
	return not (equipmentRecord.unavailableInHardcore and (modeId == "mode.tdm.hardcore" or modeId == "Hardcore"))
end

function Arsenal.damagePerHit(weapon, distance, headshot)
	local falloff = math.clamp((distance / weapon.range - fullDamageFraction) / (1 - fullDamageFraction), 0, 1)
	local damage = weapon.damage + (weapon.minDamage - weapon.damage) * falloff
	local multiplier = if headshot and weapon.category ~= "melee" then headshotMultiplier else 1
	return damage * multiplier / weapon.pellets
end

function Arsenal.getWeaponStats(weaponId, attachmentIds)
	local weapon = Arsenal.getWeapon(weaponId)
	if not weapon or not attachmentIds or #attachmentIds == 0 then
		return weapon
	end

	local stats = table.clone(weapon)
	local ratings = table.clone(weapon.ratings)
	local usedCategories = {}
	local count = 0
	for _, id in ipairs(attachmentIds) do
		local attachment = Arsenal.getAttachment(id)
		if attachment and weapon.attachmentUnlockRanks[id] and not usedCategories[attachment.category] then
			usedCategories[attachment.category] = true
			count += 1
			if attachment.capacityBonus > 0 then
				stats.capacity += math.ceil(weapon.capacity * attachment.capacityBonus)
			else
				ratings[attachment.improvement] += attachment.improvementPoints
			end
			ratings[attachment.tradeOff] -= attachment.tradeOffPoints
			if count == Arsenal.MaximumAttachments then
				break
			end
		end
	end

	for name, value in pairs(ratings) do
		if type(value) == "number" then
			ratings[name] = math.clamp(value, 0, 100)
		end
	end
	stats.reloadDuration = weapon.reloadDuration * (1 - ((ratings.reload or 0) - (weapon.ratings.reload or 0)) / 150)
	stats.range = math.round(weapon.range * (1 + (ratings.range - weapon.ratings.range) / 120))
	stats.effectiveRange = stats.range * fullDamageFraction
	stats.reserve = stats.capacity * balance[weapon.category].reserve
	stats.ratings = ratings
	return stats
end

return table.freeze(Arsenal)
