-- BLACKGLASS v3.3 | Renewed GUI + Player Selector + Direct Teleport Orbit + Walk Fling + Extra Features

local getGlobalEnv = (type(getgenv) == "function") and getgenv or function()
	return _G
end

local globalEnv = getGlobalEnv()
if type(globalEnv.BLACKGLASS_CLEANUP) == "function" then
	pcall(globalEnv.BLACKGLASS_CLEANUP)
	globalEnv.BLACKGLASS_CLEANUP = nil
end

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")
local CoreGui = game:GetService("CoreGui")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
if not player then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	player = Players.LocalPlayer
end

local hasHookMetamethod = (type(hookmetamethod) == "function")
	and (type(getnamecallmethod) == "function")
	and (type(checkcaller) == "function")
local hasNewCClosure = (type(newcclosure) == "function")
local hasGetGC = (type(getgc) == "function")
local hasGetHui = (type(gethui) == "function")

local function wrapClosure(fn)
	if hasNewCClosure then
		local ok, wrapped = pcall(newcclosure, fn)
		if ok and type(wrapped) == "function" then
			return wrapped
		end
	end
	return fn
end

local function randomTag()
	local ok, guid = pcall(function()
		return HttpService:GenerateGUID(false)
	end)
	if ok and type(guid) == "string" and #guid >= 8 then
		return "BG_" .. string.sub(guid, 1, 8)
	end
	return "BG_" .. tostring(math.random(10000000, 99999999))
end

local function tweenProp(inst, goals, duration, style, dir)
	if not inst or not inst.Parent then
		return
	end
	pcall(function()
		local info = TweenInfo.new(
			duration or 0.14,
			style or Enum.EasingStyle.Quad,
			dir or Enum.EasingDirection.Out
		)
		local tw = TweenService:Create(inst, info, goals)
		tw:Play()
	end)
end

local ACCENT_PRESETS = {
	Cobalt = {
		Primary = Color3.fromRGB(59, 130, 246),
		Secondary = Color3.fromRGB(99, 102, 241),
		Soft = Color3.fromRGB(23, 42, 84),
		Text = Color3.fromRGB(147, 197, 253),
	},
	Crimson = {
		Primary = Color3.fromRGB(225, 29, 72),
		Secondary = Color3.fromRGB(249, 115, 22),
		Soft = Color3.fromRGB(88, 20, 44),
		Text = Color3.fromRGB(253, 164, 175),
	},
	Emerald = {
		Primary = Color3.fromRGB(16, 185, 129),
		Secondary = Color3.fromRGB(6, 182, 212),
		Soft = Color3.fromRGB(14, 62, 48),
		Text = Color3.fromRGB(110, 231, 183),
	},
	Amethyst = {
		Primary = Color3.fromRGB(139, 92, 246),
		Secondary = Color3.fromRGB(236, 72, 153),
		Soft = Color3.fromRGB(49, 28, 92),
		Text = Color3.fromRGB(196, 181, 253),
	},
}

local MAX_SPEED_CAP = 500
local DEFAULT_WALK_SPEED = 16
local DEFAULT_JUMP_POWER = 50
local DEFAULT_JUMP_HEIGHT = 7.2
local CURVE_SEGMENTS = 24

local config = {
	WalkSpeed = 64,
	ShiftBoostSpeed = 140,
	JumpPower = 75,
	OrbitRadius = 10,
	OrbitSpeed = 5.0,
	OrbitHeight = 1.5,
	OrbitStepRate = 0.04,
	WalkFlingPower = 185,
	VehicleMultiplier = 2.0,
	CarFlingPower = 180,
	FlySpeed = 80,
	VehicleFlySpeed = 120,
	FieldOfView = 80,
	AimbotFOV = 150,
	AimbotSmoothness = 0.25,
	SilentPrediction = 0.08,
	CurveStrength = 0.4,
	RapidFireDelay = 0.0,
	PreferredToolName = "",
	MenuScale = 1.0,
	ToggleKey = Enum.KeyCode.Return,
	AccentPreset = "Cobalt",
}

local state = {
	walkSpeed = false,
	infiniteSpeed = false,
	shiftBoost = false,
	customJumpPower = false,
	infiniteJump = false,
	noclip = false,
	characterFly = false,
	orbitPlayer = false,
	walkFling = false,
	autoRespawn = false,
	vehicleSpeed = false,
	vehicleFly = false,
	fullbright = false,
	customFOV = false,
	playerESP = false,
	npcESP = false,
	showFOVCircle = false,
	dragFOVCircle = false,
	curveLink = false,
	teamCheck = true,
	includeTestNPCs = false,
	cameraAimbot = false,
	silentAim = false,
	rapidFire = false,
	forcegtool = true,
	spectating = false,
	acPropertySpoof = false,
	acBlockKick = false,
	acFilterRemotes = false,
}

local bypassStats = {
	spoofedReads = 0,
	blockedKicks = 0,
	blockedRemotes = 0,
	neutralizedFuncs = 0,
}

local oldLighting = {
	Brightness = Lighting.Brightness,
	ClockTime = Lighting.ClockTime,
	FogEnd = Lighting.FogEnd,
	GlobalShadows = Lighting.GlobalShadows,
}
local initialCamera = workspace.CurrentCamera
local oldFOV = initialCamera and initialCamera.FieldOfView or 70

local cleanedUp = false
local startupReady = false
local selectedPlayerUserId = nil
local gui, espFolder, curveFolder, dockPill, inspectorCard, inspectorText
local curveNodes = {}
local fovCircleFrame, fovStroke, fovCenterDot, fovDragHandle
local fovCustomPos = nil
local main, mainStroke, bodyRow, searchBox, titleLabel, subtitleLabel, statusLabel, activeChipLabel, speedChipLabel, bypassBadgeLabel, uiScale
local navButtons = {}
local activePage = "Movement"
local searchQuery = ""
local minimized = false
local flyAttachment, flyVelocity
local orbitAngle = 0
local lastOrbitTpTick = 0
local lastWalkFlingTick = 0
local vehicleAttachment, vehicleVelocity
local lastRapidFireTick = 0
local lastFovCheckTick = 0
local lastStatusTick = 0
local lastEspTextTick = 0
local lastMaintenanceTick = 0
local fovHasTarget = false
local wasShiftBoosting = false
local seatBaseMaxSpeed = {}
local cachedCharParts = {}
local savedPartCollide = {}
local toggleUpdaters = {}
local espEntries = {}
local connections = {}
local cleanupAll
local resetAllFeatures
local renderPage
local updateESP
local syncFovVisual
local updateCurveLink
local setMenuVisible
local refreshInspector

local activeHumanoid = nil
local activeCamera = initialCamera
local activeMouse = nil
pcall(function()
	activeMouse = player:GetMouse()
end)

local function accent()
	return ACCENT_PRESETS[config.AccentPreset] or ACCENT_PRESETS.Cobalt
end

local function addConnection(connection)
	if connection then
		table.insert(connections, connection)
	end
	return connection
end

local function refreshToggle(key)
	local fn = toggleUpdaters[key]
	if fn then
		pcall(fn)
	end
end

local function countActiveFeatures()
	local n = 0
	for k, v in pairs(state) do
		if v == true and not string.match(k, "^ac") and k ~= "teamCheck" and k ~= "includeTestNPCs" and k ~= "dragFOVCircle" then
			n += 1
		end
	end
	return n
end

local function character()
	return player and player.Character
end

local function humanoid()
	if activeHumanoid and activeHumanoid.Parent then
		return activeHumanoid
	end
	local model = character()
	activeHumanoid = model and model:FindFirstChildOfClass("Humanoid") or nil
	return activeHumanoid
end

local function rootPart()
	local model = character()
	if not model then
		return nil
	end
	return model:FindFirstChild("HumanoidRootPart")
		or model:FindFirstChild("UpperTorso")
		or model:FindFirstChild("Torso")
		or model.PrimaryPart
end

local function getSelectedPlayer()
	if not selectedPlayerUserId then
		return nil
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.UserId == selectedPlayerUserId and plr ~= player then
			return plr
		end
	end
	return nil
end

local function getSelectedPlayerName()
	local plr = getSelectedPlayer()
	if plr then
		return plr.DisplayName or plr.Name
	end
	return "Nearest Target"
end

local function equippedTool()
	local model = character()
	if not model then
		return nil
	end
	for _, child in ipairs(model:GetChildren()) do
		if child:IsA("Tool") then
			return child
		end
	end
	return nil
end

local function findBackpackTool()
	local backpack = player and player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return nil
	end
	local wanted = string.lower(tostring(config.PreferredToolName or ""))
	if wanted ~= "" then
		for _, item in ipairs(backpack:GetChildren()) do
			if item:IsA("Tool") and string.find(string.lower(item.Name), wanted, 1, true) then
				return item
			end
		end
	end
	for _, item in ipairs(backpack:GetChildren()) do
		if item:IsA("Tool") then
			return item
		end
	end
	return nil
end

local function forceEquipToolIfNeeded()
	if not state.forcegtool then
		return equippedTool()
	end
	local held = equippedTool()
	if held then
		return held
	end
	local hum = humanoid()
	local nextTool = findBackpackTool()
	if hum and nextTool then
		pcall(function()
			hum:EquipTool(nextTool)
		end)
		return equippedTool() or nextTool
	end
	return nil
end

local function stepHoldRapidFire(now)
	if not state.rapidFire or cleanedUp or not startupReady then
		return
	end
	if UserInputService:GetFocusedTextBox() then
		return
	end
	if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
		return
	end

	local delaySec = math.max(tonumber(config.RapidFireDelay) or 0, 0)
	if delaySec > 0 and (now - lastRapidFireTick) < delaySec then
		return
	end

	local tool = equippedTool()
	if not tool and state.forcegtool then
		tool = forceEquipToolIfNeeded()
	end
	if not tool or tool.Enabled == false then
		return
	end

	lastRapidFireTick = now
	pcall(function()
		tool:Activate()
	end)
end

local function getTargetWalkSpeed()
	local shiftDown = state.shiftBoost
		and not UserInputService:GetFocusedTextBox()
		and (UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift))

	if shiftDown then
		wasShiftBoosting = true
		return math.clamp(config.ShiftBoostSpeed, 16, MAX_SPEED_CAP)
	end

	wasShiftBoosting = false
	if state.walkSpeed or state.infiniteSpeed then
		return math.clamp(config.WalkSpeed, 16, MAX_SPEED_CAP)
	end

	return nil
end

local function enforceWalkSpeed(hum)
	if not hum or not hum.Parent then
		return
	end
	local desired = getTargetWalkSpeed()
	if desired ~= nil and hum.WalkSpeed ~= desired then
		pcall(function()
			hum.WalkSpeed = desired
		end)
	end
end

local function isEnemyPlayer(otherPlayer)
	if not otherPlayer or otherPlayer == player then
		return false
	end
	if state.teamCheck and player.Team and otherPlayer.Team and player.Team == otherPlayer.Team then
		return false
	end
	return true
end

local function getAimPart(targetModel)
	if not targetModel or not targetModel.Parent then
		return nil
	end
	if targetModel:FindFirstChildOfClass("ForceField") then
		return nil
	end
	local head = targetModel:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head
	end
	local root = targetModel:FindFirstChild("HumanoidRootPart")
		or targetModel:FindFirstChild("UpperTorso")
		or targetModel:FindFirstChild("Torso")
	if root and root:IsA("BasePart") then
		return root
	end
	return targetModel.PrimaryPart
end

local function getPredictedPosition(part)
	if not part or not part:IsA("BasePart") then
		return nil
	end
	local lead = math.clamp(tonumber(config.SilentPrediction) or 0, 0, 0.5)
	local vel = part.AssemblyLinearVelocity or Vector3.zero
	return part.Position + (vel * lead)
end

local function getFovRadiusPx(camera)
	local cam = camera or workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local minSide = math.max(math.min(vp.X, vp.Y), 240)
	local deg = math.clamp(config.AimbotFOV or 150, 10, 180)
	return math.clamp((deg / 180) * minSide * 0.68, 24, minSide * 0.49)
end

local function getFovCenterPx(camera)
	local cam = camera or workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	if fovCustomPos then
		return Vector2.new(fovCustomPos.X.Offset, fovCustomPos.Y.Offset)
	end
	return Vector2.new(vp.X * 0.5, vp.Y * 0.5)
end

syncFovVisual = function()
	if not fovCircleFrame then
		return
	end
	local cam = workspace.CurrentCamera
	local radius = getFovRadiusPx(cam)
	local center = getFovCenterPx(cam)
	fovCircleFrame.Visible = state.showFOVCircle == true
	fovCircleFrame.Active = state.dragFOVCircle == true
	fovCircleFrame.Size = UDim2.fromOffset(radius * 2, radius * 2)
	fovCircleFrame.Position = UDim2.fromOffset(center.X, center.Y)
	if fovDragHandle then
		fovDragHandle.Visible = state.showFOVCircle and state.dragFOVCircle
	end
end

local function hideCurveNodes()
	for _, node in ipairs(curveNodes) do
		if node and node.Parent then
			node.Visible = false
		end
	end
end

updateCurveLink = function(camera, targetPart)
	if not state.curveLink or not camera or not targetPart or #curveNodes == 0 then
		hideCurveNodes()
		return
	end

	local screenPos, onScreen = camera:WorldToViewportPoint(targetPart.Position)
	if not onScreen or screenPos.Z <= 0 then
		hideCurveNodes()
		return
	end

	local mouseLoc = UserInputService:GetMouseLocation()
	local p0 = Vector2.new(mouseLoc.X, mouseLoc.Y)
	local p2 = Vector2.new(screenPos.X, screenPos.Y)
	local delta = p2 - p0
	if delta.Magnitude < 3 then
		hideCurveNodes()
		return
	end

	local perp = Vector2.new(-delta.Y, delta.X).Unit
	local wave = math.sin(os.clock() * 8) * 0.12
	local bend = delta.Magnitude * ((tonumber(config.CurveStrength) or 0.4) * 0.35 + wave)
	local p1 = (p0 + p2) * 0.5 + (perp * bend)

	local pal = accent()
	for i = 1, #curveNodes do
		local t = i / (#curveNodes + 1)
		local inv = 1 - t
		local pt = (inv * inv * p0) + (2 * inv * t * p1) + (t * t * p2)
		local node = curveNodes[i]
		if node and node.Parent then
			node.Position = UDim2.fromOffset(pt.X, pt.Y)
			node.BackgroundColor3 = (i % 2 == 0) and pal.Primary or pal.Secondary
			node.Visible = true
		end
	end
end

local function evaluateModelTarget(model, myRoot, camera, useFovFilter, fovCenter, maxPx, bestPart, bestScore)
	if not model or model == character() then
		return bestPart, bestScore
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local aimPart = getAimPart(model)
	local alive = (not hum) or (hum.Health > 0 and hum:GetState() ~= Enum.HumanoidStateType.Dead)
	if alive and aimPart and myRoot then
		local worldDist = (aimPart.Position - myRoot.Position).Magnitude
		if useFovFilter and camera then
			local screenPos, onScreen = camera:WorldToViewportPoint(aimPart.Position)
			if onScreen and screenPos.Z > 0 then
				local pxDist = (Vector2.new(screenPos.X, screenPos.Y) - fovCenter).Magnitude
				if pxDist <= maxPx then
					local score = pxDist + (worldDist * 0.03)
					if score < bestScore then
						return aimPart, score
					end
				end
			end
		else
			if worldDist < bestScore then
				return aimPart, worldDist
			end
		end
	end
	return bestPart, bestScore
end

local function findNearestTarget(useFovFilter)
	local myRoot = rootPart()
	local camera = workspace.CurrentCamera
	if not myRoot then
		return nil
	end

	local bestPart = nil
	local bestScore = math.huge
	local fovCenter = useFovFilter and getFovCenterPx(camera) or Vector2.zero
	local maxPx = useFovFilter and getFovRadiusPx(camera) or 0

	for _, other in ipairs(Players:GetPlayers()) do
		if isEnemyPlayer(other) and other.Character then
			bestPart, bestScore = evaluateModelTarget(
				other.Character, myRoot, camera, useFovFilter, fovCenter, maxPx, bestPart, bestScore
			)
		end
	end

	if state.includeTestNPCs then
		local okTags, taggedList = pcall(function()
			return CollectionService:GetTagged("TestNPC")
		end)
		if okTags and type(taggedList) == "table" then
			for _, tagged in ipairs(taggedList) do
				if tagged:IsA("Model") then
					bestPart, bestScore = evaluateModelTarget(
						tagged, myRoot, camera, useFovFilter, fovCenter, maxPx, bestPart, bestScore
					)
				end
			end
		end
	end

	return bestPart
end

local function getOrbitTargetPart()
	local picked = getSelectedPlayer()
	if picked and picked.Character then
		local part = picked.Character:FindFirstChild("HumanoidRootPart") or getAimPart(picked.Character)
		if part and part.Parent then
			return part
		end
	end
	return findNearestTarget(false)
end

-- Direct teleport orbit: snaps CFrame around target without flying/velocity toward target
local function stepDirectTeleportOrbit(dt, now)
	if not state.orbitPlayer or cleanedUp or not startupReady then
		return
	end
	local stepInterval = math.clamp(tonumber(config.OrbitStepRate) or 0.04, 0.015, 0.35)
	if (now - lastOrbitTpTick) < stepInterval then
		return
	end
	local myRoot = rootPart()
	local targetPart = getOrbitTargetPart()
	if not myRoot or not targetPart then
		return
	end
	lastOrbitTpTick = now
	orbitAngle += (tonumber(config.OrbitSpeed) or 5.0) * math.max(dt, stepInterval)
	local radius = math.clamp(tonumber(config.OrbitRadius) or 10, 2, 80)
	local heightOff = math.clamp(tonumber(config.OrbitHeight) or 1.5, -15, 30)
	local offset = Vector3.new(
		math.cos(orbitAngle) * radius,
		heightOff,
		math.sin(orbitAngle) * radius
	)
	local destPos = targetPart.Position + offset
	pcall(function()
		myRoot.AssemblyLinearVelocity = Vector3.zero
		myRoot.AssemblyAngularVelocity = Vector3.zero
		myRoot.CFrame = CFrame.lookAt(destPos, targetPart.Position)
	end)
end

local function teleportToTargetOnce()
	local myRoot = rootPart()
	local targetPart = getOrbitTargetPart()
	if not myRoot or not targetPart then
		return false
	end
	local dest = targetPart.Position + Vector3.new(0, 2.5, 3)
	pcall(function()
		myRoot.AssemblyLinearVelocity = Vector3.zero
		myRoot.AssemblyAngularVelocity = Vector3.zero
		myRoot.CFrame = CFrame.lookAt(dest, targetPart.Position)
	end)
	return true
end

local function triggerWalkFlingImpulse(hitPart)
	local myRoot = rootPart()
	if not myRoot or not hitPart or not hitPart:IsA("BasePart") then
		return
	end
	local power = math.clamp(tonumber(config.WalkFlingPower) or 185, 40, 600)
	local away = hitPart.Position - myRoot.Position
	local dir = away.Magnitude > 0.1 and Vector3.new(away.X, 0, away.Z).Unit or myRoot.CFrame.LookVector
	local impulse = (dir * power) + Vector3.new(0, power * 0.72, 0)
	local spin = Vector3.new(
		math.random(-40, 40),
		math.random(-55, 55),
		math.random(-40, 40)
	)
	pcall(function()
		if hitPart.Anchored then
			return
		end
		local assemblyRoot = hitPart.AssemblyRootPart or hitPart
		if assemblyRoot and not assemblyRoot.Anchored then
			assemblyRoot.AssemblyLinearVelocity = impulse
			assemblyRoot.AssemblyAngularVelocity = spin
		end
	end)
end

local function stepWalkFling(now)
	if not state.walkFling or cleanedUp or not startupReady then
		return
	end
	if (now - lastWalkFlingTick) < 0.06 then
		return
	end
	local myRoot = rootPart()
	local myChar = character()
	if not myRoot or not myChar then
		return
	end
	local speedMag = myRoot.AssemblyLinearVelocity.Magnitude
	if speedMag < 4 then
		return
	end
	lastWalkFlingTick = now
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player and other.Character and other.Character ~= myChar then
			local otherRoot = other.Character:FindFirstChild("HumanoidRootPart") or getAimPart(other.Character)
			if otherRoot and (otherRoot.Position - myRoot.Position).Magnitude <= 6.5 then
				triggerWalkFlingImpulse(otherRoot)
			end
		end
	end
end

local function restoreSpectate()
	state.spectating = false
	refreshToggle("spectating")
	local camera = workspace.CurrentCamera
	local hum = humanoid()
	if camera and hum then
		pcall(function()
			camera.CameraSubject = hum
		end)
	end
end

local function setSpectateNearest(enabled)
	state.spectating = enabled
	refreshToggle("spectating")
	local camera = workspace.CurrentCamera
	if not enabled or not camera then
		restoreSpectate()
		return true
	end
	local targetPart = getOrbitTargetPart()
	local targetModel = targetPart and targetPart:FindFirstAncestorOfClass("Model")
	local targetHum = targetModel and targetModel:FindFirstChildOfClass("Humanoid")
	if not targetHum then
		restoreSpectate()
		return false
	end
	pcall(function()
		camera.CameraSubject = targetHum
	end)
	return true
end

local function currentVehicle()
	local hum = humanoid()
	local seat = hum and hum.SeatPart
	if not seat or not seat:IsA("VehicleSeat") then
		return nil, nil, nil
	end
	local model = seat:FindFirstAncestorOfClass("Model")
	local root = (model and (model.PrimaryPart or seat)) or seat
	return model, root, seat
end

local function flingCurrentVehicle()
	local model, root, seat = currentVehicle()
	local targetPart = root or seat
	if not targetPart then
		return false
	end
	local cam = workspace.CurrentCamera
	local forward = cam and Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z) or Vector3.new(0, 0, -1)
	if forward.Magnitude < 1e-3 then
		forward = targetPart.CFrame.LookVector
	end
	forward = forward.Unit
	local power = math.clamp(config.CarFlingPower, 40, 450)
	local flingVel = (forward * power) + Vector3.new(0, power * 0.65, 0)
	local spinVel = Vector3.new(
		math.random(-25, 25),
		math.random(-35, 35),
		math.random(-25, 25)
	)
	pcall(function()
		if model and model.PrimaryPart then
			model.PrimaryPart.AssemblyLinearVelocity = flingVel
			model.PrimaryPart.AssemblyAngularVelocity = spinVel
		else
			targetPart.AssemblyLinearVelocity = flingVel
			targetPart.AssemblyAngularVelocity = spinVel
		end
	end)
	return true
end

local function destroyFly()
	if flyVelocity then
		pcall(function()
			flyVelocity:Destroy()
		end)
	end
	if flyAttachment then
		pcall(function()
			flyAttachment:Destroy()
		end)
	end
	flyVelocity, flyAttachment = nil, nil
	local hum = humanoid()
	if hum and hum.Parent and hum.PlatformStand then
		pcall(function()
			hum.PlatformStand = false
		end)
	end
end

local function setOrbitPlayer(enabled)
	state.orbitPlayer = enabled
	refreshToggle("orbitPlayer")
	if enabled then
		local myRoot = rootPart()
		local targetPart = getOrbitTargetPart()
		if not myRoot or not targetPart then
			state.orbitPlayer = false
			refreshToggle("orbitPlayer")
			return false
		end
		stepDirectTeleportOrbit(0.05, os.clock())
	end
	return true
end

local function destroyVehicleFly()
	if vehicleVelocity then
		pcall(function()
			vehicleVelocity:Destroy()
		end)
	end
	if vehicleAttachment then
		pcall(function()
			vehicleAttachment:Destroy()
		end)
	end
	vehicleVelocity, vehicleAttachment = nil, nil
end

local function setCharacterFly(enabled)
	state.characterFly = enabled
	destroyFly()
	refreshToggle("characterFly")

	if not enabled then
		return true
	end

	local root = rootPart()
	local hum = humanoid()
	if not root or not hum then
		state.characterFly = false
		refreshToggle("characterFly")
		return false
	end

	pcall(function()
		hum.PlatformStand = true
	end)

	flyAttachment = Instance.new("Attachment")
	flyAttachment.Name = randomTag()
	flyAttachment.Parent = root

	flyVelocity = Instance.new("LinearVelocity")
	flyVelocity.Name = randomTag()
	flyVelocity.Attachment0 = flyAttachment
	flyVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
	flyVelocity.MaxForce = math.huge
	flyVelocity.VectorVelocity = Vector3.zero
	flyVelocity.Parent = root
	return true
end

local function setVehicleFly(enabled)
	state.vehicleFly = enabled
	destroyVehicleFly()
	refreshToggle("vehicleFly")

	if not enabled then
		return true
	end

	local _, root = currentVehicle()
	if not root then
		state.vehicleFly = false
		refreshToggle("vehicleFly")
		return false
	end

	vehicleAttachment = Instance.new("Attachment")
	vehicleAttachment.Name = randomTag()
	vehicleAttachment.Parent = root

	vehicleVelocity = Instance.new("LinearVelocity")
	vehicleVelocity.Name = randomTag()
	vehicleVelocity.Attachment0 = vehicleAttachment
	vehicleVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
	vehicleVelocity.MaxForce = math.huge
	vehicleVelocity.VectorVelocity = Vector3.zero
	vehicleVelocity.Parent = root
	return true
end

local function restoreSeatMaxSpeed(seat)
	if seat and seatBaseMaxSpeed[seat] ~= nil then
		if seat.Parent then
			pcall(function()
				seat.MaxSpeed = seatBaseMaxSpeed[seat]
			end)
		end
		seatBaseMaxSpeed[seat] = nil
	end
end

local function restoreAllSeatMaxSpeeds()
	for seat in pairs(seatBaseMaxSpeed) do
		restoreSeatMaxSpeed(seat)
	end
end

local function applyVehicleSpeed(seat)
	if not seat or not seat:IsA("VehicleSeat") then
		return
	end
	if seatBaseMaxSpeed[seat] == nil then
		seatBaseMaxSpeed[seat] = seat.MaxSpeed
	end
	pcall(function()
		seat.MaxSpeed = math.max(seatBaseMaxSpeed[seat], 1) * config.VehicleMultiplier
	end)
end

local function setVehicleSpeed(enabled)
	state.vehicleSpeed = enabled
	refreshToggle("vehicleSpeed")

	if not enabled then
		restoreAllSeatMaxSpeeds()
		return true
	end

	local _, _, seat = currentVehicle()
	if not seat then
		state.vehicleSpeed = false
		refreshToggle("vehicleSpeed")
		return false
	end

	applyVehicleSpeed(seat)
	return true
end

local function rebuildCachedCharParts(model)
	table.clear(cachedCharParts)
	table.clear(savedPartCollide)
	if not model then
		return
	end
	local count = 0
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			count += 1
			if count <= 180 then
				table.insert(cachedCharParts, desc)
			end
			if desc.Name == "HumanoidRootPart" or desc.Name == "LeftFoot" or desc.Name == "RightFoot" or desc.Name == "Left Leg" or desc.Name == "Right Leg" then
				addConnection(desc.Touched:Connect(function(hit)
					if state.walkFling and hit and hit.Parent then
						local hitModel = hit:FindFirstAncestorOfClass("Model")
						if hitModel and hitModel ~= character() then
							triggerWalkFlingImpulse(hit)
						end
					end
				end))
			end
		end
	end
end

local function applyNoclipStep()
	for i = #cachedCharParts, 1, -1 do
		local part = cachedCharParts[i]
		if not part or not part.Parent then
			table.remove(cachedCharParts, i)
		else
			if savedPartCollide[part] == nil then
				savedPartCollide[part] = part.CanCollide
			end
			if part.CanCollide then
				pcall(function()
					part.CanCollide = false
				end)
			end
		end
	end
end

local function restoreNoclipParts()
	for part, wasCollidable in pairs(savedPartCollide) do
		if part and part.Parent then
			pcall(function()
				part.CanCollide = wasCollidable
			end)
		end
		savedPartCollide[part] = nil
	end
end

local function setNoclip(enabled)
	state.noclip = enabled
	refreshToggle("noclip")
	if enabled then
		if #cachedCharParts == 0 then
			rebuildCachedCharParts(character())
		end
		applyNoclipStep()
	else
		restoreNoclipParts()
	end
end

local function applyJumpPower(hum)
	if not hum or not hum.Parent then
		return
	end
	pcall(function()
		if hum.UseJumpPower then
			hum.JumpPower = state.customJumpPower and config.JumpPower or DEFAULT_JUMP_POWER
		else
			hum.JumpHeight = state.customJumpPower and math.clamp(config.JumpPower * 0.144, 4, 80) or DEFAULT_JUMP_HEIGHT
		end
	end)
end

local function removeESP(model)
	local entry = espEntries[model]
	if entry then
		if entry.highlight then
			pcall(function()
				entry.highlight:Destroy()
			end)
		end
		if entry.billboard then
			pcall(function()
				entry.billboard:Destroy()
			end)
		end
	end
	espEntries[model] = nil
end

local function getEspAdornee(model)
	if not model or not model.Parent then
		return nil
	end
	return model:FindFirstChild("Head")
		or model:FindFirstChild("HumanoidRootPart")
		or model:FindFirstChild("UpperTorso")
		or model:FindFirstChild("Torso")
		or model.PrimaryPart
end

local function ensureEspEntry(model, displayName, fillColor)
	if not model or not model.Parent or model == character() or not espFolder or not espFolder.Parent then
		return
	end
	local adornee = getEspAdornee(model)
	if not adornee then
		return
	end

	local entry = espEntries[model]
	if not entry then
		local highlight = Instance.new("Highlight")
		highlight.Name = randomTag()
		highlight.FillColor = fillColor
		highlight.OutlineColor = Color3.fromRGB(241, 245, 249)
		highlight.FillTransparency = 0.52
		highlight.OutlineTransparency = 0.12
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.Adornee = model
		highlight.Parent = espFolder

		local billboard = Instance.new("BillboardGui")
		billboard.Name = randomTag()
		billboard.Adornee = adornee
		billboard.Size = UDim2.fromOffset(152, 26)
		billboard.StudsOffset = Vector3.new(0, 2.4, 0)
		billboard.AlwaysOnTop = true
		billboard.MaxDistance = 1400
		billboard.Parent = espFolder

		local tagLabel = Instance.new("TextLabel")
		tagLabel.Size = UDim2.fromScale(1, 1)
		tagLabel.BackgroundColor3 = Color3.fromRGB(10, 13, 20)
		tagLabel.BackgroundTransparency = 0.35
		tagLabel.TextColor3 = fillColor
		tagLabel.TextSize = 11
		tagLabel.Font = Enum.Font.GothamBold
		tagLabel.Text = displayName
		tagLabel.Parent = billboard

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 4)
		corner.Parent = tagLabel

		local stroke = Instance.new("UIStroke")
		stroke.Color = fillColor
		stroke.Thickness = 1
		stroke.Transparency = 0.35
		stroke.Parent = tagLabel

		entry = {
			highlight = highlight,
			billboard = billboard,
			label = tagLabel,
			displayName = displayName,
			color = fillColor,
		}
		espEntries[model] = entry
	else
		entry.displayName = displayName
		entry.color = fillColor
		if entry.highlight and entry.highlight.Parent then
			entry.highlight.FillColor = fillColor
			entry.highlight.Adornee = model
		end
		if entry.billboard and entry.billboard.Parent then
			entry.billboard.Adornee = adornee
		end
		if entry.label and entry.label.Parent then
			entry.label.TextColor3 = fillColor
			local stroke = entry.label:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = fillColor
			end
		end
	end
end

updateESP = function()
	if cleanedUp or not startupReady then
		return
	end

	local validTargets = {}
	if state.playerESP then
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player and other.Character then
				local hum = other.Character:FindFirstChildOfClass("Humanoid")
				if not hum or hum.Health > 0 then
					local isPicked = (selectedPlayerUserId == other.UserId)
					validTargets[other.Character] = {
						name = (isPicked and "★ " or "") .. (other.DisplayName or other.Name),
						color = isPicked and Color3.fromRGB(250, 204, 21)
							or (isEnemyPlayer(other)
								and Color3.fromRGB(244, 63, 94)
								or Color3.fromRGB(16, 185, 129)),
					}
				end
			end
		end
	end
	if state.npcESP then
		local okTags, taggedList = pcall(function()
			return CollectionService:GetTagged("TestNPC")
		end)
		if okTags and type(taggedList) == "table" then
			for _, tagged in ipairs(taggedList) do
				if tagged:IsA("Model") and tagged ~= character() and not validTargets[tagged] then
					local hum = tagged:FindFirstChildOfClass("Humanoid")
					if not hum or hum.Health > 0 then
						validTargets[tagged] = {
							name = tagged.Name or "TestNPC",
							color = accent().Text,
						}
					end
				end
			end
		end
	end

	for model in pairs(espEntries) do
		local infoData = validTargets[model]
		if not infoData or not model.Parent then
			removeESP(model)
		end
	end

	for model, infoData in pairs(validTargets) do
		ensureEspEntry(model, infoData.name, infoData.color)
	end
end

local function refreshEspLabels(now)
	if now - lastEspTextTick < 0.12 then
		return
	end
	lastEspTextTick = now
	local myRoot = rootPart()
	for model, entry in pairs(espEntries) do
		if not model or not model.Parent or not entry.label or not entry.label.Parent then
			removeESP(model)
		else
			local hum = model:FindFirstChildOfClass("Humanoid")
			local hpPct = (hum and hum.MaxHealth > 0) and math.clamp(math.floor((hum.Health / hum.MaxHealth) * 100 + 0.5), 0, 100) or 100
			local adornee = getEspAdornee(model)
			local distText = ""
			if myRoot and adornee then
				local studs = math.floor((adornee.Position - myRoot.Position).Magnitude + 0.5)
				distText = string.format(" [%dm]", studs)
			end
			entry.label.Text = string.format("%s | %d%%%s", entry.displayName, hpPct, distText)
		end
	end
end

local function pruneStaleTables()
	for seat in pairs(seatBaseMaxSpeed) do
		if not seat or not seat.Parent then
			seatBaseMaxSpeed[seat] = nil
		end
	end
	for part in pairs(savedPartCollide) do
		if not part or not part.Parent then
			savedPartCollide[part] = nil
		end
	end
	for i = #cachedCharParts, 1, -1 do
		local p = cachedCharParts[i]
		if not p or not p.Parent then
			table.remove(cachedCharParts, i)
		end
	end
end

local gcScanRunning = false
local function scanAndNeutralizeAdonisAsync(onComplete)
	if gcScanRunning then
		return
	end
	if not hasGetGC or type(hookfunction) ~= "function" then
		if onComplete then
			onComplete(0)
		end
		return
	end
	gcScanRunning = true
	task.spawn(function()
		local hits = 0
		local ok, gcList = pcall(getgc, false)
		if ok and type(gcList) == "table" then
			local total = #gcList
			for i = 1, total do
				if cleanedUp then
					break
				end
				local fn = gcList[i]
				if type(fn) == "function" and (type(islclosure) ~= "function" or islclosure(fn)) then
					local infoOk, fnInfo = pcall(debug.getinfo, fn)
					if infoOk and type(fnInfo) == "table" and type(fnInfo.source) == "string" then
						local srcLower = string.lower(fnInfo.source)
						if string.find(srcLower, "adonis", 1, true) or string.find(srcLower, "anticheat", 1, true) then
							local nameLower = string.lower(tostring(fnInfo.name or ""))
							if nameLower == "detected" or nameLower == "kill" then
								pcall(function()
									hookfunction(fn, wrapClosure(function(action)
										if action ~= "_" then
											bypassStats.neutralizedFuncs += 1
										end
										return true
									end))
									hits += 1
								end)
							end
						end
					end
				end
				if i % 450 == 0 then
					task.wait()
				end
			end
		end
		bypassStats.neutralizedFuncs += hits
		gcScanRunning = false
		if onComplete then
			onComplete(hits)
		end
	end)
end

local SUSPICIOUS_REMOTE_TOKENS = {
	"adonis",
	"anticheat",
	"anti_cheat",
	"exploit",
	"detection",
	"detected",
	"tamper",
	"kick",
	"ban",
}

local function isSuspiciousRemoteCall(remote, args)
	if not remote or typeof(remote) ~= "Instance" then
		return false
	end
	local nameLower = string.lower(tostring(remote.Name))
	for _, token in ipairs(SUSPICIOUS_REMOTE_TOKENS) do
		if string.find(nameLower, token, 1, true) then
			return true
		end
	end
	for i = 1, math.min(#args, 3) do
		local v = args[i]
		if type(v) == "string" then
			local strLower = string.lower(v)
			for _, token in ipairs(SUSPICIOUS_REMOTE_TOKENS) do
				if string.find(strLower, token, 1, true) then
					return true
				end
			end
		end
	end
	return false
end

local hooksInstalled = false
local function ensureHooksInstalled()
	if hooksInstalled or not hasHookMetamethod then
		return hooksInstalled
	end

	local oldIndex
	local oldNamecall

	local function getSilentTargetPos()
		if cleanedUp or not state.silentAim then
			return nil
		end
		if UserInputService:GetFocusedTextBox() then
			return nil
		end
		local part = findNearestTarget(true)
		return part and getPredictedPosition(part) or nil
	end

	local okIdx = pcall(function()
		oldIndex = hookmetamethod(game, "__index", wrapClosure(function(self, key)
			if cleanedUp or (not state.acPropertySpoof and not state.silentAim) or checkcaller() then
				return oldIndex(self, key)
			end

			if state.acPropertySpoof then
				if self == activeHumanoid then
					if key == "WalkSpeed" and (state.walkSpeed or state.infiniteSpeed or state.shiftBoost) then
						bypassStats.spoofedReads += 1
						return DEFAULT_WALK_SPEED
					elseif key == "JumpPower" and state.customJumpPower then
						bypassStats.spoofedReads += 1
						return DEFAULT_JUMP_POWER
					elseif key == "JumpHeight" and state.customJumpPower then
						bypassStats.spoofedReads += 1
						return DEFAULT_JUMP_HEIGHT
					elseif key == "PlatformStand" and state.characterFly then
						bypassStats.spoofedReads += 1
						return false
					end
				elseif state.noclip and key == "CanCollide" and savedPartCollide[self] ~= nil then
					bypassStats.spoofedReads += 1
					return savedPartCollide[self]
				elseif self == activeCamera and key == "FieldOfView" and state.customFOV then
					bypassStats.spoofedReads += 1
					return oldFOV
				elseif state.vehicleSpeed and key == "MaxSpeed" and seatBaseMaxSpeed[self] ~= nil then
					bypassStats.spoofedReads += 1
					return seatBaseMaxSpeed[self]
				end
			end

			if state.silentAim and activeMouse and self == activeMouse then
				if key == "Hit" or key == "hit" then
					local targetPos = getSilentTargetPos()
					if targetPos then
						return CFrame.new(targetPos)
					end
				elseif key == "UnitRay" or key == "unitRay" then
					local targetPos = getSilentTargetPos()
					if targetPos then
						local realRay = oldIndex(self, key)
						if typeof(realRay) == "Ray" and realRay.Origin.Magnitude > 0 then
							local dir = (targetPos - realRay.Origin)
							if dir.Magnitude > 1e-4 then
								return Ray.new(realRay.Origin, dir.Unit)
							end
						end
					end
				end
			end

			return oldIndex(self, key)
		end))
	end)

	local okNc = pcall(function()
		oldNamecall = hookmetamethod(game, "__namecall", wrapClosure(function(self, ...)
			if cleanedUp or (not state.acBlockKick and not state.acFilterRemotes and not state.silentAim) or checkcaller() then
				return oldNamecall(self, ...)
			end

			local method = tostring(getnamecallmethod() or "")
			local cleanMethod = string.match(method, "^([%a_]+)") or method

			if state.acBlockKick and self == player and (cleanMethod == "Kick" or cleanMethod == "kick") then
				bypassStats.blockedKicks += 1
				return nil
			end

			if state.acFilterRemotes and (cleanMethod == "FireServer" or cleanMethod == "InvokeServer") then
				local args = { ... }
				if isSuspiciousRemoteCall(self, args) then
					bypassStats.blockedRemotes += 1
					if cleanMethod == "InvokeServer" then
						return nil
					end
					return
				end
			end

			if state.silentAim and self == workspace then
				if cleanMethod == "Raycast" then
					local targetPos = getSilentTargetPos()
					if targetPos then
						local args = { ... }
						if typeof(args[1]) == "Vector3" and typeof(args[2]) == "Vector3" then
							local origin = args[1]
							local len = math.max(args[2].Magnitude, 1)
							local dir = (targetPos - origin)
							if dir.Magnitude > 1e-4 then
								args[2] = dir.Unit * len
								return oldNamecall(self, table.unpack(args))
							end
						end
					end
				elseif cleanMethod == "FindPartOnRay" or cleanMethod == "FindPartOnRayWithIgnoreList" or cleanMethod == "FindPartOnRayWithWhitelist" then
					local targetPos = getSilentTargetPos()
					if targetPos then
						local args = { ... }
						if typeof(args[1]) == "Ray" then
							local ray = args[1]
							local len = math.max(ray.Direction.Magnitude, 1)
							local dir = (targetPos - ray.Origin)
							if dir.Magnitude > 1e-4 then
								args[1] = Ray.new(ray.Origin, dir.Unit * len)
								return oldNamecall(self, table.unpack(args))
							end
						end
					end
				end
			end

			return oldNamecall(self, ...)
		end))
	end)

	hooksInstalled = (okIdx and okNc)
	return hooksInstalled
end

local function make(className, properties, parent)
	local object = Instance.new(className)
	for key, value in pairs(properties) do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function attachGradient(parent, c1, c2, rotation)
	return make("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, c1),
			ColorSequenceKeypoint.new(1, c2),
		}),
		Rotation = rotation or 0,
	}, parent)
end

local function resolveGuiParent()
	if hasGetHui then
		local okHui, hui = pcall(gethui)
		if okHui and typeof(hui) == "Instance" then
			return hui, "gethui"
		end
	end

	local okCore, coreTarget = pcall(function()
		local folder = Instance.new("Folder")
		folder.Name = randomTag()
		folder.Parent = CoreGui
		return folder
	end)
	if okCore and coreTarget then
		return coreTarget, "CoreGui"
	end

	local fallback = player:FindFirstChild("PlayerGui")
	if not fallback then
		fallback = Instance.new("Folder")
		fallback.Name = randomTag()
		task.spawn(function()
			local pg = player:WaitForChild("PlayerGui", 15)
			if pg and not cleanedUp and gui and gui.Parent == fallback then
				pcall(function()
					gui.Parent = pg
					fallback:Destroy()
				end)
			end
		end)
	end
	return fallback, "PlayerGui"
end

local guiParent, guiHostName = resolveGuiParent()

gui = make("ScreenGui", {
	Name = randomTag(),
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 999,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, guiParent)

espFolder = make("Folder", {
	Name = randomTag(),
}, gui)

curveFolder = make("Folder", {
	Name = randomTag(),
}, gui)

for idx = 1, CURVE_SEGMENTS do
	local ratio = idx / (CURVE_SEGMENTS + 1)
	local sz = math.clamp(math.floor(10 - (ratio * 5)), 5, 10)
	local dot = make("Frame", {
		Name = randomTag(),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(sz, sz),
		BackgroundColor3 = accent().Secondary,
		BackgroundTransparency = ratio * 0.25,
		ZIndex = 48,
		BorderSizePixel = 0,
		Visible = false,
	}, curveFolder)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
	table.insert(curveNodes, dot)
end

fovCircleFrame = make("Frame", {
	Name = randomTag(),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(240, 240),
	BackgroundColor3 = accent().Primary,
	BackgroundTransparency = 0.92,
	ZIndex = 50,
	Active = false,
	Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, fovCircleFrame)
fovStroke = make("UIStroke", {
	Color = accent().Primary,
	Thickness = 2,
	Transparency = 0.1,
}, fovCircleFrame)

fovCenterDot = make("Frame", {
	Name = randomTag(),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(6, 6),
	BackgroundColor3 = accent().Text,
	ZIndex = 52,
	BorderSizePixel = 0,
}, fovCircleFrame)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, fovCenterDot)

fovDragHandle = make("TextButton", {
	Name = randomTag(),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 1, 18),
	Size = UDim2.fromOffset(112, 24),
	BackgroundColor3 = Color3.fromRGB(15, 20, 31),
	Text = "✥ DRAG FOV",
	TextColor3 = accent().Text,
	TextSize = 10,
	Font = Enum.Font.GothamBold,
	ZIndex = 55,
	AutoButtonColor = false,
	BorderSizePixel = 0,
	Visible = false,
}, fovCircleFrame)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, fovDragHandle)
make("UIStroke", { Color = accent().Primary, Thickness = 1.1, Transparency = 0.25 }, fovDragHandle)

do
	local draggingFov = false
	local fovDragStart
	local fovStartPos

	local function beginFovDrag(input)
		if not state.dragFOVCircle then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			draggingFov = true
			fovDragStart = input.Position
			local center = getFovCenterPx(workspace.CurrentCamera)
			fovStartPos = UDim2.fromOffset(center.X, center.Y)
			fovCircleFrame.Position = fovStartPos
			fovCustomPos = fovStartPos
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					draggingFov = false
				end
			end)
		end
	end

	fovCircleFrame.InputBegan:Connect(beginFovDrag)
	fovDragHandle.InputBegan:Connect(beginFovDrag)

	addConnection(UserInputService.InputChanged:Connect(function(input)
		if draggingFov and (input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - fovDragStart
			local camera = workspace.CurrentCamera
			local maxX = camera and camera.ViewportSize.X or 1920
			local maxY = camera and camera.ViewportSize.Y or 1080
			local newX = math.clamp(fovStartPos.X.Offset + delta.X, 0, maxX)
			local newY = math.clamp(fovStartPos.Y.Offset + delta.Y, 0, maxY)
			fovCustomPos = UDim2.fromOffset(newX, newY)
			fovCircleFrame.Position = fovCustomPos
		end
	end))
end

dockPill = make("TextButton", {
	Name = randomTag(),
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 14),
	Size = UDim2.fromOffset(192, 36),
	BackgroundColor3 = Color3.fromRGB(11, 14, 22),
	Text = "◆  BLACKGLASS  v3.3",
	TextColor3 = accent().Text,
	TextSize = 11,
	Font = Enum.Font.GothamBold,
	ZIndex = 40,
	AutoButtonColor = false,
	BorderSizePixel = 0,
	Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, dockPill)
make("UIStroke", { Color = accent().Primary, Thickness = 1.4, Transparency = 0.15 }, dockPill)

setMenuVisible = function(vis)
	if not main then
		return
	end
	main.Visible = vis
	if dockPill then
		dockPill.Visible = not vis
	end
end

dockPill.MouseButton1Click:Connect(function()
	setMenuVisible(true)
end)

main = make("Frame", {
	Name = randomTag(),
	Size = UDim2.fromOffset(860, 580),
	Position = UDim2.new(0.5, -430, 0.5, -290),
	BackgroundColor3 = Color3.fromRGB(8, 10, 16),
	ZIndex = 10,
	BorderSizePixel = 0,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 14) }, main)
mainStroke = make("UIStroke", { Color = accent().Primary, Thickness = 1.5, Transparency = 0.18 }, main)
attachGradient(main, Color3.fromRGB(14, 18, 29), Color3.fromRGB(6, 8, 13), 135)
uiScale = make("UIScale", { Scale = config.MenuScale }, main)

local titleBar = make("Frame", {
	Name = randomTag(),
	Size = UDim2.new(1, 0, 0, 56),
	BackgroundColor3 = Color3.fromRGB(12, 16, 25),
	ZIndex = 12,
	BorderSizePixel = 0,
}, main)
make("UICorner", { CornerRadius = UDim.new(0, 14) }, titleBar)
attachGradient(titleBar, Color3.fromRGB(20, 26, 41), Color3.fromRGB(10, 13, 21), 90)

make("Frame", {
	Size = UDim2.new(1, 0, 0, 1),
	Position = UDim2.new(0, 0, 1, -1),
	BackgroundColor3 = Color3.fromRGB(28, 37, 54),
	BorderSizePixel = 0,
}, titleBar)

local accentBadge = make("Frame", {
	Size = UDim2.fromOffset(6, 30),
	Position = UDim2.fromOffset(14, 13),
	BackgroundColor3 = accent().Primary,
	BorderSizePixel = 0,
}, titleBar)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, accentBadge)

titleLabel = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(28, 8),
	Size = UDim2.new(0, 195, 0, 20),
	Font = Enum.Font.GothamBold,
	Text = "BLACKGLASS  //  V3.3",
	TextColor3 = Color3.fromRGB(248, 250, 252),
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
}, titleBar)

subtitleLabel = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(28, 28),
	Size = UDim2.new(0, 195, 0, 16),
	Font = Enum.Font.Code,
	Text = "MOVEMENT  •  TP ORBIT & FLING",
	TextColor3 = Color3.fromRGB(100, 116, 139),
	TextSize = 9,
	TextXAlignment = Enum.TextXAlignment.Left,
}, titleBar)

local function makeChip(xOffset, width, text, textColor)
	local chip = make("TextLabel", {
		BackgroundColor3 = Color3.fromRGB(9, 12, 19),
		Position = UDim2.new(0, xOffset, 0.5, -12),
		Size = UDim2.fromOffset(width, 24),
		Font = Enum.Font.Code,
		Text = text,
		TextColor3 = textColor or Color3.fromRGB(148, 163, 184),
		TextSize = 10,
		BorderSizePixel = 0,
	}, titleBar)
	make("UICorner", { CornerRadius = UDim.new(0, 7) }, chip)
	make("UIStroke", { Color = Color3.fromRGB(28, 37, 54), Thickness = 1 }, chip)
	return chip
end

activeChipLabel = makeChip(226, 72, "ACT: 0", accent().Text)
speedChipLabel = makeChip(304, 82, "SPD: 64", Color3.fromRGB(125, 211, 252))
bypassBadgeLabel = makeChip(
	392,
	120,
	hasHookMetamethod and "SHIELD: STANDBY" or "SHIELD: BASIC",
	hasHookMetamethod and Color3.fromRGB(52, 211, 153) or Color3.fromRGB(251, 191, 36)
)

statusLabel = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.new(1, -192, 0, 0),
	Size = UDim2.fromOffset(76, 56),
	Font = Enum.Font.Code,
	Text = "FPS:60",
	TextColor3 = Color3.fromRGB(148, 163, 184),
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Right,
}, titleBar)

local minButton = make("TextButton", {
	Size = UDim2.fromOffset(28, 28),
	Position = UDim2.new(1, -110, 0.5, -14),
	BackgroundColor3 = Color3.fromRGB(22, 30, 45),
	Text = "-",
	TextColor3 = Color3.fromRGB(226, 232, 240),
	TextSize = 16,
	Font = Enum.Font.GothamBold,
	BorderSizePixel = 0,
}, titleBar)
make("UICorner", { CornerRadius = UDim.new(0, 7) }, minButton)

local panicButton = make("TextButton", {
	Size = UDim2.fromOffset(38, 28),
	Position = UDim2.new(1, -76, 0.5, -14),
	BackgroundColor3 = Color3.fromRGB(22, 30, 45),
	Text = "OFF",
	TextColor3 = Color3.fromRGB(251, 191, 36),
	TextSize = 10,
	Font = Enum.Font.GothamBold,
	BorderSizePixel = 0,
}, titleBar)
make("UICorner", { CornerRadius = UDim.new(0, 7) }, panicButton)

local closeButton = make("TextButton", {
	Size = UDim2.fromOffset(28, 28),
	Position = UDim2.new(1, -34, 0.5, -14),
	BackgroundColor3 = Color3.fromRGB(190, 24, 93),
	Text = "×",
	TextColor3 = Color3.new(1, 1, 1),
	TextSize = 18,
	Font = Enum.Font.GothamBold,
	BorderSizePixel = 0,
}, titleBar)
make("UICorner", { CornerRadius = UDim.new(0, 7) }, closeButton)

bodyRow = make("Frame", {
	Name = randomTag(),
	Position = UDim2.fromOffset(12, 66),
	Size = UDim2.new(1, -24, 1, -78),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
}, main)

local sidebar = make("Frame", {
	Position = UDim2.fromOffset(0, 0),
	Size = UDim2.new(0, 178, 1, 0),
	BackgroundColor3 = Color3.fromRGB(11, 15, 23),
	BorderSizePixel = 0,
}, bodyRow)
make("UICorner", { CornerRadius = UDim.new(0, 11) }, sidebar)
make("UIStroke", { Color = Color3.fromRGB(25, 34, 50), Thickness = 1 }, sidebar)
make("UIListLayout", {
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, sidebar)
make("UIPadding", {
	PaddingTop = UDim.new(0, 10),
	PaddingLeft = UDim.new(0, 10),
	PaddingRight = UDim.new(0, 10),
	PaddingBottom = UDim.new(0, 10),
}, sidebar)

local rightPane = make("Frame", {
	Position = UDim2.fromOffset(188, 0),
	Size = UDim2.new(1, -384, 1, 0),
	BackgroundTransparency = 1,
}, bodyRow)

inspectorCard = make("Frame", {
	Name = randomTag(),
	Position = UDim2.new(1, -186, 0, 0),
	Size = UDim2.new(0, 186, 1, 0),
	BackgroundColor3 = Color3.fromRGB(11, 15, 23),
	BorderSizePixel = 0,
}, bodyRow)
make("UICorner", { CornerRadius = UDim.new(0, 11) }, inspectorCard)
make("UIStroke", { Color = Color3.fromRGB(25, 34, 50), Thickness = 1 }, inspectorCard)

make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(10, 10),
	Size = UDim2.new(1, -20, 0, 20),
	Font = Enum.Font.GothamBold,
	Text = "LIVE TELEMETRY",
	TextColor3 = accent().Text,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
}, inspectorCard)

inspectorText = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(10, 34),
	Size = UDim2.new(1, -20, 1, -44),
	Font = Enum.Font.Code,
	Text = "",
	TextColor3 = Color3.fromRGB(148, 163, 184),
	TextSize = 10,
	TextWrapped = true,
	TextYAlignment = Enum.TextYAlignment.Top,
	TextXAlignment = Enum.TextXAlignment.Left,
}, inspectorCard)

refreshInspector = function()
	if not inspectorText or not inspectorText.Parent then
		return
	end
	local tool = equippedTool()
	local heldName = tool and tool.Name or "None"
	local prefName = (config.PreferredToolName ~= "" and config.PreferredToolName) or "Auto"
	local activeList = {}
	for k, v in pairs(state) do
		if v == true and not string.match(k, "^ac") and k ~= "teamCheck" and k ~= "includeTestNPCs" and k ~= "dragFOVCircle" then
			table.insert(activeList, k)
		end
	end
	table.sort(activeList)
	local modsSummary = (#activeList > 0) and table.concat(activeList, "\n• ") or "none"

	inspectorText.Text = string.format(
		"TARGET: %s\nTP ORB: %s\nFLING : %s (%d)\nRAPID : %s (%.3fs)\nGTOOL : %s\nHELD  : %s\nPREF  : %s\nSILENT: %s\n\nACTIVE:\n• %s",
		getSelectedPlayerName(),
		state.orbitPlayer and "TP ON" or "OFF",
		state.walkFling and "WALK ON" or "OFF",
		config.WalkFlingPower or 185,
		state.rapidFire and "ON" or "OFF",
		tonumber(config.RapidFireDelay) or 0,
		state.forcegtool and "ON" or "OFF",
		heldName,
		prefName,
		state.silentAim and "ON" or "OFF",
		modsSummary
	)
end

local toolBar = make("Frame", {
	Size = UDim2.new(1, 0, 0, 38),
	BackgroundColor3 = Color3.fromRGB(11, 15, 23),
	BorderSizePixel = 0,
}, rightPane)
make("UICorner", { CornerRadius = UDim.new(0, 9) }, toolBar)
make("UIStroke", { Color = Color3.fromRGB(25, 34, 50), Thickness = 1 }, toolBar)

searchBox = make("TextBox", {
	Position = UDim2.fromOffset(8, 6),
	Size = UDim2.new(1, -244, 0, 26),
	BackgroundColor3 = Color3.fromRGB(17, 23, 35),
	PlaceholderText = "Filter modules, toggles, sliders...",
	PlaceholderColor3 = Color3.fromRGB(100, 116, 139),
	Text = "",
	TextColor3 = Color3.fromRGB(241, 245, 249),
	TextSize = 11,
	Font = Enum.Font.Gotham,
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
}, toolBar)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, searchBox)

local function makeQuickBtn(offsetFromRight, width, label, onClick)
	local b = make("TextButton", {
		Size = UDim2.fromOffset(width, 26),
		Position = UDim2.new(1, offsetFromRight, 0.5, -13),
		BackgroundColor3 = accent().Soft,
		Text = label,
		TextColor3 = accent().Text,
		TextSize = 10,
		Font = Enum.Font.GothamBold,
		BorderSizePixel = 0,
	}, toolBar)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
	make("UIStroke", { Color = accent().Primary, Thickness = 1, Transparency = 0.45 }, b)
	b.MouseButton1Click:Connect(onClick)
	return b
end

makeQuickBtn(-226, 68, "FLING ON", function()
	state.walkFling = true
	refreshToggle("walkFling")
	refreshInspector()
end)

makeQuickBtn(-150, 68, "TP ORB", function()
	setOrbitPlayer(not state.orbitPlayer)
	refreshInspector()
end)

makeQuickBtn(-74, 66, "500 SPD", function()
	config.WalkSpeed = MAX_SPEED_CAP
	state.walkSpeed = true
	state.infiniteSpeed = true
	enforceWalkSpeed(humanoid())
	if activePage == "Movement" then
		renderPage("Movement")
	end
	refreshInspector()
end)

local content = make("ScrollingFrame", {
	Position = UDim2.fromOffset(0, 46),
	Size = UDim2.new(1, 0, 1, -46),
	BackgroundColor3 = Color3.fromRGB(11, 15, 23),
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = accent().Primary,
	CanvasSize = UDim2.fromOffset(0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, rightPane)
make("UICorner", { CornerRadius = UDim.new(0, 11) }, content)
make("UIStroke", { Color = Color3.fromRGB(25, 34, 50), Thickness = 1 }, content)
make("UIListLayout", {
	Padding = UDim.new(0, 8),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, content)
make("UIPadding", {
	PaddingTop = UDim.new(0, 12),
	PaddingLeft = UDim.new(0, 12),
	PaddingRight = UDim.new(0, 12),
	PaddingBottom = UDim.new(0, 12),
}, content)

local function matchesSearch(label)
	if searchQuery == "" then
		return true
	end
	return string.find(string.lower(label), searchQuery, 1, true) ~= nil
end

local function refreshNavStyles()
	local pal = accent()
	for label, btn in pairs(navButtons) do
		local selected = (label == activePage)
		tweenProp(btn, {
			BackgroundColor3 = selected and pal.Primary or Color3.fromRGB(18, 24, 36),
			TextColor3 = selected and Color3.new(1, 1, 1) or Color3.fromRGB(186, 198, 214),
		}, 0.14)
	end
	if subtitleLabel then
		subtitleLabel.Text = string.upper(activePage) .. "  •  TP ORBIT & FLING"
	end
end

local function applyTheme()
	local pal = accent()
	if mainStroke then
		mainStroke.Color = pal.Primary
	end
	if dockPill then
		dockPill.TextColor3 = pal.Text
		local dockStroke = dockPill:FindFirstChildOfClass("UIStroke")
		if dockStroke then
			dockStroke.Color = pal.Primary
		end
	end
	if inspectorCard then
		for _, child in ipairs(inspectorCard:GetChildren()) do
			if child:IsA("TextLabel") and child.Text == "LIVE TELEMETRY" then
				child.TextColor3 = pal.Text
			end
		end
	end
	if accentBadge then
		accentBadge.BackgroundColor3 = pal.Primary
	end
	if activeChipLabel then
		activeChipLabel.TextColor3 = pal.Text
	end
	if content then
		content.ScrollBarImageColor3 = pal.Primary
	end
	if fovStroke then
		fovStroke.Color = pal.Primary
	end
	if fovCenterDot then
		fovCenterDot.BackgroundColor3 = pal.Text
	end
	if fovDragHandle then
		fovDragHandle.TextColor3 = pal.Text
		local handleStroke = fovDragHandle:FindFirstChildOfClass("UIStroke")
		if handleStroke then
			handleStroke.Color = pal.Primary
		end
	end
	for _, node in ipairs(curveNodes) do
		if node and node.Parent then
			node.BackgroundColor3 = pal.Secondary
		end
	end
	if uiScale then
		uiScale.Scale = config.MenuScale
	end
	refreshNavStyles()
	syncFovVisual()
	updateESP()
	refreshInspector()
end

local function clearContent()
	table.clear(toggleUpdaters)
	for _, child in ipairs(content:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function heading(text)
	if searchQuery ~= "" then
		return
	end
	local wrap = make("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -4, 0, 22),
	}, content)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, 0),
		Font = Enum.Font.GothamBold,
		Text = text,
		TextColor3 = accent().Text,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, wrap)
end

local function rowFrame(height)
	local frame = make("Frame", {
		Size = UDim2.new(1, -4, 0, height or 42),
		BackgroundColor3 = Color3.fromRGB(17, 23, 34),
		BorderSizePixel = 0,
	}, content)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, frame)
	local stroke = make("UIStroke", { Color = Color3.fromRGB(30, 40, 56), Thickness = 1 }, frame)
	frame.MouseEnter:Connect(function()
		tweenProp(frame, { BackgroundColor3 = Color3.fromRGB(23, 31, 46) }, 0.12)
		tweenProp(stroke, { Color = accent().Primary, Transparency = 0.45 }, 0.12)
	end)
	frame.MouseLeave:Connect(function()
		tweenProp(frame, { BackgroundColor3 = Color3.fromRGB(17, 23, 34) }, 0.12)
		tweenProp(stroke, { Color = Color3.fromRGB(30, 40, 56), Transparency = 0 }, 0.12)
	end)
	return frame
end

local function info(text)
	if searchQuery ~= "" then
		return
	end
	local card = make("Frame", {
		Size = UDim2.new(1, -4, 0, 44),
		BackgroundColor3 = Color3.fromRGB(13, 18, 28),
		BorderSizePixel = 0,
	}, content)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, card)
	make("UIStroke", { Color = Color3.fromRGB(24, 33, 47), Thickness = 1 }, card)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -20, 1, -8),
		Font = Enum.Font.Gotham,
		Text = text,
		TextColor3 = Color3.fromRGB(148, 163, 184),
		TextSize = 11,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, card)
end

local function addToggle(label, key, callback)
	if not matchesSearch(label) then
		return
	end
	local frame = rowFrame(42)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -76, 1, 0),
		Font = Enum.Font.Gotham,
		Text = label,
		TextColor3 = Color3.fromRGB(226, 232, 240),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frame)

	local track = make("TextButton", {
		Size = UDim2.fromOffset(48, 24),
		Position = UDim2.new(1, -60, 0.5, -12),
		BackgroundColor3 = state[key] and accent().Primary or Color3.fromRGB(45, 56, 75),
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, track)

	local knob = make("Frame", {
		Size = UDim2.fromOffset(18, 18),
		Position = state[key] and UDim2.fromOffset(27, 3) or UDim2.fromOffset(3, 3),
		BackgroundColor3 = Color3.fromRGB(248, 250, 252),
		BorderSizePixel = 0,
	}, track)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)

	local function syncVisual()
		if not track.Parent then
			return
		end
		local active = state[key] and true or false
		tweenProp(track, {
			BackgroundColor3 = active and accent().Primary or Color3.fromRGB(45, 56, 75),
		}, 0.14)
		tweenProp(knob, {
			Position = active and UDim2.fromOffset(27, 3) or UDim2.fromOffset(3, 3),
		}, 0.14)
	end

	toggleUpdaters[key] = syncVisual

	track.MouseButton1Click:Connect(function()
		local nextValue = not state[key]
		if callback and callback(nextValue) == false then
			syncVisual()
			return
		end
		state[key] = nextValue
		syncVisual()
		refreshInspector()
	end)
end

local function addActionButton(label, buttonText, callback)
	if not matchesSearch(label .. " " .. buttonText) then
		return
	end
	local frame = rowFrame(42)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -116, 1, 0),
		Font = Enum.Font.Gotham,
		Text = label,
		TextColor3 = Color3.fromRGB(226, 232, 240),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frame)

	local button = make("TextButton", {
		Size = UDim2.fromOffset(92, 26),
		Position = UDim2.new(1, -104, 0.5, -13),
		BackgroundColor3 = accent().Soft,
		Text = buttonText,
		TextColor3 = accent().Text,
		TextSize = 11,
		Font = Enum.Font.GothamBold,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, button)
	make("UIStroke", { Color = accent().Primary, Thickness = 1, Transparency = 0.4 }, button)

	button.MouseEnter:Connect(function()
		tweenProp(button, { BackgroundColor3 = accent().Primary, TextColor3 = Color3.new(1, 1, 1) }, 0.12)
	end)
	button.MouseLeave:Connect(function()
		tweenProp(button, { BackgroundColor3 = accent().Soft, TextColor3 = accent().Text }, 0.12)
	end)

	button.MouseButton1Click:Connect(function()
		if callback then
			callback(button)
		end
		refreshInspector()
	end)
end

local function addTextInputRow(label, key, placeholderText)
	if not matchesSearch(label) then
		return
	end
	local frame = rowFrame(42)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -160, 1, 0),
		Font = Enum.Font.Gotham,
		Text = label,
		TextColor3 = Color3.fromRGB(226, 232, 240),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frame)

	local box = make("TextBox", {
		Size = UDim2.fromOffset(140, 26),
		Position = UDim2.new(1, -152, 0.5, -13),
		BackgroundColor3 = Color3.fromRGB(11, 14, 21),
		PlaceholderText = placeholderText or "",
		PlaceholderColor3 = Color3.fromRGB(100, 116, 139),
		Text = tostring(config[key] or ""),
		TextColor3 = accent().Text,
		TextSize = 11,
		Font = Enum.Font.Code,
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(0, 5) }, box)
	make("UIStroke", { Color = Color3.fromRGB(32, 41, 58), Thickness = 1 }, box)

	box.FocusLost:Connect(function()
		config[key] = tostring(box.Text or "")
		refreshInspector()
	end)
end

local function applyConfigSideEffects(key)
	if (key == "WalkSpeed" or key == "ShiftBoostSpeed") and (state.walkSpeed or state.infiniteSpeed or state.shiftBoost) then
		enforceWalkSpeed(humanoid())
	elseif key == "JumpPower" and state.customJumpPower and humanoid() then
		applyJumpPower(humanoid())
	elseif key == "VehicleMultiplier" and state.vehicleSpeed then
		local _, _, seat = currentVehicle()
		if seat then
			applyVehicleSpeed(seat)
		end
	elseif key == "FieldOfView" and state.customFOV and workspace.CurrentCamera then
		pcall(function()
			workspace.CurrentCamera.FieldOfView = config.FieldOfView
		end)
	elseif key == "AimbotFOV" then
		syncFovVisual()
	elseif key == "MenuScale" and uiScale then
		uiScale.Scale = config.MenuScale
	end
	refreshInspector()
end

local function addSlider(label, key, minimum, maximum, decimals)
	if not matchesSearch(label) then
		return
	end
	decimals = decimals or 0
	local frame = rowFrame(56)
	local currentMax = math.max(maximum, config[key] or maximum)

	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 5),
		Size = UDim2.new(1, -105, 0, 20),
		Font = Enum.Font.Gotham,
		Text = label,
		TextColor3 = Color3.fromRGB(226, 232, 240),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frame)

	local box = make("TextBox", {
		Size = UDim2.fromOffset(74, 21),
		Position = UDim2.new(1, -86, 0, 5),
		BackgroundColor3 = Color3.fromRGB(11, 14, 21),
		Text = tostring(config[key]),
		TextColor3 = accent().Text,
		TextSize = 11,
		Font = Enum.Font.Code,
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, box)
	make("UIStroke", { Color = Color3.fromRGB(32, 41, 58), Thickness = 1 }, box)

	local track = make("TextButton", {
		Position = UDim2.fromOffset(12, 35),
		Size = UDim2.new(1, -24, 0, 8),
		BackgroundColor3 = Color3.fromRGB(11, 14, 21),
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, track)

	local initAlpha = math.clamp((config[key] - minimum) / math.max(currentMax - minimum, 1e-4), 0, 1)
	local fill = make("Frame", {
		Size = UDim2.fromScale(initAlpha, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
	}, track)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
	attachGradient(fill, accent().Primary, accent().Secondary, 0)

	local thumb = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(initAlpha, 0, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Color3.fromRGB(248, 250, 252),
		BorderSizePixel = 0,
	}, track)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, thumb)
	make("UIStroke", { Color = accent().Primary, Thickness = 2 }, thumb)

	local function setValue(rawVal, allowExpandMax)
		if allowExpandMax and rawVal > currentMax then
			currentMax = math.min(rawVal, maximum)
		end
		local clamped = math.clamp(rawVal, minimum, maximum)
		if decimals > 0 then
			local mult = 10 ^ decimals
			clamped = math.floor(clamped * mult + 0.5) / mult
		else
			clamped = math.floor(clamped + 0.5)
		end
		config[key] = clamped
		box.Text = tostring(clamped)
		local alpha = math.clamp((clamped - minimum) / math.max(currentMax - minimum, 1e-4), 0, 1)
		fill.Size = UDim2.fromScale(alpha, 1)
		thumb.Position = UDim2.new(alpha, 0, 0.5, 0)
		applyConfigSideEffects(key)
	end

	local sliding = false
	local function updateFromScreenX(screenX)
		local absPos = track.AbsolutePosition.X
		local absWidth = math.max(track.AbsoluteSize.X, 1)
		local alpha = math.clamp((screenX - absPos) / absWidth, 0, 1)
		setValue(minimum + alpha * (currentMax - minimum), false)
	end

	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			sliding = true
			updateFromScreenX(input.Position.X)
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					sliding = false
				end
			end)
		end
	end)

	local slideConn
	slideConn = UserInputService.InputChanged:Connect(function(input)
		if not frame.Parent then
			if slideConn then
				slideConn:Disconnect()
			end
			return
		end
		if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch) then
			updateFromScreenX(input.Position.X)
		end
	end)

	box.FocusLost:Connect(function()
		local number = tonumber(box.Text)
		if not number then
			box.Text = tostring(config[key])
			return
		end
		setValue(number, true)
	end)
end

local function appendPlayerSelectorSection()
	heading("SELECT PLAYER TARGET (TP ORBIT / TP / FLING)")
	local others = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			table.insert(others, plr)
		end
	end
	table.sort(others, function(a, b)
		return string.lower(a.Name) < string.lower(b.Name)
	end)

	addActionButton("Selected: " .. getSelectedPlayerName(), "Auto Nearest", function(btn)
		selectedPlayerUserId = nil
		btn.Parent:FindFirstChildOfClass("TextLabel").Text = "Selected: " .. getSelectedPlayerName()
		updateESP()
		refreshInspector()
	end)

	if #others == 0 then
		info("No other players currently in server.")
		return
	end

	for _, plr in ipairs(others) do
		local labelStr = string.format("%s (@%s)", plr.DisplayName or plr.Name, plr.Name)
		if matchesSearch(labelStr) then
			local picked = (selectedPlayerUserId == plr.UserId)
			addActionButton(
				(picked and "★ " or "") .. labelStr,
				picked and "Selected" or "Select",
				function()
					if selectedPlayerUserId == plr.UserId then
						selectedPlayerUserId = nil
					else
						selectedPlayerUserId = plr.UserId
					end
					updateESP()
					refreshInspector()
					renderPage(activePage)
				end
			)
		end
	end
end

renderPage = function(name)
	activePage = name
	refreshNavStyles()
	clearContent()

	if name == "Movement" then
		heading("SPEED & LOCOMOTION (MAX 500)")
		addToggle("WalkSpeed override", "walkSpeed", function(on)
			local hum = humanoid()
			if not hum then
				return false
			end
			state.walkSpeed = on
			if on or state.infiniteSpeed then
				enforceWalkSpeed(hum)
			else
				pcall(function()
					hum.WalkSpeed = DEFAULT_WALK_SPEED
				end)
			end
		end)
		addToggle("Infinite / 500 Speed Lock", "infiniteSpeed", function(on)
			local hum = humanoid()
			if not hum then
				return false
			end
			state.infiniteSpeed = on
			if on then
				state.walkSpeed = true
				refreshToggle("walkSpeed")
				enforceWalkSpeed(hum)
			elseif not state.walkSpeed then
				pcall(function()
					hum.WalkSpeed = DEFAULT_WALK_SPEED
				end)
			end
		end)
		addSlider("WalkSpeed value (16–500)", "WalkSpeed", 16, MAX_SPEED_CAP, 0)
		addToggle("Shift Boost (Hold Shift)", "shiftBoost", function(on)
			if not on then
				wasShiftBoosting = false
				local hum = humanoid()
				if hum then
					pcall(function()
						hum.WalkSpeed = (state.walkSpeed or state.infiniteSpeed) and config.WalkSpeed or DEFAULT_WALK_SPEED
					end)
				end
			end
		end)
		addSlider("Shift Boost speed (20–500)", "ShiftBoostSpeed", 20, MAX_SPEED_CAP, 0)
		addToggle("Jump override (Power/Height)", "customJumpPower", function(on)
			local hum = humanoid()
			if not hum then
				return false
			end
			state.customJumpPower = on
			applyJumpPower(hum)
		end)
		addSlider("Jump value", "JumpPower", 25, 200, 0)
		addToggle("Infinite Jump", "infiniteJump")
		addToggle("Noclip", "noclip", function(on)
			setNoclip(on)
			return true
		end)
		addToggle("Character Fly", "characterFly", function(on)
			return setCharacterFly(on)
		end)
		addSlider("Fly speed (10–500)", "FlySpeed", 10, MAX_SPEED_CAP, 0)
		addToggle("Auto Respawn on Death", "autoRespawn")
		heading("WALK FLING & TELEPORT ORBIT")
		addToggle("Walk Fling (Touch / Move Fling)", "walkFling")
		addSlider("Walk Fling power", "WalkFlingPower", 40, 600, 0)
		addActionButton("Burst Fling Nearby Now", "Fling Now", function(btn)
			local myRoot = rootPart()
			local flungAny = false
			if myRoot then
				for _, other in ipairs(Players:GetPlayers()) do
					if other ~= player and other.Character then
						local oRoot = other.Character:FindFirstChild("HumanoidRootPart") or getAimPart(other.Character)
						if oRoot and (oRoot.Position - myRoot.Position).Magnitude <= 14 then
							triggerWalkFlingImpulse(oRoot)
							flungAny = true
						end
					end
				end
			end
			btn.Text = flungAny and "Flung!" or "None Near"
			task.delay(1, function()
				if btn and btn.Parent then
					btn.Text = "Fling Now"
				end
			end)
		end)
		addToggle("Teleport Orbit (Direct TP Around Target)", "orbitPlayer", function(on)
			return setOrbitPlayer(on)
		end)
		addSlider("Orbit radius", "OrbitRadius", 2, 80, 1)
		addSlider("Orbit speed", "OrbitSpeed", 0.5, 25, 1)
		addSlider("Orbit height offset", "OrbitHeight", -15, 30, 1)
		addSlider("TP step interval (sec)", "OrbitStepRate", 0.015, 0.35, 3)
		addActionButton("Teleport to Target (" .. getSelectedPlayerName() .. ")", "TP Now", function(btn)
			local okTp = teleportToTargetOnce()
			btn.Text = okTp and "TP'd!" or "No Target"
			task.delay(0.8, function()
				if btn and btn.Parent then
					btn.Text = "TP Now"
				end
			end)
		end)
		appendPlayerSelectorSection()
		info("Teleport Orbit directly snaps/teleports your character around the selected or nearest target without flying toward them.")
	elseif name == "Players" then
		appendPlayerSelectorSection()
		heading("QUICK ACTIONS ON SELECTED PLAYER")
		addActionButton("Teleport to Selected Player", "TP Now", function()
			teleportToTargetOnce()
		end)
		addToggle("Teleport Orbit Selected Player", "orbitPlayer", function(on)
			return setOrbitPlayer(on)
		end)
		addToggle("Spectate Selected Player", "spectating", function(on)
			return setSpectateNearest(on)
		end)
	elseif name == "Vehicle" then
		heading("VEHICLE CONTROLS")
		addSlider("Speed multiplier", "VehicleMultiplier", 1, 10, 1)
		addToggle("Vehicle speed", "vehicleSpeed", function(on)
			return setVehicleSpeed(on)
		end)
		addSlider("Vehicle fly speed (20–500)", "VehicleFlySpeed", 20, MAX_SPEED_CAP, 0)
		addToggle("Vehicle Fly", "vehicleFly", function(on)
			return setVehicleFly(on)
		end)
		addSlider("Car fling power", "CarFlingPower", 40, 450, 0)
		addActionButton("Car Fling (Current Vehicle)", "Fling Car", function(btn)
			local okFling = flingCurrentVehicle()
			btn.Text = okFling and "Flung!" or "No Seat"
			task.delay(1, function()
				if btn and btn.Parent then
					btn.Text = "Fling Car"
				end
			end)
		end)
		info("Sit in a VehicleSeat first. Car Fling applies a single clamped impulse to prevent physics crashes.")
	elseif name == "Combat" then
		heading("TARGETING, CURVE LINK & FOV")
		addToggle("Team Check", "teamCheck", function(on)
			state.teamCheck = on
			updateESP()
		end)
		addToggle("Include TestNPC Targets", "includeTestNPCs")
		addToggle("Curve Link (Cursor -> Target)", "curveLink", function(on)
			if not on then
				hideCurveNodes()
			end
		end)
		addSlider("Curve bend strength", "CurveStrength", 0, 1, 2)
		addToggle("Show FOV Circle", "showFOVCircle", function(on)
			state.showFOVCircle = on
			syncFovVisual()
		end)
		addToggle("Drag FOV Circle (Unlock Position)", "dragFOVCircle", function(on)
			state.dragFOVCircle = on
			syncFovVisual()
		end)
		addActionButton("Reset FOV Circle to Center", "Center", function()
			fovCustomPos = nil
			syncFovVisual()
		end)
		addSlider("Aimbot / Silent FOV", "AimbotFOV", 15, 180, 0)
		heading("AIM & WEAPON")
		addToggle("Camera Aimbot (Hold RMB)", "cameraAimbot")
		addSlider("Aimbot smoothness", "AimbotSmoothness", 0.05, 1, 2)
		addToggle("Silent Aim", "silentAim", function(on)
			if on and not ensureHooksInstalled() then
				return false
			end
		end)
		addSlider("Silent velocity lead (sec)", "SilentPrediction", 0, 0.5, 2)
		addToggle("Rapid Fire (Hold LMB)", "rapidFire", function(on)
			if on then
				lastRapidFireTick = 0
			end
		end)
		addToggle("forcegtool (Auto-Equip Tool)", "forcegtool")
		addTextInputRow("Preferred Tool Name", "PreferredToolName", "Any tool in Backpack")
		addSlider("Rapid fire delay (0 = zero CD)", "RapidFireDelay", 0, 0.25, 3)
		info("forcegtool auto-equips a Tool from Backpack when holding LMB with Rapid Fire enabled; delay 0 gives zero cooldown.")
	elseif name == "Visuals" then
		heading("ESP & CAMERA")
		addToggle("Player ESP (Highlight + Tag)", "playerESP", function(on)
			state.playerESP = on
			updateESP()
		end)
		addToggle("TestNPC ESP (Highlight + Tag)", "npcESP", function(on)
			state.npcESP = on
			updateESP()
		end)
		addToggle("Spectate Selected / Nearest", "spectating", function(on)
			return setSpectateNearest(on)
		end)
		addToggle("Fullbright", "fullbright", function(on)
			if on then
				pcall(function()
					Lighting.Brightness = 3
					Lighting.ClockTime = 14
					Lighting.FogEnd = 100000
					Lighting.GlobalShadows = false
				end)
			else
				for property, value in pairs(oldLighting) do
					pcall(function()
						Lighting[property] = value
					end)
				end
			end
		end)
		addToggle("Custom Field of View", "customFOV", function(on)
			local camera = workspace.CurrentCamera
			if not camera then
				return false
			end
			pcall(function()
				camera.FieldOfView = on and config.FieldOfView or oldFOV
			end)
		end)
		addSlider("Field of View", "FieldOfView", 40, 120, 0)
		info("ESP highlights players and TestNPCs, marking any selected player target with ★.")
	elseif name == "Bypass" then
		heading("CLIENT ANTI-CHEAT & ADONIS SHIELD (OPT-IN)")
		addToggle("Block Client Kick (player:Kick)", "acBlockKick", function(on)
			if on and not ensureHooksInstalled() then
				return false
			end
		end)
		addToggle("Property Spoof (WalkSpeed/Jump/Noclip/FOV)", "acPropertySpoof", function(on)
			if on and not ensureHooksInstalled() then
				return false
			end
		end)
		addToggle("Filter AC Detection Remotes", "acFilterRemotes", function(on)
			if on and not ensureHooksInstalled() then
				return false
			end
		end)
		addActionButton("Scan & Neutralize Adonis (Async)", "Scan GC", function(btn)
			if gcScanRunning then
				return
			end
			btn.Text = "Scanning..."
			scanAndNeutralizeAdonisAsync(function(hits)
				if btn and btn.Parent then
					btn.Text = "Hits: " .. tostring(hits)
					task.delay(1.5, function()
						if btn and btn.Parent then
							btn.Text = "Scan GC"
						end
					end)
				end
			end)
		end)
		info(string.format(
			"Telemetry — Spoofed Reads: %d | Blocked Kicks: %d | Filtered Remotes: %d | GC Hooks: %d",
			bypassStats.spoofedReads,
			bypassStats.blockedKicks,
			bypassStats.blockedRemotes,
			bypassStats.neutralizedFuncs
		))
	elseif name == "Settings" then
		heading("MENU & RUNTIME SETTINGS")
		addSlider("Menu scale", "MenuScale", 0.85, 1.25, 2)
		addActionButton("Toggle key: " .. config.ToggleKey.Name, "Cycle Key", function(btn)
			config.ToggleKey = (config.ToggleKey == Enum.KeyCode.Return) and Enum.KeyCode.Insert or Enum.KeyCode.Return
			btn.Parent:FindFirstChildOfClass("TextLabel").Text = "Toggle key: " .. config.ToggleKey.Name
		end)
		addActionButton("Accent: " .. config.AccentPreset, "Cycle Accent", function(btn)
			local order = { "Cobalt", "Crimson", "Emerald", "Amethyst" }
			local idx = table.find(order, config.AccentPreset) or 1
			config.AccentPreset = order[(idx % #order) + 1]
			btn.Parent:FindFirstChildOfClass("TextLabel").Text = "Accent: " .. config.AccentPreset
			applyTheme()
		end)
		addActionButton("Reset all active features", "Reset OFF", function()
			if resetAllFeatures then
				resetAllFeatures()
			end
			renderPage("Settings")
		end)
		addActionButton("Unload & cleanup script", "Unload", function()
			if cleanupAll then
				cleanupAll()
			end
		end)
		info(string.format(
			"Host: %s | hookmetamethod: %s | newcclosure: %s | getgc: %s",
			guiHostName,
			hasHookMetamethod and "YES" or "NO",
			hasNewCClosure and "YES" or "NO",
			hasGetGC and "YES" or "NO"
		))
	end
end

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	searchQuery = string.lower(string.match(searchBox.Text, "^%s*(.-)%s*$") or "")
	renderPage(activePage)
end)

resetAllFeatures = function()
	selectedPlayerUserId = nil
	state.walkSpeed = false
	state.infiniteSpeed = false
	state.shiftBoost = false
	wasShiftBoosting = false
	state.customJumpPower = false
	state.infiniteJump = false
	state.walkFling = false
	state.autoRespawn = false
	setNoclip(false)
	setCharacterFly(false)
	setOrbitPlayer(false)
	setVehicleSpeed(false)
	setVehicleFly(false)
	restoreSpectate()
	state.playerESP = false
	state.npcESP = false
	state.curveLink = false
	hideCurveNodes()
	state.showFOVCircle = false
	state.dragFOVCircle = false
	syncFovVisual()
	state.cameraAimbot = false
	state.silentAim = false
	state.rapidFire = false
	if humanoid() then
		pcall(function()
			humanoid().WalkSpeed = DEFAULT_WALK_SPEED
		end)
	end
	if state.fullbright then
		state.fullbright = false
		for property, value in pairs(oldLighting) do
			pcall(function()
				Lighting[property] = value
			end)
		end
	end
	if state.customFOV and workspace.CurrentCamera then
		state.customFOV = false
		pcall(function()
			workspace.CurrentCamera.FieldOfView = oldFOV
		end)
	end
	updateESP()
	refreshInspector()
end

local function addNavButton(label)
	local button = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = Color3.fromRGB(18, 24, 36),
		Text = "  " .. label,
		TextColor3 = Color3.fromRGB(186, 198, 214),
		TextSize = 12,
		Font = Enum.Font.GothamSemibold,
		TextXAlignment = Enum.TextXAlignment.Left,
		BorderSizePixel = 0,
	}, sidebar)
	make("UICorner", { CornerRadius = UDim.new(0, 7) }, button)
	navButtons[label] = button
	button.MouseButton1Click:Connect(function()
		renderPage(label)
	end)
end

addNavButton("Movement")
addNavButton("Players")
addNavButton("Vehicle")
addNavButton("Combat")
addNavButton("Visuals")
addNavButton("Bypass")
addNavButton("Settings")
renderPage("Movement")
applyTheme()

do
	local dragging = false
	local dragInput
	local dragStart
	local startPosition

	titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPosition = main.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)

	titleBar.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch then
			dragInput = input
		end
	end)

	addConnection(UserInputService.InputChanged:Connect(function(input)
		if dragging and (input == dragInput or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			main.Position = UDim2.new(
				startPosition.X.Scale,
				startPosition.X.Offset + delta.X,
				startPosition.Y.Scale,
				startPosition.Y.Offset + delta.Y
			)
		end
	end))
end

minButton.MouseButton1Click:Connect(function()
	minimized = not minimized
	minButton.Text = minimized and "+" or "-"
	if bodyRow then
		bodyRow.Visible = not minimized
	end
	tweenProp(main, {
		Size = minimized and UDim2.fromOffset(860, 56) or UDim2.fromOffset(860, 580),
	}, 0.16)
end)

panicButton.MouseButton1Click:Connect(function()
	resetAllFeatures()
	renderPage(activePage)
end)

closeButton.MouseButton1Click:Connect(function()
	setMenuVisible(false)
end)

addConnection(UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == config.ToggleKey or (config.ToggleKey == Enum.KeyCode.Return and input.KeyCode == Enum.KeyCode.KeypadEnter) then
		if UserInputService:GetFocusedTextBox() then
			return
		end
		setMenuVisible(not main.Visible)
	end

	if input.UserInputType == Enum.UserInputType.MouseButton1 and state.rapidFire then
		stepHoldRapidFire(os.clock())
	end

	if input.KeyCode == Enum.KeyCode.Space and state.infiniteJump then
		local hum = humanoid()
		if hum and hum:GetState() ~= Enum.HumanoidStateType.Dead then
			pcall(function()
				hum:ChangeState(Enum.HumanoidStateType.Jumping)
			end)
		end
	end
end))

addConnection(UserInputService.JumpRequest:Connect(function()
	if state.infiniteJump then
		local hum = humanoid()
		if hum and hum:GetState() ~= Enum.HumanoidStateType.Dead then
			pcall(function()
				hum:ChangeState(Enum.HumanoidStateType.Jumping)
			end)
		end
	end
end))

addConnection(RunService.Stepped:Connect(function()
	if cleanedUp or not startupReady then
		return
	end
	if state.noclip then
		applyNoclipStep()
	end
	if state.infiniteSpeed or state.shiftBoost then
		enforceWalkSpeed(humanoid())
	end
end))

addConnection(RunService.Heartbeat:Connect(function(dt)
	if cleanedUp or not startupReady then
		return
	end
	local now = os.clock()

	stepHoldRapidFire(now)
	stepWalkFling(now)

	local hum = humanoid()
	if hum then
		enforceWalkSpeed(hum)
		if state.customJumpPower then
			applyJumpPower(hum)
		end
		if state.autoRespawn and (hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead) then
			pcall(function()
				hum.Health = 0
			end)
		end
	end

	if state.characterFly then
		local root = rootPart()
		if not root or not flyVelocity then
			setCharacterFly(true)
		end
		if flyVelocity then
			local camera = workspace.CurrentCamera
			if camera then
				local direction = Vector3.zero
				if UserInputService:IsKeyDown(Enum.KeyCode.W) then
					direction += camera.CFrame.LookVector
				end
				if UserInputService:IsKeyDown(Enum.KeyCode.S) then
					direction -= camera.CFrame.LookVector
				end
				if UserInputService:IsKeyDown(Enum.KeyCode.D) then
					direction += camera.CFrame.RightVector
				end
				if UserInputService:IsKeyDown(Enum.KeyCode.A) then
					direction -= camera.CFrame.RightVector
				end
				if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
					direction += Vector3.yAxis
				end
				if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
					direction -= Vector3.yAxis
				end
				flyVelocity.VectorVelocity = direction.Magnitude > 0 and direction.Unit * config.FlySpeed or Vector3.zero
			end
		end
	end

	if state.orbitPlayer then
		stepDirectTeleportOrbit(dt, now)
	end

	local _, root, seat = currentVehicle()

	if state.vehicleSpeed then
		if seat then
			applyVehicleSpeed(seat)
		else
			setVehicleSpeed(false)
		end
	end

	if state.vehicleFly then
		if not root or not seat then
			setVehicleFly(false)
		elseif vehicleVelocity then
			pcall(function()
				root.AssemblyAngularVelocity = Vector3.zero
			end)
			local camera = workspace.CurrentCamera
			if camera then
				local direction = Vector3.zero
				if UserInputService:IsKeyDown(Enum.KeyCode.W) then
					direction += camera.CFrame.LookVector
				end
				if UserInputService:IsKeyDown(Enum.KeyCode.S) then
					direction -= camera.CFrame.LookVector
				end
				if UserInputService:IsKeyDown(Enum.KeyCode.D) then
					direction += camera.CFrame.RightVector
				end
				if UserInputService:IsKeyDown(Enum.KeyCode.A) then
					direction -= camera.CFrame.RightVector
				end
				if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
					direction += Vector3.yAxis
				end
				if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
					direction -= Vector3.yAxis
				end
				vehicleVelocity.VectorVelocity = direction.Magnitude > 0 and direction.Unit * config.VehicleFlySpeed or Vector3.zero
			end
		end
	end
end))

addConnection(RunService.RenderStepped:Connect(function(dt)
	if cleanedUp or not startupReady then
		return
	end
	local now = os.clock()
	local camera = workspace.CurrentCamera
	activeCamera = camera

	if now - lastMaintenanceTick >= 15 then
		lastMaintenanceTick = now
		pruneStaleTables()
	end

	if state.playerESP or state.npcESP then
		refreshEspLabels(now)
	end

	if now - lastStatusTick >= 0.25 then
		lastStatusTick = now
		if statusLabel and dt and dt > 0 then
			statusLabel.Text = string.format("FPS:%d", math.clamp(math.floor(1 / dt + 0.5), 1, 999))
		end
		if activeChipLabel then
			activeChipLabel.Text = string.format("ACT: %d", countActiveFeatures())
		end
		if speedChipLabel then
			local dispSpeed = getTargetWalkSpeed() or config.WalkSpeed
			speedChipLabel.Text = string.format("SPD: %d", dispSpeed)
		end
		if bypassBadgeLabel and hooksInstalled then
			local totalBlocked = bypassStats.blockedKicks + bypassStats.blockedRemotes + bypassStats.neutralizedFuncs
			bypassBadgeLabel.Text = totalBlocked > 0 and string.format("SHIELD: %d BLK", totalBlocked) or "SHIELD: ACTIVE"
		end
		refreshInspector()
	end

	local needTarget = (fovCircleFrame and fovCircleFrame.Visible) or state.curveLink or state.cameraAimbot
	local activeTarget = nil
	if needTarget and (now - lastFovCheckTick >= 0.03) then
		lastFovCheckTick = now
		activeTarget = findNearestTarget(true)
		fovHasTarget = activeTarget ~= nil
	elseif not needTarget then
		fovHasTarget = false
	end

	if fovCircleFrame and fovCircleFrame.Visible then
		syncFovVisual()
		if fovStroke then
			fovStroke.Color = fovHasTarget and Color3.fromRGB(244, 63, 94) or accent().Primary
		end
	end

	if state.curveLink then
		local linkTarget = activeTarget or findNearestTarget(true)
		updateCurveLink(camera, linkTarget)
	else
		hideCurveNodes()
	end

	if not state.cameraAimbot then
		return
	end
	if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
		return
	end
	if not camera then
		return
	end
	local targetPart = activeTarget or findNearestTarget(true)
	if not targetPart then
		return
	end
	pcall(function()
		local camPos = camera.CFrame.Position
		local goal = CFrame.lookAt(camPos, getPredictedPosition(targetPart) or targetPart.Position)
		local alpha = math.clamp(config.AimbotSmoothness, 0.05, 1)
		camera.CFrame = camera.CFrame:Lerp(goal, alpha)
	end)
end))

local function setupCharacterCache(charModel)
	activeHumanoid = nil
	wasShiftBoosting = false
	rebuildCachedCharParts(charModel)
	if not charModel then
		return
	end
	addConnection(charModel.DescendantAdded:Connect(function(desc)
		if desc:IsA("BasePart") and #cachedCharParts < 180 then
			table.insert(cachedCharParts, desc)
		elseif desc:IsA("Humanoid") then
			activeHumanoid = desc
		end
	end))
end

setupCharacterCache(character())

addConnection(player.CharacterAdded:Connect(function(newCharacter)
	setupCharacterCache(newCharacter)
	destroyFly()
	destroyVehicleFly()
	restoreAllSeatMaxSpeeds()

	local hum = newCharacter:FindFirstChildOfClass("Humanoid") or newCharacter:WaitForChild("Humanoid", 5)
	if hum and hum:IsA("Humanoid") then
		activeHumanoid = hum
		enforceWalkSpeed(hum)
		if state.customJumpPower then
			applyJumpPower(hum)
		end
		if not state.spectating and workspace.CurrentCamera then
			pcall(function()
				workspace.CurrentCamera.CameraSubject = hum
			end)
		end
	end

	if state.characterFly then
		setCharacterFly(true)
	end
	if state.orbitPlayer then
		setOrbitPlayer(true)
	end
	if state.noclip then
		applyNoclipStep()
	end
	if state.playerESP or state.npcESP then
		task.defer(updateESP)
	end
end))

addConnection(player:GetPropertyChangedSignal("Team"):Connect(function()
	if state.playerESP then
		task.defer(updateESP)
	end
end))

local function bindOtherPlayer(other)
	if other == player then
		return
	end
	addConnection(other.CharacterAdded:Connect(function()
		if state.playerESP then
			task.defer(updateESP)
		end
	end))
	addConnection(other.CharacterRemoving:Connect(function(charModel)
		if charModel then
			removeESP(charModel)
		end
	end))
	addConnection(other:GetPropertyChangedSignal("Team"):Connect(function()
		if state.playerESP then
			task.defer(updateESP)
		end
	end))
end

addConnection(Players.PlayerAdded:Connect(function(other)
	bindOtherPlayer(other)
	if activePage == "Players" then
		task.defer(function()
			renderPage("Players")
		end)
	end
	if state.playerESP then
		task.defer(updateESP)
	end
end))

for _, other in ipairs(Players:GetPlayers()) do
	bindOtherPlayer(other)
end

addConnection(Players.PlayerRemoving:Connect(function(other)
	if selectedPlayerUserId == other.UserId then
		selectedPlayerUserId = nil
	end
	if other.Character then
		removeESP(other.Character)
	end
	if activePage == "Players" then
		task.defer(function()
			renderPage("Players")
		end)
	end
end))

pcall(function()
	addConnection(CollectionService:GetInstanceAddedSignal("TestNPC"):Connect(function()
		if state.npcESP then
			task.defer(updateESP)
		end
	end))
	addConnection(CollectionService:GetInstanceRemovedSignal("TestNPC"):Connect(function(instance)
		removeESP(instance)
	end))
end)

cleanupAll = function()
	if cleanedUp then
		return
	end
	cleanedUp = true
	startupReady = false
	selectedPlayerUserId = nil
	state.walkSpeed = false
	state.infiniteSpeed = false
	state.shiftBoost = false
	wasShiftBoosting = false
	state.customJumpPower = false
	state.infiniteJump = false
	state.noclip = false
	state.characterFly = false
	state.orbitPlayer = false
	state.walkFling = false
	state.autoRespawn = false
	state.vehicleSpeed = false
	state.vehicleFly = false
	state.fullbright = false
	state.customFOV = false
	state.playerESP = false
	state.npcESP = false
	state.curveLink = false
	state.showFOVCircle = false
	state.dragFOVCircle = false
	state.cameraAimbot = false
	state.silentAim = false
	state.rapidFire = false
	state.acPropertySpoof = false
	state.acBlockKick = false
	state.acFilterRemotes = false

	restoreSpectate()
	destroyFly()
	destroyVehicleFly()
	restoreAllSeatMaxSpeeds()
	restoreNoclipParts()
	table.clear(cachedCharParts)

	for _, connection in ipairs(connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(connections)

	for model in pairs(espEntries) do
		removeESP(model)
	end

	for property, value in pairs(oldLighting) do
		pcall(function()
			Lighting[property] = value
		end)
	end

	if workspace.CurrentCamera then
		pcall(function()
			workspace.CurrentCamera.FieldOfView = oldFOV
		end)
	end

	if gui then
		pcall(function()
			gui:Destroy()
		end)
		gui = nil
	end
end

globalEnv.BLACKGLASS_CLEANUP = cleanupAll

gui.Destroying:Connect(function()
	cleanupAll()
end)

task.delay(0.35, function()
	if not cleanedUp then
		startupReady = true
		refreshInspector()
	end
end)
```[cite: 2]
