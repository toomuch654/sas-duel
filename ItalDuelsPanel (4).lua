--!strict
-- Ital Duels Panel : client-side feature toggle GUI
-- LocalScript. Place in StarterPlayerScripts, or run via executor.
-- Toggle panel visibility with Left Ctrl.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")

local player = Players.LocalPlayer

local COLORS = {
	bg = Color3.fromRGB(10, 14, 10),
	panelBorder = Color3.fromRGB(0, 255, 70),
	accent = Color3.fromRGB(0, 255, 70),
	accentDim = Color3.fromRGB(0, 90, 30),
	trackOff = Color3.fromRGB(30, 30, 30),
	trackOn = Color3.fromRGB(0, 180, 60),
	knob = Color3.fromRGB(230, 255, 230),
	text = Color3.fromRGB(180, 255, 180),
}

local FONT = Enum.Font.Code

-- ===== State =====

local state = {
	fly = false,
	noclip = false,
	flySpeed = 50,
}

-- ===== GUI skeleton =====

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ItalDuelsPanel"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = player:WaitForChild("PlayerGui")

local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.fromOffset(300, 228)
main.Position = UDim2.fromScale(0.5, 0.5)
main.AnchorPoint = Vector2.new(0.5, 0.5)
main.BackgroundColor3 = COLORS.bg
main.BorderSizePixel = 0
main.ClipsDescendants = true
main.Parent = screenGui

local PANEL_HEIGHT = main.Size.Y.Offset

local mainCorner = Instance.new("UICorner")
mainCorner.CornerRadius = UDim.new(0, 8)
mainCorner.Parent = main

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = COLORS.panelBorder
mainStroke.Thickness = 1.5
mainStroke.Transparency = 0.1
mainStroke.Parent = main

-- ===== Matrix-style digital rain backdrop =====
-- A handful of columns of falling 0s/1s, dim green, sitting behind every
-- other element (ZIndex 0 vs. the default 1 everything else uses).

local RAIN_COLUMN_COUNT = 10
local RAIN_LINE_COUNT = 30
local RAIN_MIN_SPEED = 40
local RAIN_MAX_SPEED = 95

local function randomBinaryBlock(lineCount: number): string
	local lines = table.create(lineCount)
	for i = 1, lineCount do
		lines[i] = math.random(0, 1) == 1 and "1" or "0"
	end
	return table.concat(lines, "\n")
end

local matrixRain = Instance.new("Frame")
matrixRain.Name = "MatrixRain"
matrixRain.Size = UDim2.fromScale(1, 1)
matrixRain.BackgroundTransparency = 1
matrixRain.ZIndex = 0
matrixRain.Parent = main

local rainColumns = {}

for i = 1, RAIN_COLUMN_COUNT do
	local columnWidth = 1 / RAIN_COLUMN_COUNT
	local height = PANEL_HEIGHT * 2

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(columnWidth, 0, 0, height)
	label.Position = UDim2.new((i - 1) * columnWidth, 0, 0, 0)
	label.BackgroundTransparency = 1
	label.Font = FONT
	label.TextSize = 11
	label.TextColor3 = COLORS.accent
	label.TextTransparency = 0.72
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextWrapped = false
	label.ZIndex = 0
	label.Text = randomBinaryBlock(RAIN_LINE_COUNT)
	label.Parent = matrixRain

	table.insert(rainColumns, {
		label = label,
		offset = math.random(0, height),
		speed = RAIN_MIN_SPEED + math.random() * (RAIN_MAX_SPEED - RAIN_MIN_SPEED),
		height = height,
	})
end

RunService.RenderStepped:Connect(function(dt)
	for _, column in rainColumns do
		column.offset += column.speed * dt
		if column.offset >= column.height then
			column.offset -= column.height
			column.label.Text = randomBinaryBlock(RAIN_LINE_COUNT)
		end
		column.label.Position = UDim2.new(column.label.Position.X.Scale, 0, 0, column.offset)
	end
end)

local title = Instance.new("TextLabel")
title.Name = "Title"
title.Size = UDim2.new(1, 0, 0, 36)
title.BackgroundTransparency = 1
title.Text = "ITAL DUELS"
title.TextColor3 = COLORS.accent
title.Font = FONT
title.TextSize = 20
title.Parent = main

local titleUnderline = Instance.new("Frame")
titleUnderline.Size = UDim2.new(1, -20, 0, 1)
titleUnderline.Position = UDim2.fromOffset(10, 36)
titleUnderline.BackgroundColor3 = COLORS.accentDim
titleUnderline.BorderSizePixel = 0
titleUnderline.Parent = main

local content = Instance.new("Frame")
content.Name = "Content"
content.Size = UDim2.new(1, -20, 1, -50)
content.Position = UDim2.fromOffset(10, 44)
content.BackgroundTransparency = 1
content.Parent = main

local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 10)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Parent = content

local orderCounter = 0
local function nextOrder(): number
	orderCounter += 1
	return orderCounter
end

-- ===== Toggle switch widget (style: pill track, square knob) =====

local function createToggle(labelText: string, initial: boolean, onChanged: (boolean) -> ())
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 30)
	row.BackgroundTransparency = 1
	row.LayoutOrder = nextOrder()
	row.Parent = content

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(0.65, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = labelText
	label.TextColor3 = COLORS.text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Font = FONT
	label.TextSize = 15
	label.Parent = row

	local track = Instance.new("Frame")
	track.Size = UDim2.fromOffset(46, 24)
	track.Position = UDim2.new(1, -46, 0.5, 0)
	track.AnchorPoint = Vector2.new(0, 0.5)
	track.BackgroundColor3 = COLORS.trackOff
	track.Parent = row

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = track

	local trackStroke = Instance.new("UIStroke")
	trackStroke.Color = COLORS.accentDim
	trackStroke.Thickness = 1
	trackStroke.Parent = track

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(18, 18)
	knob.Position = UDim2.fromOffset(3, 3)
	knob.BackgroundColor3 = COLORS.knob
	knob.Parent = track

	local knobCorner = Instance.new("UICorner")
	knobCorner.CornerRadius = UDim.new(0, 5) -- square-ish knob, matches reference style
	knobCorner.Parent = knob

	local button = Instance.new("TextButton")
	button.Size = UDim2.fromScale(1, 1)
	button.BackgroundTransparency = 1
	button.Text = ""
	button.Parent = track

	local on = initial

	local function render(animated: boolean)
		local knobGoal = on and UDim2.fromOffset(25, 3) or UDim2.fromOffset(3, 3)
		local trackGoal = on and COLORS.trackOn or COLORS.trackOff
		if animated then
			TweenService:Create(knob, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = knobGoal,
			}):Play()
			TweenService:Create(track, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				BackgroundColor3 = trackGoal,
			}):Play()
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

	return {
		set = function(value: boolean)
			on = value
			render(true)
		end,
	}
end

-- ===== Slider + direct numeric entry widget =====

local function createSlider(labelText: string, min: number, max: number, initial: number, onChanged: (number) -> ())
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 46)
	row.BackgroundTransparency = 1
	row.LayoutOrder = nextOrder()
	row.Parent = content

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -55, 0, 18)
	label.BackgroundTransparency = 1
	label.Text = labelText
	label.TextColor3 = COLORS.text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Font = FONT
	label.TextSize = 14
	label.Parent = row

	local input = Instance.new("TextBox")
	input.Size = UDim2.fromOffset(50, 18)
	input.Position = UDim2.new(1, -50, 0, 0)
	input.BackgroundColor3 = COLORS.trackOff
	input.TextColor3 = COLORS.accent
	input.Font = FONT
	input.TextSize = 14
	input.Text = tostring(initial)
	input.ClearTextOnFocus = false
	input.Parent = row

	local inputCorner = Instance.new("UICorner")
	inputCorner.CornerRadius = UDim.new(0, 4)
	inputCorner.Parent = input

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, 0, 0, 6)
	track.Position = UDim2.fromOffset(0, 30)
	track.BackgroundColor3 = COLORS.trackOff
	track.Parent = row

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = track

	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = COLORS.accent
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = track

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(14, 14)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.new(0, 0, 0.5, 0)
	knob.BackgroundColor3 = COLORS.knob
	knob.Parent = track

	local knobCorner = Instance.new("UICorner")
	knobCorner.CornerRadius = UDim.new(1, 0)
	knobCorner.Parent = knob

	local dragging = false
	local value = math.clamp(initial, min, max)

	local function setVisual(v: number, animated: boolean)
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

	local function setValue(v: number, animated: boolean, fromText: boolean)
		value = math.clamp(math.floor(v + 0.5), min, max)
		setVisual(value, animated)
		if not fromText then
			input.Text = tostring(value)
		end
		onChanged(value)
	end

	setVisual(value, false)

	local function updateFromX(x: number)
		local relative = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
		setValue(min + relative * (max - min), true, false)
	end

	knob.InputBegan:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
			dragging = true
		end
	end)

	track.InputBegan:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			updateFromX(io.Position.X)
		end
	end)

	UserInputService.InputChanged:Connect(function(io)
		if dragging and (io.UserInputType == Enum.UserInputType.MouseMovement or io.UserInputType == Enum.UserInputType.Touch) then
			updateFromX(io.Position.X)
		end
	end)

	UserInputService.InputEnded:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	input.FocusLost:Connect(function()
		local n = tonumber(input.Text)
		if n then
			setValue(n, true, true)
		else
			input.Text = tostring(value)
		end
	end)

	return {
		set = function(v: number)
			setValue(v, true, false)
		end,
	}
end

-- ===== Button widget (used for Server Hop) =====

local function createButton(labelText: string, onClick: () -> ())
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 34)
	row.BackgroundTransparency = 1
	row.LayoutOrder = nextOrder()
	row.Parent = content

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromScale(1, 1)
	btn.BackgroundColor3 = COLORS.trackOff
	btn.TextColor3 = COLORS.accent
	btn.Font = FONT
	btn.TextSize = 15
	btn.Text = labelText
	btn.AutoButtonColor = false
	btn.Parent = row

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = btn

	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.accent
	stroke.Thickness = 1
	stroke.Parent = btn

	btn.MouseButton1Down:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.08, Enum.EasingStyle.Quad), {
			BackgroundColor3 = COLORS.trackOn,
		}):Play()
	end)

	btn.MouseButton1Up:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.18, Enum.EasingStyle.Quad), {
			BackgroundColor3 = COLORS.trackOff,
		}):Play()
	end)

	btn.MouseButton1Click:Connect(onClick)
end

-- ===== Build widgets =====

createToggle("FLY", state.fly, function(v)
	state.fly = v
end)

createToggle("NOCLIP", state.noclip, function(v)
	state.noclip = v
end)

createSlider("FLY SPEED", 10, 500, state.flySpeed, function(v)
	state.flySpeed = v
end)

createButton("SERVER HOP", function()
	local placeId = game.PlaceId
	local success, result = pcall(function()
		local url = "https://games.roblox.com/v1/games/" .. placeId .. "/servers/Public?sortOrder=Asc&limit=100"
		local response = game:HttpGet(url)
		local data = HttpService:JSONDecode(response)

		if not (data and data.data and #data.data > 0) then
			warn("Server hop: could not fetch servers")
			return
		end

		local servers = {}
		for _, server in data.data do
			if server.id ~= game.JobId then
				table.insert(servers, server)
			end
		end

		if #servers == 0 then
			warn("Server hop: no other servers found")
			return
		end

		local target = servers[math.random(1, #servers)]
		print("Server hop: joining", target.id, "| players:", target.playing)
		TeleportService:TeleportToPlaceInstance(placeId, target.id, player)
	end)

	if not success then
		warn("Server hop failed:", result)
	end
end)

-- ===== Panel open/close tween (Left Ctrl) =====

local panelOpen = true
local openSize = main.Size
local closedSize = UDim2.fromOffset(openSize.X.Offset, 0)
local closeGeneration = 0

UserInputService.InputBegan:Connect(function(io, processed)
	if processed then
		return
	end
	if io.KeyCode ~= Enum.KeyCode.LeftControl then
		return
	end

	panelOpen = not panelOpen
	closeGeneration += 1
	local thisGeneration = closeGeneration

	if panelOpen then
		main.Visible = true
		content.Visible = true
		TweenService:Create(main, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = openSize,
		}):Play()
	else
		content.Visible = false
		local tween = TweenService:Create(main, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = closedSize,
		})
		-- Hiding the whole frame (not just shrinking it to zero height) is what
		-- actually removes it: a 0-height Frame still draws its UIStroke border
		-- as a flat line across the panel's width.
		tween.Completed:Connect(function()
			if closeGeneration == thisGeneration then
				main.Visible = false
			end
		end)
		tween:Play()
	end
end)

-- ===== Fly / Noclip runtime =====

local flyVelocity: BodyVelocity? = nil
local flyGyro: BodyGyro? = nil

local function teardownFly()
	if flyVelocity then
		flyVelocity:Destroy()
		flyVelocity = nil
	end
	if flyGyro then
		flyGyro:Destroy()
		flyGyro = nil
	end
end

local function setupFly(root: BasePart)
	teardownFly()

	local velocity = Instance.new("BodyVelocity")
	velocity.MaxForce = Vector3.new(1, 1, 1) * math.huge
	velocity.Velocity = Vector3.zero
	velocity.Parent = root
	flyVelocity = velocity

	local gyro = Instance.new("BodyGyro")
	gyro.MaxTorque = Vector3.new(1, 1, 1) * math.huge
	gyro.P = 10000
	gyro.Parent = root
	flyGyro = gyro
end

local function setCollision(character: Model, enabled: boolean)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = enabled
		end
	end
end

RunService.RenderStepped:Connect(function()
	local character = player.Character
	if not character then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		return
	end

	if state.fly then
		if not flyVelocity or flyVelocity.Parent ~= root then
			setupFly(root)
		end
		local camera = workspace.CurrentCamera
		local move = Vector3.zero
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then
			move += camera.CFrame.LookVector
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then
			move -= camera.CFrame.LookVector
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then
			move -= camera.CFrame.RightVector
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then
			move += camera.CFrame.RightVector
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
			move += Vector3.new(0, 1, 0)
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then
			move -= Vector3.new(0, 1, 0)
		end
		if move.Magnitude > 0 then
			move = move.Unit
		end
		if flyVelocity and flyGyro then
			flyVelocity.Velocity = move * state.flySpeed
			flyGyro.CFrame = camera.CFrame
		end
		humanoid.PlatformStand = true
	elseif flyVelocity then
		teardownFly()
		humanoid.PlatformStand = false
	end

	setCollision(character, not state.noclip)
end)

player.CharacterAdded:Connect(function()
	teardownFly()
end)
