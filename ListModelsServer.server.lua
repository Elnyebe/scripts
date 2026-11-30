-- Job Loop v6 · ordered engine bay
print("[JobLoop] loading")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local UIS = game:GetService("UserInputService")
local WS = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local old = playerGui:FindFirstChild("JobLoopGui")
if old then old:Destroy() end

local PS = player:WaitForChild("PlayerScripts")
local Modules = PS:FindFirstChild("Modules")
local Shared = RS:FindFirstChild("Shared")

local function req(p, n)
	if not p then return nil end
	local c = p:FindFirstChild(n)
	if not c then return nil end
	local ok, m = pcall(require, c)
	if ok and type(m) == "table" then return m end
	return nil
end

local ClientData    = req(Modules, "ClientData")
local PartCondition = req(Shared, "PartCondition")
local CarAssembly   = req(Shared, "CarAssembly")
local ShopMachines  = req(Shared, "ShopMachines")

local Rem = RS:FindFirstChild("Remotes")
local RF = Rem and Rem:FindFirstChild("Functions")
local RE = Rem and Rem:FindFirstChild("Events")

-- ================= log =================
local logLines, LOG_MAX = {}, 300
local function log(msg)
	logLines[#logLines + 1] = ("%s %s"):format(os.date("%H:%M:%S"), tostring(msg))
	if #logLines > LOG_MAX then table.remove(logLines, 1) end
end

-- ================= remotes =================
local function call(name, ...)
	if not RF then return false, "no Functions" end
	local f = RF:FindFirstChild(name)
	if not f then return false, "no remote " .. name end
	local a = table.pack(...)
	local ok, r1, r2 = pcall(function() return f:InvokeServer(table.unpack(a, 1, a.n)) end)
	if not ok then return false, tostring(r1) end
	return r1, r2
end

local function fire(name, ...)
	if not RE then return false end
	local e = RE:FindFirstChild(name)
	if not e then return false end
	local a = table.pack(...)
	pcall(function() e:FireServer(table.unpack(a, 1, a.n)) end)
	return true
end

-- ================= data =================
local function field(t, name, default)
	if type(t) ~= "table" then return default end
	local ok, v = pcall(function() return t[name] end)
	if ok and v ~= nil then return v end
	return default
end

local function arrItems(t, max)
	max = max or 200
	local out = {}
	if type(t) ~= "table" then return out end
	local okLen, n = pcall(function() return #t end)
	if not okLen or type(n) ~= "number" then n = 0 end
	local limit = math.max(n or 0, 0)
	for i = 1, max do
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

local function rawData()
	if ClientData and ClientData.Get then
		local ok, d = pcall(ClientData.Get, true)
		if ok and type(d) == "table" then return d end
	end
	return nil
end

local function getCJ()
	local d = rawData()
	if not d then return nil end
	local cj = field(d, "CustomerJobs", nil)
	if type(cj) == "table" then return cj end
	return nil
end

local function getActiveJob(cj)
	for _, j in ipairs(arrItems(field(cj, "ActiveJobs", nil), 8)) do
		if type(j) == "table" and field(j, "Id", nil) ~= nil then return j end
	end
	return nil
end

local function getOffers(cj)
	local out = {}
	for _, o in ipairs(arrItems(field(cj, "Offers", nil), 32)) do
		if type(o) == "table" and field(o, "Id", nil) ~= nil then out[#out + 1] = o end
	end
	return out
end

local function getInventory()
	local d = rawData()
	if not d then return {} end
	return arrItems(field(d, "Inventory", nil), 200)
end

local function getTasks(job)
	return arrItems(field(job, "Tasks", nil), 64)
end

-- ================= item helpers =================
local function itemCategory(item)
	local id = tostring(field(item, "ItemId", "") or "")
	local base = id:match("^(.-)%-stock$")
	if base then
		local seg = base:match("([^%-]+)$")
		if seg then return (seg:gsub("^%l", string.upper)) end
	end
	local c = field(item, "Class", nil)
	if typeof(c) == "string" and c ~= "" then return c end
	return nil
end

local function itemDamage(item)
	local md = field(item, "Metadata", nil)
	if type(md) == "table" then
		local d = field(md, "Damage", nil)
		if type(d) == "number" then return d end
	end
	return 100
end

local function itemEngine(item)
	local md = field(item, "Metadata", nil)
	if type(md) == "table" then
		local e = field(md, "EngineId", nil)
		if typeof(e) == "string" then return e end
	end
	return nil
end

local function isScrapped(cat, dmg)
	if cat == "Battery" then return false end
	if PartCondition and PartCondition.IsScrapped then
		local ok, r = pcall(PartCondition.IsScrapped, cat, dmg)
		if ok then return r end
	end
	return (dmg or 100) < 15
end

local function vehicleName(j)
	local v = field(j, "Vehicle", nil)
	if type(v) ~= "table" then return "?" end
	return field(v, "DisplayName", nil) or field(v, "Id", nil) or "?"
end

local function shortest(n)
	n = tonumber(n) or 0
	if n >= 3600 then return ("%dh%02dm"):format(math.floor(n / 3600), math.floor((n % 3600) / 60)) end
	if n >= 60 then return ("%dm%02ds"):format(math.floor(n / 60), math.floor(n % 60)) end
	return ("%ds"):format(math.floor(n))
end

local function jobEngineId(job)
	local v = field(job, "Vehicle", nil)
	if type(v) ~= "table" then return nil end
	local md = field(v, "Metadata", nil)
	if type(md) ~= "table" then return nil end
	local lo = field(md, "Loadout", nil)
	if type(lo) ~= "table" then return nil end
	return field(lo, "EngineId", nil)
end

local function missingParts(job)
	if not (CarAssembly and CarAssembly.GetMissing) then return {} end
	local v = field(job, "Vehicle", nil)
	if type(v) ~= "table" then return {} end
	local ok, m = pcall(CarAssembly.GetMissing, field(v, "Id", nil), field(v, "Metadata", nil))
	if ok and type(m) == "table" then return arrItems(m, 32) end
	return {}
end

local function normCat(v)
	if type(v) == "string" then return v end
	if type(v) == "table" then
		return field(v, "Name", nil) or field(v, "Category", nil) or field(v, "Class", nil)
	end
	return nil
end

-- ================= world =================
local function findJobCar(jobId)
	for _, m in ipairs(CS:GetTagged("CustomerJobCar")) do
		if m:IsA("Model") and m:GetAttribute("CustomerJobId") == jobId then return m end
	end
	return nil
end

local function machineModels()
	local out = {}
	local debris = WS:FindFirstChild("__DEBRIS")
	local interiors = debris and debris:FindFirstChild("PlayerShopInteriors")
	if not interiors then return out end
	for _, shop in ipairs(interiors:GetChildren()) do
		local mf = shop:FindFirstChild("_MACHINES")
		if mf then
			for _, m in ipairs(mf:GetChildren()) do
				if m:IsA("Model") then out[#out + 1] = m end
			end
		end
	end
	return out
end

local MACHINE_FOR = { Rust = "UltrasonicCleaner", Wear = "PartPolisher", Charge = "BatteryCharger" }
local MACHINE_KEYS = { Rust = { "clean" }, Wear = { "polish" }, Charge = { "charg" } }

local function machineForFactor(factor)
	local want = MACHINE_FOR[factor]
	local list = machineModels()
	if want then
		for _, m in ipairs(list) do if m.Name == want then return m end end
	end
	for _, m in ipairs(list) do
		local def = ShopMachines and ShopMachines.Get and ShopMachines.Get(m.Name)
		if def and def.Factor == factor then return m end
	end
	for _, m in ipairs(list) do
		local ln = m.Name:lower()
		for _, k in ipairs(MACHINE_KEYS[factor] or {}) do
			if ln:find(k, 1, true) then return m end
		end
	end
	return nil
end

-- --- ORDER (your spec) ---
local REMOVE_ORDER = {
	"Wiring", "IntakeManifold", "ExhaustManifold", "ValveCover", "Block", "EngineBlock", "Radiator",
}
local FREE_ORDER = { "Transmission", "Battery", "ECU" }

local function removeRank(cat)
	local i = table.find(REMOVE_ORDER, cat)
	if i then return i end
	local j = table.find(FREE_ORDER, cat)
	if j then return 7 end
	return 50
end

local function topWithCat(car, d, cat)
	local top = d
	local p = d.Parent
	while p and p ~= car and p:IsDescendantOf(car) do
		if p:GetAttribute("EngineCategory") == cat then top = p end
		p = p.Parent
	end
	return top
end

local function findInstalled(car, cat)
	if not car then return nil end
	for _, d in ipairs(car:GetDescendants()) do
		if d:GetAttribute("EngineCategory") == cat and (d:IsA("Model") or d:IsA("BasePart")) then
			return topWithCat(car, d, cat)
		end
	end
	return nil
end

local function topLoose(root, d, cat)
	local top = d
	local p = d.Parent
	while p and p ~= root and p:IsDescendantOf(root) do
		if p:GetAttribute("EngineCategory") == cat then top = p end
		p = p.Parent
	end
	return top
end

local function findDetached(cat)
	local debris = WS:FindFirstChild("__DEBRIS")
	local loose = debris and debris:FindFirstChild("LooseParts")
	if loose then
		for _, root in ipairs(loose:GetChildren()) do
			for _, d in ipairs(root:GetDescendants()) do
				if d:GetAttribute("EngineCategory") == cat and (d:IsA("Model") or d:IsA("BasePart")) then
					return topLoose(root, d, cat)
				end
			end
		end
	end
	for _, d in ipairs(CS:GetTagged("DetachedEnginePart")) do
		if d:GetAttribute("EngineCategory") == cat then return d end
	end
	return nil
end

local function collectLoose(car)
	local out, seen = {}, {}
	local debris = WS:FindFirstChild("__DEBRIS")
	local loose = debris and debris:FindFirstChild("LooseParts")
	local function consider(inst, cat)
		if seen[inst] then return end
		seen[inst] = true
		if car and inst:IsDescendantOf(car) then return end
		out[#out + 1] = {
			inst = inst,
			cat = cat,
			dmg = tonumber(inst:GetAttribute("Damage")) or 100,
			rust = tonumber(inst:GetAttribute("Rust")) or 0,
		}
	end
	if loose then
		for _, root in ipairs(loose:GetChildren()) do
			for _, d in ipairs(root:GetDescendants()) do
				local cat = d:GetAttribute("EngineCategory")
				if cat and (d:IsA("Model") or d:IsA("BasePart")) then
					consider(topLoose(root, d, cat), cat)
				end
			end
		end
	end
	for _, d in ipairs(CS:GetTagged("DetachedEnginePart")) do
		local cat = d:GetAttribute("EngineCategory")
		if cat then consider(d, cat) end
	end
	return out
end

local function engineParts(car)
	local out, seen = {}, {}
	if not car then return out end
	for _, d in ipairs(car:GetDescendants()) do
		local cat = d:GetAttribute("EngineCategory")
		if cat and (d:IsA("Model") or d:IsA("BasePart")) then
			local top = topWithCat(car, d, cat)
			if not seen[top] then
				seen[top] = true
				out[#out + 1] = {
					inst = top,
					cat = cat,
					dmg = tonumber(top:GetAttribute("Damage")) or 100,
					rust = tonumber(top:GetAttribute("Rust")) or 0,
				}
			end
		end
	end
	return out
end

-- ================= detach / install (confirmed shapes, no spam) =================
local sigCache = { detach = 3, install = 1 }  -- from your log

local detachShapes = {
	function(car, p) return call("DetachEnginePart", car, p, nil) end,
	function(car, p) return call("DetachEnginePart", car, p) end,
	function(car, p) return call("DetachEnginePart", p) end,
	function(car, p) return call("DetachChassisPart", car, p, nil) end,
	function(car, p) return call("DetachChassisPart", car, p) end,
}

local function isOff(part, car)
	task.wait(0.2)
	return not part.Parent or not part:IsDescendantOf(car)
end

local function detach(car, part)
	local idx = sigCache.detach
	if idx then
		detachShapes[idx](car, part)
		if isOff(part, car) then return true end
		-- tried the known shape; if it failed, it's an order/blocker issue, not a shape issue
		return false
	end
	for i, fn in ipairs(detachShapes) do
		fn(car, part)
		if isOff(part, car) then
			sigCache.detach = i
			log(("detach shape %d works"):format(i))
			return true
		end
	end
	return false
end

local installShapes = {
	{ name = "Engine(car,part,nil)",  fn = function(car, p) return call("InstallEngineComponent", car, p, nil) end },
	{ name = "Engine(car,part)",      fn = function(car, p) return call("InstallEngineComponent", car, p) end },
	{ name = "Chassis(car,part,nil)", fn = function(car, p) return call("InstallChassisPart", car, p, nil) end },
	{ name = "Chassis(car,part)",     fn = function(car, p) return call("InstallChassisPart", car, p) end },
}

local function install(car, part, cat)
	local had = findInstalled(car, cat)
	local function tryAt(i)
		installShapes[i].fn(car, part)
		task.wait(0.3)
		local now = findInstalled(car, cat)
		return now and now ~= had
	end
	local idx = sigCache.install
	if idx then
		if tryAt(idx) then return true end
		return false
	end
	for i = 1, #installShapes do
		if tryAt(i) then
			sigCache.install = i
			log("install via " .. installShapes[i].name)
			return true
		end
	end
	return false
end

local function withdraw(cat, engineId)
	local best = nil
	for _, item in ipairs(getInventory()) do
		if itemCategory(item) == cat then
			local dmg = itemDamage(item)
			local eng = itemEngine(item)
			local engOk = (engineId == nil or eng == nil or eng == engineId)
			if engOk and not isScrapped(cat, dmg) then
				if not best or dmg > best.dmg then best = { item = item, dmg = dmg } end
			end
		end
	end
	if not best then return false end
	local uuid = field(best.item, "UUID", nil)
	if not uuid then return false end
	log(("withdraw %s %s dmg %d"):format(cat, tostring(uuid):sub(1, 8), best.dmg))
	call("WithdrawPart", uuid)
	task.wait(0.6)
	return true
end

-- ================= machines =================
local function conditionDone(inst, factor)
	local dmg = tonumber(inst:GetAttribute("Damage")) or 100
	local rust = tonumber(inst:GetAttribute("Rust")) or 0
	if factor == "Rust" then return rust <= 0 end
	if factor == "Wear" then return (100 - dmg - rust) <= 0 end
	if factor == "Charge" then return dmg >= 100 end
	return true
end

local function setCollide(inst, val, saved)
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			if val == false then saved[d] = d.CanCollide end
			d.CanCollide = val
		end
	end
end

-- up to 3 parts per machine, docked together
local function runMachineBatch(entries, factor)
	local machine = machineForFactor(factor)
	if not machine then log("no machine for " .. factor); return end
	local saved = {}
	for _, e in ipairs(entries) do setCollide(e.inst, false, saved) end

	local t0 = os.clock()
	local lastFire = 0
	while os.clock() - t0 < 34 do
		local allDone = true
		for _, e in ipairs(entries) do
			if not conditionDone(e.inst, factor) then allDone = false end
		end
		if allDone then break end
		for _, e in ipairs(entries) do
			local okp, pivot = pcall(ShopMachines.DockPivot, machine, e.inst)
			if okp and pivot then pcall(function() e.inst:PivotTo(pivot) end) end
		end
		if os.clock() - t0 > 1.4 and os.clock() - lastFire > 2 then
			for _, e in ipairs(entries) do fire("RepairPart", e.inst, factor, nil) end
			lastFire = os.clock()
		end
		task.wait(0.7)
	end

	for d, v in pairs(saved) do
		if d.Parent then d.CanCollide = v end
	end
	local okc = 0
	for _, e in ipairs(entries) do if conditionDone(e.inst, factor) then okc = okc + 1 end end
	log(("machine %s: %d/%d done"):format(machine.Name, okc, #entries))
end

-- ================= pipeline state =================
local pipe = { id = nil, phase = "teardown", stuck = 0, retries = 0 }
local function resetPipe(id)
	pipe = { id = id, phase = "teardown", stuck = 0, retries = 0 }
end

local state = { auto = true, busy = false, action = "starting", job = nil }
local cooldown = {}
local function ready(key, seconds)
	local now = os.clock()
	if cooldown[key] and now - cooldown[key] < seconds then return false end
	cooldown[key] = now
	return true
end

-- ================= actions =================
local function acceptOffer(off)
	local id = field(off, "Id", nil)
	if id == nil then return end
	log(("accept %s $%s"):format(vehicleName(off), tostring(field(off, "Payment", "?"))))
	state.action = "accepting"
	local ok, err = call("AcceptCustomerJob", id)
	log(("  → %s %s"):format(tostring(ok), tostring(err)))
	task.wait(0.8)
end

local function completeJob(job)
	local miss = missingParts(job)
	if #miss > 0 then
		log("complete blocked, missing: " .. table.concat(miss, ", "))
		return false
	end
	log("complete " .. tostring(field(job, "Id", nil)))
	state.action = "completing"
	local ok, err = call("CompleteCustomerJob", field(job, "Id", nil))
	log(("  → %s %s"):format(tostring(ok), tostring(err)))
	task.wait(0.9)
	return ok == true
end

local function orderOnce(job)
	if not ready("order", 20) then return end
	local ok, res = call("OrderJobParts", field(job, "Id", nil))
	log(("order parts → %s %s"):format(tostring(ok), tostring(res)))
end

local function findDeliveryBox()
	local best
	for _, b in ipairs(CS:GetTagged("PartDeliveryBox")) do
		if b:GetAttribute("DeliveryId") ~= nil then
			if not best then best = b
			elseif (tonumber(b:GetAttribute("DespawnAt")) or 0) > (tonumber(best:GetAttribute("DespawnAt")) or 0) then
				best = b
			end
		end
	end
	return best
end

local function openIfBox()
	local box = findDeliveryBox()
	if not box then return false end
	local id = box:GetAttribute("DeliveryId")
	local ok, res = call("OpenPartDelivery", id)
	log(("open delivery %s → %s"):format(tostring(id), tostring(ok)))
	task.wait(0.6)
	return true
end

local function taskCats(job)
	local set = {}
	for _, t in ipairs(getTasks(job)) do
		local c = normCat(field(t, "Target", nil))
		if c then set[c] = true end
	end
	return set
end

-- remove all bay parts, ordered, retrying blocked ones each pass
local function teardownPass(car)
	local parts = engineParts(car)
	if #parts == 0 then return true, 0 end
	table.sort(parts, function(a, b) return removeRank(a.cat) < removeRank(b.cat) end)
	local prog = 0
	for _, p in ipairs(parts) do
		if p.inst.Parent and p.inst:IsDescendantOf(car) then
			if detach(car, p.inst) then prog = prog + 1 end
		end
	end
	return false, prog
end

-- install detached parts in reverse order
local function assemblePass(car)
	local loose = collectLoose(car)
	local byCat, order = {}, {}
	for _, e in ipairs(loose) do
		if not findInstalled(car, e.cat) then
			local good = not isScrapped(e.cat, e.dmg)
			local score = good and e.dmg or -1
			local cur = byCat[e.cat]
			if not cur then
				byCat[e.cat] = { e = e, score = score }
				order[#order + 1] = e.cat
			elseif score > cur.score then
				byCat[e.cat].e = e
				byCat[e.cat].score = score
			end
		end
	end
	if #order == 0 then return true, 0 end
	table.sort(order, function(a, b) return removeRank(a) > removeRank(b) end)
	local prog = 0
	for _, cat in ipairs(order) do
		local e = byCat[cat].e
		if install(car, e.inst, cat) then prog = prog + 1 end
	end
	return false, prog
end

-- repair round: replacements, then Rust/Wear/Charge batches
local function repairRound(car, job)
	local engineId = jobEngineId(job)
	local loose = collectLoose(car)
	local live = {}
	for _, e in ipairs(loose) do
		if not findInstalled(car, e.cat) then
			e.dmg = tonumber(e.inst:GetAttribute("Damage")) or e.dmg
			e.rust = tonumber(e.inst:GetAttribute("Rust")) or e.rust
			live[#live + 1] = e
		end
	end

	-- replace scrapped parts
	for _, e in ipairs(live) do
		if isScrapped(e.cat, e.dmg) then
			local haveGood = false
			for _, o in ipairs(live) do
				if o.cat == e.cat and not isScrapped(o.cat, o.dmg) then haveGood = true end
			end
			if not haveGood then
				if not withdraw(e.cat, engineId) then orderOnce(job) end
				return true
			end
		end
	end

	local worked = false
	for _, factor in ipairs({ "Rust", "Wear", "Charge" }) do
		local batch = {}
		for _, e in ipairs(live) do
			if #batch >= 3 then break end
			if not isScrapped(e.cat, e.dmg) then
				local dmg = tonumber(e.inst:GetAttribute("Damage")) or e.dmg
				local rust = tonumber(e.inst:GetAttribute("Rust")) or e.rust
				if factor == "Rust" and e.cat ~= "Battery" and rust > 0 then
					batch[#batch + 1] = e
				elseif factor == "Wear" and e.cat ~= "Battery" and rust <= 0 and (100 - dmg - rust) > 0 then
					batch[#batch + 1] = e
				elseif factor == "Charge" and e.cat == "Battery" and dmg < 100 then
					batch[#batch + 1] = e
				end
			end
		end
		if #batch > 0 then
			worked = true
			runMachineBatch(batch, factor)
		end
	end
	return worked
end

-- ================= auto =================
local function autoStep()
	local cj = getCJ()
	if not cj then state.action = "no CustomerJobs"; return end

	local job = getActiveJob(cj)
	state.job = job

	if not job then
		resetPipe(nil)
		local offers = getOffers(cj)
		if #offers == 0 then state.action = "waiting for offer"; return end
		if ready("accept", 6) then
			table.sort(offers, function(a, b)
				return (tonumber(field(a, "Payment", 0)) or 0) > (tonumber(field(b, "Payment", 0)) or 0)
			end)
			acceptOffer(offers[1])
		end
		return
	end

	local jobId = tostring(field(job, "Id", nil))
	if pipe.id ~= jobId then resetPipe(jobId) end

	local tasks = getTasks(job)
	local inc = 0
	for _, t in ipairs(tasks) do
		if field(t, "IsComplete", false) ~= true then inc = inc + 1 end
	end
	local miss = missingParts(job)

	if inc == 0 and #miss == 0 then
		if ready("complete", 4) then completeJob(job) end
		return
	end

	local car = findJobCar(field(job, "Id", nil))
	if not car then state.action = "waiting for car"; return end

	log(("phase %s · tasks %d · missing %d"):format(pipe.phase, inc, #miss))

	if pipe.phase == "teardown" then
		local empty, prog = teardownPass(car)
		if empty then
			pipe.phase = "repair"
			pipe.stuck = 0
			log("bay empty → repair")
		elseif prog > 0 then
			pipe.stuck = 0
		else
			pipe.stuck = pipe.stuck + 1
			if pipe.stuck >= 3 then
				pipe.phase = "repair"
				log("teardown stalled → repair")
			end
		end
		return
	end

	if pipe.phase == "repair" then
		if openIfBox() then return end
		local worked = repairRound(car, job)
		if worked then return end
		-- make sure every task category has a part somewhere
		local need = false
		for cat in pairs(taskCats(job)) do
			if not findInstalled(car, cat) and not findDetached(cat) then
				local engineId = jobEngineId(job)
				if not withdraw(cat, engineId) then orderOnce(job) end
				need = true
				break
			end
		end
		if need then return end
		if #collectLoose(car) == 0 then
			pipe.phase = "verify"
			log("nothing loose → verify")
		else
			pipe.phase = "assemble"
			log("repair done → assemble")
		end
		pipe.stuck = 0
		return
	end

	if pipe.phase == "assemble" then
		local none, prog = assemblePass(car)
		if none then
			pipe.phase = "verify"
			log("all installed → verify")
		elseif prog > 0 then
			pipe.stuck = 0
		else
			pipe.stuck = pipe.stuck + 1
			if pipe.stuck >= 4 then
				pipe.phase = "verify"
				log("assemble stalled → verify")
			end
		end
		return
	end

	if pipe.phase == "verify" then
		if #miss == 0 and inc == 0 then
			if ready("complete", 4) then completeJob(job); pipe.phase = "done" end
			return
		end
		if pipe.retries < 1 then
			pipe.retries = pipe.retries + 1
			pipe.phase = "teardown"
			pipe.stuck = 0
			log(("verify retry %d · inc %d miss %d"):format(pipe.retries, inc, #miss))
			return
		end
		state.action = ("stuck · tasks %d missing %d"):format(inc, #miss)
		if ready("verifywarn", 6) then
			log(("stuck · missing %s"):format(#miss > 0 and table.concat(miss, ",") or "none"))
		end
		return
	end

	if pipe.phase == "done" then
		state.action = "job done"
	end
end

-- ================= UI =================
local C = {
	bg = Color3.fromRGB(18, 18, 22),
	header = Color3.fromRGB(30, 30, 36),
	panel = Color3.fromRGB(26, 26, 32),
	surface = Color3.fromRGB(44, 44, 54),
	text = Color3.fromRGB(238, 238, 244),
	muted = Color3.fromRGB(148, 148, 162),
	accent = Color3.fromRGB(96, 126, 255),
	ok = Color3.fromRGB(92, 214, 132),
	bad = Color3.fromRGB(226, 74, 74),
	line = Color3.fromRGB(64, 64, 78),
}

local W, H, SIDEBAR = 720, 540, 104

local gui = Instance.new("ScreenGui")
gui.Name = "JobLoopGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true

local win = Instance.new("Frame")
win.Position = UDim2.new(0, 30, 0, 50)
win.Size = UDim2.fromOffset(W, H)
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
head.B