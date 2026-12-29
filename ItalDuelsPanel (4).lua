-- Ital Duels Panel : client-side feature toggle GUI
-- Left Ctrl = toggle panel | Drag title | Resize bottom-right
-- Click keybind buttons to set custom hotkeys for Fly / Noclip
-- Survives deletion (CoreGui/gethui + protect + auto-rebuild)
-- Fly-to-target uses direct CFrame at 1000 studs/sec, no decel.
-- Loop is linear: wait "4" -> fly A -> wait "2" -> 1.0s -> fire prompt
-- -> 0.1s -> task.spawn(goToPoint, "B") (same as manual button) -> repeat.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local RS = game:GetService("ReplicatedStorage")

local LOOP_DEBUG = true
local function dbg(...)
	if LOOP_DEBUG then print("[ItalDuels]", ...) end
end

-- ===== Nueter Packages.Ragdoll =====
do
	local Packages = RS:FindFirstChild("Packages")
	local RagdollModule = Packages and Packages:FindFirstChild("Ragdoll")
	if RagdollModule and hookfunction and type(require) == "function" then
		local oldRequire = require
		local fakeRagdoll = setmetatable({}, {
			__index = function() return function() end end,
			__call = function() end,
		})
		pcall(function()
			hookfunction(oldRequire, function(mod, ...)
				if mod == RagdollModule then
					return fakeRagdoll
				end
				return oldRequire(mod, ...)
			end)
		end)
		dbg("Neutered Packages.Ragdoll module")
	end
end

if not game:IsLoaded() then
	game.Loaded:Wait()
end
local player = Players.LocalPlayer
if not player then
	player = Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	player = Players.LocalPlayer
end
if not player then
	repeat
		task.wait()
		player = Players.LocalPlayer
	until player
end

local COLORS = {
	bg = Color3.fromRGB(10, 14, 10),
	panelBorder = Color3.fromRGB(0, 255, 70),
	accent = Color3.fromRGB(0, 255, 70),
	accentDim = Color3.fromRGB(0, 90, 30),
	trackOff = Color3.fromRGB(30, 30, 30),
	trackOn = Color3.fromRGB(0, 180, 60),
	knob = Color3.fromRGB(230, 255, 230),
	text = Color3.fromRGB(180, 255, 180),
	tabActive = Color3.fromRGB(0, 255, 70),
	tabInactive = Color3.fromRGB(90, 90, 90),
}

local FONT = Enum.Font.Code
local GUI_NAME = "ItalDuelsPanel"
local MIN_WIDTH = 280
local MIN_HEIGHT = 320

local SETTINGS_FILE = "ItalDuels_settings.json"

local function keyToString(k)
	if typeof(k) == "EnumItem" then return k.Name end
	return tostring(k):gsub("Enum.KeyCode.", "")
end

local function stringToKey(name)
	if not name or name == "" then return nil end
	local ok, key = pcall(function() return Enum.KeyCode[name] end)
	if ok and key then return key end
	return nil
end

local function cframeToTable(cf)
	if not cf then return nil end
	local p, v = cf.Position, cf.LookVector
	return { p.X, p.Y, p.Z, v.X, v.Y, v.Z }
end

local function tableToCFrame(t)
	if type(t) ~= "table" or #t < 6 then return nil end
	local pos = Vector3.new(t[1], t[2], t[3])
	local look = Vector3.new(t[4], t[5], t[6])
	if look.Magnitude < 0.001 then look = Vector3.new(0, 0, -1) end
	return CFrame.lookAt(pos, pos + look.Unit)
end

local function saveSettings()
	local s = getgenv().ItalDuelsState
	if not s then return end
	local data = {
		flySpeed = s.flySpeed,
		flyKey = keyToString(s.flyKey),
		noclipKey = keyToString(s.noclipKey),
		goAKey = keyToString(s.goAKey),
		goBKey = keyToString(s.goBKey),
		goCKey = keyToString(s.goCKey),
		loopStartKey = keyToString(s.loopStartKey),
		loopStopKey = keyToString(s.loopStopKey),
		tpOnLoad = s.tpOnLoad,
		loopActive = s.loopActive,
		activeTab = s.activeTab,
		antiRagdoll = s.antiRagdoll,
		pointA = cframeToTable(s.pointA),
		pointB = cframeToTable(s.pointB),
		pointC = cframeToTable(s.pointC),
		panelPos = s.panelPos,
		panelSizes = s.panelSizes,
	}
	pcall(function()
		if writefile then writefile(SETTINGS_FILE, HttpService:JSONEncode(data)) end
	end)
end

local function loadSettingsInto(s)
	local ok, raw = pcall(function()
		if isfile and isfile(SETTINGS_FILE) and readfile then return readfile(SETTINGS_FILE) end
		return nil
	end)
	if not ok or not raw or raw == "" then return end
	local decOk, data = pcall(function() return HttpService:JSONDecode(raw) end)
	if not decOk or type(data) ~= "table" then return end
	if type(data.flySpeed) == "number" then s.flySpeed = math.clamp(data.flySpeed, 10, 500) end
	local fk = stringToKey(data.flyKey); if fk then s.flyKey = fk end
	local nk = stringToKey(data.noclipKey); if nk then s.noclipKey = nk end
	local ak = stringToKey(data.goAKey); if ak then s.goAKey = ak end
	local bk = stringToKey(data.goBKey); if bk then s.goBKey = bk end
	local ck = stringToKey(data.goCKey); if ck then s.goCKey = ck end
	local lsk = stringToKey(data.loopStartKey); if lsk then s.loopStartKey = lsk end
	local lstk = stringToKey(data.loopStopKey); if lstk then s.loopStopKey = lstk end
	if type(data.tpOnLoad) == "boolean" then s.tpOnLoad = data.tpOnLoad end
	if type(data.loopActive) == "boolean" then s.loopActive = data.loopActive end
	if type(data.activeTab) == "number" then s.activeTab = math.clamp(data.activeTab, 1, 3) end
	if type(data.antiRagdoll) == "boolean" then s.antiRagdoll = data.antiRagdoll end
	if type(data.panelPos) == "table" and #data.panelPos == 4 then s.panelPos = data.panelPos end
	if type(data.panelSizes) == "table" then
		s.panelSizes = s.panelSizes or {}
		for i = 1, 3 do
			local entry = data.panelSizes[i]
			if type(entry) == "table" and #entry == 2 then
				s.panelSizes[i] = { entry[1], entry[2] }
			end
		end
	elseif type(data.panelSize) == "table" and #data.panelSize == 2 then
		s.panelSizes = {
			{ data.panelSize[1], data.panelSize[2] },
			{ data.panelSize[1], data.panelSize[2] },
			{ data.panelSize[1], data.panelSize[2] },
		}
	end
	local pa = tableToCFrame(data.pointA); if pa then s.pointA = pa end
	local pb = tableToCFrame(data.pointB); if pb then s.pointB = pb end
	local pc = tableToCFrame(data.pointC); if pc then s.pointC = pc end
end

local DEFAULT_PANEL_SIZE = { 340, 520 }

local function ensurePanelSizes(s)
	if type(s.panelSizes) ~= "table" then s.panelSizes = {} end
	for i = 1, 3 do
		local entry = s.panelSizes[i]
		if type(entry) ~= "table" or #entry ~= 2 then
			s.panelSizes[i] = { DEFAULT_PANEL_SIZE[1], DEFAULT_PANEL_SIZE[2] }
		else
			s.panelSizes[i] = {
				math.max(MIN_WIDTH, entry[1]),
				math.max(MIN_HEIGHT, entry[2]),
			}
		end
	end
end

local state = getgenv().ItalDuelsState
if not state then
	state = {
		fly = false, noclip = false, flySpeed = 50,
		flyKey = Enum.KeyCode.F, noclipKey = Enum.KeyCode.G,
		goAKey = Enum.KeyCode.Z, goBKey = Enum.KeyCode.X, goCKey = Enum.KeyCode.C,
		loopStartKey = Enum.KeyCode.V, loopStopKey = Enum.KeyCode.N,
		loopActive = false, tpOnLoad = false, activeTab = 1, antiRagdoll = true,
		flyToTarget = nil, flyToArrived = false, flyToGen = 0, loopGen = 0,
	}
	loadSettingsInto(state)
	getgenv().ItalDuelsState = state
else
	if state.flyKey == nil then state.flyKey = Enum.KeyCode.F end
	if state.noclipKey == nil then state.noclipKey = Enum.KeyCode.G end
	if state.goAKey == nil then state.goAKey = Enum.KeyCode.Z end
	if state.goBKey == nil then state.goBKey = Enum.KeyCode.X end
	if state.goCKey == nil then state.goCKey = Enum.KeyCode.C end
	if state.loopStartKey == nil then state.loopStartKey = Enum.KeyCode.V end
	if state.loopStopKey == nil then state.loopStopKey = Enum.KeyCode.N end
	if state.flySpeed == nil then state.flySpeed = 50 end
	if state.tpOnLoad == nil then state.tpOnLoad = false end
	if state.loopActive == nil then state.loopActive = false end
	if state.activeTab == nil then state.activeTab = 1 end
	if state.antiRagdoll == nil then state.antiRagdoll = true end
	state.flyToTarget = nil
	state.flyToArrived = false
	state.flyToGen = 0
	if state.loopGen == nil then state.loopGen = 0 end
	loadSettingsInto(state)
end

ensurePanelSizes(state)

local openSize = UDim2.fromOffset(340, 520)
local panelOpen = true

local uiHooks = getgenv().ItalDuelsHooks
if not uiHooks then
	uiHooks = { setFly = nil, setNoclip = nil, setLoop = nil, refreshPoints = nil, listeningForBind = false }
	getgenv().ItalDuelsHooks = uiHooks
end
uiHooks.listeningForBind = false

local function getGuiParent()
	local ok, result = pcall(function() if gethui then return gethui() end end)
	if ok and result then return result end
	ok, result = pcall(function() return game:GetService("CoreGui") end)
	if ok and result then return result end
	return player:WaitForChild("PlayerGui")
end

local function protect(gui)
	pcall(function()
		if syn and syn.protect_gui then syn.protect_gui(gui)
		elseif protect_gui then protect_gui(gui) end
	end)
end

local function keyName(keycode)
	if not keycode then return "?" end
	local n = tostring(keycode)
	n = n:gsub("Enum.KeyCode.", "")
	return n
end

-- ===== Anti-Ragdoll =====
local RAGDOLL_SCRIPT_NAME = "RagdollClient"

local function isRagdollScript(obj)
	if not obj:IsA("BaseScript") then return false end
	if obj.Name == RAGDOLL_SCRIPT_NAME then return true end
	return obj.Name:lower():find("ragdoll") ~= nil
end

local function killRagdoll(character)
	if not character then return end
	for _, obj in ipairs(character:GetDescendants()) do
		if isRagdollScript(obj) then
			pcall(function() obj.Disabled = true end)
			pcall(function() obj:Destroy() end)
		end
	end
	for _, obj in ipairs(character:GetDescendants()) do
		if obj:IsA("BallSocketConstraint")
			or obj:IsA("RagdollConstraint")
			or obj:IsA("HingeConstraint") then
			pcall(function() obj:Destroy() end)
		end
	end
	for _, obj in ipairs(character:GetDescendants()) do
		if obj:IsA("Motor6D") and not obj.Enabled then
			pcall(function() obj.Enabled = true end)
		end
	end
	local s = getgenv().ItalDuelsState
	if s and s.fly then return end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		pcall(function()
			local st = humanoid:GetState()
			if st == Enum.HumanoidStateType.FallingDown
				or st == Enum.HumanoidStateType.Ragdoll
				or st == Enum.HumanoidStateType.PlatformStanding then
				humanoid.PlatformStand = false
				humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
			end
		end)
	end
end

local antiRagdollConns = {}

local function clearAntiRagdollConns()
	for _, c in ipairs(antiRagdollConns) do pcall(function() c:Disconnect() end) end
	table.clear(antiRagdollConns)
end

local function installAntiRagdoll(character)
	clearAntiRagdollConns()
	if not character then return end
	killRagdoll(character)
	table.insert(antiRagdollConns, character.ChildAdded:Connect(function(child)
		local s = getgenv().ItalDuelsState
		if not s or not s.antiRagdoll then return end
		if isRagdollScript(child) then
			pcall(function() child.Disabled = true end)
			pcall(function() child:Destroy() end)
			task.defer(killRagdoll, character)
		elseif child:IsA("BallSocketConstraint")
			or child:IsA("RagdollConstraint")
			or child:IsA("HingeConstraint") then
			pcall(function() child:Destroy() end)
		end
	end))
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		table.insert(antiRagdollConns, humanoid.StateChanged:Connect(function(_, newState)
			local s = getgenv().ItalDuelsState
			if not s or not s.antiRagdoll then return end
			if newState == Enum.HumanoidStateType.FallingDown
				or newState == Enum.HumanoidStateType.Ragdoll then
				killRagdoll(character)
			end
		end))
	end
end

-- ===== Fly / Noclip runtime =====
local flyVelocity = nil
local flyGyro = nil
local currentFlyVel = Vector3.zero

local FLY_TO_SPEED = 1000
local FLY_TO_ARRIVE_DIST = 3
local FLY_TO_TIMEOUT = 8

local function teardownFly()
	if flyVelocity then flyVelocity:Destroy(); flyVelocity = nil end
	if flyGyro then flyGyro:Destroy(); flyGyro = nil end
	currentFlyVel = Vector3.zero
end

local function setupFly(root)
	teardownFly()
	local velocity = Instance.new("BodyVelocity")
	velocity.MaxForce = Vector3.new(1, 1, 1) * math.huge
	velocity.Velocity = Vector3.zero
	velocity.P = 1250
	velocity.Parent = root
	flyVelocity = velocity
	local gyro = Instance.new("BodyGyro")
	gyro.MaxTorque = Vector3.new(1, 1, 1) * math.huge
	gyro.P = 30000
	gyro.D = 500
	gyro.Parent = root
	flyGyro = gyro
end

local function setCollision(character, enabled)
	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") then part.CanCollide = enabled end
	end
end

local function unanchorCharacter(character)
	if not character then return end
	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") and part.Anchored then
			part.Anchored = false
		end
	end
end

local function setFlyState(v)
	state.fly = v
	if v then
		state.noclip = true
		if uiHooks.setNoclip then uiHooks.setNoclip(true) end
	end
	if uiHooks.setFly then uiHooks.setFly(v) end
end

local function setNoclipState(v)
	state.noclip = v
	if uiHooks.setNoclip then uiHooks.setNoclip(v) end
end

local function setLoopState(v)
	state.loopActive = v
	state.loopGen = (state.loopGen or 0) + 1
	if uiHooks.setLoop then uiHooks.setLoop(v) end
	if not v then
		state.flyToTarget = nil
		state.flyToGen = (state.flyToGen or 0) + 1
		setFlyState(false)
		setNoclipState(false)
	end
	saveSettings()
	return state.loopGen
end

local function getRoot()
	local character = player.Character
	if not character then return nil end
	return character:FindFirstChild("HumanoidRootPart")
end

local function setPoint(which)
	local root = getRoot()
	if not root then warn("Ital Duels: no character to set point"); return end
	which = tostring(which or "A"):upper()
	if which == "B" then state.pointB = root.CFrame; print("Ital Duels: Point B set")
	elseif which == "C" then state.pointC = root.CFrame; print("Ital Duels: Point C set")
	else state.pointA = root.CFrame; print("Ital Duels: Point A set") end
	saveSettings()
	if uiHooks.refreshPoints then uiHooks.refreshPoints() end
end

local function goToPoint(which, force)
	which = tostring(which or "A"):upper()
	local s = getgenv().ItalDuelsState or state
	local cf = (which == "B") and s.pointB or (which == "C") and s.pointC or s.pointA
	if not cf then warn("Ital Duels: Point " .. which .. " not set yet"); return false end

	local root = getRoot()
	if not force and root and (root.Position - cf.Position).Magnitude <= FLY_TO_ARRIVE_DIST then
		return true
	end

	s.flyToGen = (s.flyToGen or 0) + 1
	local myGen = s.flyToGen
	local targetPos = cf.Position

	unanchorCharacter(player.Character)
	setFlyState(true)
	s.flyToTarget = targetPos
	s.flyToArrived = false

	dbg("goToPoint", which, "start from", root and root.Position, "to", targetPos)

	local start = tick()
	local lastPos = root and root.Position or nil
	local lastMove = tick()

	while s.flyToTarget and s.flyToGen == myGen and (tick() - start) < FLY_TO_TIMEOUT do
		task.wait(0.05)
		if not s.fly then dbg("goToPoint", which, "fly disabled externally"); break end
		local r = getRoot()
		if r then
			if lastPos and (r.Position - lastPos).Magnitude > 1 then
				lastMove = tick()
				lastPos = r.Position
			end
			if (tick() - lastMove) > 1.0 then
				dbg("goToPoint", which, "STUCK at", r.Position)
				break
			end
		end
	end

	if s.flyToGen ~= myGen then
		dbg("goToPoint", which, "superseded by gen", s.flyToGen)
		return false
	end

	local arrived = s.flyToArrived
	s.flyToTarget = nil
	s.flyToArrived = false
	dbg("goToPoint", which, "done arrived:", arrived)

	setFlyState(false)
	setNoclipState(false)
	return arrived == true
end

-- ===== Prompt helpers =====
local function getPromptPosition(prompt)
	local parent = prompt.Parent
	if not parent then return nil end
	local ok, pos = pcall(function()
		if parent:IsA("BasePart") then return parent.Position
		elseif parent:IsA("Attachment") then return parent.WorldPosition end
		return nil
	end)
	return ok and pos or nil
end

local function findNearestPrompt(anchorPos)
	local root = getRoot()
	local refPos = anchorPos or (root and root.Position)
	if not refPos then return nil end
	local closest, closestDist = nil, math.huge
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("ProximityPrompt") then
			local pos = getPromptPosition(obj)
			if pos then
				local d = (pos - refPos).Magnitude
				if d < closestDist then closestDist = d; closest = obj end
			end
		end
	end
	return closest, closestDist
end

local function firePrompt(prompt)
	if not prompt then return end
	local hold = prompt.HoldDuration or 0
	pcall(function() prompt:InputHoldBegin() end)
	task.wait(hold)
	pcall(function() prompt:InputHoldEnd() end)
end

local STEAL_CONFIRM_MAX_RUNS = 3
local STEAL_CONFIRM_POLL = 0.1

local function fireUntilProcessed(prompt, isCurrent)
	if not prompt then return end
	local runs = 0
	while isCurrent() and prompt.Parent and prompt.Enabled and runs < STEAL_CONFIRM_MAX_RUNS do
		firePrompt(prompt)
		runs = runs + 1
		task.wait(STEAL_CONFIRM_POLL)
	end
	dbg("fireUntilProcessed: runs=", runs, "prompt.Parent=", prompt.Parent ~= nil, "prompt.Enabled=", prompt.Enabled)
end

local cachedCountdownLabel = nil

local function getCountdownLabel()
	if cachedCountdownLabel and cachedCountdownLabel.Parent then
		return cachedCountdownLabel
	end
	cachedCountdownLabel = nil
	local ok, label = pcall(function()
		local gui = player.PlayerGui:FindFirstChild("DuelsMachineAnimation")
		if not gui then return nil end
		local nested = gui:FindFirstChild("DuelsMachineAnimation")
		if nested then gui = nested end
		return gui:FindFirstChild("Label1")
	end)
	if ok and label then
		cachedCountdownLabel = label
		return label
	end
	return nil
end

local function readCountdownNum()
	local label = getCountdownLabel()
	if not label then return nil end
	local text = label.Text or ""
	return tonumber(text:match("%d+"))
end

-- ===== Linear loop =====
-- Phase 7 now literally calls task.spawn(goToPoint, "B") -- the exact same
-- call the manual GO TO BASE POINT button makes. If manual works, auto works.
local function proximityLoop(myGen)
	local s = getgenv().ItalDuelsState
	local function isCurrent()
		return s and s.loopActive and s.loopGen == myGen
	end

	dbg("loop started gen", myGen)

	while isCurrent() do
		while isCurrent() and readCountdownNum() ~= 4 do
			task.wait(0.05)
		end
		if not isCurrent() then break end
		dbg("round start: 4 detected")

		goToPoint("A", true)
		if not isCurrent() then break end

		while isCurrent() do
			local n = readCountdownNum()
			if n and n <= 2 then break end
			task.wait(0.05)
		end
		if not isCurrent() then break end
		dbg("countdown at 2")

		task.wait(1.0)
		if not isCurrent() then break end

		local anchorPos = s.pointA and s.pointA.Position
		local prompt, dist = findNearestPrompt(anchorPos)
		dbg("steal prompt:", prompt and prompt:GetFullName(), "dist:", dist)
		if prompt then
			fireUntilProcessed(prompt, isCurrent)
		end
		if not isCurrent() then break end

		-- 0.1s buffer then fly B -- same call as the manual button.
		task.wait(0.1)
		if not isCurrent() then break end
		dbg("firing goToPoint B (same as manual button)")
		task.spawn(goToPoint, "B")
		-- Let goToPoint set state.fly before we check
		task.wait(0.05)
		local waitStart = tick()
		while isCurrent() and s.fly and (tick() - waitStart) < 3.0 do
			task.wait(0.05)
		end
		if not isCurrent() then break end
		local r = getRoot()
		dbg("B fly ended, pos:", r and r.Position)
	end

	dbg("loop ended gen", myGen)
end

-- Disconnect old runtime connections
do
	local prev = getgenv()._ItalDuelsRuntimeConns
	if prev then
		for _, c in ipairs(prev) do pcall(function() c:Disconnect() end) end
	end
	getgenv()._ItalDuelsRuntimeConns = {}
end

local function runtimeTrack(conn)
	table.insert(getgenv()._ItalDuelsRuntimeConns, conn)
	return conn
end

do
	runtimeTrack(RunService.RenderStepped:Connect(function(dt)
		local state = getgenv().ItalDuelsState
		if not state then return end
		local character = player.Character
		if not character then return end
		local root = character:FindFirstChild("HumanoidRootPart")
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid then return end

		if state.fly then
			if root.Anchored then
				unanchorCharacter(character)
			end
			if not flyVelocity or flyVelocity.Parent ~= root then setupFly(root) end
			local camera = workspace.CurrentCamera
			local target = Vector3.zero
			local gyroCF = nil

			if state.flyToTarget then
				local toTarget = state.flyToTarget - root.Position
				local dist = toTarget.Magnitude
				local step = FLY_TO_SPEED * dt
				if dist <= FLY_TO_ARRIVE_DIST or dist <= step then
					if dist > 0.01 then
						root.CFrame = CFrame.new(state.flyToTarget) * root.CFrame.Rotation
					end
					state.flyToTarget = nil
					state.flyToArrived = true
					currentFlyVel = Vector3.zero
					if flyVelocity then flyVelocity.Velocity = Vector3.zero end
					target = Vector3.zero
				else
					local moveDelta = toTarget.Unit * step
					local newPos = root.Position + moveDelta
					root.CFrame = CFrame.new(newPos) * root.CFrame.Rotation
					gyroCF = CFrame.lookAt(newPos, state.flyToTarget)
					currentFlyVel = Vector3.zero
				end
			elseif state.flyToArrived then
				target = Vector3.zero
				currentFlyVel = Vector3.zero
			else
				local move = Vector3.zero
				if UserInputService:IsKeyDown(Enum.KeyCode.W) then move = move + camera.CFrame.LookVector end
				if UserInputService:IsKeyDown(Enum.KeyCode.S) then move = move - camera.CFrame.LookVector end
				if UserInputService:IsKeyDown(Enum.KeyCode.A) then move = move - camera.CFrame.RightVector end
				if UserInputService:IsKeyDown(Enum.KeyCode.D) then move = move + camera.CFrame.RightVector end
				if UserInputService:IsKeyDown(Enum.KeyCode.Space) then move = move + Vector3.new(0, 1, 0) end
				if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then move = move - Vector3.new(0, 1, 0) end
				if move.Magnitude > 0 then target = move.Unit * state.flySpeed end
				local accel = (target - currentFlyVel).Magnitude > state.flySpeed * 0.5 and 12 or 8
				currentFlyVel = currentFlyVel:Lerp(target, math.clamp(accel * dt, 0, 1))
				if state.flySpeed > 120 and move.Magnitude > 0 then
					root.CFrame = root.CFrame + (move.Unit * state.flySpeed * dt * 0.35)
				end
			end

			if flyVelocity and flyGyro then
				flyVelocity.Velocity = currentFlyVel
				flyGyro.CFrame = gyroCF or camera.CFrame
			end

			humanoid.PlatformStand = true
		elseif flyVelocity then
			teardownFly()
			humanoid.PlatformStand = false
			state.flyToTarget = nil
			state.flyToArrived = false
		end

		setCollision(character, not state.noclip)
	end))

	runtimeTrack(player.CharacterAdded:Connect(function(newChar)
		teardownFly()
		cachedCountdownLabel = nil
		installAntiRagdoll(newChar)
		local s = getgenv().ItalDuelsState
		if s and s.tpOnLoad and s.pointC then
			task.wait(0.1)
			task.spawn(goToPoint, "C")
		end
	end))

	if player.Character then
		installAntiRagdoll(player.Character)
	end

	task.spawn(function()
		while true do
			task.wait(0.15)
			local s = getgenv().ItalDuelsState
			if not s or not s.antiRagdoll then continue end
			local char = player.Character
			if not char then continue end
			local hum = char:FindFirstChildOfClass("Humanoid")
			if not hum then continue end
			local st = hum:GetState()
			if st == Enum.HumanoidStateType.FallingDown
				or st == Enum.HumanoidStateType.Ragdoll then
				killRagdoll(char)
			end
		end
	end)

	task.spawn(function()
		local s = getgenv().ItalDuelsState
		if s and s.tpOnLoad and s.pointC then
			task.spawn(goToPoint, "C")
		end
	end)

	task.spawn(function()
		task.wait(0.6)
		local s = getgenv().ItalDuelsState
		if s and s.loopActive then
			dbg("auto-restarting loop")
			local g = setLoopState(true)
			task.spawn(proximityLoop, g)
		end
	end)

	runtimeTrack(UserInputService.InputBegan:Connect(function(io, _processed)
		if io.UserInputType ~= Enum.UserInputType.Keyboard then return end
		local hooks = getgenv().ItalDuelsHooks
		if hooks and hooks.listeningForBind then return end
		if UserInputService:GetFocusedTextBox() then return end
		local s = getgenv().ItalDuelsState
		if not s then return end

		if io.KeyCode == s.flyKey then setFlyState(not s.fly)
		elseif io.KeyCode == s.noclipKey then setNoclipState(not s.noclip)
		elseif io.KeyCode == s.goAKey then task.spawn(goToPoint, "A")
		elseif io.KeyCode == s.goBKey then task.spawn(goToPoint, "B")
		elseif io.KeyCode == s.goCKey then task.spawn(goToPoint, "C")
		elseif io.KeyCode == s.loopStartKey then
			if not s.loopActive then
				local g = setLoopState(true)
				task.spawn(proximityLoop, g)
			end
		elseif io.KeyCode == s.loopStopKey then
			setLoopState(false)
		end
	end))
end

-- ===== Build / rebuild panel =====
local building = false
local guiConns = {}
local currentScreenGui = nil

local function disconnectGuiConns()
	for _, c in ipairs(guiConns) do pcall(function() c:Disconnect() end) end
	table.clear(guiConns)
end

local function track(conn)
	table.insert(guiConns, conn)
	return conn
end

local function buildPanel()
	if building then return end
	building = true

	local parent = getGuiParent()
	if currentScreenGui then
		pcall(function() currentScreenGui:Destroy() end)
		currentScreenGui = nil
	end
	local stray = parent:FindFirstChild(GUI_NAME)
	if stray then pcall(function() stray:Destroy() end) end

	disconnectGuiConns()
	uiHooks.setFly = nil
	uiHooks.setNoclip = nil
	uiHooks.setLoop = nil
	uiHooks.refreshPoints = nil

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = GUI_NAME
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.DisplayOrder = 999999
	screenGui.IgnoreGuiInset = true
	screenGui.Parent = parent
	protect(screenGui)
	currentScreenGui = screenGui

	local main = Instance.new("Frame")
	main.Name = "Main"
	if state.panelPos and #state.panelPos == 4 then
		main.Position = UDim2.new(state.panelPos[1], state.panelPos[2], state.panelPos[3], state.panelPos[4])
	else
		main.Position = UDim2.fromScale(0.5, 0.5)
	end
	main.AnchorPoint = Vector2.new(0.5, 0.5)
	do
		local activeSize = state.panelSizes[state.activeTab]
		main.Size = UDim2.fromOffset(activeSize[1], activeSize[2])
		openSize = main.Size
	end
	main.BackgroundColor3 = COLORS.bg
	main.BorderSizePixel = 0
	main.ClipsDescendants = true
	main.Visible = panelOpen
	main.Parent = screenGui

	Instance.new("UICorner", main).CornerRadius = UDim.new(0, 8)
	local mainStroke = Instance.new("UIStroke")
	mainStroke.Color = COLORS.panelBorder
	mainStroke.Thickness = 1.5
	mainStroke.Transparency = 0.1
	mainStroke.Parent = main

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -60, 0, 26)
	title.Position = UDim2.fromOffset(10, 8)
	title.BackgroundTransparency = 1
	title.Text = "ITAL DUELS"
	title.TextColor3 = COLORS.accent
	title.Font = FONT
	title.TextSize = 18
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = 3
	title.Parent = main

	local dragHandle = Instance.new("TextButton")
	dragHandle.Size = UDim2.new(1, -20, 0, 40)
	dragHandle.Position = UDim2.fromOffset(10, 6)
	dragHandle.BackgroundTransparency = 1
	dragHandle.Text = ""
	dragHandle.Active = true
	dragHandle.ZIndex = 3
	dragHandle.Parent = main

	local tabBar = Instance.new("Frame")
	tabBar.Size = UDim2.new(1, -20, 0, 30)
	tabBar.Position = UDim2.fromOffset(10, 50)
	tabBar.BackgroundTransparency = 1
	tabBar.Parent = main

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tabLayout.Parent = tabBar

	local tabIndicator = Instance.new("Frame")
	tabIndicator.Size = UDim2.new(1, -20, 0, 2)
	tabIndicator.Position = UDim2.fromOffset(10, 84)
	tabIndicator.BackgroundColor3 = COLORS.accent
	tabIndicator.BorderSizePixel = 0
	tabIndicator.ZIndex = 4
	tabIndicator.Parent = main

	local tabButtons = {}
	local tabNames = {"FLY", "TELEPORT", "LOOP"}
	local switchTab

	local function updateTabVisuals()
		for i, btn in ipairs(tabButtons) do
			if i == state.activeTab then
				btn.TextColor3 = COLORS.tabActive
				btn.BackgroundColor3 = Color3.fromRGB(20, 35, 20)
				TweenService:Create(btn, TweenInfo.new(0.15), { TextSize = 14 }):Play()
			else
				btn.TextColor3 = COLORS.tabInactive
				btn.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
				TweenService:Create(btn, TweenInfo.new(0.15), { TextSize = 12 }):Play()
			end
		end
	end

	for i, name in ipairs(tabNames) do
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(0, 78, 0, 26)
		btn.BackgroundColor3 = i == state.activeTab and Color3.fromRGB(20, 35, 20) or Color3.fromRGB(0, 0, 0)
		btn.Text = name
		btn.TextColor3 = i == state.activeTab and COLORS.tabActive or COLORS.tabInactive
		btn.Font = FONT
		btn.TextSize = i == state.activeTab and 14 or 12
		btn.AutoButtonColor = false
		btn.Active = true
		btn.ZIndex = 4
		btn.Parent = tabBar

		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

		btn.MouseButton1Down:Connect(function()
			TweenService:Create(btn, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.new(0, 74, 0, 24) }):Play()
		end)
		btn.MouseButton1Up:Connect(function()
			TweenService:Create(btn, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(0, 78, 0, 26) }):Play()
		end)
		btn.MouseButton1Click:Connect(function()
			if state.activeTab ~= i then
				state.activeTab = i
				saveSettings()
				updateTabVisuals()
				switchTab(i)
			end
		end)
		table.insert(tabButtons, btn)
	end

	local content = Instance.new("Frame")
	content.Size = UDim2.new(1, -20, 1, -94)
	content.Position = UDim2.fromOffset(10, 90)
	content.BackgroundTransparency = 1
	content.ClipsDescendants = true
	content.ZIndex = 2
	content.Visible = panelOpen
	content.Parent = main

	local pages = Instance.new("Frame")
	pages.Size = UDim2.new(3, 0, 1, 0)
	pages.Position = UDim2.new(0, 0, 0, 0)
	pages.BackgroundTransparency = 1
	pages.Parent = content

	switchTab = function(index)
		local goalX = -(index - 1)
		TweenService:Create(pages, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(goalX, 0, 0, 0)
		}):Play()
		local sizeEntry = state.panelSizes[index]
		local targetSize = UDim2.fromOffset(sizeEntry[1], sizeEntry[2])
		openSize = targetSize
		if panelOpen then
			TweenService:Create(main, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = targetSize
			}):Play()
		end
	end

	local function createPage(xScale)
		local page = Instance.new("Frame")
		page.Size = UDim2.new(xScale, 0, 1, 0)
		page.Position = UDim2.new(0, 0, 0, 0)
		page.BackgroundTransparency = 1
		page.Parent = pages
		local layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, 8)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = page
		return page
	end

	local pageFly = createPage(1/3); pageFly.Position = UDim2.new(0, 0, 0, 0)
	local pageTeleport = createPage(1/3); pageTeleport.Position = UDim2.new(1/3, 0, 0, 0)
	local pageLoop = createPage(1/3); pageLoop.Position = UDim2.new(2/3, 0, 0, 0)

	local rowCounter = 0
	local function addRow(parent, height)
		rowCounter = rowCounter + 1
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -16, 0, height)
		row.BackgroundTransparency = 1
		row.LayoutOrder = rowCounter
		row.Parent = parent
		return row
	end

	local function createToggle(parent, labelText, initial, onChanged)
		local row = addRow(parent, 28)
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(0.6, 0, 1, 0)
		label.BackgroundTransparency = 1
		label.Text = labelText
		label.TextColor3 = COLORS.text
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Font = FONT
		label.TextSize = 14
		label.Parent = row

		local track = Instance.new("Frame")
		track.Size = UDim2.fromOffset(46, 24)
		track.Position = UDim2.new(1, -46, 0.5, 0)
		track.AnchorPoint = Vector2.new(0, 0.5)
		track.BackgroundColor3 = COLORS.trackOff
		track.Parent = row
		Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)
		local trackStroke = Instance.new("UIStroke")
		trackStroke.Color = COLORS.accentDim
		trackStroke.Thickness = 1
		trackStroke.Parent = track

		local knob = Instance.new("Frame")
		knob.Size = UDim2.fromOffset(18, 18)
		knob.Position = UDim2.fromOffset(3, 3)
		knob.BackgroundColor3 = COLORS.knob
		knob.Parent = track
		Instance.new("UICorner", knob).CornerRadius = UDim.new(0, 5)

		local button = Instance.new("TextButton")
		button.Size = UDim2.fromScale(1, 1)
		button.BackgroundTransparency = 1
		button.Text = ""
		button.Active = true
		button.Parent = track

		local on = initial
		local function render(animated)
			local knobGoal = on and UDim2.fromOffset(25, 3) or UDim2.fromOffset(3, 3)
			local trackGoal = on and COLORS.trackOn or COLORS.trackOff
			if animated then
				TweenService:Create(knob, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = knobGoal }):Play()
				TweenService:Create(track, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundColor3 = trackGoal }):Play()
			else
				knob.Position = knobGoal
				track.BackgroundColor3 = trackGoal
			end
		end

		button.MouseButton1Click:Connect(function()
			on = not on
			render(true)
			onChanged(on)
		end)
		render(false)
		return { set = function(value) on = value; render(true) end }
	end

	local function createKeybind(parent, labelText, getKey, setKey)
		local row = addRow(parent, 28)
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(0.55, 0, 1, 0)
		label.BackgroundTransparency = 1
		label.Text = labelText
		label.TextColor3 = COLORS.text
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Font = FONT
		label.TextSize = 13
		label.Parent = row

		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromOffset(86, 22)
		btn.Position = UDim2.new(1, -86, 0.5, 0)
		btn.AnchorPoint = Vector2.new(0, 0.5)
		btn.BackgroundColor3 = COLORS.trackOff
		btn.TextColor3 = COLORS.accent
		btn.Font = FONT
		btn.TextSize = 12
		btn.Text = keyName(getKey())
		btn.AutoButtonColor = false
		btn.Active = true
		btn.Parent = row
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)
		local stroke = Instance.new("UIStroke")
		stroke.Color = COLORS.accentDim
		stroke.Thickness = 1
		stroke.Parent = btn

		btn.MouseButton1Down:Connect(function()
			TweenService:Create(btn, TweenInfo.new(0.06), { BackgroundColor3 = COLORS.trackOn }):Play()
		end)
		btn.MouseButton1Up:Connect(function()
			TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundColor3 = COLORS.trackOff }):Play()
		end)

		local listening = false
		local listenConn = nil
		btn.MouseButton1Click:Connect(function()
			if listening then return end
			listening = true
			uiHooks.listeningForBind = true
			btn.Text = "..."
			btn.TextColor3 = Color3.fromRGB(255, 220, 80)
			if listenConn then listenConn:Disconnect() end
			task.defer(function()
				listenConn = UserInputService.InputBegan:Connect(function(io, _processed)
					if io.UserInputType ~= Enum.UserInputType.Keyboard then return end
					if io.KeyCode == Enum.KeyCode.Escape then
						btn.Text = keyName(getKey())
						btn.TextColor3 = COLORS.accent
						listening = false
						uiHooks.listeningForBind = false
						if listenConn then listenConn:Disconnect(); listenConn = nil end
						return
					end
					if io.KeyCode == Enum.KeyCode.LeftControl then return end
					setKey(io.KeyCode)
					saveSettings()
					btn.Text = keyName(io.KeyCode)
					btn.TextColor3 = COLORS.accent
					listening = false
					uiHooks.listeningForBind = false
					if listenConn then listenConn:Disconnect(); listenConn = nil end
				end)
			end)
		end)
	end

	local function createSlider(parent, labelText, min, max, initial, onChanged)
		local row = addRow(parent, 44)
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, -55, 0, 18)
		label.BackgroundTransparency = 1
		label.Text = labelText
		label.TextColor3 = COLORS.text
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Font = FONT
		label.TextSize = 13
		label.Parent = row

		local input = Instance.new("TextBox")
		input.Size = UDim2.fromOffset(50, 18)
		input.Position = UDim2.new(1, -50, 0, 0)
		input.BackgroundColor3 = COLORS.trackOff
		input.TextColor3 = COLORS.accent
		input.Font = FONT
		input.TextSize = 13
		input.Text = tostring(initial)
		input.ClearTextOnFocus = false
		input.Active = true
		input.Parent = row
		Instance.new("UICorner", input).CornerRadius = UDim.new(0, 4)

		local track = Instance.new("Frame")
		track.Size = UDim2.new(1, 0, 0, 6)
		track.Position = UDim2.fromOffset(0, 28)
		track.BackgroundColor3 = COLORS.trackOff
		track.Parent = row
		Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

		local fill = Instance.new("Frame")
		fill.BackgroundColor3 = COLORS.accent
		fill.Size = UDim2.fromScale(0, 1)
		fill.Parent = track
		Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

		local knob = Instance.new("Frame")
		knob.Size = UDim2.fromOffset(14, 14)
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
		knob.Position = UDim2.new(0, 0, 0.5, 0)
		knob.BackgroundColor3 = COLORS.knob
		knob.Parent = track
		Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

		local dragging = false
		local value = math.clamp(initial, min, max)
		local function setVisual(v, animated)
			local alpha = (v - min) / (max - min)
			local fillGoal = UDim2.fromScale(alpha, 1)
			local knobGoal = UDim2.new(alpha, 0, 0.5, 0)
			if animated then
				TweenService:Create(fill, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { Size = fillGoal }):Play()
				TweenService:Create(knob, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { Position = knobGoal }):Play()
			else
				fill.Size = fillGoal
				knob.Position = knobGoal
			end
		end
		local function setValue(v, animated, fromText)
			value = math.clamp(math.floor(v + 0.5), min, max)
			setVisual(value, animated)
			if not fromText then input.Text = tostring(value) end
			onChanged(value)
		end
		setVisual(value, false)
		local function updateFromX(x)
			local relative = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
			setValue(min + relative * (max - min), true, false)
		end
		knob.InputBegan:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then dragging = true end
		end)
		track.InputBegan:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				updateFromX(io.Position.X)
			end
		end)
		UserInputService.InputChanged:Connect(function(io)
			if dragging and (io.UserInputType == Enum.UserInputType.MouseMovement or io.UserInputType == Enum.UserInputType.Touch) then updateFromX(io.Position.X) end
		end)
		UserInputService.InputEnded:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then dragging = false end
		end)
		input.FocusLost:Connect(function()
			local n = tonumber(input.Text)
			if n then setValue(n, true, true) else input.Text = tostring(value) end
		end)
	end

	local function createButton(parent, labelText, onClick)
		local row = addRow(parent, 32)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromScale(1, 1)
		btn.BackgroundColor3 = COLORS.trackOff
		btn.TextColor3 = COLORS.accent
		btn.Font = FONT
		btn.TextSize = 14
		btn.Text = labelText
		btn.AutoButtonColor = false
		btn.Active = true
		btn.Parent = row
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
		local stroke = Instance.new("UIStroke")
		stroke.Color = COLORS.accent
		stroke.Thickness = 1
		stroke.Parent = btn
		btn.MouseButton1Down:Connect(function()
			TweenService:Create(btn, TweenInfo.new(0.06), { BackgroundColor3 = COLORS.trackOn }):Play()
		end)
		btn.MouseButton1Up:Connect(function()
			TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundColor3 = COLORS.trackOff }):Play()
		end)
		btn.MouseButton1Click:Connect(onClick)
	end

	-- ===== FLY TAB =====
	local flyToggle = createToggle(pageFly, "FLY", state.fly, function(v) setFlyState(v) end)
	uiHooks.setFly = flyToggle.set
	local noclipToggle = createToggle(pageFly, "NOCLIP", state.noclip, function(v) setNoclipState(v) end)
	uiHooks.setNoclip = noclipToggle.set
	createToggle(pageFly, "ANTI RAGDOLL", state.antiRagdoll, function(v)
		state.antiRagdoll = v
		saveSettings()
		if v and player.Character then killRagdoll(player.Character) end
	end)
	createKeybind(pageFly, "FLY KEY", function() return state.flyKey end, function(k) state.flyKey = k end)
	createKeybind(pageFly, "NOCLIP KEY", function() return state.noclipKey end, function(k) state.noclipKey = k end)
	createSlider(pageFly, "FLY SPEED", 10, 500, state.flySpeed, function(v) state.flySpeed = v; saveSettings() end)

	-- ===== TELEPORT TAB =====
	createButton(pageTeleport, "SERVER HOP", function()
		local placeId = game.PlaceId
		local success, result = pcall(function()
			local url = "https://games.roblox.com/v1/games/" .. placeId .. "/servers/Public?sortOrder=Asc&limit=100"
			local response = game:HttpGet(url)
			local data = HttpService:JSONDecode(response)
			if not (data and data.data and #data.data > 0) then warn("Server hop: could not fetch servers"); return end
			local servers = {}
			for _, server in ipairs(data.data) do
				if server.id ~= game.JobId then table.insert(servers, server) end
			end
			if #servers == 0 then warn("Server hop: no other servers found"); return end
			local target = servers[math.random(1, #servers)]
			print("Server hop: joining", target.id, "| players:", target.playing)
			TeleportService:TeleportToPlaceInstance(placeId, target.id, player)
		end)
		if not success then warn("Server hop failed:", result) end
	end)

	local pointStatus = Instance.new("TextLabel")
	pointStatus.Size = UDim2.new(1, -16, 0, 16)
	pointStatus.BackgroundTransparency = 1
	pointStatus.TextColor3 = COLORS.text
	pointStatus.Font = FONT
	pointStatus.TextSize = 11
	pointStatus.TextXAlignment = Enum.TextXAlignment.Left
	pointStatus.LayoutOrder = rowCounter + 1
	pointStatus.Parent = pageTeleport

	local function refreshPoints()
		local a = state.pointA and "SET" or "—"
		local b = state.pointB and "SET" or "—"
		local c = state.pointC and "SET" or "—"
		pointStatus.Text = "STEAL:" .. a .. "  BASE:" .. b .. "  C:" .. c
	end
	refreshPoints()
	uiHooks.refreshPoints = refreshPoints

	createButton(pageTeleport, "SET STEAL POINT (here)", function() setPoint("A") end)
	createButton(pageTeleport, "SET BASE POINT (here)", function() setPoint("B") end)
	createButton(pageTeleport, "SET POINT C (here)", function() setPoint("C") end)
	createButton(pageTeleport, "GO TO STEAL POINT", function() task.spawn(goToPoint, "A") end)
	createButton(pageTeleport, "GO TO BASE POINT", function() task.spawn(goToPoint, "B") end)
	createButton(pageTeleport, "GO TO POINT C", function() task.spawn(goToPoint, "C") end)

	createToggle(pageTeleport, "TP ON LOAD", state.tpOnLoad, function(v) state.tpOnLoad = v; saveSettings() end)
	createKeybind(pageTeleport, "GO STEAL KEY", function() return state.goAKey end, function(k) state.goAKey = k end)
	createKeybind(pageTeleport, "GO BASE KEY", function() return state.goBKey end, function(k) state.goBKey = k end)
	createKeybind(pageTeleport, "GO C KEY", function() return state.goCKey end, function(k) state.goCKey = k end)

	-- ===== LOOP TAB =====
	local loopToggle = createToggle(pageLoop, "LOOP", state.loopActive, function(v)
		local g = setLoopState(v)
		if v then task.spawn(proximityLoop, g) end
	end)
	uiHooks.setLoop = loopToggle.set
	createKeybind(pageLoop, "LOOP START KEY", function() return state.loopStartKey end, function(k) state.loopStartKey = k end)
	createKeybind(pageLoop, "LOOP STOP KEY", function() return state.loopStopKey end, function(k) state.loopStopKey = k end)

	local loopStatus = Instance.new("TextLabel")
	loopStatus.Size = UDim2.new(1, -16, 0, 18)
	loopStatus.BackgroundTransparency = 1
	loopStatus.Text = "STATUS: OFF"
	loopStatus.TextColor3 = Color3.fromRGB(255, 80, 80)
	loopStatus.Font = FONT
	loopStatus.TextSize = 12
	loopStatus.TextXAlignment = Enum.TextXAlignment.Left
	loopStatus.LayoutOrder = rowCounter + 1
	loopStatus.Parent = pageLoop

	-- ===== Open / Close + Drag + Resize =====
	local closeGeneration = 0
	track(UserInputService.InputBegan:Connect(function(io, processed)
		if io.KeyCode ~= Enum.KeyCode.LeftControl then return end
		panelOpen = not panelOpen
		closeGeneration = closeGeneration + 1
		local thisGeneration = closeGeneration
		if panelOpen then
			main.Size = UDim2.fromOffset(openSize.X.Offset, 0)
			main.Visible = true
			content.Visible = true
			TweenService:Create(main, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = openSize }):Play()
		else
			openSize = UDim2.fromOffset(main.AbsoluteSize.X, main.AbsoluteSize.Y)
			content.Visible = false
			local closedSize = UDim2.fromOffset(openSize.X.Offset, 0)
			local tween = TweenService:Create(main, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = closedSize })
			tween.Completed:Connect(function()
				if closeGeneration == thisGeneration then main.Visible = false end
			end)
			tween:Play()
		end
	end))

	local draggingPanel = false
	local dragStartMouse = Vector2.zero
	local dragStartPos = UDim2.new()
	track(dragHandle.InputBegan:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
			draggingPanel = true
			dragStartMouse = Vector2.new(io.Position.X, io.Position.Y)
			dragStartPos = main.Position
		end
	end))
	track(UserInputService.InputChanged:Connect(function(io)
		if not draggingPanel then return end
		if io.UserInputType == Enum.UserInputType.MouseMovement or io.UserInputType == Enum.UserInputType.Touch then
			local delta = Vector2.new(io.Position.X, io.Position.Y) - dragStartMouse
			main.Position = UDim2.new(dragStartPos.X.Scale, dragStartPos.X.Offset + delta.X, dragStartPos.Y.Scale, dragStartPos.Y.Offset + delta.Y)
		end
	end))
	track(UserInputService.InputEnded:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
			draggingPanel = false
			state.panelPos = { main.Position.X.Scale, main.Position.X.Offset, main.Position.Y.Scale, main.Position.Y.Offset }
			saveSettings()
		end
	end))

	local resizeHandle = Instance.new("TextButton")
	resizeHandle.Name = "ResizeHandle"
	resizeHandle.Size = UDim2.fromOffset(16, 16)
	resizeHandle.Position = UDim2.new(1, -16, 1, -16)
	resizeHandle.BackgroundColor3 = COLORS.accentDim
	resizeHandle.BackgroundTransparency = 0.35
	resizeHandle.Text = ""
	resizeHandle.ZIndex = 5
	resizeHandle.AutoButtonColor = false
	resizeHandle.Parent = main
	Instance.new("UICorner", resizeHandle).CornerRadius = UDim.new(0, 4)
	local grip1 = Instance.new("Frame")
	grip1.Size = UDim2.fromOffset(10, 1)
	grip1.Position = UDim2.fromOffset(3, 10)
	grip1.BackgroundColor3 = COLORS.accent
	grip1.BorderSizePixel = 0
	grip1.Rotation = -45
	grip1.Parent = resizeHandle
	local grip2 = Instance.new("Frame")
	grip2.Size = UDim2.fromOffset(6, 1)
	grip2.Position = UDim2.fromOffset(6, 11)
	grip2.BackgroundColor3 = COLORS.accent
	grip2.BorderSizePixel = 0
	grip2.Rotation = -45
	grip2.Parent = resizeHandle

	local resizing = false
	local resizeStartMouse = Vector2.zero
	local resizeStartSize = Vector2.zero
	track(resizeHandle.InputBegan:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
			resizing = true
			resizeStartMouse = Vector2.new(io.Position.X, io.Position.Y)
			resizeStartSize = Vector2.new(main.AbsoluteSize.X, main.AbsoluteSize.Y)
		end
	end))
	track(UserInputService.InputChanged:Connect(function(io)
		if not resizing then return end
		if io.UserInputType == Enum.UserInputType.MouseMovement or io.UserInputType == Enum.UserInputType.Touch then
			local delta = Vector2.new(io.Position.X, io.Position.Y) - resizeStartMouse
			main.Size = UDim2.fromOffset(math.max(MIN_WIDTH, resizeStartSize.X + delta.X), math.max(MIN_HEIGHT, resizeStartSize.Y + delta.Y))
		end
	end))
	track(UserInputService.InputEnded:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
			if resizing then
				resizing = false
				local w, h = main.AbsoluteSize.X, main.AbsoluteSize.Y
				openSize = UDim2.fromOffset(w, h)
				state.panelSizes[state.activeTab] = { w, h }
				saveSettings()
			end
		end
	end))

	updateTabVisuals()
	switchTab(state.activeTab)

	task.spawn(function()
		while screenGui and screenGui.Parent do
			local s = getgenv().ItalDuelsState
			if s then
				if s.loopActive then
					loopStatus.Text = "STATUS: ACTIVE"
					loopStatus.TextColor3 = COLORS.trackOn
				else
					loopStatus.Text = "STATUS: OFF"
					loopStatus.TextColor3 = Color3.fromRGB(255, 80, 80)
				end
			end
			task.wait(0.5)
		end
	end)

	building = false
end

buildPanel()

task.spawn(function()
	while true do
		task.wait(2)
		if not currentScreenGui or not currentScreenGui.Parent then
			buildPanel()
		end
	end
end)
