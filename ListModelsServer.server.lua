-- CJ Probe
print("[Probe] loading")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local old = playerGui:FindFirstChild("CJProbeGui")
if old then old:Destroy() end

local CHUNK = 3000

local lines = {}
local function out(s)
	lines[#lines + 1] = tostring(s)
end

local CANDIDATES = {
	"ActiveJob", "ActiveJobs", "Jobs", "Job", "Current", "CurrentJob",
	"CurrentJobId", "Active", "ActiveJobId", "InProgress", "Pending",
	"Queue", "Offers", "Offer", "History", "CompletedJobs", "Completed",
	"CompletedCount", "NextOfferAt", "ActiveJobLimit", "JobLimit",
	"Tasks", "Vehicle", "Payment", "Id", "CustomerName", "Status",
	"Inventory", "PendingDeliveries", "Cash", "Stats",
}

local function probeKeys(t, path, depth)
	if typeof(t) ~= "table" then
		out(("%s = %s"):format(path, tostring(t)))
		return
	end

	-- direct lookups work even when pairs is blocked
	local found = {}
	for _, k in ipairs(CANDIDATES) do
		local ok, v = pcall(function() return t[k] end)
		if ok and v ~= nil then
			local desc
			if typeof(v) == "table" then
				local n = 0
				pcall(function() for _ in pairs(v) do n += 1 end end)
				desc = ("table(%d)"):format(n)
			else
				desc = tostring(v)
			end
			found[#found + 1] = ("%s = %s"):format(k, desc)
		end
	end

	-- pairs, if it works
	local iterated = {}
	local okPairs = pcall(function()
		for k, v in pairs(t) do
			local desc
			if typeof(v) == "table" then
				local n = 0
				pcall(function() for _ in pairs(v) do n += 1 end end)
				desc = ("table(%d)"):format(n)
			else
				desc = tostring(v)
			end
			iterated[#iterated + 1] = ("%s = %s"):format(tostring(k), desc)
		end
	end)

	out(path .. ":")
	if okPairs and #iterated > 0 then
		table.sort(iterated)
		for _, s in ipairs(iterated) do out("   " .. s) end
	else
		out("   (pairs blocked)")
		for _, s in ipairs(found) do out("   " .. s) end
	end

	-- recurse into the candidates that are tables
	if depth < 3 then
		for _, k in ipairs(CANDIDATES) do
			local ok, v = pcall(function() return t[k] end)
			if ok and typeof(v) == "table" then
				local isLeaf = true
				pcall(function()
					for _ in pairs(v) do isLeaf = false break end
				end)
				if not isLeaf or v.Id ~= nil or v.Tasks ~= nil then
					probeKeys(v, path .. "." .. k, depth + 1)
				end
			end
		end
	end
end

local function build()
	lines = {}

	local modules = player:FindFirstChild("PlayerScripts")
		and player.PlayerScripts:FindFirstChild("Modules")
	local ClientData = modules and modules:FindFirstChild("ClientData")

	if ClientData then
		local ok, mod = pcall(require, ClientData)
		if ok then
			local ok2, data = pcall(mod.Get, true)
			if ok2 and typeof(data) == "table" then
				out("===== ClientData.Get(true) =====")
				local n = 0
				pcall(function() for k in pairs(data) do n += 1 end end)
				out(("key count: %d"):format(n))
				probeKeys(data, "data", 1)

				local cj = data.CustomerJobs
				if typeof(cj) == "table" then
					out("")
					out("===== data.CustomerJobs =====")
					probeKeys(cj, "CustomerJobs", 1)
				else
					out("CustomerJobs is " .. tostring(cj))
				end
			else
				out("ClientData.Get failed: " .. tostring(data))
			end
		else
			out("require ClientData failed: " .. tostring(mod))
		end
	else
		out("ClientData module not found")
	end

	-- PlayerData mirror
	local pd = player:FindFirstChild("PlayerData")
	out("")
	out("===== player.PlayerData =====")
	if pd then
		probeKeys(pd, "PlayerData", 1)
	else
		out("(not present)")
	end

	-- Reflect availability
	local shared = RS:FindFirstChild("Shared")
	local Reflect = shared and shared:FindFirstChild("Reflect")
	out("")
	out("Reflect module: " .. (Reflect and "present" or "absent"))
	if Reflect then
		local ok, m = pcall(require, Reflect)
		if ok and typeof(m) == "table" then
			local keys = {}
			pcall(function() for k in pairs(m) do keys[#keys + 1] = tostring(k) end end)
			table.sort(keys)
			out("  exports: " .. table.concat(keys, ", "))
		end
	end
end

-- UI
local C = {
	bg = Color3.fromRGB(18, 18, 22),
	header = Color3.fromRGB(30, 30, 36),
	surface = Color3.fromRGB(44, 44, 54),
	text = Color3.fromRGB(238, 238, 244),
	muted = Color3.fromRGB(148, 148, 162),
	accent = Color3.fromRGB(96, 126, 255),
	line = Color3.fromRGB(64, 64, 78),
}

local W, H = 640, 520

local gui = Instance.new("ScreenGui")
gui.Name = "CJProbeGui"
gui.ResetOnSpawn = false

local win = Instance.new("Frame")
win.Position = UDim2.fromOffset(40, 60)
win.Size = UDim2.fromOffset(W, H)
win.BackgroundColor3 = C.bg
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui
Instance.new("UICorner", win).CornerRadius = UDim.new(0, 12)
local stroke = Instance.new("UIStroke", win)
stroke.Color = C.line
stroke.Thickness = 1
stroke.Transparency = 0.3

local head = Instance.new("Frame")
head.Size = UDim2.new(1, 0, 0, 30)
head.BackgroundColor3 = C.header
head.BorderSizePixel = 0
head.Active = true
head.Parent = win
Instance.new("UICorner", head).CornerRadius = UDim.new(0, 12)

local title = Instance.new("TextLabel")
title.Text = "CJ Probe"
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.fromOffset(200, 30)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 12
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local function btn(text, x, y, w, color, cb)
	local b = Instance.new("TextButton")
	b.Text = text
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, 24)
	b.BackgroundColor3 = color or C.surface
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBold
	b.TextSize = 10
	b.TextColor3 = C.text
	b.Parent = win
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	if cb then b.MouseButton1Click:Connect(cb) end
	return b
end

local copyBtn = btn("Copy", 10, 36, 80, C.accent)
local rebuildBtn = btn("Rebuild", 96, 36, 80)
local stopBtn = btn("X", W - 40, 4, 24, Color3.fromRGB(120, 40, 40))

local frame = Instance.new("ScrollingFrame")
frame.Position = UDim2.fromOffset(10, 68)
frame.Size = UDim2.fromOffset(W - 20, H - 120)
frame.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
frame.BorderSizePixel = 0
frame.ScrollBarThickness = 4
frame.CanvasSize = UDim2.new()
frame.Parent = win
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

local view = Instance.new("TextLabel")
view.Position = UDim2.fromOffset(8, 6)
view.Size = UDim2.new(1, -16, 0, 0)
view.AutomaticSize = Enum.AutomaticSize.Y
view.BackgroundTransparency = 1
view.Font = Enum.Font.Code
view.TextSize = 10
view.TextXAlignment = Enum.TextXAlignment.Left
view.TextYAlignment = Enum.TextYAlignment.Top
view.TextWrapped = true
view.TextColor3 = C.text
view.Parent = frame

local partButtons = {}
for i = 1, 4 do
	partButtons[i] = btn("P" .. i, 10 + (i - 1) * 70, H - 44, 64)
end

local chunks = {}

local function setText(t)
	view.Text = t
	frame.CanvasSize = UDim2.new(0, 0, 0, math.max(view.TextBounds.Y + 20, 20))

	local n = math.clamp(math.ceil(#t / CHUNK), 1, 4)
	local per = math.ceil(#t / n)
	chunks = {}
	for i = 1, n do
		chunks[i] = ("===== PART %d/%d =====\n"):format(i, n) .. t:sub((i - 1) * per + 1, i * per)
	end
	for i, b in ipairs(partButtons) do
		b.Visible = chunks[i] ~= nil
	end
end

local function rebuild()
	build()
	setText(table.concat(lines, "\n"))
end

local function clip(text)
	if type(setclipboard) == "function" and pcall(setclipboard, text) then return true end
	if type(toclipboard) == "function" and pcall(toclipboard, text) then return true end
	return false
end

copyBtn.MouseButton1Click:Connect(function()
	if clip(view.Text) then
		copyBtn.Text = "Copied"
	else
		copyBtn.Text = "Blocked"
	end
	task.delay(1.4, function() copyBtn.Text = "Copy" end)
end)

rebuildBtn.MouseButton1Click:Connect(function()
	rebuild()
	rebuildBtn.Text = "Done"
	task.delay(1.0, function() rebuildBtn.Text = "Rebuild" end)
end)

for i, b in ipairs(partButtons) do
	b.MouseButton1Click:Connect(function()
		if chunks[i] and clip(chunks[i]) then
			b.Text = "P" .. i .. " ✓"
		else
			b.Text = "P" .. i .. " ✗"
		end
		task.delay(1.2, function() b.Text = "P" .. i end)
	end)
end

stopBtn.MouseButton1Click:Connect(function()
	print("[Probe] terminated")
	pcall(function() gui.Parent = nil end)
	gui:Destroy()
end)

local dragging, dragStart, startPos, dragConn
head.InputBegan:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseButton1
		and input.UserInputType ~= Enum.UserInputType.Touch then return end
	dragging = true
	dragStart = input.Position
	startPos = win.Position
	if dragConn then dragConn:Disconnect() end
	dragConn = game:GetService("UserInputService").InputChanged:Connect(function(move)
		if not dragging then return end
		if move.UserInputType ~= Enum.UserInputType.MouseMovement
			and move.UserInputType ~= Enum.UserInputType.Touch then return end
		local d = move.Position - dragStart
		win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
			startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end)
end)
game:GetService("UserInputService").InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

rebuild()

gui.Parent = playerGui
print("[Probe] ready")