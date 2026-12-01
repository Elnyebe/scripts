-- ui.lua · GUI only
local B = _G.__JOBBOT
if not B then error("ui.lua must be loaded by main.lua") end

local UI = {}
B.ui = UI

local gui = B.gui
local C = B.C
local UIS = B.UIS
local S = B.state

local W, H = 760, 520

local function btn(text, parent, x, y, w, h, color)
	local b = Instance.new("TextButton")
	b.Text = text
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h or 24)
	b.BackgroundColor3 = color or C.surf
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBold
	b.TextSize = 9
	b.TextColor3 = C.text
	b.Parent = parent

	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)

	b.MouseEnter:Connect(function()
		b.BackgroundColor3 = C.hover
	end)

	b.MouseLeave:Connect(function()
		b.BackgroundColor3 = color or C.surf
	end)

	return b
end

local function textBox(parent, x, y, w, h, ph)
	local b = Instance.new("TextBox")
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.BackgroundColor3 = Color3.fromRGB(13, 13, 17)
	b.BorderSizePixel = 0
	b.Font = Enum.Font.Code
	b.TextSize = 9
	b.TextXAlignment = Enum.TextXAlignment.Left
	b.TextYAlignment = Enum.TextYAlignment.Top
	b.TextWrapped = true
	b.TextColor3 = C.text
	b.Text = ""
	b.ClearTextOnFocus = false
	b.PlaceholderText = ph or ""
	b.Parent = parent

	pcall(function() b.MultiLine = true end)
	pcall(function() b.ReadOnly = true end)
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)

	return b
end

local function inputBox(parent, x, y, w, h, ph)
	local b = Instance.new("TextBox")
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.BackgroundColor3 = C.surf
	b.BorderSizePixel = 0
	b.Font = Enum.Font.Code
	b.TextSize = 10
	b.TextColor3 = C.text
	b.PlaceholderText = ph or ""
	b.ClearTextOnFocus = false
	b.Parent = parent

	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
	return b
end

local function clip(text)
	if type(setclipboard) == "function" and pcall(setclipboard, text) then
		return true
	end

	if type(toclipboard) == "function" and pcall(toclipboard, text) then
		return true
	end

	return false
end

local function copy(text, b, label)
	local ok = clip(text)

	if b and b.Parent then
		b.Text = ok and "Copied" or "Failed"

		task.delay(1.2, function()
			if b.Parent then b.Text = label end
		end)
	end

	return ok
end

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 20, 0, 40)
win.Size = UDim2.fromOffset(W, H)
win.BackgroundColor3 = C.bg
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui

Instance.new("UICorner", win).CornerRadius = UDim.new(0, 10)

local grad = Instance.new("UIGradient", win)
grad.Color = ColorSequence.new(
	Color3.fromRGB(22, 22, 30),
	Color3.fromRGB(12, 12, 16)
)
grad.Rotation = 90

local stroke = Instance.new("UIStroke", win)
stroke.Color = C.line
stroke.Thickness = 1
stroke.Transparency = 0.35

local head = Instance.new("Frame")
head.Size = UDim2.new(1, 0, 0, 30)
head.BackgroundColor3 = C.head
head.BorderSizePixel = 0
head.Active = true
head.Parent = win
Instance.new("UICorner", head).CornerRadius = UDim.new(0, 10)

local title = Instance.new("TextLabel")
title.Text = "JOB BOT / SNIPER / SERVER"
title.Position = UDim2.fromOffset(10, 0)
title.Size = UDim2.fromOffset(190, 30)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 11
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "MANUAL - off"
status.Position = UDim2.fromOffset(196, 0)
status.Size = UDim2.fromOffset(130, 30)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 10
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = C.muted
status.Parent = head

local sidebar = Instance.new("Frame")
sidebar.Position = UDim2.fromOffset(8, 38)
sidebar.Size = UDim2.fromOffset(86, H - 46)
sidebar.BackgroundColor3 = C.panel
sidebar.BorderSizePixel = 0
sidebar.Parent = win
Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 7)

local content = Instance.new("Frame")
content.Position = UDim2.fromOffset(100, 38)
content.Size = UDim2.fromOffset(W - 108, H - 46)
content.BackgroundColor3 = C.panel
content.BorderSizePixel = 0
content.Parent = win
Instance.new("UICorner", content).CornerRadius = UDim.new(0, 7)

local tabs, tabBtns = {}, {}
local tabNames = { "JOB", "CAR", "GO", "SERVER" }

for i, n in ipairs(tabNames) do
	local t = Instance.new("Frame")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Visible = (i == 1)
	t.Parent = content
	tabs[n] = t

	local b = btn(
		n,
		sidebar,
		8,
		8 + (i - 1) * 30,
		70,
		24,
		i == 1 and C.accent or C.surf
	)

	tabBtns[n] = b

	b.MouseButton1Click:Connect(function()
		for k, tab in pairs(tabs) do
			tab.Visible = (k == n)
			tabBtns[k].BackgroundColor3 = (k == n) and C.accent or C.surf
		end
	end)
end

local autoBtn = btn("AUTO OFF", sidebar, 8, H - 38, 70, 26, C.surf)
autoBtn.MouseButton1Click:Connect(function()
	S.auto = not S.auto
	autoBtn.Text = S.auto and "AUTO ON" or "AUTO OFF"
	autoBtn.BackgroundColor3 = S.auto and Color3.fromRGB(45, 105, 65) or C.surf
	S.action = S.auto and "armed" or "off"

	if S.auto and B.job and type(B.job.reset) == "function" then
		B.job.reset()
	end

	status.Text = S.auto and "AUTO - armed" or "MANUAL - off"
end)

local logBox = textBox(tabs.JOB, 8, 8, 360, 292, "log")
local taskBox = textBox(tabs.JOB, 8, 308, 360, 158, "tasks")
local bayBox = textBox(tabs.JOB, 376, 8, 268, 458, "bay")

local copyLogBtn = btn("Copy LOG", head, 336, 3, 70, 24, C.accent)
local copyTaskBtn = btn("Copy TASKS", head, 410, 3, 86, 24, Color3.fromRGB(65, 85, 145))
local copyBayBtn = btn("Copy BAY", head, 500, 3, 74, 24, Color3.fromRGB(65, 85, 145))

copyLogBtn.MouseButton1Click:Connect(function()
	copy(table.concat(B.logs, "\n"), copyLogBtn, "Copy LOG")
end)

copyTaskBtn.MouseButton1Click:Connect(function()
	copy(table.concat(B.taskLines, "\n"), copyTaskBtn, "Copy TASKS")
end)

copyBayBtn.MouseButton1Click:Connect(function()
	copy(bayBox.Text, copyBayBtn, "Copy BAY")
end)

btn("X", head, 720, 3, 30, 24, Color3.fromRGB(125, 38, 38)).MouseButton1Click:Connect(function()
	S.auto = false
	pcall(function() gui.Parent = nil end)
	gui:Destroy()
end)

local dragging, dragStart, startPos, dragConn

head.InputBegan:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseButton1
		and input.UserInputType ~= Enum.UserInputType.Touch then
		return
	end

	dragging = true
	dragStart = input.Position
	startPos = win.Position

	if dragConn then dragConn:Disconnect() end

	dragConn = UIS.InputChanged:Connect(function(move)
		if not dragging then return end

		if move.UserInputType ~= Enum.UserInputType.MouseMovement
			and move.UserInputType ~= Enum.UserInputType.Touch then
			return
		end

		local d = move.Position - dragStart
		win.Position = UDim2.new(
			startPos.X.Scale,
			startPos.X.Offset + d.X,
			startPos.Y.Scale,
			startPos.Y.Offset + d.Y
		)
	end)
end)

UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

function UI.setStatus(text, color)
	status.Text = text
	status.TextColor3 = color or C.muted
end

function UI.refresh()
	local lt = #B.logs > 0 and table.concat(B.logs, "\n") or "(empty)"
	if logBox.Text ~= lt then logBox.Text = lt end

	local tt = #B.taskLines > 0 and table.concat(B.taskLines, "\n") or "(empty)"
	if taskBox.Text ~= tt then taskBox.Text = tt end

	if B.srvRefresh then pcall(B.srvRefresh) end
end

UI.win = win
UI.head = head
UI.status = status
UI.sidebar = sidebar
UI.content = content
UI.tabs = tabs
UI.tabBtns = tabBtns
UI.logBox = logBox
UI.taskBox = taskBox
UI.bayBox = bayBox
UI.btn = btn
UI.textBox = textBox
UI.inputBox = inputBox
UI.copy = copy
UI.clip = clip

function UI.init()
	if B.boot and B.boot.Parent then
		B.boot.Visible = false
	end

	B.log("r8 modular ready · ListModelsServer.server.lua")
	B.log("JOB / CAR / GO / SERVER tabs")
	B.log("tokens: !job !offer !car !inv @Part #Car")
end

return UI