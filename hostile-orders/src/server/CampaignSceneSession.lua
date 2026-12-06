local Screen = {}

local packetFields = {
	"CampaignCameraFrom",
	"CampaignCameraTo",
	"CampaignCameraComfort",
	"CampaignCameraStartedAt",
	"CampaignCameraDuration",
	"CampaignCameraFov",
	"CampaignDialogueCue",
}

local function nextRevision(player)
	player:SetAttribute("CampaignCameraRevision", (player:GetAttribute("CampaignCameraRevision") or 0) + 1)
end

function Screen.begin(player, root)
	local session = {player = player, root = root, wasAnchored = root.Anchored}
	root.Anchored = true
	return session
end

function Screen.publish(session, first, last, comfort, startedAt, seconds, fov, dialogueCue)
	if session.finished then
		return false
	end
	local player = session.player
	player:SetAttribute(packetFields[1], first)
	player:SetAttribute(packetFields[2], last)
	player:SetAttribute(packetFields[3], comfort)
	player:SetAttribute(packetFields[4], startedAt)
	player:SetAttribute(packetFields[5], seconds)
	player:SetAttribute(packetFields[6], fov)
	player:SetAttribute(packetFields[7], if dialogueCue then string.format("%s:%.4f:%.3f", dialogueCue, startedAt, seconds) else nil)
	player:SetAttribute("CampaignCameraActive", true)
	nextRevision(player)
	return true
end

function Screen.finish(session)
	if session.finished then
		return
	end
	session.finished = true
	if session.root.Parent then
		session.root.Anchored = session.wasAnchored
	end
	local player = session.player
	player:SetAttribute("CampaignCameraActive", false)
	for _, attribute in packetFields do
		player:SetAttribute(attribute, nil)
	end
	nextRevision(player)
end

return table.freeze(Screen)
