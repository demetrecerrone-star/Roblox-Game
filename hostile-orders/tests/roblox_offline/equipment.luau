local fs = require('@lune/fs')
local luau = require('@lune/luau')
local roblox = require('@lune/roblox')
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local now = 100
local schedule = {}
local function later(delay, callback)
	table.insert(schedule, { time = now + delay, callback = callback })
end
local function step(duration)
	local finish = now + duration
	while true do
		local index
		for i, work in schedule do
			if work.time <= finish and (not index or work.time < schedule[index].time) then index = i end
		end
		if not index then break end
		local work = table.remove(schedule, index)
		now = work.time
		work.callback()
	end
	now = finish
end
local function resume(thread)
	local ok, delay = coroutine.resume(thread)
	assert(ok, delay)
	if coroutine.status(thread) == 'suspended' then later(delay, function() resume(thread) end) end
end
local instances = {}
local function instance(class)
	local attrs, destroyCalls = {}, {}
	local part = { ClassName = class, Parent = true, Destroying = {
		Once = function(_, callback) table.insert(destroyCalls, callback) end,
	} }
	function part:GetAttribute(key) return attrs[key] end
	function part:SetAttribute(key, value) attrs[key] = value end
	function part:GetChildren() return self.PrimaryPart and { self.PrimaryPart } or {} end
	function part:IsA(kind) return kind == class or kind == 'BasePart' and class == 'Part' end
	function part:ScaleTo() end
	function part:PivotTo(frame) self.Pivot = frame end
	function part:Destroy()
		if not self.Parent then return end
		self.Parent = nil
		for _, callback in destroyCalls do callback() end
		table.clear(destroyCalls)
	end
	table.insert(instances, part)
	return part
end
local livePlayers = {}
local function actor(team, position, activity)
	local character = instance('Model')
	local player = { Character = character, Team = team, activity = activity or 'match' }
	local record = { player = player, character = character, head = { Position = position }, root = { Position = position },
		humanoid = { Health = 100, MaxHealth = 100 }, lastDamageAt = now }
	player.actor = record
	table.insert(livePlayers, player)
	return record
end
local thrower = actor('Rookwell', Vector3.zero)
local enemy = actor('Harrow', -Vector3.zAxis * 26)
local clearHead = actor('Harrow', -Vector3.zAxis * 26)
clearHead.character:SetAttribute('perk.clear-head', true)
local teammate = actor('Rookwell', -Vector3.zAxis * 26)
local range = actor('Harrow', -Vector3.zAxis * 26, 'range')
local zombie = actor('Harrow', -Vector3.zAxis * 26, 'zombies')
local world = { GetServerTimeNow = function() return now end }
function world:Raycast(origin, displacement)
	if self.floor and displacement.Y < -10 then
		return { Position = Vector3.new(origin.X, 0, origin.Z), Normal = Vector3.yAxis }
	end
	return nil
end
local presentation = { BuildEquipment = function()
	local model = instance('Model')
	model.PrimaryPart = instance('Part')
	model.PrimaryPart.Parent = model
	return model
end }
local services = {
	Debris = { AddItem = function(_, part, lifetime) later(lifetime, function() part:Destroy() end) end },
	Players = { GetPlayers = function() return livePlayers end },
	Workspace = world,
	ReplicatedStorage = { WaitForChild = function() return { WaitForChild = function() return presentation end } end },
}
local program = luau.load(fs.readFile('src/server/EquipmentService.lua'))
local globals = getfenv()
setfenv(program, setmetatable({
	game = { GetService = function(_, key) return assert(services[key], key) end },
	Instance = { new = instance },
	require = function(item) return item end,
	task = { delay = later, spawn = function(fn) resume(coroutine.create(fn)) end, wait = coroutine.yield },
}, { __index = function(_, key) return roblox[key] or globals[key] end }))
local mode = 'Standard'
local damage = {}
local equipment = program().Create({
	GetMode = function() return mode end,
	IsActive = function(player) return player.activity == 'match' end,
	CanDamage = function(a, b) return mode == 'Hardcore' or a.Team ~= b.Team end,
}, function(a, b, amount, id) table.insert(damage, { source = a, victim = b, amount = amount, id = id }) end,
function(player) return player.actor end)

assert(equipment.Use(thrower, 'equipment.flashbang', -Vector3.zAxis))
step(0.55)
assert(math.abs(enemy.character:GetAttribute('FlashUntil') - now - 1.5) < 0.001)
assert(math.abs(clearHead.character:GetAttribute('FlashUntil') - now - 1.125) < 0.001)
for _, a in { teammate, range, zombie } do assert(a.character:GetAttribute('FlashUntil') == nil) end
assert(equipment.Use(thrower, 'equipment.stun', -Vector3.zAxis))
step(0.55)
assert(math.abs(enemy.character:GetAttribute('StunnedUntil') - now - 2) < 0.001)
assert(math.abs(clearHead.character:GetAttribute('StunnedUntil') - now - 1.5) < 0.001)
for _, a in { teammate, range, zombie } do assert(a.character:GetAttribute('StunnedUntil') == nil) end
assert(#damage == 0)

mode = 'Hardcore'
teammate.character:SetAttribute('perk.recovery', true)
assert(equipment.Use(thrower, 'equipment.stun', -Vector3.zAxis))
step(0.55)
assert(math.abs(teammate.character:GetAttribute('StunnedUntil') - now - 1.8) < 0.001)
thrower.humanoid.Health = 50
assert(not equipment.Use(thrower, 'equipment.stim'))
mode = 'Standard'
assert(equipment.Use(thrower, 'equipment.stim'))
step(1)
assert(thrower.humanoid.Health == 67.5)
thrower.lastDamageAt = now
step(1)
assert(thrower.humanoid.Health == 67.5, 'Damage did not stop Stim healing')

local useAt = now
assert(equipment.Use(thrower, 'equipment.decoy', -Vector3.zAxis))
step(0.55)
local decoy
for _, model in instances do if model.Name == 'MatchDecoy' then decoy = model end end
assert(decoy and decoy:GetAttribute('DecoyReportPulse') == 1)
assert(math.abs(decoy:GetAttribute('DecoyReportAt') - useAt - 0.55) < 0.001)
step(5.85)
local last = decoy:GetAttribute('DecoyReportPulse')
assert(decoy.Parent and last > 1 and decoy:GetAttribute('DecoyReportAt') < useAt + 6.55)
step(0.62)
assert(not decoy.Parent and decoy:GetAttribute('DecoyReportPulse') == last and #damage == 0)
print('Equipment runtime passed flash/stun duration and perk interactions, mode isolation, Hardcore Stim restriction, interrupted healing, and harmless timed decoy reports')
