-- Remote Logger (fixed)
print("[RemoteLogger] loading")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local MAX_LINES = 2000
local env = (getgenv and getgenv()) or _G

-- ---------- Serializer ----------
local function describe(value, depth, seen)
	depth = depth or 0
	seen = seen or {}
	local t = typeof(value)

	if t == "nil" then
		return "nil"
	elseif t == "string" then
		local s = value
		if #s > 160 then
			s = s:sub(1, 160) .. "…"
		end
		s = s:gsub("\n", "\\n")
		return '"' .. s .. '"'
	elseif t == "number" or t == "boolean" then
		return tostring(value)
	elseif t == "Instance" then
		local ok, full = pcall(function()
			return value:GetFullName()
		end)
		return value.ClassName .. "[" .. (ok and full or value.Name) .. "]"
	elseif t == "table" then
		if seen[value] then
			return "<cycle>"
		end
		if depth >= 3 then
			return "{…}"
		end
		seen[value] = true
		local parts = {}
		local count = 0
		for k, v in pairs(value) do
			count += 1
			if count > 20 then
				parts[#parts + 1] = "…"
				break
			end
			local key = (type(k) == "string") and k or tostring(k)
			parts[#parts + 1] = key .. "=" .. describe(v, depth + 1, seen)
		end
		seen[value] = nil
		return "{" .. table.concat(parts, ", ") .. "}"
	elseif t == "Vector3" or t == "Vector2" or t == "CFrame" or t == "Color3"
		or t == "UDim2" or t == "UDim" or t == "EnumItem" or t == "BrickColor" then
		return tostring(value)
	elseif t == "function" then
		return "<function>"
	else
		return "<" .. tostring(t) .. ">"
	end
end

local function describePack(pack)
	local out = {}
	for i = 1, pack.n do
		out[i] = describe(pack[i])
	end
	return table.concat(out, ", ")
end

local function safeDescribePack(pack)
	local ok, text = pcall(describePack, pack)
	if ok then
		return text
	end
	return "<describe error>"
end

local function shortRemote(instance)
	local ok, full = pcall(function()
		return instance:GetFullName()
	end)
	if ok and full then
		return (full:gsub("^ReplicatedStorage%.", ""))
	end
	return instance.Name
end

-- ---------- Log buffer ----------
local lines = {}
local dirty = false
local paused = false
local running = true

local function stamp()
	return os.date("%H:%M:%S") .. "." .. string.format("%03d", math.floor((os.clock() % 1) * 1000))
end

local function addLine(text)
	if paused then
		return
	end

	lines[#lines + 1] = "[" .. stamp() .. "] " .. text
	while #lines > MAX_LINES do
		table.remove(lines, 1)
	end
	dirty = true
	print("[RemoteLog] " .. text)
end

env.__remoteLoggerSink = addLine

local function emit(text)
	local sink = env.__remoteLoggerSink
	if sink then
		pcall(sink, text)
	end
end

-- ---------- GUI ----------
local existing = playerGui:FindFirstChild("RemoteLoggerGui")
if existing then
	existing:Destroy()
end

local COLORS = {
	bg = Color3.fromRGB(22, 22, 27),
	header = Color3.fromRGB(34, 34, 40),
	surface = Color3.fromRGB(42, 42, 50),
	hover = Color3.fromRGB(58, 58, 70),
	text = Color3.fromRGB(235, 235, 242),
	muted = Color3.fromRGB(150, 150, 162),
	accent = Color3.fromRGB(90, 120, 255),
	danger = Color3.fromRGB(220, 60, 60),
}

local WIDTH, HEIGHT = 560, 340

local gui = Instance.new("ScreenGui")
gui.Name = "RemoteLoggerGui"
gui.ResetOnSpawn = false

local window = Instance.new("Frame")
window.Name = "Window"
window.Position = UDim2.new(0, 20, 1, -HEIGHT - 20)
window.Size = UDim2.fromOffset(WIDTH, HEIGHT)
window.BackgroundColor3 = COLORS.bg
window.BorderSizePixel = 0
window.Active = true
window.Parent = gui

local windowCorner = Instance.new("UICorner")
windowCorner.CornerRadius = UDim.new(0, 12)
windowCorner.Parent = window

local windowStroke = Instance.new("UIStroke")
windowStroke.Color = Color3.fromRGB(70, 70, 82)
windowStroke.Thickness = 1
windowStroke.Transparency = 0.4
windowStroke.Parent = window

local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 34)
header.BackgroundColor3 = COLORS.header
header.BorderSizePixel = 0
header.Active = true
header.Parent = window

local headerCorner = Instance.new("UICorner")
headerCorner.CornerRadius = UDim.new(0, 12)
headerCorner.Parent = header

local headerCover = Instance.new("Frame")
headerCover.Position = UDim2.new(0, 0, 1, -12)
headerCover.Size = UDim2.new(1, 0, 0, 12)
headerCover.BackgroundColor3 = COLORS.header
headerCover.BorderSizePixel = 0
headerCover.Parent = header

local title = Instance.new("TextLabel")
title.Text = "Remote Logger"
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.fromOffset(140, 34)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = COLORS.text
title.Parent = header

local countLabel = Instance.new("TextLabel")
countLabel.Text = "0 lines"
countLabel.Position = UDim2.fromOffset(150, 0)
countLabel.Size = UDim2.fromOffset(100, 34)
countLabel.BackgroundTransparency = 1
countLabel.Font = Enum.Font.Gotham
countLabel.TextSize = 10
countLabel.TextXAlignment = Enum.TextXAlignment.Left
countLabel.TextColor3 = COLORS.muted
countLabel.Parent = header

local function makeButton(text, x, width, color, textColor)
	local button = Instance.new("TextButton")
	button.Text = text
	button.Position = UDim2.fromOffset(x, 6)
	button.Size = UDim2.fromOffset(width, 22)
	button.BackgroundColor3 = color or COLORS.surface
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Font = Enum.Font.GothamBold
	button.TextSize = 10
	button.TextColor3 = textColor or COLORS.text
	button.Parent = header

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = button

	button.MouseEnter:Connect(function()
		button.BackgroundColor3 = COLORS.hover
	end)
	button.MouseLeave:Connect(function()
		button.BackgroundColor3 = color or COLORS.surface
	end)

	return button
end

local copyButton = makeButton("Copy", WIDTH - 242, 40)
local clearButton = makeButton("Clear", WIDTH - 198, 40)
local pauseButton = makeButton("Pause", WIDTH - 154, 44)
local testButton = makeButton("Test", WIDTH - 104, 34)
local minimizeButton = makeButton("—", WIDTH - 60, 24)
local closeButton = makeButton("✕", WIDTH - 32, 24)

-- Log view
local scroller = Instance.new("ScrollingFrame")
scroller.Name = "Log"
scroller.Position = UDim2.fromOffset(6, 40)
scroller.Size = UDim2.new(1, -12, 1, -46)
scroller.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
scroller.BorderSizePixel = 0
scroller.ScrollBarThickness = 5
scroller.ScrollBarImageColor3 = Color3.fromRGB(80, 80, 95)
scroller.CanvasSize = UDim2.new()
scroller.Parent = window

local scrollerCorner = Instance.new("UICorner")
scrollerCorner.CornerRadius = UDim.new(0, 8)
scrollerCorner.Parent = scroller

local scrollerPad = Instance.new("UIPadding")
scrollerPad.PaddingTop = UDim.new(0, 6)
scrollerPad.PaddingBottom = UDim.new(0, 6)
scrollerPad.PaddingLeft = UDim.new(0, 8)
scrollerPad.PaddingRight = UDim.new(0, 8)
scrollerPad.Parent = scroller

local logLabel = Instance.new("TextLabel")
logLabel.Size = UDim2.new(1, 0, 0, 0)
logLabel.AutomaticSize = Enum.AutomaticSize.Y
logLabel.BackgroundTransparency = 1
logLabel.Font = Enum.Font.Code
logLabel.TextSize = 11
logLabel.TextXAlignment = Enum.TextXAlignment.Left
logLabel.TextYAlignment = Enum.TextYAlignment.Top
logLabel.TextWrapped = false
logLabel.TextColor3 = COLORS.text
logLabel.Text = ""
logLabel.Parent = scroller

logLabel:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	scroller.CanvasSize = UDim2.new(0, 0, 0, logLabel.AbsoluteSize.Y + 12)
end)

-- Minimized pill
local pill = Instance.new("Frame")
pill.Name = "Minimized"
pill.Position = window.Position
pill.Size = UDim2.fromOffset(190, 34)
pill.BackgroundColor3 = COLORS.header
pill.BorderSizePixel = 0
pill.Active = true
pill.Visible = false
pill.Parent = gui

local pillCorner = Instance.new("UICorner")
pillCorner.CornerRadius = UDim.new(0, 10)
pillCorner.Parent = pill

local pillStroke = Instance.new("UIStroke")
pillStroke.Color = Color3.fromRGB(70, 70, 82)
pillStroke.Thickness = 1
pillStroke.Transparency = 0.4
pillStroke.Parent = pill

local pillTitle = Instance.new("TextLabel")
pillTitle.Text = "Remote Logger"
pillTitle.Position = UDim2.fromOffset(12, 0)
pillTitle.Size = UDim2.new(0, 120, 1, 0)
pillTitle.BackgroundTransparency = 1
pillTitle.Font = Enum.Font.GothamBold
pillTitle.TextSize = 12
pillTitle.TextXAlignment = Enum.TextXAlignment.Left
pillTitle.TextColor3 = COLORS.text
pillTitle.Parent = pill

local pillOpen = Instance.new("TextButton")
pillOpen.Text = "Open"
pillOpen.Position = UDim2.fromOffset(140, 7)
pillOpen.Size = UDim2.fromOffset(40, 20)
pillOpen.BackgroundColor3 = COLORS.accent
pillOpen.BorderSizePixel = 0
pillOpen.AutoButtonColor = false
pillOpen.Font = Enum.Font.GothamBold
pillOpen.TextSize = 10
pillOpen.TextColor3 = Color3.fromRGB(255, 255, 255)
pillOpen.Parent = pill

local pillOpenCorner = Instance.new("UICorner")
pillOpenCorner.CornerRadius = UDim.new(0, 6)
pillOpenCorner.Parent = pillOpen

-- ---------- Dragging ----------
local dragTarget = nil
local dragStartPos = nil
local dragStartInput = nil

local function beginDrag(input, target)
	dragTarget = target
	dragStartPos = target.Position
	dragStartInput = input.Position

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

	local delta = input.Position - dragStartInput
	dragTarget.Position = UDim2.new(
		dragStartPos.X.Scale,
		dragStartPos.X.Offset + delta.X,
		dragStartPos.Y.Scale,
		dragStartPos.Y.Offset + delta.Y
	)
end)

local function setMinimized(value)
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

-- ---------- GUI refresh (fixed) ----------
task.spawn(function()
	while running do
		task.wait(0.2)

		if not gui.Parent then
			break
		end

		if dirty then
			dirty = false

			local wasAtBottom = true
			if scroller.AbsoluteCanvasSize.Y > scroller.AbsoluteWindowSize.Y then
				wasAtBottom = (scroller.CanvasPosition.Y + scroller.AbsoluteWindowSize.Y)
					>= (scroller.AbsoluteCanvasSize.Y - 60)
			end

			logLabel.Text = table.concat(lines, "\n")
			countLabel.Text = #lines .. " lines"

			if wasAtBottom then
				task.defer(function()
					scroller.CanvasPosition = Vector2.new(
						0,
						math.max(0, scroller.AbsoluteCanvasSize.Y - scroller.AbsoluteWindowSize.Y)
					)
				end)
			end
		end
	end
end)

-- ---------- Buttons ----------
copyButton.MouseButton1Click:Connect(function()
	local text = table.concat(lines, "\n")

	local ok = pcall(function()
		setclipboard(text)
	end)

	if writefile then
		pcall(function()
			writefile("remote_log.txt", text)
		end)
	end

	if ok then
		copyButton.Text = "Copied"
		task.delay(1.2, function()
			copyButton.Text = "Copy"
		end)
	end
end)

clearButton.MouseButton1Click:Connect(function()
	lines = {}
	dirty = true
end)

pauseButton.MouseButton1Click:Connect(function()
	paused = not paused
	pauseButton.Text = paused and "Resume" or "Pause"
	pauseButton.BackgroundColor3 = paused and COLORS.accent or COLORS.surface
end)

testButton.MouseButton1Click:Connect(function()
	addLine("TEST LINE " .. tostring(math.random(1000, 9999)))
end)

minimizeButton.MouseButton1Click:Connect(function()
	setMinimized(true)
end)

pillOpen.MouseButton1Click:Connect(function()
	setMinimized(false)
end)

closeButton.MouseButton1Click:Connect(function()
	running = false
	env.__remoteLoggerSink = nil
	gui:Destroy()
end)

-- ---------- Outgoing hook ----------
local function namecallHandler(old, self, ...)
	local method = (getnamecallmethod and getnamecallmethod()) or ""

	if (method == "FireServer" or method == "InvokeServer")
		and typeof(self) == "Instance"
		and (self.ClassName == "RemoteEvent"
			or self.ClassName == "UnreliableRemoteEvent"
			or self.ClassName == "RemoteFunction") then

		local args = table.pack(...)
		local argText = safeDescribePack(args)

		if method == "InvokeServer" then
			local results = table.pack(old(self, ...))
			emit("OUT InvokeServer " .. shortRemote(self) .. "(" .. argText .. ") -> "
				.. safeDescribePack(results))
			return table.unpack(results, 1, results.n)
		end

		emit("OUT FireServer " .. shortRemote(self) .. "(" .. argText .. ")")
		return old(self, ...)
	end

	return old(self, ...)
end

local function installHook()
	local hookFn = namecallHandler
	if newcclosure then
		local ok, wrapped = pcall(newcclosure, namecallHandler)
		if ok then
			hookFn = wrapped
		end
	end

	if hookmetamethod and getnamecallmethod then
		local ok = pcall(function()
			local old
			old = hookmetamethod(game, "__namecall", function(self, ...)
				return hookFn(old, self, ...)
			end)
		end)
		if ok then
			return "hookmetamethod"
		end
	end

	if getrawmetatable then
		local ok = pcall(function()
			local mt = getrawmetatable(game)
			if not mt then
				error("no metatable")
			end
			if setreadonly then
				setreadonly(mt, false)
			end
			local old = mt.__namecall
			mt.__namecall = function(self, ...)
				return hookFn(old, self, ...)
			end
			if setreadonly then
				setreadonly(mt, true)
			end
		end)
		if ok then
			return "raw metatable"
		end
	end

	return nil
end

if not env.__remoteLoggerHooked then
	local method = installHook()
	if method then
		env.__remoteLoggerHooked = true
		addLine("outgoing hook installed via " .. method)
	else
		addLine("outgoing hook FAILED — incoming only")
	end
else
	addLine("outgoing hook already installed (previous run)")
end

-- ---------- Incoming watchers ----------
env.__remoteLoggerWatched = env.__remoteLoggerWatched or {}

local function watchRemote(object)
	if env.__remoteLoggerWatched[object] then
		return
	end

	if object:IsA("RemoteEvent") or object:IsA("UnreliableRemoteEvent") then
		env.__remoteLoggerWatched[object] = true
		object.OnClientEvent:Connect(function(...)
			emit("IN Event " .. shortRemote(object) .. "(" .. safeDescribePack(table.pack(...)) .. ")")
		end)
	elseif object:IsA("RemoteFunction") then
		env.__remoteLoggerWatched[object] = true
		local original = object.OnClientInvoke
		if original then
			object.OnClientInvoke = function(...)
				emit("IN InvokeClient " .. shortRemote(object) .. "(" .. safeDescribePack(table.pack(...)) .. ")")
				local results = table.pack(original(...))
				emit("RET InvokeClient " .. shortRemote(object) .. " -> " .. safeDescribePack(results))
				return table.unpack(results, 1, results.n)
			end
		end
	end
end

for _, object in ipairs(ReplicatedStorage:GetDescendants()) do
	pcall(watchRemote, object)
end

ReplicatedStorage.DescendantAdded:Connect(function(object)
	pcall(watchRemote, object)
end)

addLine("logger ready — " .. #ReplicatedStorage:GetDescendants() .. " replicated objects scanned")

gui.Parent = playerGui
print("[RemoteLogger] ready")