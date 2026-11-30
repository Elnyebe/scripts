local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

local colors = {
	background = Color3.fromRGB(17, 24, 39),
	panel = Color3.fromRGB(31, 41, 55),
	row = Color3.fromRGB(45, 55, 72),
	text = Color3.fromRGB(243, 244, 246),
	muted = Color3.fromRGB(156, 163, 175),
	accent = Color3.fromRGB(59, 130, 246),
}

local gui = Instance.new("ScreenGui")
gui.Name = "ModelDirectoryGui"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(560, 430)
panel.BackgroundColor3 = colors.background
panel.Parent = gui

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 12)
panelCorner.Parent = panel

local panelStroke = Instance.new("UIStroke")
panelStroke.Color = Color3.fromRGB(55, 65, 81)
panelStroke.Thickness = 1
panelStroke.Parent = panel

local title = Instance.new("TextLabel")
title.Name = "Title"
title.Position = UDim2.fromOffset(24, 16)
title.Size = UDim2.new(1, -90, 0, 28)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.Text = "Model Directory"
title.TextColor3 = colors.text
title.TextSize = 20
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = panel

local subtitle = Instance.new("TextLabel")
subtitle.Position = UDim2.fromOffset(24, 44)
subtitle.Size = UDim2.new(1, -90, 0, 20)
subtitle.BackgroundTransparency = 1
subtitle.Font = Enum.Font.Gotham
subtitle.Text = "Models currently in Workspace"
subtitle.TextColor3 = colors.muted
subtitle.TextSize = 13
subtitle.TextXAlignment = Enum.TextXAlignment.Left
subtitle.Parent = panel

local closeButton = Instance.new("TextButton")
closeButton.Name = "CloseButton"
closeButton.Position = UDim2.new(1, -54, 0, 18)
closeButton.Size = UDim2.fromOffset(32, 32)
closeButton.BackgroundColor3 = colors.panel
closeButton.Font = Enum.Font.GothamMedium
closeButton.Text = "X"
closeButton.TextColor3 = colors.muted
closeButton.TextSize = 14
closeButton.AutoButtonColor = true
closeButton.Parent = panel

local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 8)
closeCorner.Parent = closeButton

local divider = Instance.new("Frame")
divider.Position = UDim2.fromOffset(0, 76)
divider.Size = UDim2.new(1, 0, 0, 1)
divider.BackgroundColor3 = Color3.fromRGB(55, 65, 81)
divider.BorderSizePixel = 0
divider.Parent = panel

local status = Instance.new("TextLabel")
status.Name = "Status"
status.Position = UDim2.fromOffset(24, 88)
status.Size = UDim2.new(1, -160, 0, 34)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.Text = "Ready"
status.TextColor3 = colors.muted
status.TextSize = 13
status.TextXAlignment = Enum.TextXAlignment.Left
status.Parent = panel

local refreshButton = Instance.new("TextButton")
refreshButton.Name = "RefreshButton"
refreshButton.Position = UDim2.new(1, -112, 0, 88)
refreshButton.Size = UDim2.fromOffset(88, 34)
refreshButton.BackgroundColor3 = colors.accent
refreshButton.Font = Enum.Font.GothamMedium
refreshButton.Text = "Refresh"
refreshButton.TextColor3 = Color3.new(1, 1, 1)
refreshButton.TextSize = 13
refreshButton.Parent = panel

local refreshCorner = Instance.new("UICorner")
refreshCorner.CornerRadius = UDim.new(0, 7)
refreshCorner.Parent = refreshButton

local list = Instance.new("ScrollingFrame")
list.Name = "ModelList"
list.Position = UDim2.fromOffset(24, 134)
list.Size = UDim2.new(1, -48, 1, -158)
list.BackgroundColor3 = colors.panel
list.BorderSizePixel = 0
list.ScrollBarImageColor3 = colors.muted
list.ScrollBarThickness = 6
list.CanvasSize = UDim2.new()
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.Parent = panel


local listCorner = Instance.new("UICorner")
listCorner.CornerRadius = UDim.new(0, 8)
listCorner.Parent = list

local listPadding = Instance.new("UIPadding")
listPadding.PaddingTop = UDim.new(0, 8)
listPadding.PaddingBottom = UDim.new(0, 8)
listPadding.PaddingLeft = UDim.new(0, 8)
listPadding.PaddingRight = UDim.new(0, 8)
listPadding.Parent = list

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 6)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = list

local function clearRows()
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
end

local function addRow(modelPath, index)
	local row = Instance.new("TextLabel")
	row.Name = "ModelRow"
	row.LayoutOrder = index
	row.Size = UDim2.new(1, -4, 0, 34)
	row.BackgroundColor3 = colors.row
	row.BorderSizePixel = 0
	row.Font = Enum.Font.Gotham
	row.Text = "  " .. modelPath
	row.TextColor3 = colors.text
	row.TextSize = 13
	row.TextTruncate = Enum.TextTruncate.AtEnd
	row.TextXAlignment = Enum.TextXAlignment.Left
	row.Parent = list

	local rowCorner = Instance.new("UICorner")
	rowCorner.CornerRadius = UDim.new(0, 6)
	rowCorner.Parent = row
end

local function refreshList()
	status.Text = "Loading models..."
	refreshButton.Active = false

	local modelListRequest = ReplicatedStorage:WaitForChild("ModelListRequest", 10)
	if not modelListRequest or not modelListRequest:IsA("RemoteFunction") then
		status.Text = "Model service unavailable. Check the server script."
		refreshButton.Active = true
		warn("ModelListRequest RemoteFunction was not found in ReplicatedStorage")
		return
	end

	local succeeded, models, errorMessage = pcall(function()
		return modelListRequest:InvokeServer()
	end)

	refreshButton.Active = true
	clearRows()

	if not succeeded then
		status.Text = "Could not load models."
		warn("Model directory request failed:", models)
		return
	end

	if not models then
		status.Text = errorMessage or "Not authorized to view this list."
		return
	end

	for index, modelPath in ipairs(models) do
		addRow(modelPath, index)
	end

	status.Text = string.format("%d models found", #models)
end

refreshButton.Activated:Connect(refreshList)
closeButton.Activated:Connect(function()
	gui:Destroy()
	script:Destroy()
end)

gui.Parent = playerGui
refreshList()
