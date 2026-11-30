-- Panel install probe v2 · waits/accepts job
print("[PanelProbe] loading v2")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local old = playerGui:FindFirstChild("PanelProbeGui")
if old then old:Destroy() end

local PS = player:WaitForChild("PlayerScripts")
local Modules = PS:FindFirstChild("Modules")
local Shared = RS:FindFirstChild("Shared")

local function req(parent, name)
	if not parent then return nil end
	local c = parent:FindFirstChild(name)
	if not c then return nil end
	local ok, m = pcall(require, c)
	if ok and type(m) == "table" then return m end
	return nil
end

local ClientData = req(Modules, "ClientData")
local CarAssembly = req(Shared, "CarAssembly")
local BodyPanelCmds = req(Shared, "BodyPanelCmds")

local Rem = RS:FindFirstChild("Remotes")
local RF = Rem and Rem:FindFirstChild("Functions")

local gui
local logLines, LOG_MAX = {}, 300
local missCache = { id = nil, at = 0, list = nil }
local dataCache = { at = 0, data = nil }
local accepted = {}
local invalidateData = function() dataCache.at = 0; dataCache.data = nil end

local function log(msg)
	logLines[#logLines + 1] = ("%s %s"):format(os.date("%H:%M:%S"), tostring(msg))
	if #logLines > LOG_MAX then table.remove(logLines, 1) end
end

local function call(name, ...)
	if not RF then return false, "no Functions" end
	local f = RF:FindFirstChild(name)
	if not f then return false, "no remote " .. name end
	local a = table.pack(...)
	local ok, r1, r2 = pcall(function()
		return f:InvokeServer(table.unpack(a, 1, a.n))
	end)
	invalidateData()
	if not ok then return false, tostring(r1) end
	return r1, r2
end

local function field(t, name, default)
	if type(t) ~= "table" then return default end
	local ok, v = pcall(function() return t[name] end)
	if ok and v ~= nil then return v end
	return default
end

local function safeGet(t, k)
	if type(t) ~= "table" then return nil end
	local ok, v = pcall(function() return t[k] end)
	if ok then return v end
	return nil
end

local function arrItems(t, max)
	max = max or 200
	local out = {}
	if type(t) ~= "table" then return out end
	local okLen, n = pcall(function() return #t end)
	if not okLen or type(n) ~= "number" then n = 0 end
	local limit = math.min(math.max(n, 0), max)
	for i = 1, limit do
		local ok, v = pcall(function() return t[i] end)
		if ok and v ~= nil then out[#out + 1] = v end
	end
	return out
end

local function rawData()
	local now = os.clock()
	if dataCache.data and now - dataCache.at < 0.3 then return dataCache.data end
	local d
	if ClientData and ClientData.Get then
		local ok, r = pcall(ClientData.Get, true)
		if ok and type(r) == "table" then d = r end
	end
	dataCache.data, dataCache.at = d, now
	return d
end

local function customerJobs()
	local d = rawData()
	local cj = d and field(d, "CustomerJobs", nil)
	return type(cj) == "table" and cj or nil
end

local function getActiveJob()
	local cj = customerJobs()
	if not cj then return nil end
	for _, j in ipairs(arrItems(field(cj, "ActiveJobs", nil), 8)) do
		if type(j) == "table" and field(j, "Id", nil) ~= nil then return j end
	end
	return nil
end

local function getOffers()
	local cj = customerJobs()
	if not cj then return {} end
	local out = {}
	for _, o in ipairs(arrItems(field(cj, "Offers", nil), 32)) do
		if type(o) == "table" and field(o, "Id", nil) ~= nil then out[#out + 1] = o end
	end
	return out
end

local function acceptOne()
	local offers = getOffers()
	if #offers == 0 then return false end
	table.sort(offers, function(a, b)
		return (tonumber(field(a, "Payment", 0)) or 0) > (tonumber(field(b, "Payment", 0)) or 0)
	end)
	for _, o in ipairs(offers) do
		local id = field(o, "Id", nil)
		local key = tostring(id)
		if id ~= nil and not accepted[key] then
			accepted[key] = true
			local ok, r1, r2 = call("AcceptCustomerJob", id)
			log(("accept %s $%s → %s %s"):format(tostring(id),
				tostring(field(o, "Payment", "?")), tostring(ok), tostring(r2 or r1)))
			task.wait(0.4)
			return true
		end
	end
	return false
end

local function missingParts(job)
	if not (CarAssembly and CarAssembly.GetMissing) then return {} end
	local v = field(job, "Vehicle", nil)
	if type(v) ~= "table" then return {} end
	local id = field(v, "Id", nil)
	if missCache.id == id and os.clock() - missCache.at < 0.5 then return missCache.list end
	local ok, m = pcall(CarAssembly.GetMissing, id, field(v, "Metadata", nil))
	local list = (ok and type(m) == "table") and arrItems(m, 64) or {}
	missCache.id, missCache.at, missCache.list = id, os.clock(), list
	return list
end

local function findJobCar(jobId)
	if jobId == nil then return nil end
	for _, m in ipairs(CS:GetTagged("CustomerJobCar")) do
		if m:IsA("Model") and m:GetAttribute("CustomerJobId") == jobId then return m end
	end
	return nil
end

local function freshInventory()
	local ok, d = call("GetPlayerData")
	if not ok or type(d) ~= "table" then d = rawData() end
	if type(d) ~= "table" then return {} end
	return arrItems(field(d, "Inventory", nil), 200)
end

local function itemId(item)
	for _, k in ipairs({ "ItemId", "itemId", "SKU", "Sku", "SkuId", "Id" }) do
		local v = safeGet(item, k)
		if typeof(v) == "string" and v ~= "" then return v end
	end
	local md = safeGet(item, "Metadata")
	if type(md) == "table" then
		for _, k in ipairs({ "ItemId", "SKU", "Sku", "Id" }) do
			local v = safeGet(md, k)
			if typeof(v) == "string" and v ~= "" then return v end
		end
	end
	return nil
end

local function itemUUID(item)
	for _, k in ipairs({ "UUID", "Uuid", "uuid", "Guid", "GUID", "Id" }) do
		local v = safeGet(item, k)
		if typeof(v) == "string" and v ~= "" then return v end
	end
	local md = safeGet(item, "Metadata")
	if type(md) == "table" then
		for _, k in ipairs({ "UUID", "Uuid", "Guid", "GUID", "Id" }) do
			local v = safeGet(md, k)
			if typeof(v) == "string" and v ~= "" then return v end
		end
	end
	return nil
end

local function canon(s)
	if type(s) ~= "string" then return nil end
	s = s:gsub("[%s_]+", "")
	return (s:gsub("^%l", string.upper))
end

local function stockPanels(vehicleId)
	if not (BodyPanelCmds and BodyPanelCmds.StockForVehicle) then return {} end
	local ok, stock = pcall(BodyPanelCmds.StockForVehicle, vehicleId)
	if ok and type(stock) == "table" then return stock end
	return {}
end

local function panelMounted(car, slot)
	if not (BodyPanelCmds and BodyPanelCmds.GetMounted) then return nil end
	local ok, m = pcall(BodyPanelCmds.GetMounted, car, slot)
	if ok then return m end
	return nil
end

local function addUnique(out, seen, v)
	if type(v) ~= "string" or v == "" or seen[v] then return end
	seen[v] = true
	out[#out + 1] = v
end

local function candidatesFor(slot, stockId, job)
	local out, seen = {}, {}
	addUnique(out, seen, stockId)

	local ok, res = call("PreviewJobParts", field(job, "Id", nil))
	if ok and type(res) == "table" then
		local a = res
		if type(safeGet(res, "Parts")) == "table" then a = safeGet(res, "Parts")
		elseif type(safeGet(res, "Items")) == "table" then a = safeGet(res, "Items")
		elseif type(safeGet(res, "RequiredParts")) == "table" then a = safeGet(res, "RequiredParts") end
		for _, v in ipairs(arrItems(a, 64)) do
			if type(v) == "table" then
				local iid = field(v, "ItemId", nil) or field(v, "Id", nil)
					or field(v, "SKU", nil) or field(v, "Sku", nil)
				local cat = canon(field(v, "Category", nil)) or canon(field(v, "EngineCategory", nil))
					or canon(field(v, "Name", nil)) or canon(field(v, "DisplayName", nil))
				if cat == canon(slot) then addUnique(out, seen, iid) end
			end
		end
	end

	for _, item in ipairs(freshInventory()) do
		local iid = itemId(item)
		local uuid = itemUUID(item)
		local md = safeGet(item, "Metadata")
		local cat = canon(field(md, "Category", nil)) or canon(field(md, "Name", nil))
			or canon(field(item, "Name", nil))
		if iid == stockId or cat == canon(slot) then
			addUnique(out, seen, iid)
			addUnique(out, seen, uuid)
		end
	end

	return out
end

-- ================= UI =================
local C = {
	bg = Color3.fromRGB(18, 18, 22), header = Color3.fromRGB(30, 30, 36),
	panel = Color3.fromRGB(26, 26, 32), surface = Color3.fromRGB(44, 44, 54),
	hover = Color3.fromRGB(60, 60, 72), text = Color3.fromRGB(238, 238, 244),
	muted = Color3.fromRGB(148, 148, 162), accent = Color3.fromRGB(96, 126, 255),
	ok = Color3.fromRGB(92, 214, 132), bad = Color3.fromRGB(226, 74, 74),
	line = Color3.fromRGB(64, 64, 78),
}

gui = Instance.new("ScreenGui")
gui.Name = "PanelProbeGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 30, 0, 50)
win.Size = UDim2.fromOffset(640, 420)
win.BackgroundColor3 = C.bg
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui
Instance.new("UICorner", win).CornerRadius = UDim.new(0, 12)
local grad = Instance.new("UIGradient", win)
grad.Color = ColorSequence.new(Color3.fromRGB(24, 24, 32), Color3.fromRGB(14, 14, 18))
grad.Rotation = 90
local stroke = Instance.new("UIStroke", win)
stroke.Color = C.line
stroke.Thickness = 1
stroke.Transparency = 0.3

local head = Instance.new("Frame")
head.Size = UDim2.new(1, 0, 0, 32)
head.BackgroundColor3 = C.header
head.BorderSizePixel = 0
head.Active = true
head.Parent = win
Instance.new("UICorner", head).CornerRadius = UDim.new(0, 12)
local cover = Instance.new("Frame")
cover.Position = UDim2.new(0, 0, 1, -12)
cover.Size = UDim2.new(1, 0, 0, 12)
cover.BackgroundColor3 = C.header
cover.BorderSizePixel = 0
cover.Parent = head

local title = Instance.new("TextLabel")
title.Text = "PANEL PROBE v2"
title.Position = UDim2.fromOffset(14, 0)
title.Size = UDim2.fromOffset(150, 32)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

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
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
	b.MouseLeave:Connect(function() b.BackgroundColor3 = color or C.surface end)
	return b
end

button("X", head, 604, 5, 26, 22, Color3.fromRGB(120, 40, 40)).MouseButton1Click:Connect(function()
	gui.Parent = nil
	gui:Destroy()
end)

local body = Instance.new("Frame")
body.Position = UDim2.fromOffset(10, 40)
body.Size = UDim2.fromOffset(620, 370)
body.BackgroundColor3 = C.panel
body.BorderSizePixel = 0
body.Parent = win
Instance.new("UICorner", body).CornerRadius = UDim.new(0, 8)

local logFrame = Instance.new("ScrollingFrame")
logFrame.Position = UDim2.fromOffset(10, 10)
logFrame.Size = UDim2.new(1, -20, 1, -56)
logFrame.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
logFrame.BorderSizePixel = 0
logFrame.ScrollBarThickness = 4
logFrame.CanvasSize = UDim2.new()
logFrame.Parent = body
Instance.new("UICorner", logFrame).CornerRadius = UDim.new(0, 8)

local logLabel = Instance.new("TextLabel")
logLabel.Position = UDim2.fromOffset(8, 6)
logLabel.Size = UDim2.new(1, -16, 0, 0)
logLabel.AutomaticSize = Enum.AutomaticSize.Y
logLabel.BackgroundTransparency = 1
logLabel.Font = Enum.Font.Code
logLabel.TextSize = 10
logLabel.TextXAlignment = Enum.TextXAlignment.Left
logLabel.TextYAlignment = Enum.TextYAlignment.Top
logLabel.TextWrapped = true
logLabel.TextColor3 = C.text
logLabel.Parent = logFrame

local lastLog = nil
local function refreshLog()
	local text = #logLines == 0 and "(empty)" or table.concat(logLines, "\n")
	if text == lastLog then return end
	lastLog = text
	logLabel.Text = text
	logFrame.CanvasSize = UDim2.new(0, 0, 0, math.max(logLabel.TextBounds.Y + 20, 20))
	logFrame.CanvasPosition = Vector2.new(0, math.max(0, logLabel.TextBounds.Y - logFrame.AbsoluteSize.Y + 20))
end

local function clip(text)
	if type(setclipboard) == "function" and pcall(setclipboard, text) then return true end
	if type(toclipboard) == "function" and pcall(toclipboard, text) then return true end
	return false
end

local copyAll = button("Copy log", body, 10, 336, 100, 26, C.accent)
copyAll.MouseButton1Click:Connect(function()
	copyAll.Text = clip(table.concat(logLines, "\n")) and "Copied" or "Blocked"
	task.delay(1.2, function()
		if copyAll.Parent then copyAll.Text = "Copy log" end
	end)
end)

for i = 1, 2 do
	local b = button("P" .. i, body, 118 + (i - 1) * 60, 336, 54, 26, C.surface)
	b.MouseButton1Click:Connect(function()
		local text = table.concat(logLines, "\n")
		local per = math.ceil(#text / 2)
		local chunk = text:sub((i - 1) * per + 1, i * per)
		b.Text = (chunk ~= "" and clip(("===== PART %d/2 =====\n"):format(i) .. chunk))
			and "P" .. i .. " ✓" or "P" .. i .. " ✗"
		task.delay(1.2, function()
			if b.Parent then b.Text = "P" .. i end
		end)
	end)
end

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
		win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
			startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end)
end)
UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

-- ================= probe =================
task.spawn(function()
	while not gui.Parent do task.wait() end

	log("modules: data=" .. tostring(ClientData ~= nil)
		.. " assembly=" .. tostring(CarAssembly ~= nil)
		.. " panels=" .. tostring(BodyPanelCmds ~= nil))

	local job
	for step = 1, 480 do
		job = getActiveJob()
		if job then break end

		if step % 8 == 1 then acceptOne() end

		if step % 40 == 0 then
			local cj = customerJobs()
			log(("waiting job · offers %d · active %d · next %ds")
				:format(#getOffers(),
					#arrItems(cj and field(cj, "ActiveJobs", nil) or nil, 8),
					math.max(0, math.floor((tonumber(field(cj, "NextOfferAt", 0)) or 0) - os.time()))))
		end
		task.wait(0.25)
	end

	if not job then
		log("timeout: no active job after 120s")
		return
	end

	local v = field(job, "Vehicle", nil)
	local vehicleId = type(v) == "table" and field(v, "Id", nil) or nil
	log("job " .. tostring(field(job, "Id", nil)) .. " · vehicle " .. tostring(vehicleId))

	local miss = missingParts(job)
	log("missing " .. #miss .. ": " .. (#miss > 0 and table.concat(miss, ", ") or "none"))

	local car
	for _ = 1, 120 do
		car = findJobCar(field(job, "Id", nil))
		if car then break end
		task.wait(0.25)
	end
	if not car then
		log("no job car after waiting")
		return
	end
	log("car " .. car.Name)

	local stock = stockPanels(vehicleId)
	local slots = {}
	for _, m in ipairs(miss) do
		if typeof(m) == "string" then
			local sid = safeGet(stock, m)
			if typeof(sid) == "string" then slots[#slots + 1] = { slot = m, id = sid } end
		end
	end

	if #slots == 0 then
		log("no missing slot matches BodyPanelCmds.StockForVehicle")
		local sample = {}
		for slot, id in pairs(stock) do
			if typeof(slot) == "string" and typeof(id) == "string" then
				sample[#sample + 1] = slot .. "=" .. id:sub(1, 20)
			end
		end
		log("stock sample: " .. table.concat(sample, ", "))
		return
	end

	local target = slots[1]
	log("probe slot " .. target.slot .. " · stock " .. tostring(target.id))

	local cands = candidatesFor(target.slot, target.id, job)
	log("candidates " .. #cands .. ": " .. table.concat(cands, ", "))

	local shapes = {}
	for _, id in ipairs(cands) do
		shapes[#shapes + 1] = { name = "(car," .. id:sub(1, 12) .. ")", a = { car, id } }
		shapes[#shapes + 1] = { name = "(car," .. id:sub(1, 12) .. ",nil)", a = { car, id, nil } }
		shapes[#shapes + 1] = { name = "(car," .. id:sub(1, 12) .. ",slot)", a = { car, id, target.slot } }
	end

	for i, s in ipairs(shapes) do
		missCache.at = 0
		local beforeMiss = #missingParts(job)

		local ok, r1, r2 = call("InstallBodyPanel", table.unpack(s.a))
		task.wait(0.2)

		missCache.at = 0
		local mounted = panelMounted(car, target.slot) ~= nil
		local afterMiss = #missingParts(job)
		local success = mounted or afterMiss < beforeMiss

		log(("%02d %s → ok=%s r1=%s r2=%s mounted=%s miss %d→%d %s")
			:format(i, s.name, tostring(ok), tostring(r1):sub(1, 100),
				tostring(r2):sub(1, 100), tostring(mounted), beforeMiss, afterMiss,
				success and "SUCCESS" or ""))

		if success then
			log("WINNER " .. s.name)
			break
		end
	end
end)

task.spawn(function()
	while gui.Parent do
		pcall(refreshLog)
		task.wait()
	end
end)

gui.Parent = playerGui