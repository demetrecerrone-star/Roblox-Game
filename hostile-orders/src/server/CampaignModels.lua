local Placement = require(script.Parent.RobloxModelPlacement)

local Models = { place = Placement.place }

-- These are the props used by the objective, indexed by its saved mission and step.
local objectiveModels = {
	M1 = { "CampaignCargoCrate", "CampaignFreightConsole", "CampaignDispatchRecord", "Vega" },
	M2 = { "CampaignStreetLamp", "Evacuee", nil, "CampaignWorkstation" },
	M3 = { "CampaignRelayDish", nil, "CampaignBriefcase", "Graves" },
	M4 = { "CampaignFreightConsole", "CampaignRelayDish", "CampaignFreightConsole", "CampaignWorkstation" },
	M5 = { "CampaignDispatchRecord", "Witness", nil, "CampaignFilingCabinet" },
	M6 = { "Cross", "CampaignVentUnit", "CampaignBriefcase", "Vega" },
	M7 = { "Mason", "CampaignBriefcase", "CampaignTransitKiosk", "CampaignBusShelter" },
	M8 = { "Mercer", nil, "CampaignBriefcase", "Mercer" },
	M9 = { nil, "CampaignWorkstation", "CampaignFilingCabinet", "CampaignCargoPallet" },
	M10 = { "CampaignFreightConsole", "CampaignFreightConsole", "CampaignWorkstation", "Vega" },
	M11 = { "Witness", "CampaignBriefcase", "Graves" },
	M12 = { nil, "CampaignBriefcase", "CampaignFreightConsole" },
}

function Models.forObjective(missionId, index)
	return objectiveModels[missionId][index]
end

return table.freeze(Models)
