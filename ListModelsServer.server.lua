-- LocalScript
-- Location: StarterPlayer > StarterPlayerScripts
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local WINDOW_WIDTH = 380
local WINDOW_HEIGHT = 466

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
}

local function cleanPath(path)
	return (path:gsub("^Workspace%.", ""))
end

-- Root GUI
local gui = Instance.new("ScreenGui")
gui.Name = "ModelScannerGui"
gui.ResetOnSpawn = false

-- Window
local window = Instance.new("Frame")
window.Name = "Window"
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.Position = UDim2.fromScale(0.5, 0.5)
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

-- Title
local title = Instance.new("TextLabel")
title.Text = "Model Scanner"
title.Position = UDim2.fromOffset(18, 14)
title.Size = UDim2.new(0, 240, 0, 28)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 24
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

-- Scan button
local scanButton = Instance.new("TextButton")
scanButton.Name = "ScanButton"
scanButton.Text = "Scan"
scanButton.Position = UDim2.fromOffset(18, 54)
scanButton.Size = UDim2.fromOffset(260, 36)
scanButton.BackgroundColor3 = COLORS.accent
scanButton.BorderSizePixel = 0
scanButton.AutoButtonColor = false
scanButton.Font = Enum.Font.GothamBold
scanButton.TextSize = 15
scanButton.TextColor3 = Color3.fromRGB(255, 255, 255)
scanButton.Parent = window

local scanCorner = Instance.new("UICorner")
scanCorner.CornerRadius = UDim.new(0, 9)
scanCorner.Parent = scanButton

-- Copy button
local copyButton = Instance.new("TextButton")
copyButton.Name = "CopyButton"
copyButton.Text = "Copy"
copyButton.Position = UDim2.fromOffset(286, 54)
copyButton.Size = UDim2.fromOffset(76, 36)
copyButton.BackgroundColor3 = COLORS.surface
copyButton.BorderSizePixel = 0
copyButton.AutoButtonColor = false
copyButton.Font = Enum.Font.GothamBold
copyButton.TextSize = 15
copyButton.TextColor3 = COLORS.text
copyButton.Parent = window

local copyCorner = Instance.new("UICorner")
copyCorner.CornerRadius = UDim.new(0, 9)
copyCorner.Parent = copyButton

local copyStroke = Instance.new("UIStroke")
copyStroke.Color = Color3.fromRGB(80, 80, 94)
copyStroke.Thickness = 1
copyStroke.Transparency = 0.5
copyStroke.Parent = copyButton

-- Status label
local statusLabel = Instance.new("TextLabel")
statusLabel.Text = "Press Scan to load every model in the server."
statusLabel.Position = UDim2.fromOffset(18, 98)
statusLabel.Size = UDim2.new(0, WINDOW_WIDTH - 36, 0, 16)
statusLabel.BackgroundTransparency = 1
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 13
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
statusLabel.TextColor3 = COLORS.muted
statusLabel.Parent = window

-- List panel
local panel = Instance.new("ScrollingFrame")
panel.Name = "Panel"
panel.Position = UDim2.fromOffset(18, 120)
panel.Size = UDim2.fromOffset(WINDOW_WIDTH - 36, 330)
panel.BackgroundColor3 = COLORS.list
panel.BorderSizePixel = 0
panel.ScrollBarThickness = 4
panel.ScrollBarImageColor3 = Color3.fromRGB(90, 90, 105)
panel.CanvasSize = UDim2.new()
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
local scanned = {}
local scanBusy = false
local buildToken = 0

-- Functions
local function clearRows()
	buildToken = buildToken + 1
	for _, child in ipairs(panel:GetChildren()) do
		if child:IsA("TextButton") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end
end

local function showEmpty(text)
	clearRows()
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 80)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.TextSize = 14
	label.TextColor3 = COLORS.muted
	label.TextWrapped = true
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Text = text
	label.Parent = panel
end

local function buildRows(items)
	clearRows()
	local token = buildToken
	local order = 0

	for index, text in ipairs(items) do
		if token ~= buildToken then
			return
		end

		order = order + 1
		local row = Instance.new("TextButton")
		row.LayoutOrder = order
		row.Size = UDim2.new(1, 0, 0, 34)
		row.BackgroundColor3 = COLORS.surface
		row.BackgroundTransparency = 0.15
		row.BorderSizePixel = 0
		row.AutoButtonColor = false
		row.Font = Enum.Font.Gotham
		row.TextSize = 14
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
			row.BackgroundColor3 = COLORS.surfaceHover
			row.BackgroundTransparency = 0
		end)

		row.MouseLeave:Connect(function()
			row.BackgroundColor3 = COLORS.surface
			row.BackgroundTransparency = 0.15
		end)

		if index % 40 == 0 then
			task.wait()
		end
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

local function doScan()
	if scanBusy then
		return
	end

	scanBusy = true
	scanButton.Text = "Scanning…"
	statusLabel.Text = "Scanning the server…"
	statusLabel.TextColor3 = COLORS.muted

	local remote = ReplicatedStorage:FindFirstChild("MapScanRequest")
	local result = nil
	local source = nil

	if remote and remote:IsA("RemoteFunction") then
		local ok, data = pcall(function()
			return remote:InvokeServer()
		end)

		if ok and type(data) == "table" then
			result = data
			source = "server"
		end
	end

	if not result then
		local paths = {}
		for _, instance in ipairs(workspace:GetDescendants()) do
			if instance:IsA("Model") then
				table.insert(paths, instance:GetFullName())
			end
		end
		result = paths
		source = "local"
	end

	local cleaned = {}
	for _, path in ipairs(result) do
		if type(path) == "string" then
			table.insert(cleaned, cleanPath(path))
		end
	end
	table.sort(cleaned)

	scanned = cleaned
	scanBusy = false
	scanButton.Text = "Scan"

	if #scanned == 0 then
		statusLabel.Text = "No models found."
		showEmpty("No models found.")
		return
	end

	if source == "server" then
		statusLabel.Text = #scanned .. " models from the server — press Copy."
	else
		statusLabel.Text = #scanned .. " models (local only) — add the server Script for the full map."
	end

	buildRows(scanned)
end

-- Hover styles
scanButton.MouseEnter:Connect(function()
	scanButton.BackgroundColor3 = COLORS.accentHover
end)

scanButton.MouseLeave:Connect(function()
	scanButton.BackgroundColor3 = COLORS.accent
end)

copyButton.MouseEnter:Connect(function()
	copyButton.BackgroundColor3 = COLORS.surfaceHover
end)

copyButton.MouseLeave:Connect(function()
	copyButton.BackgroundColor3 = COLORS.surface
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
scanButton.MouseButton1Click:Connect(doScan)

copyButton.MouseButton1Click:Connect(function()
	if #scanned == 0 then
		return
	end

	local text = table.concat(scanned, "\n")
	local ok = pcall(function()
		setclipboard(text)
	end)

	if ok then
		copyButton.Text = "Copied"
		task.delay(1.2, function()
			copyButton.Text = "Copy"
		end)
	else
		showTextOverlay(text)
	end
end)

closeButton.MouseButton1Click:Connect(function()
	gui:Destroy()
	script:Disable()
end)

-- Initial state
statusLabel.Text = "Press Scan to load every model in the server."
showEmpty("Nothing here yet.\nPress Scan to load the whole server.")
gui.Parent = playerGui