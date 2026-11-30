-- Job Bot v21b - Safe Boot
print("[JobBot] loading v21b")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local PS = player:WaitForChild("PlayerScripts")
local Modules = PS:FindFirstChild("Modules")
local Shared = RS:FindFirstChild("Shared")

local getgenvFn = getgenv or function() return _G end
local G = getgenvFn()

local function cleanupOldTrace()
	local old = G.__UniversalTraceState
	if type(old) ~= "table" then return end
	old.enabled = false
	old.paused = false

	if type(old.conns) == "table" then
		for _, c in ipairs(old.conns) do
			pcall(function() c:Disconnect() end)
		end
	end
	if type(old.globalRestore) == "table" then
		for i = #old.globalRestore, 1, -1 do pcall(old.globalRestore[i]) end
	end
	if type(old.moduleRestore) == "table" then
		for i = #old.moduleRestore, 1, -1 do pcall(old.moduleRestore[i]) end
	end
	if type(old.hooks) == "table" and type(hookfunction) == "function" then
		for _, h in pairs(old.hooks) do
			pcall(function() hookfunction(h.replacement, h.original) end)
		end
	end
end

cleanupOldTrace()

for _, n in ipairs({ "UniversalTraceGui", "RemoteProbeGui", "JobBotGui" }) do
	local g = playerGui:FindFirstChild(n)
	if g then g:Destroy() end
end

local S = {
	enabled = true,
	paused = false,
	busy = false,
	lastJobId = nil,
}
G.__JobBotState = S

local logs = {}
local taskLines = {}
local LOG_MAX = 500
local dirty = true
local copyText = function() end

local C = {
	bg = Color3.fromRGB(18, 18, 22),
	header = Color3.fromRGB(30, 30, 36),
	panel = Color3.fromRGB(26, 26, 32),
	surface = Color3.fromRGB(44, 44, 54),
	hover = Color3.fromRGB(60, 60, 72),
	text = Color3.fromRGB(238, 238, 244),
	muted = Color3.fromRGB(148, 148, 162),
	accent = Color3.fromRGB(96, 126, 255),
	ok = Color3.fromRGB(92, 214, 132),
	bad = Color3.fromRGB(226, 74, 74),
	warn = Color3.fromRGB(230, 170, 70),
	line = Color3.fromRGB(64, 64, 78),
}

local W, H = 760, 520

local gui = Instance.new("ScreenGui")
gui.Name = "JobBotGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 24, 0, 42)
win.Size = UDim2.fromOffset(W, H)
win.BackgroundColor3 = C.bg
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui
Instance.new("UICorner", win).CornerRadius = UDim.new(0, 12)

local grad = Instance.new("UIGradient", win)
grad.Color = ColorSequence.new(Color3.fromRGB(24, 24, 32), Color3.fromRGB(12, 12, 16))
grad.Rotation = 90

local stroke = Instance.new("UIStroke", win)
stroke.Color = C.line
stroke.Thickness = 1
stroke.Transparency = 0.3

local head = Instance.new("Frame")
head.Size = UDim2.new(1, 0, 0, 34)
head.BackgroundColor3 = C.header
head.BorderSizePixel = 0
head.Active = true
head.Parent = win
Instance.new("UICorner", head).CornerRadius = UDim.new(0, 12)

local title = Instance.new("TextLabel")
title.Text = "JOB BOT v21b - SAFE BOOT"
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.fromOffset(220, 34)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local statusLabel = Instance.new("TextLabel")
statusLabel.Text = "loading"
statusLabel.Position = UDim2.fromOffset(238, 0)
statusLabel.Size = UDim2.fromOffset(226, 34)
statusLabel.BackgroundTransparency = 1
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 10
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
statusLabel.TextColor3 = C.muted
statusLabel.Parent = head

local function setStatus(t, color)
	statusLabel.Text = tostring(t):sub(1, 150)
	statusLabel.TextColor3 = color or C.muted
end

local function log(msg)
	if S.paused then return end
	logs[#logs + 1] = ("%s %s"):format(os.date("%H:%M:%S"), tostring(msg))
	if #logs > LOG_MAX then table.remove(logs, 1) end
	dirty = true
end

local function step(name)
	setStatus("STEP " .. name, C.muted)
end

local function button(text, parent, x, y, w, h, color)
	local b = Instance.new("TextButton")
	b.Text = text
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h or 26)
	b.BackgroundColor3 = color or C.surface
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBold
	b.TextSize = 10
	b.TextColor3 = C.text
	b.TextWrapped = true
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)

	b.MouseEnter:Connect(function()
		if b.Parent then b.BackgroundColor3 = C.hover end
	end)
	b.MouseLeave:Connect(function()
		if b.Parent then b.BackgroundColor3 = color or C.surface end
	end)

	return b
end

local copyLogBtn = button("Copy LOG", head, 470, 6, 84, 22, C.accent)
local copyTaskBtn = button("Copy TASKS", head, 560, 6, 92, 22, Color3.fromRGB(70, 90, 150))
local pauseBtn = button("PAUSE", head, 658, 6, 58, 22, Color3.fromRGB(80, 80, 96))
local killBtn = button("KILL", head, 722, 6, 32, 22, Color3.fromRGB(130, 38, 38))

local content = Instance.new("Frame")
content.Position = UDim2.fromOffset(10, 42)
content.Size = UDim2.fromOffset(W - 20, H - 52)
content.BackgroundColor3 = C.panel
content.BorderSizePixel = 0
content.Parent = win
Instance.new("UICorner", content).CornerRadius = UDim.new(0, 8)

local scroll = Instance.new("ScrollingFrame")
scroll.Position = UDim2.fromOffset(10, 10)
scroll.Size = UDim2.new(1, -20, 1, -20)
scroll.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 4
scroll.CanvasSize = UDim2.new()
scroll.Parent = content
Instance.new("UICorner", scroll).CornerRadius = UDim.new(0, 8)

local logBox = Instance.new("TextBox")
logBox.Position = UDim2.fromOffset(8, 6)
logBox.Size = UDim2.new(1, -16, 0, 20)
logBox.BackgroundTransparency = 1
logBox.Font = Enum.Font.Code
logBox.TextSize = 10
logBox.TextXAlignment = Enum.TextXAlignment.Left
logBox.TextYAlignment = Enum.TextYAlignment.Top
logBox.TextWrapped = true
pcall(function() logBox.MultiLine = true end)
pcall(function() logBox.ReadOnly = true end)
pcall(function() logBox.ClearTextOnFocus = false end)
logBox.TextColor3 = C.text
logBox.Text = "(empty)"
logBox.Parent = scroll

local manualFrame = Instance.new("Frame")
manualFrame.Position = UDim2.fromOffset(10, 42)
manualFrame.Size = UDim2.fromOffset(W - 20, H - 52)
manualFrame.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
manualFrame.BorderSizePixel = 0
manualFrame.Visible = false
manualFrame.ZIndex = 20
manualFrame.Parent = win
Instance.new("UICorner", manualFrame).CornerRadius = UDim.new(0, 8)

local manualInfo = Instance.new("TextLabel")
manualInfo.Text = "Clipboard blocked. Select all text below and copy manually."
manualInfo.Position = UDim2.fromOffset(8, 6)
manualInfo.Size = UDim2.new(1, -60, 0, 24)
manualInfo.BackgroundTransparency = 1
manualInfo.Font = Enum.Font.Gotham
manualInfo.TextSize = 10
manualInfo.TextXAlignment = Enum.TextXAlignment.Left
manualInfo.TextColor3 = C.warn
manualInfo.ZIndex = 21
manualInfo.Parent = manualFrame

local manualClose = button("X", manualFrame, W - 70, 6, 40, 22, Color3.fromRGB(120, 40, 40))
manualClose.ZIndex = 21
manualClose.MouseButton1Click:Connect(function()
	manualFrame.Visible = false
end)

local manualBox = Instance.new("TextBox")
manualBox.Position = UDim2.fromOffset(8, 34)
manualBox.Size = UDim2.new(1, -16, 1, -44)
manualBox.BackgroundTransparency = 1
manualBox.Font = Enum.Font.Code
manualBox.TextSize = 10
manualBox.TextXAlignment = Enum.TextXAlignment.Left
manualBox.TextYAlignment = Enum.TextYAlignment.Top
manualBox.TextWrapped = true
pcall(function() manualBox.MultiLine = true end)
pcall(function() manualBox.ClearTextOnFocus = false end)
manualBox.TextColor3 = C.text
manualBox.Text = ""
manualBox.ZIndex = 21
manualBox.Parent = manualFrame

local function setClipboard(text)
	local env = (type(getgenv) == "function" and getgenv()) or _G
	local setters = {}

	local function add(name, fn)
		if type(fn) == "function" then
			setters[#setters + 1] = { name = name, fn = fn }
		end
	end

	add("setclipboard", setclipboard)
	add("toclipboard", toclipboard)
	add("genv.setclipboard", env.setclipboard)
	add("genv.toclipboard", env.toclipboard)

	local syn = env.syn or _G.syn
	if type(syn) == "table" then
		add("syn.set_clipboard", syn.set_clipboard)
		add("syn.setclipboard", syn.setclipboard)
	end

	local fluxus = env.fluxus or _G.fluxus
	if type(fluxus) == "table" then
		add("fluxus.setclipboard", function(s) return fluxus:setclipboard(s) end)
		add("fluxus.set_clipboard", function(s) return fluxus:set_clipboard(s) end)
	end

	for _, s in ipairs(setters) do
		if pcall(s.fn, text) then return true, s.name end
	end

	return false, nil
end

local function saveText(text)
	local env = (type(getgenv) == "function" and getgenv()) or _G
	local name = "JobBot_" .. os.date("%Y%m%d_%H%M%S") .. ".txt"

	if type(writefile) == "function" then
		if pcall(writefile, name, text) then return true, name end
	end

	local syn = env.syn or _G.syn
	if type(syn) == "table" and type(syn.write_file) == "function" then
		if pcall(syn.write_file, name, text) then return true, name end
	end

	return false, nil
end

copyText = function(text, done)
	if type(text) ~= "string" or text == "" then text = "(empty)" end

	local ok, method = setClipboard(text)
	if ok then
		if done then pcall(done, "Copied - " .. method, C.ok) end
		return true
	end

	local saved, fileName = saveText(text)
	manualBox.Text = text
	manualFrame.Visible = true
	pcall(function()
		manualBox:CaptureFocus()
		manualBox.CursorPosition = 1
		manualBox.SelectionStart = 1
		manualBox.SelectionEnd = #text + 1
	end)

	if done then
		if saved then
			pcall(done, "Saved " .. fileName, C.warn)
		else
			pcall(done, "Select text", C.bad)
		end
	end

	return false
end

local function refresh()
	if not dirty then return end
	local text = #logs > 0 and table.concat(logs, "\n") or "(empty)"
	logBox.Text = text
	local h = math.max(#logs * 16 + 20, 20)
	logBox.Size = UDim2.new(1, -16, 0, h)
	scroll.CanvasSize = UDim2.new(0, 0, 0, h + 20)
	dirty = false
end

copyLogBtn.MouseButton1Click:Connect(function()
	copyText(table.concat(logs, "\n"), function(msg, col)
		copyLogBtn.Text = msg
		setStatus(msg, col)
		task.delay(1.3, function()
			if copyLogBtn.Parent then copyLogBtn.Text = "Copy LOG" end
		end)
	end)
end)

copyTaskBtn.MouseButton1Click:Connect(function()
	copyText(table.concat(taskLines, "\n"), function(msg, col)
		copyTaskBtn.Text = msg
		setStatus(msg, col)
		task.delay(1.3, function()
			if copyTaskBtn.Parent then copyTaskBtn.Text = "Copy TASKS" end
		end)
	end)
end)

pauseBtn.MouseButton1Click:Connect(function()
	S.paused = not S.paused
	pauseBtn.Text = S.paused and "RESUME" or "PAUSE"
	setStatus(S.paused and "PAUSED" or "RUNNING", S.paused and C.warn or C.ok)
end)

killBtn.MouseButton1Click:Connect(function()
	S.enabled = false
	cleanupOldTrace()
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

	dragConn = UIS.InputChanged:Connect(function(move)
		if not dragging then return end
		if move.UserInputType ~= Enum.UserInputType.MouseMovement
			and move.UserInputType ~= Enum.UserInputType.Touch then return end

		local d = move.Position - dragStart
		win.Position = UDim2.new(
			startPos.X.Scale,
			startPos.X.Offset + d.X,
			startPos.Y.Scale,
			startPos.Y.Offset + d.Y)
	end)
end)

UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

-- Parent early so the GUI appears even if setup fails.
gui.Parent = playerGui
setStatus("BOOT", C.muted)

local bootOk, bootErr = pcall(function()

step("remotes")
local R = {
	AcceptCustomerJob = RS:FindFirstChild("AcceptCustomerJob", true),
	CompleteCustomerJob = RS:FindFirstChild("CompleteCustomerJob", true),
	DetachEnginePart = RS:FindFirstChild("DetachEnginePart", true),
	DetachChassisPart = RS:FindFirstChild("DetachChassisPart", true),
	RepairPart = RS:FindFirstChild("RepairPart", true),
	InstallEngineComponent = RS:FindFirstChild("InstallEngineComponent", true),
	InstallChassisPart = RS:FindFirstChild("InstallChassisPart", true),
}

step("modules")
local function reqPath(parent, ...)
	local cur = parent
	for _, name in ipairs({ ... }) do
		if not cur then return nil end
		if typeof and typeof(cur) == "Instance" then
			cur = cur:FindFirstChild(name)
		elseif type(cur) == "table" then
			local ok, v = pcall(function() return cur[name] end)
			cur = ok and v or nil
		else
			return nil
		end
	end

	if typeof and typeof(cur) == "Instance" then
		local ok, m = pcall(require, cur)
		if ok then return m end
	end

	return cur
end

local ClientData = reqPath(Modules, "ClientData")
local CarAssembly = reqPath(Shared, "CarAssembly")

step("helpers")
local function safeField(t, k, default)
	if type(t) ~= "table" then return default end
	local ok, v = pcall(function() return t[k] end)
	if ok and v ~= nil then return v end
	return default
end

local function catOf(v)
	if type(v) == "string" then return v end
	if typeof and typeof(v) == "Instance" then
		local ok, c = pcall(function() return v:GetAttribute("EngineCategory") end)
		if ok and c then return tostring(c) end
		local okN, n = pcall(function() return v.Name end)
		return okN and tostring(n) or nil
	end
	if type(v) == "table" then
		return safeField(v, "Name", nil)
			or safeField(v, "Category", nil)
			or safeField(v, "EngineCategory", nil)
			or safeField(v, "Id", nil)
	end
	return nil
end

local function getIndexed(t, i)
	if type(t) ~= "table" then return nil end
	local ok, v = pcall(function() return t[i] end)
	if ok then return v end
	return nil
end

local function indexedLength(t)
	if type(t) ~= "table" then return 0 end
	local ok, n = pcall(function() return #t end)
	if ok and type(n) == "number" then return n end
	return 0
end

local function getData()
	if not ClientData or type(ClientData.Get) ~= "function" then return nil end
	local ok, d = pcall(function() return ClientData.Get(true) end)
	if ok then return d end
	return nil
end

local function getActiveJob(d)
	local cj = safeField(d, "CustomerJobs", nil)
	local arr = safeField(cj, "ActiveJobs", nil)
	for i = 1, indexedLength(arr) do
		local j = getIndexed(arr, i)
		if j then return j end
	end
	return nil
end

local function getFirstOffer(d)
	local cj = safeField(d, "CustomerJobs", nil)
	local arr = safeField(cj, "Offers", nil)
	for i = 1, indexedLength(arr) do
		local o = getIndexed(arr, i)
		if o then return o end
	end
	return nil
end

local function getTasks(job)
	local out = {}
	local arr = safeField(job, "Tasks", nil)
	for i = 1, indexedLength(arr) do
		local t = getIndexed(arr, i)
		if t then out[#out + 1] = t end
	end
	return out
end

local function jobIdOf(job)
	return tostring(safeField(job, "Id", "?"))
end

local function carIdOf(job)
	local v = safeField(job, "Vehicle", nil)
	return tostring(catOf(v) or "?")
end

local function invoke(remote, ...)
	if not remote then return false, "missing remote" end
	local ok, a, b = pcall(function() return remote:InvokeServer(...) end)
	if not ok then return false, tostring(a) end
	return a, b
end

local function fire(remote, ...)
	if not remote then return false end
	local ok = pcall(function() remote:FireServer(...) end)
	return ok
end

step("car scan")
local function findCar(carId)
	local root = WS:FindFirstChild("__PLAYERCARS")
	if not root then return nil end

	local car = root:FindFirstChild(carId)
	if car then return car end

	for _, o in ipairs(root:GetChildren()) do
		if o:IsA("Model") then
			local ok, id = pcall(function() return o:GetAttribute("VehicleId") end)
			if ok and tostring(id) == carId then return o end
		end
	end

	return nil
end

local function waitForCar(carId, timeout)
	local t0 = os.clock()
	while os.clock() - t0 < (timeout or 12) do
		local car = findCar(carId)
		if car then return car end
		task.wait(0.25)
	end
	return nil
end

local function collectCarParts(car)
	local out = {}

	local misc = car and car:FindFirstChild("Misc")
	local engine = misc and misc:FindFirstChild("Engine")

	if engine then
		for _, o in ipairs(engine:GetChildren()) do
			if o:IsA("Model") then
				out[#out + 1] = {
					cat = catOf(o) or o.Name,
					inst = o,
					chassis = false,
				}
			end
		end
	end

	local body = car and car:FindFirstChild("Body")
	if body then
		for _, o in ipairs(body:GetDescendants()) do
			if o:IsA("Model") and catOf(o) == "Battery" then
				out[#out + 1] = {
					cat = "Battery",
					inst = o,
					chassis = true,
				}
			end
		end
	end

	return out
end

local function findEntry(parts, cat)
	for _, e in ipairs(parts) do
		if e.cat == cat then return e end
	end
	return nil
end

local function stillAttached(inst)
	local ok, p = pcall(function() return inst:GetFullName() end)
	return ok and type(p) == "string" and p:find("__PLAYERCARS", 1, true) ~= nil
end

local function findLoosePart(cat)
	local debris = WS:FindFirstChild("__DEBRIS")
	local loose = debris and debris:FindFirstChild("LooseParts")
	if not loose then return nil end

	local best = nil
	for _, folder in ipairs(loose:GetChildren()) do
		for _, o in ipairs(folder:GetDescendants()) do
			if o:IsA("Model") and catOf(o) == cat then
				best = o
			end
		end
	end

	return best
end

step("phase tables")
local DETACH_ORDER = {
	"Battery",
	"Transmission",
	"Radiator",
	"Intercooler",
	"Wiring",
	"IntakeManifold",
	"ExhaustManifold",
	"ValveCover",
	"Block",
}

local REPAIR_ORDER = {
	"Battery",
	"Block",
	"Transmission",
	"Radiator",
	"Intercooler",
	"Wiring",
	"IntakeManifold",
	"ExhaustManifold",
	"ValveCover",
}

local INSTALL_ORDER = {
	"Block",
	"Transmission",
	"Radiator",
	"Battery",
	"ValveCover",
	"ExhaustManifold",
	"IntakeManifold",
	"Intercooler",
	"Wiring",
}

step("job functions")
local function detachAll(parts)
	local loose = {}

	for _, cat in ipairs(DETACH_ORDER) do
		local e = findEntry(parts, cat)
		if e then
			local remote = e.chassis and R.DetachChassisPart or R.DetachEnginePart
			local ok, err = invoke(remote, e.inst)
			log(("DETACH %-16s -> %s"):format(cat,
				ok == false and tostring(err) or "ok"))
			task.wait(0.08)
		end
	end

	for attempt = 1, 3 do
		local pending = {}

		for _, cat in ipairs(DETACH_ORDER) do
			local e = findEntry(parts, cat)
			if e and stillAttached(e.inst) then
				pending[#pending + 1] = cat
			end
		end

		if #pending == 0 then break end

		for _, cat in ipairs(pending) do
			local e = findEntry(parts, cat)
			local remote = e.chassis and R.DetachChassisPart or R.DetachEnginePart
			invoke(remote, e.inst)
			log(("DETACH retry%d %s"):format(attempt, cat))
			task.wait(0.1)
		end
	end

	for _, cat in ipairs(DETACH_ORDER) do
		loose[cat] = findLoosePart(cat)
	end

	return loose
end

local function needsRepair(part, kind)
	if not part then return false end
	local ok, v = pcall(function() return part:GetAttribute(kind) end)
	if not ok or v == nil then return true end
	local n = tonumber(v)
	if not n then return true end
	return n > 0
end

local function repairLoose(loose)
	for pass, kind in ipairs({ "Wear", "Rust" }) do
		for _, cat in ipairs(REPAIR_ORDER) do
			local part = loose[cat]
			if needsRepair(part, kind) then
				fire(R.RepairPart, part, kind, nil)
				log(("REPAIR %-16s %s"):format(cat, kind))
			end
		end
		if pass == 1 then task.wait(8) end
	end

	local battery = loose.Battery
	if needsRepair(battery, "Charge") then
		fire(R.RepairPart, battery, "Charge", nil)
		log("REPAIR Battery        Charge")
	end
end

local function installAll(car, loose)
	for _, cat in ipairs(INSTALL_ORDER) do
		local part = loose[cat]
		if part then
			local remote = cat == "Battery" and R.InstallChassisPart or R.InstallEngineComponent
			local ok, err = invoke(remote, car, part, nil)
			log(("INSTALL %-15s -> %s"):format(cat,
				ok == true and "true" or tostring(err)))
			task.wait(0.08)
		end
	end
end

local function readyToComplete(carId)
	if not CarAssembly or type(CarAssembly.GetMissing) ~= "function" then
		return true
	end

	local ok, missing = pcall(function()
		return CarAssembly.GetMissing(carId, {})
	end)

	if not ok then return true end
	if type(missing) ~= "table" then return true end

	if indexedLength(missing) > 0 then return false end

	local okNext, k = pcall(function() return next(missing) end)
	return not okNext or k == nil
end

local function processJob(job)
	local id = jobIdOf(job)
	local carId = carIdOf(job)

	log(("JOB %s / %s"):format(id:sub(1, 8), carId))
	taskLines = {}

	for _, t in ipairs(getTasks(job)) do
		taskLines[#taskLines + 1] = ("%s:%s:%s"):format(
			tostring(safeField(t, "Type", "?")),
			tostring(catOf(safeField(t, "Target", nil)) or "?"),
			tostring(safeField(t, "IsComplete", false)))
	end

	local car = waitForCar(carId)
	if not car then
		log("JOB SKIPPED - car not found")
		return false
	end

	local parts = collectCarParts(car)
	log(("TEARDOWN %d part(s)"):format(#parts))

	local loose = detachAll(parts)
	repairLoose(loose)
	installAll(car, loose)

	task.wait(0.4)

	if readyToComplete(carId) then
		local ok, err = invoke(R.CompleteCustomerJob, id)
		log(("COMPLETE -> %s"):format(ok == true and "true" or tostring(err)))
		task.wait(1)
		return ok == true
	end

	log("COMPLETE held - GetMissing not empty")
	return false
end

step("main loop")
task.spawn(function()
	while not gui.Parent do task.wait() end

	log("v21b ready - whole-engine teardown")
	log("ignore detach dependency errors - auto retry")

	while gui.Parent and S.enabled do
		if S.enabled and not S.paused then pcall(refresh) end

		if not S.paused and not S.busy then
			local d = getData()

			if d then
				local job = getActiveJob(d)

				if job then
					local id = jobIdOf(job)
					if S.lastJobId ~= id then
						S.lastJobId = id
						S.busy = true
						pcall(processJob, job)
						S.busy = false
						task.wait(1)
					end
				else
					local offer = getFirstOffer(d)
					if offer then
						local offerId = safeField(offer, "Id", nil)
						if offerId then
							local ok = invoke(R.AcceptCustomerJob, tostring(offerId))
							log(("ACCEPT %s -> %s"):format(
								tostring(offerId):sub(1, 8),
								ok == true and "true" or tostring(ok)))
							task.wait(1)
						end
					end
				end
			end
		end

		setStatus(S.paused and "PAUSED" or
			(S.busy and "WORKING" or "IDLE - R" .. #logs),
			S.paused and C.warn or (S.busy and C.accent or C.ok))

		task.wait(0.5)
	end
end)

step("ready")

end)

if not bootOk then
	local msg = "ERROR: " .. tostring(bootErr)
	log(msg)
	setStatus(msg, C.bad)
end

gui.Parent = playerGui