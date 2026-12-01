-- car.lua · CAR scanner / remote caller
local B = _G.__JOBBOT
if not B then error("car.lua must be loaded by main.lua") end

local Car = {}
B.car = Car

function Car.init()
	local ui = B.ui
	if not ui then return end

	local tab = ui.tabs.CAR
	local C = B.C

	local out = ui.textBox(tab, 8, 8, 636, 352, "scan results")
	local input = ui.inputBox(tab, 8, 368, 636, 24, "remote name | arg1 | arg2")

	local status = Instance.new("TextLabel")
	status.Position = UDim2.fromOffset(442, 398)
	status.Size = UDim2.fromOffset(202, 24)
	status.BackgroundTransparency = 1
	status.Font = Enum.Font.Code
	status.TextSize = 9
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.TextTruncate = Enum.TextTruncate.AtEnd
	status.TextColor3 = C.muted
	status.Text = "idle"
	status.Parent = tab

	local function set(text)
		out.Text = text
		status.Text = #text .. " chars"
	end

	local function scan()
		local d = B.data(true)
		local lines, seen, count = {}, {}, 0

		local function walk(t, path, depth)
			if type(t) ~= "table" or depth > 4 or count > 400 then
				return
			end

			if seen[t] then return end
			seen[t] = true

			local id = B.field(t, "Id", nil)
				or B.field(t, "UUID", nil)
				or B.field(t, "uuid", nil)

			local price = B.field(t, "Price", nil)
				or B.field(t, "CurrentBid", nil)
				or B.field(t, "Cost", nil)
				or B.field(t, "Bid", nil)

			local veh = B.field(t, "Vehicle", nil)
				or B.field(t, "VehicleId", nil)
				or B.field(t, "Model", nil)

			local cond = B.field(t, "Condition", nil)
				or B.field(t, "Damage", nil)
				or B.field(t, "Health", nil)

			if id and (price ~= nil or veh ~= nil) then
				count = count + 1
				lines[#lines + 1] = path
					.. " | id=" .. tostring(id)
					.. " veh=" .. tostring(B.catOf(veh))
					.. " price=" .. tostring(price)
					.. " cond=" .. tostring(cond)
			end

			for k, v in pairs(t) do
				if type(v) == "table" then
					if type(k) == "string" then
						local low = k:lower()
						if low:find("auction")
							or low:find("car")
							or low:find("vehicle")
							or low:find("offer")
							or low:find("deal")
							or low:find("listing")
							or low:find("market")
							or low:find("garage")
							or low:find("job") then
							walk(v, path .. "." .. k, depth + 1)
						end
					elseif depth <= 2 then
						walk(v, path .. "[" .. tostring(k) .. "]", depth + 1)
					end
				end
			end
		end

		if type(d) == "table" then
			for k, v in pairs(d) do
				lines[#lines + 1] = "KEY " .. tostring(k) .. " [" .. type(v) .. "]"
			end

			walk(d, "ClientData", 0)
		end

		set(#lines > 0 and table.concat(lines, "\n") or "no listings found")
	end

	local function remoteDump()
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
		set(#lines > 0 and table.concat(lines, "\n") or "no remotes found")
	end

	local function call()
		local target, args = B.parseArgs(input.Text)
		if not target then return end

		local r = B.findRemote(target)
		if not r then
			status.Text = "no remote: " .. tostring(target)
			return
		end

		local ok, a, b = pcall(function()
			local ok2, isFn = pcall(function()
				return r:IsA("RemoteFunction")
			end)

			if ok2 and isFn then
				return r:InvokeServer(B.unpackArgs(args))
			end

			r:FireServer(B.unpackArgs(args))
		end)

		local fmt = B.fmtReturns or function(success, x, y)
			if not success then return "ERR " .. tostring(x) end
			return "OK " .. tostring(x) .. " " .. tostring(y)
		end

		status.Text = ok and "called" or "error"
		B.srvLog("[CAR] " .. target .. " -> " .. fmt(ok, a, b))
	end

	ui.btn("SCAN", tab, 8, 398, 84, 24, C.accent).MouseButton1Click:Connect(scan)
	ui.btn("REMOTES", tab, 98, 398, 90, 24, Color3.fromRGB(70, 90, 150)).MouseButton1Click:Connect(remoteDump)
	ui.btn("CALL", tab, 194, 398, 84, 24, Color3.fromRGB(70, 140, 90)).MouseButton1Click:Connect(call)

	ui.btn("CLEAR", tab, 284, 398, 70, 24, C.surf).MouseButton1Click:Connect(function()
		set("")
		input.Text = ""
	end)

	local copyBtn = ui.btn("COPY", tab, 360, 398, 70, 24, C.accent)
	copyBtn.MouseButton1Click:Connect(function()
		local ok = ui.copy(out.Text, copyBtn, "COPY")
		status.Text = ok and "copied" or "copy failed"
	end)
end

return Car