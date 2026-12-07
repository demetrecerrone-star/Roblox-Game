local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("HostileOrders")
local Arsenal = require(Shared:WaitForChild("Arsenal"))
local WeaponPresentation = require(Shared:WaitForChild("WeaponPresentation"))
local EquipmentService = require(script.Parent:WaitForChild("EquipmentService"))

local CombatService = {}

local STARTER_PRIMARY = "weapon.ar.01"
local STARTER_SECONDARY = "weapon.pistol.01"
local STARTER_MELEE = "weapon.melee.01"
local ASSIST_WINDOW = 10
local MAX_AIM_COMPONENT = 2
local RANDOM = Random.new()
local WORLD_HIP_POSE = CFrame.new(0.64, -0.37, -0.73)
local WORLD_AIM_POSE = CFrame.new(0.48, -0.17, -0.81)
local WORLD_RELOAD_POSE = CFrame.new(0.62, -0.55, -0.59) * CFrame.Angles(-0.32, 0.18, -0.17)
local WORLD_SPRINT_POSE = CFrame.new(0.63, -0.49, -0.64) * CFrame.Angles(-0.28, 0.15, -0.23)
local WORLD_TRAVERSE_POSE = CFrame.new(0.62, -0.57, -0.53) * CFrame.Angles(-0.37, 0.13, -0.31)

local function clock()
	return Workspace:GetServerTimeNow()
end

local function unitAim(value)
	if typeof(value) ~= "Vector3" then
		return nil
	end
	if not (math.abs(value.X) <= MAX_AIM_COMPONENT and math.abs(value.Y) <= MAX_AIM_COMPONENT
		and math.abs(value.Z) <= MAX_AIM_COMPONENT and value.Magnitude >= 0.25)
	then
		return nil
	end
	return value.Unit
end

local function characterAlive(actor)
	return actor and actor.player.Character == actor.character and actor.character.Parent
		and actor.head.Parent and actor.humanoid.Health > 0
end

local function getWeapon(id, attachments, fallback)
	local approved = id and attachments[id]
	local weapon = if id then Arsenal.getWeaponStats(id, approved) else nil
	if not weapon then
		return Arsenal.getWeaponStats(fallback, nil)
	end
	if approved and #approved > 0 then
		weapon = table.clone(weapon)
		weapon.presentationAttachments = approved
	end
	return weapon
end

local function slot(weapon)
	return {
		weapon = weapon,
		ammo = weapon.capacity,
		reserve = weapon.reserve,
	}
end

local function publishAmmo(actor)
	local current = actor.slots[actor.slot]
	actor.character:SetAttribute("Ammo", current.ammo)
	actor.character:SetAttribute("Reserve", current.reserve)
end

local function applyLoadoutPerks(actor, perkIds)
	local nextPerks = {}
	for _, perkId in perkIds or {} do
		nextPerks[perkId] = true
		actor.character:SetAttribute(perkId, true)
	end
	for perkId in pairs(actor.loadoutPerks or {}) do
		if not nextPerks[perkId] then
			actor.character:SetAttribute(perkId, nil)
		end
	end
	actor.loadoutPerks = nextPerks
end

local function setReload(actor, reloading, duration)
	actor.reloading = reloading
	local started = if reloading then clock() else 0
	actor.character:SetAttribute("ReloadStartAt", started)
	actor.character:SetAttribute("ReloadFinishAt", if reloading then started + duration else 0)
	actor.character:SetAttribute("ReloadEmpty", reloading and actor.slots[actor.slot].ammo == 0)
	actor.character:SetAttribute("Reloading", reloading)
end

local function cancelReload(actor)
	if actor.reloading then
		actor.reloadToken += 1
		setReload(actor, false)
	end
end

local function worldPose(character)
	if character:GetAttribute("Reloading") then
		return WORLD_RELOAD_POSE
	end
	local state = character:GetAttribute("MovementState")
	if state == "Sprint" or state == "TacticalSprint" or state == "Slide" then
		return WORLD_SPRINT_POSE
	elseif state == "Vault" or state == "Mantle" then
		return WORLD_TRAVERSE_POSE
	elseif character:GetAttribute("Aiming") then
		return WORLD_AIM_POSE
	end
	return WORLD_HIP_POSE
end

local function setThirdPersonWeapon(actor, weapon, camouflage)
	if actor.model then
		actor.model:Destroy()
	end
	local character = actor.character
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso") or actor.root
	local model = WeaponPresentation.Build(weapon.category, weapon.id, weapon.presentationAttachments, camouflage)
	local lastPose = worldPose(character)
	model:PivotTo(torso.CFrame * lastPose)
	model.Parent = character
	local mount = Instance.new("Motor6D")
	mount.Name = "WeaponMount"
	mount.C0 = lastPose
	mount.Part0 = torso
	mount.Part1 = model.PrimaryPart
	mount.Parent = model.PrimaryPart
	actor.model = model
	local transition
	local function updatePose()
		if not model.Parent or not mount.Parent then
			return
		end
		local target = worldPose(character)
		if target == lastPose then
			return
		end
		lastPose = target
		if transition then
			transition:Cancel()
		end
		transition = TweenService:Create(mount, TweenInfo.new(0.13, Enum.EasingStyle.Quad), { C0 = target })
		transition:Play()
	end
	local poseConnections = {
		character:GetAttributeChangedSignal("MovementState"):Connect(updatePose),
		character:GetAttributeChangedSignal("Aiming"):Connect(updatePose),
		character:GetAttributeChangedSignal("Reloading"):Connect(updatePose),
	}
	model.Destroying:Once(function()
		if transition then
			transition:Cancel()
		end
		for _, connection in ipairs(poseConnections) do
			connection:Disconnect()
		end
	end)

	for _, side in { "Right", "Left" } do
		local arm = character:FindFirstChild(side .. "UpperArm")
		local hand = character:FindFirstChild(side .. "Hand")
		if not arm or not hand then
			continue
		end
		local target = model.PrimaryPart:FindFirstChild("Grip" .. side)
		if not target then
			continue
		end
		local ik = Instance.new("IKControl")
		ik.Name = "HostileOrdersGrip" .. side
		ik.Type = Enum.IKControlType.Position
		ik.ChainRoot = arm
		ik.EndEffector = hand
		ik.Target = target
		ik.SmoothTime = 0.1
		ik.Parent = actor.humanoid
		model.Destroying:Once(function()
			ik:Destroy()
		end)
	end
end

local function equip(actor, index)
	cancelReload(actor)
	actor.slot = index
	actor.sequence += 1
	local weapon = actor.slots[index].weapon
	local character = actor.character
	local meleeId = actor.slots[3].weapon.id
	local camouflage = actor.getCamouflage and actor.getCamouflage(actor.player, weapon.id)
	local meleeCamouflage = actor.getCamouflage and actor.getCamouflage(actor.player, meleeId)
	character:SetAttribute("WeaponId", weapon.id)
	character:SetAttribute("WeaponName", weapon.displayName)
	character:SetAttribute("WeaponSlot", index)
	character:SetAttribute("Magazine", weapon.capacity)
	character:SetAttribute("FireInterval", weapon.fireInterval)
	character:SetAttribute("FireTriggerInterval", weapon.fireInterval * (weapon.burstSize or 1))
	character:SetAttribute("Automatic", weapon.fireMode == "auto")
	character:SetAttribute("WeaponCategory", weapon.category)
	character:SetAttribute("WeaponAttachments", table.concat(weapon.presentationAttachments or {}, ","))
	character:SetAttribute("WeaponCamouflage", camouflage or "")
	character:SetAttribute("MeleeWeaponId", meleeId)
	character:SetAttribute("MeleeCamouflage", meleeCamouflage or "")
	character:SetAttribute("WeaponControl", weapon.ratings.control or 65)
	local original = Arsenal.getWeapon(weapon.id)
	local mobilityDelta = weapon.ratings.mobility - original.ratings.mobility
	local handlingDelta = weapon.ratings.handling - original.ratings.handling
	character:SetAttribute("MobilityScale", math.clamp(1 + mobilityDelta / 210, 0.94, 1.06))
	character:SetAttribute("AimScale", math.clamp(1 + handlingDelta / 160, 0.90, 1.10))
	publishAmmo(actor)
	setThirdPersonWeapon(actor, weapon, camouflage)
end

local function originFor(actor)
	local offset = actor.humanoid.CameraOffset.Y
	return actor.head.Position + Vector3.yAxis * math.clamp(offset, -1.15, 0)
end

local function spreadDirection(look, spread)
	if spread == 0 then
		return look
	end
	local helper = if math.abs(look.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis
	local right = look:Cross(helper).Unit
	local up = right:Cross(look).Unit
	local phase = RANDOM:NextNumber(0, 2 * math.pi)
	local magnitude = math.sqrt(RANDOM:NextNumber()) * spread
	return (look + (right * math.cos(phase) + up * math.sin(phase)) * magnitude).Unit
end

local function tracer(parent, from, to)
	local gap = to - from
	if gap.Magnitude < 0.1 then
		return
	end
	local trailLength = math.min(11, gap.Magnitude)
	local finish = from + gap.Unit * math.max(trailLength, gap.Magnitude - 0.15)
	local trail = Instance.new("Part")
	trail.Name = "MatchTrace"
	trail.Anchored = true
	trail.CanCollide = false
	trail.CanTouch = false
	trail.CanQuery = false
	trail.CastShadow = false
	trail.Material = Enum.Material.Neon
	trail.Color = Color3.fromRGB(241, 195, 126)
	trail.Transparency = 0.32
	trail.Size = Vector3.new(0.05, 0.05, trailLength)
	trail.CFrame = CFrame.lookAt(finish - gap.Unit * (trailLength * 0.5), finish)
	trail.Parent = parent
	Debris:AddItem(trail, 0.09)
end

local function offensiveAction(actor)
	local character = actor.character
	if (character:GetAttribute("SpawnProtectedUntil") or 0) > 0 then
		character:SetAttribute("SpawnProtectedUntil", 0)
	end
end

local function equipmentCue(actor, action, id)
	local character = actor.character
	character:SetAttribute("EquipmentAction", action)
	character:SetAttribute("EquipmentItem", id)
	character:SetAttribute("EquipmentPulse", (character:GetAttribute("EquipmentPulse") or 0) + 1)
end

local function weaponSpread(actor, weapon, pellets)
	local default = if pellets > 1 then 0.055 else 0.016
	local aiming = actor.character:GetAttribute("Aiming")
	local accuracy = (weapon.ratings and weapon.ratings.accuracy) or 65
	if not aiming and actor.character:GetAttribute("perk.steady-aim") then
		accuracy = math.min(100, accuracy * 1.1)
	end
	local control = (weapon.ratings and weapon.ratings.control) or 65
	return default * (1.48 - accuracy / 135) * (1.26 - control / 250) * (aiming and 0.48 or 1)
end

local function movementBlocksFire(character)
	local movement = character:GetAttribute("MovementState")
	return movement == "Sprint" or movement == "TacticalSprint" or movement == "Mantle" or movement == "Vault"
end

function CombatService.Start(context)
	local actors = {}
	local connections = {}
	local effects = Instance.new("Folder")
	effects.Name = "HostileOrdersCombatEffects"
	effects.Parent = Workspace

	local function rangePlayer(player)
		return context.IsRangePlayer ~= nil and context.IsRangePlayer(player) == true
	end

	local function active(actor)
		return characterAlive(actor)
			and (context.IsActive(actor.player)
				or rangePlayer(actor.player)
				or (context.IsPvEPlayer and context.IsPvEPlayer(actor.player)))
	end

	local function vitalStats(player)
		if context.GetVitalStats then
			local maxHealth, delay, rate = context.GetVitalStats(player)
			if maxHealth ~= nil then
				return maxHealth, delay or math.huge, rate or 0
			end
		end
		local mode = context.GetMode(player)
		if mode == "Hardcore" then
			return 30, math.huge, 0
		elseif mode == "Standard" then
			return 100, 5, 20
		end
		return 100, math.huge, 0
	end

	local function loadoutWeapons(player)
		local loadout = context.GetLoadout and context.GetLoadout(player) or {}
		local attachments = loadout.attachments or {}
		local primary = getWeapon(loadout.primaryId, attachments, STARTER_PRIMARY)
		local secondary
		if context.GetMode(player) == "Zombies" and not loadout.secondaryId then
			secondary = false
		else
			secondary = getWeapon(loadout.secondaryId, attachments, STARTER_SECONDARY)
		end
		local melee = if secondary and secondary.category == "melee" then secondary else getWeapon(loadout.meleeId, attachments, STARTER_MELEE)
		return { primary, secondary, melee }, loadout
	end

	function CombatService.GetEquippedSlot(player)
		local actor = actors[player]
		return if characterAlive(actor) then actor.slot else nil
	end

	function CombatService.RefreshLoadout(player, changedSlot)
		local actor = actors[player]
		if not active(actor) or (changedSlot ~= nil and (changedSlot ~= 1 and changedSlot ~= 2 and changedSlot ~= 3)) then
			return false
		end
		local weapons, loadout = loadoutWeapons(player)
		local selectedSlot = actor.slot
		for index, weapon in ipairs(weapons) do
			if changedSlot and index ~= changedSlot then
				continue
			end
			local current = actor.slots[index]
			if not weapon then
				actor.slots[index] = false
			elseif current and current.weapon.id == weapon.id then
				current.weapon = weapon
				current.ammo = math.min(current.ammo, weapon.capacity)
				current.reserve = math.min(current.reserve, weapon.reserve)
			else
				actor.slots[index] = slot(weapon)
			end
		end
		if rangePlayer(player) then
			applyLoadoutPerks(actor, loadout.perkIds)
			actor.character:SetAttribute("DeployedClassId", loadout.id)
		end
		actor.character:SetAttribute("SecondaryAvailable", actor.slots[2] ~= false)
		if not actor.slots[selectedSlot] then
			equip(actor, 1)
		elseif not changedSlot or selectedSlot == changedSlot then
			equip(actor, selectedSlot)
		end
		return true
	end

	function CombatService.RefreshRangeLoadout(player)
		return rangePlayer(player) and CombatService.RefreshLoadout(player)
	end

	function CombatService.Restock(player, index)
		local actor = actors[player]
		if not active(actor) or (index ~= nil and (index ~= 1 and index ~= 2 and index ~= 3)) then
			return false
		end
		local refilled = false
		for slotIndex, current in ipairs(actor.slots) do
			if current and (index == nil or index == slotIndex) and current.reserve < current.weapon.reserve then
				current.reserve = current.weapon.reserve
				refilled = true
			end
		end
		if refilled then
			publishAmmo(actor)
		end
		return refilled
	end

	local function damage(attacker, victim, amount, weaponId)
		if not characterAlive(attacker) or not characterAlive(victim) or attacker == victim or amount <= 0
			or not context.IsActive(attacker.player) or not context.IsActive(victim.player)
			or not context.CanDamage(attacker.player, victim.player)
		then
			return
		end
		local now = clock()
		if now < (victim.character:GetAttribute("SpawnProtectedUntil") or 0) then
			return
		end
		local before = victim.humanoid.Health
		victim.humanoid:TakeDamage(amount)
		local after = victim.humanoid.Health
		if before <= after then
			return
		end
		victim.lastDamageAt = now
		local sourceDirection = attacker.root.Position - victim.root.Position
		if sourceDirection.Magnitude > 0.01 then
			victim.character:SetAttribute("DamageDirection", sourceDirection.Unit)
			victim.character:SetAttribute("DamageDirectionAt", now)
		end
		attacker.character:SetAttribute("HitPulse", (attacker.character:GetAttribute("HitPulse") or 0) + 1)
		local enemies = attacker.player.Team ~= victim.player.Team
		if enemies then
			victim.assistSources[attacker.player] = { at = now, weaponId = weaponId }
		end
		if after == 0 and not victim.eliminationCredited then
			victim.eliminationCredited = true
			if enemies then
				attacker.character:SetAttribute("EliminationPulse", (attacker.character:GetAttribute("EliminationPulse") or 0) + 1)
				if context.OnAssist then
					for player, source in pairs(victim.assistSources) do
						if player ~= attacker.player and player.Parent == Players and player.Team == attacker.player.Team
							and now - source.at <= ASSIST_WINDOW and context.IsActive(player)
						then
							context.OnAssist(player, victim.player, source.weaponId)
						end
					end
				end
			end
			table.clear(victim.assistSources)
			context.OnElimination(attacker.player, victim.player, weaponId)
		end
	end

	local equipment = EquipmentService.Create(context, damage, function(player)
		return actors[player]
	end)

	local function targetFor(part)
		local model = part:FindFirstAncestorOfClass("Model")
		local player = model and Players:GetPlayerFromCharacter(model)
		return if player then actors[player] else nil, model
	end

	local function fireShot(actor, weapon, look)
		local current = actor.slots[actor.slot]
		local melee = weapon.category == "melee"
		local rangeShot = not melee and rangePlayer(actor.player)
		if not melee then
			if current.ammo <= 0 then
				return false
			end
			current.ammo -= 1
			publishAmmo(actor)
		end
		offensiveAction(actor)
		local pulse = if melee then "MeleePulse" else "ShotPulse"
		actor.character:SetAttribute(pulse, (actor.character:GetAttribute(pulse) or 0) + 1)
		if context.OnWeaponUsed and context.IsActive(actor.player) then
			context.OnWeaponUsed(actor.player, weapon.id)
		end
		local origin = originFor(actor)
		local pellets = weapon.pellets or 1
		local spread = if melee then 0 else weaponSpread(actor, weapon, pellets)
		local hits = {}
		local npcHits = {}
		for index = 1, pellets do
			local vector = spreadDirection(look, spread) * weapon.range
			local hit = Workspace:Raycast(origin, vector, actor.ray)
			local destination = if hit then hit.Position else origin + vector
			if index == 1 and not melee then
				tracer(effects, origin, destination)
			end
			if not hit then
				continue
			end
			if context.IsActive(actor.player) and equipment.HitProp(hit.Instance) then
				continue
			end
			if weapon.category == "launcher" and context.IsActive(actor.player) then
				equipment.Blast(actor, hit.Position + hit.Normal * 0.2, 11, weapon.damage, weapon.id)
				break
			end
			local victim, model = targetFor(hit.Instance)
			local distance = (destination - origin).Magnitude
			if victim then
				local amount = Arsenal.damagePerHit(weapon, distance, hit.Instance == victim.head)
				hits[victim] = (hits[victim] or 0) + amount
			elseif model and context.CanDamageTarget and context.CanDamageTarget(actor.player, model) then
				local amount = Arsenal.damagePerHit(weapon, distance, hit.Instance.Name == "Head")
				npcHits[model] = (npcHits[model] or 0) + amount
			end
		end
		for victim, amount in pairs(hits) do
			damage(actor, victim, amount, weapon.id)
		end
		local hitAny = false
		for model, amount in pairs(npcHits) do
			local didHit, didEliminate
			if context.DamageTarget then
				didHit, didEliminate = context.DamageTarget(actor.player, model, amount, weapon.id)
			else
				local humanoid = model:FindFirstChildOfClass("Humanoid")
				if humanoid and humanoid.Health > 0 then
					local before = humanoid.Health
					humanoid:TakeDamage(amount)
					didHit = humanoid.Health < before
					didEliminate = didHit and humanoid.Health == 0
				end
			end
			if didHit then
				hitAny = true
				actor.character:SetAttribute("HitPulse", (actor.character:GetAttribute("HitPulse") or 0) + 1)
				if didEliminate then
					actor.character:SetAttribute("EliminationPulse", (actor.character:GetAttribute("EliminationPulse") or 0) + 1)
				end
			end
		end
		if rangeShot and context.OnRangeShot then
			context.OnRangeShot(actor.player, hitAny)
		end
		return true
	end

	local function track(player)
		if connections[player] then
			return
		end
		local function addCharacter(character)
			local humanoid = character:WaitForChild("Humanoid", 5)
			local root = character:WaitForChild("HumanoidRootPart", 5)
			local head = character:WaitForChild("Head", 5)
			if not humanoid or not root or not head or player.Character ~= character or player.Parent ~= Players then
				return
			end
			local now = clock()
			local old = actors[player]
			if old and old.character == character then
				return
			end
			if old then
				equipment.RemoveActor(old)
			end
			local weapons, loadout = loadoutWeapons(player)
			local mode = context.GetMode(player)
			local isPvE = mode == "Zombies" or mode == "Campaign"
			local pvpEquipment = not isPvE and not rangePlayer(player)
			local query = RaycastParams.new()
			query.FilterType = Enum.RaycastFilterType.Exclude
			query.FilterDescendantsInstances = { character }
			local actor = {
				player = player,
				character = character,
				humanoid = humanoid,
				root = root,
				head = head,
				ray = query,
				getCamouflage = context.GetWeaponCamouflage,
				slots = { slot(weapons[1]), weapons[2] and slot(weapons[2]), slot(weapons[3]) },
				sequence = 0,
				reloadToken = 0,
				nextFireAt = now,
				nextActionAt = now,
				lastDamageAt = now,
				assistSources = {},
				lethalId = loadout.lethalId or "equipment.frag",
				tacticalId = loadout.tacticalId or "equipment.flashbang",
				lethalReady = pvpEquipment,
				tacticalReady = pvpEquipment and (loadout.tacticalId ~= "equipment.stim" or mode ~= "Hardcore"),
			}
			actors[player] = actor
			humanoid.MaxHealth = vitalStats(player)
			humanoid.Health = humanoid.MaxHealth
			character:SetAttribute("LethalId", actor.lethalId)
			character:SetAttribute("TacticalId", actor.tacticalId)
			local lethal = Arsenal.getEquipment(actor.lethalId)
			local tactical = Arsenal.getEquipment(actor.tacticalId)
			character:SetAttribute("LethalName", lethal and lethal.displayName or "Lethal")
			character:SetAttribute("TacticalName", tactical and tactical.displayName or "Tactical")
			if not isPvE then
				character:SetAttribute("LethalReady", actor.lethalReady)
				character:SetAttribute("TacticalReady", actor.tacticalReady)
			end
			character:SetAttribute("SecondaryAvailable", actor.slots[2] ~= false)
			applyLoadoutPerks(actor, loadout.perkIds)
			setReload(actor, false)
			equip(actor, 1)
			if not isPvE then
				character:SetAttribute("DeployedClassId", loadout.id)
			end

			local lastHealth = humanoid.Health
			humanoid.HealthChanged:Connect(function(newHealth)
				if newHealth < lastHealth then
					actor.lastDamageAt = clock()
					character:SetAttribute("DamagePulse", (character:GetAttribute("DamagePulse") or 0) + 1)
				end
				lastHealth = newHealth
			end)
			humanoid.Died:Connect(function()
				actor.sequence += 1
				cancelReload(actor)
				equipment.RemoveActor(actor)
			end)
		end
		connections[player] = player.CharacterAdded:Connect(addCharacter)
		if player.Character then
			task.spawn(addCharacter, player.Character)
		end
	end

	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(function(player)
		if connections[player] then
			connections[player]:Disconnect()
			connections[player] = nil
		end
		local actor = actors[player]
		if actor then
			equipment.RemoveActor(actor)
			actors[player] = nil
		end
		for _, other in pairs(actors) do
			other.assistSources[player] = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		track(player)
	end

	context.CombatRemote.OnServerEvent:Connect(function(player, action, value)
		local actor = actors[player]
		if not active(actor) or type(action) ~= "string" then
			return
		end
		local now = clock()
		local current = actor.slots[actor.slot]
		local weapon = current.weapon
		if now < actor.nextActionAt then
			return
		end

		if action == "Fire" then
			local look = unitAim(value)
			if not look or actor.reloading or now < actor.nextFireAt or movementBlocksFire(actor.character) then
				return
			end
			local burst = math.max(1, weapon.burstSize or 1)
			actor.nextFireAt = now + weapon.fireInterval * burst
			if not fireShot(actor, weapon, look) then
				return
			end
			if burst > 1 then
				local sequence = actor.sequence
				task.spawn(function()
					for _ = 2, burst do
						task.wait(weapon.fireInterval)
						if not active(actor) or actor.sequence ~= sequence or actor.reloading or movementBlocksFire(actor.character) then
							break
						end
						if not fireShot(actor, weapon, look) then
							break
						end
					end
				end)
			end
		elseif action == "Reload" then
			local unlimited = rangePlayer(player)
			if actor.reloading or current.ammo >= weapon.capacity or (not unlimited and current.reserve <= 0) then
				return
			end
			actor.reloadToken += 1
			actor.sequence += 1
			local token = actor.reloadToken
			local ratio = if actor.character:GetAttribute("perk.rapid-load") then 1 / 1.15 else 1
			local duration = weapon.reloadDuration * ratio
			setReload(actor, true, duration)
			task.delay(duration, function()
				if actor.reloadToken ~= token then
					return
				end
				setReload(actor, false)
				if active(actor) and unlimited == rangePlayer(player) then
					local missing = weapon.capacity - current.ammo
					local loaded = if unlimited then missing else math.min(missing, current.reserve)
					current.ammo += loaded
					if not unlimited then
						current.reserve -= loaded
					end
					publishAmmo(actor)
				end
			end)
		elseif action == "Slot" then
			if type(value) ~= "number" or value % 1 ~= 0 or value < 1 or value > #actor.slots
				or value == actor.slot or not actor.slots[value]
			then
				return
			end
			local swapDuration = if actor.character:GetAttribute("perk.quick-hands") then 0.22 / 1.15 else 0.22
			actor.nextActionAt = now + swapDuration / (actor.character:GetAttribute("AimScale") or 1)
			actor.character:SetAttribute("WeaponSwapStartAt", now)
			actor.character:SetAttribute("WeaponSwapFinishAt", actor.nextActionAt)
			equip(actor, value)
		elseif action == "Melee" then
			local look = unitAim(value)
			if not look or now < actor.nextFireAt then
				return
			end
			cancelReload(actor)
			actor.sequence += 1
			local melee = actor.slots[3].weapon
			actor.nextFireAt = now + melee.fireInterval
			fireShot(actor, melee, look)
		elseif action == "Lethal" or action == "Tactical" then
			if not context.IsActive(player) then
				local look = unitAim(value)
				if look and context.UsePvEEquipment and context.IsPvEPlayer and context.IsPvEPlayer(player)
					and context.UsePvEEquipment(player, action, look)
				then
					actor.nextActionAt = now + 0.28
					actor.sequence += 1
					offensiveAction(actor)
					equipmentCue(actor, action, if action == "Lethal" then actor.lethalId else actor.tacticalId)
				end
				return
			end
			local isLethal = action == "Lethal"
			local ready = (isLethal and actor.lethalReady) or (not isLethal and actor.tacticalReady)
			if not ready then
				return
			end
			local id = if isLethal then actor.lethalId else actor.tacticalId
			if equipment.Use(actor, id, unitAim(value)) then
				actor.nextActionAt = now + 0.28
				actor.sequence += 1
				if id ~= "equipment.stim" then
					offensiveAction(actor)
				end
				if isLethal then
					actor.lethalReady = false
				else
					actor.tacticalReady = false
				end
				actor.character:SetAttribute(action .. "Ready", false)
				equipmentCue(actor, action, id)
			end
		end
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(delta)
		elapsed += delta
		if elapsed < 0.2 then
			return
		end
		local now = clock()
		for _, actor in pairs(actors) do
			local _, delay, rate = vitalStats(actor.player)
			if context.GetMode(actor.player) == "Standard" and actor.character:GetAttribute("perk.recovery") then
				delay = math.min(4, delay)
			end
			if rate > 0 and delay and active(actor) then
				local healingTime = math.min(elapsed, now - actor.lastDamageAt - delay)
				local humanoid = actor.humanoid
				if healingTime > 0 and humanoid.Health < humanoid.MaxHealth then
					humanoid.Health = math.min(humanoid.Health + healingTime * rate, humanoid.MaxHealth)
				end
			end
		end
		equipment.ClearIfInactive()
		elapsed = 0
	end)
end

return CombatService
