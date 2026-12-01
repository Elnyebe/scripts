-- SERVER TALK compact sidebar tabs · INVJOB token + ATTRS probe + copy fallback
print("[ServerTalk] INVJOB loading")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local oldGui = playerGui:FindFirstChild("ServerTalkGui")
if oldGui then
	oldGui:Destroy()
end

local gui = Instance.new("ScreenGui")
gui.Name = "ServerTalkGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 50

local boot = Instance.new("TextLabel")
boot.Position = UDim2.fromOffset(8, 8)
boot.Size = UDim2.fromOffset(360, 36)
boot.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
boot.Font = Enum.Font.Code
boot.TextSize = 9
boot.TextWrapped = true
boot.TextXAlignment = Enum.TextXAlignment.Left
boot.TextColor3 = Color3.fromRGB(255, 120, 120)
boot.Text = "BOOT..."
boot.ZIndex = 100
boot.Parent = gui

local bootOk, bootErr = pcall(function()

local unpackFn = unpack or table.unpack

local NIL_SENTINEL = setmetatable({}, {
	__tostring = function() return "nil" end
})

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
}

local lines = {}
local refresh = function() end

local function talk(msg)
	lines[#lines + 1] = os.date("%H:%M:%S") .. " " .. tostring(msg)
	if #lines > 400 then
		table.remove(lines, 1)
	end
	if refresh then
		pcall(refresh)
	end
end

local function fmtVal(v, depth, seen)
	local t = type(v)

	if t ~= "table" then
		local okInst, isInst = pcall(function()
			local fn = typeof
			return fn and fn(v) == "Instance"
		end)

		if okInst and isInst then
			local okFull, full = pcall(function()
				return v:GetFullName()
			end)

			if okFull then
				return "Instance(" .. tostring(full) .. ")"
			end
		end

		return tostring(v)
	end

	depth = depth or 0
	seen = seen or {}

	if depth >= 4 then return "{...}" end
	if seen[v] then return "<cycle>" end

	seen[v] = true

	local out, n = {}, 0
	for k, val in pairs(v) do
		n = n + 1
		if n > 80 then
			out[#out + 1] = "..."
			break
		end
		out[#out + 1] = tostring(k) .. "=" .. fmtVal(val, depth + 1, seen)
	end

	table.sort(out)
	return "{" .. table.concat(out, ", ") .. "}"
end

local function fmtReturns(ok, ...)
	if not ok then
		return "ERR " .. fmtVal(select(1, ...), 0, {})
	end

	local n = select("#", ...)
	local out = {}

	for i = 1, n do
		out[#out + 1] = "r" .. i .. "=" .. fmtVal(select(i, ...), 0, {})
	end

	return table.concat(out, " ")
end

local function trim(s)
	return tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function field(t, k, d)
	if type(t) ~= "table" then return d end
	local ok, v = pcall(function() return t[k] end)
	if ok and v ~= nil then return v end
	return d
end

local function pfield(t, k, d)
	if not t then return d end
	local ok, v = pcall(function() return t[k] end)
	if ok and v ~= nil then return v end
	return d
end

local function catOf(v)
	if type(v) == "string" then return v end

	if type(v) == "table" then
		return field(v, "Name", nil)
			or field(v, "Id", nil)
			or field(v, "VehicleId", nil)
			or field(v, "Category", nil)
	end

	if v then
		local ok, n = pcall(function() return v.Name end)
		if ok then return tostring(n) end
	end

	return nil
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

local NAME_SET = {
	Block = true,
	EngineBlock = true,
	Battery = true,
	Radiator = true,
	Transmission = true,
	Gearbox = true,
	ValveCover = true,
	Valve = true,
	IntakeManifold = true,
	Intake = true,
	ExhaustManifold = true,
	Exhaust = true,
	Intercooler = true,
	Wiring = true,
	Wire = true,
	Harness = true,
	ECU = true,
}

local function attrOf(inst, name)
	if not inst then return nil end
	local ok, v = pcall(function() return inst:GetAttribute(name) end)
	if ok then return v end
	return nil
end

local function strictCat(inst)
	local raw = attrOf(inst, "EngineCategory")
	if type(raw) == "string" then return canon(raw) end
	return nil
end

local function normalizedName(inst)
	local ok, name = pcall(function() return inst.Name end)
	if not ok or type(name) ~= "string" then return nil end
	return name:gsub("[%s_]+", "")
end

local function exactNameCat(inst, cat)
	local n = normalizedName(inst)
	if n == cat then return cat end
	return nil
end

local function nameCat(inst)
	local n = normalizedName(inst)
	if not n then return nil end
	if not NAME_SET[n] then return nil end
	return canon(n)
end

local function catOfInst(inst)
	return strictCat(inst) or nameCat(inst)
end

local function descOf(inst, root)
	if not inst or not root then return false end
	local ok, r = pcall(function() return inst:IsDescendantOf(root) end)
	return ok and r
end

local function instLabel(v)
	local ok, full = pcall(function() return v:GetFullName() end)
	if ok then return full end
	return tostring(v)
end

local function looseRoot()
	local debris = WS:FindFirstChild("__DEBRIS")
	if not debris then return nil end
	return debris:FindFirstChild("LooseParts")
end

local function resolveIn(root, cat, skip, want)
	if not root or not cat then return nil end

	local function scan(r, extraSkip, wantLimit)
		if not r then return nil end

		local okDesc, desc = pcall(function()
			return r:GetDescendants()
		end)

		if not okDesc then return nil end

		local found = 0

		for pass = 1, 2 do
			for _, d in ipairs(desc) do
				local skipIt = false
				if skip and descOf(d, skip) then skipIt = true end
				if extraSkip and descOf(d, extraSkip) then skipIt = true end

				local exact = exactNameCat(d, cat)
				local match = false

				if pass == 1 then
					match = exact ~= nil
				else
					match = (not exact) and (catOfInst(d) == cat)
				end

				if not skipIt and match then
					local okM, isM = pcall(function() return d:IsA("Model") end)
					local okB, isB = pcall(function() return d:IsA("BasePart") end)

					if (okM and isM) or (okB and isB) then
						local top = d
						local p = d.Parent

						while p and p ~= r and descOf(p, r) do
							if exactNameCat(p, cat) or strictCat(p) == cat then
								top = p
							end
							p = p.Parent
						end

						found = found + 1
						if not wantLimit or found == wantLimit then
							return top
						end
					end
				end
			end
		end

		return nil
	end

	local misc = root:FindFirstChild("Misc")
	if misc then
		local hit = scan(misc, nil, want)
		if hit then return hit end
		return scan(root, misc, want)
	end

	return scan(root, nil, want)
end

local function safeRequire(inst)
	if not inst then return nil end
	local ok, m = pcall(require, inst)
	if ok and type(m) == "table" then return m end
	return nil
end

local PS = player:WaitForChild("PlayerScripts")
local Modules = PS:FindFirstChild("Modules")
local Shared = RS:FindFirstChild("Shared")
local ClientData = safeRequire(Modules and Modules:FindFirstChild("ClientData"))

local cache = { at = 0, d = nil }

local function data(force)
	local now = os.clock()

	if not force and cache.d and now - cache.at < 0.4 then
		return cache.d
	end

	local d = nil

	if ClientData and type(ClientData.Get) == "function" then
		local ok, r = pcall(function() return ClientData.Get(true) end)
		if ok and type(r) == "table" then d = r end
	end

	cache.d, cache.at = d, now
	return d
end

local function activeJob()
	local d = data()
	if not d then return nil end

	local cj = field(d, "CustomerJobs", nil)
	for _, j in ipairs(array(field(cj, "ActiveJobs", nil), 8)) do
		if type(j) == "table" and field(j, "Id", nil) then
			return j
		end
	end

	return nil
end

local function vehicleId(job)
	return catOf(field(job, "Vehicle", nil))
end

local function findCar(job)
	local id = vehicleId(job)
	local root = WS:FindFirstChild("__PLAYERCARS")

	if root and id then
		local c = root:FindFirstChild(id)
		if c then return c end
	end

	local jid = field(job, "Id", nil)
	if not jid then return nil end

	for _, m in ipairs(game:GetService("CollectionService"):GetTagged("CustomerJobCar")) do
		local ok, a = pcall(function() return m:GetAttribute("CustomerJobId") end)
		if ok and a == jid then return m end
	end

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

local function findModule(name)
	local list = {}
	if Shared then list[#list + 1] = Shared:FindFirstChild(name, true) end
	if Modules then list[#list + 1] = Modules:FindFirstChild(name, true) end
	list[#list + 1] = RS:FindFirstChild(name, true)

	for _, inst in ipairs(list) do
		if inst then
			local ok, m = pcall(require, inst)
			if ok and type(m) == "table" then return m end
		end
	end

	return nil
end

local function parseIndexedToken(body)
	local name, idx = body:match("^(.-)#(%d+)$")
	return name or body, idx and tonumber(idx) or nil
end

local function resolveToken(p)
	local c = p:sub(1, 1)

	if c == "@" then
		local body, idx = parseIndexedToken(p:sub(2))
		local loose = looseRoot()

		if loose then
			if idx then
				local n = 0
				for _, d in ipairs(loose:GetDescendants()) do
					if d.Name == body then
						n = n + 1
						if n == idx then return d end
					end
				end
			else
				local hit = loose:FindFirstChild(body, true)
				if hit then return hit end
			end
		end

		return nil

	elseif c == "#" then
		local name = p:sub(2)

		local job = activeJob()
		local car = job and findCar(job)

		if car then
			local hit = car:FindFirstChild(name, true)
			if hit then return hit end
		end

		local cars = WS:FindFirstChild("__PLAYERCARS")
		if cars then return cars:FindFirstChild(name, true) end

		return nil

	elseif c == "!" then
		local key = p:sub(2)
		local d = data(true)
		local cj = type(d) == "table" and field(d, "CustomerJobs", nil) or nil
		local jobs = array(field(cj, "ActiveJobs", nil), 8)

		local job = activeJob()
		local car = job and findCar(job)
		local misc = car and car:FindFirstChild("Misc")

		if key:sub(1, 5) == "part:" then
			local body, idx = parseIndexedToken(key:sub(6))
			return resolveIn(car, canon(body), nil, idx)

		elseif key:sub(1, 7) == "engine:" then
			local body, idx = parseIndexedToken(key:sub(8))
			local engine = misc and misc:FindFirstChild("Engine")
			return resolveIn(engine, canon(body), nil, idx)

		elseif key:sub(1, 8) == "chassis:" then
			local body, idx = parseIndexedToken(key:sub(9))
			local chassis = misc
				and (misc:FindFirstChild("ChassisParts") or misc:FindFirstChild("PartSlot"))
			return resolveIn(chassis, canon(body), nil, idx)

		elseif key:sub(1, 6) == "loose:" then
			local body, idx = parseIndexedToken(key:sub(7))
			local cat = canon(body)
			return resolveIn(looseRoot(), cat, nil, idx)

		elseif key == "job" then
			for _, j in ipairs(jobs) do
				return tostring(field(j, "Id", ""))
			end

		elseif key == "offer" then
			local cjj = field(cj, "Offers", nil)
			for _, o in ipairs(array(cjj, 16)) do
				return tostring(field(o, "Id", ""))
			end

		elseif key == "vehicle" then
			for _, j in ipairs(jobs) do
				return vehicleId(j)
			end

		elseif key == "car" then
			for _, j in ipairs(jobs) do
				local c = findCar(j)
				if c then return c end
			end

		elseif key:sub(1, 7) == "invjob:" then
			local body, idx = parseIndexedToken(key:sub(8))
			local wantName = canon(body)
			local jid = job and field(job, "Id", nil) or nil
			local n = 0

			for _, item in ipairs(array(field(d, "Inventory", nil), 250)) do
				local cjid = pfield(item, "CustomerJobId", nil)

				if cjid ~= nil then
					local matchJob = (not jid) or (tostring(cjid) == tostring(jid))
					local md = pfield(item, "Metadata", nil)
					local iid = pfield(item, "ItemId", pfield(md, "ItemId", nil))
					local matchName = (not wantName)
						or (canon(iid) == wantName)
						or (type(iid) == "string" and iid:find(wantName, 1, true) ~= nil)

					if matchJob and matchName then
						n = n + 1
						if not idx or n == idx then
							return tostring(pfield(item, "UUID", pfield(md, "UUID", "")))
						end
					end
				end
			end

			return nil

		elseif key:sub(1, 3) == "inv" or key:sub(1, 4) == "item" then
			local _, idx = parseIndexedToken(key)
			local n = 0

			for _, item in ipairs(array(field(d, "Inventory", nil), 250)) do
				n = n + 1

				if not idx or n == idx then
					local md = pfield(item, "Metadata", nil)
					return tostring(pfield(item, "UUID", pfield(md, "UUID", "")))
				end
			end

			return nil
		end

		return nil
	end

	return nil
end

local function parseArgs(raw)
	local parts = {}

	for p in tostring(raw or ""):gmatch("[^|]+") do
		p = trim(p)
		if p ~= "" then parts[#parts + 1] = p end
	end

	local target = table.remove(parts, 1)
	local args = { n = 0 }

	for _, p in ipairs(parts) do
		local c = p:sub(1, 1)

		if c == "@" or c == "#" or c == "!" then
			local v = resolveToken(p)
			if v == nil or v == "" then
				talk("[ARG] unresolved " .. p .. " - call cancelled")
				return nil, nil
			end

			talk("[ARG] " .. p .. " -> " .. instLabel(v))
			args.n = args.n + 1
			args[args.n] = v

		elseif p == "true" then
			args.n = args.n + 1
			args[args.n] = true

		elseif p == "false" then
			args.n = args.n + 1
			args[args.n] = false

		elseif p == "nil" then
			args.n = args.n + 1
			args[args.n] = NIL_SENTINEL

		else
			local n = tonumber(p)
			args.n = args.n + 1
			args[args.n] = n or p
		end
	end

	return target, args
end

local function unpackArgs(args)
	local n = type(args) == "table" and (args.n or #args) or 0
	local out = {}

	for i = 1, n do
		local v = args[i]
		if v == NIL_SENTINEL then
			out[i] = nil
		else
			out[i] = v
		end
	end

	return unpackFn(out, 1, n)
end

local function argCount(args)
	if type(args) ~= "table" then return 0 end
	return args.n or #args
end

local function splitN(raw, n)
	local out = {}
	local pos = 1

	for _ = 1, n do
		local s, e = raw:find("|", pos, true)
		if not s then
			out[#out + 1] = trim(raw:sub(pos))
			pos = #raw + 1
			break
		end

		out[#out + 1] = trim(raw:sub(pos, s - 1))
		pos = e + 1
	end

	if pos <= #raw then
		out[#out + 1] = trim(raw:sub(pos))
	end

	return out
end

local function splitLines(raw)
	local out = {}
	for line in tostring(raw or ""):gmatch("[^\r\n]+") do
		line = trim(line)
		if line ~= "" then out[#out + 1] = line end
	end
	return out
end

local buttonColor = setmetatable({}, { __mode = "k" })

local function btn(text, parent, x, y, w, h, color)
	local base = color or C.surf

	local b = Instance.new("TextButton")
	b.Text = text
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h or 20)
	b.BackgroundColor3 = base
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBold
	b.TextSize = 8
	b.TextColor3 = C.text
	b.Parent = parent

	buttonColor[b] = base
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)

	b.MouseEnter:Connect(function()
		b.BackgroundColor3 = C.hover
	end)

	b.MouseLeave:Connect(function()
		b.BackgroundColor3 = buttonColor[b] or base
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
	b.TextSize = 8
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
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)

	return b
end

local function inputBox(parent, x, y, w, h, ph)
	local b = Instance.new("TextBox")
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.BackgroundColor3 = C.surf
	b.BorderSizePixel = 0
	b.Font = Enum.Font.Code
	b.TextSize = 8
	b.TextColor3 = C.text
	b.PlaceholderText = ph or ""
	b.ClearTextOnFocus = false
	b.Parent = parent

	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
	return b
end

local function codeBox(parent, x, y, w, h, ph)
	local b = Instance.new("TextBox")
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
	b.BorderSizePixel = 0
	b.Font = Enum.Font.Code
	b.TextSize = 8
	b.TextXAlignment = Enum.TextXAlignment.Left
	b.TextYAlignment = Enum.TextYAlignment.Top
	b.TextWrapped = true
	b.TextColor3 = Color3.fromRGB(210, 230, 255)
	b.ClearTextOnFocus = false
	b.PlaceholderText = ph or ""
	b.Parent = parent

	pcall(function() b.MultiLine = true end)
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)

	return b
end

local W, H = 480, 350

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
title.Text = "SERVER TALK"
title.Position = UDim2.fromOffset(8, 0)
title.Size = UDim2.fromOffset(90, 26)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 9
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "idle"
status.Position = UDim2.fromOffset(100, 0)
status.Size = UDim2.fromOffset(340, 26)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Code
status.TextSize = 8
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = C.muted
status.Parent = head

local function clip(text)
	if type(setclipboard) == "function" and pcall(setclipboard, text) then
		return true
	end
	if type(toclipboard) == "function" and pcall(toclipboard, text) then
		return true
	end
	return false
end

local function selectAll(box)
	if not box then return false end

	local ok = pcall(function()
		box:CaptureFocus()
		box.SelectionStart = 1
		box.SelectionLength = #box.Text
	end)

	return ok
end

local function copy(text, b, label, source)
	local ok = clip(text)

	if ok then
		if b and b.Parent then
			b.Text = "Copied"
			task.delay(1, function()
				if b.Parent then b.Text = label end
			end)
		end
		status.Text = "copied"
		return true
	end

	if source then
		pcall(selectAll, source)
	end

	if b and b.Parent then
		b.Text = "Select"
		task.delay(1, function()
			if b.Parent then b.Text = label end
		end)
	end

	status.Text = "clipboard blocked - text selected"
	return false
end

local sidebar = Instance.new("Frame")
sidebar.Position = UDim2.fromOffset(6, 32)
sidebar.Size = UDim2.fromOffset(64, H - 38)
sidebar.BackgroundColor3 = C.panel
sidebar.BorderSizePixel = 0
sidebar.Parent = win
Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 5)

local content = Instance.new("Frame")
content.Position = UDim2.fromOffset(74, 32)
content.Size = UDim2.fromOffset(W - 80, H - 38)
content.BackgroundColor3 = C.panel
content.BorderSizePixel = 0
content.Parent = win
Instance.new("UICorner", content).CornerRadius = UDim.new(0, 5)

local tabs, tabBtns = {}, {}
local tabNames = { "SERVER", "SCRIPT", "DATA" }

for i, name in ipairs(tabNames) do
	local p = Instance.new("Frame")
	p.Size = UDim2.fromScale(1, 1)
	p.BackgroundTransparency = 1
	p.Visible = (i == 1)
	p.Parent = content
	tabs[name] = p
end

local function showTab(name)
	for k, p in pairs(tabs) do
		p.Visible = (k == name)
	end

	for k, b in pairs(tabBtns) do
		local c = (k == name) and C.accent or C.surf
		buttonColor[b] = c
		b.BackgroundColor3 = c
	end
end

for i, name in ipairs(tabNames) do
	local tabName = name
	local b = btn(name, sidebar, 4, 6 + (i - 1) * 26, 56, 20, i == 1 and C.accent or C.surf)
	tabBtns[tabName] = b

	b.MouseButton1Click:Connect(function()
		showTab(tabName)
	end)
end

local serverOut = textBox(tabs.SERVER, 4, 4, 392, 140, "server answers")
local input = inputBox(tabs.SERVER, 4, 148, 392, 20, "Remote | arg1 | arg2")
input.Text = ""

local delayBox = inputBox(tabs.SCRIPT, 4, 4, 44, 20, "delay")
delayBox.Text = "0"

local delayHint = Instance.new("TextLabel")
delayHint.Text = "sec/line"
delayHint.Position = UDim2.fromOffset(52, 4)
delayHint.Size = UDim2.fromOffset(60, 20)
delayHint.BackgroundTransparency = 1
delayHint.Font = Enum.Font.Code
delayHint.TextSize = 8
delayHint.TextXAlignment = Enum.TextXAlignment.Left
delayHint.TextColor3 = C.muted
delayHint.Parent = tabs.SCRIPT

local scriptBox = codeBox(tabs.SCRIPT, 4, 28, 392, 160, "FIRE | RepairPart | !loose:Block | Wear | nil")
local scriptOut = textBox(tabs.SCRIPT, 4, 216, 392, 88, "script log")

local dataOut = textBox(tabs.DATA, 4, 30, 392, 88, "data log")

local info = Instance.new("TextLabel")
info.Text = "FIRE | Remote | args\nASK | Remote | args\nMOD | Module.Func | args\nATTR | !loose:Wiring#2\nWAIT | 0.2\nREPEAT | 3 | FIRE | Remote | args\nLOG | text\n-- comment\n\nTokens:\n!job !offer !vehicle !car\n!part:Name !engine:Name !chassis:Name\n!loose:Name !loose:Name#2 #ExactName @Name nil\n!inv  !inv#2  !item#3\n!invjob:Name  !invjob:Name#2\n\nSERVER has ATTR and ATTRS buttons"
info.Position = UDim2.fromOffset(4, 122)
info.Size = UDim2.fromOffset(392, 176)
info.BackgroundTransparency = 1
info.Font = Enum.Font.Code
info.TextSize = 8
info.TextWrapped = true
info.TextXAlignment = Enum.TextXAlignment.Left
info.TextYAlignment = Enum.TextYAlignment.Top
info.TextColor3 = C.muted
info.Parent = tabs.DATA

refresh = function()
	local text = #lines > 0 and table.concat(lines, "\n") or "(empty)"

	if serverOut.Text ~= text then serverOut.Text = text end
	if scriptOut.Text ~= text then scriptOut.Text = text end
	if dataOut.Text ~= text then dataOut.Text = text end
end

local function clearInput()
	input.Text = ""
end

local function performCall(mode, raw)
	local target, args = parseArgs(raw)

	if not target then
		status.Text = "bad command"
		talk("[" .. mode .. "] empty or invalid command")
		return false
	end

	if mode == "ASK" then
		local r = findRemote(target)

		if not r then
			status.Text = "no remote"
			talk("[ASK] " .. target .. " -> REMOTE NOT FOUND")
			return false
		end

		local okEvent, isEvent = pcall(function() return r:IsA("RemoteEvent") end)
		if okEvent and isEvent then
			status.Text = "event - use FIRE"
			talk("[ASK] " .. target .. " -> USE FIRE")
			return false
		end

		status.Text = "calling " .. target

		local ok, a, b, c, d, e = pcall(function()
			return r:InvokeServer(unpackArgs(args))
		end)

		talk(
			"[ASK] "
			.. target
			.. " ("
			.. argCount(args)
			.. " args) -> "
			.. fmtReturns(ok, a, b, c, d, e)
		)

		status.Text = ok and "answer received" or "error received"
		return ok

	elseif mode == "FIRE" then
		local r = findRemote(target)

		if not r then
			status.Text = "no remote"
			talk("[FIRE] " .. target .. " -> REMOTE NOT FOUND")
			return false
		end

		local okFunc, isFunc = pcall(function() return r:IsA("RemoteFunction") end)
		if okFunc and isFunc then
			status.Text = "function - use ASK"
			talk("[FIRE] " .. target .. " -> USE ASK")
			return false
		end

		local ok, err = pcall(function()
			r:FireServer(unpackArgs(args))
		end)

		talk(
			"[FIRE] "
			.. target
			.. " ("
			.. argCount(args)
			.. " args) -> "
			.. (ok and "sent" or ("ERR " .. tostring(err)))
		)

		status.Text = ok and "event fired" or "error received"
		return ok

	elseif mode == "MOD" then
		local parts = {}
		for p in target:gmatch("[^%.]+") do
			parts[#parts + 1] = p
		end

		local modName = table.remove(parts, 1)
		local m = findModule(modName)

		if not m then
			status.Text = "no module"
			talk("[MOD] " .. target .. " -> MODULE NOT FOUND")
			return false
		end

		local fn = m
		for _, k in ipairs(parts) do
			if type(fn) ~= "table" then
				status.Text = "bad path"
				talk("[MOD] " .. target .. " -> BAD PATH")
				return false
			end
			fn = fn[k]
		end

		if type(fn) ~= "function" then
			status.Text = "not a function"
			talk("[MOD] " .. target .. " -> NOT A FUNCTION")
			return false
		end

		local ok, a, b, c, d = pcall(function()
			return fn(unpackArgs(args))
		end)

		talk(
			"[MOD] "
			.. target
			.. " ("
			.. argCount(args)
			.. " args) -> "
			.. fmtReturns(ok, a, b, c, d)
		)

		status.Text = ok and "module answered" or "module error"
		return ok
	end

	return false
end

local function attrLine(inst)
	local ok, attrs = pcall(function()
		local fn = typeof
		if not fn or fn(inst) ~= "Instance" then return nil end
		return inst:GetAttributes()
	end)

	if not ok or type(attrs) ~= "table" then return nil end

	local out = {}
	for k, val in pairs(attrs) do
		out[#out + 1] = tostring(k) .. "=" .. tostring(val)
	end

	table.sort(out)
	return table.concat(out, " | ")
end

local function attrDump(token)
	local v = resolveToken(trim(token))

	if v == nil then
		talk("[ATTR] unresolved " .. tostring(token))
		return false
	end

	local okInst, isInst = pcall(function()
		local fn = typeof
		return fn and fn(v) == "Instance"
	end)

	if not okInst or not isInst then
		talk("[ATTR] not an Instance: " .. tostring(v))
		return false
	end

	talk("[ATTR] " .. instLabel(v))

	local attrs = attrLine(v)
	if attrs and attrs ~= "" then
		talk("[ATTR] " .. attrs)
	else
		talk("[ATTR] (no attributes)")
	end

	return true
end

local function allLooseAttrs()
	local loose = looseRoot()

	if not loose then
		talk("[ATTRS] no LooseParts root")
		return
	end

	local n = 0

	for _, d in ipairs(loose:GetDescendants()) do
		local okM, isM = pcall(function() return d:IsA("Model") end)
		local okB, isB = pcall(function() return d:IsA("BasePart") end)

		if (okM and isM) or (okB and isB) then
			local attrs = attrLine(d)

			if attrs and attrs ~= "" then
				n = n + 1
				talk("[ATTRS] " .. instLabel(d) .. " | " .. attrs)
			end
		end
	end

	status.Text = n .. " loose attr sets"
end

local runGen = 0

local function execOne(line)
	line = trim(line)
	if line == "" or line:sub(1, 2) == "--" then return true end

	local p = splitN(line, 1)
	local mode = p[1]:upper()
	local rest = p[2] or ""

	if mode == "WAIT" then
		local sec = tonumber(rest) or 0
		if sec > 0 then task.wait(sec) else task.wait() end
		talk("[WAIT] " .. tostring(sec))
		return true

	elseif mode == "LOG" then
		talk("[LOG] " .. rest)
		return true

	elseif mode == "CLEAR" then
		lines = {}
		refresh()
		return true

	elseif mode == "REPEAT" then
		local q = splitN(rest, 1)
		local count = math.min(math.max(tonumber(q[1]) or 1, 1), 100)
		local inner = q[2] or ""

		for _ = 1, count do
			execOne(inner)
		end

		return true

	elseif mode == "ATTR" then
		return attrDump(rest)

	elseif mode == "ASK" or mode == "INVOKE" then
		return performCall("ASK", rest)

	elseif mode == "FIRE" then
		return performCall("FIRE", rest)

	elseif mode == "MOD" or mode == "MODULE" then
		return performCall("MOD", rest)
	end

	talk("[RUN] unknown mode: " .. mode)
	return false
end

local function runScript()
	runGen = runGen + 1
	local my = runGen

	local cmds = splitLines(scriptBox.Text)
	if #cmds == 0 then
		talk("[RUN] empty script")
		return
	end

	local delay = tonumber(delayBox.Text) or 0
	if delay < 0 then delay = 0 end

	talk("[RUN] start · " .. #cmds .. " lines · delay=" .. tostring(delay))

	task.spawn(function()
		for i, line in ipairs(cmds) do
			if my ~= runGen then return end

			status.Text = "RUN " .. i .. "/" .. #cmds

			local ok = execOne(line)
			if not ok then
				talk("[RUN] failed line " .. i .. ": " .. line)
			end

			if delay > 0 then
				task.wait(delay)
			else
				task.wait()
			end
		end

		if my == runGen then
			status.Text = "run done"
			talk("[RUN] done")
		end
	end)
end

local function stopScript()
	runGen = runGen + 1
	status.Text = "run stopped"
	talk("[RUN] stopped")
end

local function loadRepairExample()
	scriptBox.Text = table.concat({
		"-- WEAR PASS",
		"FIRE | RepairPart | !loose:Block | Wear | nil",
		"FIRE | RepairPart | !loose:Transmission | Wear | nil",
		"FIRE | RepairPart | !loose:Radiator | Wear | nil",
		"FIRE | RepairPart | !loose:ValveCover | Wear | nil",
		"FIRE | RepairPart | !loose:IntakeManifold | Wear | nil",
		"FIRE | RepairPart | !loose:ExhaustManifold | Wear | nil",
		"FIRE | RepairPart | !loose:Intercooler | Wear | nil",
		"FIRE | RepairPart | !loose:Wiring | Wear | nil",
		"FIRE | RepairPart | !loose:ECU | Wear | nil",
		"-- RUST PASS",
		"FIRE | RepairPart | !loose:Block | Rust | nil",
		"FIRE | RepairPart | !loose:Transmission | Rust | nil",
		"FIRE | RepairPart | !loose:Radiator | Rust | nil",
		"FIRE | RepairPart | !loose:ValveCover | Rust | nil",
		"FIRE | RepairPart | !loose:IntakeManifold | Rust | nil",
		"FIRE | RepairPart | !loose:ExhaustManifold | Rust | nil",
		"FIRE | RepairPart | !loose:Intercooler | Rust | nil",
		"FIRE | RepairPart | !loose:Wiring | Rust | nil",
		"FIRE | RepairPart | !loose:ECU | Rust | nil",
	}, "\n")

	talk("[EXAMPLE] repair script loaded")
	status.Text = "repair example loaded"
end

local function dataDump()
	local d = data(true)
	local found, seen = {}, {}

	local function walk(t, path, depth)
		if type(t) ~= "table" or depth > 3 or #found > 300 then return end
		if seen[t] then return end
		seen[t] = true

		for k, v in pairs(t) do
			local val
			if type(v) == "table" then
				local n = 0
				for _ in pairs(v) do n = n + 1 end
				val = "table{" .. n .. "}"
			else
				val = tostring(v)
			end

			found[#found + 1] = path .. "." .. tostring(k) .. " = " .. val

			if type(v) == "table" and depth < 3 then
				walk(v, path .. "." .. tostring(k), depth + 1)
			end
		end
	end

	walk(d, "ClientData", 0)

	for _, line in ipairs(found) do
		talk("[DATA] " .. line)
	end

	status.Text = #found .. " data lines"
end

local function taskDump()
	local d = data(true)
	local cj = type(d) == "table" and field(d, "CustomerJobs", nil) or nil
	local n = 0

	for _, j in ipairs(array(field(cj, "ActiveJobs", nil), 8)) do
		talk(
			"[JOB] "
			.. tostring(field(j, "Id", "?"))
			.. " veh="
			.. tostring(vehicleId(j))
		)

		for i, t in ipairs(array(field(j, "Tasks", nil), 64)) do
			n = n + 1
			talk(
				"[TASK] "
				.. i
				.. " type="
				.. tostring(field(t, "Type", "?"))
				.. " target="
				.. tostring(catOf(field(t, "Target", nil)))
				.. " done="
				.. tostring(field(t, "IsComplete", field(t, "Complete", nil)))
			)
		end
	end

	status.Text = n .. " tasks"
end

local function partsDump()
	local job = activeJob()
	local car = job and findCar(job)

	if not car then
		talk("[PART] no active job car")
		return
	end

	local okDesc, desc = pcall(function()
		return car:GetDescendants()
	end)

	if not okDesc then
		talk("[PART] scan failed")
		return
	end

	local n = 0

	for _, d in ipairs(desc) do
		local cat = strictCat(d) or nameCat(d)

		if cat then
			n = n + 1
			local okFull, full = pcall(function() return d:GetFullName() end)
			talk(
				"[PART] "
				.. tostring(okFull and full or d.Name)
				.. " | cat="
				.. cat
				.. " | src="
				.. (strictCat(d) and "attr" or "name")
			)
		end
	end

	status.Text = n .. " car parts"
end

local function looseDump()
	local loose = looseRoot()

	if not loose then
		talk("[LOOSE] no LooseParts root")
		return
	end

	local n = 0

	for _, d in ipairs(loose:GetDescendants()) do
		local okM, isM = pcall(function() return d:IsA("Model") end)
		local okB, isB = pcall(function() return d:IsA("BasePart") end)

		if (okM and isM) or (okB and isB) then
			n = n + 1
			local okFull, full = pcall(function() return d:GetFullName() end)

			talk(
				"[LOOSE] "
				.. tostring(okFull and full or d.Name)
				.. " | name="
				.. tostring(d.Name)
				.. " | cat="
				.. tostring(catOfInst(d))
				.. " | dmg="
				.. tostring(attrOf(d, "Damage"))
				.. " | wear="
				.. tostring(attrOf(d, "Wear"))
				.. " | rust="
				.. tostring(attrOf(d, "Rust"))
				.. " | charge="
				.. tostring(attrOf(d, "Charge"))
			)
		end
	end

	status.Text = n .. " loose parts"
end

local function invDump()
	local d = data(true)
	local inv = field(d, "Inventory", nil)
	local items = array(inv, 250)

	if #items == 0 then
		talk("[INV] empty")
		return
	end

	for i, item in ipairs(items) do
		local md = pfield(item, "Metadata", nil)

		talk(
			"[INV] "
			.. i
			.. " uuid="
			.. tostring(pfield(item, "UUID", pfield(md, "UUID", "?")))
			.. " item="
			.. tostring(pfield(item, "ItemId", pfield(md, "ItemId", "?")))
			.. " class="
			.. tostring(pfield(item, "Class", pfield(md, "Class", "?")))
			.. " owner="
			.. tostring(pfield(item, "OwnerUID", pfield(md, "OwnerUID", "?")))
			.. " job="
			.. tostring(pfield(item, "CustomerJobId", pfield(md, "CustomerJobId", "-")))
			.. " name="
			.. tostring(pfield(item, "Name", pfield(md, "Name", "?")))
		)
	end

	status.Text = #items .. " inventory items"
end

local function remoteDump()
	local found, seen = {}, {}

	for _, c in ipairs(RS:GetDescendants()) do
		local ok, cls = pcall(function() return c.ClassName end)

		if ok and (
			cls == "RemoteEvent"
			or cls == "RemoteFunction"
			or cls == "BindableEvent"
			or cls == "BindableFunction"
		) then
			local full = c:GetFullName()
			if not seen[full] then
				seen[full] = true
				found[#found + 1] = full .. " [" .. cls .. "]"
			end
		end
	end

	table.sort(found)

	for _, line in ipairs(found) do
		talk("[DUMP] " .. line)
	end

	status.Text = #found .. " remotes"
end

local copyViewBtn = btn("COPY", tabs.SERVER, 4, 172, 44, 20, C.accent)
copyViewBtn.MouseButton1Click:Connect(function()
	copy(serverOut.Text, copyViewBtn, "COPY", serverOut)
end)

local copyAllBtn = btn("ALL", tabs.SERVER, 52, 172, 40, 20, Color3.fromRGB(65, 85, 145))
copyAllBtn.MouseButton1Click:Connect(function()
	copy(table.concat(lines, "\n"), copyAllBtn, "ALL", serverOut)
end)

btn("CLEAR", tabs.SERVER, 96, 172, 48, 20, C.surf).MouseButton1Click:Connect(function()
	lines = {}
	refresh()
	clearInput()
	status.Text = "idle"
end)

btn("ASK", tabs.SERVER, 148, 172, 40, 20, C.accent).MouseButton1Click:Connect(function()
	local raw = input.Text
	clearInput()
	task.spawn(function() performCall("ASK", raw) end)
end)

btn("FIRE", tabs.SERVER, 192, 172, 40, 20, Color3.fromRGB(70, 90, 150)).MouseButton1Click:Connect(function()
	local raw = input.Text
	clearInput()
	task.spawn(function() performCall("FIRE", raw) end)
end)

btn("MOD", tabs.SERVER, 236, 172, 40, 20, Color3.fromRGB(120, 90, 170)).MouseButton1Click:Connect(function()
	local raw = input.Text
	clearInput()
	task.spawn(function() performCall("MOD", raw) end)
end)

btn("ATTR", tabs.SERVER, 280, 172, 44, 20, Color3.fromRGB(120, 120, 150)).MouseButton1Click:Connect(function()
	local raw = trim(input.Text)
	clearInput()
	attrDump(raw)
end)

btn("ATTRS", tabs.SERVER, 324, 172, 44, 20, Color3.fromRGB(150, 90, 150)).MouseButton1Click:Connect(function()
	lines = {}
	refresh()
	allLooseAttrs()
end)

btn("RUN", tabs.SCRIPT, 4, 192, 44, 20, Color3.fromRGB(45, 120, 70)).MouseButton1Click:Connect(runScript)
btn("STOP", tabs.SCRIPT, 52, 192, 40, 20, Color3.fromRGB(125, 38, 38)).MouseButton1Click:Connect(stopScript)
btn("EXAMPLE", tabs.SCRIPT, 96, 192, 56, 20, Color3.fromRGB(150, 110, 70)).MouseButton1Click:Connect(loadRepairExample)

local copyScriptBtn = btn("COPY", tabs.SCRIPT, 156, 192, 44, 20, Color3.fromRGB(65, 85, 145))
copyScriptBtn.MouseButton1Click:Connect(function()
	copy(scriptBox.Text, copyScriptBtn, "COPY", scriptBox)
end)

btn("CLEAR", tabs.SCRIPT, 204, 192, 48, 20, C.surf).MouseButton1Click:Connect(function()
	scriptBox.Text = ""
	status.Text = "script cleared"
end)

btn("DATA", tabs.DATA, 4, 4, 44, 20, Color3.fromRGB(90, 130, 90)).MouseButton1Click:Connect(dataDump)
btn("TASK", tabs.DATA, 52, 4, 44, 20, Color3.fromRGB(150, 110, 70)).MouseButton1Click:Connect(taskDump)
btn("PARTS", tabs.DATA, 100, 4, 44, 20, Color3.fromRGB(170, 90, 90)).MouseButton1Click:Connect(partsDump)
btn("DUMP", tabs.DATA, 148, 4, 44, 20, C.surf).MouseButton1Click:Connect(remoteDump)
btn("LOOSE", tabs.DATA, 196, 4, 44, 20, Color3.fromRGB(90, 150, 150)).MouseButton1Click:Connect(looseDump)
btn("INV", tabs.DATA, 244, 4, 44, 20, Color3.fromRGB(120, 150, 90)).MouseButton1Click:Connect(invDump)

local copyDataBtn = btn("COPY", tabs.DATA, 292, 4, 44, 20, C.accent)
copyDataBtn.MouseButton1Click:Connect(function()
	copy(table.concat(lines, "\n"), copyDataBtn, "COPY", dataOut)
end)

btn("CLEAR", tabs.DATA, 340, 4, 44, 20, C.surf).MouseButton1Click:Connect(function()
	lines = {}
	refresh()
	status.Text = "idle"
end)

btn("X", head, 444, 3, 26, 20, Color3.fromRGB(125, 38, 38)).MouseButton1Click:Connect(function()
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

showTab("SERVER")

talk("SERVER TALK INVJOB ready")
talk("!invjob:Name only matches the active job's CustomerJobId")
talk("SERVER tab: ATTR dumps one token, ATTRS dumps all loose attributes")
talk("DATA tab now prints job= in INV")
talk("COPY selects text if clipboard is blocked")

boot.Visible = false

end)

if not bootOk then
	boot.Text = "ERROR: " .. tostring(bootErr)
	boot.Visible = true
end

gui.Parent = playerGui