-- Deep Spy v7 · require + remote + module recorder
print("[DeepSpy] loading v7")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")

local plr = Players.LocalPlayer
local pg = plr:WaitForChild("PlayerGui")

local oldGui = pg:FindFirstChild("DeepSpyGui")
if oldGui then oldGui:Destroy() end

local W, H = 720, 500

local gui = Instance.new("ScreenGui")
gui.Name = "DeepSpyGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true

local win = Instance.new("Frame")
win.Size = UDim2.fromOffset(W, H)
win.Position = UDim2.fromOffset(20, 40)
win.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui

gui.Parent = pg

Instance.new("UICorner", win).CornerRadius = UDim.new(0, 12)

local head = Instance.new("Frame")
head.Size = UDim2.new(1, 0, 0, 34)
head.BackgroundColor3 = Color3.fromRGB(32, 32, 38)
head.BorderSizePixel = 0
head.Active = true
head.Parent = win
Instance.new("UICorner", head).CornerRadius = UDim.new(0, 12)

local title = Instance.new("TextLabel")
title.Text = "DEEP SPY v7"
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
status.Position = UDim2.fromOffset(145, 0)
status.Size = UDim2.new(1, -350, 1, 0)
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
errLabel.TextColor3 = Color3.fromRGB(255, 190, 190)
errLabel.Font = Enum.Font.Code
errLabel.TextSize = 9
errLabel.TextWrapped = true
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

for i, name in ipairs({ "ALL", "REM", "MOD", "EVT" }) do
	local b = btn(name, filterFrame, 6 + (i - 1) * 88, 3, 80, 24,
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

	if #lines > 1000 then table.remove(lines, 1) end
	refresh()
end

local function clip(s)
	if setclipboard and pcall(setclipboard, s) then return true end
	if toclipboard and pcall(toclipboard, s) then return true end
	return false
end

btn("Copy", win, 10, H - 66, 90, 26, Color3.fromRGB(70, 100, 220)).MouseButton1Click:Connect(function()
	local ok = clip(currentText())
	status.Text = ok and "copied" or "clipboard blocked"
	status.TextColor3 = ok and Color3.fromRGB(92, 214, 132) or Color3.fromRGB(226, 74, 74)
end)

for i = 1, 4 do
	local b = btn("P" .. i, win, 108 + (i - 1) * 58, H - 66, 50, 26)
	b.MouseButton1Click:Connect(function()
		local s = currentText()
		local per = math.ceil(#s / 4)
		local chunk = s:sub((i - 1) * per + 1, i * per)
		local ok = chunk ~= "" and clip("===== PART " .. i .. "/4 =====\n" .. chunk)
		b.Text = "P" .. i .. (ok and " ✓" or " ✗")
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
end)

-- formatting

local function pack(...)
	return { n = select("#", ...), ... }
end

local function upk(a, from)
	return unpack(a, from or 1, a.n)
end

local function short(v, d)
	d = d or 0
	if d > 2 then return "{...}" end
	if v == nil then return "nil" end

	local t = typeof and typeof(v) or type(v)

	if t == "Instance" then return v.ClassName .. ":" .. v.Name end

	if t == "CFrame" or t == "Vector3" then
		local p = t == "CFrame" and v.Position or v
		return t .. "(" .. math.floor(p.X * 100) / 100 .. ","
			.. math.floor(p.Y * 100) / 100 .. ","
			.. math.floor(p.Z * 100) / 100 .. ")"
	end

	if type(v) == "number" then
		if v == math.floor(v) then return tostring(v) end
		return tostring(math.floor(v * 1000) / 1000)
	end

	if type(v) == "boolean" then return v and "true" or "false" end

	if type(v) == "string" then
		local s = v
		if #s > 120 then s = s:sub(1, 117) .. "..." end
		s = s:gsub("\\", "\\\\")
		s = s:gsub('"', '\\"')
		s = s:gsub("\n", "\\n")
		return '"' .. s .. '"'
	end

	if type(v) == "table" then
		local out, n = {}, 0
		for k, x in pairs(v) do
			if n < 10 then
				n = n + 1
				out[n] = tostring(k) .. "=" .. short(x, d + 1)
			end
		end
		return "{" .. table.concat(out, ", ") .. "}"
	end

	return tostring(v)
end

local function fmt(a, from)
	from = from or 1
	local out = {}
	for i = from, a.n do out[#out + 1] = short(a[i]) end
	return table.concat(out, ", ")
end

-- global state and restore

local state = _G.__DeepSpyV7 or {}
_G.__DeepSpyV7 = state

state.conns = state.conns or {}
state.hooks = state.hooks or {}
state.restores = state.restores or {}

local restores = state.restores
local wrapped = setmetatable({}, { __mode = "k" })

local function restoreAll()
	for _, c in ipairs(state.conns) do pcall(function() c:Disconnect() end) end
	state.conns = {}

	for i = #restores, 1, -1 do
		pcall(restores[i])
	end
	while #restores > 0 do restores[#restores] = nil end

	if type(hookfunction) == "function" then
		for _, h in pairs(state.hooks) do
			pcall(function() hookfunction(h.repl, h.orig) end)
		end
	end
	state.hooks = {}
end

restoreAll()

killBtn.MouseButton1Click:Connect(function()
	restoreAll()
	gui:Destroy()
end)

-- module wrapper

local function wrapTable(t, name, depth, seen)
	if type(t) ~= "table" or depth > 3 then return end
	if seen[t] or wrapped[t] then return end

	seen[t] = true
	wrapped[t] = true

	for k, v in pairs(t) do
		if type(k) == "string" and type(v) == "function" then
			local orig = v
			local key = name .. "." .. k

			local repl
			repl = function(...)
				local a = pack(...)
				local r = pack(pcall(function() return orig(upk(a)) end))

				if not r[1] then
					add("ERR", key .. "(" .. fmt(a) .. ") -> " .. short(r[2]))
					error(r[2], 0)
				end

				add("MOD", key .. "(" .. fmt(a) .. ") -> " .. fmt(r, 2))
				return upk(r, 2)
			end

			if pcall(function() t[k] = repl end) then
				restores[#restores + 1] = function() t[k] = orig end
			end
		elseif type(k) == "string" and type(v) == "table" then
			wrapTable(v, name .. "." .. k, depth + 1, seen)
		end
	end
end

-- global hook helper

local function hookGlobal(name)
	local orig = rawget(_G, name) or _G[name]
	if type(orig) ~= "function" then return end

	local repl
	repl = function(...)
		local a = pack(...)
		local r = pack(pcall(function() return orig(upk(a)) end))

		if not r[1] then
			add("ERR", name .. "(" .. fmt(a) .. ") -> " .. short(r[2]))
			error(r[2], 0)
		end

		add("GLOBAL", name .. "(" .. fmt(a) .. ") -> " .. fmt(r, 2))
		return upk(r, 2)
	end

	if pcall(function() _G[name] = repl end) then
		restores[#restores + 1] = function() _G[name] = orig end
	end
end

-- boot

local ok, err = pcall(function()
	if type(hookfunction) ~= "function" then
		add("ERR", "hookfunction unavailable")
		return
	end

	local function hookRemote(key, classValue, method, cat)
		local okTarget, target = pcall(function() return classValue[method] end)
		if not okTarget or not target then
			add("ERR", "missing " .. method)
			return
		end

		local h = {}

		h.repl = function(self, ...)
			local a = pack(...)
			local r = pack(pcall(function() return h.orig(self, upk(a)) end))

			if not r[1] then
				add("ERR", method .. "(" .. fmt(a) .. ") -> " .. short(r[2]))
				error(r[2], 0)
			end

			add(cat, tostring(self.Name or self) .. "." .. method .. "(" .. fmt(a) .. ") -> " .. fmt(r, 2))
			return upk(r, 2)
		end

		local okHook, orig = pcall(hookfunction, target, h.repl)
		if okHook and orig then
			h.orig = orig
			state.hooks[key] = h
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

	hookGlobal("firetouchinterest")
	hookGlobal("fireproximityprompt")
	hookGlobal("fireclickdetector")

	pcall(function()
		local oldNew = Instance.new
		Instance.new = function(cls, parent)
			local o = oldNew(cls, parent)
			add("CREATE", "Instance.new(" .. short(cls) .. ")")
			return o
		end
		restores[#restores + 1] = function() Instance.new = oldNew end
	end)

	pcall(function()
		local oldRequire = require
		_G.require = function(m)
			local label = typeof and typeof(m) == "Instance" and m:GetFullName() or tostring(m)
			local okReq, mod = pcall(oldRequire, m)

			if not okReq then
				error(mod, 0)
			end

			add("MOD", "REQUIRE " .. label)

			if type(mod) == "table" then
				pcall(wrapTable, mod, label, 0, {})
			end

			return mod
		end
		restores[#restores + 1] = function() _G.require = oldRequire end
	end)

	pcall(function()
		local function listen(e)
			if typeof(e) == "Instance" and e:IsA("RemoteEvent") then
				local c = e.OnClientEvent:Connect(function(...)
					local a = pack(...)
					add("EVT", e.Name .. ":OnClientEvent(" .. fmt(a) .. ")")
				end)
				state.conns[#state.conns + 1] = c
			end
		end

		for _, e in ipairs(RS:GetDescendants()) do listen(e) end
		local c = RS.DescendantAdded:Connect(listen)
		state.conns[#state.conns + 1] = c
	end)

	add("INFO", "deep spy ready · run downloaded script now")
end)

if not ok then
	showErr(err)
	add("ERR", "INIT ERROR " .. tostring(err))
end

-- dragging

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

gui.Parent = playerGui