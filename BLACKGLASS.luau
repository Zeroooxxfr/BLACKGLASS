-- BLACKGLASS | Pure Client Executor Script (Zero Remotes)
-- Safe to re-execute: cleans up any prior BLACKGLASS instance before mounting.
--
-- Pure client-side features only: no RemoteEvent / RemoteFunction calls.
-- Vehicle controls require sitting in a VehicleSeat.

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

local player = Players.LocalPlayer
if not player then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	player = Players.LocalPlayer
end

local ACCENT_PRESETS = {
	Cobalt = {
		Primary = Color3.fromRGB(59, 130, 246),
		Hover = Color3.fromRGB(37, 99, 235),
		Soft = Color3.fromRGB(30, 58, 138),
		Text = Color3.fromRGB(147, 197, 253),
	},
	Crimson = {
		Primary = Color3.fromRGB(225, 29, 72),
		Hover = Color3.fromRGB(190, 18, 60),
		Soft = Color3.fromRGB(136, 19, 55),
		Text = Color3.fromRGB(253, 164, 175),
	},
	Emerald = {
		Primary = Color3.fromRGB(16, 185, 129),
		Hover = Color3.fromRGB(5, 150, 105),
		Soft = Color3.fromRGB(6, 95, 70),
		Text = Color3.fromRGB(110, 231, 183),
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
	teamCheck = true,
	includeTestNPCs = false,
	cameraAimbot = false,
	silentAim = false,
	rapidFire = false,
	spectating = false,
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
local fovCircleFrame, fovStroke
local main, mainStroke, titleLabel, statusLabel, uiScale
local navButtons = {}
local activePage = "Movement"
local flyAttachment, flyVelocity
local orbitAttachment, orbitVelocity
local orbitAngle = 0
local vehicleAttachment, vehicleVelocity
local lastRapidFireTick = 0
local seatBaseMaxSpeed = {}
local savedPartCollide = {}
local toggleUpdaters = {}
local espHighlights = {}
local connections = {}
local cleanupAll

local hasExecutorHooks = (type(hookmetamethod) == "function")
	and (type(getnamecallmethod) == "function")
	and (type(checkcaller) == "function")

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
	local model = character()
	return model and model:FindFirstChildOfClass("Humanoid")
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
	return math.max(40, (config.AimbotFOV / 180) * math.min(camera.ViewportSize.X, camera.ViewportSize.Y))
end

local function findNearestTarget(maxScreenFovDeg)
	local myRoot = rootPart()
	local camera = workspace.CurrentCamera
	if not myRoot then
		return nil
	end

	local bestPart = nil
	local bestScore = math.huge
	local viewportCenter = camera and Vector2.new(camera.ViewportSize.X * 0.5, camera.ViewportSize.Y * 0.5) or Vector2.zero

	local candidateModels = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if isEnemyPlayer(other) and other.Character then
			table.insert(candidateModels, other.Character)
		end
	end
	if state.includeTestNPCs then
		for _, tagged in ipairs(CollectionService:GetTagged("TestNPC")) do
			if tagged:IsA("Model") and tagged ~= character() then
				table.insert(candidateModels, tagged)
			end
		end
	end

	for _, model in ipairs(candidateModels) do
		local hum = model:FindFirstChildOfClass("Humanoid")
		local aimPart = getAimPart(model)
		local alive = (not hum) or (hum.Health > 0 and hum:GetState() ~= Enum.HumanoidStateType.Dead)
		if alive and aimPart then
			local worldDist = (aimPart.Position - myRoot.Position).Magnitude
			if maxScreenFovDeg and camera then
				local screenPos, onScreen = camera:WorldToViewportPoint(aimPart.Position)
				if onScreen and screenPos.Z > 0 then
					local pxDist = (Vector2.new(screenPos.X, screenPos.Y) - viewportCenter).Magnitude
					local maxPx = getFovRadiusPx(camera)
					if pxDist <= maxPx and pxDist < bestScore then
						bestScore = pxDist
						bestPart = aimPart
					end
				end
			elseif worldDist < bestScore then
				bestScore = worldDist
				bestPart = aimPart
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
	orbitAttachment.Name = "BLACKGLASS_OrbitAttachment"
	orbitAttachment.Parent = root

	orbitVelocity = Instance.new("LinearVelocity")
	orbitVelocity.Name = "BLACKGLASS_OrbitVelocity"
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
	flyAttachment.Name = "BLACKGLASS_FlyAttachment"
	flyAttachment.Parent = root

	flyVelocity = Instance.new("LinearVelocity")
	flyVelocity.Name = "BLACKGLASS_FlyVelocity"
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
	vehicleAttachment.Name = "BLACKGLASS_VehicleFlyAttachment"
	vehicleAttachment.Parent = root

	vehicleVelocity = Instance.new("LinearVelocity")
	vehicleVelocity.Name = "BLACKGLASS_VehicleFlyVelocity"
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

local function applyNoclipStep()
	local model = character()
	if not model then
		return
	end
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			if savedPartCollide[part] == nil then
				savedPartCollide[part] = part.CanCollide
			end
			part.CanCollide = false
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
	highlight.Name = "BLACKGLASS_Highlight"
	highlight.FillColor = fillColor
	highlight.OutlineColor = Color3.fromRGB(226, 232, 240)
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

-- Client-side Silent Aim (Mouse & Workspace raycast hook; zero remotes)
if hasExecutorHooks then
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
		oldIndex = hookmetamethod(game, "__index", function(self, key)
			if not cleanedUp and state.silentAim and not checkcaller() and typeof(self) == "Instance" and self:IsA("Mouse") then
				local targetPos = getSilentTargetPos()
				if targetPos then
					local lowerKey = string.lower(tostring(key))
					if lowerKey == "hit" then
						return CFrame.new(targetPos)
					elseif lowerKey == "unitray" then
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
		end)
	end)

	pcall(function()
		oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
			if not cleanedUp and state.silentAim and not checkcaller() and self == workspace then
				local method = getnamecallmethod()
				local targetPos = getSilentTargetPos()
				if targetPos then
					local args = { ... }
					if method == "Raycast" and typeof(args[1]) == "Vector3" and typeof(args[2]) == "Vector3" then
						local origin = args[1]
						local len = math.max(args[2].Magnitude, 1)
						local dir = (targetPos - origin)
						if dir.Magnitude > 1e-4 then
							args[2] = dir.Unit * len
							return oldNamecall(self, table.unpack(args))
						end
					elseif (method == "FindPartOnRay" or method == "FindPartOnRayWithIgnoreList" or method == "FindPartOnRayWithWhitelist")
						and typeof(args[1]) == "Ray" then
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
			return oldNamecall(self, ...)
		end)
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
	local okCore, coreTarget = pcall(function()
		local existing = CoreGui:FindFirstChild("BLACKGLASS_UI_Host")
		if existing then
			return existing
		end
		local folder = Instance.new("Folder")
		folder.Name = "BLACKGLASS_UI_Host"
		folder.Parent = CoreGui
		return folder
	end)
	if okCore and coreTarget then
		return coreTarget, true
	end

	local fallback = player:FindFirstChild("PlayerGui")
	if not fallback then
		fallback = Instance.new("Folder")
		fallback.Name = "BLACKGLASS_PendingGuiHost"
		task.spawn(function()
			local pg = player:WaitForChild("PlayerGui", 15)
			if pg and not cleanedUp and gui and gui.Parent == fallback then
				gui.Parent = pg
				fallback:Destroy()
			end
		end)
	end
	return fallback, false
end

local guiParent, usingCoreGui = resolveGuiParent()

gui = make("ScreenGui", {
	Name = "BLACKGLASS",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, guiParent)

fovCircleFrame = make("Frame", {
	Name = "FOVCircle",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(280, 280),
	BackgroundTransparency = 1,
	Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, fovCircleFrame)
fovStroke = make("UIStroke", { Color = accent().Primary, Thickness = 1.5, Transparency = 0.2 }, fovCircleFrame)

main = make("Frame", {
	Name = "Main",
	Size = UDim2.fromOffset(620, 440),
	Position = UDim2.new(0.5, -310, 0.5, -220),
	BackgroundColor3 = Color3.fromRGB(11, 14, 20),
	BorderSizePixel = 0,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, main)
mainStroke = make("UIStroke", { Color = accent().Primary, Thickness = 1.2, Transparency = 0.35 }, main)
uiScale = make("UIScale", { Scale = config.MenuScale }, main)

local titleBar = make("Frame", {
	Name = "TitleBar",
	Size = UDim2.new(1, 0, 0, 44),
	BackgroundColor3 = Color3.fromRGB(17, 21, 30),
	BorderSizePixel = 0,
}, main)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, titleBar)

titleLabel = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(14, 0),
	Size = UDim2.new(0.55, 0, 1, 0),
	Font = Enum.Font.GothamBold,
	Text = "BLACKGLASS  /  CLIENT MENU",
	TextColor3 = Color3.fromRGB(241, 245, 249),
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
}, titleBar)

statusLabel = make("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.new(0.52, 0, 0, 0),
	Size = UDim2.new(0.4, 0, 1, 0),
	Font = Enum.Font.Code,
	Text = "SYS: READY",
	TextColor3 = accent().Text,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Right,
}, titleBar)

local closeButton = make("TextButton", {
	Size = UDim2.fromOffset(28, 26),
	Position = UDim2.new(1, -38, 0, 9),
	BackgroundColor3 = Color3.fromRGB(159, 18, 57),
	Text = "×",
	TextColor3 = Color3.new(1, 1, 1),
	TextSize = 18,
	Font = Enum.Font.GothamBold,
	BorderSizePixel = 0,
}, titleBar)
make("UICorner", { CornerRadius = UDim.new(0, 4) }, closeButton)

local sidebar = make("Frame", {
	Position = UDim2.fromOffset(10, 54),
	Size = UDim2.fromOffset(142, 376),
	BackgroundColor3 = Color3.fromRGB(15, 19, 27),
	BorderSizePixel = 0,
}, main)
make("UICorner", { CornerRadius = UDim.new(0, 5) }, sidebar)
make("UIListLayout", {
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, sidebar)
make("UIPadding", {
	PaddingTop = UDim.new(0, 8),
	PaddingLeft = UDim.new(0, 8),
	PaddingRight = UDim.new(0, 8),
}, sidebar)

local content = make("ScrollingFrame", {
	Position = UDim2.fromOffset(162, 54),
	Size = UDim2.new(1, -172, 1, -64),
	BackgroundColor3 = Color3.fromRGB(15, 19, 27),
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	CanvasSize = UDim2.fromOffset(0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, main)
make("UICorner", { CornerRadius = UDim.new(0, 5) }, content)
make("UIListLayout", {
	Padding = UDim.new(0, 7),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, content)
make("UIPadding", {
	PaddingTop = UDim.new(0, 10),
	PaddingLeft = UDim.new(0, 10),
	PaddingRight = UDim.new(0, 10),
	PaddingBottom = UDim.new(0, 10),
}, content)

local function refreshNavStyles()
	local pal = accent()
	for label, btn in pairs(navButtons) do
		local selected = (label == activePage)
		btn.BackgroundColor3 = selected and pal.Primary or Color3.fromRGB(24, 30, 42)
		btn.TextColor3 = selected and Color3.new(1, 1, 1) or Color3.fromRGB(203, 213, 225)
	end
end

local function applyTheme()
	local pal = accent()
	if mainStroke then
		mainStroke.Color = pal.Primary
	end
	if statusLabel then
		statusLabel.TextColor3 = pal.Text
	end
	if fovStroke then
		fovStroke.Color = pal.Primary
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
	make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -4, 0, 22),
		Font = Enum.Font.GothamBold,
		Text = text,
		TextColor3 = accent().Text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, content)
end

local function rowFrame(height)
	local frame = make("Frame", {
		Size = UDim2.new(1, -4, 0, height or 36),
		BackgroundColor3 = Color3.fromRGB(22, 28, 40),
		BorderSizePixel = 0,
	}, content)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, frame)
	return frame
end

local function info(text)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -4, 0, 38),
		Font = Enum.Font.Gotham,
		Text = text,
		TextColor3 = Color3.fromRGB(148, 163, 184),
		TextSize = 11,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, content)
end

local function addToggle(label, key, callback)
	local frame = rowFrame(36)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -85, 1, 0),
		Font = Enum.Font.Gotham,
		Text = label,
		TextColor3 = Color3.fromRGB(226, 232, 240),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frame)

	local button = make("TextButton", {
		Size = UDim2.fromOffset(60, 24),
		Position = UDim2.new(1, -70, 0.5, -12),
		BackgroundColor3 = state[key] and accent().Primary or Color3.fromRGB(51, 65, 85),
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
		button.BackgroundColor3 = active and accent().Primary or Color3.fromRGB(51, 65, 85)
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
	local frame = rowFrame(36)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -110, 1, 0),
		Font = Enum.Font.Gotham,
		Text = label,
		TextColor3 = Color3.fromRGB(226, 232, 240),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frame)

	local button = make("TextButton", {
		Size = UDim2.fromOffset(88, 24),
		Position = UDim2.new(1, -98, 0.5, -12),
		BackgroundColor3 = accent().Soft,
		Text = buttonText,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 11,
		Font = Enum.Font.GothamBold,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, button)

	button.MouseButton1Click:Connect(function()
		if callback then
			callback(button)
		end
	end)
end

local function addInput(label, key, minimum, maximum)
	local frame = rowFrame(40)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -125, 1, 0),
		Font = Enum.Font.Gotham,
		Text = label,
		TextColor3 = Color3.fromRGB(226, 232, 240),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frame)

	local box = make("TextBox", {
		Size = UDim2.fromOffset(95, 26),
		Position = UDim2.new(1, -105, 0.5, -13),
		BackgroundColor3 = Color3.fromRGB(11, 14, 20),
		Text = tostring(config[key]),
		TextColor3 = Color3.fromRGB(241, 245, 249),
		TextSize = 12,
		Font = Enum.Font.Code,
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
	}, frame)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, box)

	box.FocusLost:Connect(function()
		local number = tonumber(box.Text)
		if not number then
			box.Text = tostring(config[key])
			return
		end
		config[key] = math.clamp(number, minimum, maximum)
		box.Text = tostring(config[key])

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
	end)
end

local function renderPage(name)
	activePage = name
	refreshNavStyles()
	clearContent()

	if name == "Movement" then
		heading("CHARACTER")
		addToggle("WalkSpeed override", "walkSpeed", function(on)
			local hum = humanoid()
			if not hum then
				return false
			end
			if on then
				hum.WalkSpeed = config.WalkSpeed
			end
		end)
		addInput("WalkSpeed value", "WalkSpeed", 16, 100)
		addToggle("Jump override (Power/Height)", "customJumpPower", function(on)
			local hum = humanoid()
			if not hum then
				return false
			end
			state.customJumpPower = on
			applyJumpPower(hum)
		end)
		addInput("Jump value", "JumpPower", 25, 150)
		addToggle("Infinite Jump", "infiniteJump")
		addToggle("Noclip", "noclip", function(on)
			setNoclip(on)
			return true
		end)
		addToggle("Character Fly", "characterFly", function(on)
			return setCharacterFly(on)
		end)
		addInput("Fly speed", "FlySpeed", 10, 150)
		addToggle("Orbit Player", "orbitPlayer", function(on)
			return setOrbitPlayer(on)
		end)
		addInput("Orbit radius", "OrbitRadius", 3, 60)
		addInput("Orbit speed", "OrbitSpeed", 0.5, 25)
		addInput("Orbit height offset", "OrbitHeight", -10, 20)
		addActionButton("Teleport to Nearest Target", "TP", function()
			local myRoot = rootPart()
			local target = findNearestTarget(nil)
			if myRoot and target then
				myRoot.CFrame = target.CFrame + Vector3.new(0, 3, 3)
			end
		end)
		info("Pure client movement: WASD + Space + Left Ctrl for Fly. Works on R6 and R15.")
	elseif name == "Vehicle" then
		heading("VEHICLE CONTROLS")
		addInput("Speed multiplier (1–5)", "VehicleMultiplier", 1, 5)
		addToggle("Vehicle speed", "vehicleSpeed", function(on)
			return setVehicleSpeed(on)
		end)
		addInput("Vehicle fly speed", "VehicleFlySpeed", 20, 180)
		addToggle("Vehicle Fly", "vehicleFly", function(on)
			return setVehicleFly(on)
		end)
		info("Sit in a VehicleSeat first. Pure client physics; no remote calls.")
	elseif name == "Combat" then
		heading("CLIENT TARGETING & TOOLS")
		addToggle("Team Check", "teamCheck", function(on)
			state.teamCheck = on
			updateESP()
		end)
		addToggle("Include TestNPC Targets", "includeTestNPCs")
		addToggle("Camera Aimbot (Hold RMB)", "cameraAimbot")
		addToggle("Show FOV Circle", "showFOVCircle", function(on)
			fovCircleFrame.Visible = on
		end)
		addInput("Aimbot / Silent FOV", "AimbotFOV", 15, 180)
		addInput("Aimbot smoothness (0.05–1)", "AimbotSmoothness", 0.05, 1)
		addToggle("Silent Aim (Mouse/Raycast)", "silentAim", function(on)
			if on and not hasExecutorHooks then
				return false
			end
		end)
		addToggle("Rapid Fire (Hold LMB)", "rapidFire")
		addInput("Rapid fire delay (sec)", "RapidFireDelay", 0.02, 1)
		info("Client-only hooks (Mouse & workspace raycasts) + Tool:Activate(). No remotes fired.")
	elseif name == "Visuals" then
		heading("VISUAL TOOLS")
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
		addInput("Field of View", "FieldOfView", 40, 120)
		info("Player ESP colors enemies crimson and teammates emerald when Team Check is enabled.")
	elseif name == "Settings" then
		heading("MENU & RUNTIME SETTINGS")
		addInput("Menu scale (0.85–1.25)", "MenuScale", 0.85, 1.25)
		addActionButton("Toggle key: " .. config.ToggleKey.Name, "Cycle Key", function(btn)
			config.ToggleKey = (config.ToggleKey == Enum.KeyCode.Return) and Enum.KeyCode.Insert or Enum.KeyCode.Return
			btn.Parent:FindFirstChildOfClass("TextLabel").Text = "Toggle key: " .. config.ToggleKey.Name
		end)
		addActionButton("Accent: " .. config.AccentPreset, "Cycle Accent", function(btn)
			local order = { "Cobalt", "Crimson", "Emerald" }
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
			fovCircleFrame.Visible = false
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
		info("Host: " .. (usingCoreGui and "CoreGui" or "PlayerGui") .. " | Hooks: " .. (hasExecutorHooks and "Active" or "None") .. " | Zero remotes.")
	end
end

local function addNavButton(label)
	local button = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = Color3.fromRGB(24, 30, 42),
		Text = label,
		TextColor3 = Color3.fromRGB(203, 213, 225),
		TextSize = 12,
		Font = Enum.Font.GothamSemibold,
		BorderSizePixel = 0,
	}, sidebar)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, button)
	navButtons[label] = button
	button.MouseButton1Click:Connect(function()
		renderPage(label)
	end)
end

addNavButton("Movement")
addNavButton("Vehicle")
addNavButton("Combat")
addNavButton("Visuals")
addNavButton("Settings")
renderPage("Movement")
applyTheme()

-- Drag window by its title bar.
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

	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input == dragInput or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			main.Position = UDim2.new(
				startPosition.X.Scale,
				startPosition.X.Offset + delta.X,
				startPosition.Y.Scale,
				startPosition.Y.Offset + delta.Y
			)
		end
	end)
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
	if statusLabel and dt and dt > 0 then
		statusLabel.Text = string.format("FPS:%d | %s", math.clamp(math.floor(1 / dt + 0.5), 1, 999), activePage:upper())
	end

	local camera = workspace.CurrentCamera
	if fovCircleFrame and fovCircleFrame.Visible and camera then
		local diameter = getFovRadiusPx(camera) * 2
		fovCircleFrame.Size = UDim2.fromOffset(diameter, diameter)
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

addConnection(player.CharacterAdded:Connect(function(newCharacter)
	table.clear(savedPartCollide)
	destroyFly()
	destroyOrbit()
	destroyVehicleFly()
	restoreAllSeatMaxSpeeds()

	local hum = newCharacter:WaitForChild("Humanoid", 5)
	if hum and hum:IsA("Humanoid") then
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
	state.cameraAimbot = false
	state.silentAim = false
	state.rapidFire = false

	restoreSpectate()
	destroyFly()
	destroyOrbit()
	destroyVehicleFly()
	restoreAllSeatMaxSpeeds()
	restoreNoclipParts()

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
