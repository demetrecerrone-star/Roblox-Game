local CampaignCamera = {}

function CampaignCamera.new(player)
	local currentCamera
	local priorType
	local priorFov
	local priorFocus
	local shot

	local function release()
		if currentCamera then
			currentCamera.CameraType = priorType
			currentCamera.FieldOfView = priorFov
			currentCamera.Focus = priorFocus
			currentCamera = nil
		end
	end

	local function readShot(revision)
		local first = player:GetAttribute("CampaignCameraFrom")
		local last = player:GetAttribute("CampaignCameraTo")
		local started = player:GetAttribute("CampaignCameraStartedAt")
		local duration = player:GetAttribute("CampaignCameraDuration")
		if typeof(first) ~= "CFrame" or typeof(last) ~= "CFrame"
			or type(started) ~= "number" or type(duration) ~= "number"
			or not (duration >= 0 and duration < 60) or not (started > 0 and started < math.huge) then
			return nil
		end
		local comfort = player:GetAttribute("CampaignCameraComfort")
		local fov = player:GetAttribute("CampaignCameraFov")
		return {
			revision = revision, first = first, last = last, started = started,
			duration = math.max(duration, 0.01),
			comfort = typeof(comfort) == "CFrame" and comfort or first,
			fov = type(fov) == "number" and fov >= 40 and fov <= 100 and fov or 64,
		}
	end

	return function(camera, reducedMotion, now)
		local phase = player:GetAttribute("CampaignPhase")
		local active = player:GetAttribute("InCampaign") == true
			and (phase == "Opening" or phase == "Ending")
			and player:GetAttribute("CampaignCameraActive") == true
		if not camera or not active then
			shot = nil
			release()
			return false
		end

		local revision = player:GetAttribute("CampaignCameraRevision")
		if not shot or shot.revision ~= revision then
			if type(revision) ~= "number" then
				release()
				return false
			end
			local nextShot = readShot(revision)
			if nextShot then
				shot = nextShot
			end
		end
		if not shot then
			release()
			return false
		end

		if currentCamera ~= camera then
			release()
			currentCamera = camera
			priorType = camera.CameraType
			priorFov = camera.FieldOfView
			priorFocus = camera.Focus
		end
		local fraction = math.clamp((now - shot.started) / shot.duration, 0, 1)
		local eased = fraction * fraction * (3 - 2 * fraction)
		local frame = reducedMotion and shot.comfort or shot.first:Lerp(shot.last, eased)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = frame
		camera.Focus = CFrame.new(frame.Position + frame.LookVector * 18)
		camera.FieldOfView = reducedMotion and 64 or shot.fov
		return true
	end
end

return CampaignCamera
