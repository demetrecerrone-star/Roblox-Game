local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")

local GameplayLook = require(script.Parent.GameplayLook)
local Color = require(script.Parent.Presentation).Color
local TouchLayout = require(script.Parent.TouchLayout)
local WeaponActions = require(script.Parent.WeaponActions)

local Controls = {}

local function aimDirection()
	local camera = workspace.CurrentCamera
	return camera and camera.CFrame.LookVector
end

function Controls.start(player, remotes, touchLayer, buildButton, canPlay, onPanelAction, readSettings)
	local combat = remotes:WaitForChild("CombatAction")
	local movement = remotes:WaitForChild("MovementAction")
	local heldFire = false
	local fireTouch
	local fireTouchState
	local aimHeld = false
	local sprintHeld = false
	local tacticalSprint = false
	local lastSprintPress = -math.huge
	local crouchSince = nil
	local crouchLong = false
	local stanceTouch
	local stanceTouchState
	local nextShot = 0
	local previousPlayable = false
	local activePrompts = {}

	local function playable()
		return canPlay() and not GuiService.MenuIsOpen
	end

	local function liveCharacter()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			return character, humanoid
		end
		return nil, nil
	end

	local function cancelInspect()
		local character = player.Character
		if character and (character:GetAttribute("LocalInspectPulse") or 0) > 0 then
			character:SetAttribute("LocalInspectPulse", 0)
		end
	end

	local function inspect()
		local character = liveCharacter()
		if character and not heldFire and not fireTouch and not aimHeld and not sprintHeld and character:GetAttribute("WeaponId")
			and WeaponActions.CanInspect(character:GetAttribute("MovementState") or "Stand", character:GetAttribute("Aiming"),
				character:GetAttribute("Reloading"), false)
		then
			character:SetAttribute("LocalInspectPulse", (character:GetAttribute("LocalInspectPulse") or 0) + 1)
		end
	end

	local function setSprint(enabled, tactical)
		tactical = enabled and tactical == true
		if sprintHeld == enabled and tacticalSprint == tactical then
			return
		end
		sprintHeld = enabled
		tacticalSprint = tactical
		if enabled then
			cancelInspect()
		end
		if enabled and aimHeld then
			aimHeld = false
			movement:FireServer("Aim", false)
		end
		movement:FireServer(tactical and "TacticalSprint" or "Sprint", enabled)
	end

	local function setAim(enabled)
		if aimHeld == enabled then
			return
		end
		if enabled then
			cancelInspect()
			setSprint(false)
		end
		aimHeld = enabled
		movement:FireServer("Aim", enabled)
	end

	local function toggleSprint()
		local now = os.clock()
		local doubleTap = now - lastSprintPress <= 0.30
		lastSprintPress = now
		if doubleTap and sprintHeld and not tacticalSprint then
			setSprint(true, true)
		else
			setSprint(not sprintHeld)
		end
	end

	local function melee()
		local direction = aimDirection()
		if direction then
			cancelInspect()
			combat:FireServer("Melee", direction)
		end
	end

	local function releaseTouchFire(canceled)
		fireTouch = nil
		if fireTouchState then
			fireTouchState:Disconnect()
			fireTouchState = nil
		end
		if canceled then
			GameplayLook.takeFireDrag()
		end
	end

	local function releaseTouchStance()
		stanceTouch = nil
		if stanceTouchState then
			stanceTouchState:Disconnect()
			stanceTouchState = nil
		end
	end

	local function resetHeldActions()
		cancelInspect()
		heldFire = false
		releaseTouchFire(true)
		releaseTouchStance()
		crouchSince = nil
		crouchLong = false
		lastSprintPress = -math.huge
		nextShot = 0
		setAim(false)
		setSprint(false)
	end

	local function shoot()
		local character = liveCharacter()
		if not playable() or not character or character:GetAttribute("Reloading") then
			return
		end
		local ammo = character:GetAttribute("Ammo")
		if type(ammo) ~= "number" or ammo <= 0 or os.clock() < nextShot then
			return
		end
		local direction = aimDirection()
		if direction then
			local interval = character:GetAttribute("FireTriggerInterval") or character:GetAttribute("FireInterval") or 0.2
			nextShot = os.clock() + math.clamp(interval, 0.05, 3)
			combat:FireServer("Fire", direction)
		end
	end

	local function startFire()
		cancelInspect()
		setSprint(false)
		shoot()
	end

	local function setFire(enabled)
		heldFire = enabled
		if enabled then
			startFire()
		end
	end

	local function swap()
		local character = liveCharacter()
		if character then
			local slot = character:GetAttribute("WeaponSlot")
			if slot ~= 1 or character:GetAttribute("SecondaryAvailable") ~= false then
				cancelInspect()
				combat:FireServer("Slot", slot == 1 and 2 or 1)
			end
		end
	end

	local function equipment(kind)
		local character = liveCharacter()
		local direction = aimDirection()
		if character and direction and character:GetAttribute(kind .. "Ready") then
			cancelInspect()
			combat:FireServer(kind, direction)
		end
	end

	local function crouchPress(enabled)
		if enabled then
			crouchSince = os.clock()
			crouchLong = false
			return
		end
		if not crouchSince then
			return
		end
		crouchSince = nil
		local character = liveCharacter()
		if crouchLong or not character then
			return
		end
		local state = character:GetAttribute("MovementState")
		if state == "Sprint" or state == "TacticalSprint" then
			movement:FireServer("Slide")
			sprintHeld = false
			tacticalSprint = false
		else
			movement:FireServer("Stance", (state == "Crouch" or state == "Prone") and "Stand" or "Crouch")
		end
	end

	local function finishTouchStance(canceled)
		releaseTouchStance()
		if canceled or not playable() or UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
			crouchSince = nil
			crouchLong = false
		else
			crouchPress(false)
		end
	end

	local function jump()
		local character, humanoid = liveCharacter()
		if not character or not humanoid then
			return
		end
		cancelInspect()
		if humanoid.FloorMaterial ~= Enum.Material.Air then
			movement:FireServer("Vault")
			humanoid.Jump = true
			return
		end
		local rootPart = character:FindFirstChild("HumanoidRootPart")
		if not rootPart then
			return
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		for _, side in ipairs({ -1, 1 }) do
			local wall = workspace:Raycast(rootPart.Position, rootPart.CFrame.RightVector * side * 4, params)
			if wall and wall.Instance:GetAttribute("WallRunnable") == true then
				movement:FireServer("WallRun", side)
				return
			end
		end
		movement:FireServer("Vault")
	end

	local function bind(name, keys, callback)
		ContextActionService:BindActionAtPriority("HostileOrders" .. name, callback, false, 2500, table.unpack(keys))
	end

	local function hold(callback)
		return function(_, inputState)
			if inputState == Enum.UserInputState.Begin and playable() then
				callback(true)
			elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
				if not playable() then
					resetHeldActions()
					return Enum.ContextActionResult.Pass
				end
				callback(false, inputState == Enum.UserInputState.Cancel)
			else
				return playable() and Enum.ContextActionResult.Sink or Enum.ContextActionResult.Pass
			end
			return Enum.ContextActionResult.Sink
		end
	end

	local function press(callback)
		return function(_, inputState)
			if not playable() then
				return Enum.ContextActionResult.Pass
			end
			if inputState == Enum.UserInputState.Begin then
				callback()
			end
			return Enum.ContextActionResult.Sink
		end
	end

	bind("Fire", { Enum.KeyCode.ButtonR2, Enum.UserInputType.MouseButton1 }, hold(setFire))
	local aimHold = hold(setAim)
	bind("Aim", { Enum.KeyCode.ButtonL2, Enum.UserInputType.MouseButton2 }, function(name, inputState, input)
		if input and input.KeyCode == Enum.KeyCode.ButtonL2 and readSettings().toggleAim then
			if not playable() then
				return Enum.ContextActionResult.Pass
			end
			if inputState == Enum.UserInputState.Begin then
				setAim(not aimHeld)
			end
			return Enum.ContextActionResult.Sink
		end
		return aimHold(name, inputState)
	end)
	ProximityPromptService.PromptShown:Connect(function(prompt)
		activePrompts[prompt] = true
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		activePrompts[prompt] = nil
	end)
	bind("Reload", { Enum.KeyCode.ButtonX, Enum.KeyCode.R }, function(_, inputState, input)
		if not playable() then
			return Enum.ContextActionResult.Pass
		end
		for prompt in pairs(activePrompts) do
			if prompt.Parent and (input.KeyCode == prompt.GamepadKeyCode or input.KeyCode == prompt.KeyboardKeyCode) then
				return Enum.ContextActionResult.Pass
			end
		end
		if inputState == Enum.UserInputState.Begin then
			cancelInspect()
			combat:FireServer("Reload")
		end
		return Enum.ContextActionResult.Sink
	end)
	bind("Swap", { Enum.KeyCode.ButtonY, Enum.KeyCode.Q }, press(swap))
	bind("Inspect", { Enum.KeyCode.DPadDown, Enum.KeyCode.I }, press(inspect))
	bind("Sprint", { Enum.KeyCode.ButtonL3, Enum.KeyCode.LeftShift }, press(toggleSprint))
	bind("Stance", { Enum.KeyCode.ButtonB, Enum.KeyCode.C }, hold(function(enabled, canceled)
		if not stanceTouch then
			if canceled then
				crouchSince, crouchLong = nil, false
			else
				crouchPress(enabled)
			end
		end
	end))
	bind("Jump", { Enum.KeyCode.ButtonA, Enum.KeyCode.Space }, press(jump))
	bind("Melee", { Enum.KeyCode.ButtonR3, Enum.KeyCode.V }, press(melee))
	bind("Lethal", { Enum.KeyCode.ButtonR1, Enum.KeyCode.G }, press(function()
		equipment("Lethal")
	end))
	bind("Tactical", { Enum.KeyCode.ButtonL1, Enum.KeyCode.T }, press(function()
		equipment("Tactical")
	end))
	bind("Scoreboard", { Enum.KeyCode.ButtonSelect, Enum.KeyCode.Tab }, function(_, inputState)
		if inputState == Enum.UserInputState.Begin and not GuiService.MenuIsOpen then
			return onPanelAction("Scoreboard") and Enum.ContextActionResult.Sink or Enum.ContextActionResult.Pass
		end
		return Enum.ContextActionResult.Pass
	end)
	bind("Pause", { Enum.KeyCode.ButtonStart, Enum.KeyCode.DPadUp, Enum.KeyCode.P }, function(_, inputState, input)
		if inputState == Enum.UserInputState.Begin and not GuiService.MenuIsOpen then
			local shortcutOnly = input and input.KeyCode == Enum.KeyCode.DPadUp
			return onPanelAction("Pause", shortcutOnly) and Enum.ContextActionResult.Sink or Enum.ContextActionResult.Pass
		end
		return Enum.ContextActionResult.Pass
	end)
	bind("ActivityPrimary", { Enum.KeyCode.DPadRight, Enum.KeyCode.J }, function(_, inputState)
		if inputState == Enum.UserInputState.Begin and not GuiService.MenuIsOpen and onPanelAction("Primary") then
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end)
	bind("ActivitySecondary", { Enum.KeyCode.DPadLeft, Enum.KeyCode.K }, function(_, inputState)
		if inputState == Enum.UserInputState.Begin and not GuiService.MenuIsOpen and onPanelAction("Secondary") then
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end)
	bind("Back", { Enum.KeyCode.ButtonB, Enum.KeyCode.Backspace }, function(_, inputState)
		if inputState == Enum.UserInputState.Begin and not GuiService.MenuIsOpen and onPanelAction("Back") then
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end)

	local touchButtons = {}
	local function touch(key, name, callback)
		local control = buildButton(touchLayer, name, UDim2.fromScale(0, 0), UDim2.fromOffset(48, 48))
		touchButtons[key] = control
		control.Selectable = false
		control.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch and playable() then
				callback(input)
			end
		end)
		return control
	end

	local fire = touch("fire", "FIRE", function(input)
		if fireTouch or not liveCharacter() then
			return
		end
		fireTouch = input
		fireTouchState = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
			if fireTouch ~= input then
				return
			end
			if input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel then
				releaseTouchFire(input.UserInputState == Enum.UserInputState.Cancel)
			end
		end)
		startFire()
	end)
	fire.TextSize = 15
	local aim = touch("aim", "AIM", function()
		setAim(not aimHeld)
	end)
	touch("swap", "SWAP", swap)
	touch("reload", "LOAD", function()
		cancelInspect()
		combat:FireServer("Reload")
	end)
	local inspectButton = touch("inspect", "INSPECT", inspect)
	inspectButton.TextSize = 12
	touch("stance", "LOW", function(input)
		if crouchSince or stanceTouch or not liveCharacter() then
			return
		end
		stanceTouch = input
		stanceTouchState = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
			if stanceTouch == input and (input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel) then
				finishTouchStance(input.UserInputState == Enum.UserInputState.Cancel)
			end
		end)
		crouchPress(true)
	end)
	local sprint = touch("sprint", "RUN", toggleSprint)
	touch("melee", "MELEE", melee)
	local lethal = touch("lethal", "LETHAL", function()
		equipment("Lethal")
	end)
	local tactical = touch("tactical", "TACT", function()
		equipment("Tactical")
	end)

	UserInputService.JumpRequest:Connect(function()
		if UserInputService.PreferredInput == Enum.PreferredInput.Touch and playable() then
			jump()
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input == fireTouch then
			releaseTouchFire(input.UserInputState == Enum.UserInputState.Cancel)
		end
		if input == stanceTouch then
			finishTouchStance(input.UserInputState == Enum.UserInputState.Cancel)
		end
	end)
	UserInputService.TouchMoved:Connect(function(input)
		if input == fireTouch and playable() and UserInputService.PreferredInput == Enum.PreferredInput.Touch then
			GameplayLook.addFireDrag(Vector2.new(input.Delta.X, input.Delta.Y))
		end
	end)
	UserInputService.WindowFocusReleased:Connect(resetHeldActions)
	GuiService.MenuOpened:Connect(resetHeldActions)
	player.CharacterRemoving:Connect(resetHeldActions)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		if UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
			releaseTouchFire(true)
			if stanceTouch then
				finishTouchStance(true)
			end
		end
	end)

	-- Use the view after Roblox's look input, the Fire drag, and character camera effects.
	RunService:BindToRenderStep("HostileOrdersTouchFire", Enum.RenderPriority.Camera.Value + 3, function()
		if fireTouch and UserInputService.PreferredInput == Enum.PreferredInput.Touch then
			shoot()
		end
	end)

	local lastLayoutSettings
	local lastViewport
	RunService.Heartbeat:Connect(function()
		local character = liveCharacter()
		local currentPlayable = playable() and character ~= nil
		if not currentPlayable and previousPlayable then
			resetHeldActions()
		end
		previousPlayable = currentPlayable

		local touchVisible = currentPlayable and UserInputService.PreferredInput == Enum.PreferredInput.Touch
		touchLayer.Visible = touchVisible
		if not touchVisible and fireTouch then
			releaseTouchFire(true)
		end
		if not touchVisible and stanceTouch then
			finishTouchStance(true)
		end
		if not currentPlayable then
			return
		end

		if heldFire and character:GetAttribute("Automatic") then
			shoot()
		end
		if crouchSince and not crouchLong and os.clock() - crouchSince >= 0.45 then
			crouchLong = true
			setSprint(false)
			movement:FireServer("Stance", "Prone")
		end
		if touchVisible then
			local settings = readSettings()
			local viewport = touchLayer.AbsoluteSize
			if settings ~= lastLayoutSettings or viewport ~= lastViewport then
				lastLayoutSettings, lastViewport = settings, viewport
				for key, control in pairs(touchButtons) do
					TouchLayout.apply(control, key, viewport, settings)
				end
			end
			fire.TextColor3 = fireTouch and Color.Accent or Color.Text
			aim.Text = aimHeld and "AIM ON" or "AIM"
			sprint.Text = tacticalSprint and "FAST" or (sprintHeld and "RUN ON" or "RUN")
			local practicing = player:GetAttribute("InRange") == true
			lethal.Visible = not practicing and character:GetAttribute("LethalReady") ~= nil
			tactical.Visible = not practicing and character:GetAttribute("TacticalReady") ~= nil
			lethal.TextTransparency = character:GetAttribute("LethalReady") and 0 or 0.5
			tactical.TextTransparency = character:GetAttribute("TacticalReady") and 0 or 0.5
		end
	end)

	return resetHeldActions
end

return Controls
