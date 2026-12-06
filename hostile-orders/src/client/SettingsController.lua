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
	local status = ""
	local controller = {}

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

	local function finish()
		busy = false
		if saveQueued then
			saveQueued = false
			task.delay(0.30, controller.save)
		end
	end

	function controller.get()
		return current
	end

	function controller.status()
		return status
	end

	function controller.load()
		if loaded or busy then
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
		end)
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

	function controller.save()
		if not next(pending) then
			return
		end
		if busy then
			saveQueued = true
			return
		end
		busy = true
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
			end
			finish()
		end)
	end

	player:GetAttributeChangedSignal("ProfileStatus"):Connect(function()
		if player:GetAttribute("ProfileStatus") == "Ready" then
			controller.load()
		end
	end)
	if player:GetAttribute("ProfileStatus") == "Ready" then
		controller.load()
	end
	return controller
end

return SettingsController
