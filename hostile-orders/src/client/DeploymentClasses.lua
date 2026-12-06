local Presentation = require(script.Parent.Presentation)

local DeploymentClasses = {}
local Color = Presentation.Color
local customClassCount = 5
local defaultClass = "class.assault"

function DeploymentClasses.open(context)
	local player, arsenal = context.player, context.arsenal
	local content = Presentation.frame(context.parent, "DeploymentClasses", UDim2.fromOffset(24, 103), UDim2.fromOffset(824, 330), nil, 1)
	local presets, custom = {}, {}
	local profile, requestedClass, requestDeadline, previousNotice, previousRevision, unconfirmedClass
	local loading, failed, closed = false, false, false
	local refresh, requestProfile

	local function label(name, text, x, y, width, height, size, color, bold)
		local element = Presentation.label(content, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), size, color, bold)
		element.Name = name
		return element
	end

	local function className(id)
		if type(id) ~= "string" or id == "" then
			return "Awaiting deployment"
		end
		local preset = arsenal.getPreset(id)
		if preset then
			return preset.displayName
		end
		local key = string.match(id, "^class%.custom%.([1-5])$")
		local record = key and profile and profile.customLoadouts[key]
		if type(record) == "table" and type(record.displayName) == "string" and record.displayName ~= "" then
			return record.displayName
		end
		return if key then "Custom " .. key else "Class unavailable"
	end

	local function currentSelection()
		return player:GetAttribute("ClassId") or defaultClass
	end

	local function selectClass(choice)
		if closed or not choice.available or requestedClass or currentSelection() == choice.id then
			return
		end
		requestedClass = choice.id
		unconfirmedClass = nil
		requestDeadline = os.clock() + 2.5
		previousNotice = player:GetAttribute("ClassSelectionNotice")
		previousRevision = player:GetAttribute("ClassSelectionRevision")
		context.lobby:FireServer("Class", choice.id)
		refresh()
	end

	local function classButton(name, x, y, choice)
		local button = Presentation.button(content, name, "", UDim2.fromOffset(x, y), UDim2.fromOffset(402, 40), function()
			selectClass(choice)
		end)
		button.TextXAlignment = Enum.TextXAlignment.Left
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 12)
		padding.PaddingRight = UDim.new(0, 12)
		padding.Parent = button
		return button
	end

	local function caption(name, primaryId)
		local weapon = primaryId and arsenal.getWeapon(primaryId)
		return if weapon then name .. "  •  " .. weapon.displayName else name
	end

	label("DeploymentInstructions", "Your current life keeps its loadout. Class changes take effect at your next spawn.", 0, 0, 824, 23, 15, Color.Muted)
	Presentation.frame(content, "NextSpawnBand", UDim2.fromOffset(0, 29), UDim2.fromOffset(402, 32), Color.Surface)
	Presentation.frame(content, "DeployedBand", UDim2.fromOffset(422, 29), UDim2.fromOffset(402, 32), Color.Surface)
	local selected = label("NextSpawnClass", "", 12, 29, 378, 32, 15, Color.Accent, true)
	local deployed = label("DeployedClass", "", 434, 29, 378, 32, 15, Color.Rookwell, true)
	label("DeploymentPresetHeading", "PRESET CLASSES", 0, 67, 402, 20, 13, Color.Muted, true)
	local customHeading = label("DeploymentCustomHeading", "CUSTOM CLASSES", 422, 67, 402, 20, 13, Color.Muted, true)
	local status = label("DeploymentStatus", "", 0, 302, 824, 27, 14, Color.Muted)
	local retry = Presentation.button(content, "RetryDeploymentProfile", "RETRY PROFILE", UDim2.fromOffset(656, 300), UDim2.fromOffset(168, 30), function()
		requestProfile()
	end)
	for index, preset in ipairs(arsenal.Presets) do
		local choice = { id = preset.id, available = true }
		choice.button = classButton("DeployPreset" .. index, 0, 88 + (index - 1) * 42, choice)
		choice.button.Text = caption(preset.displayName, preset.primaryId)
		presets[index] = choice
	end
	for index = 1, customClassCount do
		local choice = { id = "class.custom." .. index, slot = tostring(index), available = false }
		choice.button = classButton("DeployCustom" .. index, 422, 88 + (index - 1) * 42, choice)
		custom[index] = choice
	end

	refresh = function()
		if closed then
			return
		end
		local classId = currentSelection()
		local character = player.Character
		local deployedId = character and character:GetAttribute("DeployedClassId")
		local notice = player:GetAttribute("ClassSelectionNotice")
		local rejected = type(notice) == "string" and notice ~= ""
		if requestedClass then
			if classId == requestedClass or (rejected and notice ~= previousNotice)
				or player:GetAttribute("ClassSelectionRevision") ~= previousRevision then
				requestedClass = nil
			elseif os.clock() >= requestDeadline then
				unconfirmedClass = requestedClass
				requestedClass = nil
			end
		end
		if unconfirmedClass == classId then
			unconfirmedClass = nil
		end

		selected.Text = "NEXT SPAWN  " .. className(classId)
		deployed.Text = "DEPLOYED  " .. className(deployedId)
		local unlocked = profile and profile.unlockedIds["feature.custom-classes"] == true
		customHeading.Text = if loading then "CUSTOM CLASSES  •  LOADING" elseif failed then "CUSTOM CLASSES  •  UNAVAILABLE"
			elseif unlocked then "CUSTOM CLASSES" else "CUSTOM CLASSES  •  RANK 5"
		for index, choice in ipairs(presets) do
			choice.button.TextColor3 = if choice.id == classId then Color.Accent else Color.Text
			local option = custom[index]
			local record = unlocked and profile.customLoadouts[option.slot]
			option.available = type(record) == "table" and arsenal.getWeapon(record.primaryId) ~= nil
			local text = className(option.id)
			option.button.Text = if option.available then caption(text, record.primaryId) elseif unlocked then text .. "  •  Unsaved" else text
			option.button.Selectable = option.available
			option.button.Active = option.available
			option.button.TextColor3 = if option.id == classId then Color.Accent elseif option.available then Color.Text else Color.Muted
			choice.button.NextSelectionRight = if option.available then option.button else nil
			option.button.NextSelectionLeft = choice.button
		end
		retry.Visible = failed
		retry.Selectable = failed
		status.Size = UDim2.fromOffset(if failed then 644 else 824, 27)
		status.TextColor3 = if rejected and not requestedClass then Color.Warning else Color.Muted
		status.Text = if requestedClass then "Requesting " .. className(requestedClass) .. "…" elseif rejected then notice
			elseif unconfirmedClass then "Waiting for confirmation. You can try again." else ""
	end

	requestProfile = function()
		if loading or closed then
			return
		end
		loading, failed = true, false
		refresh()
		task.spawn(function()
			local remote = context.shared:FindFirstChild("ProfileRequest") or context.shared:WaitForChild("ProfileRequest", 5)
			if closed or content.Parent == nil then
				return
			end
			local ok, result = pcall(function()
				return remote and remote:InvokeServer("get")
			end)
			if closed or content.Parent == nil then
				return
			end
			loading = false
			if ok and type(result) == "table" and type(result.customLoadouts) == "table" and type(result.unlockedIds) == "table" then
				profile = { customLoadouts = result.customLoadouts, unlockedIds = result.unlockedIds }
			else
				failed = true
			end
			refresh()
		end)
	end

	local function close()
		if not closed then
			closed = true
			content:Destroy()
		end
	end

	context.focus(presets[1].button)
	requestProfile()
	return { refresh = refresh, close = close }
end

return DeploymentClasses
