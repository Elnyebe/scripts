-- LocalScript
-- Location: StarterPlayer > StarterPlayerScripts
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local WINDOW_WIDTH = 360
local CLOSED_HEIGHT = 124
local OPEN_HEIGHT = 302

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

-- Subtitle
local subtitle = Instance.new("TextLabel")
subtitle.Text = "Current players"
subtitle.Position = UDim2.fromOffset(18, 46)
subtitle.Size = UDim2.new(0, 200, 0, 16)
subtitle.BackgroundTransparency = 1
subtitle.Font = Enum.Font.Gotham
subtitle.TextSize = 13
subtitle.TextXAlignment = Enum.TextXAlignment.Left
subtitle.TextColor3 = COLORS.muted
subtitle.Parent = window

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

-- Dropdown button
local dropdownButton = Instance.new("TextButton")
dropdownButton.Name = "DropdownButton"
dropdownButton.Text = ""
dropdownButton.Position = UDim2.fromOffset(18, 68)
dropdownButton.Size = UDim2.fromOffset(WINDOW_WIDTH - 36, 40)
dropdownButton.BackgroundColor3 = COLORS.surface
dropdownButton.BorderSizePixel = 0
dropdownButton.AutoButtonColor = false
dropdownButton.Parent = window

local dropdownCorner = Instance.new("UICorner")
dropdownCorner.CornerRadius = UDim.new(0, 10)
dropdownCorner.Parent = dropdownButton

local dropdownStroke = Instance.new("UIStroke")
dropdownStroke.Color = Color3.fromRGB(80, 80, 94)
dropdownStroke.Thickness = 1
dropdownStroke.Transparency = 0.5
dropdownStroke.Parent = dropdownButton

local selectedLabel = Instance.new("TextLabel")
selectedLabel.Name = "SelectedLabel"
selectedLabel.Text = "Select a player…"
selectedLabel.Position = UDim2.fromOffset(14, 0)
selectedLabel.Size = UDim2.new(1, -52, 1, 0)
selectedLabel.BackgroundTransparency = 1
selectedLabel.Font = Enum.Font.GothamMedium
selectedLabel.TextSize = 15
selectedLabel.TextXAlignment = Enum.TextXAlignment.Left
selectedLabel.TextTruncate = Enum.TextTruncate.AtEnd
selectedLabel.TextColor3 = COLORS.muted
selectedLabel.Parent = dropdownButton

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
chevron.Parent = dropdownButton

-- Player list
local listFrame = Instance.new("ScrollingFrame")
listFrame.Name = "PlayerList"
listFrame.Position = UDim2.fromOffset(18, 116)
listFrame.Size = UDim2.fromOffset(WINDOW_WIDTH - 36, 170)
listFrame.BackgroundColor3 = COLORS.list
listFrame.BorderSizePixel = 0
listFrame.ScrollBarThickness = 4
listFrame.ScrollBarImageColor3 = Color3.fromRGB(90, 90, 105)
listFrame.CanvasSize = UDim2.new()
listFrame.Visible = false
listFrame.Parent = window

local listCorner = Instance.new("UICorner")
listCorner.CornerRadius = UDim.new(0, 10)
listCorner.Parent = listFrame

local listPadding = Instance.new("UIPadding")
listPadding.PaddingTop = UDim.new(0, 6)
listPadding.PaddingBottom = UDim.new(0, 6)
listPadding.PaddingLeft = UDim.new(0, 6)
listPadding.PaddingRight = UDim.new(0, 6)
listPadding.Parent = listFrame

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 4)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = listFrame

listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	listFrame.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y + 12)
end)

-- State
local selectedPlayer = nil
local isOpen = false
local sizeTween = nil

local function setOpen(open)
	if isOpen == open then
		return
	end
	isOpen = open
	chevron.Text = open and "▲" or "▼"
	listFrame.Visible = open

	if sizeTween then
		sizeTween:Cancel()
	end
	sizeTween = TweenService:Create(
		window,
		TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = UDim2.fromOffset(WINDOW_WIDTH, open and OPEN_HEIGHT or CLOSED_HEIGHT) }
	)
	sizeTween:Play()
end

-- Rows
local makeRow
local refreshList

makeRow = function(plr, order)
	local isSelected = (plr == selectedPlayer)
	local displayName = plr.DisplayName .. (plr == player and "  (you)" or "")

	local row = Instance.new("TextButton")
	row.Name = plr.Name
	row.LayoutOrder = order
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
	row.Text = displayName
	row.Parent = listFrame

	local rowCorner = Instance.new("UICorner")
	rowCorner.CornerRadius = UDim.new(0, 8)
	rowCorner.Parent = row

	local rowPadding = Instance.new("UIPadding")
	rowPadding.PaddingLeft = UDim.new(0, 12)
	rowPadding.PaddingRight = UDim.new(0, 12)
	rowPadding.Parent = row

	row.MouseEnter:Connect(function()
		if selectedPlayer ~= plr then
			row.BackgroundColor3 = COLORS.surfaceHover
			row.BackgroundTransparency = 0
		end
	end)

	row.MouseLeave:Connect(function()
		if selectedPlayer ~= plr then
			row.BackgroundColor3 = COLORS.surface
			row.BackgroundTransparency = 0.15
		end
	end)

	row.MouseButton1Click:Connect(function()
		selectedPlayer = plr
		selectedLabel.Text = displayName
		selectedLabel.TextColor3 = COLORS.text
		setOpen(false)
		task.defer(refreshList)
	end)
end

refreshList = function()
	for _, child in ipairs(listFrame:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	local players = Players:GetPlayers()
	table.sort(players, function(a, b)
		return a.Name:lower() < b.Name:lower()
	end)

	for index, plr in ipairs(players) do
		makeRow(plr, index)
	end
end

-- Hover styling
dropdownButton.MouseEnter:Connect(function()
	dropdownButton.BackgroundColor3 = COLORS.surfaceHover
end)

dropdownButton.MouseLeave:Connect(function()
	dropdownButton.BackgroundColor3 = COLORS.surface
end)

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
dropdownButton.MouseButton1Click:Connect(function()
	setOpen(not isOpen)
end)

closeButton.MouseButton1Click:Connect(function()
	gui:Destroy()
	script.Disabled = true
end)

Players.PlayerAdded:Connect(function()
	refreshList()
end)

Players.ChildRemoved:Connect(function(child)
	if not child:IsA("Player") then
		return
	end
	if child == selectedPlayer then
		selectedPlayer = nil
		selectedLabel.Text = "Select a player…"
		selectedLabel.TextColor3 = COLORS.muted
	end
	refreshList()
end)

refreshList()
gui.Parent = playerGui