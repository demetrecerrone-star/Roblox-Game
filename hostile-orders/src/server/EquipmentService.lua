local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WeaponPresentation = require(ReplicatedStorage:WaitForChild("HostileOrders"):WaitForChild("WeaponPresentation"))
local EquipmentService = {}

local COLOR_IMPACT = Color3.fromRGB(235, 171, 84)
local COLOR_TACTICAL = Color3.fromRGB(155, 190, 198)
local DECOY_DURATION = 6

local function effectPart(parent, name, position, size, color)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

local function effectOrb(parent, position, color, size, lifetime, transparency)
	local orb = effectPart(parent, "MatchEffect", position, Vector3.one * size, color)
	orb.Shape = Enum.PartType.Ball
	orb.Transparency = transparency or 0.45
	Debris:AddItem(orb, lifetime)
	return orb
end

local function equipmentProp(parent, id, position, decoyReports)
	local model = WeaponPresentation.BuildEquipment(id)
	if not model then
		return nil
	end
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			part.Anchored = true
		end
	end
	model:ScaleTo(2.4)
	model:PivotTo(CFrame.new(position))
	if decoyReports then
		model.Name = "MatchDecoy"
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		model:SetAttribute("DecoyReportPulse", 0)
	end
	model.Parent = parent
	return model
end

local function extendStatus(character, key, now, duration)
	character:SetAttribute(key, math.max(character:GetAttribute(key) or 0, now + duration))
end

function EquipmentService.Create(context, damage, getActor)
	local folder = Instance.new("Folder")
	folder.Name = "HostileOrdersEquipment"
	folder.Parent = Workspace
	local minesByPart = {}
	local mineByOwner = {}
	local effects = {}
	local service = {}

	local function sourceActive(actor)
		return actor.player.Character == actor.character
			and actor.humanoid.Health > 0
			and context.IsActive(actor.player)
	end

	local function targets(actor, position, radius, visitor)
		for _, player in Players:GetPlayers() do
			local target = getActor(player)
			if target and target ~= actor and context.IsActive(player) and context.CanDamage(actor.player, player)
				and target.humanoid.Health > 0 and player.Character == target.character
			then
				local displacement = target.root.Position - position
				local range = displacement.Magnitude
				if range <= radius then
					local trace = Workspace:Raycast(position, displacement, actor.ray)
					if not trace or trace.Instance:IsDescendantOf(target.character) then
						visitor(target, range / radius)
					end
				end
			end
		end
	end

	function service.Blast(actor, position, radius, amount, id)
		effectOrb(folder, position, COLOR_IMPACT, radius * 0.55, 0.16)
		targets(actor, position, radius, function(target, ratio)
			local resistance = target.character:GetAttribute("perk.fortitude") and 0.85 or 1
			damage(actor, target, amount * (1 - ratio) * resistance, id)
		end)
	end

	local function remember(part, actor, persistsAfterDeath)
		effects[part] = { actor = actor, survivesDeath = persistsAfterDeath }
		part.Destroying:Once(function()
			effects[part] = nil
		end)
	end

	local function clearMine(entry)
		if not entry or minesByPart[entry.part] ~= entry then
			return
		end
		minesByPart[entry.part] = nil
		mineByOwner[entry.actor.player] = nil
		entry.model:Destroy()
	end

	function service.HitProp(part)
		if not part then
			return false
		end
		local mine = minesByPart[part]
		if mine then
			clearMine(mine)
			return true
		end
		return false
	end

	function service.RemoveActor(actor)
		clearMine(mineByOwner[actor.player])
		for part, entry in pairs(effects) do
			if entry.actor == actor and not entry.survivesDeath then
				part:Destroy()
			end
		end
	end

	function service.ClearIfInactive()
		for _, entry in pairs(minesByPart) do
			if not sourceActive(entry.actor) then
				clearMine(entry)
			end
		end
		for part, entry in pairs(effects) do
			if not context.IsActive(entry.actor.player) then
				part:Destroy()
			end
		end
	end

	local function addMine(actor, position)
		clearMine(mineByOwner[actor.player])
		local model = equipmentProp(folder, "equipment.proximity-mine", position)
		model.Name = "ProximityMine"
		local part = model.PrimaryPart
		part.CanQuery = true
		local entry = { part = part, model = model, actor = actor, readyAt = Workspace:GetServerTimeNow() + 0.6 }
		minesByPart[part] = entry
		mineByOwner[actor.player] = entry
		task.spawn(function()
			while minesByPart[part] == entry and sourceActive(actor) do
				local now = Workspace:GetServerTimeNow()
				local triggered = false
				targets(actor, position + Vector3.yAxis * 0.15, 24, function(target, ratio)
					if target.player.Team ~= actor.player.Team and target.character:GetAttribute("perk.field-awareness") then
						extendStatus(target.character, "EquipmentWarningUntil", now, 0.3)
					end
					if ratio < 0.25 and now >= entry.readyAt then
						triggered = true
					end
				end)
				if triggered then
					clearMine(entry)
					service.Blast(actor, position + Vector3.yAxis * 0.15, 9, 80, "equipment.proximity-mine")
					break
				end
				task.wait(0.15)
			end
			clearMine(entry)
		end)
	end

	local function statusDuration(target, base, mode)
		if target.character:GetAttribute("perk.clear-head") then
			base *= 0.75
		end
		if mode == "Hardcore" and target.character:GetAttribute("perk.recovery") then
			base *= 0.90
		end
		return base
	end

	local function heal(actor)
		local damageStamp = actor.lastDamageAt
		task.spawn(function()
			for _ = 1, 8 do
				task.wait(0.25)
				if not sourceActive(actor) or actor.lastDamageAt ~= damageStamp then
					break
				end
				local humanoid = actor.humanoid
				humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + 35 / 8)
			end
		end)
	end

	local function thrownPosition(actor, look, reach, floorOnly)
		local origin = actor.head.Position
		local hit = Workspace:Raycast(origin, look * reach, actor.ray)
		local position = hit and hit.Position + hit.Normal * 0.25 or origin + look * reach
		if floorOnly or not hit then
			local floor = Workspace:Raycast(position + Vector3.yAxis * 2, -Vector3.yAxis * 14, actor.ray)
			if floor and floor.Normal.Y > 0.5 then
				return floor.Position + Vector3.yAxis * 0.22
			end
			if floorOnly then
				return nil
			end
		end
		return position
	end

	function service.Use(actor, id, look)
		if id == "equipment.stim" then
			if context.GetMode() == "Hardcore" or actor.humanoid.Health >= actor.humanoid.MaxHealth then
				return false
			end
			heal(actor)
			return true
		end
		if not look then
			return false
		end
		if id == "equipment.throwing-knife" then
			local hit = Workspace:Raycast(actor.head.Position, look * 68, actor.ray)
			if hit then
				for _, player in Players:GetPlayers() do
					local target = getActor(player)
					if target and hit.Instance:IsDescendantOf(target.character) then
						damage(actor, target, 100, id)
						break
					end
				end
				effectOrb(folder, hit.Position, COLOR_IMPACT, 0.6, 0.15)
			end
			return true
		end
		if id == "equipment.proximity-mine" then
			local position = thrownPosition(actor, look, 6, true)
			if not position then
				return false
			end
			addMine(actor, position)
			return true
		end

		local position = thrownPosition(actor, look, 26, false)
		local marker = equipmentProp(folder, id, position)
		if not marker then
			return false
		end
		remember(marker, actor, true)
		Debris:AddItem(marker, 1.1)
		task.delay(0.55, function()
			if not marker.Parent or not sourceActive(actor) then
				return
			end
			marker:Destroy()
			local now = Workspace:GetServerTimeNow()
			local mode = context.GetMode()
			if id == "equipment.frag" then
				service.Blast(actor, position, 12, 100, id)
			elseif id == "equipment.sticky" then
				service.Blast(actor, position, 9, 100, id)
			elseif id == "equipment.incendiary" then
				local haze = effectOrb(folder, position, COLOR_IMPACT, 10, 3, 0.8)
				remember(haze, actor, false)
				task.spawn(function()
					for pulse = 1, 6 do
						if not sourceActive(actor) or not haze.Parent then
							break
						end
						local at = Workspace:GetServerTimeNow()
						targets(actor, position, 9, function(target)
							local duration = target.character:GetAttribute("perk.resilience") and 2.25 or 3
							local exposure = math.clamp(duration - (pulse - 1) * 0.5, 0, 0.5)
							if exposure > 0 and at - (target.lastIncendiaryAt or -math.huge) >= 0.48 then
								target.lastIncendiaryAt = at
								damage(actor, target, 25 * exposure, id)
							end
						end)
						task.wait(0.5)
					end
				end)
			elseif id == "equipment.flashbang" then
				effectOrb(folder, position, COLOR_TACTICAL, 5, 0.18)
				targets(actor, position, 19, function(target, ratio)
					extendStatus(target.character, "FlashUntil", now, statusDuration(target, 1.5 * (1 - ratio * 0.65), mode))
				end)
			elseif id == "equipment.stun" then
				effectOrb(folder, position, COLOR_TACTICAL, 5, 0.24)
				targets(actor, position, 16, function(target)
					extendStatus(target.character, "StunnedUntil", now, statusDuration(target, 2, mode))
				end)
			elseif id == "equipment.smoke" then
				local smokeSource = effectPart(folder, "SmokeSource", position, Vector3.one, COLOR_TACTICAL)
				smokeSource.Transparency = 1
				local smoke = Instance.new("Smoke")
				smoke.Color = Color3.fromRGB(97, 111, 114)
				smoke.Opacity = 0.8
				smoke.RiseVelocity = 0.5
				smoke.Size = 11
				smoke.Parent = smokeSource
				remember(smokeSource, actor, true)
				Debris:AddItem(smokeSource, 7)
			elseif id == "equipment.decoy" then
				local source = equipmentProp(folder, id, position, true)
				remember(source, actor, true)
				Debris:AddItem(source, DECOY_DURATION)
				local ends = now + DECOY_DURATION
				task.spawn(function()
					local duration = 0.36
					local reports = 0
					while source.Parent and context.IsActive(actor.player) and Workspace:GetServerTimeNow() < ends do
						reports += 1
						source:SetAttribute("DecoyReportAt", Workspace:GetServerTimeNow())
						source:SetAttribute("DecoyReportPulse", reports)
						local center = position + Vector3.yAxis * 0.75
						local streak = effectPart(folder, "DecoyTrace", center + look * 2.5, Vector3.new(0.045, 0.045, 5),
							Color3.fromRGB(241, 195, 126))
						streak.CFrame = CFrame.lookAt(streak.Position, streak.Position + look)
						streak.Transparency = 0.42
						Debris:AddItem(streak, 0.09)
						effectOrb(folder, center, COLOR_IMPACT, 0.66, 0.09, 0.54)
						task.wait(duration)
						duration = if duration == 0.36 then 0.71 else 0.36
					end
				end)
			end
		end)
		return true
	end
	return service
end

return EquipmentService
