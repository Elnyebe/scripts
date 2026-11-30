-- LocalScript
-- Location: StarterPlayer > StarterPlayerScripts
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local WINDOW_WIDTH = 360
local CLOSED_HEIGHT = 178
local OPEN_HEIGHT = 364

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
local playersSection = Instance.new("TextLabel")
playersSection.Text = "Players"
playersSection.Position = UDim2.fromOffset(18, 46)
playersSection.Size = UDim2.new(0, 200, 0, 14)
playersSection.BackgroundTransparency = 1
playersSection.Font = Enum.Font.GothamMedium
playersSection.TextSize = 12
playersSection.TextXAlignment = Enum.TextXAlignment.Left
playersSection.TextColor3 = COLORS.muted
playersSection.Parent = window

local modelsSection = Instance.new("TextLabel")
modelsSection.Text = "Models"
modelsSection.Position = UDim2.fromOffset(18, 112)
modelsSection.Size = UDim2.new(0, 200, 0, 14)
modelsSection.BackgroundTransparency = 1
modelsSection.Font = Enum.Font.GothamMedium
modelsSection.TextSize = 12
modelsSection.TextXAlignment = Enum.TextXAlignment.Left
modelsSection.TextColor3 = COLORS.muted
modelsSection.Parent = window

-- Dropdown factory
local function createDropdown(name, y, placeholder)
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = ""
	button.Position = UDim2.fromOffset(18, y)
	button.Size = UDim2.fromOffset(WINDOW_WIDTH - 36, 40)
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
	createDropdown("PlayersDropdown", 64, "Select a player…")

local modelsButton, modelsSelectedLabel, modelsChevron, modelsStroke =
	createDropdown("ModelsDropdown", 130, "Select a model…")

-- Shared list panel
local panel = Instance.new("ScrollingFrame")
panel.Name = "Panel"
panel.Position = UDim2.fromOffset(18, 178)
panel.Size = UDim2.fromOffset(WINDOW_WIDTH - 36, 170)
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
local selectedModel = nil
local activeCategory = nil
local isOpen = false
local sizeTween = nil
local rowOrder = 0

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

	playersChevron.Text = "▼"
	modelsChevron.Text = "▼"
	playersChevron.TextColor3 = COLORS.muted
	modelsChevron.TextColor3 = COLORS.muted
	setButtonActive(playersStroke, false)
	setButtonActive(modelsStroke, false)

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
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	rowOrder = 0

	if activeCategory == "players" then
		local players = Players:GetPlayers()
		table.sort(players, function(a, b)
			return a.Name:lower() < b.Name:lower()
		end)

		for _, plr in ipairs(players) do
			local text = plr.DisplayName .. (plr == player and "  (you)" or "")
			addRow(text, plr == selectedPlayer, function()
				selectedPlayer = plr
				playersSelectedLabel.Text = text
				playersSelectedLabel.TextColor3 = COLORS.text
			end)
		end
	elseif activeCategory == "models" then
		local models = {}
		for _, instance in ipairs(workspace:GetDescendants()) do
			if instance:IsA("Model") then
				table.insert(models, instance)
			end
		end

		table.sort(models, function(a, b)
			return a:GetFullName():lower() < b:GetFullName():lower()
		end)

		for _, model in ipairs(models) do
			local text = model:GetFullName()
			addRow(text, model == selectedModel, function()
				selectedModel = model
				modelsSelectedLabel.Text = text
				modelsSelectedLabel.TextColor3 = COLORS.text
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
	refreshPanel()

	playersChevron.Text = (category == "players") and "▲" or "▼"
	modelsChevron.Text = (category == "models") and "▲" or "▼"
	playersChevron.TextColor3 = (category == "players") and COLORS.accent or COLORS.muted
	modelsChevron.TextColor3 = (category == "models") and COLORS.accent or COLORS.muted
	setButtonActive(playersStroke, category == "players")
	setButtonActive(modelsStroke, category == "models")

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

modelsButton.MouseButton1Click:Connect(function()
	toggleCategory("models")
end)

closeButton.MouseButton1Click:Connect(function()
	gui:Destroy()
	script.Disabled = true
end)

Players.PlayerAdded:Connect(function()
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

	if activeCategory == "players" then
		refreshPanel()
	end
end)

gui.Parent = playerGui