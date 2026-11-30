-- LocalScript
-- Location: StarterPlayer > StarterPlayerScripts
print("[Picker] loaded")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local mouse = player:GetMouse()

local WINDOW_WIDTH = 380
local WINDOW_HEIGHT = 472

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

local KIND_COLORS = {
	ClickDetector = Color3.fromRGB(255, 170, 90),
	ProximityPrompt = Color3.fromRGB(120, 220, 140),
}

local function cleanPath(path)
	return (path:gsub("^Workspace%.", ""))
end

local function displayName(instance)
	local ok, full = pcall(function()
		return instance:GetFullName()
	end)
	if ok and type(full) == "string" then
		return cleanPath(full)
	end
	return instance.Name
end

local function createPanel(parent)
	local p = Instance.new("ScrollingFrame")
	p.Position = UDim2.fromOffset(0, 66)
	p.Size = UDim2.new(1, 0, 1, -66)
	p.BackgroundColor3 = COLORS.list
	p.BorderSizePixel = 0
	p.ScrollBarThickness = 4
	p.ScrollBarImageColor3 = Color3.fromRGB(90, 90, 105)
	p.CanvasSize = UDim2.new()
	p.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = p

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 6)
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 6)
	padding.Parent = p

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = p

	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		p.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 12)
	end)

	return p
end

-- Root GUI (replace any previous copy)
local existing = playerGui:FindFirstChild("ModelPickerGui")
if existing then
	existing:Destroy()
end

local gui = Instance.new("ScreenGui")
gui.Name = "ModelPickerGui"
gui.ResetOnSpawn = false

-- Window
local window = Instance.new("Frame")
window.Name = "Window"
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.Position = UDim2.fromScale(0.5, 0.5)
window.Size = UDim2.fromOffset(WINDOW_WIDTH, WINDOW_HEIGHT)
window.BackgroundColor3 = COLORS.windowBottom
window.BorderSizePixel = 0
window.Active = true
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
title.Text = "Model Picker"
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

-- Restore pill
local restoreButton = Instance.new("TextButton")
restoreButton.Name = "RestoreButton"
restoreButton.Text = "☰ Picker"
restoreButton.Position = UDim2.fromOffset(16, 16)
restoreButton.Size = UDim2.fromOffset(104, 34)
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

-- Tabs
local pickedTab = Instance.new("TextButton")
pickedTab.Name = "PickedTab"
pickedTab.Text = "Picked (0)"
pickedTab.Position = UDim2.fromOffset(18, 50)
pickedTab.Size = UDim2.fromOffset(168, 30)
pickedTab.BackgroundColor3 = COLORS.accent
pickedTab.BorderSizePixel = 0
pickedTab.AutoButtonColor = false
pickedTab.Font = Enum.Font.GothamBold
pickedTab.TextSize = 13
pickedTab.TextColor3 = Color3.fromRGB(255, 255, 255)
pickedTab.Parent = window

local pickedTabCorner = Instance.new("UICorner")
pickedTabCorner.CornerRadius = UDim.new(0, 8)
pickedTabCorner.Parent = pickedTab

local interactionsTab = Instance.new("TextButton")
interactionsTab.Name = "InteractionsTab"
interactionsTab.Text = "Interactions (0)"
interactionsTab.Position = UDim2.fromOffset(194, 50)
interactionsTab.Size = UDim2.fromOffset(168, 30)
interactionsTab.BackgroundColor3 = COLORS.surface
interactionsTab.BorderSizePixel = 0
interactionsTab.AutoButtonColor = false
interactionsTab.Font = Enum.Font.GothamBold
interactionsTab.TextSize = 13
interactionsTab.TextColor3 = COLORS.muted
interactionsTab.Parent = window

local interactionsTabCorner = Instance.new("UICorner")
interactionsTabCorner.CornerRadius = UDim.new(0, 8)
interactionsTabCorner.Parent = interactionsTab

-- Pages
local pickedPage = Instance.new("Frame")
pickedPage.Position = UDim2.fromOffset(18, 88)
pickedPage.Size = UDim2.new(1, -36, 1, -104)
pickedPage.BackgroundTransparency = 1
pickedPage.Parent = window

local interactionsPage = Instance.new("Frame")
interactionsPage.Position = UDim2.fromOffset(18, 88)
interactionsPage.Size = UDim2.new(1, -36, 1, -104)
interactionsPage.BackgroundTransparency = 1
interactionsPage.Visible = false
interactionsPage.Parent = window

-- Picked page: buttons
local pickButton = Instance.new("TextButton")
pickButton.Name = "PickButton"
pickButton.Text = "Pick: OFF"
pickButton.Position = UDim2.fromOffset(0, 0)
pickButton.Size = UDim2.fromOffset(110, 36)
pickButton.BackgroundColor3 = COLORS.surface
pickButton.BorderSizePixel = 0
pickButton.AutoButtonColor = false
pickButton.Font = Enum.Font.GothamBold
pickButton.TextSize = 14
pickButton.TextColor3 = COLORS.text
pickButton.Parent = pickedPage

local pickCorner = Instance.new("UICorner")
pickCorner.CornerRadius = UDim.new(0, 9)
pickCorner.Parent = pickButton

local pickStroke = Instance.new("UIStroke")
pickStroke.Color = Color3.fromRGB(80, 80, 94)
pickStroke.Thickness = 1
pickStroke.Transparency = 0.5
pickStroke.Parent = pickButton

local teleportButton = Instance.new("TextButton")
teleportButton.Name = "TeleportButton"
teleportButton.Text = "Teleport"
teleportButton.Position = UDim2.fromOffset(120, 0)
teleportButton.Size = UDim2.fromOffset(110, 36)
teleportButton.BackgroundColor3 = COLORS.surface
teleportButton.BackgroundTransparency = 0.5
teleportButton.BorderSizePixel = 0
teleportButton.AutoButtonColor = false
teleportButton.Font = Enum.Font.GothamBold
teleportButton.TextSize = 14
teleportButton.TextColor3 = COLORS.muted
teleportButton.Parent = pickedPage

local teleportCorner = Instance.new("UICorner")
teleportCorner.CornerRadius = UDim.new(0, 9)
teleportCorner.Parent = teleportButton

local teleportStroke = Instance.new("UIStroke")
teleportStroke.Color = COLORS.accent
teleportStroke.Thickness = 1
teleportStroke.Transparency = 0.8
teleportStroke.Parent = teleportButton

local clearButton = Instance.new("TextButton")
clearButton.Name = "ClearButton"
clearButton.Text = "Clear"
clearButton.Position = UDim2.fromOffset(240, 0)
clearButton.Size = UDim2.fromOffset(104, 36)
clearButton.BackgroundColor3 = COLORS.surface
clearButton.BorderSizePixel = 0
clearButton.AutoButtonColor = false
clearButton.Font = Enum.Font.GothamBold
clearButton.TextSize = 14
clearButton.TextColor3 = COLORS.muted
clearButton.Parent = pickedPage

local clearCorner = Instance.new("UICorner")
clearCorner.CornerRadius = UDim.new(0, 9)
clearCorner.Parent = clearButton

local clearStroke = Instance.new("UIStroke")
clearStroke.Color = Color3.fromRGB(80, 80, 94)
clearStroke.Thickness = 1
clearStroke.Transparency = 0.5
clearStroke.Parent = clearButton

-- Picked page: status + list
local pickedStatus = Instance.new("TextLabel")
pickedStatus.Text = "Press Pick, then click a model in the world."
pickedStatus.Position = UDim2.fromOffset(0, 44)
pickedStatus.Size = UDim2.new(1, 0, 0, 16)
pickedStatus.BackgroundTransparency = 1
pickedStatus.Font = Enum.Font.Gotham
pickedStatus.TextSize = 13
pickedStatus.TextXAlignment = Enum.TextXAlignment.Left
pickedStatus.TextTruncate = Enum.TextTruncate.AtEnd
pickedStatus.TextColor3 = COLORS.muted
pickedStatus.Parent = pickedPage

local pickedPanel = createPanel(pickedPage)

-- Interactions page: buttons
local rescanButton = Instance.new("TextButton")
rescanButton.Name = "RescanButton"
rescanButton.Text = "Rescan"
rescanButton.Position = UDim2.fromOffset(0, 0)
rescanButton.Size = UDim2.fromOffset(90, 36)
rescanButton.BackgroundColor3 = COLORS.accent
rescanButton.BorderSizePixel = 0
rescanButton.AutoButtonColor = false
rescanButton.Font = Enum.Font.GothamBold
rescanButton.TextSize = 14
rescanButton.TextColor3 = Color3.fromRGB(255, 255, 255)
rescanButton.Parent = interactionsPage

local rescanCorner = Instance.new("UICorner")
rescanCorner.CornerRadius = UDim.new(0, 9)
rescanCorner.Parent = rescanButton

local intCopyButton = Instance.new("TextButton")
intCopyButton.Name = "InteractionsCopyButton"
intCopyButton.Text = "Copy all"
intCopyButton.Position = UDim2.fromOffset(100, 0)
intCopyButton.Size = UDim2.fromOffset(90, 36)
intCopyButton.BackgroundColor3 = COLORS.surface
intCopyButton.BorderSizePixel = 0
intCopyButton.AutoButtonColor = false
intCopyButton.Font = Enum.Font.GothamBold
intCopyButton.TextSize = 14
intCopyButton.TextColor3 = COLORS.text
intCopyButton.Parent = interactionsPage

local intCopyCorner = Instance.new("UICorner")
intCopyCorner.CornerRadius = UDim.new(0, 9)
intCopyCorner.Parent = intCopyButton

local intCopyStroke = Instance.new("UIStroke")
intCopyStroke.Color = Color3.fromRGB(80, 80, 94)
intCopyStroke.Thickness = 1
intCopyStroke.Transparency = 0.5
intCopyStroke.Parent = intCopyButton

local interactionTeleportButton = Instance.new("TextButton")
interactionTeleportButton.Name = "InteractionTeleportButton"
interactionTeleportButton.Text = "Teleport"
interactionTeleportButton.Position = UDim2.fromOffset(200, 0)
interactionTeleportButton.Size = UDim2.fromOffset(90, 36)
interactionTeleportButton.BackgroundColor3 = COLORS.surface
interactionTeleportButton.BackgroundTransparency = 0.5
interactionTeleportButton.BorderSizePixel = 0
interactionTeleportButton.AutoButtonColor = false
interactionTeleportButton.Font = Enum.Font.GothamBold
interactionTeleportButton.TextSize = 14
interactionTeleportButton.TextColor3 = COLORS.muted
interactionTeleportButton.Parent = interactionsPage

local interactionTeleportCorner = Instance.new("UICorner")
interactionTeleportCorner.CornerRadius = UDim.new(0, 9)
interactionTeleportCorner.Parent = interactionTeleportButton

local interactionTeleportStroke = Instance.new("UIStroke")
interactionTeleportStroke.Color = COLORS.accent
interactionTeleportStroke.Thickness = 1
interactionTeleportStroke.Transparency = 0.8
interactionTeleportStroke.Parent = interactionTeleportButton

-- Interactions page: status + list
local interactionsStatus = Instance.new("TextLabel")
interactionsStatus.Text = "Press Rescan to find prompts and click detectors."
interactionsStatus.Position = UDim2.fromOffset(0, 44)
interactionsStatus.Size = UDim2.new(1, 0, 0, 16)
interactionsStatus.BackgroundTransparency = 1
interactionsStatus.Font = Enum.Font.Gotham
interactionsStatus.TextSize = 13
interactionsStatus.TextXAlignment = Enum.TextXAlignment.Left
interactionsStatus.TextTruncate = Enum.TextTruncate.AtEnd
interactionsStatus.TextColor3 = COLORS.muted
interactionsStatus.Parent = interactionsPage

local interactionsPanel = createPanel(interactionsPage)

-- Hover highlight
local hoverHighlight = Instance.new("Highlight")
hoverHighlight.Name = "PickerHighlight"
hoverHighlight.FillColor = COLORS.accent
hoverHighlight.FillTransparency = 0.65
hoverHighlight.OutlineColor = COLORS.accent
hoverHighlight.OutlineTransparency = 0
hoverHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
hoverHighlight.Enabled = false
hoverHighlight.Parent = workspace

-- State
local picking = false
local mouseOverWindow = false
local lastHoverText = nil

local picked = {}
local pickedSet = {}
local pickedRows = {}
local selectedIndex = nil

local interactions = {}
local interactionRows = {}
local selectedInteractionIndex = nil
local interactionsScanned = false
local activeTab = "picked"

-- Functions
local function setPickedStatus(text, color)
	pickedStatus.Text = text
	pickedStatus.TextColor3 = color or COLORS.muted
end

local function setInteractionsStatus(text, color)
	interactionsStatus.Text = text
	interactionsStatus.TextColor3 = color or COLORS.muted
end

local function updatePickButton()
	if picking then
		pickButton.Text = "Pick: ON"
		pickButton.BackgroundColor3 = COLORS.accent
		pickButton.TextColor3 = Color3.fromRGB(255, 255, 255)
		pickStroke.Color = COLORS.accent
		pickStroke.Transparency = 0.1
	else
		pickButton.Text = "Pick: OFF"
		pickButton.BackgroundColor3 = COLORS.surface
		pickButton.TextColor3 = COLORS.text
		pickStroke.Color = Color3.fromRGB(80, 80, 94)
		pickStroke.Transparency = 0.5
	end
end

local function stopPicking()
	picking = false
	lastHoverText = nil
	hoverHighlight.Enabled = false
	hoverHighlight.Adornee = nil
	updatePickButton()
end

local function minimizeWindow()
	window.Visible = false
	restoreButton.Visible = true
	mouseOverWindow = false
end

local function restoreWindow()
	window.Visible = true
	restoreButton.Visible = false
end

local function updateTeleportState()
	local enabled = selectedIndex ~= nil
	teleportButton.BackgroundTransparency = enabled and 0 or 0.5
	teleportButton.TextColor3 = enabled and COLORS.text or COLORS.muted
	teleportStroke.Transparency = enabled and 0.2 or 0.8
end

local function updateInteractionTeleportState()
	local enabled = selectedInteractionIndex ~= nil
		and interactions[selectedInteractionIndex] ~= nil
	interactionTeleportButton.BackgroundTransparency = enabled and 0 or 0.5
	interactionTeleportButton.TextColor3 = enabled and COLORS.text or COLORS.muted
	interactionTeleportStroke.Transparency = enabled and 0.2 or 0.8
end

local function getModelFromPart(part)
	if not part or part:IsA("Terrain") then
		return nil
	end
	local model = part:FindFirstAncestorOfClass("Model")
	if model then
		return model
	end
	return part
end

local function isLocalCharacter(instance)
	local character = player.Character
	if not character then
		return false
	end
	return instance == character or instance:IsDescendantOf(character)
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

-- Places you near the target, on the side you are currently on, looking at it.
local function getNearCFrame(instance)
	local ok, cf, size = pcall(function()
		return instance:GetBoundingBox()
	end)

	if not ok or not cf then
		return nil
	end

	local basePos = cf.Position
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")

	local dir = Vector3.new(0, 0, 1)
	if root then
		local diff = root.Position - basePos
		local flat = Vector3.new(diff.X, 0, diff.Z)
		if flat.Magnitude > 0.1 then
			dir = flat.Unit
		end
	end

	local distance = math.clamp(math.max(size.X, size.Z) * 0.5 + 8, 10, 24)
	local pos = basePos + dir * distance + Vector3.new(0, 3, 0)

	return CFrame.new(pos, Vector3.new(basePos.X, pos.Y, basePos.Z))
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

local function updatePickedTabLabel()
	pickedTab.Text = "Picked (" .. #picked .. ")"
end

local function refreshPicked()
	for _, child in ipairs(pickedPanel:GetChildren()) do
		if child:IsA("TextButton") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	pickedRows = {}
	updatePickedTabLabel()

	if #picked == 0 then
		selectedIndex = nil
		updateTeleportState()
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, 0, 0, 90)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.Gotham
		label.TextSize = 14
		label.TextColor3 = COLORS.muted
		label.TextWrapped = true
		label.TextYAlignment = Enum.TextYAlignment.Center
		label.Text = "Nothing picked yet.\nPress Pick, then click a model."
		label.Parent = pickedPanel
		return
	end

	for index, instance in ipairs(picked) do
		local row = Instance.new("TextButton")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, 0, 0, 34)
		row.BackgroundColor3 = (index == selectedIndex) and COLORS.accent or COLORS.surface
		row.BackgroundTransparency = (index == selectedIndex) and 0 or 0.15
		row.BorderSizePixel = 0
		row.AutoButtonColor = false
		row.Font = Enum.Font.Gotham
		row.TextSize = 14
		row.TextColor3 = COLORS.text
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextTruncate = Enum.TextTruncate.AtEnd
		row.Text = displayName(instance)
		row.Parent = pickedPanel

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = row

		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 12)
		padding.PaddingRight = UDim.new(0, 12)
		padding.Parent = row

		pickedRows[index] = row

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
			selectedIndex = index
			for i, r in pairs(pickedRows) do
				if i == index then
					r.BackgroundColor3 = COLORS.accent
					r.BackgroundTransparency = 0
				else
					r.BackgroundColor3 = COLORS.surface
					r.BackgroundTransparency = 0.15
				end
			end
			updateTeleportState()
			setPickedStatus("Selected: " .. displayName(instance) .. " — press Teleport.")
		end)
	end

	updateTeleportState()
end

local function addPicked(model)
	if pickedSet[model] then
		setPickedStatus("Already in the list: " .. displayName(model))
		return
	end

	pickedSet[model] = true
	table.insert(picked, model)
	selectedIndex = #picked
	refreshPicked()

	-- One-shot: turn picking off after a successful add.
	stopPicking()
	setPickedStatus("Added: " .. displayName(model) .. " — press Pick to add another.", COLORS.text)
end

local function teleportTo(instance)
	if not instance or not instance.Parent or not instance:IsDescendantOf(workspace) then
		setPickedStatus("That model isn't loaded anymore — pick it again.")
		return
	end

	local cf = getTeleportCFrame(instance)
	if not cf then
		setPickedStatus("Can't find a position for that model.")
		return
	end

	if not moveCharacter(cf) then
		setPickedStatus("Your character isn't ready yet — try again.")
		return
	end

	setPickedStatus("Teleported to " .. displayName(instance) .. ".", COLORS.text)
	minimizeWindow()
end

-- Finds the Model/BasePart an interaction belongs to.
local function interactionTarget(entry)
	local instance = entry and entry.instance
	if not instance or not instance.Parent then
		return nil
	end

	local parent = instance.Parent
	if parent:IsA("Model") or parent:IsA("BasePart") then
		return parent
	end

	local ancestor = parent
	while ancestor and ancestor ~= workspace do
		if ancestor:IsA("Model") or ancestor:IsA("BasePart") then
			return ancestor
		end
		ancestor = ancestor.Parent
	end

	return nil
end

local function teleportToInteraction()
	local entry = selectedInteractionIndex and interactions[selectedInteractionIndex]
	if not entry then
		setInteractionsStatus("Select an interaction first.")
		return
	end

	local target = interactionTarget(entry)
	if not target then
		setInteractionsStatus("That interaction isn't loaded anymore — press Rescan.")
		return
	end

	local cf = getNearCFrame(target)
	if not cf then
		setInteractionsStatus("Can't find a position near " .. entry.path .. ".")
		return
	end

	if not moveCharacter(cf) then
		setInteractionsStatus("Your character isn't ready yet — try again.")
		return
	end

	setInteractionsStatus("Teleported near " .. entry.path .. ".", COLORS.text)
	minimizeWindow()
end

local function refreshInteractions()
	for _, child in ipairs(interactionsPanel:GetChildren()) do
		if child:IsA("TextButton") or child:IsA("TextLabel") or child:IsA("Frame") then
			child:Destroy()
		end
	end

	interactionRows = {}
	interactionsTab.Text = "Interactions (" .. #interactions .. ")"

	if selectedInteractionIndex and not interactions[selectedInteractionIndex] then
		selectedInteractionIndex = nil
	end

	updateInteractionTeleportState()

	if #interactions == 0 then
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, 0, 0, 90)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.Gotham
		label.TextSize = 14
		label.TextColor3 = COLORS.muted
		label.TextWrapped = true
		label.TextYAlignment = Enum.TextYAlignment.Center
		label.Text = "No prompts or click detectors found.\nMove around, then press Rescan."
		label.Parent = interactionsPanel
		return
	end

	for index, entry in ipairs(interactions) do
		local row = Instance.new("TextButton")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, 0, 0, 34)
		row.BackgroundColor3 = (index == selectedInteractionIndex) and COLORS.accent or COLORS.surface
		row.BackgroundTransparency = (index == selectedInteractionIndex) and 0 or 0.15
		row.BorderSizePixel = 0
		row.AutoButtonColor = false
		row.Text = ""
		row.Parent = interactionsPanel

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = row

		local kindLabel = Instance.new("TextLabel")
		kindLabel.Position = UDim2.fromOffset(12, 0)
		kindLabel.Size = UDim2.new(0, 108, 1, 0)
		kindLabel.BackgroundTransparency = 1
		kindLabel.Font = Enum.Font.GothamBold
		kindLabel.TextSize = 12
		kindLabel.TextXAlignment = Enum.TextXAlignment.Left
		kindLabel.TextTruncate = Enum.TextTruncate.AtEnd
		kindLabel.TextColor3 = KIND_COLORS[entry.kind] or COLORS.text
		kindLabel.Text = entry.kind
		kindLabel.Parent = row

		local pathLabel = Instance.new("TextLabel")
		pathLabel.Position = UDim2.fromOffset(124, 0)
		pathLabel.Size = UDim2.new(1, -136, 1, 0)
		pathLabel.BackgroundTransparency = 1
		pathLabel.Font = Enum.Font.Gotham
		pathLabel.TextSize = 13
		pathLabel.TextXAlignment = Enum.TextXAlignment.Left
		pathLabel.TextTruncate = Enum.TextTruncate.AtEnd
		pathLabel.TextColor3 = COLORS.text
		pathLabel.Text = entry.path .. (entry.detail ~= "" and ("  (" .. entry.detail .. ")") or "")
		pathLabel.Parent = row

		interactionRows[index] = row

		row.MouseEnter:Connect(function()
			if selectedInteractionIndex ~= index then
				row.BackgroundColor3 = COLORS.surfaceHover
				row.BackgroundTransparency = 0
			end
		end)

		row.MouseLeave:Connect(function()
			if selectedInteractionIndex ~= index then
				row.BackgroundColor3 = COLORS.surface
				row.BackgroundTransparency = 0.15
			end
		end)

		row.MouseButton1Click:Connect(function()
			selectedInteractionIndex = index

			for i, r in pairs(interactionRows) do
				if i == index then
					r.BackgroundColor3 = COLORS.accent
					r.BackgroundTransparency = 0
				else
					r.BackgroundColor3 = COLORS.surface
					r.BackgroundTransparency = 0.15
				end
			end

			updateInteractionTeleportState()
			setInteractionsStatus(
				"Selected: " .. entry.kind .. " at " .. entry.path .. " — press Teleport."
			)
		end)
	end
end

local function scanInteractions()
	local list = {}

	for _, instance in ipairs(workspace:GetDescendants()) do
		local kind = nil
		if instance:IsA("ClickDetector") then
			kind = "ClickDetector"
		elseif instance:IsA("ProximityPrompt") then
			kind = "ProximityPrompt"
		end

		if kind then
			local parent = instance.Parent
			local path = parent and displayName(parent) or "?"
			local detail = ""

			if kind == "ProximityPrompt" then
				local action = instance.ActionText
				local obj = instance.ObjectText
				detail = (action ~= "" and action or "Interact") .. " / " .. (obj ~= "" and obj or "?")
			end

			table.insert(list, {
				kind = kind,
				path = path,
				detail = detail,
				instance = instance,
			})
		end
	end

	table.sort(list, function(a, b)
		if a.path:lower() == b.path:lower() then
			return a.kind < b.kind
		end
		return a.path:lower() < b.path:lower()
	end)

	interactions = list
	interactionsScanned = true
	selectedInteractionIndex = nil
	refreshInteractions()
	setInteractionsStatus(#interactions .. " interaction objects found (client-visible).")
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

local function setTab(tab)
	activeTab = tab
	local pickedActive = tab == "picked"

	pickedPage.Visible = pickedActive
	interactionsPage.Visible = not pickedActive

	if pickedActive then
		pickedTab.BackgroundColor3 = COLORS.accent
		pickedTab.TextColor3 = Color3.fromRGB(255, 255, 255)
		interactionsTab.BackgroundColor3 = COLORS.surface
		interactionsTab.TextColor3 = COLORS.muted
	else
		pickedTab.BackgroundColor3 = COLORS.surface
		pickedTab.TextColor3 = COLORS.muted
		interactionsTab.BackgroundColor3 = COLORS.accent
		interactionsTab.TextColor3 = Color3.fromRGB(255, 255, 255)

		if not interactionsScanned then
			scanInteractions()
		end
	end
end

-- Window hover tracking (backup to window.Active)
window.MouseEnter:Connect(function()
	mouseOverWindow = true
end)

window.MouseLeave:Connect(function()
	mouseOverWindow = false
end)

-- Hover readout + highlight
RunService.RenderStepped:Connect(function()
	if not picking then
		if hoverHighlight.Enabled then
			hoverHighlight.Enabled = false
			hoverHighlight.Adornee = nil
		end
		return
	end

	local model = getModelFromPart(mouse.Target)

	if model and isLocalCharacter(model) then
		model = nil
	end

	if model then
		if hoverHighlight.Adornee ~= model then
			hoverHighlight.Adornee = model
		end
		hoverHighlight.Enabled = true

		local text = "Aim: " .. displayName(model)
		if text ~= lastHoverText then
			lastHoverText = text
			setPickedStatus(text, COLORS.text)
		end
	else
		hoverHighlight.Enabled = false
		hoverHighlight.Adornee = nil

		if lastHoverText ~= "Aim at a model and click." then
			lastHoverText = "Aim at a model and click."
			setPickedStatus("Aim at a model and click.")
		end
	end
end)

-- Click to add
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if not picking then
		return
	end
	if gameProcessed or mouseOverWindow then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return
	end

	local model = getModelFromPart(mouse.Target)
	if not model or isLocalCharacter(model) then
		setPickedStatus("Nothing to add there.")
		return
	end

	addPicked(model)
end)

-- Hover styles
pickButton.MouseEnter:Connect(function()
	if not picking then
		pickButton.BackgroundColor3 = COLORS.surfaceHover
	end
end)

pickButton.MouseLeave:Connect(function()
	if not picking then
		pickButton.BackgroundColor3 = COLORS.surface
	end
end)

teleportButton.MouseEnter:Connect(function()
	if selectedIndex then
		teleportButton.BackgroundColor3 = COLORS.surfaceHover
	end
end)

teleportButton.MouseLeave:Connect(function()
	teleportButton.BackgroundColor3 = COLORS.surface
end)

clearButton.MouseEnter:Connect(function()
	clearButton.BackgroundColor3 = COLORS.surfaceHover
	clearButton.TextColor3 = COLORS.text
end)

clearButton.MouseLeave:Connect(function()
	clearButton.BackgroundColor3 = COLORS.surface
	clearButton.TextColor3 = COLORS.muted
end)

rescanButton.MouseEnter:Connect(function()
	rescanButton.BackgroundColor3 = COLORS.accentHover
end)

rescanButton.MouseLeave:Connect(function()
	rescanButton.BackgroundColor3 = COLORS.accent
end)

intCopyButton.MouseEnter:Connect(function()
	intCopyButton.BackgroundColor3 = COLORS.surfaceHover
end)

intCopyButton.MouseLeave:Connect(function()
	intCopyButton.BackgroundColor3 = COLORS.surface
end)

interactionTeleportButton.MouseEnter:Connect(function()
	if selectedInteractionIndex then
		interactionTeleportButton.BackgroundColor3 = COLORS.surfaceHover
	end
end)

interactionTeleportButton.MouseLeave:Connect(function()
	interactionTeleportButton.BackgroundColor3 = COLORS.surface
end)

pickedTab.MouseEnter:Connect(function()
	if activeTab ~= "picked" then
		pickedTab.BackgroundColor3 = COLORS.surfaceHover
	end
end)

pickedTab.MouseLeave:Connect(function()
	if activeTab ~= "picked" then
		pickedTab.BackgroundColor3 = COLORS.surface
	end
end)

interactionsTab.MouseEnter:Connect(function()
	if activeTab ~= "interactions" then
		interactionsTab.BackgroundColor3 = COLORS.surfaceHover
	end
end)

interactionsTab.MouseLeave:Connect(function()
	if activeTab ~= "interactions" then
		interactionsTab.BackgroundColor3 = COLORS.surface
	end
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
pickButton.MouseButton1Click:Connect(function()
	if picking then
		stopPicking()
		setPickedStatus("Pick is off.")
	else
		picking = true
		updatePickButton()
		lastHoverText = nil
		setPickedStatus("Aim at a model and click to add it.")
	end
end)

teleportButton.MouseButton1Click:Connect(function()
	local instance = selectedIndex and picked[selectedIndex]
	if not instance then
		setPickedStatus("Select a row first.")
		return
	end
	teleportTo(instance)
end)

interactionTeleportButton.MouseButton1Click:Connect(function()
	teleportToInteraction()
end)

clearButton.MouseButton1Click:Connect(function()
	picked = {}
	pickedSet = {}
	selectedIndex = nil
	refreshPicked()
	setPickedStatus("List cleared.")
end)

rescanButton.MouseButton1Click:Connect(function()
	scanInteractions()
end)

intCopyButton.MouseButton1Click:Connect(function()
	if #interactions == 0 then
		return
	end

	local lines = {}
	for _, entry in ipairs(interactions) do
		local line = entry.kind .. " | " .. entry.path
		if entry.detail ~= "" then
			line = line .. " | " .. entry.detail
		end
		table.insert(lines, line)
	end

	copyText(table.concat(lines, "\n"), intCopyButton, "Copy all")
end)

pickedTab.MouseButton1Click:Connect(function()
	setTab("picked")
end)

interactionsTab.MouseButton1Click:Connect(function()
	setTab("interactions")
end)

restoreButton.MouseButton1Click:Connect(restoreWindow)

closeButton.MouseButton1Click:Connect(function()
	gui:Destroy()
	pcall(function()
		script:Disable()
	end)
end)

-- Initial state
updatePickButton()
updateTeleportState()
updateInteractionTeleportState()
refreshPicked()
refreshInteractions()
setTab("picked")

gui.Parent = playerGui
print("[Picker] ready")