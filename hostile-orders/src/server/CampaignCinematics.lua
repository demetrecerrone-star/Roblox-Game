-- Authored shots use local stage coordinates: across the landing, forward, height.
local Cinematics = {}

local function scene(name, blocking, establishing, drift, lens, coverage)
	return {
		name = name,
		blocking = blocking,
		establishing = establishing,
		drift = drift,
		lens = lens,
		coverage = coverage,
	}
end

local chapters = {
	{ -- Contract Day
		Opening = scene("Missing freight", {-0.8, 0, 3.1}, {-10, -14, 8.3}, {2.1, 1.6, -0.75}, 63,
			{"pair", "reverse", "speaker", "pair"}),
		Ending = scene("Withdrawal order", {1, 2, -3.1}, {10.5, -12, 6.8}, {-2, 1.2, -0.6}, 60,
			{"speaker", "reverse", "pair", "hold"}),
	},
	{ -- Empty Streets
		Opening = scene("Assembly plaza", {0.7, 1.6, -3.3}, {11, -12.5, 8.8}, {-1.6, 2.7, -0.95}, 66,
			{"pair", "speaker", "reverse"}),
		Ending = scene("Dispatch arcade", {-1.2, 1, 2.8}, {-8.9, -13.3, 7.4}, {1.25, 1.8, -0.6}, 59,
			{"speaker", "reverse", "pair", "hold"}),
	},
	{ -- Other Side
		Opening = scene("Courtyard orders", {-0.7, 2, -3.7}, {-10.2, -12, 8}, {1.6, 2.1, -0.55}, 64,
			{"speaker", "reverse", "pair"}),
		Ending = scene("The missing signature", {1.15, 1, 2.7}, {8.2, -10.6, 6.4}, {-1.5, 1, -0.25}, 57,
			{"pair", "reverse", "speaker"}),
	},
	{ -- Broken Signal
		Opening = scene("Instrument yard", {0.45, 1, 3.1}, {-8.4, -15, 9.2}, {1.7, 2.3, -0.95}, 67,
			{"pair", "reverse", "speaker"}),
		Ending = scene("One authorization", {0.8, 2, -2.9}, {9.1, -11.4, 6.7}, {-1.45, 1.5, -0.5}, 60,
			{"speaker", "reverse", "hold"}),
	},
	{ -- Iron Ledger
		Opening = scene("Witness handoff", {-0.85, 1, 3.6}, {-8.2, -12.3, 7.1}, {1.4, 1.3, -0.35}, 62,
			{"speaker", "pair", "reverse"}),
		Ending = scene("The ledger", {0.15, 2.1, -2.8}, {7.9, -11, 6.2}, {-1, 1.3, -0.3}, 57,
			{"pair", "reverse", "speaker", "hold"}),
	},
	{ -- No Safe Contract
		Opening = scene("Ridge approach", {0.7, 1.3, -3.4}, {10.9, -15.1, 9.5}, {-2.6, 2.6, -1.2}, 67,
			{"speaker", "reverse", "pair", "speaker"}),
		Ending = scene("The omitted program", {-0.7, 2.8, 3.3}, {-10.4, -11.6, 7.9}, {2.3, 1.2, -0.75}, 62,
			{"speaker", "reverse", "pair"}),
	},
	{ -- Ceasefire
		Opening = scene("Neutral platform", {-0.35, 1.8, 3.8}, {-10.5, -13.5, 7.6}, {2.2, 1.9, -0.42}, 64,
			{"pair", "reverse", "speaker", "hold"}),
		Ending = scene("Shared evidence", {1, 2.5, -3.2}, {10.1, -12.8, 6.9}, {-1.8, 1.75, -0.35}, 61,
			{"pair", "reverse", "speaker", "hold"}),
	},
	{ -- Missing Witness
		Opening = scene("Quiet reception", {-1.15, 1.4, 2.9}, {-9.2, -11.9, 6.85}, {1.4, 1.8, -0.4}, 60,
			{"speaker", "pair", "reverse"}),
		Ending = scene("Mercer's warning", {0.95, 2.2, -3.5}, {7.6, -11.3, 6.6}, {-1.16, 1.6, -0.35}, 58,
			{"speaker", "pair", "reverse", "hold"}),
	},
	{ -- Paper Trail
		Opening = scene("Closing archive", {0.85, 1.5, -3.45}, {9.7, -14.5, 8.2}, {-1.7, 2.3, -0.75}, 65,
			{"pair", "reverse", "speaker"}),
		Ending = scene("Verified copy", {-0.8, 2.6, 3.05}, {-7.8, -11.7, 7.1}, {1.1, 1.6, -0.5}, 61,
			{"speaker", "reverse", "speaker", "pair"}),
	},
	{ -- Last Broadcast
		Opening = scene("Coastal station", {-0.6, 1.9, 3.55}, {-11.3, -14, 9.6}, {2.4, 2.35, -1.05}, 67,
			{"pair", "reverse", "speaker"}),
		Ending = scene("Transmission receipt", {0.9, 1.3, -3.25}, {10.55, -13.8, 8.25}, {-2.1, 1.6, -0.55}, 63,
			{"speaker", "reverse", "pair", "hold"}),
	},
	{ -- Chain of Command
		Opening = scene("Witness pavilion", {0.75, 2.2, -3.2}, {11.1, -13.2, 8.35}, {-2, 2.05, -0.8}, 64,
			{"speaker", "reverse", "pair"}),
		Ending = scene("Graves's testimony", {-0.8, 2.4, 3.05}, {-8.8, -11.9, 7}, {1.65, 1.78, -0.45}, 59,
			{"speaker", "reverse", "speaker", "hold"}),
	},
	{ -- Hostile Orders
		Opening = scene("Executive atrium", {-0.65, 2.5, 3.55}, {-11.4, -13, 9.7}, {2.25, 1.9, -1.35}, 68,
			{"speaker", "pair", "reverse"}),
		Ending = scene("Executive chamber", {0.45, 3.1, -3.15}, {11.35, -14.3, 9.1}, {-2.1, 2.04, -1.15}, 66,
			{"speaker", "reverse", "pair", "speaker", "epilogue"}),
	},
}

local function vector(side, ahead, height)
	return {side, ahead, height}
end

local function shift(value, offset)
	return vector(value[1] + offset[1], value[2] + offset[2], value[3] + offset[3])
end

local function castFor(operator, lines, placement)
	local names = {operator}
	for _, line in lines do
		if not table.find(names, line.speaker) then
			table.insert(names, line.speaker)
		end
	end

	local gap = placement[3]
	local spots = {
		{gap, 0}, {-gap, 0.45}, {-gap * 0.35, 3.5}, {gap * 0.8, 4.45}, {gap * 1.4, 2.8},
	}
	local cast, byName = {}, {}
	for index, name in names do
		local spot = spots[index]
		local record = {
			name = name,
			stand = vector(placement[1] + spot[1], placement[2] + spot[2], 0),
			facing = vector(placement[1] - math.sign(spot[1]) * 1.7, placement[2] - 4.6, 0),
		}
		cast[index] = record
		byName[name] = record
	end
	return cast, byName
end

local function coverage(shotType, speaker, definition, group)
	local point = speaker.stand
	local side = if point[1] < group[1] then -1 else 1
	if shotType == "pair" then
		local position = vector(group[1] + side * 6.5, group[2] - 11.25, 5.65)
		return position, shift(position, vector(-side * 0.8, 1.2, -0.18)), group, 57
	elseif shotType == "reverse" then
		local focus = shift(point, vector(0, 0, 3.8))
		local position = vector(point[1] - side * 4.1, point[2] - 7.7, 4.45)
		return position, shift(position, vector(side * 0.65, 0.8, -0.07)), focus, 49
	elseif shotType == "hold" then
		local position = vector(group[1] + side * 4.3, group[2] - 10.5, 4.7)
		return position, position, group, 56
	elseif shotType == "epilogue" then
		local position = vector(group[1] - 6.5, group[2] - 14.6, 8.6)
		return position, shift(position, vector(0, -0.95, 0.52)), group, definition.lens
	end

	local focus = shift(point, vector(0, 0, 3.85))
	local position = vector(point[1] + side * 3.3, point[2] - 7.3, 4.75)
	return position, shift(position, vector(-side * 0.55, 0.85, -0.15)), focus, 47
end

function Cinematics.build(number, phase, operator, lines)
	local definition = chapters[number][phase]
	assert(#lines == #definition.coverage, "Campaign scene must cover every authored line")
	local cast, byName = castFor(operator, lines, definition.blocking)
	local group = vector(definition.blocking[1], definition.blocking[2] + 1.5, 3.1)
	local establishing = definition.establishing
	local shots = {
		{
			from = establishing,
			to = shift(establishing, definition.drift),
			focus = group,
			fov = definition.lens,
			duration = if phase == "Opening" and number ~= 1 then 2.55 else 2.2,
		},
	}
	for index, line in lines do
		local shotType = definition.coverage[index]
		local from, to, focus, fov = coverage(shotType, byName[line.speaker], definition, group)
		shots[index + 1] = {
			from = from,
			to = to,
			focus = focus,
			fov = fov,
			duration = math.clamp(#line.text / 14.5 + 0.4, 2.75, 6.25),
			text = line.text,
			speaker = line.speaker,
		}
	end
	return {
		name = definition.name,
		cast = cast,
		shots = shots,
		comfort = {position = vector(group[1], group[2] - 13.35, 6.15), focus = group},
	}
end

return table.freeze(Cinematics)
