-- Mini Spy v6 · full reset
print("[MiniSpy] loading v6")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")

local plr = Players.LocalPlayer
local pg = plr:WaitForChild("PlayerGui")

local oldGui = pg:FindFirstChild("MiniSpyGui")
if oldGui then oldGui:Destroy() end

local W, H = 680, 470

local gui = Instance.new("ScreenGui")
gui.Name = "MiniSpyGui"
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
title.Text = "MINI SPY v6"
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.fromOffset(120, 34)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = Color3.fromRGB(240, 240, 246)
title.Parent = head

local status = Instance.new("TextLabel")
status.Text = "starting"
status.Position = UDim2.fromOffset(138, 0)
status.Size = UDim2.new(1, -340, 1, 0)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 10
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.TextColor3 = Color3.fromRGB(150, 150, 164)
status.Parent = head

local errorLabel = Instance.new("TextLabel")
errorLabel.Text = ""
errorLabel.Position = UDim2.fromOffset(10, 40)
errorLabel.Size = UDim2.fromOffset(W - 20, 28)
errorLabel.BackgroundColor3 = Color3.fromRGB(60, 25, 25)
errorLabel.BorderSizePixel = 0
errorLabel.Font = Enum.Font.Code
errorLabel.TextSize = 9
errorLabel.TextWrapped = true
errorLabel.TextColor3 = Color3.fromRGB(255, 190, 190)
errorLabel.Visible = false
errorLabel.Parent = win
Instance.new("UICorner", errorLabel).CornerRadius = UDim.new(0, 6)

local function showError(msg)
	errorLabel.Text = tostring(msg):sub(1, 240)
	errorLabel.Visible = true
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

local pauseBtn = btn("PAUSE", head, W - 190, 6, 60, 22)
local clearBtn = btn("CLEAR", head, W - 122, 6, 52, 22)
local killBtn = btn("KILL", head, W - 62, 6, 48, 22, Color3.fromRGB(130, 38, 38))

local filterFrame = Instance.new("Frame")
filterFrame.Position = UDim2.fromOffset(10, 76)
filterFrame.Size = UDim2.fromOffset(W - 20, 30)
filterFrame.BackgroundColor3 = Color3.fromRGB(26, 26, 32)
filterFrame.BorderSizePixel = 0
filterFrame.Parent = win
Instance.new("UICorner", filterFrame).CornerRadius = UDim.new(0, 6)

local filterBtns = {}
local currentFilter = "ALL"

for i, name in ipairs({ "ALL", "C>S", "S>C", "ERR" }) do
	local b = btn(name, filterFrame, 6 + (i - 1) * 84, 3, 76, 24,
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
local clipText = ""

local function currentText()
	local out = {}
	for _, e in ipairs(lines) do
		if currentFilter == "ALL" or e.cat == currentFilter then
			out[#out + 1] = e.text
		end
	end
	return table.concat(out, "\n")
end

local function refresh()
	clipText = currentText()
	if clipText == "" then clipText = "(empty)" end
	logBox.Text = clipText
end

local function add(cat, msg)
	if paused then return end

	lines[#lines + 1] = {
		cat = cat,
		text = ("%s %-4s %s"):format(os.date("%H:%M:%S"), cat, tostring(msg)),
	}

	if #lines > 800 then table.remove(lines, 1) end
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
		local n = 4
		local per = math.ceil(#s / n)
		local chunk = s:sub((i - 1) * per + 1, i * per)
		local ok = chunk ~= "" and clip("===== PART " .. i .. "/4 =====\n" .. chunk)
		b.Text = "P" .. i .. (ok and " ✓" or " ✗")
	end)
end

for name, b in pairs(filterBtns) do
	b.MouseButton1Click:Connect(function()
		currentFilter = name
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

local state = _G.__MiniSpyV6State or {}
_G.__MiniSpyV6State = state

local function restoreHooks()
	if type(hookfunction) == "function" then
		if state.hf and state.of then pcall(hookfunction, state.hf, state.of) end
		if state.hi and state.oi then pcall(hookfunction, state.hi, state.oi) end
	end
	state.hf = nil
	state.hi = nil
end

killBtn.MouseButton1Click:Connect(function()
	restoreHooks()
	gui:Destroy()
end)

local function short(v, d)
	d = d or 0
	if d > 2 then return "{...}" end
	if v == nil then return "nil" end

	local t = typeof and typeof(v) or type(v)

	if t == "Instance" then
		return v.ClassName .. ":" .. v.Name
	end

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
			if n < 12 then
				n = n + 1
				out[n] = tostring(k) .. "=" .. short(x, d + 1)
			end
		end
		return "{" .. table.concat(out, ", ") .. "}"
	end

	return tostring(v)
end

local function pack(...)
	return { n = select("#", ...), ... }
end

local function unpackPack(a, from)
	return unpack(a, from or 1, a.n)
end

local function fmt(a, from)
	from = from or 1
	local out = {}
	for i = from, a.n do out[#out + 1] = short(a[i]) end
	return table.concat(out, ", ")
end

local bootOk, bootErr = pcall(function()
	restoreHooks()

	if type(hookfunction) ~= "function" then
		add("ERR", "hookfunction unavailable")
		return
	end

	local okFire = pcall(function()
		state.hf = function(self, ...)
			local a = pack(...)
			local r = pack(pcall(function()
				return state.of(self, unpackPack(a))
			end))

			if not r[1] then
				add("ERR", "ERR FireServer " .. self.Name .. " -> " .. tostring(r[2]))
				error(r[2], 0)
			end

			add("C>S", self.Name .. ":FireServer(" .. fmt(a) .. ") -> " .. fmt(r, 2))
			return unpackPack(r, 2)
		end

		state.of = hookfunction(RemoteEvent.FireServer, state.hf)
	end)

	if not okFire then add("ERR", "FireServer hook failed") end

	local okInvoke = pcall(function()
		state.hi = function(self, ...)
			local a = pack(...)
			local r = pack(pcall(function()
				return state.oi(self, unpackPack(a))
			end))

			if not r[1] then
				add("ERR", "ERR InvokeServer " .. self.Name .. " -> " .. tostring(r[2]))
				error(r[2], 0)
			end

			add("C>S", self.Name .. ":InvokeServer(" .. fmt(a) .. ") -> " .. fmt(r, 2))
			return unpackPack(r, 2)
		end

		state.oi = hookfunction(RemoteFunction.InvokeServer, state.hi)
	end)

	if not okInvoke then add("ERR", "InvokeServer hook failed") end

	local function listen(e)
		if typeof(e) == "Instance" and e:IsA("RemoteEvent") then
			e.OnClientEvent:Connect(function(...)
				local a = pack(...)
				add("S>C", e.Name .. ":OnClientEvent(" .. fmt(a) .. ")")
			end)
		end
	end

	pcall(function()
		for _, e in ipairs(RS:GetDescendants()) do listen(e) end
		RS.DescendantAdded:Connect(listen)
	end)

	add("INFO", "spy ready · run downloaded script now")
end)

if not bootOk then
	showError(bootErr)
	add("ERR", "INIT ERROR " .. tostring(bootErr))
end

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

status.Text = bootOk and "READY" or "ERROR"
status.TextColor3 = bootOk and Color3.fromRGB(92, 214, 132) or Color3.fromRGB(226, 74, 74)

gui.Parent = playerGui