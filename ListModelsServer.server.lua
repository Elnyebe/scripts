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
title.Text = "Model Scanner V0.1"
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

-- Restore pill (shown while the window is minimized)
local restoreButton = Instance.new("TextButton")
restoreButton.Name = "RestoreButton"
restoreButton.Text = "☰ Scanner"
restoreButton.Position = UDim2.fromOffset(16, 16)
restoreButton.Size = UDim2.fromOffset(112, 34)
restoreButton.BackgroundColor3 = COLORS.accent
restoreButton.BorderSizePixel = 0
restoreButton.AutoButtonColor = false
restoreButton.Font = Enum.Font.GothamBold
restoreButton.TextSize = 13
restoreButton.TextColor3 = Color3.fromRGB(255, 255, 255)
restoreButton.Visible = false
restoreButton.Parent = gui

local restoreCorner = Instance.new("UICorner")
restoreCorner.CornerRadius = UDim.new(0, 8)
restoreCorner.Parent = restoreButton

-- Scan button
local scanButton = Instance.new("TextButton")
scanButton.Name = "ScanButton"
scanButton.Text = "Scan"
scanButton.Position = UDim2.fromOffset(18, 54)
scanButton.Size = UDim2.fromOffset(140, 36)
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

-- Teleport button
local teleportButton = Instance.new("TextButton")
teleportButton.Name = "TeleportButton"
teleportButton.Text = "Teleport"
teleportButton.Position = UDim2.fromOffset(168, 54)
teleportButton.Size = UDim2.fromOffset(108, 36)
teleportButton.BackgroundColor3 = COLORS.surface
teleportButton.BackgroundTransparency = 0.5
teleportButton.BorderSizePixel = 0
teleportButton.AutoButtonColor = false
teleportButton.Font = Enum.Font.GothamBold
teleportButton.TextSize = 15
teleportButton.TextColor3 = COLORS.muted
teleportButton.Parent = window

local teleportCorner = Instance.new("UICorner")
teleportCorner.CornerRadius = UDim.new(0, 9)
teleportCorner.Parent = teleportButton

local teleportStroke = Instance.new("UIStroke")
teleportStroke.Color = COLORS.accent
teleportStroke.Thickness = 1
teleportStroke.Transparency = 0.8
teleportStroke.Parent = teleportButton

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
local scanned = {}          -- array of { display = string, full = string }
local scanBusy = false
local buildToken = 0
local selectedIndex = nil
local rowButtons = {}

-- Functions
local function setStatus(text, color)
	statusLabel.Text = text
	statusLabel.TextColor3 = color or COLORS.muted
end

local function updateTeleportState()
	local enabled = selectedIndex ~= nil
	teleportButton.BackgroundTransparency = enabled and 0 or 0.5
	teleportButton.TextColor3 = enabled and COLORS.text or COLORS.muted
	teleportStroke.Transparency = enabled and 0.2 or 0.8
end

local function minimizeWindow()
	window.Visible = false
	restoreButton.Visible = true
end

local function restoreWindow()
	window.Visible = true
	restoreButton.Visible = false
end

local function clearRows()
	buildToken = buildToken + 1
	rowButtons = {}
	selectedIndex = nil
	updateTeleportState()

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

local function selectRow(index)
	selectedIndex = index

	for i, row in pairs(rowButtons) do
		if i == index then
			row.BackgroundColor3 = COLORS.accent
			row.BackgroundTransparency = 0
		else
			row.BackgroundColor3 = COLORS.surface
			row.BackgroundTransparency = 0.15
		end
	end

	updateTeleportState()

	local record = scanned[index]
	if record then
		setStatus("Selected: " .. record.display .. " — press Teleport.")
	end
end

local function buildRows(records)
	clearRows()
	local token = buildToken
	local order = 0

	for index, record in ipairs(records) do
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
		row.Text = record.display
		row.Parent = panel

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = row

		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 12)
		padding.PaddingRight = UDim.new(0, 12)
		padding.Parent = row

		rowButtons[index] = row

		row.MouseEnter:Connect(function()
			if selectedIndex ~= index then
				row.BackgroundColor3 = COLORS.surfaceHover
				row.BackgroundTransparency = 0
			end
		end)

		row.MouseLeave:Connect(function()
			if selectedIndex ~= index then
				row.BackgroundColor3 = COLORS.surface
				row.BackgroundTransparency = 0.15
			end
		end)

		row.MouseButton1Click:Connect(function()
			selectRow(index)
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

-- Path lookup: returns (instance, deepestLoadedAncestor)
local function resolvePath(fullName)
	local parts = string.split(fullName, ".")
	local current = game

	for _, part in ipairs(parts) do
		local nextInstance = current:FindFirstChild(part)
		if not nextInstance then
			return nil, current
		end
		current = nextInstance
	end

	return current, current
end

local function getTeleportCFrame(instance)
	if not (instance:IsA("Model") or instance:IsA("BasePart")) then
		return nil
	end

	local ok, cf, size = pcall(function()
		return instance:GetBoundingBox()
	end)

	if not ok or not cf then
		return nil
	end

	return cf + Vector3.new(0, size.Y * 0.5 + 6, 0)
end

local function moveCharacter(cf)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")

	if not (humanoid and root and humanoid.Health > 0) then
		return false
	end

	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	character:PivotTo(cf)
	return true
end

local function doTeleport()
	local index = selectedIndex
	local record = index and scanned[index]

	if not record then
		setStatus("Select a model first.")
		return
	end

	local target, deepest = resolvePath(record.full)

	if target then
		local cf = getTeleportCFrame(target)
		if not cf then
			setStatus("Can't find a position for " .. record.display .. ".")
			return
		end
		if not moveCharacter(cf) then
			setStatus("Your character isn't ready yet — try again.")
			return
		end
		setStatus("Teleported to " .. record.display .. ".", COLORS.text)
		minimizeWindow()
		return
	end

	-- Not streamed in: move to the closest loaded parent, then retry once.
	if deepest and deepest ~= workspace
		and (deepest:IsA("Model") or deepest:IsA("BasePart")) then
		local cf = getTeleportCFrame(deepest)
		if cf and moveCharacter(cf) then
			setStatus("Not loaded yet — moved near " .. deepest.Name .. ". Retrying…")
			minimizeWindow()

			local token = buildToken
			task.delay(1.2, function()
				if buildToken ~= token or selectedIndex ~= index then
					return
				end

				local loaded = resolvePath(record.full)
				if loaded then
					local newCf = getTeleportCFrame(loaded)
					if newCf and moveCharacter(newCf) then
						setStatus("Teleported to " .. record.display .. ".", COLORS.text)
					end
				end
			end)
			return
		end
	end

	setStatus("That model isn't loaded on your client. Get closer, then Scan again.")
end

local function doScan()
	if scanBusy then
		return
	end

	scanBusy = true
	scanButton.Text = "Scanning…"
	setStatus("Scanning the server…")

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

	local records = {}
	for _, path in ipairs(result) do
		if type(path) == "string" then
			table.insert(records, { display = cleanPath(path), full = path })
		end
	end
	table.sort(records, function(a, b)
		return a.display:lower() < b.display:lower()
	end)

	scanned = records
	scanBusy = false
	scanButton.Text = "Scan"

	if #scanned == 0 then
		setStatus("No models found.")
		showEmpty("No models found.")
		return
	end

	if source == "server" then
		setStatus(#scanned .. " models from the server — pick one, then Teleport.")
	else
		setStatus(#scanned .. " models (local only) — add the server Script for the full map.")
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

teleportButton.MouseEnter:Connect(function()
	if selectedIndex then
		teleportButton.BackgroundColor3 = COLORS.surfaceHover
	end
end)

teleportButton.MouseLeave:Connect(function()
	teleportButton.BackgroundColor3 = COLORS.surface
end)

copyButton.MouseEnter:Connect(function()
	copyButton.BackgroundColor3 = COLORS.surfaceHover
end)

copyButton.MouseLeave:Connect(function()
	copyButton.BackgroundColor3 = COLORS.surface
end)

restoreButton.MouseEnter:Connect(function()
	restoreButton.BackgroundColor3 = COLORS.accentHover
end)

restoreButton.MouseLeave:Connect(function()
	restoreButton.BackgroundColor3 = COLORS.accent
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
teleportButton.MouseButton1Click:Connect(doTeleport)
restoreButton.MouseButton1Click:Connect(restoreWindow)

copyButton.MouseButton1Click:Connect(function()
	if #scanned == 0 then
		return
	end

	local lines = {}
	for _, record in ipairs(scanned) do
		table.insert(lines, record.display)
	end

	local text = table.concat(lines, "\n")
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
updateTeleportState()
setStatus("Press Scan to load every model in the server.")
showEmpty("Nothing here yet.\nPress Scan to load the whole server.")
gui.Parent = playerGui