-- BLACKGLASS v2.1 | Low-Overhead Pure Client Executor Script
-- Safe to re-execute: cleans up any prior BLACKGLASS instance before mounting.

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

local player = Players.LocalPlayer
if not player then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	player = Players.LocalPlayer
end

-- Executor capability detection
local hasHookMetamethod = (type(hookmetamethod) == "function")
	and (type(getnamecallmethod) == "function")
	and (type(checkcaller) == "function")
local hasNewCClosure = (type(newcclosure) == "function")
local hasGetGC = (type(getgc) == "function")
local hasGetHui = (type(gethui) == "function")

local function wrapClosure(fn)
	if hasNewCClosure then
		return newcclosure(fn)
	end
	return fn
end

local function randomTag()
	return "UI_" .. string.sub(HttpService:GenerateGUID(false), 1, 8)
end

local ACCENT_PRESETS = {
	Cobalt = {
		Primary = Color3.fromRGB(59, 130, 246),
		Hover = Color3.fromRGB(37, 99, 235),
		Soft = Color3.fromRGB(23, 42, 84),
		Text = Color3.fromRGB(147, 197, 253),
	},
	Crimson = {
		Primary = Color3.fromRGB(225, 29, 72),
		Hover = Color3.fromRGB(190, 18, 60),
		Soft = Color3.fromRGB(88, 20, 44),
		Text = Color3.fromRGB(253, 164, 175),
	},
	Emerald = {
		Primary = Color3.fromRGB(16, 185, 129),
		Hover = Color3.fromRGB(5, 150, 105),
		Soft = Color3.fromRGB(14, 62, 48),
		Text = Color3.fromRGB(110, 231, 183),
	},
	Amethyst = {
		Primary = Color3.fromRGB(139, 92, 246),
		Hover = Color3.fromRGB(124, 58, 237),
		Soft = Color3.fromRGB(49, 28, 92),
		Text = Color3.fromRGB(196, 181, 253),
	},
}

local config = {
	WalkSpeed = 32,
	JumpPower = 60,
	OrbitRadius = 12,
	OrbitSpeed = 4.5,
	OrbitHeight = 2,
	VehicleMultiplier = 1.5,
	FlySpeed = 55,
	VehicleFlySpeed = 85,
	FieldOfView = 80,
	AimbotFOV = 140,
	AimbotSmoothness = 0.25,
	RapidFireDelay = 0.08,
	MenuScale = 1.0,
	ToggleKey = Enum.KeyCode.Return,
	AccentPreset = "Cobalt",
}

local DEFAULT_WALK_SPEED = 16
local DEFAULT_JUMP_POWER = 50
local DEFAULT_JUMP_HEIGHT = 7.2

local state = {
	walkSpeed = false,
	customJumpPower = false,
	infiniteJump = false,
	noclip = false,
	characterFly = false,
	orbitPlayer = false,
	vehicleSpeed = false,
	vehicleFly = false,
	fullbright = false,
	customFOV = false,
	playerESP = false,
	npcESP = false,
	showFOVCircle = false,
	dragFOVCircle = false,
	teamCheck = true,
	includeTestNPCs = false,
	cameraAimbot = false,
	silentAim = false,
	rapidFire = false,
	spectating = false,
	-- Anti-cheat / Adonis mitigation toggles
	acPropertySpoof = false,
	acBlockKick = true,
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
local gui
local fovCircleFrame, fovStroke, fovDragHandle
local fovCustomPos = nil
local main, mainStroke, titleLabel, statusLabel, bypassBadgeLabel, uiScale
local navButtons = {}
local activePage = "Movement"
local flyAttachment, flyVelocity
local orbitAttachment, orbitVelocity
local orbitAngle = 0
local vehicleAttachment, vehicleVelocity
local lastRapidFireTick = 0
local lastFovCheckTick = 0
local lastStatusTick = 0
local fovHasTarget = false
local seatBaseMaxSpeed = {}
local cachedCharParts = {}
local savedPartCollide = {}
local toggleUpdaters = {}
local espHighlights = {}
local connections = {}
local cleanupAll

-- Direct instance caches for O(1) hook checks (no IsA / IsDescendantOf in hot path)
local activeHumanoid = nil
local activeCamera = initialCamera
local activeMouse = player:GetMouse()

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
		fn()
	end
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

local function getFovRadiusPx(camera)
	if not camera then
		return 140
	end
	return math.max(30, (config.AimbotFOV / 180) * math.min(camera.ViewportSize.X, camera.ViewportSize.Y))
end

local function getFovCenterPx(camera)
	if fovCircleFrame and fovCircleFrame.Parent then
		local absPos = fovCircleFrame.AbsolutePosition
		local absSize = fovCircleFrame.AbsoluteSize
		if absSize.X > 0 and absSize.Y > 0 then
			return Vector2.new(absPos.X + absSize.X * 0.5, absPos.Y + absSize.Y * 0.5)
		end
	end
	if camera then
		return Vector2.new(camera.ViewportSize.X * 0.5, camera.ViewportSize.Y * 0.5)
	end
	return Vector2.zero
end

local function evaluateModelTarget(model, myRoot, camera, maxScreenFovDeg, fovCenter, maxPx, bestPart, bestScore)
	if not model or model == character() then
		return bestPart, bestScore
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local aimPart = getAimPart(model)
	local alive = (not hum) or (hum.Health > 0 and hum:GetState() ~= Enum.HumanoidStateType.Dead)
	if alive and aimPart then
		if maxScreenFovDeg and camera then
			local screenPos, onScreen = camera:WorldToViewportPoint(aimPart.Position)
			if onScreen and screenPos.Z > 0 then
				local pxDist = (Vector2.new(screenPos.X, screenPos.Y) - fovCenter).Magnitude
				if pxDist <= maxPx and pxDist < bestScore then
					return aimPart, pxDist
				end
			end
		else
			local worldDist = (aimPart.Position - myRoot.Position).Magnitude
			if worldDist < bestScore then
				return aimPart, worldDist
			end
		end
	end
	return bestPart, bestScore
end

local function findNearestTarget(maxScreenFovDeg)
	local myRoot = rootPart()
	local camera = workspace.CurrentCamera
	if not myRoot then
		return nil
	end

	local bestPart = nil
	local bestScore = math.huge
	local fovCenter = maxScreenFovDeg and getFovCenterPx(camera) or Vector2.zero
	local maxPx = maxScreenFovDeg and getFovRadiusPx(camera) or 0

	for _, other in ipairs(Players:GetPlayers()) do
		if isEnemyPlayer(other) and other.Character then
			bestPart, bestScore = evaluateModelTarget(
				other.Character, myRoot, camera, maxScreenFovDeg, fovCenter, maxPx, bestPart, bestScore
			)
		end
	end

	if state.includeTestNPCs then
		for _, tagged in ipairs(CollectionService:GetTagged("TestNPC")) do
			if tagged:IsA("Model") then
				bestPart, bestScore = evaluateModelTarget(
					tagged, myRoot, camera, maxScreenFovDeg, fovCenter, maxPx, bestPart, bestScore
				)
			end
		end
	end

	return bestPart
end

local function restoreSpectate()
	state.spectating = false
	refreshToggle("spectating")
	local camera = workspace.CurrentCamera
	local hum = humanoid()
	if camera and hum then
		camera.CameraSubject = hum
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
	local targetPart = findNearestTarget(nil)
	local targetModel = targetPart and targetPart:FindFirstAncestorOfClass("Model")
	local targetHum = targetModel and targetModel:FindFirstChildOfClass("Humanoid")
	if not targetHum then
		restoreSpectate()
		return false
	end
	camera.CameraSubject = targetHum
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
		hum.PlatformStand = false
	end
end

local function destroyOrbit()
	if orbitVelocity then
		pcall(function()
			orbitVelocity:Destroy()
		end)
	end
	if orbitAttachment then
		pcall(function()
			orbitAttachment:Destroy()
		end)
	end
	orbitVelocity, orbitAttachment = nil, nil
end

local function setOrbitPlayer(enabled)
	state.orbitPlayer = enabled
	destroyOrbit()
	refreshToggle("orbitPlayer")

	if not enabled then
		return true
	end

	local root = rootPart()
	if not root then
		state.orbitPlayer = false
		refreshToggle("orbitPlayer")
		return false
	end

	orbitAttachment = Instance.new("Attachment")
	orbitAttachment.Name = randomTag()
	orbitAttachment.Parent = root

	orbitVelocity = Instance.new("LinearVelocity")
	orbitVelocity.Name = randomTag()
	orbitVelocity.Attachment0 = orbitAttachment
	orbitVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
	orbitVelocity.MaxForce = math.huge
	orbitVelocity.VectorVelocity = Vector3.zero
	orbitVelocity.Parent = root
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

	hum.PlatformStand = true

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
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			table.insert(cachedCharParts, desc)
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
				part.CanCollide = false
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
			hum.JumpHeight = state.customJumpPower and math.clamp(config.JumpPower * 0.144, 4, 30) or DEFAULT_JUMP_HEIGHT
		end
	end)
end

local function removeESP(model)
	local highlight = espHighlights[model]
	if highlight then
		pcall(function()
			highlight:Destroy()
		end)
	end
	espHighlights[model] = nil
end

local function ensureHighlight(model, fillColor)
	if not model or not model.Parent or model == character() or espHighlights[model] then
		return
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = randomTag()
	highlight.FillColor = fillColor
	highlight.OutlineColor = Color3.fromRGB(226, 232, 240)
	highlight.FillTransparency = 0.55
	highlight.OutlineTransparency = 0.15
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Adornee = model
	highlight.Parent = gui
	espHighlights[model] = highlight
end

local function updateESP()
	if cleanedUp then
		return
	end

	local validTargets = {}
	if state.playerESP then
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player and other.Character then
				validTargets[other.Character] = isEnemyPlayer(other)
					and Color3.fromRGB(225, 29, 72)
					or Color3.fromRGB(16, 185, 129)
			end
		end
	end
	if state.npcESP then
		for _, model in ipairs(CollectionService:GetTagged("TestNPC")) do
			if model:IsA("Model") and model ~= character() and not validTargets[model] then
				validTargets[model] = accent().Primary
			end
		end
	end

	for model, highlight in pairs(espHighlights) do
		local color = validTargets[model]
		if not color or not model.Parent or not highlight or not highlight.Parent then
			removeESP(model)
		else
			highlight.FillColor = color
		end
	end

	for model, color in pairs(validTargets) do
		ensureHighlight(model, color)
	end
end

-- Non-blocking, chunked GC scan (prevents game freeze)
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
				-- Yield every 450 functions so the frame budget stays under 2ms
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

-- Suspicious remote payload classifier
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
	local nameLower = string.lower(remote.Name)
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

-- Ultra-lightweight Metamethod Hooks (O(1) fast-exit when idle)
if hasHookMetamethod then
	local oldIndex
	local oldNamecall

	local function getSilentTargetPos()
		if cleanedUp or not state.silentAim then
			return nil
		end
		local part = findNearestTarget(config.AimbotFOV)
		return part and part.Position or nil
	end

	pcall(function()
		oldIndex = hookmetamethod(game, "__index", wrapClosure(function(self, key)
			if cleanedUp or (not state.acPropertySpoof and not state.silentAim) or checkcaller() then
				return oldIndex(self, key)
			end

			-- 1. O(1) Direct-reference Property Spoof
			if state.acPropertySpoof then
				if self == activeHumanoid then
					if key == "WalkSpeed" and state.walkSpeed then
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

			-- 2. Silent Aim Mouse redirection (O(1) self == activeMouse check)
			if state.silentAim and self == activeMouse then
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

	pcall(function()
		oldNamecall = hookmetamethod(game, "__namecall", wrapClosure(function(self, ...)
			if cleanedUp or (not state.acBlockKick and not state.acFilterRemotes and not state.silentAim) or checkcaller() then
				return oldNamecall(self, ...)
			end

			local method = getnamecallmethod()

			-- 1. Client Kick Blocker
			if state.acBlockKick and self == player and (method == "Kick" or method == "kick") then
				bypassStats.blockedKicks += 1
				return nil
			end

			-- 2. Suspicious Anti-Cheat Remote Filter
			if state.acFilterRemotes and (method == "FireServer" or method == "InvokeServer") then
				local args = { ... }
				if isSuspiciousRemoteCall(self, args) then
					bypassStats.blockedRemotes += 1
					if method == "InvokeServer" then
						return nil
					end
					return
				end
			end

			-- 3. Silent Aim Workspace Raycast redirection
			if state.silentAim and self == workspace then
				if method == "Raycast" then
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
				elseif method == "FindPartOnRay" or method == "FindPartOnRayWithIgnoreList" or method == "FindPartOnRayWithWhitelist" then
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
end

local function make(className, properties, parent)
	local object = Instance.new(className)
	for key, value in pairs(properties) do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function resolveGuiParent()
	if hasGetHui then
		local okHui, hui = pcall(gethui)
		if okHui and hui then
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
				gui.Parent = pg
				fallback:Destroy()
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
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, guiParent)

-- Draggable & Dynamic FOV Circle
fovCircleFrame = make("Frame", {
	Name = randomTag(),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(280, 280),
	BackgroundTransparency = 1,
	Active = false,
	Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, fovCircleFrame)
fovStroke = make("UIStroke", {
	Color = accent().Primary,
	Thickness = 1.6,
	Transparency = 0.18,
}, fovCircleFrame)

fovDragHandle = make("TextButton", {
	Name = randomTag(),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 1, 14),
	Size = UDim2.fromOffset(104, 22),
	BackgroundColor3 = Color3.fromRGB(14, 18, 27),
	Text = "✥ DRAG FOV",
	TextColor3 = accent().Text,
	TextSize = 10,
	Font = Enum.Font.GothamBold,
	AutoButtonColor = false,
	BorderSizePixel = 0,
	Visible = false,
}, fovCircleFrame)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, fovDragHandle)
make("UIStroke", { Color = accent().Primary, Thickness = 1, Transparency = 0.3 }, fovDragHandle)

local function syncFovDragState()
	if not fovCircleFrame or not fovDragHandle then
		return
	end
	fovCircleFrame.Active = state.dragFOVCircle
	fovDragHandle.Visible = state.showFOVCircle and state.dragFOVCircle
end

-- Enable dragging the FOV circle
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

-- Main Window Shell
main = make("Frame", {
	Name = randomTag(),
	Size = UDim2.fromOffset(660, 470),
	Position = UDim2.new(0.5, -330, 0.5, -235),
	BackgroundColor3 = Color3.fromRGB(10, 13, 19),
	BorderSizePixel = 0,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, main)
mainStroke = make("UIStroke", { Color = accent().Primary, Thickness = 1.3, Transparency = 0.3 }, main)
uiScale = make("UIScale", { Scale = config.MenuScale }, main)

local titleBar = make("Frame", {
	Name = randomTag(),
	Size = UDim2.new(1, 0, 0, 48),
	BackgroundColor3 = Color3.fromRGB(15, 19, 28),
	BorderSizePixel = 0,
}, main)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, titleBar)

make("Frame", {
	Size = UDim2.new(1, 0, 0, 1),
	Position = UDim2.new(0, 0, 1, -1),
	BackgroundColor3 = Color3.fromRGB(30, 41, 59),
	BorderSizePixel = 0,
}, titleBar)

local accentDot = make("Frame", {
	Size = UDim2.fromOffset(8, 8),
	Position = UDim2.fromOffset(14, 20),
	BackgroundColor3 = accent().Primary,
	BorderSizePixel = 0,
}, titleBar)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, accentDot)

titleLabel = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(30, 0),
	Size = UDim2.new(0.42, 0, 1, 0),
	Font = Enum.Font.GothamBold,
	Text = "BLACKGLASS  //  V2.1",
	TextColor3 = Color3.fromRGB(241, 245, 249),
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
}, titleBar)

bypassBadgeLabel = make("TextLabel", {
	BackgroundColor3 = Color3.fromRGB(20, 27, 40),
	Position = UDim2.new(0.42, 0, 0.5, -11),
	Size = UDim2.fromOffset(140, 22),
	Font = Enum.Font.Code,
	Text = hasHookMetamethod and "SHIELD: READY" or "SHIELD: BASIC",
	TextColor3 = hasHookMetamethod and Color3.fromRGB(52, 211, 153) or Color3.fromRGB(251, 191, 36),
	TextSize = 10,
	BorderSizePixel = 0,
}, titleBar)
make("UICorner", { CornerRadius = UDim.new(0, 4) }, bypassBadgeLabel)

statusLabel = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.new(0.65, 0, 0, 0),
	Size = UDim2.new(0.27, 0, 1, 0),
	Font = Enum.Font.Code,
	Text = "SYS: READY",
	TextColor3 = accent().Text,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Right,
}, titleBar)

local closeButton = make("TextButton", {
	Size = UDim2.fromOffset(28, 26),
	Position = UDim2.new(1, -38, 0.5, -13),
	BackgroundColor3 = Color3.fromRGB(159, 18, 57),
	Text = "×",
	TextColor3 = Color3.new(1, 1, 1),
	TextSize = 18,
	Font = Enum.Font.GothamBold,
	BorderSizePixel = 0,
}, titleBar)
make("UICorner", { CornerRadius = UDim.new(0, 5) }, closeButton)

local sidebar = make("Frame", {
	Position = UDim2.fromOffset(12, 58),
	Size = UDim2.fromOffset(148, 400),
	BackgroundColor3 = Color3.fromRGB(14, 18, 26),
	BorderSizePixel = 0,
}, main)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, sidebar)
make("UIStroke", { Color = Color3.fromRGB(28, 36, 52), Thickness = 1 }, sidebar)
make("UIListLayout", {
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, sidebar)
make("UIPadding", {
	PaddingTop = UDim.new(0, 10),
	PaddingLeft = UDim.new(0, 10),
	PaddingRight = UDim.new(0, 10),
}, sidebar)

local content = make("ScrollingFrame", {
	Position = UDim2.fromOffset(170, 58),
	Size = UDim2.new(1, -182, 1, -70),
	BackgroundColor3 = Color3.fromRGB(14, 18, 26),
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = accent().Primary,
	CanvasSize = UDim2.fromOffset(0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, main)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, content)
make("UIStroke", { Color = Color3.fromRGB(28, 36, 52), Thickness = 1 }, content)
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

local function refreshNavStyles()
	local pal = accent()
	for label, btn in pairs(navButtons) do
		local selected = (label == activePage)
		btn.BackgroundColor3 = selected and pal.Primary or Color3.fromRGB(21, 27, 38)
		btn.TextColor3 = selected and Color3.new(1, 1, 1) or Color3.fromRGB(186, 198, 214)
	end
end

local function applyTheme()
	local pal = accent()
	if mainStroke then
		mainStroke.Color = pal.Primary
	end
	if accentDot then
		accentDot.BackgroundColor3 = pal.Primary
	end
	if statusLabel then
		statusLabel.TextColor3 = pal.Text
	end
	if content then
		content.ScrollBarImageColor3 = pal.Primary
	end
	if fovStroke then
		fovStroke.Color = pal.Primary
	end
	if fovDragHandle then
		fovDragHandle.TextColor3 = pal.Text
		local handleStroke = fovDragHandle:FindFirstChildOfClass("UIStroke")
		if handleStroke then
			handleStroke.Color = pal.Primary
		end
	end
	if uiScale then
		uiScale.Scale = config.MenuScale
	end
	refreshNavStyles()
	updateESP()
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
		Size = UDim2.new(1, -4, 0, height or 38),
		BackgroundColor3 = Color3.fromRGB(20, 26, 37),
		BorderSizePixel = 0,
	}, content)
	make("UICorner", { CornerRadius = UDim.new(0, 5) }, frame)
	make("UIStroke", { Color = Color3.fromRGB(32, 41, 58), Thickness = 1 }, frame)
	return frame
end

local function info(text)
	local card = make("Frame", {
		Size = UDim2.new(1, -4, 0, 42),
		BackgroundColor3 = Color3.fromRGB(16, 21, 31),
		BorderSizePixel = 0,
	}, content)
	make("UICorner", { CornerRadius = UDim.new(0, 5) }, card)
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
	local frame = rowFrame(38)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -88, 1, 0),
		Font = Enum.Font.Gotham,
		Text = label,
		TextColor3 = Color3.fromRGB(226, 232, 240),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frame)

	local button = make("TextButton", {
		Size = UDim2.fromOffset(62, 24),
		Position = UDim2.new(1, -72, 0.5, -12),
		BackgroundColor3 = state[key] and accent().Primary or Color3.fromRGB(45, 56, 75),
		Text = state[key] and "ON" or "OFF",
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 11,
		Font = Enum.Font.GothamBold,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, button)

	local function syncVisual()
		if not button.Parent then
			return
		end
		local active = state[key] and true or false
		button.Text = active and "ON" or "OFF"
		button.BackgroundColor3 = active and accent().Primary or Color3.fromRGB(45, 56, 75)
	end

	toggleUpdaters[key] = syncVisual

	button.MouseButton1Click:Connect(function()
		local nextValue = not state[key]
		if callback and callback(nextValue) == false then
			syncVisual()
			return
		end
		state[key] = nextValue
		syncVisual()
	end)
end

local function addActionButton(label, buttonText, callback)
	local frame = rowFrame(38)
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
		Size = UDim2.fromOffset(92, 24),
		Position = UDim2.new(1, -102, 0.5, -12),
		BackgroundColor3 = accent().Soft,
		Text = buttonText,
		TextColor3 = accent().Text,
		TextSize = 11,
		Font = Enum.Font.GothamBold,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, button)
	make("UIStroke", { Color = accent().Primary, Thickness = 1, Transparency = 0.45 }, button)

	button.MouseButton1Click:Connect(function()
		if callback then
			callback(button)
		end
	end)
end

local function applyConfigSideEffects(key)
	if key == "WalkSpeed" and state.walkSpeed and humanoid() then
		humanoid().WalkSpeed = config.WalkSpeed
	elseif key == "JumpPower" and state.customJumpPower and humanoid() then
		applyJumpPower(humanoid())
	elseif key == "VehicleMultiplier" and state.vehicleSpeed then
		local _, _, seat = currentVehicle()
		if seat then
			applyVehicleSpeed(seat)
		end
	elseif key == "FieldOfView" and state.customFOV and workspace.CurrentCamera then
		workspace.CurrentCamera.FieldOfView = config.FieldOfView
	elseif key == "MenuScale" and uiScale then
		uiScale.Scale = config.MenuScale
	end
end

-- Interactive Slider + Numeric Box Control
local function addSlider(label, key, minimum, maximum, decimals)
	decimals = decimals or 0
	local frame = rowFrame(52)

	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 4),
		Size = UDim2.new(1, -105, 0, 20),
		Font = Enum.Font.Gotham,
		Text = label,
		TextColor3 = Color3.fromRGB(226, 232, 240),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frame)

	local box = make("TextBox", {
		Size = UDim2.fromOffset(74, 20),
		Position = UDim2.new(1, -84, 0, 5),
		BackgroundColor3 = Color3.fromRGB(11, 14, 21),
		Text = tostring(config[key]),
		TextColor3 = accent().Text,
		TextSize = 11,
		Font = Enum.Font.Code,
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, box)

	local track = make("TextButton", {
		Position = UDim2.fromOffset(12, 32),
		Size = UDim2.new(1, -24, 0, 8),
		BackgroundColor3 = Color3.fromRGB(11, 14, 21),
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, track)

	local fill = make("Frame", {
		Size = UDim2.fromScale(math.clamp((config[key] - minimum) / (maximum - minimum), 0, 1), 1),
		BackgroundColor3 = accent().Primary,
		BorderSizePixel = 0,
	}, track)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)

	local function setValue(rawVal)
		local clamped = math.clamp(rawVal, minimum, maximum)
		if decimals > 0 then
			local mult = 10 ^ decimals
			clamped = math.floor(clamped * mult + 0.5) / mult
		else
			clamped = math.floor(clamped + 0.5)
		end
		config[key] = clamped
		box.Text = tostring(clamped)
		local alpha = math.clamp((clamped - minimum) / (maximum - minimum), 0, 1)
		fill.Size = UDim2.fromScale(alpha, 1)
		applyConfigSideEffects(key)
	end

	local sliding = false
	local function updateFromScreenX(screenX)
		local absPos = track.AbsolutePosition.X
		local absWidth = math.max(track.AbsoluteSize.X, 1)
		local alpha = math.clamp((screenX - absPos) / absWidth, 0, 1)
		setValue(minimum + alpha * (maximum - minimum))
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
		setValue(number)
	end)
end

local function renderPage(name)
	activePage = name
	refreshNavStyles()
	clearContent()

	if name == "Movement" then
		heading("CHARACTER LOCOMOTION")
		addToggle("WalkSpeed override", "walkSpeed", function(on)
			local hum = humanoid()
			if not hum then
				return false
			end
			if on then
				hum.WalkSpeed = config.WalkSpeed
			end
		end)
		addSlider("WalkSpeed value", "WalkSpeed", 16, 120, 0)
		addToggle("Jump override (Power/Height)", "customJumpPower", function(on)
			local hum = humanoid()
			if not hum then
				return false
			end
			state.customJumpPower = on
			applyJumpPower(hum)
		end)
		addSlider("Jump value", "JumpPower", 25, 160, 0)
		addToggle("Infinite Jump", "infiniteJump")
		addToggle("Noclip", "noclip", function(on)
			setNoclip(on)
			return true
		end)
		addToggle("Character Fly", "characterFly", function(on)
			return setCharacterFly(on)
		end)
		addSlider("Fly speed", "FlySpeed", 10, 180, 0)
		heading("ORBIT & TELEPORT")
		addToggle("Orbit Nearest Target", "orbitPlayer", function(on)
			return setOrbitPlayer(on)
		end)
		addSlider("Orbit radius", "OrbitRadius", 3, 60, 1)
		addSlider("Orbit speed", "OrbitSpeed", 0.5, 25, 1)
		addSlider("Orbit height offset", "OrbitHeight", -10, 20, 1)
		addActionButton("Teleport to Nearest Target", "TP Now", function()
			local myRoot = rootPart()
			local target = findNearestTarget(nil)
			if myRoot and target then
				myRoot.CFrame = target.CFrame + Vector3.new(0, 3, 3)
			end
		end)
		info("WASD + Space + Left Ctrl for Fly. Enable Property Spoof in Bypass if a game checks WalkSpeed/Jump.")
	elseif name == "Vehicle" then
		heading("VEHICLE CONTROLS")
		addSlider("Speed multiplier", "VehicleMultiplier", 1, 5, 1)
		addToggle("Vehicle speed", "vehicleSpeed", function(on)
			return setVehicleSpeed(on)
		end)
		addSlider("Vehicle fly speed", "VehicleFlySpeed", 20, 200, 0)
		addToggle("Vehicle Fly", "vehicleFly", function(on)
			return setVehicleFly(on)
		end)
		info("Sit in a VehicleSeat first. Pure client physics; zero remotes.")
	elseif name == "Combat" then
		heading("TARGETING & FOV CIRCLE")
		addToggle("Team Check", "teamCheck", function(on)
			state.teamCheck = on
			updateESP()
		end)
		addToggle("Include TestNPC Targets", "includeTestNPCs")
		addToggle("Show FOV Circle", "showFOVCircle", function(on)
			state.showFOVCircle = on
			fovCircleFrame.Visible = on
			syncFovDragState()
		end)
		addToggle("Drag FOV Circle (Unlock Position)", "dragFOVCircle", function(on)
			state.dragFOVCircle = on
			syncFovDragState()
		end)
		addActionButton("Reset FOV Circle to Center", "Center", function()
			fovCustomPos = nil
			if fovCircleFrame then
				fovCircleFrame.Position = UDim2.fromScale(0.5, 0.5)
			end
		end)
		addSlider("Aimbot / Silent FOV", "AimbotFOV", 15, 180, 0)
		heading("AIM & WEAPON")
		addToggle("Camera Aimbot (Hold RMB)", "cameraAimbot")
		addSlider("Aimbot smoothness", "AimbotSmoothness", 0.05, 1, 2)
		addToggle("Silent Aim (Mouse/Raycast)", "silentAim", function(on)
			if on and not hasHookMetamethod then
				return false
			end
		end)
		addToggle("Rapid Fire (Hold LMB)", "rapidFire")
		addSlider("Rapid fire delay (sec)", "RapidFireDelay", 0.02, 1, 2)
		info("Enable 'Drag FOV Circle' to reposition the circle anywhere on screen; targeting locks onto the circle's center.")
	elseif name == "Visuals" then
		heading("ESP & CAMERA")
		addToggle("Player ESP (Highlight)", "playerESP", function(on)
			state.playerESP = on
			updateESP()
		end)
		addToggle("TestNPC ESP (Highlight)", "npcESP", function(on)
			state.npcESP = on
			updateESP()
		end)
		addToggle("Spectate Nearest Target", "spectating", function(on)
			return setSpectateNearest(on)
		end)
		addToggle("Fullbright", "fullbright", function(on)
			if on then
				Lighting.Brightness = 3
				Lighting.ClockTime = 14
				Lighting.FogEnd = 100000
				Lighting.GlobalShadows = false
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
			camera.FieldOfView = on and config.FieldOfView or oldFOV
		end)
		addSlider("Field of View", "FieldOfView", 40, 120, 0)
		info("Player ESP colors enemies crimson and teammates emerald when Team Check is enabled.")
	elseif name == "Bypass" then
		heading("CLIENT ANTI-CHEAT & ADONIS SHIELD")
		addToggle("Block Client Kick (player:Kick)", "acBlockKick", function(on)
			if on and not hasHookMetamethod then
				return false
			end
		end)
		addToggle("Property Spoof (WalkSpeed/Jump/Noclip/FOV)", "acPropertySpoof", function(on)
			if on and not hasHookMetamethod then
				return false
			end
		end)
		addToggle("Filter AC Detection Remotes", "acFilterRemotes", function(on)
			if on and not hasHookMetamethod then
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
			state.walkSpeed = false
			state.customJumpPower = false
			state.infiniteJump = false
			setNoclip(false)
			setCharacterFly(false)
			setOrbitPlayer(false)
			setVehicleSpeed(false)
			setVehicleFly(false)
			restoreSpectate()
			state.playerESP = false
			state.npcESP = false
			state.showFOVCircle = false
			state.dragFOVCircle = false
			fovCircleFrame.Visible = false
			syncFovDragState()
			state.cameraAimbot = false
			state.silentAim = false
			state.rapidFire = false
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

local function addNavButton(label)
	local button = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 35),
		BackgroundColor3 = Color3.fromRGB(21, 27, 38),
		Text = label,
		TextColor3 = Color3.fromRGB(186, 198, 214),
		TextSize = 12,
		Font = Enum.Font.GothamSemibold,
		BorderSizePixel = 0,
	}, sidebar)
	make("UICorner", { CornerRadius = UDim.new(0, 5) }, button)
	navButtons[label] = button
	button.MouseButton1Click:Connect(function()
		renderPage(label)
	end)
end

addNavButton("Movement")
addNavButton("Vehicle")
addNavButton("Combat")
addNavButton("Visuals")
addNavButton("Bypass")
addNavButton("Settings")
renderPage("Movement")
applyTheme()

-- Drag window by its title bar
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

closeButton.MouseButton1Click:Connect(function()
	main.Visible = false
end)

addConnection(UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == config.ToggleKey or (config.ToggleKey == Enum.KeyCode.Return and input.KeyCode == Enum.KeyCode.KeypadEnter) then
		if UserInputService:GetFocusedTextBox() then
			return
		end
		main.Visible = not main.Visible
	end

	if input.KeyCode == Enum.KeyCode.Space and state.infiniteJump then
		local hum = humanoid()
		if hum and hum:GetState() ~= Enum.HumanoidStateType.Dead then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end
end))

addConnection(RunService.Stepped:Connect(function()
	if state.noclip then
		applyNoclipStep()
	end
end))

addConnection(RunService.Heartbeat:Connect(function(dt)
	local hum = humanoid()
	if state.walkSpeed and hum then
		hum.WalkSpeed = config.WalkSpeed
	end
	if state.customJumpPower and hum then
		applyJumpPower(hum)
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
		local root = rootPart()
		local targetPart = findNearestTarget(nil)
		if not root or not targetPart then
			setOrbitPlayer(false)
		else
			if not orbitVelocity then
				setOrbitPlayer(true)
			end
			if orbitVelocity then
				orbitAngle += config.OrbitSpeed * math.max(dt, 1 / 240)
				local desiredPos = targetPart.Position
					+ Vector3.new(math.cos(orbitAngle) * config.OrbitRadius, config.OrbitHeight, math.sin(orbitAngle) * config.OrbitRadius)
				local delta = desiredPos - root.Position
				local speed = math.max(config.OrbitSpeed * config.OrbitRadius, 24)
				orbitVelocity.VectorVelocity = delta.Magnitude > 0.25 and (delta.Unit * math.min(delta.Magnitude * 8, speed)) or Vector3.zero
			end
		end
	end

	if state.rapidFire and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) and not UserInputService:GetFocusedTextBox() then
		local now = os.clock()
		if now - lastRapidFireTick >= config.RapidFireDelay then
			local tool = equippedTool()
			if tool then
				lastRapidFireTick = now
				pcall(function()
					tool:Activate()
				end)
			end
		end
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
	local now = os.clock()
	local camera = workspace.CurrentCamera
	activeCamera = camera

	-- Throttle HUD text updates to 4 Hz
	if now - lastStatusTick >= 0.25 then
		lastStatusTick = now
		if statusLabel and dt and dt > 0 then
			statusLabel.Text = string.format("FPS:%d | %s", math.clamp(math.floor(1 / dt + 0.5), 1, 999), activePage:upper())
		end
		if bypassBadgeLabel then
			local totalBlocked = bypassStats.blockedKicks + bypassStats.blockedRemotes + bypassStats.neutralizedFuncs
			if totalBlocked > 0 then
				bypassBadgeLabel.Text = string.format("SHIELD: %d BLOCKED", totalBlocked)
			end
		end
	end

	if fovCircleFrame and fovCircleFrame.Visible and camera then
		local diameter = getFovRadiusPx(camera) * 2
		fovCircleFrame.Size = UDim2.fromOffset(diameter, diameter)
		fovCircleFrame.Position = fovCustomPos or UDim2.fromScale(0.5, 0.5)

		-- Throttle FOV lock color check to ~15 Hz
		if (state.cameraAimbot or state.silentAim) and (now - lastFovCheckTick >= 0.065) then
			lastFovCheckTick = now
			fovHasTarget = findNearestTarget(config.AimbotFOV) ~= nil
		elseif not state.cameraAimbot and not state.silentAim then
			fovHasTarget = false
		end

		if fovStroke then
			fovStroke.Color = fovHasTarget and Color3.fromRGB(244, 63, 94) or accent().Primary
		end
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
	local targetPart = findNearestTarget(config.AimbotFOV)
	if not targetPart then
		return
	end
	local camPos = camera.CFrame.Position
	local goal = CFrame.lookAt(camPos, targetPart.Position)
	local alpha = math.clamp(config.AimbotSmoothness, 0.05, 1)
	camera.CFrame = camera.CFrame:Lerp(goal, alpha)
end))

local function setupCharacterCache(charModel)
	activeHumanoid = nil
	rebuildCachedCharParts(charModel)
	if not charModel then
		return
	end
	addConnection(charModel.DescendantAdded:Connect(function(desc)
		if desc:IsA("BasePart") then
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
	destroyOrbit()
	destroyVehicleFly()
	restoreAllSeatMaxSpeeds()

	local hum = newCharacter:WaitForChild("Humanoid", 5)
	if hum and hum:IsA("Humanoid") then
		activeHumanoid = hum
		if state.walkSpeed then
			hum.WalkSpeed = config.WalkSpeed
		end
		if state.customJumpPower then
			applyJumpPower(hum)
		end
		if not state.spectating and workspace.CurrentCamera then
			workspace.CurrentCamera.CameraSubject = hum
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
end))

addConnection(Players.PlayerAdded:Connect(function(other)
	addConnection(other.CharacterAdded:Connect(function()
		task.defer(updateESP)
	end))
end))

for _, other in ipairs(Players:GetPlayers()) do
	if other ~= player then
		addConnection(other.CharacterAdded:Connect(function()
			task.defer(updateESP)
		end))
	end
end

addConnection(Players.PlayerRemoving:Connect(function(other)
	if other.Character then
		removeESP(other.Character)
	end
end))

addConnection(CollectionService:GetInstanceAddedSignal("TestNPC"):Connect(function()
	task.defer(updateESP)
end))
addConnection(CollectionService:GetInstanceRemovedSignal("TestNPC"):Connect(function(instance)
	removeESP(instance)
end))

cleanupAll = function()
	if cleanedUp then
		return
	end
	cleanedUp = true
	state.walkSpeed = false
	state.customJumpPower = false
	state.infiniteJump = false
	state.noclip = false
	state.characterFly = false
	state.orbitPlayer = false
	state.vehicleSpeed = false
	state.vehicleFly = false
	state.fullbright = false
	state.customFOV = false
	state.playerESP = false
	state.npcESP = false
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
	destroyOrbit()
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

	for model in pairs(espHighlights) do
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
