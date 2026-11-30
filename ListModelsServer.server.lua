-- LocalScript
-- Location: StarterPlayer > StarterPlayerScripts
print("[Junkyard] loaded")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local mouse = player:GetMouse()

local WINDOW_WIDTH = 300
local WINDOW_HEIGHT = 392
local PILL_WIDTH = 200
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

-- "Junkyard_Civic" -> "Civic"
local function carName(raw)
	if raw:sub(1, 9):lower() == "junkyard_" then
		local rest = raw:sub(10)
		if rest ~= "" then
			return rest
		end
	end
	return raw
end

local function cleanPath(path)
	return (path:gsub("^Workspace%.", ""))
end

local function displayPath(instance)
	local ok, full = pcall(function()
		return instance:GetFullName()
	end)
	if ok and type(full) == "string" then
		return cleanPath(full)
	end
	return instance.Name
end

local function makeScrollingFrame(parent)
	local p = Instance.new("ScrollingFrame")
	p.BackgroundColor3 = COLORS.list
	p.BorderSizePixel = 0
	p.ScrollBarThickness = 3
	p.ScrollBarImageColor3 = Color3.fromRGB(90, 90, 105)
	p.CanvasSize = UDim2.new()
	p.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = p

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 5)
	padding.PaddingBottom = UDim.new(0, 5)
	padding.PaddingLeft = UDim.new(0, 5)
	padding.PaddingRight = UDim.new(0, 5)
	padding.Parent = p

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 3)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = p

	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		p.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 10)
	end)

	return p
end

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
minimizeButton.Position = UDim2.fromOffset(WINDOW_WIDTH - 60, 13)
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
closeButton.Position = UDim2.fromOffset(WINDOW_WIDTH - 32, 13)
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

-- Tabs
local carsTab = Instance.new("TextButton")
carsTab.Name = "CarsTab"
carsTab.Text = "Cars (0)"
carsTab.Position = UDim2.fromOffset(10, 54)
carsTab.Size = UDim2.fromOffset(137, 26)
carsTab.BackgroundColor3 = COLORS.accent
carsTab.BorderSizePixel = 0
carsTab.AutoButtonColor = false
carsTab.Font = Enum.Font.GothamBold
carsTab.TextSize = 12
carsTab.TextColor3 = Color3.fromRGB(255, 255, 255)
carsTab.Parent = window

local carsTabCorner = Instance.new("UICorner")
carsTabCorner.CornerRadius = UDim.new(0, 8)
carsTabCorner.Parent = carsTab

local logTab = Instance.new("TextButton")
logTab.Name = "LogTab"
logTab.Text = "Log (0)"
logTab.Position = UDim2.fromOffset(153, 54)
logTab.Size = UDim2.fromOffset(137, 26)
logTab.BackgroundColor3 = COLORS.surface
logTab.BorderSizePixel = 0
logTab.AutoButtonColor = false
logTab.Font = Enum.Font.GothamBold
logTab.TextSize = 12
logTab.TextColor3 = COLORS.muted
logTab.Parent = window

local logTabCorner = Instance.new("UICorner")
logTabCorner.CornerRadius = UDim.new(0, 8)
logTabCorner.Parent = logTab

-- Pages
local carsPage = Instance.new("Frame")
carsPage.Position = UDim2.fromOffset(10, 86)
carsPage.Size = UDim2.new(1, -20, 1, -122)
carsPage.BackgroundTransparency = 1
carsPage.Parent = window

local logPage = Instance.new("Frame")
logPage.Position = UDim2.fromOffset(10, 86)
logPage.Size = UDim2.new(1, -20, 1, -122)
logPage.BackgroundTransparency = 1
logPage.Visible = false
logPage.Parent = window

-- Cars page
local carsList = makeScrollingFrame(carsPage)
carsList.Size = UDim2.new(1, 0, 1, 0)

-- Log page
local copyListButton = Instance.new("TextButton")
copyListButton.Name = "CopyListButton"
copyListButton.Text = "Copy list"
copyListButton.Position = UDim2.fromOffset(0, 0)
copyListButton.Size = UDim2.fromOffset(132, 26)
copyListButton.BackgroundColor3 = COLORS.surface
copyListButton.BorderSizePixel = 0
copyListButton.AutoButtonColor = false
copyListButton.Font = Enum.Font.GothamBold
copyListButton.TextSize = 12
copyListButton.TextColor3 = COLORS.text
copyListButton.Parent = logPage

local copyListCorner = Instance.new("UICorner")
copyListCorner.CornerRadius = UDim.new(0, 8)
copyListCorner.Parent = copyListButton

local copyLuaButton = Instance.new("TextButton")
copyLuaButton.Name = "CopyLuaButton"
copyLuaButton.Text = "Copy Lua"
copyLuaButton.Position = UDim2.fromOffset(138, 0)
copyLuaButton.Size = UDim2.fromOffset(132, 26)
copyLuaButton.BackgroundColor3 = COLORS.surface
copyLuaButton.BorderSizePixel = 0
copyLuaButton.AutoButtonColor = false
copyLuaButton.Font = Enum.Font.GothamBold
copyLuaButton.TextSize = 12
copyLuaButton.TextColor3 = COLORS.text
copyLuaButton.Parent = logPage

local copyLuaCorner = Instance.new("UICorner")
copyLuaCorner.CornerRadius = UDim.new(0, 8)
copyLuaCorner.Parent = copyLuaButton

local logList = makeScrollingFrame(logPage)
logList.Position = UDim2.fromOffset(0, 32)
logList.Size = UDim2.new(1, 0, 1, -32)

-- Hover readout
local hoverLabel = Instance.new("TextLabel")
hoverLabel.Name = "HoverReadout"
hoverLabel.Text = "Hovering: —"
hoverLabel.Position = UDim2.new(0, 10, 1, -32)
hoverLabel.Size = UDim2.new(1, -20, 0, 24)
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

-- Hover highlight (cars only)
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
local cars = {}            -- { { model, raw, name } }
local allModels = {}       -- { { raw, name, path } }
local carsByRaw = {}       -- raw name -> car row
local logRowsByRaw = {}    -- raw name -> log row
local currentHoverName = nil
local lastHoverName = nil
local carsFolder = nil
local minimized = false
local mouseOverWindow = false
local activeTab = "cars"

-- Functions
local function updateCounts()
	local n = #cars
	local suffix = (n == 1) and " car" or " cars"
	countLabel.Text = n .. suffix .. " found"
	pillCount.Text = n .. suffix
	carsTab.Text = "Cars (" .. n .. ")"
	logTab.Text = "Log (" .. #allModels .. ")"
end

local function applyRowHover(raw)
	if currentHoverName then
		local oldCar = carsByRaw[currentHoverName]
		if oldCar then
			oldCar.BackgroundColor3 = COLORS.surface
			oldCar.BackgroundTransparency = 0.15
		end
		local oldLog = logRowsByRaw[currentHoverName]
		if oldLog then
			oldLog.BackgroundColor3 = COLORS.surface
			oldLog.BackgroundTransparency = 0.15
		end
	end

	currentHoverName = raw

	if raw then
		local carRow = carsByRaw[raw]
		if carRow then
			carRow.BackgroundColor3 = COLORS.accent
			carRow.BackgroundTransparency = 0.55
		end
		local logRow = logRowsByRaw[raw]
		if logRow then
			logRow.BackgroundColor3 = COLORS.accent
			logRow.BackgroundTransparency = 0.55
		end
	end
end

local function rebuildCarsRows()
	for _, child in ipairs(carsList:GetChildren()) do
		if child:IsA("Frame") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	carsByRaw = {}

	if #cars == 0 then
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
		empty.Parent = carsList
		return
	end

	for index, entry in ipairs(cars) do
		local row = Instance.new("Frame")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, 0, 0, 26)
		row.BackgroundColor3 = COLORS.surface
		row.BackgroundTransparency = 0.15
		row.BorderSizePixel = 0
		row.Parent = carsList

		local rowCorner = Instance.new("UICorner")
		rowCorner.CornerRadius = UDim.new(0, 7)
		rowCorner.Parent = row

		local rowDot = Instance.new("Frame")
		rowDot.Position = UDim2.fromOffset(10, 10)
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
		nameLabel.Text = entry.name
		nameLabel.Parent = row

		carsByRaw[entry.raw] = row
	end

	applyRowHover(currentHoverName)
end

local function rebuildLogRows()
	for _, child in ipairs(logList:GetChildren()) do
		if child:IsA("Frame") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	logRowsByRaw = {}

	if #allModels == 0 then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, 0, 0, 80)
		empty.BackgroundTransparency = 1
		empty.Font = Enum.Font.Gotham
		empty.TextSize = 13
		empty.TextColor3 = COLORS.muted
		empty.TextWrapped = true
		empty.TextYAlignment = Enum.TextYAlignment.Center
		empty.Text = "Nothing logged yet.\nWalk near the junkyard."
		empty.Parent = logList
		return
	end

	for index, entry in ipairs(allModels) do
		local row = Instance.new("Frame")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, 0, 0, 36)
		row.BackgroundColor3 = COLORS.surface
		row.BackgroundTransparency = 0.15
		row.BorderSizePixel = 0
		row.Parent = logList

		local rowCorner = Instance.new("UICorner")
		rowCorner.CornerRadius = UDim.new(0, 7)
		rowCorner.Parent = row

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Position = UDim2.fromOffset(10, 3)
		nameLabel.Size = UDim2.new(1, -20, 0, 14)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.TextSize = 12
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		nameLabel.TextColor3 = COLORS.text
		nameLabel.Text = entry.name
		nameLabel.Parent = row

		local pathLabel = Instance.new("TextLabel")
		pathLabel.Position = UDim2.fromOffset(10, 18)
		pathLabel.Size = UDim2.new(1, -20, 0, 14)
		pathLabel.BackgroundTransparency = 1
		pathLabel.Font = Enum.Font.Code
		pathLabel.TextSize = 10
		pathLabel.TextXAlignment = Enum.TextXAlignment.Left
		pathLabel.TextTruncate = Enum.TextTruncate.AtEnd
		pathLabel.TextColor3 = COLORS.muted
		pathLabel.Text = entry.path
		pathLabel.Parent = row

		logRowsByRaw[entry.raw] = row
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
			if instance.Parent.Name:lower():find("_junkyard", 1, true) then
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

	if carsFolder then
		for _, child in ipairs(carsFolder:GetChildren()) do
			if child:IsA("Model") and child.Name:lower():find("^junkyard_") then
				table.insert(found, child)
			end
		end
	end

	table.sort(found, function(a, b)
		return a.Name:lower() < b.Name:lower()
	end)

	local rawNames = {}
	for _, model in ipairs(found) do
		table.insert(rawNames, model.Name)
	end

	local currentRaw = {}
	for _, entry in ipairs(cars) do
		table.insert(currentRaw, entry.raw)
	end

	-- Build the unique car-name list
	local seen = {}
	local newCars = {}
	for _, model in ipairs(found) do
		local display = carName(model.Name)
		local key = display:lower()
		if not seen[key] then
			seen[key] = true
			table.insert(newCars, { model = model, raw = model.Name, name = display })
		end
	end

	table.sort(newCars, function(a, b)
		return a.name:lower() < b.name:lower()
	end)

	local newCarsRaw = {}
	for _, entry in ipairs(newCars) do
		table.insert(newCarsRaw, entry.raw)
	end

	local newLog = {}
	for _, model in ipairs(found) do
		table.insert(newLog, {
			raw = model.Name,
			name = carName(model.Name),
			path = displayPath(model),
		})
	end

	if not sameModels(newCarsRaw, currentRaw) then
		cars = newCars
		rebuildCarsRows()
	end

	if not sameModels(rawNames, (function()
		local t = {}
		for _, e in ipairs(allModels) do
			table.insert(t, e.raw)
		end
		return t
	end)()) then
		allModels = newLog
		rebuildLogRows()
	end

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

local function setTab(tab)
	activeTab = tab
	local carsActive = tab == "cars"

	carsPage.Visible = carsActive
	logPage.Visible = not carsActive

	if carsActive then
		carsTab.BackgroundColor3 = COLORS.accent
		carsTab.TextColor3 = Color3.fromRGB(255, 255, 255)
		logTab.BackgroundColor3 = COLORS.surface
		logTab.TextColor3 = COLORS.muted
	else
		carsTab.BackgroundColor3 = COLORS.surface
		carsTab.TextColor3 = COLORS.muted
		logTab.BackgroundColor3 = COLORS.accent
		logTab.TextColor3 = Color3.fromRGB(255, 255, 255)
	end
end

local function showTextOverlay(text)
	local overlay = Instance.new("Frame")
	overlay.Name = "CopyOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0.2
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 20
	overlay.Parent = window

	local box = Instance.new("TextBox")
	box.Position = UDim2.fromOffset(10, 10)
	box.Size = UDim2.new(1, -20, 1, -74)
	box.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
	box.BorderSizePixel = 0
	box.TextColor3 = COLORS.text
	box.Font = Enum.Font.Code
	box.TextSize = 11
	box.TextWrapped = true
	box.MultiLine = true
	box.ClearTextOnFocus = false
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextYAlignment = Enum.TextYAlignment.Top
	box.Text = text
	box.ZIndex = 21
	box.Parent = overlay

	local boxCorner = Instance.new("UICorner")
	boxCorner.CornerRadius = UDim.new(0, 8)
	boxCorner.Parent = box

	local hint = Instance.new("TextLabel")
	hint.AnchorPoint = Vector2.new(0.5, 0.5)
	hint.Position = UDim2.new(0.5, 0, 1, -52)
	hint.Size = UDim2.new(1, -20, 0, 14)
	hint.BackgroundTransparency = 1
	hint.Font = Enum.Font.Gotham
	hint.TextSize = 10
	hint.TextColor3 = COLORS.muted
	hint.Text = "Click the text, Ctrl+A, then Ctrl+C"
	hint.ZIndex = 21
	hint.Parent = overlay

	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(0.5, 0, 1, -26)
	close.Size = UDim2.new(0.4, 0, 0, 26)
	close.BackgroundColor3 = COLORS.surface
	close.BorderSizePixel = 0
	close.AutoButtonColor = false
	close.Font = Enum.Font.GothamBold
	close.TextSize = 12
	close.TextColor3 = COLORS.text
	close.Text = "Close"
	close.ZIndex = 21
	close.Parent = overlay

	local closeCorner = Instance.new("UICorner")
	closeCorner.CornerRadius = UDim.new(0, 7)
	closeCorner.Parent = close

	close.MouseButton1Click:Connect(function()
		overlay:Destroy()
	end)
end

local function copyText(text, button, defaultLabel)
	local ok = pcall(function()
		setclipboard(text)
	end)

	if ok then
		button.Text = "Copied"
		task.delay(1.2, function()
			button.Text = defaultLabel
		end)
	else
		showTextOverlay(text)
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
	local model = nil
	if part and not part:IsA("Terrain") then
		model = part:FindFirstAncestorOfClass("Model") or part
	end

	local character = player.Character
	if model and character and (model == character or model:IsDescendantOf(character)) then
		model = nil
	end

	local raw = model and model.Name or nil
	if raw == lastHoverName then
		return
	end
	lastHoverName = raw

	if not model then
		hoverLabel.Text = "Hovering: —"
		hoverLabel.TextColor3 = COLORS.muted
		applyRowHover(nil)
		hoverHighlight.Enabled = false
		hoverHighlight.Adornee = nil
		return
	end

	local isCar = carsByRaw[raw] ~= nil

	if isCar then
		hoverLabel.Text = "Hovering: " .. carName(raw)
		hoverLabel.TextColor3 = COLORS.accent
		hoverHighlight.Adornee = model
		hoverHighlight.Enabled = true
	else
		hoverLabel.Text = "Hovering: " .. raw
		hoverLabel.TextColor3 = COLORS.text
		hoverHighlight.Enabled = false
		hoverHighlight.Adornee = nil
	end

	applyRowHover(isCar and raw or nil)
end)

-- Hover styles
local function addHover(button, normal, hover, normalText, hoverText)
	button.MouseEnter:Connect(function()
		button.BackgroundColor3 = hover
		if hoverText then
			button.TextColor3 = hoverText
		end
	end)
	button.MouseLeave:Connect(function()
		button.BackgroundColor3 = normal
		if normalText then
			button.TextColor3 = normalText
		end
	end)
end

addHover(minimizeButton, COLORS.surface, COLORS.surfaceHover, COLORS.muted, COLORS.text)
addHover(closeButton, COLORS.surface, COLORS.danger, COLORS.muted, Color3.fromRGB(255, 255, 255))
addHover(openButton, COLORS.accent, COLORS.accentHover)
addHover(copyListButton, COLORS.surface, COLORS.surfaceHover)
addHover(copyLuaButton, COLORS.surface, COLORS.surfaceHover)

carsTab.MouseEnter:Connect(function()
	if activeTab ~= "cars" then
		carsTab.BackgroundColor3 = COLORS.surfaceHover
	end
end)

carsTab.MouseLeave:Connect(function()
	if activeTab ~= "cars" then
		carsTab.BackgroundColor3 = COLORS.surface
	end
end)

logTab.MouseEnter:Connect(function()
	if activeTab ~= "log" then
		logTab.BackgroundColor3 = COLORS.surfaceHover
	end
end)

logTab.MouseLeave:Connect(function()
	if activeTab ~= "log" then
		logTab.BackgroundColor3 = COLORS.surface
	end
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

carsTab.MouseButton1Click:Connect(function()
	setTab("cars")
end)

logTab.MouseButton1Click:Connect(function()
	setTab("log")
end)

copyListButton.MouseButton1Click:Connect(function()
	if #allModels == 0 then
		return
	end

	local lines = {}
	for _, entry in ipairs(allModels) do
		table.insert(lines, entry.name .. " | " .. entry.path)
	end

	copyText(table.concat(lines, "\n"), copyListButton, "Copy list")
end)

copyLuaButton.MouseButton1Click:Connect(function()
	if #cars == 0 then
		return
	end

	local lines = { "local JUNKYARD_CARS = {" }
	for _, entry in ipairs(cars) do
		table.insert(lines, '\t"' .. entry.name .. '",')
	end
	table.insert(lines, "}")

	copyText(table.concat(lines, "\n"), copyLuaButton, "Copy Lua")
end)

-- Initial state
setTab("cars")
scanCars()
updateCounts()

task.spawn(function()
	while true do
		task.wait(2)
		if not gui.Parent then
			break
		end
		scanCars()
	end
end)

gui.Parent = playerGui