-- BLACKGLASS v3.7 | Unslop Tabbed UI + ESP Preview + Upgraded Silent Aim + Lint/Type-Safe Returns

local getGlobalEnv = (type(getgenv) == "function") and getgenv or function()
	return _G
end

local globalEnv = getGlobalEnv()
if type(globalEnv.BLACKGLASS_CLEANUP) == "function" then
	pcall(function()
		globalEnv.BLACKGLASS_CLEANUP()
	end)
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
		local ok, wrapped = pcall(function()
			return newcclosure(fn)
		end)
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
		Primary = Color3.fromRGB(244, 154, 214),
		Secondary = Color3.fromRGB(168, 130, 250),
		Soft = Color3.fromRGB(48, 26, 44),
		Text = Color3.fromRGB(248, 187, 228),
	},
	Crimson = {
		Primary = Color3.fromRGB(244, 63, 94),
		Secondary = Color3.fromRGB(251, 113, 133),
		Soft = Color3.fromRGB(66, 18, 32),
		Text = Color3.fromRGB(253, 164, 175),
	},
	Emerald = {
		Primary = Color3.fromRGB(52, 211, 153),
		Secondary = Color3.fromRGB(45, 212, 191),
		Soft = Color3.fromRGB(16, 52, 42),
		Text = Color3.fromRGB(110, 231, 183),
	},
	Amethyst = {
		Primary = Color3.fromRGB(167, 139, 250),
		Secondary = Color3.fromRGB(236, 72, 153),
		Soft = Color3.fromRGB(42, 26, 72),
		Text = Color3.fromRGB(216, 180, 254),
	},
}

local MAX_SPEED_CAP = 500
local DEFAULT_WALK_SPEED = 16
local DEFAULT_JUMP_POWER = 50
local DEFAULT_JUMP_HEIGHT = 7.2
local CURVE_SEGMENTS = 24
local SILENT_HIT_PARTS = { "Head", "HumanoidRootPart", "UpperTorso", "Torso" }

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
	SilentHitPart = "Head",
	MagicBulletOffset = 2.0,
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
	silentWallCheck = true,
	silentStealthGuard = true,
	magicBullet = false,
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
local espPreviewCard, espPreviewViewport, espPreviewWorldModel, espPreviewCam, espPreviewTitle, espPreviewStroke
local curveNodes = {}
local fovCircleFrame, fovStroke, fovCenterDot, fovDragHandle
local fovCustomPos = nil
local main, mainStroke, bodyRow, searchBox, titleLabel, subtitleLabel, statusLabel, activeChipLabel, speedChipLabel, bypassBadgeLabel, uiScale
local topGlowLine, accentBadge, dockStroke, content
local leftCol, rightCol
local navButtons = {}
local navDots = {}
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
local syncEspPreviewModel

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
		pcall(function()
			fn()
		end)
	end
end

local function countActiveFeatures()
	local n = 0
	for k, v in pairs(state) do
		if v == true and not string.match(k, "^ac") and k ~= "teamCheck" and k ~= "includeTestNPCs" and k ~= "dragFOVCircle" and k ~= "silentWallCheck" and k ~= "silentStealthGuard" then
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

	local preferred = config.SilentHitPart or "Head"
	local chosen = targetModel:FindFirstChild(preferred)
	if chosen and chosen:IsA("BasePart") then
		return chosen
	end

	for _, partName in ipairs(SILENT_HIT_PARTS) do
		local fallback = targetModel:FindFirstChild(partName)
		if fallback and fallback:IsA("BasePart") then
			return fallback
		end
	end

	return targetModel.PrimaryPart
end

local function hasLineOfSight(originPos, targetPart, ignoreModel)
	if not state.silentWallCheck then
		return true
	end
	if not originPos or not targetPart then
		return false
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local filter = {}
	if character() then
		table.insert(filter, character())
	end
	if ignoreModel then
		table.insert(filter, ignoreModel)
	end
	params.FilterDescendantsInstances = filter
	params.IgnoreWater = true

	local delta = targetPart.Position - originPos
	if delta.Magnitude <= 0.01 then
		return true
	end

	local ok, result = pcall(function()
		return workspace:Raycast(originPos, delta.Unit * delta.Magnitude, params)
	end)
	if not ok or not result then
		return true
	end
	return result.Instance:IsDescendantOf(targetPart.Parent)
end

local function isSafeCallerContext()
	if not state.silentStealthGuard then
		return true
	end
	if type(checkcaller) == "function" then
		local okCaller, isOwnCaller = pcall(function()
			return checkcaller()
		end)
		if okCaller and isOwnCaller then
			return false
		end
	end
	return true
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
					if not hasLineOfSight(camera.CFrame.Position, aimPart, model) then
						return bestPart, bestScore
					end
					local score = pxDist + (worldDist * 0.025)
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
		local ok, gcList = pcall(function()
			return getgc(false)
		end)
		if ok and type(gcList) == "table" then
			local total = #gcList
			for i = 1, total do
				if cleanedUp then
					break
				end
				local fn = gcList[i]
				if type(fn) == "function" and (type(islclosure) ~= "function" or islclosure(fn)) then
					local infoOk, fnInfo = pcall(function()
						return debug.getinfo(fn)
					end)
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

	local function getCombatTargetPos()
		if cleanedUp or (not state.silentAim and not state.magicBullet) then
			return nil
		end
		if UserInputService:GetFocusedTextBox() then
			return nil
		end
		if not isSafeCallerContext() then
			return nil
		end
		local part = findNearestTarget(true)
		return part and getPredictedPosition(part) or nil
	end

	local function computeMagicOrigin(targetPos, fallbackOrigin)
		local offsetDist = math.clamp(tonumber(config.MagicBulletOffset) or 2.0, 0.25, 12)
		local baseOrigin = fallbackOrigin
		if not baseOrigin or baseOrigin.Magnitude == 0 then
			local cam = workspace.CurrentCamera
			baseOrigin = cam and cam.CFrame.Position or (targetPos - Vector3.new(0, 0, -1))
		end
		local toTarget = targetPos - baseOrigin
		local dir = (toTarget.Magnitude > 1e-4) and toTarget.Unit or Vector3.new(0, -1, 0)
		return targetPos - (dir * offsetDist), dir
	end

	local okIdx = pcall(function()
		oldIndex = hookmetamethod(game, "__index", wrapClosure(function(self, key)
			if cleanedUp or (not state.acPropertySpoof and not state.silentAim and not state.magicBullet) or checkcaller() then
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

			if (state.silentAim or state.magicBullet) and activeMouse and self == activeMouse then
				if key == "Hit" or key == "hit" then
					local targetPos = getCombatTargetPos()
					if targetPos then
						return CFrame.new(targetPos)
					end
				elseif key == "UnitRay" or key == "unitRay" then
					local targetPos = getCombatTargetPos()
					if targetPos then
						local realRay = oldIndex(self, key)
						if typeof(realRay) == "Ray" and realRay.Origin.Magnitude > 0 then
							if state.magicBullet then
								local magicOrig, magicDir = computeMagicOrigin(targetPos, realRay.Origin)
								return Ray.new(magicOrig, magicDir)
							end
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
			if cleanedUp or (not state.acBlockKick and not state.acFilterRemotes and not state.silentAim and not state.magicBullet) or checkcaller() then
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
					return nil
				end
			end

			if (state.silentAim or state.magicBullet) and self == workspace then
				if cleanMethod == "Raycast" then
					local targetPos = getCombatTargetPos()
					if targetPos then
						local args = { ... }
						if typeof(args[1]) == "Vector3" and typeof(args[2]) == "Vector3" then
							local origin = args[1]
							local len = math.max(args[2].Magnitude, 1)
							if state.magicBullet then
								local magicOrig, magicDir = computeMagicOrigin(targetPos, origin)
								args[1] = magicOrig
								args[2] = magicDir * math.max(len, (tonumber(config.MagicBulletOffset) or 2.0) + 4)
								return oldNamecall(self, table.unpack(args))
							end
							local dir = (targetPos - origin)
							if dir.Magnitude > 1e-4 then
								args[2] = dir.Unit * len
								return oldNamecall(self, table.unpack(args))
							end
						end
					end
				elseif cleanMethod == "FindPartOnRay" or cleanMethod == "FindPartOnRayWithIgnoreList" or cleanMethod == "FindPartOnRayWithWhitelist" then
					local targetPos = getCombatTargetPos()
					if targetPos then
						local args = { ... }
						if typeof(args[1]) == "Ray" then
							local ray = args[1]
							local len = math.max(ray.Direction.Magnitude, 1)
							if state.magicBullet then
								local magicOrig, magicDir = computeMagicOrigin(targetPos, ray.Origin)
								args[1] = Ray.new(magicOrig, magicDir * math.max(len, (tonumber(config.MagicBulletOffset) or 2.0) + 4))
								return oldNamecall(self, table.unpack(args))
							end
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
		local okHui, hui = pcall(function()
			return gethui()
		end)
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
	BackgroundColor3 = Color3.fromRGB(13, 17, 26),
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
	Size = UDim2.fromOffset(204, 36),
	BackgroundColor3 = Color3.fromRGB(14, 14, 16),
	Text = "◈  BLACKGLASS  v3.7",
	TextColor3 = accent().Text,
	TextSize = 11,
	Font = Enum.Font.GothamBold,
	ZIndex = 40,
	AutoButtonColor = false,
	BorderSizePixel = 0,
	Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, dockPill)
dockStroke = make("UIStroke", { Color = accent().Primary, Thickness = 1.4, Transparency = 0.15 }, dockPill)

setMenuVisible = function(vis)
	if not main then
		return
	end
	main.Visible = vis
	if dockPill then
		dockPill.Visible = not vis
	end
	if espPreviewCard then
		espPreviewCard.Visible = vis and (activePage == "Visuals" or state.playerESP or state.npcESP)
	end
end

dockPill.MouseButton1Click:Connect(function()
	setMenuVisible(true)
end)

main = make("Frame", {
	Name = randomTag(),
	Size = UDim2.fromOffset(720, 560),
	Position = UDim2.new(0.5, -360, 0.5, -280),
	BackgroundColor3 = Color3.fromRGB(13, 13, 15),
	ZIndex = 10,
	BorderSizePixel = 0,
	ClipsDescendants = true,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, main)
mainStroke = make("UIStroke", { Color = Color3.fromRGB(36, 36, 42), Thickness = 1.2, Transparency = 0 }, main)
uiScale = make("UIScale", { Scale = config.MenuScale }, main)

topGlowLine = make("Frame", {
	Name = randomTag(),
	Size = UDim2.new(1, 0, 0, 1),
	Position = UDim2.fromOffset(0, 0),
	BackgroundColor3 = Color3.new(1, 1, 1),
	ZIndex = 16,
	BorderSizePixel = 0,
}, main)
local topGlowGrad = attachGradient(topGlowLine, accent().Primary, accent().Secondary, 0)

local titleBar = make("Frame", {
	Name = randomTag(),
	Size = UDim2.new(1, 0, 0, 32),
	BackgroundColor3 = Color3.fromRGB(16, 16, 19),
	ZIndex = 12,
	BorderSizePixel = 0,
}, main)

make("Frame", {
	Size = UDim2.new(1, 0, 0, 1),
	Position = UDim2.new(0, 0, 1, -1),
	BackgroundColor3 = Color3.fromRGB(32, 32, 38),
	BorderSizePixel = 0,
}, titleBar)

local brandBox = make("Frame", {
	Size = UDim2.fromOffset(18, 18),
	Position = UDim2.fromOffset(10, 7),
	BackgroundColor3 = accent().Soft,
	BorderSizePixel = 0,
}, titleBar)
make("UICorner", { CornerRadius = UDim.new(0, 4) }, brandBox)
local brandBoxStroke = make("UIStroke", { Color = accent().Primary, Thickness = 1, Transparency = 0.25 }, brandBox)

accentBadge = make("TextLabel", {
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Font = Enum.Font.GothamBlack,
	Text = "BG",
	TextColor3 = accent().Text,
	TextSize = 9,
}, brandBox)

titleLabel = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(34, 0),
	Size = UDim2.new(0, 130, 1, 0),
	Font = Enum.Font.GothamBold,
	Text = "BLACKGLASS",
	TextColor3 = Color3.fromRGB(238, 240, 245),
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
}, titleBar)

subtitleLabel = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(122, 0),
	Size = UDim2.new(0, 160, 1, 0),
	Font = Enum.Font.Code,
	Text = "•  MOVEMENT",
	TextColor3 = Color3.fromRGB(120, 125, 138),
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Left,
}, titleBar)

local function makeChip(xOffset, width, text, textColor)
	local chip = make("TextLabel", {
		BackgroundColor3 = Color3.fromRGB(11, 11, 13),
		Position = UDim2.new(0, xOffset, 0.5, -10),
		Size = UDim2.fromOffset(width, 20),
		Font = Enum.Font.Code,
		Text = text,
		TextColor3 = textColor or Color3.fromRGB(156, 163, 175),
		TextSize = 9,
		BorderSizePixel = 0,
	}, titleBar)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, chip)
	make("UIStroke", { Color = Color3.fromRGB(32, 32, 38), Thickness = 1 }, chip)
	return chip
end

activeChipLabel = makeChip(256, 62, "ACT: 0", accent().Text)
speedChipLabel = makeChip(323, 70, "SPD: 64", Color3.fromRGB(156, 163, 175))
bypassBadgeLabel = makeChip(
	398,
	106,
	hasHookMetamethod and "SHIELD: READY" or "SHIELD: BASIC",
	hasHookMetamethod and accent().Text or Color3.fromRGB(251, 191, 36)
)

statusLabel = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.new(1, -184, 0, 0),
	Size = UDim2.fromOffset(68, 32),
	Font = Enum.Font.Code,
	Text = "FPS:60",
	TextColor3 = Color3.fromRGB(140, 145, 158),
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Right,
}, titleBar)

local function styleTopBtn(btn, bg, hoverBg)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, btn)
	make("UIStroke", { Color = Color3.fromRGB(36, 36, 42), Thickness = 1 }, btn)
	btn.MouseEnter:Connect(function()
		tweenProp(btn, { BackgroundColor3 = hoverBg }, 0.12)
	end)
	btn.MouseLeave:Connect(function()
		tweenProp(btn, { BackgroundColor3 = bg }, 0.12)
	end)
end

local minButton = make("TextButton", {
	Size = UDim2.fromOffset(22, 20),
	Position = UDim2.new(1, -104, 0.5, -10),
	BackgroundColor3 = Color3.fromRGB(20, 20, 24),
	Text = "—",
	TextColor3 = Color3.fromRGB(210, 215, 224),
	TextSize = 10,
	Font = Enum.Font.GothamBold,
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, titleBar)
styleTopBtn(minButton, Color3.fromRGB(20, 20, 24), Color3.fromRGB(32, 32, 38))

local panicButton = make("TextButton", {
	Size = UDim2.fromOffset(36, 20),
	Position = UDim2.new(1, -78, 0.5, -10),
	BackgroundColor3 = Color3.fromRGB(26, 20, 22),
	Text = "OFF",
	TextColor3 = accent().Text,
	TextSize = 9,
	Font = Enum.Font.GothamBold,
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, titleBar)
styleTopBtn(panicButton, Color3.fromRGB(26, 20, 22), Color3.fromRGB(48, 26, 44))

local closeButton = make("TextButton", {
	Size = UDim2.fromOffset(22, 20),
	Position = UDim2.new(1, -30, 0.5, -10),
	BackgroundColor3 = Color3.fromRGB(26, 20, 22),
	Text = "×",
	TextColor3 = Color3.fromRGB(220, 224, 232),
	TextSize = 13,
	Font = Enum.Font.GothamBold,
	AutoButtonColor = false,
	BorderSizePixel = 0,
}, titleBar)
styleTopBtn(closeButton, Color3.fromRGB(26, 20, 22), Color3.fromRGB(159, 18, 57))

local tabStrip = make("Frame", {
	Name = randomTag(),
	Position = UDim2.fromOffset(0, 32),
	Size = UDim2.new(1, 0, 0, 28),
	BackgroundColor3 = Color3.fromRGB(14, 14, 17),
	ZIndex = 12,
	BorderSizePixel = 0,
}, main)

make("Frame", {
	Size = UDim2.new(1, 0, 0, 1),
	Position = UDim2.new(0, 0, 1, -1),
	BackgroundColor3 = Color3.fromRGB(28, 28, 34),
	BorderSizePixel = 0,
}, tabStrip)

local navContainer = make("Frame", {
	Position = UDim2.fromOffset(8, 0),
	Size = UDim2.new(1, -16, 1, 0),
	BackgroundTransparency = 1,
}, tabStrip)
make("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 10),
	SortOrder = Enum.SortOrder.LayoutOrder,
	VerticalAlignment = Enum.VerticalAlignment.Center,
}, navContainer)

local sidebarFooter = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.new(1, -196, 0, 0),
	Size = UDim2.fromOffset(188, 28),
	Font = Enum.Font.Code,
	Text = config.ToggleKey.Name .. " • " .. guiHostName,
	TextColor3 = Color3.fromRGB(95, 100, 112),
	TextSize = 9,
	TextXAlignment = Enum.TextXAlignment.Right,
}, tabStrip)

bodyRow = make("Frame", {
	Name = randomTag(),
	Position = UDim2.fromOffset(8, 66),
	Size = UDim2.new(1, -16, 1, -74),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
}, main)

local rightPane = make("Frame", {
	Position = UDim2.fromOffset(0, 0),
	Size = UDim2.new(1, -174, 1, 0),
	BackgroundTransparency = 1,
}, bodyRow)

inspectorCard = make("Frame", {
	Name = randomTag(),
	Position = UDim2.new(1, -166, 0, 0),
	Size = UDim2.new(0, 166, 1, 0),
	BackgroundColor3 = Color3.fromRGB(15, 15, 18),
	BorderSizePixel = 0,
}, bodyRow)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, inspectorCard)
make("UIStroke", { Color = Color3.fromRGB(30, 30, 36), Thickness = 1 }, inspectorCard)

local inspectorHeader = make("Frame", {
	Size = UDim2.new(1, 0, 0, 26),
	BackgroundColor3 = Color3.fromRGB(18, 18, 22),
	BorderSizePixel = 0,
}, inspectorCard)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, inspectorHeader)

local inspectorTitle = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(10, 0),
	Size = UDim2.new(1, -20, 1, 0),
	Font = Enum.Font.GothamBold,
	Text = "TELEMETRY",
	TextColor3 = accent().Text,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Left,
}, inspectorHeader)

inspectorText = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(10, 32),
	Size = UDim2.new(1, -20, 1, -38),
	Font = Enum.Font.Code,
	Text = "",
	TextColor3 = Color3.fromRGB(156, 163, 175),
	TextSize = 9,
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
		if v == true and not string.match(k, "^ac") and k ~= "teamCheck" and k ~= "includeTestNPCs" and k ~= "dragFOVCircle" and k ~= "silentWallCheck" and k ~= "silentStealthGuard" then
			table.insert(activeList, k)
		end
	end
	table.sort(activeList)
	local modsSummary = (#activeList > 0) and table.concat(activeList, "\n• ") or "none"

	inspectorText.Text = string.format(
		"TARGET : %s\nTP ORB : %s\nFLING  : %s (%d)\nRAPID  : %s (%.3fs)\nGTOOL  : %s\nHELD   : %s\nPREF   : %s\nSILENT : %s (%s)\nWALL/G : %s/%s\nMAGIC  : %s (%.1fm)\n\nACTIVE:\n• %s",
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
		config.SilentHitPart or "Head",
		state.silentWallCheck and "Y" or "N",
		state.silentStealthGuard and "Y" or "N",
		state.magicBullet and "ON" or "OFF",
		tonumber(config.MagicBulletOffset) or 2.0,
		modsSummary
	)
end

espPreviewCard = make("Frame", {
	Name = randomTag(),
	Size = UDim2.fromOffset(188, 252),
	Position = UDim2.new(0.5, 374, 0.5, -26),
	BackgroundColor3 = Color3.fromRGB(14, 14, 17),
	ZIndex = 20,
	BorderSizePixel = 0,
	Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 7) }, espPreviewCard)
espPreviewStroke = make("UIStroke", { Color = Color3.fromRGB(36, 36, 42), Thickness = 1.2 }, espPreviewCard)

local espPreviewBar = make("Frame", {
	Size = UDim2.new(1, 0, 0, 26),
	BackgroundColor3 = Color3.fromRGB(17, 17, 21),
	ZIndex = 21,
	BorderSizePixel = 0,
}, espPreviewCard)
make("UICorner", { CornerRadius = UDim.new(0, 7) }, espPreviewBar)

espPreviewTitle = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(10, 0),
	Size = UDim2.new(1, -20, 1, 0),
	Font = Enum.Font.GothamBold,
	Text = "BLACKGLASS — ESP Preview",
	TextColor3 = accent().Text,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 22,
}, espPreviewBar)

espPreviewViewport = make("ViewportFrame", {
	Name = randomTag(),
	Position = UDim2.fromOffset(10, 32),
	Size = UDim2.new(1, -20, 1, -42),
	BackgroundColor3 = Color3.fromRGB(11, 11, 14),
	BorderSizePixel = 0,
	Ambient = Color3.fromRGB(220, 220, 230),
	LightColor = Color3.fromRGB(255, 255, 255),
	ZIndex = 21,
}, espPreviewCard)
make("UICorner", { CornerRadius = UDim.new(0, 5) }, espPreviewViewport)
make("UIStroke", { Color = Color3.fromRGB(28, 28, 34), Thickness = 1 }, espPreviewViewport)

espPreviewCam = Instance.new("Camera")
espPreviewCam.FieldOfView = 35
espPreviewCam.CFrame = CFrame.lookAt(Vector3.new(0, 1.4, 6.2), Vector3.new(0, 0.9, 0))
espPreviewCam.Parent = espPreviewViewport
espPreviewViewport.CurrentCamera = espPreviewCam

espPreviewWorldModel = Instance.new("WorldModel")
espPreviewWorldModel.Parent = espPreviewViewport

syncEspPreviewModel = function()
	if not espPreviewWorldModel or not espPreviewWorldModel.Parent then
		return
	end
	for _, child in ipairs(espPreviewWorldModel:GetChildren()) do
		child:Destroy()
	end
	local sourceChar = character()
	if sourceChar then
		pcall(function()
			sourceChar.Archivable = true
			local clone = sourceChar:Clone()
			sourceChar.Archivable = false
			if clone then
				for _, desc in ipairs(clone:GetDescendants()) do
					if desc:IsA("Script") or desc:IsA("LocalScript") or desc:IsA("ModuleScript") or desc:IsA("BillboardGui") or desc:IsA("Highlight") then
						desc:Destroy()
					elseif desc:IsA("BasePart") then
						desc.Anchored = true
						desc.CanCollide = false
					end
				end
				local hrp = clone:FindFirstChild("HumanoidRootPart") or clone.PrimaryPart
				if hrp and hrp:IsA("BasePart") then
					clone:PivotTo(CFrame.new(0, 0, 0))
				end
				clone.Parent = espPreviewWorldModel
			end
		end)
	end
end

do
	local dragPreview = false
	local prevStart, prevOrigin
	espPreviewBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragPreview = true
			prevStart = input.Position
			prevOrigin = espPreviewCard.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragPreview = false
				end
			end)
		end
	end)
	addConnection(UserInputService.InputChanged:Connect(function(input)
		if dragPreview and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - prevStart
			espPreviewCard.Position = UDim2.new(
				prevOrigin.X.Scale,
				prevOrigin.X.Offset + delta.X,
				prevOrigin.Y.Scale,
				prevOrigin.Y.Offset + delta.Y
			)
		end
	end))
end

local toolBar = make("Frame", {
	Size = UDim2.new(1, 0, 0, 32),
	BackgroundColor3 = Color3.fromRGB(15, 15, 18),
	BorderSizePixel = 0,
}, rightPane)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, toolBar)
make("UIStroke", { Color = Color3.fromRGB(30, 30, 36), Thickness = 1 }, toolBar)

searchBox = make("TextBox", {
	Position = UDim2.fromOffset(6, 5),
	Size = UDim2.new(1, -214, 0, 22),
	BackgroundColor3 = Color3.fromRGB(11, 11, 14),
	PlaceholderText = "Filter...",
	PlaceholderColor3 = Color3.fromRGB(115, 120, 134),
	Text = "",
	TextColor3 = Color3.fromRGB(235, 238, 245),
	TextSize = 10,
	Font = Enum.Font.Gotham,
	ClearTextOnFocus = false,
	BorderSizePixel = 0,
}, toolBar)
make("UICorner", { CornerRadius = UDim.new(0, 4) }, searchBox)
make("UIStroke", { Color = Color3.fromRGB(28, 28, 34), Thickness = 1 }, searchBox)
make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 6) }, searchBox)

local quickBtns = {}
local function makeQuickBtn(offsetFromRight, width, label, onClick)
	local b = make("TextButton", {
		Size = UDim2.fromOffset(width, 22),
		Position = UDim2.new(1, offsetFromRight, 0.5, -11),
		BackgroundColor3 = accent().Soft,
		Text = label,
		TextColor3 = accent().Text,
		TextSize = 9,
		Font = Enum.Font.GothamBold,
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, toolBar)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, b)
	local st = make("UIStroke", { Color = accent().Primary, Thickness = 1, Transparency = 0.45 }, b)
	b.MouseEnter:Connect(function()
		tweenProp(b, { BackgroundColor3 = accent().Primary, TextColor3 = Color3.fromRGB(15, 15, 18) }, 0.12)
	end)
	b.MouseLeave:Connect(function()
		tweenProp(b, { BackgroundColor3 = accent().Soft, TextColor3 = accent().Text }, 0.12)
	end)
	b.MouseButton1Click:Connect(onClick)
	table.insert(quickBtns, { btn = b, stroke = st })
	return b
end

makeQuickBtn(-202, 62, "FLING", function()
	state.walkFling = true
	refreshToggle("walkFling")
	refreshInspector()
end)

makeQuickBtn(-135, 62, "TP ORB", function()
	setOrbitPlayer(not state.orbitPlayer)
	refreshInspector()
end)

makeQuickBtn(-68, 62, "500 SPD", function()
	config.WalkSpeed = MAX_SPEED_CAP
	state.walkSpeed = true
	state.infiniteSpeed = true
	enforceWalkSpeed(humanoid())
	if activePage == "Movement" then
		renderPage("Movement")
	end
	refreshInspector()
end)

content = make("ScrollingFrame", {
	Position = UDim2.fromOffset(0, 38),
	Size = UDim2.new(1, 0, 1, -38),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = accent().Primary,
	CanvasSize = UDim2.fromOffset(0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, rightPane)

leftCol = make("Frame", {
	Position = UDim2.fromOffset(0, 0),
	Size = UDim2.new(0.5, -4, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
}, content)
make("UIListLayout", {
	Padding = UDim.new(0, 8),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, leftCol)

rightCol = make("Frame", {
	Position = UDim2.new(0.5, 4, 0, 0),
	Size = UDim2.new(0.5, -6, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
}, content)
make("UIListLayout", {
	Padding = UDim.new(0, 8),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, rightCol)

local currentGroupCard = nil
local currentGroupList = nil
local columnToggleFlip = false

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
		local dot = navDots[label]
		tweenProp(btn, {
			TextColor3 = selected and pal.Primary or Color3.fromRGB(130, 136, 150),
		}, 0.14)
		if dot then
			dot.Visible = selected
			dot.BackgroundColor3 = pal.Primary
		end
	end
	if subtitleLabel then
		subtitleLabel.Text = "•  " .. string.upper(activePage)
	end
	if espPreviewCard then
		espPreviewCard.Visible = (main and main.Visible) and (activePage == "Visuals" or state.playerESP or state.npcESP)
	end
end

local function applyTheme()
	local pal = accent()
	if topGlowGrad then
		topGlowGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, pal.Primary),
			ColorSequenceKeypoint.new(1, pal.Secondary),
		})
	end
	if brandBox then
		brandBox.BackgroundColor3 = pal.Soft
	end
	if brandBoxStroke then
		brandBoxStroke.Color = pal.Primary
	end
	if accentBadge then
		accentBadge.TextColor3 = pal.Text
	end
	if dockPill then
		dockPill.TextColor3 = pal.Text
	end
	if dockStroke then
		dockStroke.Color = pal.Primary
	end
	if inspectorTitle then
		inspectorTitle.TextColor3 = pal.Text
	end
	if activeChipLabel then
		activeChipLabel.TextColor3 = pal.Text
	end
	if espPreviewTitle then
		espPreviewTitle.TextColor3 = pal.Text
	end
	for _, item in ipairs(quickBtns) do
		item.btn.BackgroundColor3 = pal.Soft
		item.btn.TextColor3 = pal.Text
		item.stroke.Color = pal.Primary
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
	currentGroupCard = nil
	currentGroupList = nil
	columnToggleFlip = false
	for _, child in ipairs(leftCol:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for _, child in ipairs(rightCol:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function heading(text)
	if searchQuery ~= "" then
		return
	end
	local targetCol = columnToggleFlip and rightCol or leftCol
	columnToggleFlip = not columnToggleFlip

	local card = make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.fromRGB(15, 15, 18),
		BorderSizePixel = 0,
	}, targetCol)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, card)
	make("UIStroke", { Color = Color3.fromRGB(30, 30, 36), Thickness = 1 }, card)

	local header = make("Frame", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundColor3 = Color3.fromRGB(18, 18, 22),
		BorderSizePixel = 0,
	}, card)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, header)

	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 1, 0),
		Font = Enum.Font.GothamBold,
		Text = text,
		TextColor3 = Color3.fromRGB(224, 228, 236),
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, header)

	local itemsList = make("Frame", {
		Position = UDim2.fromOffset(0, 28),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, card)
	make("UIListLayout", {
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, itemsList)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 4),
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 8),
	}, itemsList)

	currentGroupCard = card
	currentGroupList = itemsList
end

local function ensureGroupParent()
	if not currentGroupList or not currentGroupList.Parent then
		heading("MODULES")
	end
	return currentGroupList
end

local function rowFrame(height)
	local parentList = ensureGroupParent()
	local frame = make("Frame", {
		Size = UDim2.new(1, 0, 0, height or 28),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, parentList)
	return frame
end

local function info(text)
	if searchQuery ~= "" then
		return
	end
	local parentList = ensureGroupParent()
	local card = make("Frame", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = Color3.fromRGB(12, 12, 15),
		BorderSizePixel = 0,
	}, parentList)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, card)
	make("UIStroke", { Color = Color3.fromRGB(26, 26, 32), Thickness = 1 }, card)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(8, 2),
		Size = UDim2.new(1, -16, 1, -4),
		Font = Enum.Font.Gotham,
		Text = text,
		TextColor3 = Color3.fromRGB(125, 130, 145),
		TextSize = 10,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, card)
end

local function addToggle(label, key, callback)
	if not matchesSearch(label) then
		return
	end
	local frame = rowFrame(26)

	local circle = make("TextButton", {
		Size = UDim2.fromOffset(14, 14),
		Position = UDim2.new(0, 0, 0.5, -7),
		BackgroundColor3 = state[key] and accent().Primary or Color3.fromRGB(28, 28, 34),
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, circle)
	local cStroke = make("UIStroke", {
		Color = state[key] and accent().Primary or Color3.fromRGB(65, 65, 76),
		Thickness = 1,
	}, circle)

	local innerDot = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = state[key] and UDim2.fromOffset(6, 6) or UDim2.fromOffset(0, 0),
		BackgroundColor3 = Color3.fromRGB(15, 15, 18),
		BorderSizePixel = 0,
	}, circle)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, innerDot)

	local lblBtn = make("TextButton", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(22, 0),
		Size = UDim2.new(1, -22, 1, 0),
		Font = Enum.Font.Gotham,
		Text = label,
		TextColor3 = state[key] and Color3.fromRGB(238, 240, 246) or Color3.fromRGB(162, 168, 182),
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, frame)

	local function syncVisual()
		if not circle.Parent then
			return
		end
		local active = state[key] and true or false
		tweenProp(circle, {
			BackgroundColor3 = active and accent().Primary or Color3.fromRGB(28, 28, 34),
		}, 0.12)
		tweenProp(cStroke, {
			Color = active and accent().Primary or Color3.fromRGB(65, 65, 76),
		}, 0.12)
		tweenProp(innerDot, {
			Size = active and UDim2.fromOffset(6, 6) or UDim2.fromOffset(0, 0),
		}, 0.12)
		lblBtn.TextColor3 = active and Color3.fromRGB(238, 240, 246) or Color3.fromRGB(162, 168, 182)
	end

	toggleUpdaters[key] = syncVisual

	local function triggerToggle()
		local nextValue = not state[key]
		if callback and callback(nextValue) == false then
			syncVisual()
			return
		end
		state[key] = nextValue
		syncVisual()
		refreshInspector()
	end

	circle.MouseButton1Click:Connect(triggerToggle)
	lblBtn.MouseButton1Click:Connect(triggerToggle)
end

local function addActionButton(label, buttonText, callback)
	if not matchesSearch(label .. " " .. buttonText) then
		return
	end
	local frame = rowFrame(28)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, -86, 1, 0),
		Font = Enum.Font.Gotham,
		Text = label,
		TextColor3 = Color3.fromRGB(175, 180, 192),
		TextSize = 11,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frame)

	local button = make("TextButton", {
		Size = UDim2.fromOffset(80, 22),
		Position = UDim2.new(1, -80, 0.5, -11),
		BackgroundColor3 = Color3.fromRGB(22, 22, 27),
		Text = buttonText,
		TextColor3 = accent().Text,
		TextSize = 10,
		Font = Enum.Font.GothamMedium,
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, button)
	make("UIStroke", { Color = Color3.fromRGB(44, 44, 52), Thickness = 1 }, button)

	button.MouseEnter:Connect(function()
		tweenProp(button, { BackgroundColor3 = accent().Soft }, 0.12)
	end)
	button.MouseLeave:Connect(function()
		tweenProp(button, { BackgroundColor3 = Color3.fromRGB(22, 22, 27) }, 0.12)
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
	local frame = rowFrame(28)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, -116, 1, 0),
		Font = Enum.Font.Gotham,
		Text = label,
		TextColor3 = Color3.fromRGB(175, 180, 192),
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frame)

	local box = make("TextBox", {
		Size = UDim2.fromOffset(110, 22),
		Position = UDim2.new(1, -110, 0.5, -11),
		BackgroundColor3 = Color3.fromRGB(11, 11, 14),
		PlaceholderText = placeholderText or "",
		PlaceholderColor3 = Color3.fromRGB(95, 100, 112),
		Text = tostring(config[key] or ""),
		TextColor3 = accent().Text,
		TextSize = 10,
		Font = Enum.Font.Code,
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, box)
	make("UIStroke", { Color = Color3.fromRGB(36, 36, 44), Thickness = 1 }, box)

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
	local frame = rowFrame(42)
	local currentMax = math.max(maximum, config[key] or maximum)

	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, -66, 0, 16),
		Font = Enum.Font.Gotham,
		Text = label,
		TextColor3 = Color3.fromRGB(175, 180, 192),
		TextSize = 11,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frame)

	local box = make("TextBox", {
		Size = UDim2.fromOffset(60, 16),
		Position = UDim2.new(1, -60, 0, 0),
		BackgroundColor3 = Color3.fromRGB(11, 11, 14),
		Text = tostring(config[key]),
		TextColor3 = accent().Text,
		TextSize = 9,
		Font = Enum.Font.Code,
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(0, 3) }, box)
	make("UIStroke", { Color = Color3.fromRGB(32, 32, 38), Thickness = 1 }, box)

	local track = make("TextButton", {
		Position = UDim2.fromOffset(0, 20),
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundColor3 = Color3.fromRGB(24, 24, 29),
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
	make("UIStroke", { Color = Color3.fromRGB(36, 36, 44), Thickness = 1 }, track)

	local initAlpha = math.clamp((config[key] - minimum) / math.max(currentMax - minimum, 1e-4), 0, 1)
	local fill = make("Frame", {
		Size = UDim2.fromScale(initAlpha, 1),
		BackgroundColor3 = accent().Primary,
		BorderSizePixel = 0,
	}, track)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)

	local thumb = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(initAlpha, 0, 0.5, 0),
		Size = UDim2.fromOffset(12, 12),
		BackgroundColor3 = Color3.fromRGB(245, 247, 250),
		ZIndex = 3,
		BorderSizePixel = 0,
	}, track)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, thumb)

	local ratioLabel = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Font = Enum.Font.Code,
		Text = string.format("%s/%s", tostring(config[key]), tostring(currentMax)),
		TextColor3 = Color3.fromRGB(235, 238, 245),
		TextSize = 10,
		ZIndex = 4,
	}, track)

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
		ratioLabel.Text = string.format("%s/%s", tostring(clamped), tostring(currentMax))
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
	heading("Player Selector")
	local others = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			table.insert(others, plr)
		end
	end
	table.sort(others, function(a, b)
		return string.lower(a.Name) < string.lower(b.Name)
	end)

	addActionButton("Selected: " .. getSelectedPlayerName(), "Auto", function()
		selectedPlayerUserId = nil
		updateESP()
		refreshInspector()
		renderPage(activePage)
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
		heading("Locomotion")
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
			return true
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
			return true
		end)
		addSlider("WalkSpeed", "WalkSpeed", 16, MAX_SPEED_CAP, 0)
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
			return true
		end)
		addSlider("Shift Boost Speed", "ShiftBoostSpeed", 20, MAX_SPEED_CAP, 0)
		addToggle("Jump override", "customJumpPower", function(on)
			local hum = humanoid()
			if not hum then
				return false
			end
			state.customJumpPower = on
			applyJumpPower(hum)
			return true
		end)
		addSlider("Jump Power", "JumpPower", 25, 200, 0)
		addToggle("Infinite Jump", "infiniteJump")
		addToggle("Noclip", "noclip", function(on)
			setNoclip(on)
			return true
		end)
		addToggle("Character Fly", "characterFly", function(on)
			return setCharacterFly(on)
		end)
		addSlider("Fly Speed", "FlySpeed", 10, MAX_SPEED_CAP, 0)
		addToggle("Auto Respawn", "autoRespawn")

		heading("Walk Fling & TP Orbit")
		addToggle("Walk Fling", "walkFling")
		addSlider("Walk Fling Power", "WalkFlingPower", 40, 600, 0)
		addActionButton("Burst Fling Nearby", "Fling Now", function(btn)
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
		addToggle("Teleport Orbit", "orbitPlayer", function(on)
			return setOrbitPlayer(on)
		end)
		addSlider("Orbit Radius", "OrbitRadius", 2, 80, 1)
		addSlider("Orbit Speed", "OrbitSpeed", 0.5, 25, 1)
		addSlider("Orbit Height", "OrbitHeight", -15, 30, 1)
		addSlider("TP Step Rate (s)", "OrbitStepRate", 0.015, 0.35, 3)
		addActionButton("TP -> " .. getSelectedPlayerName(), "TP Now", function(btn)
			local okTp = teleportToTargetOnce()
			btn.Text = okTp and "TP'd!" or "No Target"
			task.delay(0.8, function()
				if btn and btn.Parent then
					btn.Text = "TP Now"
				end
			end)
		end)
		appendPlayerSelectorSection()
	elseif name == "Players" then
		appendPlayerSelectorSection()
		heading("Target Actions")
		addActionButton("Teleport to Target", "TP Now", function()
			teleportToTargetOnce()
		end)
		addToggle("Teleport Orbit Target", "orbitPlayer", function(on)
			return setOrbitPlayer(on)
		end)
		addToggle("Spectate Target", "spectating", function(on)
			return setSpectateNearest(on)
		end)
	elseif name == "Vehicle" then
		heading("Vehicle")
		addSlider("Speed Multiplier", "VehicleMultiplier", 1, 10, 1)
		addToggle("Vehicle Speed", "vehicleSpeed", function(on)
			return setVehicleSpeed(on)
		end)
		addSlider("Vehicle Fly Speed", "VehicleFlySpeed", 20, MAX_SPEED_CAP, 0)
		addToggle("Vehicle Fly", "vehicleFly", function(on)
			return setVehicleFly(on)
		end)
		addSlider("Car Fling Power", "CarFlingPower", 40, 450, 0)
		addActionButton("Car Fling", "Fling Car", function(btn)
			local okFling = flingCurrentVehicle()
			btn.Text = okFling and "Flung!" or "No Seat"
			task.delay(1, function()
				if btn and btn.Parent then
					btn.Text = "Fling Car"
				end
			end)
		end)
		info("Sit in a VehicleSeat first. Car Fling applies a single clamped impulse.")
	elseif name == "Combat" then
		heading("Aimbot & Silent Aim")
		addToggle("Team Check", "teamCheck", function(on)
			state.teamCheck = on
			updateESP()
			return true
		end)
		addToggle("Include TestNPCs", "includeTestNPCs")
		addToggle("Camera Aimbot (RMB)", "cameraAimbot")
		addSlider("Aimbot Smoothness", "AimbotSmoothness", 0.05, 1, 2)
		addToggle("Silent Aim", "silentAim", function(on)
			if on and not ensureHooksInstalled() then
				return false
			end
			return true
		end)
		addToggle("Silent Wall Check", "silentWallCheck")
		addToggle("Silent Stealth Guard", "silentStealthGuard")
		addActionButton("Hit Part: " .. (config.SilentHitPart or "Head"), "Cycle Part", function(btn)
			local idx = table.find(SILENT_HIT_PARTS, config.SilentHitPart or "Head") or 1
			config.SilentHitPart = SILENT_HIT_PARTS[(idx % #SILENT_HIT_PARTS) + 1]
			btn.Parent:FindFirstChildOfClass("TextLabel").Text = "Hit Part: " .. config.SilentHitPart
			refreshInspector()
		end)
		addToggle("Magic Bullet", "magicBullet", function(on)
			if on and not ensureHooksInstalled() then
				return false
			end
			return true
		end)
		addSlider("Magic Bullet Offset", "MagicBulletOffset", 0.25, 12, 2)
		addSlider("Prediction Lead (s)", "SilentPrediction", 0, 0.5, 2)

		heading("FOV & Weapon")
		addToggle("Show FOV Circle", "showFOVCircle", function(on)
			state.showFOVCircle = on
			syncFovVisual()
			return true
		end)
		addToggle("Drag FOV Circle", "dragFOVCircle", function(on)
			state.dragFOVCircle = on
			syncFovVisual()
			return true
		end)
		addActionButton("Reset FOV Position", "Center", function()
			fovCustomPos = nil
			syncFovVisual()
		end)
		addSlider("FOV Radius", "AimbotFOV", 15, 180, 0)
		addToggle("Curve Link", "curveLink", function(on)
			if not on then
				hideCurveNodes()
			end
			return true
		end)
		addSlider("Curve Strength", "CurveStrength", 0, 1, 2)
		addToggle("Rapid Fire (LMB)", "rapidFire", function(on)
			if on then
				lastRapidFireTick = 0
			end
			return true
		end)
		addSlider("Rapid Fire Delay", "RapidFireDelay", 0, 0.25, 3)
		addToggle("forcegtool", "forcegtool")
		addTextInputRow("Preferred Tool", "PreferredToolName", "Any tool")
	elseif name == "Visuals" then
		heading("ESP & Preview")
		addToggle("Player ESP", "playerESP", function(on)
			state.playerESP = on
			updateESP()
			return true
		end)
		addToggle("TestNPC ESP", "npcESP", function(on)
			state.npcESP = on
			updateESP()
			return true
		end)
		addActionButton("Refresh ESP Preview", "Refresh", function()
			syncEspPreviewModel()
		end)
		addToggle("Spectate Target", "spectating", function(on)
			return setSpectateNearest(on)
		end)

		heading("World & Camera")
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
			return true
		end)
		addToggle("Custom FOV", "customFOV", function(on)
			local camera = workspace.CurrentCamera
			if not camera then
				return false
			end
			pcall(function()
				camera.FieldOfView = on and config.FieldOfView or oldFOV
			end)
			return true
		end)
		addSlider("Field of View", "FieldOfView", 40, 120, 0)
	elseif name == "Bypass" then
		heading("Client Shield")
		addToggle("Block Kick", "acBlockKick", function(on)
			if on and not ensureHooksInstalled() then
				return false
			end
			return true
		end)
		addToggle("Property Spoof", "acPropertySpoof", function(on)
			if on and not ensureHooksInstalled() then
				return false
			end
			return true
		end)
		addToggle("Filter AC Remotes", "acFilterRemotes", function(on)
			if on and not ensureHooksInstalled() then
				return false
			end
			return true
		end)

		heading("GC Scan")
		addActionButton("Scan & Neutralize GC", "Scan GC", function(btn)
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
			"Spoof:%d | Kicks:%d | Remotes:%d | GC:%d",
			bypassStats.spoofedReads,
			bypassStats.blockedKicks,
			bypassStats.blockedRemotes,
			bypassStats.neutralizedFuncs
		))
	elseif name == "Settings" then
		heading("Interface")
		addSlider("Menu Scale", "MenuScale", 0.85, 1.25, 2)
		addActionButton("Toggle Key: " .. config.ToggleKey.Name, "Cycle Key", function(btn)
			config.ToggleKey = (config.ToggleKey == Enum.KeyCode.Return) and Enum.KeyCode.Insert or Enum.KeyCode.Return
			btn.Parent:FindFirstChildOfClass("TextLabel").Text = "Toggle Key: " .. config.ToggleKey.Name
			if sidebarFooter then
				sidebarFooter.Text = config.ToggleKey.Name .. " • " .. guiHostName
			end
		end)
		addActionButton("Accent: " .. config.AccentPreset, "Cycle", function(btn)
			local order = { "Cobalt", "Crimson", "Emerald", "Amethyst" }
			local idx = table.find(order, config.AccentPreset) or 1
			config.AccentPreset = order[(idx % #order) + 1]
			btn.Parent:FindFirstChildOfClass("TextLabel").Text = "Accent: " .. config.AccentPreset
			applyTheme()
		end)

		heading("Lifecycle")
		addActionButton("Reset Active Features", "Reset OFF", function()
			if resetAllFeatures then
				resetAllFeatures()
			end
			renderPage("Settings")
		end)
		addActionButton("Unload Script", "Unload", function()
			if cleanupAll then
				cleanupAll()
			end
		end)
		info(string.format(
			"Host:%s | hook:%s | cclosure:%s | gc:%s",
			guiHostName,
			hasHookMetamethod and "Y" or "N",
			hasNewCClosure and "Y" or "N",
			hasGetGC and "Y" or "N"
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
	state.magicBullet = false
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
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Text = label,
		TextColor3 = Color3.fromRGB(130, 136, 150),
		TextSize = 11,
		Font = Enum.Font.GothamMedium,
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, navContainer)

	local dot = make("Frame", {
		Size = UDim2.new(1, 0, 0, 2),
		Position = UDim2.new(0, 0, 1, -2),
		BackgroundColor3 = accent().Primary,
		BorderSizePixel = 0,
		Visible = false,
	}, button)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)

	navButtons[label] = button
	navDots[label] = dot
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
syncEspPreviewModel()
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
	minButton.Text = minimized and "+" or "—"
	if bodyRow then
		bodyRow.Visible = not minimized
	end
	if tabStrip then
		tabStrip.Visible = not minimized
	end
	tweenProp(main, {
		Size = minimized and UDim2.fromOffset(720, 32) or UDim2.fromOffset(720, 560),
	}, 0.14)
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

	if espPreviewWorldModel then
		local previewChar = espPreviewWorldModel:FindFirstChildOfClass("Model")
		if previewChar and previewChar.PrimaryPart then
			previewChar:PivotTo(CFrame.new(0, 0, 0) * CFrame.Angles(0, now * 0.65, 0))
		end
	end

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
	task.defer(syncEspPreviewModel)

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
	state.magicBullet = false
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
