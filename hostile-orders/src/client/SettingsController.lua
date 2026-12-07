local SettingsController = {}

local function merge(first, second)
	local result = table.clone(first)
	for key, value in pairs(second) do
		if key == "touchOffsets" then
			result.touchOffsets = result.touchOffsets and table.clone(result.touchOffsets) or {}
			for control, offset in pairs(value) do
				result.touchOffsets[control] = offset
			end
		else
			result[key] = value
		end
	end
	return result
end

function SettingsController.new(player, shared, rules, onChange)
	local current = rules.reconcile()
	local pending = {}
	local busy = false
	local loaded = false
	local saveQueued = false
	local requestScheduled = false
	local status = ""
	local controller = {}

	local function profileAvailable()
		local profileStatus = player:GetAttribute("ProfileStatus")
		return profileStatus == "Ready" or profileStatus == "SavePending"
	end

	local function invoke(action, patch)
		local remote = shared:FindFirstChild("ProfileRequest") or shared:WaitForChild("ProfileRequest", 5)
		local ok, result, reason = pcall(function()
			return remote:InvokeServer(action, patch)
		end)
		if ok and type(result) == "table" and type(result.settings) == "table" then
			return result
		end
		return nil, ok and type(reason) == "string" and reason or "Settings service unavailable. Try again."
	end

	local function reconcile(snapshot)
		current = rules.apply(snapshot.settings, pending) or rules.reconcile(snapshot.settings)
		onChange(current)
	end

	local function scheduleRequest(callback)
		if requestScheduled then
			return
		end
		requestScheduled = true
		task.delay(0.30, function()
			requestScheduled = false
			callback()
		end)
	end

	local function finish()
		busy = false
		if saveQueued and profileAvailable() then
			scheduleRequest(controller.save)
		end
	end

	function controller.get()
		return current
	end

	function controller.status()
		return status
	end

	local function load(retrying)
		if loaded or busy or requestScheduled or not profileAvailable() then
			return
		end
		busy = true
		status = "Loading preferences…"
		task.spawn(function()
			local snapshot, reason = invoke("getSettings")
			if snapshot then
				loaded = true
				reconcile(snapshot)
				status = next(pending) and "Unsaved changes" or ""
			else
				status = reason
			end
			finish()
			if not snapshot and not retrying and profileAvailable() then
				scheduleRequest(function()
					load(true)
				end)
			end
		end)
	end

	function controller.load()
		load(false)
	end

	function controller.edit(patch)
		local updated, reason, changed = rules.apply(current, patch)
		if not updated then
			status = reason
		elseif changed then
			current = updated
			pending = merge(pending, patch)
			status = "Unsaved changes"
			onChange(current)
		end
	end

	local function submit(retrying)
		if not next(pending) then
			return
		end
		if not profileAvailable() then
			saveQueued = true
			status = "Waiting for your profile…"
			return
		end
		if busy or requestScheduled then
			saveQueued = true
			return
		end
		busy = true
		saveQueued = false
		local sent = pending
		pending = {}
		status = "Saving settings…"
		task.spawn(function()
			local snapshot, reason = invoke("setSettings", sent)
			if snapshot then
				loaded = true
				reconcile(snapshot)
				status = next(pending) and "Unsaved changes" or "Settings applied"
			else
				pending = merge(sent, pending)
				status = reason
				if not profileAvailable() then
					saveQueued = true
				end
			end
			finish()
			if not snapshot and not retrying and profileAvailable() then
				scheduleRequest(function()
					submit(true)
				end)
			end
		end)
	end

	function controller.save()
		submit(false)
	end

	player:GetAttributeChangedSignal("ProfileStatus"):Connect(function()
		if profileAvailable() then
			controller.load()
			if not busy and saveQueued then
				scheduleRequest(controller.save)
			end
		end
	end)
	if profileAvailable() then
		controller.load()
	end
	return controller
end

return SettingsController
