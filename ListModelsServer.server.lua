print("[Probe2] loading")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RFirst = game:GetService("ReplicatedFirst")
local CS = game:GetService("CollectionService")
local UIS = game:GetService("UserInputService")
local SG = game:GetService("StarterGui")
local SP = game:GetService("StarterPack")
local WS = workspace

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local old = playerGui:FindFirstChild("Probe2Gui")
if old then old:Destroy() end

local Rem = RS:FindFirstChild("Remotes")
local RF = Rem and Rem:FindFirstChild("Functions")
local RE = Rem and Rem:FindFirstChild("Events")

local Shared = RS:FindFirstChild("Shared")
local function req(p, n)
	if not p then return nil end
	local c = p:FindFirstChild(n)
	if not c then return nil end
	local ok, m = pcall(require, c)
	if ok and type(m) == "table" then return m end
	return nil
end
local ShopMachines = req(Shared, "ShopMachines")
local DetachedPart = req(Shared, "DetachedPart")

local CHUNK_CHARS = 3200
local MAX_PARTS = 8
local W, H = 780, 600

local C = {
	bg = Color3.fromRGB(20, 20, 25), header = Color3.fromRGB(34, 34, 40),
	surface = Color3.fromRGB(46, 46, 55), hover = Color3.fromRGB(62, 62, 74),
	text = Color3.fromRGB(236, 236, 242), muted = Color3.fromRGB(150, 150, 162),
	accent = Color3.fromRGB(96, 126, 255), ok = Color3.fromRGB(90, 220, 130),
	bad = Color3.fromRGB(225, 70, 70), line = Color3.fromRGB(66, 66, 78),
}

local running = true

local gui = Instance.new("ScreenGui")
gui.Name = "Probe2Gui"
gui.ResetOnSpawn = false

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 30, 0, 50)
win.Size = UDim2.fromOffset(W, H)
win.BackgroundColor3 = C.bg
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui
Instance.new("UICorner", win).CornerRadius = UDim.new(0, 12)
local grad = Instance.new("UIGradient", win)
grad.Color = ColorSequence.new(Color3.fromRGB(24, 24, 30), Color3.fromRGB(14, 14, 18))
grad.Rotation = 90
local stroke = Instance.new("UIStroke", win)
stroke.Color = C.line
stroke.Thickness = 1
stroke.Transparency = 0.35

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
title.Text = "Probe2"
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.fromOffset(100, 30)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "idle"
status.Position = UDim2.fromOffset(110, 0)
status.Size = UDim2.new(1, -230, 1, 0)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 10
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = C.muted
status.Parent = head

local function setStatus(text, color)
	if not running then return end
	status.Text = tostring(text):sub(1, 110)
	status.TextColor3 = color or C.muted
	print("[Probe2] " .. tostring(text))
end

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

local copyBtn = makeButton("Copy", 10, 36, 80, C.accent)
local reloadBtn = makeButton("Refresh", 94, 36, 80)
local stopBtn = makeButton("TERMINATE", W - 110, 36, 100, Color3.fromRGB(120, 40, 40))

local listFrame = Instance.new("ScrollingFrame")
listFrame.Position = UDim2.fromOffset(10, 68)
listFrame.Size = UDim2.fromOffset(170, H - 210)
listFrame.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
listFrame.BorderSizePixel = 0
listFrame.ScrollBarThickness = 4
listFrame.CanvasSize = UDim2.new()
listFrame.Parent = win
Instance.new("UICorner", listFrame).CornerRadius = UDim.new(0, 8)
local lpad = Instance.new("UIPadding", listFrame)
lpad.PaddingTop = UDim.new(0, 6)
lpad.PaddingLeft = UDim.new(0, 6)
local llayout = Instance.new("UIListLayout", listFrame)
llayout.Padding = UDim.new(0, 3)
llayout.SortOrder = Enum.SortOrder.LayoutOrder
llayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	listFrame.CanvasSize = UDim2.new(0, 0, 0, llayout.AbsoluteContentSize.Y + 12)
end)

local viewerFrame = Instance.new("ScrollingFrame")
viewerFrame.Position = UDim2.fromOffset(186, 68)
viewerFrame.Size = UDim2.fromOffset(W - 196, H - 210)
viewerFrame.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
viewerFrame.BorderSizePixel = 0
viewerFrame.ScrollBarThickness = 4
viewerFrame.CanvasSize = UDim2.new()
viewerFrame.Parent = win
Instance.new("UICorner", viewerFrame).CornerRadius = UDim.new(0, 8)
local vpad = Instance.new("UIPadding", viewerFrame)
vpad.PaddingTop = UDim.new(0, 6)
vpad.PaddingLeft = UDim.new(0, 8)

local viewer = Instance.new("TextLabel")
viewer.Size = UDim2.new(1, 0, 0, 0)
viewer.AutomaticSize = Enum.AutomaticSize.Y
viewer.BackgroundTransparency = 1
viewer.Font = Enum.Font.Code
viewer.TextSize = 10
viewer.TextXAlignment = Enum.TextXAlignment.Left
viewer.TextYAlignment = Enum.TextYAlignment.Top
viewer.TextWrapped = true
viewer.TextColor3 = C.text
viewer.Text = "pick a target"
viewer.Parent = viewerFrame
viewer:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	viewerFrame.CanvasSize = UDim2.new(0, 0, 0, viewer.AbsoluteSize.Y + 14)
end)

local hint = Instance.new("TextLabel")
hint.Position = UDim2.fromOffset(10, H - 78)
hint.Size = UDim2.fromOffset(W - 20, 24)
hint.BackgroundTransparency = 1
hint.Font = Enum.Font.Code
hint.TextSize = 10
hint.TextXAlignment = Enum.TextXAlignment.Left
hint.TextTruncate = Enum.TextTruncate.AtEnd
hint.TextColor3 = C.muted
hint.Text = "dock test results appear here"
hint.Parent = win

local testBtns = {}
for i, spec in ipairs({
	{ "Pivot", 10 }, { "Pin", 126 }, { "Touch", 242 }, { "Detach sample", 358 },
}) do
	testBtns[spec[1]] = makeButton(spec[1], spec[2], H - 134, i == 4 and 140 or 110)
end
makeButton("Unpin all", 10, H - 106, 110)
makeButton("Charge test", 126, H - 106, 110)

local partButtons = {}
for i = 1, MAX_PARTS do
	local b = makeButton("P" .. i, 10 + (i - 1) * 93, H - 48, 88)
	b.TextColor3 = Color3.fromRGB(80, 80, 90)
	b.BackgroundColor3 = Color3.fromRGB(34, 34, 40)
	partButtons[i] = b
end

-- ================= helpers =================
local function fire(name, ...)
	if not RE then return false end
	local e = RE:FindFirstChild(name)
	if not e then return false end
	local a = table.pack(...)
	pcall(function() e:FireServer(table.unpack(a, 1, a.n)) end)
	return true
end

local function call(name, ...)
	if not RF then return false, "no Functions" end
	local f = RF:FindFirstChild(name)
	if not f then return false, "no " .. name end
	local a = table.pack(...)
	local ok, r1, r2 = pcall(function() return f:InvokeServer(table.unpack(a, 1, a.n)) end)
	if not ok then return false, tostring(r1) end
	return r1, r2
end

local function arr(t, max)
	local out = {}
	if type(t) ~= "table" then return out end
	local okLen, n = pcall(function() return #t end)
	local limit = (okLen and tonumber(n)) or 0
	for i = 1, (max or 60) do
		local ok, v = pcall(function() return t[i] end)
		if ok and v ~= nil then
			out[#out + 1] = v
			if i > limit then limit = i end
		elseif i > limit and i > 3 then
			break
		end
	end
	return out
end

local function g(t, k)
	if type(t) ~= "table" then return nil end
	local ok, v = pcall(function() return t[k] end)
	if ok then return v end
	return nil
end

local function splitLines(src)
	local out = {}
	for line in (src .. "\n"):gmatch("([^\n]*)\n") do out[#out + 1] = line end
	return out
end

local function readSource(o)
	if type(decompile) ~= "function" then return nil end
	local ok, src = pcall(decompile, o)
	if ok and type(src) == "string" and #src > 0 then return src end
	if type(getscriptbytecode) == "function" then
		local ok2, bc = pcall(getscriptbytecode, o)
		if ok2 and bc then
			local ok3, s2 = pcall(decompile, bc)
			if ok3 and type(s2) == "string" and #s2 > 0 then return s2 end
		end
	end
	return nil
end

local scriptList, scanned = nil, false
local function ensureScripts()
	if scanned then return end
	scanned = true
	local count, okCount = 0, 0
	scriptList = {}
	local roots = {
		player:FindFirstChild("PlayerScripts"), RS, RFirst, SG, SP, playerGui, WS,
	}
	setStatus("scanning all client roots...", C.accent)
	for _, root in ipairs(roots) do
		if root then
			local ok, list = pcall(function() return root:GetDescendants() end)
			if ok then
				for _, o in ipairs(list) do
					if (o:IsA("ModuleScript") or o:IsA("LocalScript") or o:IsA("Script")) and count < 400 then
						count = count + 1
						local src = readSource(o)
						if src then okCount = okCount + 1 end
						scriptList[#scriptList + 1] = {
							full = o:GetFullName(), name = o.Name,
							class = o.ClassName, src = src,
						}
						if count % 10 == 0 then task.wait() end
					end
				end
			end
		end
	end
	setStatus(("scanned %d scripts (%d readable)"):format(count, okCount), okCount > 0 and C.ok or C.bad)
end

local function multiSource(pat, max)
	ensureScripts()
	local out = {}
	for _, e in ipairs(scriptList) do
		local hay = (e.name .. " " .. e.full):lower()
		if hay:find(pat, 1, true) and #out < (max or 3) then
			out[#out + 1] = "===== " .. e.full .. " =====\n" .. (e.src or "<decompile failed>")
		end
	end
	return #out > 0 and table.concat(out, "\n\n") or ("no script matching '" .. pat .. "'")
end

local function searchAll(words, ctx, maxBlocks)
	ensureScripts()
	local out = {}
	for _, e in ipairs(scriptList) do
		if e.src and #out < maxBlocks then
			local lines = splitLines(e.src)
			local hits = {}
			for i, line in ipairs(lines) do
				local low = line:lower()
				for _, w in ipairs(words) do
					if low:find(w:lower(), 1, true) then hits[i] = true break end
				end
			end
			local lastEnd = 0
			for i = 1, #lines do
				if hits[i] and #out < maxBlocks then
					local a = math.max(1, i - ctx)
					local b = math.min(#lines, i + ctx)
					if a > lastEnd then
						out[#out + 1] = "===== " .. e.full .. " :: " .. i .. " ====="
						for j = a, b do out[#out + 1] = ("%4d| %s"):format(j, lines[j]) end
						out[#out + 1] = ""
						lastEnd = b
					end
				end
			end
		end
	end
	return #out > 0 and table.concat(out, "\n") or "no matches"
end

local FIELDS = {
	"Id", "UUID", "Uuid", "ItemId", "PartId", "SKU", "Sku", "SkuId",
	"Category", "EngineCategory", "Class", "Type", "Damage", "Rust", "Condition",
	"IsComplete", "Target", "Payment", "DisplayName", "Name", "ItemName",
	"Count", "Quantity", "Vehicle", "Metadata", "EngineId",
}
local function inlineDump(v)
	if type(v) ~= "table" then return tostring(v) end
	local bits = {}
	for _, k in ipairs(FIELDS) do
		local x = g(v, k)
		if x ~= nil then
			local s = tostring(x)
			if #s > 40 then s = s:sub(1, 37) .. "..." end
			bits[#bits + 1] = k .. "=" .. s
		end
	end
	if #bits == 0 then return "{?}" end
	return "{" .. table.concat(bits, ", ") .. "}"
end

local function getData()
	local mods = player:FindFirstChild("PlayerScripts")
	mods = mods and mods:FindFirstChild("Modules")
	local cd = mods and mods:FindFirstChild("ClientData")
	if not cd then return nil, "ClientData missing" end
	local ok, mod = pcall(require, cd)
	if not ok or type(mod) ~= "table" or type(mod.Get) ~= "function" then
		return nil, "require failed: " .. tostring(mod)
	end
	local ok2, d = pcall(mod.Get, true)
	if not ok2 then return nil, "Get failed: " .. tostring(d) end
	return d
end

local function dataText()
	local d, err = getData()
	if not d then return tostring(err) end
	local out = {}
	for _, key in ipairs({ "Inventory", "PendingDeliveries", "CustomerJobs" }) do
		local v = g(d, key)
		local items = arr(v, 40)
		out[#out + 1] = ("===== %s (%d entries) ====="):format(key, #items)
		for i, item in ipairs(items) do
			if i > 14 then out[#out + 1] = "  ..."; break end
			out[#out + 1] = ("  [%d] %s"):format(i, inlineDump(item))
		end
		if type(v) == "table" then
			for _, sub in ipairs({ "ActiveJobs", "Offers", "Tasks", "Parts", "Items", "RequiredParts", "ChassisParts" }) do
				local sa = arr(g(v, sub), 12)
				if #sa > 0 then
					out[#out + 1] = ("  %s = %d:"):format(sub, #sa)
					for i, s in ipairs(sa) do
						if i > 5 then break end
						out[#out + 1] = "    " .. inlineDump(s)
					end
				end
			end
		end
		out[#out + 1] = ""
	end
	return table.concat(out, "\n")
end

-- ================= machine / loose helpers =================
local function machineModels()
	local out = {}
	local debris = WS:FindFirstChild("__DEBRIS")
	local interiors = debris and debris:FindFirstChild("PlayerShopInteriors")
	if interiors then
		for _, shop in ipairs(interiors:GetChildren()) do
			local mf = shop:FindFirstChild("_MACHINES")
			if mf then
				for _, m in ipairs(mf:GetChildren()) do
					if m:IsA("Model") then out[#out + 1] = m end
				end
			end
		end
	end
	return out
end

local MACHINE_FOR = { Rust = "UltrasonicCleaner", Wear = "PartPolisher", Charge = "BatteryCharger" }
local MACHINE_KEYS = { Rust = { "clean" }, Wear = { "polish" }, Charge = { "charg" } }

local function machineForFactor(factor)
	local list = machineModels()
	if ShopMachines and type(ShopMachines.FindByFactor) == "function" then
		local ok, name = pcall(ShopMachines.FindByFactor, factor)
		if ok and type(name) == "string" then
			for _, m in ipairs(list) do if m.Name == name then return m end end
		end
	end
	local want = MACHINE_FOR[factor]
	if want then
		for _, m in ipairs(list) do if m.Name == want then return m end end
	end
	for _, m in ipairs(list) do
		local okd, def = pcall(function() return ShopMachines and ShopMachines.Get and ShopMachines.Get(m.Name) end)
		if okd and type(def) == "table" and def.Factor == factor then return m end
	end
	for _, m in ipairs(list) do
		local ln = m.Name:lower()
		for _, k in ipairs(MACHINE_KEYS[factor] or {}) do
			if ln:find(k, 1, true) then return m end
		end
	end
	return nil
end

local function looseParts()
	local out, seen = {}, {}
	local function add(d, cat)
		if seen[d] then return end
		seen[d] = true
		out[#out + 1] = {
			inst = d, cat = cat,
			dmg = tonumber(d:GetAttribute("Damage")) or 100,
			rust = tonumber(d:GetAttribute("Rust")) or 0,
		}
	end
	local debris = WS:FindFirstChild("__DEBRIS")
	local loose = debris and debris:FindFirstChild("LooseParts")
	if loose then
		for _, root in ipairs(loose:GetChildren()) do
			for _, d in ipairs(root:GetDescendants()) do
				local cat = d:GetAttribute("EngineCategory")
				if cat and (d:IsA("Model") or d:IsA("BasePart")) then add(d, cat) end
			end
		end
	end
	for _, d in ipairs(CS:GetTagged("DetachedEnginePart")) do
		local cat = d:GetAttribute("EngineCategory")
		if cat then add(d, cat) end
	end
	return out
end

local function pickFor(factor)
	for _, e in ipairs(looseParts()) do
		if factor == "Charge" then
			if e.cat == "Battery" and e.dmg < 100 then return e end
		elseif e.cat ~= "Battery" then
			if factor == "Rust" and e.rust > 0 then return e end
			if factor == "Wear" and (100 - e.dmg - e.rust) > 0 then return e end
		end
	end
	return nil
end

local function condStr(inst)
	return ("dmg=%s rust=%s"):format(tostring(inst:GetAttribute("Damage")), tostring(inst:GetAttribute("Rust")))
end

local function isInside(m, inst)
	if not (ShopMachines and ShopMachines.IsPartInside) then return "?" end
	local ok, r = pcall(ShopMachines.IsPartInside, m, inst, 0)
	return ok and tostring(r) or "err"
end

local function machineInfoText()
	local out = {}
	local sample = looseParts()[1]
	out[#out + 1] = "ShopMachines loaded: " .. tostring(ShopMachines ~= nil)
	out[#out + 1] = "DetachedPart loaded: " .. tostring(DetachedPart ~= nil)
	out[#out + 1] = "sample loose: " .. (sample and (sample.cat .. " " .. condStr(sample.inst)) or "none")
	out[#out + 1] = ""
	for _, factor in ipairs({ "Rust", "Wear", "Charge" }) do
		local m = machineForFactor(factor)
		out[#out + 1] = ("===== %s → %s ====="):format(factor, m and m.Name or "MISSING")
		if m then
			out[#out + 1] = "  full: " .. m:GetFullName()
			local okA, attrs = pcall(function() return m:GetAttributes() end)
			if okA and type(attrs) == "table" then
				local keys = {}
				for k in pairs(attrs) do keys[#keys + 1] = tostring(k) end
				table.sort(keys)
				if #keys == 0 then out[#out + 1] = "  attrs: (none on model)"
				else out[#out + 1] = "  attrs: " .. table.concat(keys, ", ") end
			end
			local ok1, mount1 = pcall(function() return ShopMachines.GetMount(m) end)
			out[#out + 1] = "  GetMount(m): " .. inlineDump(mount1) .. (ok1 and "" or " [err]")
			local ok2, mount2 = pcall(function() return ShopMachines.GetMount(m, sample and sample.inst or nil) end)
			out[#out + 1] = "  GetMount(m,part): " .. inlineDump(mount2) .. (ok2 and "" or " [err]")
			local ok3, vol = pcall(function() return ShopMachines.GetVolume(m) end)
			out[#out + 1] = "  GetVolume(m): " .. inlineDump(vol) .. (ok3 and "" or " [err]")
			if sample then
				local ok4, piv = pcall(function() return ShopMachines.DockPivot(m, sample.inst) end)
				out[#out + 1] = "  DockPivot(m,part): " .. tostring(piv) .. (ok4 and "" or " [err]")
				out[#out + 1] = "  IsPartInside before: " .. isInside(m, sample.inst)
			end
		end
		out[#out + 1] = ""
	end
	return table.concat(out, "\n")
end

local function detachSample()
	local car
	for _, m in ipairs(CS:GetTagged("CustomerJobCar")) do
		if m:IsA("Model") then car = m break end
	end
	if not car then hint.Text = "no job car"; return end
	local target
	for _, d in ipairs(car:GetDescendants()) do
		if d:GetAttribute("EngineCategory") and (tonumber(d:GetAttribute("Rust")) or 0) > 0
			and (d:IsA("Model") or d:IsA("BasePart")) then target = d break end
	end
	if not target then hint.Text = "no rusty installed part"; return end
	local shapes = {
		function() return call("DetachEnginePart", car, target, nil) end,
		function() return call("DetachEnginePart", car, target) end,
		function() return call("DetachEnginePart", target) end,
	}
	for i, fn in ipairs(shapes) do
		fn()
		local t0 = os.clock()
		while os.clock() - t0 < 0.7 and target:IsDescendantOf(car) do task.wait(0.1) end
		if not target:IsDescendantOf(car) then
			hint.Text = ("detached %s via shape %d"):format(tostring(target:GetAttribute("EngineCategory")), i)
			return
		end
	end
	hint.Text = "detach failed (all shapes)"
end

local function unpinAll()
	if not DetachedPart or type(DetachedPart.Unpin) ~= "function" then hint.Text = "no DetachedPart"; return end
	local n = 0
	for _, e in ipairs(looseParts()) do
		local ok, pinned = pcall(function() return DetachedPart.IsPinned and DetachedPart.IsPinned(e.inst) end)
		if ok and pinned then pcall(DetachedPart.Unpin, e.inst); n = n + 1 end
	end
	hint.Text = "unpinned " .. n
end

local function testDock(mode, factor)
	local e = pickFor(factor)
	if not e then hint.Text = "no loose part needing " .. factor; return end
	local m = machineForFactor(factor)
	if not m then hint.Text = "no machine for " .. factor; return end
	local before = condStr(e.inst)
	local insideBefore = isInside(m, e.inst)
	local piv = nil
	if ShopMachines and type(ShopMachines.DockPivot) == "function" then
		local ok, p = pcall(ShopMachines.DockPivot, m, e.inst)
		if ok then piv = p end
	end
	if not piv and ShopMachines and type(ShopMachines.GetMount) == "function" then
		local ok, p = pcall(function() return ShopMachines.GetMount(m) end)
		if ok and typeof(p) == "CFrame" then piv = p end
	end
	if not piv then hint.Text = "no pivot available"; return end
	pcall(function() e.inst:PivotTo(piv) end)
	if mode == "pin" and DetachedPart and type(DetachedPart.Pin) == "function" then
		pcall(DetachedPart.Pin, e.inst, piv)
	end
	if mode == "touch" then fire("TouchLoosePart", e.inst) end
	local t0, changed = os.clock(), false
	for _ = 1, 12 do
		fire("RepairPart", e.inst, factor, nil)
		task.wait(0.35)
		if condStr(e.inst) ~= before then changed = true break end
	end
	hint.Text = ("%s %s: %s → %s | %.1fs | inside %s→%s | pivot=%s"):format(
		mode, factor, before, condStr(e.inst), os.clock() - t0,
		insideBefore, isInside(m, e.inst), tostring(pivot ~= nil))
	if mode == "pin" then pcall(function() DetachedPart.Unpin(e.inst) end) end
end

-- ================= targets =================
local TARGETS = {
	{ name = "1 ShopMachines source", fn = function() return multiSource("shopmachines", 2) end },
	{ name = "2 DetachedPart source", fn = function() return multiSource("detachedpart", 2) end },
	{ name = "3 Repair client source", fn = function() return multiSource("repair", 4) end },
	{ name = "4 Delivery/buy search", fn = function()
		return searchAll({ "BuyStorePart", "OrderStorePart", "WithdrawPart", "OpenPartDelivery", "PreviewJobParts", "OnFloor" }, 8, 14) end },
	{ name = "5 RepairPart/Dock/Touch", fn = function()
		return searchAll({ "RepairPart", "DockPivot", "IsPartInside", "GetMount", "TouchLoosePart", "StoreWrenchPart" }, 10, 16) end },
	{ name = "6 Data snapshot FIXED", fn = dataText },
	{ name = "7 Script index", fn = function()
		ensureScripts()
		local out = { ("%d scripts"):format(#scriptList) }
		for i, e in ipairs(scriptList) do
			out[#out + 1] = ("[%d] %s %s (%d chars)"):format(i, e.class, e.full, e.src and #e.src or 0)
		end
		return table.concat(out, "\n") end },
	{ name = "8 Machine geometry", fn = machineInfoText },
	{ name = "9 CustomerJobCmds source", fn = function() return multiSource("customerjobcmds", 2) end },
}

local results, chunks, rowButtons = {}, {}, {}
local selected = 1

local function tryClipboard(text)
	local setters = {}
	if type(setclipboard) == "function" then setters[#setters + 1] = setclipboard end
	if type(toclipboard) == "function" then setters[#setters + 1] = toclipboard end
	for _, setter in ipairs(setters) do
		local ok = pcall(setter, text)
		if ok then
			if type(getclipboard) == "function" then
				local ok2, got = pcall(getclipboard)
				if ok2 and type(got) == "string" and #got > 0
					and (got == text or got:sub(1, 100) == text:sub(1, 100)) then return true end
			else return true end
		end
	end
	return false
end

local function splitText(text)
	local count = math.clamp(math.ceil(#text / CHUNK_CHARS), 1, MAX_PARTS)
	local per = math.ceil(#text / count)
	local raw, start = {}, 1
	while start <= #text do
		local stop = math.min(start + per - 1, #text)
		if stop < #text then
			local nl = text:find("\n", stop, true)
			if nl and nl - start < per * 1.6 then stop = nl end
		end
		raw[#raw + 1] = text:sub(start, stop)
		start = stop + 1
	end
	chunks = {}
	for i, body in ipairs(raw) do
		chunks[i] = ("===== PART %d/%d =====\n"):format(i, #raw) .. body
	end
	for i, b in ipairs(partButtons) do
		if chunks[i] then
			b.Text, b.TextColor3, b.BackgroundColor3 = "P" .. i, C.text, C.surface
		else
			b.Text, b.TextColor3, b.BackgroundColor3 = "P" .. i, Color3.fromRGB(80, 80, 90), Color3.fromRGB(34, 34, 40)
		end
	end
	return #raw
end

local function selectTarget(index)
	if not running then return end
	selected = index
	for i, b in ipairs(rowButtons) do
		b.BackgroundColor3 = (i == index) and C.accent or C.surface
	end
	local r = results[index]
	if not r then return end
	local text = r.text or ("-- " .. r.name .. ": " .. tostring(r.err))
	viewer.Text = text
	splitText(text)
	setStatus(("%s · %d chars"):format(r.name, #text), r.text and C.ok or C.bad)
end

local function buildAll()
	results = {}
	for index, t in ipairs(TARGETS) do
		local ok, text = pcall(function() return t.fn() end)
		if ok then results[index] = { name = t.name, text = tostring(text) }
		else results[index] = { name = t.name, err = tostring(text) } end
	end
	for _, child in ipairs(listFrame:GetChildren()) do
		if child:IsA("TextButton") then child:Destroy() end
	end
	rowButtons = {}
	for index, t in ipairs(TARGETS) do
		local row = Instance.new("TextButton")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, 0, 0, 28)
		row.BackgroundColor3 = C.surface
		row.BorderSizePixel = 0
		row.AutoButtonColor = false
		row.Font = Enum.Font.Gotham
		row.TextSize = 10
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextTruncate = Enum.TextTruncate.AtEnd
		row.TextColor3 = results[index] and results[index].text and C.ok or C.bad
		row.Text = "  " .. t.name
		row.Parent = listFrame
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)
		local p = Instance.new("UIPadding", row)
		p.PaddingLeft = UDim.new(0, 6)
		row.MouseButton1Click:Connect(function() selectTarget(index) end)
		rowButtons[index] = row
	end
	selectTarget(selected)
end

copyBtn.MouseButton1Click:Connect(function()
	if not running then return end
	local r = results[selected]
	if not r or not r.text then setStatus("nothing to copy", C.bad) return end
	if tryClipboard(r.text) then
		copyBtn.Text = "Copied"
		setStatus("copied " .. #r.text .. " chars", C.ok)
	else
		local n = splitText(r.text)
		copyBtn.Text = "Too long"
		setStatus("use P1-P" .. n, C.accent)
	end
	task.delay(1.5, function() if copyBtn.Parent then copyBtn.Text = "Copy" end end)
end)

reloadBtn.MouseButton1Click:Connect(function()
	if not running then return end
	scanned = false
	scriptList = nil
	task.spawn(buildAll)
end)

for i, b in ipairs(partButtons) do
	b.MouseButton1Click:Connect(function()
		if not running then return end
		local r = results[selected]
		if not r or not r.text then return end
		if #chunks == 0 then splitText(r.text) end
		local text = chunks[i]
		if not text then return end
		if tryClipboard(text) then
			b.Text = "P" .. i .. " ✓"
			setStatus(("part %d/%d copied"):format(i, #chunks), C.ok)
		else
			setStatus("part " .. i .. " blocked", C.bad)
		end
		task.delay(1.4, function() if b.Parent then b.Text = "P" .. i end end)
	end)
end

testBtns["Pivot"].MouseButton1Click:Connect(function() task.spawn(testDock, "pivot", "Rust") end)
testBtns["Pin"].MouseButton1Click:Connect(function() task.spawn(testDock, "pin", "Rust") end)
testBtns["Touch"].MouseButton1Click:Connect(function() task.spawn(testDock, "touch", "Rust") end)
testBtns["Detach sample"].MouseButton1Click:Connect(function() task.spawn(detachSample) end)

for _, b in ipairs(win:GetChildren()) do
	if b:IsA("TextButton") and b.Text == "Unpin all" then
		b.MouseButton1Click:Connect(function() task.spawn(unpinAll) end)
	elseif b:IsA("TextButton") and b.Text == "Charge test" then
		b.MouseButton1Click:Connect(function() task.spawn(testDock, "touch", "Charge") end)
	end
end

stopBtn.MouseButton1Click:Connect(function()
	if not running then return end
	running = false
	print("[Probe2] terminated")
	pcall(function() gui.Parent = nil end)
	gui:Destroy()
end)

local dragging, dragStart, startPos, dragConn
head.InputBegan:Connect(function(input)
	if not running then return end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1
		and input.UserInputType ~= Enum.UserInputType.Touch then return end
	dragging = true
	dragStart = input.Position
	startPos = win.Position
	if dragConn then dragConn:Disconnect() end
	dragConn = UIS.InputChanged:Connect(function(move)
		if not running or not dragging then return end
		if move.UserInputType ~= Enum.UserInputType.MouseMovement
			and move.UserInputType ~= Enum.UserInputType.Touch then return end
		local delta = move.Position - dragStart
		win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X,
			startPos.Y.Scale, startPos.Y.Offset + delta.Y)
	end)
end)
UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
end)

setStatus("building...", C.accent)
task.spawn(buildAll)

gui.Parent = playerGui