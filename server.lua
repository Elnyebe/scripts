-- server.lua · normal server console
local B = _G.__JOBBOT
if not B then error("server.lua must be loaded by main.lua") end

local Server = {}
B.server = Server

local function fmtVal(v, depth, seen)
	local t = type(v)

	if t ~= "table" then
		local okInst, isInst = pcall(function()
			return typeof and typeof(v) == "Instance"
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
		if n > 60 then
			out[#out + 1] = "..."
			break
		end

		out[#out + 1] = tostring(k) .. "=" .. fmtVal(val, depth + 1, seen)
	end

	table.sort(out)
	return "{" .. table.concat(out, ", ") .. "}"
end

local function fmtReturns(ok, a, b, c, d)
	if not ok then
		return "ERR " .. fmtVal(a, 0, {})
	end

	return "OK a=" .. fmtVal(a, 0, {})
		.. " b=" .. fmtVal(b, 0, {})
		.. " c=" .. fmtVal(c, 0, {})
		.. " d=" .. fmtVal(d, 0, {})
end

B.fmtVal = fmtVal
B.fmtReturns = fmtReturns

function Server.init()
	local ui = B.ui
	if not ui then return end

	local tab = ui.tabs.SERVER
	local C = B.C

	local out = ui.textBox(tab, 8, 8, 636, 326, "server answers")
	local input = ui.inputBox(
		tab,
		8,
		342,
		636,
		24,
		"RemoteName | !job | !offer | @Part | #Car"
	)

	local lbl = Instance.new("TextLabel")
	lbl.Position = UDim2.fromOffset(8, 408)
	lbl.Size = UDim2.fromOffset(636, 24)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.Code
	lbl.TextSize = 9
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.TextColor3 = C.muted
	lbl.Text = "idle"
	lbl.Parent = tab

	local function refresh()
		local text = #B.srvLines > 0
			and table.concat(B.srvLines, "\n")
			or "(empty)"

		if out.Text ~= text then out.Text = text end
	end

	B.srvRefresh = refresh
	Server.out = out
	Server.input = input
	Server.status = lbl
	Server.refresh = refresh

	local function argCount(args)
		if type(args) ~= "table" then return 0 end
		return args.n or #args
	end

	local function invoke()
		local target, args = B.parseArgs(input.Text)
		if not target then return end

		local r = B.findRemote(target)
		if not r then
			lbl.Text = "no remote: " .. tostring(target)
			B.srvLog("[ASK] " .. target .. " -> REMOTE NOT FOUND")
			refresh()
			return
		end

		lbl.Text = "calling " .. target

		task.spawn(function()
			local ok, a, b, c, d = pcall(function()
				return r:InvokeServer(B.unpackArgs(args))
			end)

			B.srvLog(
				"[ASK] "
				.. target
				.. " ("
				.. argCount(args)
				.. " args) -> "
				.. fmtReturns(ok, a, b, c, d)
			)

			lbl.Text = ok and "answer received" or "error received"
			refresh()
		end)
	end

	local function fire()
		local target, args = B.parseArgs(input.Text)
		if not target then return end

		local r = B.findRemote(target)
		if not r then
			lbl.Text = "no remote: " .. tostring(target)
			B.srvLog("[FIRE] " .. target .. " -> REMOTE NOT FOUND")
			refresh()
			return
		end

		local ok, err = pcall(function()
			r:FireServer(B.unpackArgs(args))
		end)

		B.srvLog(
			"[FIRE] "
			.. target
			.. " ("
			.. argCount(args)
			.. " args) -> "
			.. (ok and "sent" or ("ERR " .. tostring(err)))
		)

		lbl.Text = ok and "event fired" or "error received"
		refresh()
	end

	local function moduleCall()
		local target, args = B.parseArgs(input.Text)
		if not target then return end

		local parts = {}
		for p in target:gmatch("[^%.]+") do
			parts[#parts + 1] = p
		end

		local modName = table.remove(parts, 1)
		local m = B.findModule(modName)

		if not m then
			lbl.Text = "no module: " .. tostring(modName)
			B.srvLog("[MOD] " .. target .. " -> MODULE NOT FOUND")
			refresh()
			return
		end

		local fn = m
		for _, k in ipairs(parts) do
			if type(fn) ~= "table" then
				lbl.Text = "bad path"
				B.srvLog("[MOD] " .. target .. " -> BAD PATH")
				refresh()
				return
			end

			fn = fn[k]
		end

		if type(fn) ~= "function" then
			lbl.Text = "not a function"
			B.srvLog("[MOD] " .. target .. " -> NOT A FUNCTION")
			refresh()
			return
		end

		task.spawn(function()
			local ok, a, b, c = pcall(function()
				return fn(B.unpackArgs(args))
			end)

			B.srvLog(
				"[MOD] "
				.. target
				.. " ("
				.. argCount(args)
				.. " args) -> "
				.. fmtReturns(ok, a, b, c)
			)

			lbl.Text = ok and "module answered" or "module error"
			refresh()
		end)
	end

	local function dataDump()
		local d = B.data(true)
		local lines, seen = {}, {}

		local function walk(t, path, depth)
			if type(t) ~= "table" or depth > 3 or #lines > 350 then
				return
			end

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

				lines[#lines + 1] = path .. "." .. tostring(k) .. " = " .. val

				if type(v) == "table" and depth < 3 then
					walk(v, path .. "." .. tostring(k), depth + 1)
				end
			end
		end

		walk(d, "ClientData", 0)

		for _, line in ipairs(lines) do
			B.srvLog("[DATA] " .. line)
		end

		refresh()
		lbl.Text = #lines .. " lines"
	end

	local function dumpRemotes()
		local lines, seen = {}, {}

		for _, c in ipairs(B.RS:GetDescendants()) do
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
					lines[#lines + 1] = full .. " [" .. cls .. "]"
				end
			end
		end

		table.sort(lines)

		for _, line in ipairs(lines) do
			B.srvLog("[DUMP] " .. line)
		end

		refresh()
		lbl.Text = #lines .. " remotes"
	end

	ui.btn("INVOKE", tab, 8, 374, 84, 24, C.accent).MouseButton1Click:Connect(invoke)
	ui.btn("FIRE", tab, 98, 374, 78, 24, Color3.fromRGB(70, 90, 150)).MouseButton1Click:Connect(fire)
	ui.btn("MODULE", tab, 182, 374, 84, 24, Color3.fromRGB(120, 90, 170)).MouseButton1Click:Connect(moduleCall)
	ui.btn("DATA", tab, 272, 374, 70, 24, Color3.fromRGB(90, 130, 90)).MouseButton1Click:Connect(dataDump)
	ui.btn("DUMP", tab, 348, 374, 70, 24, C.surf).MouseButton1Click:Connect(dumpRemotes)

	ui.btn("CLEAR", tab, 424, 374, 70, 24, C.surf).MouseButton1Click:Connect(function()
		B.srvLines = {}
		out.Text = "(empty)"
		input.Text = ""
		lbl.Text = "idle"
	end)

	local copyBtn = ui.btn("COPY", tab, 500, 374, 70, 24, C.accent)
	copyBtn.MouseButton1Click:Connect(function()
		local ok = ui.copy(out.Text, copyBtn, "COPY")
		lbl.Text = ok and "copied" or "copy failed"
	end)
end

return Server