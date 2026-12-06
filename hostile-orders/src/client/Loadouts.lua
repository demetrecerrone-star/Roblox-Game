local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color

local Loadouts = {}
local categoryNames = {
	ar = "Assault rifles", smg = "Submachine guns", shotgun = "Shotguns",
	lmg = "Light machine guns", marksman = "Marksman rifles", sniper = "Sniper rifles",
	pistol = "Pistols", launcher = "Launchers", melee = "Melee",
	["rear-grips"] = "Rear grips",
}

local function titleCase(value)
	return categoryNames[value] or string.upper(string.sub(value, 1, 1)) .. string.sub(value, 2)
end

local function copyLoadout(record)
	local copy = table.clone(record)
	copy.perkIds = table.clone(record.perkIds)
	copy.attachments = {}
	for weaponId, attachments in pairs(record.attachments) do
		copy.attachments[weaponId] = table.clone(attachments)
	end
	copy.id = nil
	return copy
end

function Loadouts.open(page, context)
	local arsenal = context.arsenal
	local progression = require(context.shared:WaitForChild("Progression"))
	local camouflages = require(context.shared:WaitForChild("CamouflageCatalog"))
	local content = Presentation.frame(context.parent, "LoadoutContent", UDim2.fromOffset(24, 103), UDim2.fromOffset(824, 323), nil, 1)
	local screen = "Home"
	local profile
	local slot
	local draft
	local pickField
	local pickPerkIndex
	local weaponCategory
	local attachmentWeapon
	local attachmentCategory
	local camouflageWeapon
	local copySlot
	local status = "Loading profile…"
	local statusLabel
	local busy = false
	local closed = false
	local render
	local back

	local function button(name, text, x, y, width, height, callback)
		return Presentation.button(content, name, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), callback)
	end

	local function label(text, x, y, width, height, size, color, bold)
		return Presentation.label(content, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), size, color, bold)
	end

	local function setStatus(text)
		status = text
		if statusLabel then
			statusLabel.Text = status
		end
	end

	local function request(action, argument, payload, success)
		if busy or closed then
			return
		end
		busy = true
		setStatus(action == "get" and "Loading profile…" or "Sending update…")
		task.spawn(function()
			local remote = context.shared:FindFirstChild("ProfileRequest") or context.shared:WaitForChild("ProfileRequest", 5)
			local ok, result, reason = pcall(function()
				return remote:InvokeServer(action, argument, payload)
			end)
			if closed then
				return
			end
			busy = false
			if ok and type(result) == "table" then
				profile = result
				status = result.savePending and "Changes are awaiting save" or ""
				if success then
					success(result)
				end
			else
				status = ok and type(reason) == "string" and reason or "Profile unavailable. Refresh to try again."
			end
			render()
		end)
	end

	local function classCaption()
		local classId = context.player:GetAttribute("ClassId") or "class.assault"
		local preset = arsenal.getPreset(classId)
		local custom = string.match(classId, "^class%.custom%.(%d)$")
		local record = (custom and profile) and profile.customLoadouts[custom]
		return preset and preset.displayName or record and record.displayName or custom and ("Custom " .. custom) or "Assault"
	end

	local function unlocked(item)
		return item and profile and (item.unlockRank == 1 or profile.unlockedIds[item.id] == true)
	end

	local function canUseCustom()
		return profile and profile.unlockedIds["feature.custom-classes"] == true
	end

	local function selectClass(id)
		context.lobby:FireServer("Class", id)
		setStatus("Class selection sent.")
	end

	local function editSlot(index)
		slot = tostring(index)
		local record = profile.customLoadouts[slot]
		draft = copyLoadout(record or arsenal.Presets[1])
		draft.displayName = record and record.displayName or ""
		screen = "Edit"
		render()
	end

	local function drawHome()
		label("PRESET CLASSES", 0, 4, 394, 25, 14, Color.Muted, true)
		label("CUSTOM CLASSES", 422, 4, 402, 25, 14, Color.Muted, true)
		local first
		for i, preset in ipairs(arsenal.Presets) do
			local weapon = arsenal.getWeapon(preset.primaryId)
			local selectButton = button("Preset" .. i, preset.displayName .. "   •   " .. weapon.displayName, 0, 34 + (i - 1) * 47, 398, 42, function()
				selectClass(preset.id)
			end)
			first = first or selectButton
		end
		for i = 1, 5 do
			local available = canUseCustom()
			local record = available and profile.customLoadouts[tostring(i)]
			local name = record and record.displayName or ("Custom " .. i)
			local text = available and name or (name .. "   •   Rank 5")
			button("Custom" .. i, text, 422, 34 + (i - 1) * 47, 402, 42, function()
				if canUseCustom() then
					editSlot(i)
				else
					setStatus(profile and "Custom classes unlock at rank 5." or "Profile unavailable. Refresh to try again.")
				end
			end)
		end
		button("RefreshProfile", "REFRESH PROFILE", 626, 272, 198, 40, function()
			request("get")
		end)
		return first
	end

	local editFields = {
		{ "primaryId", "Primary weapon" },
		{ "secondaryId", "Secondary weapon" },
		{ "lethalId", "Lethal equipment" },
		{ "tacticalId", "Tactical equipment" },
	}

	local function drawEdit()
		local first
		local editable = context.canEdit == nil or context.canEdit()
		for index, row in ipairs(editFields) do
			local field, caption = row[1], row[2]
			local item = arsenal.getWeapon(draft[field]) or arsenal.getEquipment(draft[field])
			local choice = button("Pick" .. field, caption .. "  •  " .. item.displayName, 0, (index - 1) * 44, 399, 40, function()
				if not editable then
					setStatus("Class editing is available between matches.")
					return
				end
				pickField = field
				pickPerkIndex = nil
				weaponCategory = nil
				screen = "Pick"
				render()
			end)
			first = first or choice
		end
		for index, id in ipairs(draft.perkIds) do
			local perk = arsenal.getPerk(id)
			button("Perk" .. index, titleCase(perk.category) .. "  •  " .. perk.displayName, 422, (index - 1) * 44, 402, 40, function()
				if not editable then
					setStatus("Class editing is available between matches.")
					return
				end
				pickField = nil
				pickPerkIndex = index
				screen = "Pick"
				render()
			end)
		end
		for index, field in ipairs({ "primaryId", "secondaryId" }) do
			button("Gunsmith" .. index, index == 1 and "PRIMARY GUNSMITH" or "SECONDARY GUNSMITH", (index - 1) * 204, 183, 194, 42, function()
				attachmentWeapon = draft[field]
				screen = "Gunsmith"
				render()
			end)
		end
		if editable then
			local name = Instance.new("TextBox")
			name.Name = "ClassName"
			name.Text = draft.displayName or ""
			name.PlaceholderText = "Custom " .. slot
			name.ClearTextOnFocus = false
			name.TextColor3 = Color.Text
			name.PlaceholderColor3 = Color.Muted
			name.TextSize = 15
			name.Font = Enum.Font.GothamMedium
			name.Position = UDim2.fromOffset(422, 132)
			name.Size = UDim2.fromOffset(402, 43)
			name.BackgroundColor3 = Color.Background
			name.BorderSizePixel = 0
			name.Parent = content
			Presentation.stroke(name)
			name.FocusLost:Connect(function()
				draft.displayName = name.Text
			end)
			button("Rename", "EDIT NAME", 422, 183, 127, 42, function()
				name:CaptureFocus()
			end)
			button("Duplicate", "COPY TO…", 558, 183, 127, 42, function()
				draft.displayName = name.Text
				screen = "Copy"
				render()
			end)
			button("Reset", "RESET…", 694, 183, 130, 42, function()
				screen = "Reset"
				render()
			end)
			button("SaveClass", "SAVE CLASS", 422, 237, 194, 46, function()
				draft.displayName = name.Text
				request("setLoadout", slot, copyLoadout(draft), function(result)
					draft = copyLoadout(result.customLoadouts[slot])
					setStatus(result.savePending and "Class updated. Save pending." or "Class saved.")
				end)
			end)
		end
		button("SelectCustom", "USE SAVED CLASS", 630, 237, 194, 46, function()
			if profile.customLoadouts[slot] then
				selectClass("class.custom." .. slot)
			else
				setStatus("Save this class before selecting it.")
			end
		end)
		return first
	end

	local function drawPicker()
		local isWeapon = pickField == "primaryId" or pickField == "secondaryId"
		local isEquipment = pickField == "lethalId" or pickField == "tacticalId"
		local items = isWeapon and arsenal.Weapons or isEquipment and arsenal.Equipment or arsenal.Perks
		local listWidth = 824
		local x = 0
		if isWeapon then
			listWidth = 601
			x = 223
			local categoryList = Presentation.scroller(content, "WeaponCategories", UDim2.fromOffset(0, 0), UDim2.fromOffset(209, 276))
			Presentation.listButton(categoryList, "AllWeapons", "All categories", function()
				weaponCategory = nil
				render()
			end, 0)
			for index, category in ipairs(arsenal.WeaponCategories) do
				local primary = index <= 6
				if primary == (pickField == "primaryId") then
					Presentation.listButton(categoryList, "Filter" .. category, titleCase(category), function()
						weaponCategory = category
						render()
					end, index)
				end
			end
		end
		local list = Presentation.scroller(content, "Choices", UDim2.fromOffset(x, 0), UDim2.fromOffset(listWidth, 276))
		local first
		for index, item in ipairs(items) do
			local visible
			if isWeapon then
				visible = arsenal.isPrimary(item) == (pickField == "primaryId") and (not weaponCategory or item.category == weaponCategory)
			elseif isEquipment then
				visible = item.category == (pickField == "lethalId" and "lethal" or "tactical")
			else
				visible = item.category == arsenal.PerkCategories[pickPerkIndex]
			end
			if visible then
				local labelText = item.displayName
				if not unlocked(item) then
					labelText ..= "   •   Rank " .. item.unlockRank
				end
				if item.unavailableInHardcore then
					labelText ..= "   •   Unavailable in Hardcore"
				end
				local option = Presentation.listButton(list, "Item" .. index, labelText, function()
					if not unlocked(item) then
						setStatus("This unlocks at rank " .. item.unlockRank .. ".")
						return
					end
					if pickPerkIndex then
						draft.perkIds[pickPerkIndex] = item.id
					else
						if isWeapon and draft[pickField] ~= item.id then
							draft.attachments[draft[pickField]] = nil
						end
						draft[pickField] = item.id
					end
					screen = "Edit"
					setStatus("Unsaved changes")
					render()
				end, index)
				first = first or option
			end
		end
		return first
	end

	local function drawGunsmith()
		local weapon = arsenal.getWeapon(attachmentWeapon)
		local selected = draft.attachments[attachmentWeapon] or {}
		local stats = arsenal.getWeaponStats(attachmentWeapon, selected)
		local record = profile.weaponProgressById[attachmentWeapon] or {}
		label(weapon.displayName, 0, 0, 313, 34, 24, Color.Text, true)
		label(string.format("Weapon level %d   •   %d / %d attachments", record.level or 1, #selected, arsenal.MaximumAttachments), 0, 39, 320, 23, 14, Color.Muted)
		local ratings = { "damage", "fireRate", "accuracy", "range", "control", "mobility", "handling", "reload" }
		for index, key in ipairs(ratings) do
			local value = stats.ratings[key] or weapon.ratings[key]
			if value then
				local caption = key == "fireRate" and "Fire rate" or titleCase(key)
				label(string.format("%s   %d → %d", caption, weapon.ratings[key], value), 0, 72 + (index - 1) * 25, 310, 24, 15, Color.Text)
			end
		end
		local list = Presentation.scroller(content, "AttachmentChoices", UDim2.fromOffset(329, 0), UDim2.fromOffset(495, 276))
		local first
		local byCategory = {}
		for _, id in ipairs(selected) do
			local item = arsenal.getAttachment(id)
			byCategory[item.category] = item
		end
		if screen == "Gunsmith" then
			for index, category in ipairs(arsenal.AttachmentCategories) do
				local equipped = byCategory[category]
				local categoryLabel = titleCase(category) .. (equipped and ("   •   " .. equipped.displayName) or "")
				local option = Presentation.listButton(list, "Category" .. index, categoryLabel, function()
					attachmentCategory = category
					screen = "AttachmentCategory"
					render()
				end, index)
				first = first or option
			end
		else
			first = Presentation.listButton(list, "RemoveAttachment", "No " .. string.lower(titleCase(attachmentCategory)), function()
				if context.canEdit and not context.canEdit() then
					setStatus("Class editing is available between matches.")
					return
				end
				local equipped = byCategory[attachmentCategory]
				if equipped then
					table.remove(selected, table.find(selected, equipped.id))
					draft.attachments[attachmentWeapon] = selected
					setStatus("Unsaved changes")
				end
				render()
			end, 0)
			local compatible = 0
			for index, id in ipairs(weapon.compatibleAttachmentIds) do
				local attachment = arsenal.getAttachment(id)
				if attachment.category == attachmentCategory then
					compatible += 1
					local required = arsenal.getAttachmentUnlockRank(weapon.id, id)
					local labelText = attachment.displayName
					local selectedInCategory = byCategory[attachmentCategory]
					if selectedInCategory and selectedInCategory.id == id then
						labelText ..= "   •   Equipped"
					elseif (record.level or 1) < required then
						labelText ..= "   •   Weapon level " .. required
					else
						local boost = attachment.capacityBonus > 0 and (math.round(attachment.capacityBonus * 100) .. "%") or attachment.improvementPoints
						labelText ..= string.format("   •   +%s %s / −%d %s", tostring(boost), attachment.improvement, attachment.tradeOffPoints, attachment.tradeOff)
					end
					Presentation.listButton(list, "Attachment" .. index, labelText, function()
						if context.canEdit and not context.canEdit() then
							setStatus("Class editing is available between matches.")
						elseif (record.level or 1) < required then
							setStatus("Requires weapon level " .. required .. ".")
						elseif not selectedInCategory and #selected >= arsenal.MaximumAttachments then
							setStatus("Remove an attachment before equipping another.")
						else
							if selectedInCategory then
								table.remove(selected, table.find(selected, selectedInCategory.id))
							end
							table.insert(selected, id)
							draft.attachments[attachmentWeapon] = selected
							setStatus("Unsaved changes")
							render()
						end
					end, index)
				end
			end
			if compatible == 0 then
				setStatus("This weapon has no compatible attachments in this category.")
			end
		end
		return first
	end

	local function drawBarracks()
		if not profile then
			return button("RefreshProfile", "REFRESH PROFILE", 0, 30, 260, 48, function()
				request("get")
			end)
		end
		local lifetime = profile.lifetimeStats
		label(string.format("RANK %d     PRESTIGE %d", profile.playerRank, profile.prestige), 0, 0, 395, 36, 24, Color.Text, true)
		local xp = profile.rankXPRequired > 0 and string.format("%d / %d rank XP", profile.rankXP, profile.rankXPRequired) or "Maximum rank"
		label(xp, 0, 41, 395, 26, 16, Color.Accent, true)
		label(string.format("Matches %d     Wins %d", lifetime.matches, lifetime.wins), 0, 78, 395, 25, 16, Color.Text)
		label(string.format("Elims %d     Deaths %d     Assists %d", lifetime.kills, lifetime.deaths, lifetime.assists), 0, 105, 395, 25, 16, Color.Text)
		local gold = 0
		for _, weapon in ipairs(arsenal.Weapons) do
			if profile.ownedCosmetics["camouflage.gold." .. weapon.id] then
				gold += 1
			end
		end
		label("Blackout  •  " .. tostring(gold) .. " / " .. #arsenal.Weapons .. " Gold weapons", 0, 145, 395, 26, 16, Color.Muted)
		label("DAILY AND WEEKLY CHALLENGES", 419, 0, 405, 29, 15, Color.Muted, true)
		local list = Presentation.scroller(content, "Challenges", UDim2.fromOffset(419, 33), UDim2.fromOffset(405, 243))
		for index, challenge in ipairs(profile.challenges or {}) do
			local text = string.format("%s  •  %d/%d", challenge.name, challenge.progress, challenge.target)
			if challenge.claimed then
				text ..= "  •  Claimed"
			elseif challenge.progress >= challenge.target then
				text ..= "  •  Claim"
			end
			local challengeButton = Presentation.listButton(list, "Challenge" .. index, text, function()
				if challenge.claimed then
					setStatus("Reward already claimed.")
				elseif challenge.progress >= challenge.target then
					request("claimChallenge", challenge.id)
				else
					setStatus(string.format("%s challenge • %d XP when complete.", titleCase(challenge.cadence), challenge.xp))
				end
			end, index)
			challengeButton.TextSize = 13
		end
		button("Operators", "OPERATORS", 0, 184, 250, 46, function()
			screen = "Operators"
			render()
		end)
		button("Camouflage", "CAMOUFLAGE", 0, 241, 250, 42, function()
			screen = "CamouflageWeapons"
			render()
		end)
		local prestigeButton
		if profile.playerRank >= progression.MaximumRank and profile.prestige < progression.MaximumPrestige then
			prestigeButton = button("Prestige", "PRESTIGE…", 261, 184, 140, 46, function()
				screen = "Prestige"
				render()
			end)
		end
		local refresh = button("RefreshProfile", "REFRESH", 261, 241, 140, 42, function()
			request("get")
		end)
		return prestigeButton or refresh
	end

	local function camouflageSelected(weaponId)
		local selected = (profile.equippedCosmetics or {})[weaponId]
		if camouflages.canEquip(profile.ownedCosmetics, weaponId, selected) then
			return selected
		end
		return camouflages.DefaultId
	end

	local function drawCamouflageWeapons()
		label("WEAPON CAMOUFLAGE", 0, 0, 824, 31, 19, Color.Text, true)
		local list = Presentation.scroller(content, "CamouflageWeapons", UDim2.fromOffset(0, 40), UDim2.fromOffset(824, 243))
		local first
		for index, weapon in ipairs(arsenal.Weapons) do
			local selected = camouflages.get(weapon.id, camouflageSelected(weapon.id))
			local caption = weapon.displayName .. "   •   " .. selected.name
			local choice = Presentation.listButton(list, "CamouflageWeapon" .. index, caption, function()
				camouflageWeapon = weapon.id
				screen = "CamouflageFinish"
				render()
			end, index)
			first = first or choice
		end
		return first
	end

	local function drawCamouflageFinish()
		local weapon = arsenal.getWeapon(camouflageWeapon)
		local selected = camouflageSelected(weapon.id)
		local selectedOption = camouflages.get(weapon.id, selected)
		label(weapon.displayName, 0, 0, 313, 38, 24, Color.Text, true)
		label("Equipped  •  " .. selectedOption.name, 0, 45, 313, 28, 16, Color.Accent)
		local details = label(selectedOption.requirement, 0, 82, 296, 72, 16, Color.Muted)
		details.TextWrapped = true
		local list = Presentation.scroller(content, "CamouflageFinishes", UDim2.fromOffset(320, 0), UDim2.fromOffset(504, 282))
		local focus
		for index, item in ipairs(camouflages.options(weapon.id)) do
			local owned = camouflages.canEquip(profile.ownedCosmetics, weapon.id, item.id)
			local suffix = if item.id == selected then "   •   Equipped" elseif not owned then "   •   Locked" else ""
			local choice = Presentation.listButton(list, "CamouflageFinish" .. index, item.name .. suffix, function()
				details.Text = item.requirement
				if not owned then
					setStatus("Complete this mastery requirement first.")
				elseif item.id ~= selected then
					request("equipWeaponCamouflage", weapon.id, item.id, function()
						setStatus(item.name .. " equipped.")
					end)
				end
			end, index)
			if not focus or item.id == selected then
				focus = choice
			end
		end
		return focus
	end

	local function drawOperators()
		local selected = profile.selectedOperatorsByFaction or {}
		local factions = {
			{ id = "faction.rookwell", name = "ROOKWELL DEFENSE GROUP", members = { "Mason", "Vega", "Bishop", "Hale", "Cross" } },
			{ id = "faction.harrow", name = "HARROW STRATEGIC SERVICES", members = { "Graves", "Sable", "Slate", "Nyx", "Flint" } },
		}
		local first
		for factionIndex, faction in ipairs(factions) do
			local x = (factionIndex - 1) * 421
			label(faction.name, x, 0, 398, 24, 14, Color.Muted, true)
			for index, name in ipairs(faction.members) do
				local id = "operator." .. string.lower(name)
				local title = name .. (selected[faction.id] == id and "   •   Selected" or "")
				local item = button("Operator" .. name, title, x, 31 + (index - 1) * 48, 403, 42, function()
					request("selectOperator", faction.id, id, function()
						setStatus("Operator selected for future spawns.")
					end)
				end)
				first = first or item
			end
		end
		return first
	end

	local function drawConfirmation()
		local heading, detail, caption, action
		if screen == "Prestige" then
			heading = "Confirm Prestige"
			detail = "Your rank resets to 1. Existing unlocks stay available."
			caption = "CONFIRM PRESTIGE"
			action = function()
				request("prestige", true, nil, function()
					screen = "Home"
				end)
			end
		elseif screen == "Reset" then
			heading = "Reset custom class " .. slot .. "?"
			detail = "This clears the saved class in this slot."
			caption = "RESET CLASS"
			action = function()
				request("resetLoadout", slot, nil, function()
					screen = "Home"
				end)
			end
		else
			heading = "Copy class to slot " .. copySlot .. "?"
			detail = "The selected slot will contain a copy of the current editor choices."
			caption = "COPY CLASS"
			action = function()
				request("setLoadout", copySlot, copyLoadout(draft), function()
					screen = "Edit"
				end)
			end
		end
		label(heading, 0, 22, 824, 49, 26, Color.Text, true)
		label(detail, 0, 83, 824, 42, 16, Color.Muted)
		button("Confirm", caption, 225, 147, 242, 53, action)
		return button("Cancel", "CANCEL", 0, 147, 204, 53, back)
	end

	render = function()
		Presentation.clear(content)
		local first
		if screen == "Home" then
			first = page == "Barracks" and drawBarracks() or drawHome()
		elseif screen == "Operators" then
			first = drawOperators()
		elseif screen == "CamouflageWeapons" then
			first = drawCamouflageWeapons()
		elseif screen == "CamouflageFinish" then
			first = drawCamouflageFinish()
		elseif screen == "Edit" then
			first = drawEdit()
		elseif screen == "Pick" then
			first = drawPicker()
		elseif screen == "Gunsmith" or screen == "AttachmentCategory" then
			first = drawGunsmith()
		elseif screen == "Copy" then
			label("Copy class to another slot", 0, 0, 824, 39, 22, Color.Text, true)
			for index = 1, 5 do
				if tostring(index) ~= slot then
					local option = button("Copy" .. index, "CUSTOM " .. index, (index - 1) * 164, 54, 152, 52, function()
						copySlot = tostring(index)
						screen = "CopyConfirm"
						render()
					end)
					first = first or option
				end
			end
		else
			first = drawConfirmation()
		end
		statusLabel = label(status, 0, 294, 824, 26, 14, Color.Accent)
		context.focus(first)
	end

	back = function()
		if screen == "Home" then
			context.onClose()
			return
		elseif screen == "AttachmentCategory" then
			screen = "Gunsmith"
		elseif screen == "CamouflageFinish" then
			screen = "CamouflageWeapons"
		elseif screen == "CamouflageWeapons" then
			screen = "Home"
		elseif screen == "Edit" or screen == "Prestige" or screen == "Operators" then
			screen = "Home"
		elseif screen == "CopyConfirm" then
			screen = "Copy"
		else
			screen = "Edit"
		end
		status = profile and profile.savePending and "Changes are awaiting save" or ""
		render()
	end

	render()
	request("get")

	return {
		back = back,
		close = function()
			closed = true
		end,
		refresh = function()
			if screen == "Home" and page == "Loadouts" and not busy and statusLabel and status == "" then
				statusLabel.Text = "Selected class  •  " .. classCaption()
			end
		end,
	}
end

return Loadouts
