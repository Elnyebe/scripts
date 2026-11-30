-- LocalScript
-- Location: StarterPlayer > StarterPlayerScripts
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local WINDOW_WIDTH = 360
local CLOSED_HEIGHT = 222
local OPEN_HEIGHT = 388

local COLORS = {
	accent = Color3.fromRGB(90, 120, 255),
	windowTop = Color3.fromRGB(34, 34, 40),
	windowBottom = Color3.fromRGB(20, 20, 24),
	text = Color3.fromRGB(240, 240, 245),
	muted = Color3.fromRGB(150, 150, 162),
	surface = Color3.fromRGB(42, 42, 50),
	surfaceHover = Color3.fromRGB(58, 58, 70),
	list = Color3.fromRGB(30, 30, 36),
	danger = Color3.fromRGB(220, 60, 60),
}

-- Cars: any model whose name starts with this is included automatically.
local CAR_PREFIX = "Junkyard_"

-- Extra keywords that also count as cars (optional).
local CAR_KEYWORDS = {
	"car", "vehicle", "truck", "bus", "van", "suv", "sedan", "coupe", "convertible",
	"bike", "motorcycle", "motorbike", "scooter", "boat", "ship", "plane", "airplane",
	"seaplane", "aircraft", "helicopter", "jet", "tank", "trailer", "ambulance", "taxi",
	"limo", "kart", "atv", "snowmobile", "racecar", "sportscar",
}

local BUILDING_KEYWORDS = {
	"building", "house", "home", "shop", "store", "tower", "office", "apartment",
	"condo", "factory", "warehouse", "garage", "bank", "hotel", "motel", "restaurant",
	"cafe", "school", "hospital", "church", "chapel", "mall", "market", "museum",
	"library", "station", "airport", "hangar", "barn", "shed", "cabin", "castle",
	"fort", "temple", "arena", "stadium", "skyscraper", "diner", "parking", "bridge",
	"pier", "lighthouse", "gas", "gasstation",
}

-- Matches whole words, so "Car01" matches but "Carpet" doesn't.
local function matchesKeywords(name, keywords)
	local lower = name:lower()
	for _, keyword in ipairs(keywords) do
		if lower:find("%f[%a]" .. keyword .. "s?%f[%A]") then
			return true
		end
	end
	return false
end

local function matchesCategory(name, keywords, prefix)
	if prefix and name:lower():sub(1, #prefix) == prefix:lower() then
		return true
	end
	return matchesKeywords(name, keywords)
end

-- Skips sub-models when the parent already matches (fewer duplicates).
local function hasMatchingModelAncestor(model, keywords, prefix)
	local ancestor = model.Parent
	while ancestor and ancestor ~= workspace do
		if ancestor:IsA("Model") and matchesCategory(ancestor.Name, keywords, prefix) then
			return true
		end
		ancestor = ancestor.Parent
	end
	return false
end

local function findModels(keywords, prefix)
	local found = {}
	for _, instance in ipairs(workspace:GetDescendants()) do
		if instance:IsA("Model")
			and matchesCategory(instance.Name, keywords, prefix)
			and not hasMatchingModelAncestor(instance, keywords, prefix) then
			table.insert(found, instance)
		end
	end
	table.sort(found, function(a, b)
		return a.Name:lower() < b.Name:lower()
	end)
	return found
end

-- Root GUI
local gui = Instance.new("ScreenGui")
gui.Name = "HelloGui"
gui.ResetOnSpawn = false

-- Window
local window = Instance.new("Frame")
window.Name = "Window"
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.Position = UDim2.fromScale(0.5, 0.5)
window.Size = UDim2.fromOffset(WINDOW_WIDTH, CLOSED_HEIGHT)
window.BackgroundColor3 = COLORS.windowBottom
window.BorderSizePixel = 0
window.ClipsDescendants = true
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

-- Title
local title = Instance.new("TextLabel")
title.Text = "Hello"
title.Position = UDim2.fromOffset(18, 14)
title.Size = UDim2.new(0, 200, 0, 28)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 26
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = COLORS.text
title.Parent = window

-- Copy button
local copyButton = Instance.new("TextButton")
copyButton.Name = "CopyButton"
copyButton.Text = "Copy"
copyButton.AnchorPoint = Vector2.new(1, 0)
copyButton.Position = UDim2.new(1, -50, 0, 12)
copyButton.Size = UDim2.fromOffset(58, 30)
copyButton.BackgroundColor3 = COLORS.surface
copyButton.BorderSizePixel = 0
copyButton.AutoButtonColor = false
copyButton.Font = Enum.Font.GothamBold
copyButton.TextSize = 13
copyButton.TextColor3 = COLORS.text
copyButton.Visible = false
copyButton.Parent = window

local copyCorner = Instance.new("UICorner")
copyCorner.CornerRadius = UDim.new(0, 8)
copyCorner.Parent = copyButton

local copyStroke = Instance.new("UIStroke")
copyStroke.Color = Color3.fromRGB(80, 80, 94)
copyStroke.Thickness = 1
copyStroke.Transparency = 0.5
copyStroke.Parent = copyButton

-- Close button
local closeButton = Instance.new("TextButton")
closeButton.Name = "CloseButton"
closeButton.Text = "✕"
closeButton.AnchorPoint = Vector2.new(1, 0)
closeButton.Position = UDim2.new(1, -12, 0, 12)
closeButton.Size = UDim2.fromOffset(30, 30)
closeButton.BackgroundColor3 = Color3.fromRGB(45, 45, 54)
closeButton.BackgroundTransparency = 0.35
closeButton.BorderSizePixel = 0
closeButton.AutoButtonColor = false
closeButton.Font = Enum.Font.GothamBold
closeButton.TextSize = 15
closeButton.TextColor3 = Color3.fromRGB(200, 200, 210)
closeButton.Parent = window

local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 8)
closeCorner.Parent = closeButton

-- Section labels
local function createSectionLabel(text, y)
	local label = Instance.new("TextLabel")
	label.Text = text
	label.Position = UDim2.fromOffset(18, y)
	label.Size = UDim2.new(0, 200, 0, 12)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 12
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = COLORS.muted
	label.Parent = window
	return label
end

local playersSection = createSectionLabel("Players", 46)
local carsSection = createSectionLabel("Cars", 104)
local buildingsSection = createSectionLabel("Buildings", 162)

-- Dropdown factory
local function createDropdown(name, y, placeholder)
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = ""
	button.Position = UDim2.fromOffset(18, y)
	button.Size = UDim2.fromOffset(WINDOW_WIDTH - 36, 36)
	button.BackgroundColor3 = COLORS.surface
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Parent = window

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(80, 80, 94)
	stroke.Thickness = 1
	stroke.Transparency = 0.5
	stroke.Parent = button

	local label = Instance.new("TextLabel")
	label.Name = "SelectedLabel"
	label.Text = placeholder
	label.Position = UDim2.fromOffset(14, 0)
	label.Size = UDim2.new(1, -52, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 15
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.TextColor3 = COLORS.muted
	label.Parent = button

	local chevron = Instance.new("TextLabel")
	chevron.Name = "Chevron"
	chevron.Text = "▼"
	chevron.AnchorPoint = Vector2.new(1, 0.5)
	chevron.Position = UDim2.new(1, -12, 0.5, 0)
	chevron.Size = UDim2.fromOffset(20, 20)
	chevron.BackgroundTransparency = 1
	chevron.Font = Enum.Font.GothamBold
	chevron.TextSize = 11
	chevron.TextColor3 = COLORS.muted
	chevron.Parent = button

	button.MouseEnter:Connect(function()
		button.BackgroundColor3 = COLORS.surfaceHover
	end)

	button.MouseLeave:Connect(function()
		button.BackgroundColor3 = COLORS.surface
	end)

	return button, label, chevron, stroke
end

local playersButton, playersSelectedLabel, playersChevron, playersStroke =
	createDropdown("PlayersDropdown", 62, "Select a player…")

local carsButton, carsSelectedLabel, carsChevron, carsStroke =
	createDropdown("CarsDropdown", 120, "Select a car…")

local buildingsButton, buildingsSelectedLabel, buildingsChevron, buildingsStroke =
	createDropdown("BuildingsDropdown", 178, "Select a building…")

-- Shared list panel
local panel = Instance.new("ScrollingFrame")
panel.Name = "Panel"
panel.Position = UDim2.fromOffset(18, 222)
panel.Size = UDim2.fromOffset(WINDOW_WIDTH - 36, 150)
panel.BackgroundColor3 = COLORS.list
panel.BorderSizePixel = 0
panel.ScrollBarThickness = 4
panel.ScrollBarImageColor3 = Color3.fromRGB(90, 90, 105)
panel.CanvasSize = UDim2.new()
panel.Visible = false
panel.Parent = window

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 10)
panelCorner.Parent = panel

local panelPadding = Instance.new("UIPadding")
panelPadding.PaddingTop = UDim.new(0, 6)
panelPadding.PaddingBottom = UDim.new(0, 6)
panelPadding.PaddingLeft = UDim.new(0, 6)
panelPadding.PaddingRight = UDim.new(0, 6)
panelPadding.Parent = panel

local panelLayout = Instance.new("UIListLayout")
panelLayout.Padding = UDim.new(0, 4)
panelLayout.SortOrder = Enum.SortOrder.LayoutOrder
panelLayout.Parent = panel

panelLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	panel.CanvasSize = UDim2.new(0, 0, 0, panelLayout.AbsoluteContentSize.Y + 12)
end)

-- State
local selectedPlayer = nil
local selectedCar = nil
local selectedBuilding = nil
local activeCategory = nil
local isOpen = false
local sizeTween = nil
local rowOrder = 0
local currentItems = {}

local function setButtonActive(stroke, active)
	if active then
		stroke.Color = COLORS.accent
		stroke.Transparency = 0.1
	else
		stroke.Color = Color3.fromRGB(80, 80, 94)
		stroke.Transparency = 0.5
	end
end

local function closePanel()
	if not isOpen then
		return
	end

	isOpen = false
	activeCategory = nil
	panel.Visible = false
	copyButton.Visible = false

	playersChevron.Text = "▼"
	carsChevron.Text = "▼"
	buildingsChevron.Text = "▼"
	playersChevron.TextColor3 = COLORS.muted
	carsChevron.TextColor3 = COLORS.muted
	buildingsChevron.TextColor3 = COLORS.muted
	setButtonActive(playersStroke, false)
	setButtonActive(carsStroke, false)
	setButtonActive(buildingsStroke, false)

	if sizeTween then
		sizeTween:Cancel()
	end
	sizeTween = TweenService:Create(
		window,
		TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = UDim2.fromOffset(WINDOW_WIDTH, CLOSED_HEIGHT) }
	)
	sizeTween:Play()
end

local function addEmptyRow(text)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 34)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.TextSize = 14
	label.TextColor3 = COLORS.muted
	label.Text = text
	label.Parent = panel
end

local function addRow(text, isSelected, onClick)
	rowOrder = rowOrder + 1

	local row = Instance.new("TextButton")
	row.LayoutOrder = rowOrder
	row.Size = UDim2.new(1, 0, 0, 34)
	row.BackgroundColor3 = isSelected and COLORS.accent or COLORS.surface
	row.BackgroundTransparency = isSelected and 0 or 0.15
	row.BorderSizePixel = 0
	row.AutoButtonColor = false
	row.Font = Enum.Font.Gotham
	row.TextSize = 15
	row.TextColor3 = COLORS.text
	row.TextXAlignment = Enum.TextXAlignment.Left
	row.TextTruncate = Enum.TextTruncate.AtEnd
	row.Text = text
	row.Parent = panel

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = row

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = row

	row.MouseEnter:Connect(function()
		if not isSelected then
			row.BackgroundColor3 = COLORS.surfaceHover
			row.BackgroundTransparency = 0
		end
	end)

	row.MouseLeave:Connect(function()
		if not isSelected then
			row.BackgroundColor3 = COLORS.surface
			row.BackgroundTransparency = 0.15
		end
	end)

	row.MouseButton1Click:Connect(function()
		onClick()
		closePanel()
	end)
end

local function refreshPanel()
	for _, child in ipairs(panel:GetChildren()) do
		if child:IsA("TextButton") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	rowOrder = 0
	currentItems = {}

	if activeCategory == "players" then
		local players = Players:GetPlayers()
		table.sort(players, function(a, b)
			return a.Name:lower() < b.Name:lower()
		end)
		playersSection.Text = "Players (" .. #players .. ")"

		for _, plr in ipairs(players) do
			local text = plr.DisplayName .. (plr == player and "  (you)" or "")
			table.insert(currentItems, text)
			addRow(text, plr == selectedPlayer, function()
				selectedPlayer = plr
				playersSelectedLabel.Text = text
				playersSelectedLabel.TextColor3 = COLORS.text
			end)
		end
	elseif activeCategory == "cars" then
		local cars = findModels(CAR_KEYWORDS, CAR_PREFIX)
		carsSection.Text = "Cars (" .. #cars .. ")"

		if #cars == 0 then
			addEmptyRow("No cars found — check the prefix/keyword list.")
		end

		for _, model in ipairs(cars) do
			table.insert(currentItems, model.Name)
			addRow(model.Name, model == selectedCar, function()
				selectedCar = model
				carsSelectedLabel.Text = model.Name
				carsSelectedLabel.TextColor3 = COLORS.text
			end)
		end
	elseif activeCategory == "buildings" then
		local buildings = findModels(BUILDING_KEYWORDS)
		buildingsSection.Text = "Buildings (" .. #buildings .. ")"

		if #buildings == 0 then
			addEmptyRow("No buildings found — check the keyword list.")
		end

		for _, model in ipairs(buildings) do
			table.insert(currentItems, model.Name)
			addRow(model.Name, model == selectedBuilding, function()
				selectedBuilding = model
				buildingsSelectedLabel.Text = model.Name
				buildingsSelectedLabel.TextColor3 = COLORS.text
			end)
		end
	end
end

local function toggleCategory(category)
	if isOpen and activeCategory == category then
		closePanel()
		return
	end

	activeCategory = category
	panel.Visible = true
	copyButton.Visible = true
	refreshPanel()

	playersChevron.Text = (category == "players") and "▲" or "▼"
	carsChevron.Text = (category == "cars") and "▲" or "▼"
	buildingsChevron.Text = (category == "buildings") and "▲" or "▼"
	playersChevron.TextColor3 = (category == "players") and COLORS.accent or COLORS.muted
	carsChevron.TextColor3 = (category == "cars") and COLORS.accent or COLORS.muted
	buildingsChevron.TextColor3 = (category == "buildings") and COLORS.accent or COLORS.muted
	setButtonActive(playersStroke, category == "players")
	setButtonActive(carsStroke, category == "cars")
	setButtonActive(buildingsStroke, category == "buildings")

	if not isOpen then
		isOpen = true
		if sizeTween then
			sizeTween:Cancel()
		end
		sizeTween = TweenService:Create(
			window,
			TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromOffset(WINDOW_WIDTH, OPEN_HEIGHT) }
		)
		sizeTween:Play()
	end
end

-- Fallback when setclipboard isn't available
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
	box.Position = UDim2.fromOffset(12, 12)
	box.Size = UDim2.new(1, -24, 1, -86)
	box.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
	box.BorderSizePixel = 0
	box.TextColor3 = COLORS.text
	box.Font = Enum.Font.Code
	box.TextSize = 13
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
	hint.Position = UDim2.new(0.5, 0, 1, -62)
	hint.Size = UDim2.new(1, -24, 0, 16)
	hint.BackgroundTransparency = 1
	hint.Font = Enum.Font.Gotham
	hint.TextSize = 12
	hint.TextColor3 = COLORS.muted
	hint.Text = "Click the text, press Ctrl+A, then Ctrl+C"
	hint.ZIndex = 21
	hint.Parent = overlay

	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(0.5, 0, 1, -30)
	close.Size = UDim2.new(0.4, 0, 0, 30)
	close.BackgroundColor3 = COLORS.surface
	close.BorderSizePixel = 0
	close.AutoButtonColor = false
	close.Font = Enum.Font.GothamBold
	close.TextSize = 14
	close.TextColor3 = COLORS.text
	close.Text = "Close"
	close.ZIndex = 21
	close.Parent = overlay

	local closeCorner = Instance.new("UICorner")
	closeCorner.CornerRadius = UDim.new(0, 8)
	closeCorner.Parent = close

	close.MouseButton1Click:Connect(function()
		overlay:Destroy()
	end)
end

-- Copy behavior
copyButton.MouseEnter:Connect(function()
	copyButton.BackgroundColor3 = COLORS.surfaceHover
end)

copyButton.MouseLeave:Connect(function()
	copyButton.BackgroundColor3 = COLORS.surface
end)

copyButton.MouseButton1Click:Connect(function()
	local text = table.concat(currentItems, "\n")
	if text == "" then
		return
	end

	local success = pcall(function()
		setclipboard(text)
	end)

	if success then
		copyButton.Text = "Copied"
		task.delay(1.2, function()
			copyButton.Text = "Copy"
		end)
	else
		showTextOverlay(text)
	end
end)

-- Hover styling for close button
closeButton.MouseEnter:Connect(function()
	closeButton.BackgroundColor3 = COLORS.danger
	closeButton.BackgroundTransparency = 0
	closeButton.TextColor3 = Color3.fromRGB(255, 255, 255)
end)

closeButton.MouseLeave:Connect(function()
	closeButton.BackgroundColor3 = Color3.fromRGB(45, 45, 54)
	closeButton.BackgroundTransparency = 0.35
	closeButton.TextColor3 = Color3.fromRGB(200, 200, 210)
end)

-- Events
playersButton.MouseButton1Click:Connect(function()
	toggleCategory("players")
end)

carsButton.MouseButton1Click:Connect(function()
	toggleCategory("cars")
end)

buildingsButton.MouseButton1Click:Connect(function()
	toggleCategory("buildings")
end)

closeButton.MouseButton1Click:Connect(function()
	gui:Destroy()
	script:Disable()
end)

Players.PlayerAdded:Connect(function()
	playersSection.Text = "Players (" .. #Players:GetPlayers() .. ")"
	if activeCategory == "players" then
		refreshPanel()
	end
end)

Players.ChildRemoved:Connect(function(child)
	if not child:IsA("Player") then
		return
	end

	if child == selectedPlayer then
		selectedPlayer = nil
		playersSelectedLabel.Text = "Select a player…"
		playersSelectedLabel.TextColor3 = COLORS.muted
	end

	playersSection.Text = "Players (" .. #Players:GetPlayers() .. ")"
	if activeCategory == "players" then
		refreshPanel()
	end
end)

-- Initial counts
playersSection.Text = "Players (" .. #Players:GetPlayers() .. ")"
carsSection.Text = "Cars (" .. #findModels(CAR_KEYWORDS, CAR_PREFIX) .. ")"
buildingsSection.Text = "Buildings (" .. #findModels(BUILDING_KEYWORDS) .. ")"

gui.Parent = playerGui