local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color

local ZombiesReconnect = {}

function ZombiesReconnect.offer(player)
	if player:GetAttribute("InMatch") == true or player:GetAttribute("InRange") == true
		or player:GetAttribute("InCampaign") == true or player:GetAttribute("CampaignActive") == true
		or player:GetAttribute("ZombiesActive") == true then
		return nil
	end
	local id = player:GetAttribute("ZombiesReconnectOfferId")
	local expiresAt = player:GetAttribute("ZombiesReconnectExpiresAt")
	if type(id) ~= "string" or id == "" or type(expiresAt) ~= "number" then
		return nil
	end
	local remaining = math.ceil(expiresAt - workspace:GetServerTimeNow())
	if remaining > 0 then
		return id, remaining
	end
	return nil
end

function ZombiesReconnect.open(panel, player, lobby, catalog, close)
	local map = Presentation.label(panel, "", UDim2.fromOffset(24, 124), UDim2.fromOffset(824, 47), 29, Color.Text, true)
	local countdown = Presentation.label(panel, "", UDim2.fromOffset(24, 181), UDim2.fromOffset(824, 33), 16, Color.Muted)
	countdown.Name = "ZombiesReconnectCountdown"
	local notice = Presentation.label(panel, "", UDim2.fromOffset(24, 225), UDim2.fromOffset(806, 66), 16, Color.Accent)
	notice.TextWrapped = true
	notice.TextYAlignment = Enum.TextYAlignment.Top
	local resume = Presentation.button(panel, "ResumeZombiesSession", "REJOIN SESSION", UDim2.fromOffset(24, 335), UDim2.fromOffset(266, 55), function()
		local id = ZombiesReconnect.offer(player)
		if id and (player:GetAttribute("QueueMode") or "") == "" then
			lobby:FireServer("ZombiesCrossReconnect", id)
		end
	end)
	local decline = Presentation.button(panel, "DeclineZombiesReconnect", "DISMISS OFFER", UDim2.fromOffset(304, 335), UDim2.fromOffset(266, 55), function()
		local id = ZombiesReconnect.offer(player)
		if id then
			lobby:FireServer("ZombiesCrossDeclineReconnect", id)
		end
		close()
	end)
	return resume, function()
		local id, remaining = ZombiesReconnect.offer(player)
		local mapId = player:GetAttribute("ZombiesReconnectMap")
		local entry = catalog.MapById[mapId or ""]
		local queued = (player:GetAttribute("QueueMode") or "") ~= ""
		resume.Visible = id ~= nil
		resume.Selectable = not queued
		resume.Active = not queued
		resume.TextTransparency = queued and 0.38 or 0
		decline.Visible = id ~= nil
		map.Text = id and (entry and entry.name or "Your Zombies session") or "Reconnect offer closed"
		countdown.Text = id and string.format("%ds remaining to rejoin", remaining) or ""
		local feedback = player:GetAttribute("ZombiesReconnectNotice")
		notice.Text = queued and "Leave the multiplayer queue to rejoin." or (
			type(feedback) == "string" and feedback ~= "" and feedback
			or (id and "Rejoin the active squad in its current server." or ""))
	end
end

return ZombiesReconnect
