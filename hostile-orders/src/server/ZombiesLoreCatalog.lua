local Catalog = require(
	if script then game:GetService("ReplicatedStorage"):WaitForChild("HostileOrders"):WaitForChild("ZombiesCatalog")
		else "../shared/ZombiesCatalog"
)

local Lore = {}

local mapText = {
	quarantine_zero = {
		summary = "Quarantine Zero's staff documented an incident before the official notice reached them. Their copies track the missing people and carry the first warning that the other sites may have gone quiet.",
		records = {
			{
				id = "intake",
				source = "Ward intake log  •  Registrar D. Sato",
				body = "Fourteen people came through reception before the doors were closed. The transfer slip lists only eleven. I kept the other names on this copy because their families are going to ask where they went. Two people from Harrow and a Rookwell driver stayed to carry the ward radios to the courtyard. Whoever comes after us, count everybody.",
			},
			{
				id = "incident",
				source = "Administration file  •  Dr. Ellis Mercer",
				body = "The public notice was already in the printer tray when the annex alarm sounded. It called the overnight transfer routine. The ward log and the generator report disagree with that account. Keep the names, the times and the original signatures together. A summary without those records can be rewritten as easily as the notice was.",
			},
			{
				id = "containment",
				source = "Annex dispatch  •  Vega",
				body = "The courtyard team got clear. I confirmed the last call from the ward, but the other sites are no longer answering us. Dead Freight had our next transport and Silent Ridge carried the relay. Archive this copy before leaving the hospital. If either station answers again, tell them Quarantine Zero kept its own record.",
			},
		},
	},
	dead_freight = {
		summary = "The three freight manifests trace the same cargo under different authorizations. Port staff preserved the originals and recorded who had already left when the storm cut communications.",
		records = {
			{
				id = "inbound",
				source = "Customs arrival copy  •  Clerk I. Ortega",
				body = "The morning intake sheet calls the load hospital returns. Quarantine Zero called ten minutes later and said their outbound shipment never left the annex. I asked the dispatch office to check both files. They sent a corrected cover page with the same lot number and nobody's name. I put the first sheet under the counter instead of sending it back.",
			},
			{
				id = "transfer",
				source = "Warehouse transfer copy  •  Shift lead N. Wynn",
				body = "The dock crew matched the lot against the paper ledger. Its authorization had changed while it was sitting in the same bay. Our afternoon dispatcher was told that a contractor would explain the change. No contractor came. We signed the original manifest together and left a copy beside the warehouse clock for the next shift.",
			},
			{
				id = "departure",
				source = "Control building archive  •  Dockmaster A. Reyes",
				body = "The last evacuation roster includes the entire crew from the south pier. Some of the families are still waiting for our call. If you restore the terminal, send the original manifests along with the roster. A seal marked received tells us where the shipment went. The names on the back tell us who was left to account for it.",
			},
		},
	},
	silent_ridge = {
		summary = "The relay transcripts establish the order in which the sites lost contact. The last broadcast identifies the archive as the record both factions agreed to preserve.",
		records = {
			{
				id = "relay",
				source = "Relay transcript  •  Operator R. Hayes",
				body = "The first break in the recording came from the hospital. Dead Freight called after that to confirm an evacuation, then its channel went quiet too. The central office wanted us to mark the gaps as weather interference. The weather was getting worse, but the calls stopped before the storm reached the ridge. I left both times in the log.",
			},
			{
				id = "shift",
				source = "Shift recorder  •  Technician M. Bell",
				body = "The relief team arrived wearing two different patches. Neither crew had orders that agreed with the other. They compared notes at the utility door and decided the people on the ridge couldn't wait through another review. We kept the recorder running so anyone who followed would know who stayed and who took the last vehicle out.",
			},
			{
				id = "broadcast",
				source = "Emergency broadcast transcript  •  Sable",
				body = "This is Silent Ridge. Quarantine Zero, Dead Freight, can you hear me? Everyone who can leave the ridge is on the south road. There is a complete copy of the hospital logs, the freight manifests and the relay recording at this terminal. Rookwell and Harrow both witnessed this transmission. Leave our names on it.",
			},
		},
	},
}

local function bundle(map, evidence, unlocked)
	local text = mapText[map.id]
	local result = { mapId = map.id, title = map.name, unlocked = unlocked, records = {} }
	if unlocked then
		result.summary = text.summary
	end
	for index, title in map.records do
		if unlocked or (evidence and evidence[index]) then
			local record = text.records[index]
			table.insert(result.records, {
				id = map.id .. "." .. record.id,
				title = title,
				source = record.source,
				body = record.body,
			})
		end
	end
	return result
end

function Lore.progress(session)
	if session.questComplete then
		return "Complete", "Investigation complete"
	end
	if session.questGoalRound then
		return "Defend", "Survive through wave " .. session.questGoalRound .. " to secure the evidence"
	end
	if not session.zones[session.map.powerZone] then
		return "Access", "Reach " .. session.map.zones[session.map.powerZone] .. " to restore power"
	end
	if not session.powered then
		local count = 0
		for index in session.map.powerInteractions do
			if session.powerInteractions[index] then
				count += 1
			end
		end
		return "Power", string.format("Restore facility power   •   %d/%d stations", count, #session.map.powerInteractions)
	end
	if session.questRecordCount < #session.map.records then
		return "Records", string.format("Recover the field records   •   %d/%d", session.questRecordCount, #session.map.records)
	end
	return "Transmit", session.map.objective .. " at the Evidence Terminal"
end

function Lore.field(session)
	local stage, hint = Lore.progress(session)
	return {
		mode = "field",
		sessionId = session.id,
		stage = stage,
		hint = hint,
		maps = { bundle(session.map, session.questRecords, session.questComplete == true) },
	}
end

function Lore.archive(zombiesRecords)
	local result = { mode = "archive", maps = {} }
	for _, map in Catalog.Maps do
		local record = type(zombiesRecords) == "table" and zombiesRecords[map.id]
		local unlocked = type(record) == "table" and record.questComplete == true
		table.insert(result.maps, bundle(map, nil, unlocked))
	end
	return result
end

return table.freeze(Lore)
