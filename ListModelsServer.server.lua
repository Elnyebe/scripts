-- Safe Recon v9 · no require hook
print("[SafeRecon] loading v9")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")

local plr = Players.LocalPlayer
local playerGui = plr:WaitForChild("PlayerGui")

local oldGui = playerGui:FindFirstChild("SafeReconGui")
if oldGui then oldGui:Destroy() end

local unpackFn = table.unpack or unpack

local function pack(...)
	return { n = select("#", ...), ... }
end

local function upk(a, from)
	return unpackFn(a, from or 1, a.n)
end

-- ================= UI =================

local W, H = 680, 460

local gui = Instance.new("ScreenGui")
gui.Name = "SafeReconGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true

local win = Instance.new("Frame")
win.Size = UDim2.fromOffset(W, H)
win.Position = UDim2.fromOffset(18, 38)
win.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui

-- show immediately
gui.Parent = playerGui

Instance.new("UICorner", win).CornerRadius = UDim.new(0, 12)

local head = Instance.new("Frame")
head.Size = UDim2.new(1, 0, 0, 34)
head.BackgroundColor3 = Color3.fromRGB(32, 32, 38)
head.BorderSizePixel = 0
head.Active = true
head.Parent = win
Instance.new("UICorner", head).CornerRadius = UDim.new(0, 12)

local title = Instance.new("TextLabel")
title.Text = "SAFE RECON v9"
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.fromOffset(130, 34)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = Color3.fromRGB(240, 240, 246)
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "starting"
status.Position = UDim2.fromOffset(140, 0)
status.Size = UDim2.new(1, -340, 1, 0)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 10
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = Color3.fromRGB(150, 150, 164)
status.Parent = head

local errLabel = Instance.new("TextLabel")
errLabel.Text = ""
errLabel.Position = UDim2.fromOffset(10, 40)
errLabel.Size = UDim2.fromOffset(W - 20, 28)
errLabel.BackgroundColor3 = Color3.fromRGB(60, 25, 25)
errLabel.BorderSizePixel = 0
errLabel.Font = Enum.Font.Code
errLabel.TextSize = 9
errLabel.TextWrapped = true
errLabel.TextColor3 = Color3.fromRGB(255, 190, 190)
errLabel.Visible = false
errLabel.Parent = win
Instance.new("UICorner", errLabel).CornerRadius = UDim.new(0, 6)

local function showErr(e)
	errLabel.Text = tostring(e):sub(1, 240)
	errLabel.Visible = true
end

local function btn(text, parent, x, y, w, h, color)
	local b = Instance.new("TextButton")
	b.Text = text
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.BackgroundColor3 = color or Color3.fromRGB(46, 46, 56)
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBold
	b.TextSize = 10
	b.TextColor3 = Color3.fromRGB(240, 240, 246)
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	return b
end

local pauseBtn = btn("PAUSE", head, W - 200, 6, 60, 22)
local clearBtn = btn("CLEAR", head, W - 132, 6, 52, 22)
local killBtn = btn("KILL", head, W - 72, 6, 48, 22, Color3.fromRGB(130, 38, 38))

local filterFrame = Instance.new("Frame")
filterFrame.Position = UDim2.fromOffset(10, 76)
filterFrame.Size = UDim2.fromOffset(W - 20, 30)
filterFrame.BackgroundColor3 = Color3.fromRGB(26, 26, 32)
filterFrame.BorderSizePixel = 0
filterFrame.Parent = win
Instance.new("UICorner", filterFrame).CornerRadius = UDim.new(0, 6)

local filterBtns = {}
local filter = "ALL"

for i, name in ipairs({ "ALL", "REM", "MOD", "EVT", "GLB" }) do
	local b = btn(name, filterFrame, 6 + (i - 1) * 82, 3, 76, 24,
		i == 1 and Color3.fromRGB(70, 100, 220) or Color3.fromRGB(46, 46, 56))
	filterBtns[name] = b
end

local logBox = Instance.new("TextBox")
logBox.Position = UDim2.fromOffset(10, 114)
logBox.Size = UDim2.fromOffset(W - 20, H - 188)
logBox.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
logBox.BorderSizePixel = 0
logBox.Font = Enum.Font.Code
logBox.TextSize = 10
logBox.TextXAlignment = Enum.TextXAlignment.Left
logBox.TextYAlignment = Enum.TextYAlignment.Top
logBox.TextWrapped = true
logBox.TextColor3 = Color3.fromRGB(240, 240, 246)
logBox.Text = "(empty)"
logBox.Parent = win
Instance.new("UICorner", logBox).CornerRadius = UDim.new(0, 6)

pcall(function()
	logBox.MultiLine = true
	logBox.ReadOnly = true
	logBox.ClearTextOnFocus = false
end)

local lines = {}
local paused = false

local function currentText()
	local out = {}
	for _, e in ipairs(lines) do
		if filter == "ALL" or e.cat == filter then
			out[#out + 1] = e.text
		end
	end
	return table.concat(out, "\n")
end

local function refresh()
	local s = currentText()
	logBox.Text = s == "" and "(empty)" or s
end

local function add(cat, msg)
	if paused then return end

	lines[#lines + 1] = {
		cat = cat,
		text = ("%s %-5s %s"):format(os.date("%H:%M:%S"), cat, tostring(msg)),
	}

	if #lines > 700 then table.remove(lines, 1) end
	refresh()
end

local function clip(s)
	if setclipboard and pcall(setclipboard, s) then return true end
	if toclipboard and pcall(toclipboard, s) then return true end
	return false
end

btn("Copy", win, 10, H - 66, 90, 26, Color3.fromRGB(70, 100, 220)).MouseButton1Click:Connect(function()
	local ok = clip(currentText())
	status.Text = ok and ("copied " .. filter) or "clipboard blocked"
	status.TextColor3 = ok and Color3.fromRGB(92, 214, 132) or Color3.fromRGB(226, 74, 74)
end)

for i = 1, 4 do
	local b = btn("P" .. i, win, 108 + (i - 1) * 58, H - 66, 50, 26)
	b.MouseButton1Click:Connect(function()
		local s = currentText()
		local per = math.ceil(#s / 4)
		local chunk = s:sub((i - 1) * per + 1, i * per)
		local ok = chunk ~= "" and clip("===== " .. filter .. " PART " .. i .. "/4 =====\n" .. chunk)
		b.Text = "P" .. i .. (ok and " ✓" or " ✗")
		task.delay(1, function()
			if b.Parent then b.Text = "P" .. i end
		end)
	end)
end

for name, b in pairs(filterBtns) do
	b.MouseButton1Click:Connect(function()
		filter = name
		for k, x in pairs(filterBtns) do
			x.BackgroundColor3 = k == name and Color3.fromRGB(70, 100, 220) or Color3.fromRGB(46, 46, 56)
		end
		refresh()
	end)
end

pauseBtn.MouseButton1Click:Connect(function()
	paused = not paused
	pauseBtn.Text = paused and "RESUME" or "PAUSE"
	pauseBtn.BackgroundColor3 = paused and Color3.fromRGB(150, 100, 40) or Color3.fromRGB(46, 46, 56)
	status.Text = paused and "PAUSED" or "RECORDING"
	status.TextColor3 = paused and Color3.fromRGB(230, 170, 70) or Color3.fromRGB(92, 214, 132)
end)

clearBtn.MouseButton1Click:Connect(function()
	lines = {}
	refresh()
	status.Text = "cleared"
	status.TextColor3 = Color3.fromRGB(150, 150, 164)
end)

-- ================= state =================

local state = _G.__SafeReconV9 or {}
_G.__SafeReconV9 = state

state.conns = state.conns or {}
state.restores = state.restores or {}
state.hooks = state.hooks or {}
state.listened = state.listened or setmetatable({}, { __mode = "k" })

local function restoreAll()
	for _, c in ipairs(state.conns) do
		pcall(function() c:Disconnect() end)
	end
	state.conns = {}

	for i = #state.restores, 1, -1 do
		pcall(state.restores[i])
	end
	while #state.restores > 0 do state.restores[#state.restores] = nil end

	if type(hookfunction) == "function" then
		for _, h in pairs(state.hooks) do
			pcall(function() hookfunction(h.repl, h.orig) end)
		end
	end
	state.hooks = {}
	state.listened = setmetatable({}, { __mode = "k" })
end

killBtn.MouseButton1Click:Connect(function()
	restoreAll()
	gui:Destroy()
end)

-- ================= safe formatting =================

local function isInst(o)
	if typeof then return typeof(o) == "Instance" end
	local ok, c = pcall(function() return o.ClassName end)
	return ok and type(c) == "string"
end

local function path(o)
	if isInst(o) then
		local okName, n = pcall(function() return o.Name end)
		local okClass, c = pcall(function() return o.ClassName end)
		return (okClass and c or "Inst") .. ":" .. tostring(okName and n or "?")
	end
	return tostring(o)
end

local function short(v, d, seen)
	d = d or 0
	seen = seen or {}

	if d > 1 then return "{...}" end
	if v == nil then return "nil" end

	local t = typeof and typeof(v) or type(v)

	if t == "Instance" then return path(v) end

	if type(v) == "number" then
		if v == math.floor(v) then return tostring(v) end
		return tostring(math.floor(v * 1000) / 1000)
	end

	if type(v) == "boolean" then return v and "true" or "false" end
	if type(v) == "function" then return "function" end

	if type(v) == "string" then
		local s = v
		if #s > 120 then s = s:sub(1, 117) .. "..." end
		s = s:gsub("\\", "\\\\")
		s = s:gsub('"', '\\"')
		s = s:gsub("\n", "\\n")
		return '"' .. s .. '"'
	end

	if type(v) == "table" then
		if seen[v] then return "<cycle>" end
		seen[v] = true

		local out, n = {}, 0
		local ok = pcall(function()
			for k, x in pairs(v) do
				if n < 6 then
					n = n + 1
					out[n] = tostring(k) .. "=" .. short(x, d + 1, seen)
				end
			end
		end)

		seen[v] = nil
		if not ok then return "<table>" end
		return "{" .. table.concat(out, ", ") .. "}"
	end

	return tostring(v)
end

local function fmt(a, from)
	from = from or 1
	local out = {}
	for i = from, a.n do
		out[#out + 1] = short(a[i])
	end
	return table.concat(out, ", ")
end

-- ================= module allowlist =================

local PS = plr:FindFirstChild("PlayerScripts")
local Mods = PS and PS:FindFirstChild("Modules")
local Shared = RS:FindFirstChild("Shared")

local MOD_SCRIPTS = {
	{ "CarPartCmds", Mods and Mods:FindFirstChild("CarPartCmds") },
	{ "PartStoreCatalog", Mods and Mods:FindFirstChild("PartStoreCatalog") },
	{ "ClientData", Mods and Mods:FindFirstChild("ClientData") },
	{ "CarAssembly", Shared and Shared:FindFirstChild("CarAssembly") },
	{ "PartCondition", Shared and Shared:FindFirstChild("PartCondition") },
	{ "ShopMachines", Shared and Shared:FindFirstChild("ShopMachines") },
}

local SKIP_MODULE_FN = {
	Get = true,
	GetAsync = true,
	GetChildren = true,
	GetDescendants = true,
}

local function wrapModule(scriptObj, label)
	if not scriptObj then return end

	local okReq, mod = pcall(require, scriptObj)
	if not okReq or type(mod) ~= "table" then return end

	pcall(function()
		for k, v in pairs(mod) do
			if type(k) == "string" and type(v) == "function" and not SKIP_MODULE_FN[k] then
				local orig = v
				local key = label .. "." .. k

				local repl
				repl = function(...)
					local a = pack(...)
					local okCall, res = pcall(function()
						return orig(upk(a))
					end)

					if not okCall then
						add("ERR", key .. "(" .. fmt(a) .. ") -> " .. short(res))
						error(res, 0)
					end

					-- do NOT format returns here; that can crash on live data tables
					add("MOD", key .. "(" .. fmt(a) .. ")")

					return res
				end

				if pcall(function() mod[k] = repl end) then
					state.restores[#state.restores + 1] = function()
						mod[k] = orig
					end
				end
			end
		end
	end)
end

-- ================= boot =================

local ok, err = pcall(function()
	restoreAll()

	if type(hookfunction) ~= "function" then
		add("ERR", "hookfunction unavailable")
		return
	end

	local function hookRemote(keyName, owner, method, cat)
		local okTarget, target = pcall(function() return owner[method] end)
		if not okTarget or not target then
			add("ERR", "missing " .. method)
			return
		end

		local h = {}

		h.repl = function(self, ...)
			local a = pack(...)
			local r = pack(pcall(function()
				return h.orig(self, upk(a))
			end))

			if not r[1] then
				add("ERR", method .. "(" .. fmt(a) .. ") -> " .. short(r[2]))
				error(r[2], 0)
			end

			add(cat, path(self) .. "." .. method .. "(" .. fmt(a) .. ") -> " .. fmt(r, 2))
			return upk(r, 2)
		end

		local okHook, orig = pcall(hookfunction, target, h.repl)
		if okHook and orig and orig ~= h.repl then
			h.orig = orig
			state.hooks[keyName] = h
			add("INFO", method .. " hook on")
		else
			add("ERR", method .. " hook failed " .. tostring(orig))
		end
	end

	local okRE, RE = pcall(function() return RemoteEvent end)
	local okRF, RF = pcall(function() return RemoteFunction end)

	if okRE and RE then
		hookRemote("FireServer", RE, "FireServer", "REM")
		hookRemote("FireClient", RE, "FireClient", "EVT")
	end

	if okRF and RF then
		hookRemote("InvokeServer", RF, "InvokeServer", "REM")
	end

	-- module allowlist only, no require hook
	for _, item in ipairs(MOD_SCRIPTS) do
		pcall(wrapModule, item[2], item[1])
	end

	-- client events
	pcall(function()
		local function listen(e)
			local okIs = pcall(function() return e:IsA("RemoteEvent") end)
			if not okIs or not e:IsA("RemoteEvent") then return end
			if state.listened[e] then return end

			state.listened[e] = true

			local c = e.OnClientEvent:Connect(function(...)
				local a = pack(...)
				add("EVT", e.Name .. ":OnClientEvent(" .. fmt(a) .. ")")
			end)

			state.conns[#state.conns + 1] = c
		end

		for _, e in ipairs(RS:GetDescendants()) do
			listen(e)
		end

		local c = RS.DescendantAdded:Connect(listen)
		state.conns[#state.conns + 1] = c
	end)

	-- one safe global listener
	pcall(function()
		local env = (type(getgenv) == "function" and getgenv()) or _G
		local orig = env.firetouchinterest or _G.firetouchinterest
		if type(orig) == "function" then
			local repl
			repl = function(...)
				local a = pack(...)
				add("GLB", "firetouchinterest(" .. fmt(a) .. ")")
				return orig(upk(a))
			end

			pcall(function() env.firetouchinterest = repl end)
			pcall(function() _G.firetouchinterest = repl end)

			state.restores[#state.restores + 1] = function()
				pcall(function() env.firetouchinterest = orig end)
				pcall(function() _G.firetouchinterest = orig end)
			end
		end
	end)

	add("INFO", "safe recon ready · run downloaded script now")
end)

if not ok then
	showErr(err)
	add("ERR", "INIT ERROR " .. tostring(err))
end

-- ================= drag =================

local dragging, startInput, startPos, moveConn

head.InputBegan:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseButton1
		and input.UserInputType ~= Enum.UserInputType.Touch then return end

	dragging = true
	startInput = input.Position
	startPos = win.Position

	if moveConn then moveConn:Disconnect() end

	moveConn = UIS.InputChanged:Connect(function(move)
		if not dragging then return end
		if move.UserInputType ~= Enum.UserInputType.MouseMovement
			and move.UserInputType ~= Enum.UserInputType.Touch then return end

		local d = move.Position - startInput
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

status.Text = ok and "READY" or "ERROR"
status.TextColor3 = ok and Color3.fromRGB(92, 214, 132) or Color3.fromRGB(226, 74, 74)

task.spawn(function()
	while gui.Parent do
		status.Text = paused and ("PAUSED · " .. #lines) or ("REC · " .. #lines)
		task.wait(0.3)
	end
end)

gui.Parent = playerGui