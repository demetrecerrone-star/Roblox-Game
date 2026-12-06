-- Local coordinates describe fictional game spaces. Y is the walking surface at each landing.
local Layouts = {}
Layouts.SlotSpacing = 480
Layouts.PathWidth = 14

local function zone(name, style, x, y, z, width, depth)
	return {name = name, style = style, x = x, y = y, z = z, width = width, depth = depth, gates = {}}
end

local function turn(x, y, z)
	return {x = x, y = y, z = z, width = 18, depth = 18, gates = {}}
end

local definitions = {
	{
		theme = "Harbor",
		zones = {
			zone("Dockside Training", "freight", 0, 0, 0, 62, 46),
			zone("Freight Stacks", "freight", 0, 0, 81, 52, 60),
			zone("Dispatch Office", "office", 79, 0, 81, 48, 50),
			zone("East Wharf", "dock", 79, 3, 164, 70, 52),
		},
	},
	{
		theme = "Downtown",
		zones = {
			zone("Assembly Plaza", "plaza", 0, 0, 0, 68, 62),
			zone("Lantern Avenue", "street", 88, 0, 0, 48, 64),
			zone("Evacuation Court", "street", 88, 0, 83, 68, 44),
			zone("Dispatch Arcade", "office", 0, 3, 83, 50, 52),
		},
	},
	{
		theme = "Desert",
		zones = {
			zone("Relay Courtyard", "desert", 0, 0, 0, 60, 48),
			zone("Departure Terrace", "desert", 0, 5, 82, 56, 48),
			zone("Contract Annex", "archive", -85, 8, 82, 48, 48),
			zone("Supervisor Court", "desert", -85, 8, 166, 74, 58),
		},
	},
	{
		theme = "Relay",
		zones = {
			zone("Instrument Yard", "relay", 0, 0, 0, 56, 52),
			zone("Signal Platform", "relay", 83, 5, 47, 62, 52),
			zone("Relay Defense Court", "relay", 83, 9, 139, 70, 64),
			zone("Signal Archive", "archive", 164, 9, 139, 48, 44),
		},
		turns = { {turn(83, 5, 0)} },
	},
	{
		theme = "Foundry",
		zones = {
			zone("Ledger Offices", "office", 0, 0, 0, 52, 44),
			zone("Witness Waiting Area", "office", -79, 0, 0, 50, 50),
			zone("Foundry Atrium", "foundry", -79, 0, 82, 66, 60),
			zone("Payments Archive", "archive", -169, 3, 82, 50, 48),
		},
	},
	{
		theme = "Mountain",
		zones = {
			zone("Ridge Approach", "mountain", 0, 0, 0, 56, 46),
			zone("Shelter Gallery", "mountain", 0, 9, 92, 48, 52),
			zone("Incident Archive", "archive", 94, 18, 92, 54, 50),
			zone("Upper Lookout", "mountain", 94, 19, 179, 64, 48),
		},
	},
	{
		theme = "Transit",
		zones = {
			zone("Arrival Lobby", "transit", 0, 0, 0, 70, 52),
			zone("Ticket Exchange", "office", 0, 0, -87, 54, 48),
			zone("Passenger Platform", "transit", 0, 4, -177, 66, 52),
			zone("Departure Bay", "transit", 88, 4, -177, 50, 56),
		},
	},
	{
		theme = "Research",
		zones = {
			zone("Visitors' Reception", "clinic", 0, 0, 0, 58, 50),
			zone("Evacuation Walk", "clinic", 84, 0, 0, 64, 64),
			zone("Incident Records", "archive", 84, 0, 86, 48, 50),
			zone("Quiet Room", "clinic", 171, 4, 86, 52, 48),
		},
	},
	{
		theme = "Archive",
		zones = {
			zone("Authorization Stacks", "archive", 0, 0, 0, 70, 60),
			zone("Verification Gallery", "office", -87, 4, 0, 52, 48),
			zone("Archive Vault", "archive", -87, 8, -88, 62, 52),
			zone("Delivery Ramp", "dock", 0, 8, -88, 48, 48),
		},
	},
	{
		theme = "Coast",
		zones = {
			zone("Coastal Station", "dock", 0, 0, 0, 62, 50),
			zone("Broadcast Gallery", "relay", 0, 5, 93, 54, 54),
			zone("Receipt Pavilion", "dock", 89, 7, 93, 52, 52),
			zone("Shore Lookout", "coast", 89, 14, 184, 70, 48),
		},
	},
	{
		theme = "Campus",
		zones = {
			zone("Witness Pavilion", "plaza", 0, 0, 0, 64, 52),
			zone("Operations Record Wing", "archive", 87, 4, 0, 54, 46),
			zone("Central Courtyard", "plaza", 87, 4, -89, 68, 62),
			zone("Conference Walk", "office", -6, 8, -89, 58, 50),
		},
	},
	{
		theme = "Executive",
		zones = {
			zone("Executive Atrium", "executive", 0, 0, 0, 70, 58),
			zone("Witness Gallery", "executive", 0, 4, 86, 60, 50),
			zone("Final Assembly Court", "executive", -97, 9, 86, 78, 68),
			zone("Executive Chamber", "executive", -97, 12, 179, 66, 58),
		},
	},
}

local function heading(a, b)
	local dx = math.sign(b.x - a.x)
	local dz = math.sign(b.z - a.z)
	assert(math.abs(dx) + math.abs(dz) == 1, "Campaign paths must join along a single axis")
	return dx, dz
end

local function gateKey(dx, dz)
	return if dx ~= 0 then (if dx > 0 then "East" else "West") else (if dz > 0 then "South" else "North")
end

local function makeLeg(a, b)
	local dx, dz = heading(a, b)
	local extentA = (if dx ~= 0 then a.width else a.depth) / 2
	local extentB = (if dx ~= 0 then b.width else b.depth) / 2
	a.gates[gateKey(dx, dz)] = true
	b.gates[gateKey(-dx, -dz)] = true
	local ax, az = a.x + extentA * dx, a.z + extentA * dz
	local bx, bz = b.x - extentB * dx, b.z - extentB * dz
	local flatLength = (bx - ax) * dx + (bz - az) * dz
	assert(flatLength >= 8, "Campaign landings overlap or leave an undersized connector")
	assert(math.abs(b.y - a.y) / flatLength <= 0.32, "Campaign route slope exceeds its traversal limit")
	return table.freeze({ax = ax, ay = a.y, az = az, bx = bx, by = b.y, bz = bz, dx = dx, dz = dz, flatLength = flatLength})
end

for number, definition in definitions do
	local path = {definition.zones[1]}
	for index = 1, 3 do
		local turns = definition.turns and definition.turns[index]
		for _, landing in turns or {} do
			table.insert(path, landing)
		end
		table.insert(path, definition.zones[index + 1])
	end

	local legs = {}
	local minY = math.huge
	for index, node in path do
		if index > 1 then
			local previous = path[index - 1]
			node.dx, node.dz = heading(previous, node)
			legs[index - 1] = makeLeg(previous, node)
		else
			node.dx, node.dz = heading(node, path[index + 1])
		end
		node.forwardSize = if node.dx ~= 0 then node.width else node.depth
		node.sideSize = if node.dx ~= 0 then node.depth else node.width
		if path[index + 1] then
			node.exitDx, node.exitDz = heading(node, path[index + 1])
		end
		minY = math.min(minY, node.y)
	end

	for _, node in path do
		table.freeze(node.gates)
		table.freeze(node)
	end
	definitions[number] = table.freeze({
		theme = definition.theme,
		zones = table.freeze(definition.zones),
		path = table.freeze(path),
		legs = table.freeze(legs),
		minY = minY,
	})
end

function Layouts.get(number)
	return definitions[number]
end

function Layouts.anchor(zoneDefinition, side, forward, height)
	return zoneDefinition.x - zoneDefinition.dz * side + zoneDefinition.dx * forward,
		zoneDefinition.y + height,
		zoneDefinition.z + zoneDefinition.dx * side + zoneDefinition.dz * forward
end

function Layouts.hasSideGate(zoneDefinition, side)
	return zoneDefinition.gates[gateKey(-zoneDefinition.dz * side, zoneDefinition.dx * side)] == true
end

function Layouts.contains(layout, x, z, margin)
	for _, node in layout.path do
		if math.abs(x - node.x) <= node.width / 2 + margin and math.abs(z - node.z) <= node.depth / 2 + margin then
			return true
		end
	end
	local half = Layouts.PathWidth / 2
	for _, leg in layout.legs do
		local longitudinal = (x - leg.ax) * leg.dx + (z - leg.az) * leg.dz
		local lateral = (z - leg.az) * leg.dx - (x - leg.ax) * leg.dz
		if longitudinal >= -margin and longitudinal <= leg.flatLength + margin and math.abs(lateral) <= half + margin then
			return true
		end
	end
	return false
end

return table.freeze(Layouts)
