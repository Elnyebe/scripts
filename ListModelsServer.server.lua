-- Junkyard Job Runner (replicates the captured calls)
print("[JobRunner] loading")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local STEP = 0.18
local MAX_LOG = 300

-- ===== part vocabulary =====
local KNOWN_PARTS = {
	wiring = true, intakemanifold = true, exhaustmanifold = true, valvecover = true,
	block = true, engineblock = true, transmission = true, radiator = true,
	battery = true, alternator = true, starter = true, clutch = true,
}

local ALIAS = {
	engineblock = "block",
	intakemanifold = "intakemanifold",
	exhaustmanifold = "exhaustmanifold",
	valvecover = "valvecover",
}

local function norm(s)
	return (tostring(s):lower():gsub("[^%a%d]", ""))
end

local function canonical(s)
	local n = norm(s)
	return ALIAS[n] or n
end

-- ===== remotes =====
local Remotes, Functions, Events
local Accept, Complete, DetachEngine, DetachChassis
local InstallEngine, InstallChassis, Repair

local function bindRemotes()
	Remotes = ReplicatedStorage:WaitForChild("Remotes", 20)
	if not Remotes then return false end
	Functions = Remotes:WaitForChild("Functions", 10)
	Events = Remotes:WaitForChild("Events", 10)
	if not (Functions and Events) then return false end

	Accept = Functions:FindFirstChild("AcceptCustomerJob")
	Complete = Functions:FindFirstChild("CompleteCustomerJob")
	DetachEngine = Functions:FindFirstChild("DetachEnginePart")
	DetachChassis = Functions:FindFirstChild("DetachChassisPart")
	InstallEngine = Functions:FindFirstChild("InstallEngineComponent")
	InstallChassis = Functions:FindFirstChild("InstallChassisPart")
	Repair = Events:FindFirstChild("RepairPart")

	return Accept ~= nil and Complete ~= nil
end

-- ===== safe invoke =====
local function invoke(remote, ...)
	if not remote then
		return false, "remote missing"
	end
	local args = table.pack(...)
	local ok, a, b, c = pcall(function()
		return remote:InvokeServer(table.unpack(args, 1, args.n))
	end)
	if not ok then
		return false, "invoke error: " .. tostring(a)
	end
	return true, a, b, c
end

-- success rules derived from your log
local function detachOk(a, b)
	return a == true or (a == nil and type(b) ~= "string")
end

-- ===== car discovery =====
local function depthOf(inst)
	local d = 0
	local p = inst.Parent
	while p do
		d += 1
		p = p.Parent
	end
	return d
end

local function collectParts(model)
	local map = {}
	local total = 0

	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Model") or d:IsA("Tool") then
			local n = norm(d.Name)
			if KNOWN_PARTS[n] then
				local key = canonical(d.Name)
				if not map[key] then
					map[key] = {}
					total += 1
				end
				table.insert(map[key], d)
			end
		end
	end

	return map, total
end

local function findCandidates()
	local out = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("Model") then
			local parts, count = collectParts(d)
			if count >= 2 then
				table.insert(out, { model = d, parts = parts, count = count })
			end
		end
	end
	table.sort(out, function(x, y)
		if x.count ~= y.count then
			return x.count > y.count
		end
		return depthOf(x.model) > depthOf(y.model)
	end)
	return out
end

local function partFamily(part, car)
	local node = part
	while node and node ~= car do
		local n = norm(node.Name)
		if n:find("chassis", 1, true) then
			return "chassis"
		end
		if n:find("engine", 1, true) then
			return "engine"
		end
		node = node.Parent
	end
	return "engine"
end

-- ===== GUI =====
local existing = playerGui:FindFirstChild("JobRunnerGui")
if existing then
	existing:Destroy()
end

local C = {
	bg = Color3.fromRGB(24, 24, 29),
	header = Color3.fromRGB(34, 34, 40),
	surface = Color3.fromRGB(44, 44, 52),
	hover = Color3.fromRGB(60, 60, 72),
	text = Color3.fromRGB(236, 236, 242),
	muted = Color3.fromRGB(150, 150, 162),
	accent = Color3.fromRGB(90, 120, 255),
	ok = Color3.fromRGB(90, 220, 130),
	bad = Color3.fromRGB(230, 80, 80),
	warn = Color3.fromRGB(255, 200, 90),
}

local W, H = 400, 320

local gui = Instance.new("ScreenGui")
gui.Name = "JobRunnerGui"
gui.ResetOnSpawn = false

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 24, 0, 120)
win.Size = UDim2.fromOffset(W, H)
win.BackgroundColor3 = C.bg
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui

Instance.new("UICorner", win).CornerRadius = UDim.new(0, 12)

local stroke = Instance.new("UIStroke", win)
stroke.Color = Color3.fromRGB(72, 72, 84)
stroke.Thickness = 1
stroke.Transparency = 0.4

local head = Instance.new("Frame")
head.Size = UDim2.new(1, 0, 0, 30)
head.BackgroundColor3 = C.header
head.BorderSizePixel = 0
head.Active = true
head.Parent = win

Instance.new("UICorner", head).CornerRadius = UDim.new(0, 12)

local headCover = Instance.new("Frame")
headCover.Position = UDim2.new(0, 0, 1, -12)
headCover.Size = UDim2.new(1, 0, 0, 12)
headCover.BackgroundColor3 = C.header
headCover.BorderSizePixel = 0
headCover.Parent = head

local title = Instance.new("TextLabel")
title.Text = "Job Runner"
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.new(0, 160, 1, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "idle"
status.Position = UDim2.fromOffset(150, 0)
status.Size = UDim2.new(0, 180, 1, 0)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 10
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = C.muted
status.Parent = head

local uuidBox = Instance.new("TextBox")
uuidBox.Position = UDim2.fromOffset(10, 38)
uuidBox.Size = UDim2.new(1, -20, 0, 28)
uuidBox.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
uuidBox.BorderSizePixel = 0
uuidBox.ClearTextOnFocus = false
uuidBox.Font = Enum.Font.Code
uuidBox.TextSize = 11
uuidBox.TextXAlignment = Enum.TextXAlignment.Left
uuidBox.PlaceholderText = "paste job uuid"
uuidBox.PlaceholderColor3 = C.muted
uuidBox.TextColor3 = C.text
uuidBox.Text = ""
uuidBox.Parent = win

Instance.new("UICorner", uuidBox).CornerRadius = UDim.new(0, 7)

local pad = Instance.new("UIPadding", uuidBox)
pad.PaddingLeft = UDim.new(0, 8)
pad.PaddingRight = UDim.new(0, 8)

local function makeButton(text, x, y, w, color)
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
	b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
	b.MouseLeave:Connect(function() b.BackgroundColor3 = color or C.surface end)
	return b
end

local acceptBtn = makeButton("Accept", 10, 72, 90)
local repairBtn = makeButton("Repair", 104, 72, 90)
local completeBtn = makeButton("Complete", 198, 72, 90)
local autoBtn = makeButton("Auto", 292, 72, 98, C.accent)

local scanBtn = makeButton("Scan", 10, 100, 90)
local detachBtn = makeButton("Detach", 104, 100, 90)
local installBtn = makeButton("Install", 198, 100, 90)
local stopBtn = makeButton("Stop", 292, 100, 98, Color3.fromRGB(90, 40, 40))

local scroller = Instance.new("ScrollingFrame")
scroller.Position = UDim2.fromOffset(10, 132)
scroller.Size = UDim2.new(1, -20, 1, -142)
scroller.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
scroller.BorderSizePixel = 0
scroller.ScrollBarThickness = 4
scroller.CanvasSize = UDim2.new()
scroller.Parent = win

Instance.new("UICorner", scroller).CornerRadius = UDim.new(0, 8)

local spad = Instance.new("UIPadding", scroller)
spad.PaddingTop = UDim.new(0, 6)
spad.PaddingBottom = UDim.new(0, 6)
spad.PaddingLeft = UDim.new(0, 8)
spad.PaddingRight = UDim.new(0, 8)

local logLabel = Instance.new("TextLabel")
logLabel.Size = UDim2.new(1, 0, 0, 0)
logLabel.AutomaticSize = Enum.AutomaticSize.Y
logLabel.BackgroundTransparency = 1
logLabel.Font = Enum.Font.Code
logLabel.TextSize = 11
logLabel.TextXAlignment = Enum.TextXAlignment.Left
logLabel.TextYAlignment = Enum.TextYAlignment.Top
logLabel.TextWrapped = true
logLabel.TextColor3 = C.text
logLabel.Text = ""
logLabel.Parent = scroller

logLabel:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	scroller.CanvasSize = UDim2.new(0, 0, 0, logLabel.AbsoluteSize.Y + 14)
	scroller.CanvasPosition = Vector2.new(0, math.max(0, logLabel.AbsoluteSize.Y - scroller.AbsoluteWindowSize.Y + 14))
end)

local lines = {}

local function log(text, color)
	lines[#lines + 1] = text
	while #lines > MAX_LOG do
		table.remove(lines, 1)
	end
	logLabel.Text = table.concat(lines, "\n")
	status.Text = text
	status.TextColor3 = color or C.muted
	print("[JobRunner] " .. text)
end

-- drag
local dragging, dragStart, startPos
head.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = win.Position
		input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then
				dragging = false
			end
		end)
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if not dragging then return end
	if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then return end
	local delta = input.Position - dragStart
	win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
end)

-- ===== state =====
local car = nil
local carParts = nil
local detached = {}
local busy = false
local stopRequested = false

local function pickCar()
	local cands = findCandidates()
	if #cands == 0 then
		return nil
	end
	return cands[1]
end

local function refreshCar(verbose)
	local best = pickCar()
	if not best then
		if verbose then log("no car with parts found in workspace", C.bad) end
		return nil
	end
	car = best.model
	carParts = best.parts

	if verbose then
		local names = {}
		for k, list in pairs(carParts) do
			table.insert(names, k .. " x" .. #list)
		end
		table.sort(names)
		log("car: " .. car:GetFullName() .. " (" .. best.count .. " parts)")
		log("parts: " .. table.concat(names, ", "))
	end

	return best
end

local function eachPart(fn)
	for name, list in pairs(carParts or {}) do
		for _, inst in ipairs(list) do
			fn(name, inst)
		end
	end
end

-- ===== steps =====
local function doAccept(uuid)
	local ok, a, b = invoke(Accept, uuid)
	if not ok then
		log("accept: " .. tostring(a), C.bad)
		return false
	end
	if a == true then
		log("accept " .. uuid:sub(1, 8) .. "… -> true", C.ok)
		return true
	end
	log("accept -> " .. tostring(a) .. ", " .. tostring(b), C.bad)
	return false
end

local function doRepair()
	if not Repair then
		log("RepairPart remote missing", C.bad)
		return
	end
	if not refreshCar(false) then
		log("no car to repair", C.bad)
		return
	end

	local count = 0
	for name, list in pairs(carParts) do
		for _, inst in ipairs(list) do
			if stopRequested then return end
			local family = partFamily(inst, car)
			local kinds = { "Rust", "Wear" }
			if family == "chassis" or name == "battery" then
				kinds = { "Rust", "Wear", "Charge" }
			end
			for _, kind in ipairs(kinds) do
				Repair:FireServer(inst, kind, nil)
				count += 1
				task.wait(STEP)
			end
			log("repair " .. name .. " (" .. family .. ")")
		end
	end
	log("fired " .. count .. " repair events", C.ok)
end

local function doDetach()
	if not (DetachEngine and DetachChassis) then
		log("detach remotes missing", C.bad)
		return
	end
	if not refreshCar(false) then
		log("no car to detach", C.bad)
		return
	end

	detached = {}
	local pass = 0

	while pass < 6 and not stopRequested do
		pass += 1
		local progressed = false

		for name, list in pairs(carParts) do
			for _, inst in ipairs(list) do
				if stopRequested then return end
				if not detached[inst] then
					local family = partFamily(inst, car)
					local remote = (family == "chassis") and DetachChassis or DetachEngine
					local ok, a, b = invoke(remote, inst)
					if ok and detachOk(a, b) then
						detached[inst] = true
						progressed = true
						log("detached " .. name, C.ok)
					elseif b and type(b) == "string" and b ~= "" then
						log("blocked " .. name .. ": " .. b:gsub("<.->", ""), C.warn)
					end
					task.wait(STEP)
				end
			end
		end

		if not progressed then
			break
		end
	end

	local left = 0
	eachPart(function(_, inst)
		if not detached[inst] then left += 1 end
	end)
	log("detach pass done — " .. left .. " still attached", left == 0 and C.ok or C.warn)
end

local function doInstall()
	if not (InstallEngine and InstallChassis) then
		log("install remotes missing", C.bad)
		return
	end
	if not car then
		log("no car selected", C.bad)
		return
	end

	local list = {}
	eachPart(function(name, inst)
		table.insert(list, { name = name, inst = inst })
	end)

	-- reverse of removal: Block, ValveCover, manifolds, Wiring; free parts last
	local ORDER = { block = 1, valvecover = 2, exhaustmanifold = 3, intakemanifold = 4, wiring = 5, transmission = 6, radiator = 7, battery = 8 }
	table.sort(list, function(x, y)
		return (ORDER[x.name] or 99) < (ORDER[y.name] or 99)
	end)

	for _, item in ipairs(list) do
		if stopRequested then return end
		local family = partFamily(item.inst, car)
		local remote = (family == "chassis") and InstallChassis or InstallEngine
		local ok, a, b = invoke(remote, car, item.inst)
		if ok and a == true then
			log("installed " .. item.name, C.ok)
		else
			log("install " .. item.name .. " -> " .. tostring(a) .. ", " .. tostring(b), C.bad)
		end
		task.wait(STEP)
	end
end

local function doComplete(uuid)
	local ok, a, b = invoke(Complete, uuid)
	if not ok then
		log("complete: " .. tostring(a), C.bad)
		return false
	end
	if a == true then
		log("complete -> true  (job paid)", C.ok)
		return true
	end
	local msg = type(b) == "string" and b:gsub("<.->", "") or tostring(a)
	log("complete -> " .. msg, C.bad)
	return false
end

local function doScan()
	local cands = findCandidates()
	if #cands == 0 then
		log("scan: nothing found — is a customer car spawned?", C.bad)
		return
	end

	for i = 1, math.min(#cands, 4) do
		local cand = cands[i]
		log("[" .. i .. "] " .. cand.model:GetFullName() .. " — " .. cand.count .. " parts")
		for name, list in pairs(cand.parts) do
			for _, inst in ipairs(list) do
				local attrs = {}
				for _, attr in ipairs(inst:GetAttributes()) do
					table.insert(attrs, attr .. "=" .. tostring(inst:GetAttribute(attr)))
				end
				log("    " .. name .. " :: " .. inst.ClassName .. " [" .. inst.Name .. "]"
					.. (#attrs > 0 and ("  {" .. table.concat(attrs, ", ") .. "}") or ""))
			end
		end
	end
end

local function waitForCar(timeout)
	local deadline = os.clock() + timeout
	while os.clock() < deadline do
		local best = refreshCar(false)
		if best then
			return best
		end
		task.wait(0.5)
	end
	return nil
end

-- ===== auto sequence =====
local function runAuto()
	local uuid = uuidBox.Text:gsub("%s", "")
	if #uuid < 30 then
		log("paste a job uuid first", C.bad)
		return
	end

	busy = true
	stopRequested = false

	log("--- auto start ---", C.accent)
	doAccept(uuid)
	task.wait(0.6)

	if not waitForCar(8) then
		log("car never appeared", C.bad)
		busy = false
		return
	end

	doRepair()
	if stopRequested then busy = false return end

	local ok = doComplete(uuid)

	if not ok then
		log("retrying repair after 1.5s…", C.warn)
		task.wait(1.5)
		doRepair()
		doComplete(uuid)
	end

	log("--- auto done ---", C.accent)
	busy = false
end

-- ===== wiring =====
acceptBtn.MouseButton1Click:Connect(function()
	local uuid = uuidBox.Text:gsub("%s", "")
	if #uuid < 30 then
		log("paste a job uuid first", C.bad)
		return
	end
	doAccept(uuid)
end)

repairBtn.MouseButton1Click:Connect(function()
	if busy then return end
	busy = true
	stopRequested = false
	doRepair()
	busy = false
end)

completeBtn.MouseButton1Click:Connect(function()
	local uuid = uuidBox.Text:gsub("%s", "")
	if #uuid < 30 then
		log("paste a job uuid first", C.bad)
		return
	end
	doComplete(uuid)
end)

autoBtn.MouseButton1Click:Connect(function()
	if busy then
		log("already running", C.warn)
		return
	end
	task.spawn(runAuto)
end)

scanBtn.MouseButton1Click:Connect(doScan)

detachBtn.MouseButton1Click:Connect(function()
	if busy then return end
	busy = true
	stopRequested = false
	doDetach()
	busy = false
end)

installBtn.MouseButton1Click:Connect(function()
	if busy then return end
	busy = true
	stopRequested = false
	doInstall()
	busy = false
end)

stopBtn.MouseButton1Click:Connect(function()
	stopRequested = true
	log("stop requested", C.warn)
end)

-- ===== boot =====
task.spawn(function()
	if bindRemotes() then
		log("remotes bound", C.ok)
	else
		log("remotes NOT found — check Remotes.Functions", C.bad)
	end
	refreshCar(true)
end)

gui.Parent = playerGui
print("[JobRunner] ready")