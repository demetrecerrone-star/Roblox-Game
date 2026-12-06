local Catalog = require("../src/shared/CampaignCatalog")
local Layouts = require("../src/server/CampaignLayouts")

local themes, footprints, zoneNames = {}, {}, {}
local function near(actual, expected)
	assert(math.abs(actual - expected) < 0.001, ("expected %s, got %s"):format(expected, actual))
end

local function checkZone(layout, zone)
	local entryX, entryY, entryZ = Layouts.anchor(zone, 0, -zone.forwardSize / 2 + 6.5, 3.5)
	near(entryY, zone.y + 3.5)
	assert(Layouts.contains(layout, entryX, entryZ, 0))
	for _, side in {-10.8, 0, 10.8} do
		for _, ahead in {-9, 11, zone.forwardSize / 2 - 8} do
			local x, y, z = Layouts.anchor(zone, side, ahead, 1.15)
			assert(Layouts.contains(layout, x, z, 0), "An interaction anchor is off the landing")
			assert(math.abs(x - zone.x) <= zone.width / 2 - 2)
			assert(math.abs(z - zone.z) <= zone.depth / 2 - 2)
			near(y, zone.y + 1.15)
		end
	end

	assert(math.abs(zone.x) + zone.width / 2 + 15 < Layouts.SlotSpacing / 2)
	assert(not zoneNames[zone.name], "Zone names should be unique wayfinding landmarks")
	zoneNames[zone.name] = true
end

local slopesFound = 0
local turnsFound = 0
for missionNumber, mission in Catalog.Missions do
	local layout = assert(Layouts.get(missionNumber))
	assert(#layout.zones == #mission.objectives and #layout.legs == #layout.path - 1)
	assert(not themes[layout.theme], "Each mission needs a distinct palette")
	themes[layout.theme] = true

	local coordinates = {}
	for _, zone in layout.zones do
		checkZone(layout, zone)
		table.insert(coordinates, ("%s:%s:%s:%s:%s"):format(zone.x, zone.y, zone.z, zone.width, zone.depth))
	end
	local signature = table.concat(coordinates, " / ")
	assert(not footprints[signature], "Two chapters have the same route")
	footprints[signature] = true

	for index, leg in layout.legs do
		local rise = leg.by - leg.ay
		if rise ~= 0 then
			slopesFound += 1
		end
		assert(math.abs(rise) / leg.flatLength <= 0.32)
		for step = 0, 10 do
			local percent = step / 10
			local x = leg.ax + (leg.bx - leg.ax) * percent
			local z = leg.az + (leg.bz - leg.az) * percent
			assert(Layouts.contains(layout, x, z, 0), "The corridor disconnects between landings")
		end
		for _, lateral in {-5, 5} do
			assert(Layouts.contains(layout, (leg.ax + leg.bx) / 2 - leg.dz * lateral,
				(leg.az + leg.bz) / 2 + leg.dx * lateral, 0))
		end
		local nextLeg = layout.legs[index + 1]
		if nextLeg and (leg.dx ~= nextLeg.dx or leg.dz ~= nextLeg.dz) then
			turnsFound += 1
		end
	end
	assert(not Layouts.contains(layout, 500, 500, 0), "Out-of-route space must not be classified as safe")
end

assert(slopesFound >= 12 and turnsFound >= 18)
print("Campaign layouts passed 48 stage footprints, distinct route and palette checks, safe anchors, and all corridor connections.")
