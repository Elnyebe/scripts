-- job.lua · job automation
local B = _G.__JOBBOT
if not B then error("job.lua must be loaded by main.lua") end

local Job = {}
B.job = Job

local working = false
local accepting = false
local lastJob = nil
local lastOffer = nil
local lastOfferAt = 0

local DETACH_ORDER = {
	"Battery",
	"Wiring",
	"ECU",
	"IntakeManifold",
	"ExhaustManifold",
	"Intercooler",
	"ValveCover",
	"Radiator",
	"Transmission",
	"Block",
}

local INSTALL_ORDER = {
	"Block",
	"Transmission",
	"Radiator",
	"Battery",
	"ValveCover",
	"IntakeManifold",
	"ExhaustManifold",
	"Intercooler",
	"ECU",
	"Wiring",
}

function Job.reset()
	working = false
	accepting = false
	lastJob = nil
	lastOffer = nil
	lastOfferAt = 0

	for k in pairs(B.tracked) do
		B.tracked[k] = nil
	end
end

function Job.orderParts()
	local job = B.activeJob()
	if not job then
		B.log("order: no active job")
		return nil
	end

	local id = tostring(B.field(job, "Id", ""))
	if not B.R.OrderJobParts then
		B.log("order: no OrderJobParts remote")
		return nil
	end

	local ok, a, b = pcall(function()
		return B.R.OrderJobParts:InvokeServer(id)
	end)

	B.log("order " .. tostring(a) .. " " .. tostring(b))
	return ok, a, b
end

local function detachOne(car, e)
	local part = e.inst
	local remote

	if e.cat == "Battery" then
		remote = B.R.DetachChassis or B.R.DetachEngine
	else
		remote = B.R.DetachEngine
	end

	if not remote then return false end

	for _ = 1, 8 do
		pcall(function()
			remote:InvokeServer(part)
		end)

		task.wait(0.08)

		local ok, inside = pcall(function()
			return part:IsDescendantOf(car)
		end)

		if ok and not inside then
			B.tracked[e.cat] = part
			B.log("detach " .. e.cat)
			return true
		end
	end

	return false
end

local function teardown(car)
	for _ = 1, 8 do
		local parts = B.installedParts(car)
		if #parts == 0 then break end

		local did = false
		for _, cat in ipairs(DETACH_ORDER) do
			for _, e in ipairs(parts) do
				if e.cat == cat and detachOne(car, e) then
					did = true
				end
			end
		end

		if not did then break end
	end

	B.log("teardown done · left " .. tostring(#B.installedParts(car)))
end

local function fireRepair(e, sector)
	if not B.R.Repair then return false end

	return pcall(function()
		B.R.Repair:FireServer(e.inst, sector, nil)
	end)
end

local function waitClean(timeout)
	local t0 = os.clock()

	repeat
		local pending = 0
		for _, e in ipairs(B.looseList(true)) do
			if not B.cleanEnough(e) then
				pending = pending + 1
			end
		end

		if pending == 0 then return true end
		task.wait(0.5)
	until os.clock() - t0 > timeout

	return false
end

local function repairAll()
	local n = 0

	for _, e in ipairs(B.looseList(true)) do
		if e.cat ~= "Battery"
			and not B.scrapped(e.cat, B.damage(e.inst))
			and B.deficit(e.inst, "Wear") > 0 then
			if fireRepair(e, "Wear") then n = n + 1 end
		end
	end

	B.log("wear pass " .. n)
	if n > 0 then task.wait(8) end

	local m = 0
	for _, e in ipairs(B.looseList(true)) do
		if e.cat ~= "Battery"
			and not B.scrapped(e.cat, B.damage(e.inst))
			and B.deficit(e.inst, "Rust") > 0 then
			if fireRepair(e, "Rust") then m = m + 1 end
		end
	end

	B.log("rust pass " .. m)
	B.log("clean " .. tostring(waitClean(14)))

	local batteries, c = {}, 0

	for _, e in ipairs(B.looseList(true)) do
		if e.cat == "Battery" and B.damage(e.inst) < 100 then
			if fireRepair(e, "Charge") then
				c = c + 1
				batteries[#batteries + 1] = e.inst
			end
		end
	end

	B.log("charge pass " .. c)

	for _, inst in ipairs(batteries) do
		local t0 = os.clock()
		repeat
			task.wait(0.5)
		until B.damage(inst) >= 100 or os.clock() - t0 > 10
	end
end

local function installedCats(car)
	local set = {}
	for _, e in ipairs(B.installedParts(car)) do
		set[e.cat] = true
	end
	return set
end

local function waitLoose(inst, timeout)
	local t0 = os.clock()

	repeat
		if B.inLoose(inst) then return true end
		task.wait(0.3)
	until os.clock() - t0 > timeout

	return B.inLoose(inst)
end

local function installOne(car, e)
	local remote

	if e.cat == "Battery" then
		remote = B.R.InstallChassis or B.R.InstallEngine
	else
		remote = B.R.InstallEngine
	end

	if not remote then return false end

	local ok, res = pcall(function()
		return remote:InvokeServer(car, e.inst, nil)
	end)

	if not ok then return false end
	task.wait(0.12)

	local inside = false
	pcall(function()
		inside = e.inst:IsDescendantOf(car)
	end)

	if inside then return true end
	return res == true
end

local function withdrawFor(cat)
	local d = B.data(true)
	local inv = B.field(d, "Inventory", nil)

	for _, item in ipairs(B.array(inv, 250)) do
		local md = B.field(item, "Metadata", nil)
		local raw = B.field(md, "EngineCategory", nil)
			or B.field(item, "EngineCategory", nil)
			or B.field(item, "Category", nil)

		if B.canon(raw) == cat then
			local uuid = B.field(item, "UUID", nil)
				or B.field(md, "UUID", nil)
				or B.field(md, "Id", nil)

			if uuid then
				pcall(function()
					if B.R.Withdraw then B.R.Withdraw:InvokeServer(uuid) end
				end)

				task.wait(0.6)
				B.looseList(true)
				return true
			end
		end
	end

	return false
end

local function installAll(car)
	local order, seenOrder, extra = {}, {}, {}

	for _, c in ipairs(INSTALL_ORDER) do
		order[#order + 1] = c
		seenOrder[c] = true
	end

	for _, e in ipairs(B.looseList(true)) do
		if not seenOrder[e.cat] then
			seenOrder[e.cat] = true
			extra[#extra + 1] = e.cat
		end
	end

	for _, c in ipairs(extra) do
		table.insert(order, math.max(1, #order), c)
	end

	local triedWithdraw, failed = {}, {}

	for _ = 1, 10 do
		local set = installedCats(car)
		local progress = false

		for _, cat in ipairs(order) do
			if not set[cat] then
				local found, hadAny = nil, false

				for _, e in ipairs(B.looseList(true)) do
					if e.cat == cat then
						hadAny = true
						if not B.scrapped(cat, B.damage(e.inst)) and B.cleanEnough(e) then
							found = e
							break
						end
					end
				end

				if found then
					waitLoose(found.inst, 3)

					if installOne(car, found) then
						B.tracked[cat] = nil
						failed[cat] = nil
						progress = true
						B.log("install " .. cat)
					else
						failed[cat] = true
					end
				elseif not hadAny and not triedWithdraw[cat] then
					triedWithdraw[cat] = true
					withdrawFor(cat)
				end
			end
		end

		if not progress then break end
		task.wait(0.2)
	end

	local set = installedCats(car)
	for _, cat in ipairs(order) do
		if not set[cat] and failed[cat] then
			B.log("install blocked " .. cat)
		end
	end
end

local function tasksDone(job)
	local ts = B.array(B.field(job, "Tasks", nil), 64)
	if #ts == 0 then return nil end

	local any, all = false, true

	for _, t in ipairs(ts) do
		local f = B.field(t, "IsComplete", nil)
		if f == nil then f = B.field(t, "Complete", nil) end

		if f ~= nil then
			any = true
			if f ~= true then all = false end
		end
	end

	if not any then return nil end
	return all
end

local function missingEmpty(job)
	if not B.CarAssembly or type(B.CarAssembly.GetMissing) ~= "function" then
		return nil
	end

	local car = B.findCar(job)
	local ids = {}

	local a = B.vehicleId(job)
	if a then ids[#ids + 1] = a end

	local v = B.field(job, "Vehicle", nil)
	local b = B.field(v, "Id", nil)
	if type(b) == "string" and b ~= "" then ids[#ids + 1] = b end

	if car then ids[#ids + 1] = car.Name end

	for _, x in ipairs(ids) do
		local ok, m = pcall(function()
			return B.CarAssembly.GetMissing(x, {})
		end)

		if ok and type(m) == "table" then
			local n = 0
			for _ in pairs(m) do n = n + 1 end
			return n == 0
		end
	end

	return nil
end

local function shouldComplete(job, id)
	local j = B.findActive(id)
	if j then
		local d = tasksDone(j)
		if d ~= nil then return d end
	end

	local m = missingEmpty(job)
	if m ~= nil then return m end

	return true
end

local function process(job)
	if not B.state.auto then return end

	local id = tostring(B.field(job, "Id", "?"))

	for k in pairs(B.tracked) do B.tracked[k] = nil end
	for k in pairs(B.taskLines) do B.taskLines[k] = nil end

	for _, t in ipairs(B.array(B.field(job, "Tasks", nil), 32)) do
		B.taskLines[#B.taskLines + 1] = tostring(B.field(t, "Type", "?"))
			.. ":" .. tostring(B.catOf(B.field(t, "Target", nil)))
			.. ":" .. tostring(B.field(t, "IsComplete", false))
	end

	B.log("job " .. id:sub(1, 8) .. " " .. tostring(B.vehicleId(job)))

	local car = B.findCar(job)
	if not car then
		B.log("car not found")
		return
	end

	teardown(car)
	repairAll()
	installAll(car)

	local done = false
	local t0 = os.clock()

	while B.state.auto and os.clock() - t0 < 8 do
		local j = B.findActive(id)
		local d = j and tasksDone(j)

		if d == true then
			done = true
			break
		end

		task.wait(0.5)
	end

	if not done then done = shouldComplete(job, id) end

	if done then
		local ok, a = pcall(function()
			return B.R.Complete:InvokeServer(id)
		end)

		B.log("complete " .. tostring(a))
	else
		local j = B.findActive(id) or job
		local rem = {}

		for _, t in ipairs(B.array(B.field(j, "Tasks", nil), 64)) do
			local f = B.field(t, "IsComplete", B.field(t, "Complete", nil))
			if f ~= true then
				rem[#rem + 1] = tostring(B.field(t, "Type", "?"))
					.. ":" .. tostring(B.catOf(B.field(t, "Target", nil)))
			end
		end

		B.log("held · " .. (#rem > 0 and table.concat(rem, ", ") or "unknown"))
	end
end

local function tryAccept()
	if accepting or not B.state.auto then return end

	local off = B.firstOffer()
	if not off then
		B.state.action = "waiting"
		return
	end

	local oid = B.field(off, "Id", nil)
	if not oid then return end

	local key = tostring(oid)
	local now = os.clock()
	if key == lastOffer and now - lastOfferAt < 4 then return end

	lastOffer, lastOfferAt = key, now
	accepting = true
	B.state.action = "accepting"

	task.spawn(function()
		local ok, a = pcall(function()
			return B.R.Accept:InvokeServer(oid)
		end)

		B.log("accept " .. key:sub(1, 8) .. " " .. tostring(a))
		task.wait(1)
		accepting = false
	end)
end

function Job.tick()
	if not B.state.auto or working then return end

	local job = B.activeJob()

	if job then
		local id = tostring(B.field(job, "Id", "?"))
		if id ~= lastJob then
			lastJob = id
			working = true
			B.state.busy = true
			B.state.action = "working"

			task.spawn(function()
				local ok, err = pcall(process, job)
				if not ok then B.log("job error: " .. tostring(err)) end

				working = false
				B.state.busy = false
				B.state.action = B.state.auto and "idle" or "off"
				task.wait(1)
			end)
		end
	else
		lastJob = nil
		tryAccept()
	end
end

function Job.init()
	B.log("job module ready · auto OFF")
end

return Job