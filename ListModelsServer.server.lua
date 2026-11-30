-- Known-remote logger
print("[RLOG] start")

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

local KNOWN = {
	AcceptCustomerJob = true,
	CompleteCustomerJob = true,
	BuyStorePart = true,
	DetachEnginePart = true,
	DetachChassisPart = true,
	InstallEngineComponent = true,
	InstallChassisPart = true,
	WithdrawPart = true,
	RepairPart = true,
	ShowSystemChatMsg = true,
}

local lines = {}
local dirty = false
local paused = false
local running = true
local namecallCount = 0

local function fmt(value, depth)
	depth = depth or 0
	local t = typeof(value)

	if t == "nil" then
		return "nil"
	elseif t == "string" then
		local s = value
		if #s > 180 then
			s = s:sub(1, 180) .. "…"
		end
		return '"' .. s:gsub("\n", "\\n") .. '"'
	elseif t == "number" or t == "boolean" then
		return tostring(value)
	elseif t == "Instance" then
		local ok, full = pcall(function()
			return value:GetFullName()
		end)
		return value.ClassName .. "[" .. (ok and full or value.Name) .. "]"
	elseif t == "table" then
		if depth >= 2 then
			return "{…}"
		end
		local parts = {}
		local n = 0
		for k, v in pairs(value) do
			n += 1
			if n > 15 then
				parts[#parts + 1] = "…"
				break
			end
			parts[#parts + 1] = tostring(k) .. "=" .. fmt(v, depth + 1)
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	else
		return "<" .. t .. ">"
	end
end

local function fmtPack(pack)
	local out = {}
	for i = 1, pack.n do
		out[i] = fmt(pack[i])
	end
	return table.concat(out, ", ")
end

local function shortPath(obj)
	local ok, full = pcall(function()
		return obj:GetFullName()
	end)
	if ok and full then
		return (full:gsub("^ReplicatedStorage%.", ""))
	end
	return obj.Name
end

local function stamp()
	return os.date("%H:%M:%S") .. "." .. string.format("%03d", math.floor((os.clock() % 1) * 1000))
end

local function addLine(text)
	if paused then
		return
	end
	lines[#lines + 1] = "[" .. stamp() .. "] " .. text
	while #lines > 2000 do
		table.remove(lines, 1)
	end
	dirty = true
	print("[RLOG] " .. text)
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
}

local WIDTH, HEIGHT = 560, 340

local gui = Instance.new("ScreenGui")
gui.Name = "RemoteLoggerGui"
gui.ResetOnSpawn = false

local window = Instance.new("Frame")
window.Position = UDim2.new(0, 20, 1, -HEIGHT - 20)
window.Size = UDim2.fromOffset(WIDTH, HEIGHT)
window.BackgroundColor3 = COLORS.bg
window.BorderSizePixel = 0
window.Active = true
window.Parent = gui

local windowCorner = Instance.new("UICorner")
windowCorner.CornerRadius = UDim.new(0, 12)
windowCorner.Parent = window

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 34)
header.BackgroundColor3 = COLORS.header
header.BorderSizePixel = 0
header.Active = true
header.Parent = window

local headerCorner = Instance.new("UICorner")
headerCorner.CornerRadius = UDim.new(0, 12)
headerCorner.Parent = header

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
countLabel.Text = "0"
countLabel.Position = UDim2.fromOffset(150, 0)
countLabel.Size = UDim2.fromOffset(80, 34)
countLabel.BackgroundTransparency = 1
countLabel.Font = Enum.Font.Gotham
countLabel.TextSize = 10
countLabel.TextXAlignment = Enum.TextXAlignment.Left
countLabel.TextColor3 = COLORS.muted
countLabel.Parent = header

local function makeButton(text, x, width)
	local b = Instance.new("TextButton")
	b.Text = text
	b.Position = UDim2.fromOffset(x, 6)
	b.Size = UDim2.fromOffset(width, 22)
	b.BackgroundColor3 = COLORS.surface
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBold
	b.TextSize = 10
	b.TextColor3 = COLORS.text
	b.Parent = header

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = b

	b.MouseEnter:Connect(function()
		b.BackgroundColor3 = COLORS.hover
	end)
	b.MouseLeave:Connect(function()
		b.BackgroundColor3 = COLORS.surface
	end)

	return b
end

local copyButton = makeButton("Copy", WIDTH - 242, 40)
local clearButton = makeButton("Clear", WIDTH - 198, 40)
local pauseButton = makeButton("Pause", WIDTH - 154, 44)
local testButton = makeButton("Test", WIDTH - 104, 34)
local closeButton = makeButton("✕", WIDTH - 32, 24)

local scroller = Instance.new("ScrollingFrame")
scroller.Position = UDim2.fromOffset(6, 40)
scroller.Size = UDim2.new(1, -12, 1, -46)
scroller.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
scroller.BorderSizePixel = 0
scroller.ScrollBarThickness = 5
scroller.CanvasSize = UDim2.new()
scroller.Parent = window

local scrollerCorner = Instance.new("UICorner")
scrollerCorner.CornerRadius = UDim.new(0, 8)
scrollerCorner.Parent = scroller

local pad = Instance.new("UIPadding")
pad.PaddingTop = UDim.new(0, 6)
pad.PaddingBottom = UDim.new(0, 6)
pad.PaddingLeft = UDim.new(0, 8)
pad.PaddingRight = UDim.new(0, 8)
pad.Parent = scroller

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

UIS.InputChanged:Connect(function(input)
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

-- ---------- Refresh loop ----------
task.spawn(function()
	while running do
		task.wait(0.2)

		if not gui.Parent then
			break
		end

		if dirty then
			dirty = false

			local atBottom = true
			if scroller.AbsoluteCanvasSize.Y > scroller.AbsoluteWindowSize.Y then
				atBottom = (scroller.CanvasPosition.Y + scroller.AbsoluteWindowSize.Y)
					>= (scroller.AbsoluteCanvasSize.Y - 60)
			end

			logLabel.Text = table.concat(lines, "\n")
			countLabel.Text = #lines .. " lines"

			if atBottom then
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
	addLine("TEST " .. math.random(1000, 9999))
end)

closeButton.MouseButton1Click:Connect(function()
	running = false
	gui:Destroy()
end)

-- ---------- Resolve known remotes ----------
local remotesRoot = RS:FindFirstChild("Remotes")
local functionsFolder = remotesRoot and remotesRoot:FindFirstChild("Functions")
local eventsFolder = remotesRoot and remotesRoot:FindFirstChild("Events")

local resolved = 0
local missing = {}

for name in pairs(KNOWN) do
	local obj = (functionsFolder and functionsFolder:FindFirstChild(name))
		or (eventsFolder and eventsFolder:FindFirstChild(name))
	if obj then
		resolved += 1
	else
		table.insert(missing, name)
	end
end

addLine("known remotes: " .. resolved .. "/" .. (resolved + #missing) .. " found")
if #missing > 0 then
	addLine("missing: " .. table.concat(missing, ", "))
end

-- ---------- Incoming watchers ----------
local watched = {}

local function watch(object)
	if watched[object] then
		return
	end
	watched[object] = true

	if object:IsA("RemoteEvent") or object:IsA("UnreliableRemoteEvent") then
		object.OnClientEvent:Connect(function(...)
			addLine("IN Event " .. shortPath(object) .. "(" .. fmtPack(table.pack(...)) .. ")")
		end)
	elseif object:IsA("RemoteFunction") then
		local original = object.OnClientInvoke
		if original then
			object.OnClientInvoke = function(...)
				addLine("IN InvokeClient " .. shortPath(object) .. "(" .. fmtPack(table.pack(...)) .. ")")
				local results = table.pack(original(...))
				addLine("RET InvokeClient " .. shortPath(object) .. " -> " .. fmtPack(results))
				return table.unpack(results, 1, results.n)
			end
		end
	end
end

for _, object in ipairs(RS:GetDescendants()) do
	pcall(watch, object)
end
RS.DescendantAdded:Connect(function(object)
	pcall(watch, object)
end)

-- ---------- Outgoing hook ----------
local function handleNamecall(old, self, ...)
	namecallCount += 1

	local method = (getnamecallmethod and getnamecallmethod()) or ""

	if method == "FireServer" or method == "InvokeServer" then
		local isRemote = false
		if typeof(self) == "Instance" then
			local cn = self.ClassName
			isRemote = (cn == "RemoteEvent" or cn == "UnreliableRemoteEvent" or cn == "RemoteFunction")
		end

		if isRemote then
			local args = table.pack(...)
			local prefix = "OUT " .. method .. " " .. shortPath(self) .. "(" .. fmtPack(args) .. ")"

			if method == "InvokeServer" then
				local results = table.pack(old(self, ...))
				addLine(prefix .. " -> " .. fmtPack(results))
				return table.unpack(results, 1, results.n)
			end

			addLine(prefix)
			return old(self, ...)
		end
	end

	return old(self, ...)
end

local function installHook()
	if hookmetamethod and getnamecallmethod then
		local ok = pcall(function()
			local old
			old = hookmetamethod(game, "__namecall", function(self, ...)
				return handleNamecall(old, self, ...)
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
				return handleNamecall(old, self, ...)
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

local hookMethod = installHook()
if hookMethod then
	addLine("outgoing hook installed via " .. hookMethod)
else
	addLine("OUTGOING HOOK FAILED — no hookmetamethod / getrawmetatable")
end

-- Heartbeat: proves the hook is alive even if no remotes fire
task.spawn(function()
	task.wait(5)
	addLine("heartbeat: " .. namecallCount .. " namecalls observed")
end)

gui.Parent = playerGui
print("[RLOG] ready")