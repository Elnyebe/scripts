-- LocalScript
-- Location: StarterPlayer > StarterPlayerScripts
print("[Junkyard] loaded")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local mouse = player:GetMouse()

local WINDOW_WIDTH = 280
local WINDOW_HEIGHT = 340
local PILL_WIDTH = 196
local PILL_HEIGHT = 46

local COLORS = {
	accent = Color3.fromRGB(90, 120, 255),
	accentHover = Color3.fromRGB(110, 140, 255),
	windowTop = Color3.fromRGB(34, 34, 40),
	windowBottom = Color3.fromRGB(20, 20, 24),
	text = Color3.fromRGB(240, 240, 245),
	muted = Color3.fromRGB(150, 150, 162),
	surface = Color3.fromRGB(42, 42, 50),
	surfaceHover = Color3.fromRGB(58, 58, 70),
	list = Color3.fromRGB(30, 30, 36),
	danger = Color3.fromRGB(220, 60, 60),
	live = Color3.fromRGB(90, 220, 130),
}

-- Replace any previous copy
local existing = playerGui:FindFirstChild("JunkyardGui")
if existing then
	existing:Destroy()
end

local gui = Instance.new("ScreenGui")
gui.Name = "JunkyardGui"
gui.ResetOnSpawn = false

-- Window
local window = Instance.new("Frame")
window.Name = "Window"
window.AnchorPoint = Vector2.new(0, 0)
window.Position = UDim2.new(0.5, -WINDOW_WIDTH / 2, 0.5, -WINDOW_HEIGHT / 2)
window.Size = UDim2.fromOffset(WINDOW_WIDTH, WINDOW_HEIGHT)
window.BackgroundColor3 = COLORS.windowBottom
window.BorderSizePixel = 0
window.Parent = gui

local windowCorner = Instance.new("UICorner")
windowCorner.CornerRadius = UDim.new(0, 14)
windowCorner.Parent = window

local windowGradient = Instance.new("UIGradient")
windowGradient.Color = ColorSequence.new(COLORS.windowTop, COLORS.windowBottom)
windowGradient.Rotation = 90
windowGradient.Parent = window

local windowStroke = Instance.new("UIStroke")
windowStroke.Color = Color3.fromRGB(70, 70, 82)
windowStroke.Thickness = 1
windowStroke.Transparency = 0.4
windowStroke.Parent = window

-- Header (drag area)
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 50)
header.BackgroundTransparency = 1
header.Active = true
header.Parent = window

local title = Instance.new("TextLabel")
title.Text = "Junkyard Cars"
title.Position = UDim2.fromOffset(14, 7)
title.Size = UDim2.new(0, 190, 0, 20)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 16
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = COLORS.text
title.Parent = header

local countLabel = Instance.new("TextLabel")
countLabel.Text = "Scanning…"
countLabel.Position = UDim2.fromOffset(14, 27)
countLabel.Size = UDim2.new(0, 190, 0, 14)
countLabel.BackgroundTransparency = 1
countLabel.Font = Enum.Font.Gotham
countLabel.TextSize = 11
countLabel.TextXAlignment = Enum.TextXAlignment.Left
countLabel.TextColor3 = COLORS.muted
countLabel.Parent = header

local minimizeButton = Instance.new("TextButton")
minimizeButton.Name = "MinimizeButton"
minimizeButton.Text = "—"
minimizeButton.Position = UDim2.fromOffset(WINDOW_WIDTH - 62, 13)
minimizeButton.Size = UDim2.fromOffset(24, 24)
minimizeButton.BackgroundColor3 = COLORS.surface
minimizeButton.BorderSizePixel = 0
minimizeButton.AutoButtonColor = false
minimizeButton.Font = Enum.Font.GothamBold
minimizeButton.TextSize = 14
minimizeButton.TextColor3 = COLORS.muted
minimizeButton.Parent = header

local minimizeCorner = Instance.new("UICorner")
minimizeCorner.CornerRadius = UDim.new(0, 7)
minimizeCorner.Parent = minimizeButton

local closeButton = Instance.new("TextButton")
closeButton.Name = "CloseButton"
closeButton.Text = "✕"
closeButton.Position = UDim2.fromOffset(WINDOW_WIDTH - 34, 13)
closeButton.Size = UDim2.fromOffset(24, 24)
closeButton.BackgroundColor3 = COLORS.surface
closeButton.BorderSizePixel = 0
closeButton.AutoButtonColor = false
closeButton.Font = Enum.Font.GothamBold
closeButton.TextSize = 12
closeButton.TextColor3 = COLORS.muted
closeButton.Parent = header

local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 7)
closeCorner.Parent = closeButton

-- List
local list = Instance.new("ScrollingFrame")
list.Name = "List"
list.Position = UDim2.fromOffset(10, 52)
list.Size = UDim2.new(1, -20, 1, -94)
list.BackgroundColor3 = COLORS.list
list.BorderSizePixel = 0
list.ScrollBarThickness = 3
list.ScrollBarImageColor3 = Color3.fromRGB(90, 90, 105)
list.CanvasSize = UDim2.new()
list.Parent = window

local listCorner = Instance.new("UICorner")
listCorner.CornerRadius = UDim.new(0, 10)
listCorner.Parent = list

local listPadding = Instance.new("UIPadding")
listPadding.PaddingTop = UDim.new(0, 5)
listPadding.PaddingBottom = UDim.new(0, 5)
listPadding.PaddingLeft = UDim.new(0, 5)
listPadding.PaddingRight = UDim.new(0, 5)
listPadding.Parent = list

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 3)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = list

listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	list.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y + 10)
end)

-- Hover readout
local hoverLabel = Instance.new("TextLabel")
hoverLabel.Name = "HoverReadout"
hoverLabel.Text = "Hovering: —"
hoverLabel.Position = UDim2.new(0, 10, 1, -36)
hoverLabel.Size = UDim2.new(1, -20, 0, 26)
hoverLabel.BackgroundColor3 = COLORS.surface
hoverLabel.BackgroundTransparency = 0.35
hoverLabel.BorderSizePixel = 0
hoverLabel.Font = Enum.Font.Gotham
hoverLabel.TextSize = 12
hoverLabel.TextXAlignment = Enum.TextXAlignment.Left
hoverLabel.TextTruncate = Enum.TextTruncate.AtEnd
hoverLabel.TextColor3 = COLORS.muted
hoverLabel.Parent = window

local hoverCorner = Instance.new("UICorner")
hoverCorner.CornerRadius = UDim.new(0, 8)
hoverCorner.Parent = hoverLabel

local hoverPadding = Instance.new("UIPadding")
hoverPadding.PaddingLeft = UDim.new(0, 10)
hoverPadding.PaddingRight = UDim.new(0, 10)
hoverPadding.Parent = hoverLabel

-- Minimized pill
local pill = Instance.new("Frame")
pill.Name = "Minimized"
pill.AnchorPoint = Vector2.new(0, 0)
pill.Position = window.Position
pill.Size = UDim2.fromOffset(PILL_WIDTH, PILL_HEIGHT)
pill.BackgroundColor3 = COLORS.windowBottom
pill.BorderSizePixel = 0
pill.Active = true
pill.Visible = false
pill.Parent = gui

local pillCorner = Instance.new("UICorner")
pillCorner.CornerRadius = UDim.new(0, 12)
pillCorner.Parent = pill

local pillGradient = Instance.new("UIGradient")
pillGradient.Color = ColorSequence.new(COLORS.windowTop, COLORS.windowBottom)
pillGradient.Rotation = 90
pillGradient.Parent = pill

local pillStroke = Instance.new("UIStroke")
pillStroke.Color = Color3.fromRGB(70, 70, 82)
pillStroke.Thickness = 1
pillStroke.Transparency = 0.4
pillStroke.Parent = pill

local pillDot = Instance.new("Frame")
pillDot.Position = UDim2.fromOffset(14, 18)
pillDot.Size = UDim2.fromOffset(10, 10)
pillDot.BackgroundColor3 = COLORS.live
pillDot.BorderSizePixel = 0
pillDot.Parent = pill

local pillDotCorner = Instance.new("UICorner")
pillDotCorner.CornerRadius = UDim.new(1, 0)
pillDotCorner.Parent = pillDot

local pillTitle = Instance.new("TextLabel")
pillTitle.Text = "Junkyard Cars"
pillTitle.Position = UDim2.fromOffset(32, 8)
pillTitle.Size = UDim2.new(0, 110, 0, 16)
pillTitle.BackgroundTransparency = 1
pillTitle.Font = Enum.Font.GothamBold
pillTitle.TextSize = 13
pillTitle.TextXAlignment = Enum.TextXAlignment.Left
pillTitle.TextColor3 = COLORS.text
pillTitle.Parent = pill

local pillCount = Instance.new("TextLabel")
pillCount.Text = "0 cars"
pillCount.Position = UDim2.fromOffset(32, 24)
pillCount.Size = UDim2.new(0, 110, 0, 14)
pillCount.BackgroundTransparency = 1
pillCount.Font = Enum.Font.Gotham
pillCount.TextSize = 11
pillCount.TextXAlignment = Enum.TextXAlignment.Left
pillCount.TextColor3 = COLORS.muted
pillCount.Parent = pill

local openButton = Instance.new("TextButton")
openButton.Name = "OpenButton"
openButton.Text = "Open"
openButton.Position = UDim2.fromOffset(PILL_WIDTH - 46, 13)
openButton.Size = UDim2.fromOffset(34, 20)
openButton.BackgroundColor3 = COLORS.accent
openButton.BorderSizePixel = 0
openButton.AutoButtonColor = false
openButton.Font = Enum.Font.GothamBold
openButton.TextSize = 10
openButton.TextColor3 = Color3.fromRGB(255, 255, 255)
openButton.Parent = pill

local openCorner = Instance.new("UICorner")
openCorner.CornerRadius = UDim.new(0, 6)
openCorner.Parent = openButton

-- Hover highlight (only for junkyard cars)
local hoverHighlight = Instance.new("Highlight")
hoverHighlight.Name = "JunkyardHighlight"
hoverHighlight.FillColor = COLORS.accent
hoverHighlight.FillTransparency = 0.75
hoverHighlight.OutlineColor = COLORS.accent
hoverHighlight.OutlineTransparency = 0.2
hoverHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
hoverHighlight.Enabled = false
hoverHighlight.Parent = workspace

-- State
local carModels = {}
local rowsByName = {}
local currentHoverName = nil
local lastHoverName = nil
local carsFolder = nil
local minimized = false
local mouseOverWindow = false

-- Functions
local function updateCounts()
	local n = #carModels
	local suffix = (n == 1) and " car" or " cars"
	countLabel.Text = n .. suffix .. " found"
	pillCount.Text = n .. suffix
end

local function applyRowHover(name)
	if currentHoverName and rowsByName[currentHoverName] then
		local oldRow = rowsByName[currentHoverName]
		oldRow.BackgroundColor3 = COLORS.surface
		oldRow.BackgroundTransparency = 0.15
	end

	currentHoverName = name

	if name and rowsByName[name] then
		local row = rowsByName[name]
		row.BackgroundColor3 = COLORS.accent
		row.BackgroundTransparency = 0.55
	end
end

local function rebuildRows()
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("Frame") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	rowsByName = {}

	if #carModels == 0 then
		currentHoverName = nil
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, 0, 0, 80)
		empty.BackgroundTransparency = 1
		empty.Font = Enum.Font.Gotham
		empty.TextSize = 13
		empty.TextColor3 = COLORS.muted
		empty.TextWrapped = true
		empty.TextYAlignment = Enum.TextYAlignment.Center
		empty.Text = "No junkyard cars loaded.\nWalk near the junkyard."
		empty.Parent = list
		return
	end

	for index, model in ipairs(carModels) do
		local row = Instance.new("Frame")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, 0, 0, 28)
		row.BackgroundColor3 = COLORS.surface
		row.BackgroundTransparency = 0.15
		row.BorderSizePixel = 0
		row.Parent = list

		local rowCorner = Instance.new("UICorner")
		rowCorner.CornerRadius = UDim.new(0, 7)
		rowCorner.Parent = row

		local rowDot = Instance.new("Frame")
		rowDot.Position = UDim2.fromOffset(10, 11)
		rowDot.Size = UDim2.fromOffset(6, 6)
		rowDot.BackgroundColor3 = COLORS.accent
		rowDot.BorderSizePixel = 0
		rowDot.Parent = row

		local rowDotCorner = Instance.new("UICorner")
		rowDotCorner.CornerRadius = UDim.new(1, 0)
		rowDotCorner.Parent = rowDot

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Position = UDim2.fromOffset(24, 0)
		nameLabel.Size = UDim2.new(1, -34, 1, 0)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Font = Enum.Font.Gotham
		nameLabel.TextSize = 13
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		nameLabel.TextColor3 = COLORS.text
		nameLabel.Text = model.Name
		nameLabel.Parent = row

		rowsByName[model.Name] = row
	end

	applyRowHover(currentHoverName)
end

local function sameModels(a, b)
	if #a ~= #b then
		return false
	end
	for i = 1, #a do
		if a[i] ~= b[i] then
			return false
		end
	end
	return true
end

local function findCarsFolder()
	for _, instance in ipairs(workspace:GetDescendants()) do
		if instance.Name:lower() == "cars" and instance.Parent then
			local parentName = instance.Parent.Name:lower()
			if parentName:find("_junkyard", 1, true) then
				return instance
			end
		end
	end
	return nil
end

local function refreshCarsFolder()
	if carsFolder and carsFolder.Parent and carsFolder:IsDescendantOf(workspace) then
		return
	end
	carsFolder = findCarsFolder()
end

local function scanCars()
	refreshCarsFolder()

	local found = {}
	local seen = {}

	if carsFolder then
		for _, child in ipairs(carsFolder:GetChildren()) do
			if child:IsA("Model")
				and child.Name:lower():find("^junkyard_")
				and not seen[child.Name] then
				seen[child.Name] = true
				table.insert(found, child)
			end
		end
	end

	table.sort(found, function(a, b)
		return a.Name:lower() < b.Name:lower()
	end)

	if sameModels(found, carModels) then
		return
	end

	carModels = found
	rebuildRows()
	updateCounts()
end

local function setMinimized(value)
	minimized = value
	mouseOverWindow = false

	if value then
		pill.Position = window.Position
		pill.Visible = true
		window.Visible = false
	else
		window.Position = pill.Position
		window.Visible = true
		pill.Visible = false
	end
end

-- Dragging
local dragTarget = nil
local dragStartPos = nil
local dragStartInputPos = nil

local function beginDrag(input, target)
	dragTarget = target
	dragStartPos = target.Position
	dragStartInputPos = input.Position

	input.Changed:Connect(function()
		if input.UserInputState == Enum.UserInputState.End and dragTarget == target then
			dragTarget = nil
		end
	end)
end

header.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		beginDrag(input, window)
	end
end)

pill.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		beginDrag(input, pill)
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if not dragTarget then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.MouseMovement
		and input.UserInputType ~= Enum.UserInputType.Touch then
		return
	end

	local delta = input.Position - dragStartInputPos
	dragTarget.Position = UDim2.new(
		dragStartPos.X.Scale,
		dragStartPos.X.Offset + delta.X,
		dragStartPos.Y.Scale,
		dragStartPos.Y.Offset + delta.Y
	)
end)

-- Window hover tracking
window.MouseEnter:Connect(function()
	mouseOverWindow = true
end)

window.MouseLeave:Connect(function()
	mouseOverWindow = false
end)

pill.MouseEnter:Connect(function()
	mouseOverWindow = true
end)

pill.MouseLeave:Connect(function()
	mouseOverWindow = false
end)

-- Live hover readout
RunService.RenderStepped:Connect(function()
	if mouseOverWindow then
		return
	end

	local part = mouse.Target
	if not part or part:IsA("Terrain") then
		if lastHoverName ~= nil then
			lastHoverName = nil
			hoverLabel.Text = "Hovering: —"
			hoverLabel.TextColor3 = COLORS.muted
			applyRowHover(nil)
			hoverHighlight.Enabled = false
			hoverHighlight.Adornee = nil
		end
		return
	end

	local model = part:FindFirstAncestorOfClass("Model") or part

	local character = player.Character
	if character and (model == character or model:IsDescendantOf(character)) then
		return
	end

	local name = model.Name
	if name == lastHoverName then
		return
	end
	lastHoverName = name

	local isCar = rowsByName[name] ~= nil

	hoverLabel.Text = "Hovering: " .. name
	hoverLabel.TextColor3 = isCar and COLORS.accent or COLORS.text

	applyRowHover(isCar and name or nil)

	if isCar then
		hoverHighlight.Adornee = model
		hoverHighlight.Enabled = true
	else
		hoverHighlight.Enabled = false
		hoverHighlight.Adornee = nil
	end
end)

-- Hover styles
minimizeButton.MouseEnter:Connect(function()
	minimizeButton.BackgroundColor3 = COLORS.surfaceHover
	minimizeButton.TextColor3 = COLORS.text
end)

minimizeButton.MouseLeave:Connect(function()
	minimizeButton.BackgroundColor3 = COLORS.surface
	minimizeButton.TextColor3 = COLORS.muted
end)

closeButton.MouseEnter:Connect(function()
	closeButton.BackgroundColor3 = COLORS.danger
	closeButton.TextColor3 = Color3.fromRGB(255, 255, 255)
end)

closeButton.MouseLeave:Connect(function()
	closeButton.BackgroundColor3 = COLORS.surface
	closeButton.TextColor3 = COLORS.muted
end)

openButton.MouseEnter:Connect(function()
	openButton.BackgroundColor3 = COLORS.accentHover
end)

openButton.MouseLeave:Connect(function()
	openButton.BackgroundColor3 = COLORS.accent
end)

-- Events
minimizeButton.MouseButton1Click:Connect(function()
	setMinimized(true)
end)

openButton.MouseButton1Click:Connect(function()
	setMinimized(false)
end)

closeButton.MouseButton1Click:Connect(function()
	gui:Destroy()
	pcall(function()
		script:Disable()
	end)
end)

-- Initial scan, then keep it fresh as cars stream in/out
scanCars()
updateCounts()

gui.Parent = playerGui
print("[Junkyard] ready")

task.spawn(function()
	while gui.Parent do
		scanCars()
		task.wait(2)
	end
end)