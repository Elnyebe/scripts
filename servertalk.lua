-- STANDALONE AUTO JOB · test run · no hooks · direct remotes only
print("[AutoJob] loading")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "AutoJobGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 60

local boot = Instance.new("TextLabel")
boot.Position = UDim2.fromOffset(8, 8)
boot.Size = UDim2.fromOffset(300, 32)
boot.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
boot.Font = Enum.Font.Code
boot.TextSize = 9
boot.TextWrapped = true
boot.TextColor3 = Color3.fromRGB(255, 120, 120)
boot.Text = "BOOT..."
boot.ZIndex = 100
boot.Parent = gui

local bootOk, bootErr = pcall(function()

local unpackFn = unpack or table.unpack

local C = {
	bg = Color3.fromRGB(16, 16, 20),
	head = Color3.fromRGB(28, 28, 34),
	panel = Color3.fromRGB(24, 24, 30),
	surf = Color3.fromRGB(42, 42, 52),
	hover = Color3.fromRGB(58, 58, 70),
	text = Color3.fromRGB(236, 236, 242),
	muted = Color3.fromRGB(140, 140, 155),
	accent = Color3.fromRGB(90, 120, 255),
	line = Color3.fromRGB(60, 60, 74),
	green = Color3.fromRGB(45, 120, 70),
	red = Color3.fromRGB(125, 38, 38),
}

local W, H = 360, 252
local THROTTLE = 0.2
local runGen = 0

local lines = {}
local refresh = function() end

local function log(msg)
	lines[#lines + 1] = os.date("%H:%M:%S") .. " " .. tostring(msg)
	if #lines > 300 then
		table.remove(lines, 1)
	end
	if refresh then
		pcall(refresh)
	end
end

local function trim(s)
	return tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function fmtv(v)
	if type(v) ~= "table" then
		local ok, isInst = pcall(function()
			local fn = typeof
			return fn and fn(v) == "Instance"
		end)

		if ok and isInst then
			local okFull, full = pcall(function() return v:GetFullName() end)
			if okFull then return "Instance(" .. tostring(full) .. ")" end
		end

		return tostring(v)
	end

	local out, n = {}, 0
	for k, val in pairs(v) do
		n = n + 1
		if n > 30 then
			out[#out + 1] = "..."
			break
		end
		out[#out + 1] = tostring(k) .. "=" .. tostring(val)
	end
	table.sort(out)
	return "{" .. table.concat(out, ", ") .. "}"
end

local function fmtMany(...)
	local p = table.pack(...)
	local out = {}
	for i = 1, p.n do
		out[#out + 1] = fmtv(p[i])
	end
	return table.concat(out, " ")
end

local function field(t, k, d)
	if type(t) ~= "table" then return d end
	local ok, v = pcall(function() return t[k] end)
	if ok and v ~= nil then return v end
	return d
end

local function array(t, max)
	max = max or 64
	local out = {}
	if type(t) ~= "table" then return out end

	local ok, n = pcall(function() return #t end)
	if not ok or type(n) ~= "number" then n = 0 end

	for i = 1, math.min(n, max) do
		local o, v = pcall(function() return t[i] end)
		if o and v then out[#out + 1] = v end
	end

	return out
end

local function canon(c)
	if type(c) ~= "string" then return nil end
	local t = c:gsub("[%s_]+", "")
	t = t:gsub("^%l", string.upper)

	if t == "EngineBlock" then return "Block" end
	if t == "Intake" then return "IntakeManifold" end
	if t == "Exhaust" then return "ExhaustManifold" end
	if t == "Valve" then return "ValveCover" end
	if t == "Wire" or t == "Harness" then return "Wiring" end
	if t == "Gearbox" then return "Transmission" end

	return t
end

local function safeRequire(inst)
	if not inst then return nil end
	local ok, m = pcall(require, inst)
	if ok and type(m) == "table" then return m end
	return nil
end

local function findRemote(name)
	local rem = RS:FindFirstChild("Remotes")
	local f = rem and rem:FindFirstChild("Functions")
	local e = rem and rem:FindFirstChild("Events")

	return (f and f:FindFirstChild(name))
		or (e and e:FindFirstChild(name))
		or RS:FindFirstChild(name, true)
end

local function invoke(name, ...)
	local r = findRemote(name)

	if not r then
		log("[ASK] " .. name .. " -> NO REMOTE")
		return nil
	end

	local p = table.pack(pcall(function()
		return r:InvokeServer(...)
	end))

	if not p[1] then
		log("[ASK] " .. name .. " -> ERR " .. tostring(p[2]))
		return nil
	end

	log(
		"[ASK] " .. name .. " (" .. select("#", ...) .. " args) -> "
		.. fmtMany(unpackFn(p, 2, p.n))
	)

	return unpackFn(p, 2, p.n)
end

local function fire(name, ...)
	local r = findRemote(name)

	if not r then
		log("[FIRE] " .. name .. " -> NO REMOTE")
		return false
	end

	local ok, err = pcall(function()
		r:FireServer(...)
	end)

	log(
		"[FIRE] " .. name .. " -> "
		.. (ok and "sent" or ("ERR " .. tostring(err)))
	)

	return ok
end

local PS = player:FindFirstChild("PlayerScripts")
local Modules = PS and PS:FindFirstChild("Modules")
local Shared = RS:FindFirstChild("Shared")

local ClientData = safeRequire(Modules and Modules:FindFirstChild("ClientData"))
	or safeRequire(Shared and Shared:FindFirstChild("ClientData"))

local function data()
	if not ClientData or type(ClientData.Get) ~= "function" then return nil end
	local ok, d = pcall(function() return ClientData.Get(true) end)
	if ok and type(d) == "table" then return d end
	return nil
end

local function activeJob()
	local d = data()
	if not d then return nil, nil end

	local cj = field(d, "CustomerJobs", nil)

	for _, j in ipairs(array(field(cj, "ActiveJobs", nil), 8)) do
		local id = field(j, "Id", nil)
		if id then return j, tostring(id) end
	end

	return nil, nil
end

local function firstOffer()
	local d = data()
	if not d then return nil end

	local cj = field(d, "CustomerJobs", nil)

	for _, o in ipairs(array(field(cj, "Offers", nil), 16)) do
		local id = field(o, "Id", nil)
		if id then return tostring(id) end
	end

	return nil
end

local function vehicleId(job)
	local v = field(job, "Vehicle", nil)
	if type(v) == "string" then return v end
	if type(v) == "table" then
		return field(v, "Name", field(v, "Id", field(v, "VehicleId", nil)))
	end
	return nil
end

local function findCar(job)
	local id = vehicleId(job)
	local cars = WS:FindFirstChild("__PLAYERCARS")

	if cars and id then
		local c = cars:FindFirstChild(id)
		if c then return c end
	end

	return nil
end

local function looseRoot()
	local debris = WS:FindFirstChild("__DEBRIS")
	if not debris then return nil end
	return debris:FindFirstChild("LooseParts")
end

local function findLoose(cat, jobId)
	local root = looseRoot()
	if not root then return nil end

	local want = canon(cat)
	if not want then return nil end

	local best, bestScore = nil, -1

	for _, d in ipairs(root:GetDescendants()) do
		local okCjid, cjid = pcall(function() return d:GetAttribute("CustomerJobId") end)

		if okCjid and cjid == jobId then
			local okEc, ec = pcall(function() return d:GetAttribute("EngineCategory") end)
			local okSlot, slot = pcall(function() return d:GetAttribute("ChassisPartSlot") end)

			if (okEc and canon(ec) == want) or (okSlot and canon(slot) == want) then
				local score = 0

				local okUsed, used = pcall(function() return d:GetAttribute("IsUsedPart") end)
				if okUsed and used == false then score = score + 2 end

				local okDmg, dmg = pcall(function() return d:GetAttribute("Damage") end)
				if okDmg and (tonumber(dmg) or 0) >= 100 then score = score + 1 end

				if score > bestScore then
					best, bestScore = d, score
				end
			end
		end
	end

	return best
end

local function findInstalled(car, cat)
	if not car then return nil end

	local want = canon(cat)
	if not want then return nil end

	for _, d in ipairs(car:GetDescendants()) do
		local okEc, ec = pcall(function() return d:GetAttribute("EngineCategory") end)
		local okSlot, slot = pcall(function() return d:GetAttribute("ChassisPartSlot") end)

		if (okEc and canon(ec) == want) or (okSlot and canon(slot) == want) then
			return d
		end
	end

	return nil
end

local INSTALL_ORDER = {
	{ cat = "Block", fn = "InstallEngineComponent", detach = "DetachEnginePart" },
	{ cat = "Transmission", fn = "InstallEngineComponent", detach = "DetachEnginePart" },
	{ cat = "IntakeManifold", fn = "InstallEngineComponent", detach = "DetachEnginePart" },
	{ cat = "Wiring", fn = "InstallEngineComponent", detach = "DetachEnginePart" },
	{ cat = "ExhaustManifold", fn = "InstallEngineComponent", detach = "DetachEnginePart" },
	{ cat = "Radiator", fn = "InstallEngineComponent", detach = "DetachEnginePart" },
	{ cat = "Intercooler", fn = "InstallEngineComponent", detach = "DetachEnginePart" },
	{ cat = "ValveCover", fn = "InstallEngineComponent", detach = "DetachEnginePart" },
	{ cat = "Battery", fn = "InstallChassisPart", detach = "DetachChassisPart" },
}

local function waitForParts(jobId, my)
	for attempt = 1, 75 do
		if my ~= runGen then return false end

		local missing = {}

		for _, e in ipairs(INSTALL_ORDER) do
			if not findLoose(e.cat, jobId) then
				missing[#missing + 1] = e.cat
			end
		end

		if #missing == 0 then
			log("[WAIT] all customer parts spawned")
			return true
		end

		if attempt == 1 or attempt % 10 == 0 then
			log("[WAIT] parts pending: " .. table.concat(missing, ", "))
		end

		task.wait(THROTTLE)
	end

	log("[WAIT] timed out waiting for parts")
	return false
end

local function detachAll(car, my)
	if not car then
		log("[DETACH] no active car")
		return false
	end

	log("[DETACH] removing old installed parts")

	for _, e in ipairs(INSTALL_ORDER) do
		if my ~= runGen then return false end

		local installed = findInstalled(car, e.cat)

		if installed then
			invoke(e.detach, installed)
			task.wait(THROTTLE)
		end
	end

	return true
end

local function installAll(car, jobId, my)
	if not car then
		log("[INSTALL] no active car")
		return false
	end

	log("[INSTALL] customer parts")

	for _, e in ipairs(INSTALL_ORDER) do
		if my ~= runGen then return false end

		local part = findLoose(e.cat, jobId)

		if not part then
			log("[INSTALL] missing loose " .. e.cat)
		else
			if e.cat == "Battery" then
				local okDmg, dmg = pcall(function() return part:GetAttribute("Damage") end)
				if okDmg and (tonumber(dmg) or 0) < 100 then
					fire("RepairPart", part, "Charge", nil)
					task.wait(THROTTLE)
				end
			end

			if findInstalled(car, e.cat) then
				log("[INSTALL] skip " .. e.cat .. " already installed")
			else
				invoke(e.fn, car, part, nil)
				task.wait(THROTTLE)
			end
		end
	end

	return true
end

local function runJob(my)
	log("[RUN] start")

	local job, jobId = activeJob()

	if not job then
		local offerId = firstOffer()

		if not offerId then
			log("[RUN] no active job and no offer")
			return
		end

		log("[RUN] accepting " .. offerId)
		invoke("AcceptCustomerJob", offerId)

		for _ = 1, 50 do
			if my ~= runGen then return end
			job, jobId = activeJob()
			if job and jobId then break end
			task.wait(THROTTLE)
		end
	end

	if not job or not jobId then
		log("[RUN] no job after accept")
		return
	end

	log("[RUN] job " .. jobId)

	local okOrder, orderData = invoke("OrderJobParts", jobId)
	if okOrder == nil then
		log("[RUN] order failed")
		return
	end

	local deliveryId = nil

	if type(orderData) == "table" then
		deliveryId = field(orderData, "Id", nil)
	else
		deliveryId = orderData
	end

	if not deliveryId then
		log("[RUN] no delivery id")
		return
	end

	invoke("OpenPartDelivery", tostring(deliveryId))

	if not waitForParts(jobId, my) then return end

	local car = findCar(job)

	if not detachAll(car, my) then return end
	if not installAll(car, jobId, my) then return end

	task.wait(THROTTLE)

	invoke("CompleteCustomerJob", jobId)

	log("[RUN] done")
end

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 8, 0, 24)
win.Size = UDim2.fromOffset(W, H)
win.BackgroundColor3 = C.bg
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui

Instance.new("UICorner", win).CornerRadius = UDim.new(0, 8)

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
head.Size = UDim2.new(1, 0, 0, 26)
head.BackgroundColor3 = C.head
head.BorderSizePixel = 0
head.Active = true
head.Parent = win
Instance.new("UICorner", head).CornerRadius = UDim.new(0, 8)

local title = Instance.new("TextLabel")
title.Text = "AUTO JOB"
title.Position = UDim2.fromOffset(8, 0)
title.Size = UDim2.fromOffset(80, 26)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 9
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "off"
status.Position = UDim2.fromOffset(92, 0)
status.Size = UDim2.fromOffset(190, 26)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Code
status.TextSize = 8
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = C.muted
status.Parent = head

local function btn(text, parent, x, y, w, h, color)
	local b = Instance.new("TextButton")
	b.Text = text
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.BackgroundColor3 = color or C.surf
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBold
	b.TextSize = 8
	b.TextColor3 = C.text
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)

	b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
	b.MouseLeave:Connect(function() b.BackgroundColor3 = color or C.surf end)

	return b
end

local logBox = Instance.new("TextBox")
logBox.Position = UDim2.fromOffset(4, 4)
logBox.Size = UDim2.fromOffset(266, 180)
logBox.BackgroundColor3 = Color3.fromRGB(13, 13, 17)
logBox.BorderSizePixel = 0
logBox.Font = Enum.Font.Code
logBox.TextSize = 8
logBox.TextXAlignment = Enum.TextXAlignment.Left
logBox.TextYAlignment = Enum.TextYAlignment.Top
logBox.TextWrapped = true
logBox.TextColor3 = C.text
logBox.ClearTextOnFocus = false
logBox.Text = ""
logBox.Parent = win
pcall(function() logBox.MultiLine = true end)
pcall(function() logBox.ReadOnly = true end)
Instance.new("UICorner", logBox).CornerRadius = UDim.new(0, 5)

local delayBox = Instance.new("TextBox")
delayBox.Position = UDim2.fromOffset(278, 4)
delayBox.Size = UDim2.fromOffset(44, 20)
delayBox.BackgroundColor3 = C.surf
delayBox.BorderSizePixel = 0
delayBox.Font = Enum.Font.Code
delayBox.TextSize = 8
delayBox.TextColor3 = C.text
delayBox.Text = "0.2"
delayBox.ClearTextOnFocus = false
delayBox.Parent = win
Instance.new("UICorner", delayBox).CornerRadius = UDim.new(0, 4)

local delayHint = Instance.new("TextLabel")
delayHint.Text = "throttle"
delayHint.Position = UDim2.fromOffset(278, 26)
delayHint.Size = UDim2.fromOffset(60, 14)
delayHint.BackgroundTransparency = 1
delayHint.Font = Enum.Font.Code
delayHint.TextSize = 7
delayHint.TextXAlignment = Enum.TextXAlignment.Left
delayHint.TextColor3 = C.muted
delayHint.Parent = win

local function clip(text)
	if type(setclipboard) == "function" and pcall(setclipboard, text) then return true end
	if type(toclipboard) == "function" and pcall(toclipboard, text) then return true end
	return false
end

local function copyLog(b)
	local text = table.concat(lines, "\n")

	if clip(text) then
		b.Text = "Copied"
		status.Text = "copied"
	else
		pcall(function()
			logBox:CaptureFocus()
			logBox.SelectionStart = 1
			logBox.SelectionLength = #logBox.Text
		end)
		b.Text = "Select"
		status.Text = "clipboard blocked - text selected"
	end

	task.delay(1, function()
		if b.Parent then b.Text = "COPY" end
	end)
end

btn("START", win, 278, 48, 54, 20, C.green).MouseButton1Click:Connect(function()
	runGen = runGen + 1
	local my = runGen

	THROTTLE = tonumber(delayBox.Text) or 0.2
	if THROTTLE < 0 then THROTTLE = 0 end

	status.Text = "running"
	lines = {}
	refresh()

	task.spawn(function()
		runJob(my)
		if my == runGen then status.Text = "done" end
	end)
end)

btn("STOP", win, 278, 72, 54, 20, C.red).MouseButton1Click:Connect(function()
	runGen = runGen + 1
	status.Text = "stopped"
	log("[RUN] stopped")
end)

local copyBtn = btn("COPY", win, 278, 96, 54, 20, C.accent)
copyBtn.MouseButton1Click:Connect(function()
	copyLog(copyBtn)
end)

btn("CLEAR", win, 278, 120, 54, 20, C.surf).MouseButton1Click:Connect(function()
	lines = {}
	refresh()
	status.Text = "idle"
end)

local info = Instance.new("TextLabel")
info.Text = "flow:\naccept → order → deliver\ndetach → install new parts\ncomplete\n\nfilter:\nCustomerJobId == job\nIsUsedPart == false"
info.Position = UDim2.fromOffset(278, 148)
info.Size = UDim2.fromOffset(90, 96)
info.BackgroundTransparency = 1
info.Font = Enum.Font.Code
info.TextSize = 7
info.TextWrapped = true
info.TextXAlignment = Enum.TextXAlignment.Left
info.TextYAlignment = Enum.TextYAlignment.Top
info.TextColor3 = C.muted
info.Parent = win

btn("X", head, 444, 3, 26, 20, C.red).MouseButton1Click:Connect(function()
	runGen = runGen + 1
	pcall(function() gui.Parent = nil end)
	gui:Destroy()
end)

local dragging, dragStart, startPos, dragConn

head.InputBegan:Connect(function(inputObj)
	if inputObj.UserInputType ~= Enum.UserInputType.MouseButton1
		and inputObj.UserInputType ~= Enum.UserInputType.Touch then
		return
	end

	dragging = true
	dragStart = inputObj.Position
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

UIS.InputEnded:Connect(function(inputObj)
	if inputObj.UserInputType == Enum.UserInputType.MouseButton1
		or inputObj.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

refresh = function()
	local text = #lines > 0 and table.concat(lines, "\n") or "(empty)"
	if logBox.Text ~= text then logBox.Text = text end
end

log("AUTO JOB ready")
log("AUTO is OFF - click START")
log("throttle: " .. tostring(THROTTLE))

boot.Visible = false

end)

if not bootOk then
	boot.Text = "ERROR: " .. tostring(bootErr)
	boot.Visible = true
end

gui.Parent = playerGui