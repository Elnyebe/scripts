-- Job Loop v19 - exact remote flow
print("[JobLoop] loading v19")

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
local CarPartCmds   = req(Modules, "CarPartCmds")
local PartCondition = req(Shared, "PartCondition")
local CarAssembly   = req(Shared, "CarAssembly")
local ShopMachines  = req(Shared, "ShopMachines")
local DetachedPart  = req(Shared, "DetachedPart")

local Rem = RS:FindFirstChild("Remotes")
local RF = Rem and Rem:FindFirstChild("Functions")
local RE = Rem and Rem:FindFirstChild("Events")

local DIRECT_BUY = true
local FACTORS = { "Wear", "Rust", "Charge" }
local LANES = { Rust = 3, Wear = 3, Charge = 3 }
local PART_MAX_TRIES = 24
local SUPPLY_RETRY = 8
local COMPLETE_RETRY = 3

local gui = nil
local state = { auto = true, busy = false, action = "starting", job = nil }
local pipe = {
	id = nil, phase = "teardown", didWork = false,
	stuck = 0, retries = 0, stalled = 0, ordered = false, warned = false
}
local lastPhaseSig = ""

local supplyRunning = false
local supplyAttempted = {}
local attemptedOffers = {}
local completeAt = {}

local logLines, LOG_MAX = {}, 300
local function log(msg)
	logLines[#logLines + 1] = ("%s %s"):format(os.date("%H:%M:%S"), tostring(msg))
	if #logLines > LOG_MAX then table.remove(logLines, 1) end
end

local invalidateData = function() end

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

local function safeGet(t, k)
	if type(t) ~= "table" then return nil, false end
	local ok, v = pcall(function() return t[k] end)
	if not ok then return nil, false end
	return v, true
end

local function arrItems(t, max)
	max = max or 200
	local out = {}
	if type(t) ~= "table" then return out end
	local okLen, n = pcall(function() return #t end)
	if not okLen or type(n) ~= "number" then n = 0 end
	local limit = math.min(math.max(n or 0, 0), max)
	for i = 1, limit do
		local ok, v = pcall(function() return t[i] end)
		if ok and v ~= nil then out[#out + 1] = v end
	end
	for i = limit + 1, math.min(limit + 8, max) do
		local ok, v = pcall(function() return t[i] end)
		if ok and v ~= nil then out[#out + 1] = v else break end
	end
	return out
end

local dataCache = { at = 0, data = nil }
invalidateData = function() dataCache.at = 0; dataCache.data = nil end

local function rawData()
	local now = os.clock()
	if dataCache.data and now - dataCache.at < 0.5 then return dataCache.data end
	local d = nil
	if ClientData and ClientData.Get then
		local ok, r = pcall(ClientData.Get, true)
		if ok and type(r) == "table" then d = r end
	end
	dataCache.data, dataCache.at = d, now
	return d
end

local function freshPlayerData()
	local ok, d = call("GetPlayerData")
	if ok and type(d) == "table" then return d end
	return nil
end

local invCache = { at = 0, items = nil }
local function invalidateInventory() invCache.at = 0; invCache.items = nil end

local function getInventory(force)
	local now = os.clock()
	if not force and invCache.items and now - invCache.at < 2 then return invCache.items end
	local d = force and freshPlayerData() or nil
	if not d then d = rawData() end
	local items = d and arrItems(field(d, "Inventory", nil), 200) or {}
	invCache.items, invCache.at = items, now
	return items
end

local function getCJ()
	local d = rawData()
	if not d then return nil end
	local cj = field(d, "CustomerJobs", nil)
	return type(cj) == "table" and cj or nil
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

local function getTasks(job)
	return arrItems(field(job, "Tasks", nil), 64)
end

local function vehicleIdOf(j)
	local v = field(j, "Vehicle", nil)
	if type(v) == "table" then
		return field(v, "Id", nil) or field(v, "Name", nil) or field(v, "DisplayName", nil)
	end
	if typeof and typeof(v) == "Instance" then
		local ok, n = pcall(function() return v.Name end)
		if ok then return n end
	end
	if v ~= nil then return tostring(v) end
	return nil
end

-- ================= item helpers =================
local CAT_ALIAS = {
	Engine = "Block", EngineBlock = "Block", Motor = "Block",
	Intake = "IntakeManifold", Exhaust = "ExhaustManifold",
	Valve = "ValveCover", Wire = "Wiring", Harness = "Wiring",
	Gearbox = "Transmission", Computer = "ECU",
}
local KNOWN_CATS = {
	Wiring = true, IntakeManifold = true, ExhaustManifold = true,
	ValveCover = true, Block = true, EngineBlock = true, Radiator = true,
	Transmission = true, Battery = true, ECU = true,
}

local function canonCat(c)
	if type(c) ~= "string" or c == "" then return nil end
	c = c:gsub("[%s_]+", "")
	c = (c:gsub("^%l", string.upper))
	return CAT_ALIAS[c] or c
end

local function catKey(c)
	return canonCat(c) or c
end

local function catFromId(id)
	if type(id) ~= "string" then return nil end
	local segs = {}
	for seg in id:gmatch("[^%-_]+") do segs[#segs + 1] = seg end
	for i = #segs, 1, -1 do
		local raw = segs[i]
		local c = canonCat(raw)
		if c and (KNOWN_CATS[raw] or KNOWN_CATS[c]) then return c end
	end
	return nil
end

local function itemCategory(item)
	if CarPartCmds and CarPartCmds.CategoryOf then
		local ok, c = pcall(CarPartCmds.CategoryOf, item)
		if ok then
			c = canonCat(c)
			if c and KNOWN_CATS[c] then return c end
		end
	end

	local c = catFromId(safeGet(item, "ItemId"))
	if c then return c end

	local md = safeGet(item, "Metadata")
	for _, k in ipairs({ "Category", "EngineCategory", "Class", "Type" }) do
		c = canonCat(safeGet(md, k)) or canonCat(safeGet(item, k))
		if c and KNOWN_CATS[c] then return c end
	end
	return nil
end

local function itemDamage(item)
	local md = safeGet(item, "Metadata")
	local d = safeGet(md, "Damage") or safeGet(item, "Damage") or safeGet(md, "Condition")
	if type(d) == "number" then return d end
	local id = safeGet(item, "ItemId")
	if type(id) == "string" then
		local q = id:match("([^%-_]+)$")
		if q then
			q = q:lower()
			if q:find("scrap") or q:find("broken") or q:find("damaged") then return 10 end
			if q:find("used") or q:find("worn") then return 55 end
		end
	end
	return 100
end

local function itemUUID(item)
	local md = safeGet(item, "Metadata")
	for _, k in ipairs({ "UUID", "Uuid", "uuid", "Guid", "GUID", "Id" }) do
		local v = safeGet(item, k) or safeGet(md, k)
		if typeof(v) == "string" and v ~= "" then return v end
	end
	return nil
end

local function partId(inst)
	for _, k in ipairs({ "UUID", "Uuid", "Guid", "GUID", "Id", "PartId", "ItemId", "SKU", "Sku" }) do
		local v = inst:GetAttribute(k)
		if typeof(v) == "string" and v ~= "" then return k .. "=" .. v end
	end
	return nil
end

-- ================= engine compatibility =================
local ENGINE_KEYS = { "EngineId", "Engine", "EngineDirId" }
local COMPAT_KEYS = { "CompatibleEngines", "Engines", "EngineList" }
local ENGINE_ATTRS = { "EngineId", "EngineDirId", "Engine", "CompatibleEngine", "EngineType" }
local COMPAT_ATTRS = { "CompatibleEngines", "Engines", "EngineList" }

local function addEngineValue(set, primary, v)
	if typeof(v) ~= "string" or v == "" then return primary end
	set[v] = true
	if primary == nil then return v end
	return primary
end

local function addEngineTable(set, primary, v)
	if type(v) ~= "table" then return primary end
	for _, x in pairs(v) do
		primary = addEngineValue(set, primary, x)
	end
	return primary
end

local function engineIdFromMutatingCall(fn, arg)
	local probe = arg or {}
	local ok, ret = pcall(fn, probe)
	if ok and typeof(ret) == "string" and ret ~= "" then return ret end
	for _, k in ipairs({ "EngineId", "Engine", "EngineDirId", "Id", "Name" }) do
		local okGet, v = pcall(function() return probe[k] end)
		if okGet and typeof(v) == "string" and v ~= "" then return v end
	end
	return nil
end

local function engineSetPrimaryOfItem(item)
	local set, primary = {}, nil
	if type(item) ~= "table" then return set, primary end

	local md = safeGet(item, "Metadata")
	for _, k in ipairs(ENGINE_KEYS) do
		primary = addEngineValue(set, primary, safeGet(md, k) or safeGet(item, k))
	end

	local lo = safeGet(md, "Loadout")
	if type(lo) == "table" then
		primary = addEngineValue(set, primary, safeGet(lo, "EngineId"))
	end

	for _, k in ipairs(COMPAT_KEYS) do
		primary = addEngineTable(set, primary, safeGet(md, k) or safeGet(item, k))
	end

	if CarPartCmds then
		if type(CarPartCmds.GetEngineId) == "function" then
			local ok, id = pcall(CarPartCmds.GetEngineId, item)
			primary = addEngineValue(set, primary, ok and id or nil)
			if not primary then
				primary = addEngineValue(set, primary, engineIdFromMutatingCall(CarPartCmds.GetEngineId, {}))
			end
		end
		if type(CarPartCmds.GetDirectoryEntry) == "function" then
			local ok, entry = pcall(CarPartCmds.GetDirectoryEntry, item)
			if ok and type(entry) == "table" then
				for _, k in ipairs(ENGINE_KEYS) do
					primary = addEngineValue(set, primary, entry[k])
				end
				for _, k in ipairs(COMPAT_KEYS) do
					primary = addEngineTable(set, primary, entry[k])
				end
			end
		end
	end

	return set, primary
end

local function engineDataForInstance(inst)
	local set, primary = {}, nil
	if not inst then return set, primary end

	local function scan(o)
		for _, k in ipairs(ENGINE_ATTRS) do
			primary = addEngineValue(set, primary, o:GetAttribute(k))
		end
		for _, k in ipairs(COMPAT_ATTRS) do
			primary = addEngineTable(set, primary, o:GetAttribute(k))
		end

		local cls = o:GetAttribute("Class")
		local iid = o:GetAttribute("ItemId") or o:GetAttribute("SKU") or o:GetAttribute("Sku")
		if CarPartCmds and cls and iid then
			local proxy = { Class = cls, ItemId = iid, Metadata = {} }
			if type(CarPartCmds.GetEngineId) == "function" then
				local ok, id = pcall(CarPartCmds.GetEngineId, proxy)
				primary = addEngineValue(set, primary, ok and id or nil)
			end
			if type(CarPartCmds.GetDirectoryEntry) == "function" then
				local ok, entry = pcall(CarPartCmds.GetDirectoryEntry, proxy)
				if ok and type(entry) == "table" then
					for _, k in ipairs(ENGINE_KEYS) do
						primary = addEngineValue(set, primary, entry[k])
					end
					for _, k in ipairs(COMPAT_KEYS) do
						primary = addEngineTable(set, primary, entry[k])
					end
				end
			end
		end
	end

	scan(inst)
	for _, d in ipairs(inst:GetDescendants()) do scan(d) end
	return set, primary
end

local function engineScoreSet(set, primary, engineId)
	if not engineId then return 1 end
	if type(set) == "table" and set[engineId] then
		return primary == engineId and 3 or 2
	end
	if not primary then
		if type(set) ~= "table" then return 1 end
		for _ in pairs(set) do return 0 end
		return 1
	end
	return 0
end

local function itemEngineScore(item, engineId)
	local set, primary = engineSetPrimaryOfItem(item)
	return engineScoreSet(set, primary, engineId), primary
end

local function entryEngineScore(entry, engineId)
	if not entry then return 0, nil end
	return engineScoreSet(entry.engSet, entry.engPrimary, engineId), entry.engPrimary
end

local function isScrapped(cat, dmg)
	if cat == "Battery" then return false end
	if PartCondition and PartCondition.IsScrapped then
		local ok, r = pcall(PartCondition.IsScrapped, cat, dmg)
		if ok then return r end
	end
	return (dmg or 100) < 15
end

local function countCatCompatible(items, cat, engineId)
	local n = 0
	for _, it in ipairs(items) do
		if itemCategory(it) == cat and itemEngineScore(it, engineId) > 0 then n = n + 1 end
	end
	return n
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
	if type(md) == "table" then
		local lo = field(md, "Loadout", nil)
		if type(lo) == "table" then
			local e = field(lo, "EngineId", nil)
			if typeof(e) == "string" and e ~= "" then return e end
		end
		local e = field(md, "EngineId", nil) or field(md, "Engine", nil)
		if typeof(e) == "string" and e ~= "" then return e end
	end

	if CarPartCmds and type(CarPartCmds.GetEngineId) == "function" then
		local e = engineIdFromMutatingCall(CarPartCmds.GetEngineId, {})
		if e then return e end
	end

	return nil
end

local missCache = { id = nil, at = 0, list = nil }
local function missingParts(job)
	if not (CarAssembly and CarAssembly.GetMissing) then return {} end
	local v = field(job, "Vehicle", nil)
	if type(v) ~= "table" then return {} end
	local id = field(v, "Id", nil)
	if missCache.id == id and os.clock() - missCache.at < 0.8 then return missCache.list end

	local md = field(v, "Metadata", nil)
	if type(md) ~= "table" then md = {} end

	local ok, m = pcall(CarAssembly.GetMissing, id, md)
	local list = (ok and type(m) == "table") and arrItems(m, 32) or {}
	missCache.id, missCache.at, missCache.list = id, os.clock(), list
	return list
end

local function normCat(v)
	if type(v) == "string" then return v end
	if type(v) == "table" then
		return field(v, "Name", nil) or field(v, "Category", nil) or field(v, "Class", nil)
	end
	return nil
end

local function missingCatSet(job)
	local set = {}
	for _, m in ipairs(missingParts(job)) do
		local c = catKey(normCat(m))
		if c then set[c] = true end
	end
	return set
end

-- ================= world =================
local carCache = { id = nil, car = nil, at = 0 }
local function findJobCar(jobId, job)
	if carCache.id == jobId and carCache.car and carCache.car.Parent
		and os.clock() - carCache.at < 2 then return carCache.car end

	local vid = job and vehicleIdOf(job) or nil
	if vid then
		local root = WS:FindFirstChild("__PLAYERCARS")
		if root then
			local car = root:FindFirstChild(vid)
			if car and car:IsA("Model") then
				carCache.id, carCache.car, carCache.at = jobId, car, os.clock()
				return car
			end
		end
	end

	local found = nil
	for _, m in ipairs(CS:GetTagged("CustomerJobCar")) do
		if m:IsA("Model") and m:GetAttribute("CustomerJobId") == jobId then found = m break end
	end
	carCache.id, carCache.car, carCache.at = jobId, found, os.clock()
	return found
end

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

local machineCache = { at = 0, by = {} }
local function machinesByFactor()
	if machineCache.by.Rust and machineCache.by.Wear and machineCache.by.Charge
		and os.clock() - machineCache.at < 10 then return machineCache.by end
	local list = machineModels()
	local by = {}
	for _, factor in ipairs(FACTORS) do
		local got = nil
		if ShopMachines and type(ShopMachines.FindByFactor) == "function" then
			local ok, name = pcall(ShopMachines.FindByFactor, factor)
			if ok and type(name) == "string" then
				for _, m in ipairs(list) do if m.Name == name then got = m break end end
			end
		end
		if not got and MACHINE_FOR[factor] then
			for _, m in ipairs(list) do if m.Name == MACHINE_FOR[factor] then got = m break end end
		end
		if not got and ShopMachines and type(ShopMachines.Get) == "function" then
			for _, m in ipairs(list) do
				local okd, def = pcall(function() return ShopMachines.Get(m.Name) end)
				if okd and type(def) == "table" and def.Factor == factor then got = m break end
			end
		end
		if not got then
			for _, m in ipairs(list) do
				local ln = m.Name:lower()
				for _, k in ipairs(MACHINE_KEYS[factor] or {}) do
					if ln:find(k, 1, true) then got = m break end
				end
				if got then break end
			end
		end
		by[factor] = got
	end
	machineCache.by, machineCache.at = by, os.clock()
	return by
end

local looseCache = { at = 0, list = nil }
local epCache = { car = nil, at = 0, list = nil }

local function topLoose(root, d, cat)
	local top = d
	local p = d.Parent
	while p and p ~= root and p:IsDescendantOf(root) do
		if p:GetAttribute("EngineCategory") == cat then top = p end
		p = p.Parent
	end
	return top
end

local function collectLoose()
	if looseCache.list and os.clock() - looseCache.at < 0.4 then return looseCache.list end
	local out, seen = {}, {}
	local debris = WS:FindFirstChild("__DEBRIS")
	local loose = debris and debris:FindFirstChild("LooseParts")
	local function consider(inst, rawCat, root)
		local top = root and topLoose(root, inst, rawCat) or inst
		if seen[top] then return end
		seen[top] = true
		local eset, eprimary = engineDataForInstance(top)
		out[#out + 1] = {
			inst = top, cat = catKey(rawCat),
			dmg = tonumber(top:GetAttribute("Damage")) or 100,
			rust = tonumber(top:GetAttribute("Rust")) or 0,
			engSet = eset, engPrimary = eprimary,
		}
	end
	if loose then
		for _, root in ipairs(loose:GetChildren()) do
			for _, d in ipairs(root:GetDescendants()) do
				local cat = d:GetAttribute("EngineCategory")
				if cat and (d:IsA("Model") or d:IsA("BasePart")) then consider(d, cat, root) end
			end
		end
	end
	for _, d in ipairs(CS:GetTagged("DetachedEnginePart")) do
		local cat = d:GetAttribute("EngineCategory")
		if cat then consider(d, cat, nil) end
	end
	looseCache.list, looseCache.at = out, os.clock()
	return out
end

local function invalidateLoose() looseCache.at = 0 end

local function findDetached(cat, engineId)
	local want = catKey(cat)
	local fallback = nil
	for _, e in ipairs(collectLoose()) do
		if e.cat == want then
			local score = entryEngineScore(e, engineId)
			if score > 0 then return e.inst end
			if not fallback then fallback = e.inst end
		end
	end
	return engineId and nil or fallback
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
	local want = catKey(cat)
	for _, d in ipairs(car:GetDescendants()) do
		local raw = d:GetAttribute("EngineCategory")
		if raw and catKey(raw) == want and (d:IsA("Model") or d:IsA("BasePart")) then
			return topWithCat(car, d, raw)
		end
	end
	return nil
end

local function engineParts(car)
	if not car then return {} end
	if epCache.car == car and os.clock() - epCache.at < 0.5 then return epCache.list end
	local out, seen = {}, {}
	for _, d in ipairs(car:GetDescendants()) do
		local raw = d:GetAttribute("EngineCategory")
		if raw and (d:IsA("Model") or d:IsA("BasePart")) then
			local top = topWithCat(car, d, raw)
			if not seen[top] then
				seen[top] = true
				local eset, eprimary = engineDataForInstance(top)
				out[#out + 1] = {
					inst = top, cat = catKey(raw),
					dmg = tonumber(top:GetAttribute("Damage")) or 100,
					rust = tonumber(top:GetAttribute("Rust")) or 0,
					engSet = eset, engPrimary = eprimary,
				}
			end
		end
	end
	epCache.car, epCache.at, epCache.list = car, os.clock(), out
	return out
end

local function releaseMounts()
	if not DetachedPart or type(DetachedPart.Unpin) ~= "function" then return end
	local n = 0
	for _, e in ipairs(collectLoose()) do
		local ok, pinned = pcall(function()
			return DetachedPart.IsPinned and DetachedPart.IsPinned(e.inst)
		end)
		if ok and pinned then pcall(DetachedPart.Unpin, e.inst); n = n + 1 end
		pcall(function() e.inst:SetAttribute("Repairing", false) end)
	end
	if n > 0 then log("released " .. n .. " pinned part(s)") end
end

-- ================= docking + slot repair =================
local dockSig = setmetatable({}, { __mode = "k" })
local dockAnchor = setmetatable({}, { __mode = "k" })
local skipFactor = setmetatable({}, { __mode = "k" })
local repairAttempts = setmetatable({}, { __mode = "k" })

local function setSkipped(inst, factor)
	local t = skipFactor[inst]
	if not t then t = {}; skipFactor[inst] = t end
	t[factor] = true
end

local function isSkipped(inst, factor)
	local t = skipFactor[inst]
	return t ~= nil and t[factor] == true
end

local function dockPart(inst, machine)
	if not inst or not machine then return false end
	if dockSig[inst] == machine then return true end

	local root = inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
	if not root then return false end

	local piv = nil
	if ShopMachines and type(ShopMachines.DockPivot) == "function" then
		local ok, p = pcall(ShopMachines.DockPivot, machine, inst)
		if ok and p then piv = p end
	end
	if not piv and ShopMachines and type(ShopMachines.GetMount) == "function" then
		local ok, p = pcall(function() return ShopMachines.GetMount(machine) end)
		if ok and typeof(p) == "CFrame" then piv = p end
	end
	if not piv then return false end

	local wasAnchored = root.Anchored
	root.Anchored = true
	pcall(function() inst:PivotTo(piv) end)
	dockAnchor[inst] = { root = root, was = wasAnchored }
	pcall(function() inst:SetAttribute("Repairing", true) end)
	dockSig[inst] = machine
	return true
end

local function undockPart(inst)
	if not inst or not dockSig[inst] then return end
	pcall(function() inst:SetAttribute("Repairing", false) end)
	local a = dockAnchor[inst]
	if a and a.root and a.root.Parent then
		a.root.Anchored = a.was
		pcall(function()
			a.root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
			a.root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
		end)
	end
	dockAnchor[inst] = nil
	dockSig[inst] = nil
end

local function refreshEntry(e)
	if not e or not e.inst or not e.inst.Parent then return false end
	e.dmg = tonumber(e.inst:GetAttribute("Damage")) or e.dmg or 100
	e.rust = tonumber(e.inst:GetAttribute("Rust")) or e.rust or 0
	return true
end

local function factorDeficit(e, factor)
	if not e then return 0 end
	if PartCondition and PartCondition.RepairableDeficit then
		local tries = {
			function() return PartCondition.RepairableDeficit(e.dmg, e.rust, e.cat, factor) end,
			function() return PartCondition.RepairableDeficit(e.cat, e.dmg, e.rust, factor) end,
			function() return PartCondition.RepairableDeficit(e.dmg, e.rust, factor, e.cat) end,
			function() return PartCondition.RepairableDeficit(e.cat, factor, e.dmg, e.rust) end,
			function() return PartCondition.RepairableDeficit(factor, e.cat, e.dmg, e.rust) end,
		}
		for _, fn in ipairs(tries) do
			local ok, v = pcall(fn)
			if ok and type(v) == "number" and v > 0 then return v end
		end
	end
	if factor == "Rust" then return tonumber(e.rust) or 0 end
	if factor == "Wear" then return math.max(0, 100 - (e.dmg or 100) - (e.rust or 0)) end
	return 0
end

local function needsFactor(e, factor)
	if not e or not e.inst or not e.inst.Parent then return false end
	if isSkipped(e.inst, factor) then return false end
	if not refreshEntry(e) then return false end
	if isScrapped(e.cat, e.dmg) then return false end
	if e.cat == "Battery" then return factor == "Charge" and e.dmg < 100 end
	if factor == "Charge" then return false end
	return factorDeficit(e, factor) > 0
end

local function eligibleFactors(e)
	local out = {}
	if not e then return out end
	for _, f in ipairs(FACTORS) do
		if needsFactor(e, f) then out[#out + 1] = f end
	end
	return out
end

local function repairLanes(live)
	local machines = machinesByFactor()
	local q = { Rust = {}, Wear = {}, Charge = {} }
	local inFlight = setmetatable({}, { __mode = "k" })
	local active, processed, stop, inFlightCount = 0, 0, false, 0

	local function queuedCount()
		local n = 0
		for _, f in ipairs(FACTORS) do n = n + #q[f] end
		return n
	end

	local function removeFromQueues(inst)
		for _, f in ipairs(FACTORS) do
			for i = #q[f], 1, -1 do
				if q[f][i].inst == inst then table.remove(q[f], i) end
			end
		end
	end

	local function push(e, factor)
		if not e or not e.inst or not machines[factor] then return end
		if inFlight[e.inst] or isSkipped(e.inst, factor) then return end
		if not needsFactor(e, factor) then return end
		for _, x in ipairs(q[factor]) do if x.inst == e.inst then return end end
		local fs = eligibleFactors(e)
		local entry = { inst = e.inst, cat = e.cat, only = (#fs <= 1) }
		if entry.only then table.insert(q[factor], 1, entry) else q[factor][#q[factor] + 1] = entry end
	end

	local function requeue(e, doneFactor)
		if not e or not e.inst then return end
		inFlight[e.inst] = nil
		inFlightCount = math.max(0, inFlightCount - 1)
		if not refreshEntry(e) then return end
		for _, f in ipairs(FACTORS) do
			if f ~= doneFactor then push(e, f) end
		end
	end

	for _, e in ipairs(live) do
		if not isScrapped(e.cat, e.dmg) then
			for _, f in ipairs(eligibleFactors(e)) do push(e, f) end
		end
	end

	local summary = {}
	for _, f in ipairs(FACTORS) do summary[#summary + 1] = ("%s=%d"):format(f, #q[f]) end
	log("slot dispatch " .. table.concat(summary, " "))

	for _, factor in ipairs(FACTORS) do
		local machine = machines[factor]
		if not machine then
			if #q[factor] > 0 then log("no machine for " .. factor .. " - dropped " .. #q[factor]) end
			q[factor] = {}
		else
			local slots = math.min(LANES[factor] or 3, 3)
			for _ = 1, slots do
				active = active + 1
				task.spawn(function()
					while gui.Parent and not stop do
						local e = table.remove(q[factor], 1)
						if e then
							if not inFlight[e.inst] and needsFactor(e, factor) and e.inst.Parent then
								inFlight[e.inst] = factor
								inFlightCount = inFlightCount + 1
								removeFromQueues(e.inst)

								if dockPart(e.inst, machine) then
									local tries = 0
									while gui.Parent and tries < PART_MAX_TRIES do
										fire("RepairPart", e.inst, factor, nil)
										tries = tries + 1
										task.wait(0.05)
										if not needsFactor(e, factor) then break end
									end
									undockPart(e.inst)

									local att = repairAttempts[e.inst]
									if not att then att = {}; repairAttempts[e.inst] = att end
									att[factor] = (att[factor] or 0) + 1

									if needsFactor(e, factor) and att[factor] >= 3 then
										setSkipped(e.inst, factor)
										log("repair stalled " .. e.cat .. "/" .. factor
											.. " after " .. att[factor] .. " rounds - skip factor")
									end
								else
									log("dock failed " .. e.cat .. "/" .. factor)
								end

								processed = processed + 1
								requeue(e, factor)
							end
						else
							task.wait()
						end
					end
					active = active - 1
				end)
			end
			log(("slots %d x %s on %s"):format(slots, factor, machine.Name))
		end
	end

	while active > 0 and gui.Parent do
		if queuedCount() == 0 and inFlightCount == 0 then stop = true; break end
		task.wait()
	end

	if processed > 0 then log(("repair dispatch: %d factor job(s) processed"):format(processed)) end
	return processed
end

-- ================= detach / install =================
local REMOVE_ORDER = {
	"Wiring", "IntakeManifold", "ExhaustManifold", "ValveCover", "Block", "EngineBlock", "Radiator",
}
local FREE_ORDER = { "Transmission", "Battery", "ECU" }
local CHASSIS_CATS = { Battery = true }

local function removeRank(cat)
	local i = table.find(REMOVE_ORDER, cat)
	if i then return i end
	if table.find(FREE_ORDER, cat) then return 7 end
	return 50
end

local detachEngine = {
	function(car, p) return call("DetachEnginePart", p) end,
	function(car, p) return call("DetachEnginePart", car, p, nil) end,
	function(car, p) return call("DetachEnginePart", car, p) end,
}
local detachChassis = {
	function(car, p) return call("DetachChassisPart", p) end,
	function(car, p) return call("DetachChassisPart", car, p, nil) end,
	function(car, p) return call("DetachChassisPart", car, p) end,
}
local detachIdx = { engine = 1, chassis = 1 }

local function detach(car, part, cat)
	local key = CHASSIS_CATS[cat] and "chassis" or "engine"
	local list = key == "chassis" and detachChassis or detachEngine
	local start = detachIdx[key] or 1
	for k = 0, #list - 1 do
		local i = ((start + k - 1) % #list) + 1
		list[i](car, part)
		for w = 1, 5 do
			task.wait(0.07)
			if not part:IsDescendantOf(car) then
				detachIdx[key] = i
				epCache.at, looseCache.at, missCache.at = 0, 0, 0
				return true
			end
		end
	end
	return false
end

local installEngine = {
	{ name = "Engine(car,part,nil)", fn = function(car, p) return call("InstallEngineComponent", car, p, nil) end },
	{ name = "Engine(car,part)", fn = function(car, p) return call("InstallEngineComponent", car, p) end },
}
local installChassis = {
	{ name = "Chassis(car,part,nil)", fn = function(car, p) return call("InstallChassisPart", car, p, nil) end },
	{ name = "Chassis(car,part)", fn = function(car, p) return call("InstallChassisPart", car, p) end },
}
local installIdx = { engine = 1, chassis = 1 }

local function install(car, part, cat, engineId)
	local key = CHASSIS_CATS[cat] and "chassis" or "engine"
	local list = key == "chassis" and installChassis or installEngine
	local had = findInstalled(car, cat)
	local start = installIdx[key] or 1
	for k = 0, #list - 1 do
		local i = ((start + k - 1) % #list) + 1
		for w = 1, 5 do
			list[i].fn(car, part)
			local now = findInstalled(car, cat)
			if now and now ~= had then
				local eset, eprimary = engineDataForInstance(now)
				local instScore, instEng = engineScoreSet(eset, eprimary, engineId)
				if not engineId or instScore > 0 then
					installIdx[key] = i
					epCache.at, looseCache.at, missCache.at = 0, 0, 0
					log(("installed %s%s"):format(cat, engineId and (" - " .. tostring(instEng or "?")) or ""))
					return true
				end
			end
			task.wait(0.07)
		end
	end
	return false
end

local function removeIncompatible(car, job)
	local engineId = jobEngineId(job)
	if not engineId or not car then return 0 end
	local n = 0
	for _, p in ipairs(engineParts(car)) do
		local score, eng = entryEngineScore(p, engineId)
		if score == 0 then
			log(("wrong engine installed: %s %s - detach"):format(p.cat, tostring(eng or "?")))
			if detach(car, p.inst, p.cat) then n = n + 1 end
		end
	end
	if n > 0 then
		epCache.at, looseCache.at, missCache.at = 0, 0, 0
		log("removed " .. n .. " incompatible installed part(s)")
	end
	return n
end

-- ================= inventory in / out =================
local function recoverPart(cat, job)
	local eng = jobEngineId(job)
	local best = nil
	for _, item in ipairs(getInventory(false)) do
		if itemCategory(item) == cat then
			local uuid = itemUUID(item)
			local dmg = itemDamage(item)
			local score, primary = itemEngineScore(item, eng)
			if uuid and score > 0 and not isScrapped(cat, dmg) then
				if not best or score > best.score or (score == best.score and dmg > best.dmg) then
					best = { uuid = uuid, score = score, dmg = dmg, primary = primary }
				end
			end
		end
	end
	if not best then return false end
	log(("inventory - world %s %s dmg %d eng %s"):format(
		cat, best.uuid:sub(1, 8), best.dmg, tostring(best.primary or "?")))
	local ok, res = call("WithdrawPart", best.uuid)
	invalidateInventory()
	invalidateLoose()
	missCache.at = 0

	for i = 1, 12 do
		task.wait(0.12)
		invalidateLoose()
		if findDetached(cat, eng) then
			log("  recovered")
			return true
		end
	end
	log(("  recover failed (%s)"):format(tostring(res)))
	return false
end

local function looseStillThere(inst)
	for _, e in ipairs(collectLoose()) do if e.inst == inst then return true end end
	return false
end

local function storePart(inst)
	if not inst then return false end
	log("store " .. tostring(inst:GetAttribute("EngineCategory")) .. " id=" .. tostring(partId(inst)))
	fire("TouchLoosePart", inst)
	invalidateLoose()
	local shapes = {
		{ name = "PickupLoosePart(part)", fn = function() return call("PickupLoosePart", inst) end },
		{ name = "PickupLoosePart(part,true)", fn = function() return call("PickupLoosePart", inst, true) end },
		{ name = "StoreWrenchPart(part)", fn = function() return call("StoreWrenchPart", inst) end },
		{ name = "StoreWrenchPart(part,nil)", fn = function() return call("StoreWrenchPart", inst, nil) end },
	}
	for _, s in ipairs(shapes) do
		local ok, res = s.fn()
		invalidateLoose()
		if not looseStillThere(inst) then
			invalidateInventory()
			log("  stored via " .. s.name .. " - " .. tostring(res))
			return true
		end
		log("  " .. s.name .. " - " .. tostring(ok) .. " " .. tostring(res))
	end
	log("  store failed")
	return false
end

local openedBoxes = {}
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
	if openedBoxes[id] then return false end
	openedBoxes[id] = true
	local ok = call("OpenPartDelivery", id)
	log(("open delivery %s - %s"):format(tostring(id), tostring(ok)))
	invalidateInventory()
	invalidateLoose()
	missCache.at = 0
	return true
end

local function brief(t)
	if type(t) ~= "table" then return tostring(t) end
	local out, n = {}, 0
	for k, v in pairs(t) do
		if n < 12 then
			out[#out + 1] = tostring(k) .. "=" .. type(v)
			n = n + 1
		end
	end
	return table.concat(out, ",")
end

local previewCache = {}
local function previewNeed(job)
	local id = field(job, "Id", nil)
	local pc = previewCache[id]
	if pc and os.clock() - pc.at < 30 then return pc.list end
	local ok, res = call("PreviewJobParts", id)
	local list = {}
	if ok and type(res) == "table" then
		log("preview " .. tostring(id):sub(1, 8) .. " keys " .. brief(res))
		local a = res
		if type(safeGet(res, "Items")) == "table" then a = safeGet(res, "Items")
		elseif type(safeGet(res, "Parts")) == "table" then a = safeGet(res, "Parts")
		elseif type(safeGet(res, "RequiredParts")) == "table" then a = safeGet(res, "RequiredParts")
		elseif type(safeGet(res, "Required")) == "table" then a = safeGet(res, "Required") end

		local first = arrItems(a, 1)[1]
		if first ~= nil then
			if type(first) == "table" then
				log("preview item1 " .. brief(first))
			else
				log("preview item1 " .. tostring(first))
			end
		end

		for _, v in ipairs(arrItems(a, 32)) do
			if type(v) == "string" then
				local c = catFromId(v)
				if c then list[catKey(c)] = v end
			elseif type(v) == "table" then
				local iid = field(v, "ItemId", nil) or field(v, "PartId", nil)
					or field(v, "Sku", nil) or field(v, "SKU", nil) or field(v, "Id", nil)
				local cat = normCat(field(v, "Category", nil)) or normCat(field(v, "EngineCategory", nil))
					or catFromId(iid) or catFromId(field(v, "Name", nil))
				if cat then list[catKey(cat)] = tostring(iid or field(v, "Name", cat)) end
			end
		end
	end
	local sig = {}
	for c, i in pairs(list) do sig[#sig + 1] = c .. "=" .. tostring(i):sub(1, 24) end
	log("preview: " .. (#sig > 0 and table.concat(sig, ", ") or "none"))
	previewCache[id] = { at = os.clock(), list = list }
	return list
end

local function buyDirect(cat, job)
	local list = previewNeed(job)
	local eng = jobEngineId(job)
	local skus, seen = {}, {}
	local function add(s)
		if type(s) ~= "string" or s == "" or seen[s] then return end
		seen[s] = true
		skus[#skus + 1] = s
	end

	add(list[cat])
	if eng then
		add(tostring(eng) .. "-" .. cat)
		add(tostring(eng) .. "-" .. cat:lower())
		add(tostring(eng) .. "-" .. cat:lower() .. "-stock")
	end
	add(cat)
	add(cat:lower())
	add("stock-" .. cat:lower())
	add(cat:lower() .. "-stock")
	add(cat .. "-stock")

	local before = countCatCompatible(getInventory(false), cat, eng)
	local shapes = {
		function(s) return call("BuyStorePart", s) end,
		function(s) return call("OrderStorePart", s) end,
		function(s) return call("BuyStorePart", s, 1) end,
	}
	for _, sku in ipairs(skus) do
		for i, fn in ipairs(shapes) do
			local ok, res = fn(sku)
			log(("buy %s %s - %s %s"):format(cat, sku:sub(1, 32), tostring(ok), tostring(res)))
			openIfBox()

			local got = false
			for w = 1, 8 do
				task.wait(0.12)
				invalidateInventory()
				if countCatCompatible(getInventory(true), cat, eng) > before then got = true; break end
			end

			if got then
				invalidateInventory()
				invalidateLoose()
				missCache.at = 0
				log(("buy %s %s - ok (shape %d)"):format(cat, sku:sub(1, 32), i))
				return true
			end
		end
	end
	return false
end

local function orderOnce(job)
	if pipe.ordered then return false end
	pipe.ordered = true
	local ok, res = call("OrderJobParts", field(job, "Id", nil))
	log(("order parts - %s %s"):format(tostring(ok), tostring(res)))
	return true
end

local function ensurePart(cat, job)
	local eng = jobEngineId(job)
	if findDetached(cat, eng) then return true end
	openIfBox()
	if recoverPart(cat, job) then return true end

	if DIRECT_BUY and buyDirect(cat, job) then
		openIfBox()
		task.wait(0.3)
		if recoverPart(cat, job) then return true end
	end

	orderOnce(job)
	for i = 1, 8 do
		openIfBox()
		if findDetached(cat, eng) then return true end
		task.wait(0.2)
	end
	return false
end

local function supplyAsync(job, needs, force)
	if supplyRunning or #needs == 0 then return end
	local keyJob = tostring(field(job, "Id", ""))
	local now = os.clock()
	local pending = {}
	for _, cat in ipairs(needs) do
		local key = keyJob .. "|" .. cat
		if findDetached(cat, jobEngineId(job)) then continue end
		local last = supplyAttempted[key]
		if force or not last or now - last > SUPPLY_RETRY then
			supplyAttempted[key] = now
			pending[#pending + 1] = cat
		end
	end
	if #pending == 0 then return end
	supplyRunning = true
	log("supply needed: " .. table.concat(pending, ", "))
	task.spawn(function()
		for _, cat in ipairs(pending) do
			pcall(function()
				if not findDetached(cat, jobEngineId(job)) then ensurePart(cat, job) end
			end)
		end
		supplyRunning = false
	end)
end

local function taskCats(job)
	local set = {}
	for _, t in ipairs(getTasks(job)) do
		local c = catKey(normCat(field(t, "Target", nil)))
		if c then set[c] = true end
	end
	return set
end

local function targetCats(job)
	local set = taskCats(job)
	for cat in pairs(missingCatSet(job)) do set[cat] = true end
	return set
end

-- ================= pipeline =================
local function resetPipe(id)
	pipe = {
		id = id, phase = "teardown", didWork = false,
		stuck = 0, retries = 0, stalled = 0, ordered = false, warned = false
	}
	lastPhaseSig = ""
	supplyAttempted = {}
	if id ~= nil then completeAt[id] = nil end
end

local function acceptOffer(off)
	local id = field(off, "Id", nil)
	if id == nil or attemptedOffers[id] then return end
	attemptedOffers[id] = true
	log(("accept %s $%s - engine %s"):format(
		vehicleName(off), tostring(field(off, "Payment", "?")), tostring(jobEngineId(off) or "?")))
	state.action = "accepting"
	local ok, err = call("AcceptCustomerJob", id)
	log(("  - %s %s"):format(tostring(ok), tostring(err)))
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
	log(("  - %s %s"):format(tostring(ok), tostring(err)))
	return ok == true
end

local function teardownPass(car)
	local parts = engineParts(car)
	if #parts == 0 then return true, 0 end
	table.sort(parts, function(a, b) return removeRank(a.cat) < removeRank(b.cat) end)
	local prog = 0
	for _, p in ipairs(parts) do
		if p.inst.Parent and p.inst:IsDescendantOf(car) and detach(car, p.inst, p.cat) then
			prog = prog + 1
		end
	end
	return false, prog
end

local function assemblePass(car, job, allowRecover)
	if allowRecover == nil then allowRecover = true end
	local eng = jobEngineId(job)
	local loose = collectLoose()
	local have = {}
	for _, e in ipairs(loose) do
		if entryEngineScore(e, eng) > 0 then have[e.cat] = true end
	end

	for cat in pairs(targetCats(job)) do
		if not have[cat] and not findInstalled(car, cat) then
			if allowRecover then
				local got = recoverPart(cat, job)
				if not got and DIRECT_BUY then
					got = buyDirect(cat, job)
					if got then got = recoverPart(cat, job) end
				end
				if got then
					loose = collectLoose()
					have[cat] = true
				end
			end
		end
	end

	local byCat, order = {}, {}
	for _, e in ipairs(loose) do
		if not findInstalled(car, e.cat) then
			local compat = entryEngineScore(e, eng)
			local good = compat > 0 and not isScrapped(e.cat, e.dmg)
			local score = good and (compat * 1000 + e.dmg) or -1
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
		if byCat[cat].score >= 0 and install(car, e.inst, cat, eng) then prog = prog + 1 end
	end
	return false, prog
end

local function repairRound(car, job)
	local eng = jobEngineId(job)
	local live = {}
	for _, e in ipairs(collectLoose()) do
		if not findInstalled(car, e.cat) and entryEngineScore(e, eng) > 0 then
			e.dmg = tonumber(e.inst:GetAttribute("Damage")) or e.dmg
			e.rust = tonumber(e.inst:GetAttribute("Rust")) or e.rust
			live[#live + 1] = e
		end
	end

	local have = {}
	for _, e in ipairs(live) do have[e.cat] = true end
	local needs = {}
	for cat in pairs(targetCats(job)) do
		if not findInstalled(car, cat) and not have[cat] then needs[#needs + 1] = cat end
	end
	supplyAsync(job, needs)
	return repairLanes(live)
end

local function phaseLog(inc, miss)
	local names = {}
	for _, m in ipairs(miss) do names[#names + 1] = tostring(normCat(m) or m) end
	local sig = ("%s|%d|%d|%s"):format(pipe.phase, inc, #miss, table.concat(names, ","))
	if sig == lastPhaseSig then return end
	lastPhaseSig = sig
	log(("phase %s - tasks %d - missing %d%s"):format(
		pipe.phase, inc, #miss, #names > 0 and (" - " .. table.concat(names, ",")) or ""))
end

local function autoStep()
	local cj = getCJ()
	if not cj then state.action = "no CustomerJobs"; return end

	local job = getActiveJob(cj)
	state.job = job

	if not job then
		resetPipe(nil)
		local offers = getOffers(cj)
		if #offers == 0 then state.action = "waiting for offer"; return end
		table.sort(offers, function(a, b)
			return (tonumber(field(a, "Payment", 0)) or 0) > (tonumber(field(b, "Payment", 0)) or 0)
		end)
		acceptOffer(offers[1])
		return
	end

	local jobId = tostring(field(job, "Id", nil))
	if pipe.id ~= jobId then
		resetPipe(jobId)
		log("job engine: " .. tostring(jobEngineId(job) or "?"))
		orderOnce(job)
		previewNeed(job)
	end

	local car = findJobCar(field(job, "Id", nil), job)
	if not car then state.action = "waiting for car"; return end

	local tasks = getTasks(job)
	local inc = 0
	for _, t in ipairs(tasks) do
		if field(t, "IsComplete", false) ~= true then inc = inc + 1 end
	end
	local miss = missingParts(job)

	if #miss == 0 and pipe.didWork then
		local now = os.clock()
		local last = completeAt[jobId] or 0
		if now - last >= COMPLETE_RETRY then
			completeAt[jobId] = now
			completeJob(job)
			if inc > 0 then
				local n = removeIncompatible(car, job)
				if n > 0 then
					pipe.phase = "repair"
					pipe.stalled = 0
					log("wrong engine parts removed - repair/assemble again")
				end
			end
		else
			state.action = "waiting completion"
		end
		return
	end

	phaseLog(inc, miss)

	if pipe.phase == "teardown" then
		local empty, prog = teardownPass(car)
		if empty then
			pipe.phase, pipe.stuck, pipe.stalled = "repair", 0, 0
			pipe.didWork = true
			log("bay empty - repair")
		elseif prog > 0 then
			pipe.stuck = 0
			pipe.didWork = true
		else
			pipe.phase = "repair"
			log("teardown stalled - repair")
		end
		return
	end

	if pipe.phase == "repair" then
		openIfBox()
		if repairRound(car, job) > 0 then return end
		if #collectLoose() == 0 then
			pipe.phase = "verify"
			log("nothing loose - verify")
		else
			pipe.phase = "assemble"
			log("repair done - assemble")
		end
		pipe.stalled = 0
		return
	end

	if pipe.phase == "assemble" then
		local none, prog = assemblePass(car, job, true)
		if none then
			pipe.phase = "verify"
			pipe.stalled = 0
			pipe.didWork = true
			log("all installed - verify")
		elseif prog > 0 then
			pipe.stuck = 0
			pipe.didWork = true
		else
			pipe.phase = "verify"
			log("assemble stalled - verify")
		end
		return
	end

	if pipe.phase == "verify" then
		if #miss == 0 and pipe.didWork then
			completeJob(job)
			return
		end

		openIfBox()
		local cats = {}
		for cat in pairs(missingCatSet(job)) do cats[#cats + 1] = cat end
		if #cats > 0 then
			supplyAsync(job, cats, pipe.stalled % 5 == 1)
			local none, prog = assemblePass(car, job, pipe.stalled == 0 or pipe.stalled % 5 == 1)
			if prog > 0 then
				pipe.phase = "assemble"
				pipe.stalled = 0
				pipe.didWork = true
				log("verify - installed " .. prog .. " recovered part(s)")
				return
			end
			if none then missCache.at = 0 end
		end

		pipe.stalled = pipe.stalled + 1
		state.action = ("recover missing %d"):format(#miss)
		if pipe.stalled == 8 then
			log(("recover stalled - tasks %d missing %s"):format(inc, table.concat(cats, ",")))
			pipe.warned = true
		end
		return
	end

	if pipe.phase == "done" then state.action = "job done" end
end

-- ================= UI =================
local C = {
	bg = Color3.fromRGB(18, 18, 22), header = Color3.fromRGB(30, 30, 36),
	panel = Color3.fromRGB(26, 26, 32), surface = Color3.fromRGB(44, 44, 54),
	hover = Color3.fromRGB(60, 60, 72),
	text = Color3.fromRGB(238, 238, 244), muted = Color3.fromRGB(148, 148, 162),
	accent = Color3.fromRGB(96, 126, 255), ok = Color3.fromRGB(92, 214, 132),
	bad = Color3.fromRGB(226, 74, 74), line = Color3.fromRGB(64, 64, 78),
}
local W, H, SIDEBAR = 720, 540, 104

gui = Instance.new("ScreenGui")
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
title.Text = "JOB LOOP v19"
title.Position = UDim2.fromOffset(14, 0)
title.Size = UDim2.fromOffset(110, 32)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = C.text
title.Parent = head

local statusLabel = Instance.new("TextLabel")
statusLabel.Text = "starting"
statusLabel.Position = UDim2.fromOffset(126, 0)
statusLabel.Size = UDim2.new(1, -310, 1, 0)
statusLabel.BackgroundTransparency = 1
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 10
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
statusLabel.TextColor3 = C.muted
statusLabel.Parent = head

local function setStatus(t, color)
	statusLabel.Text = tostring(t):sub(1, 140)
	statusLabel.TextColor3 = color or C.muted
end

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
	b.TextWrapped = true
	b.Parent = parent
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	b.MouseEnter:Connect(function() b.BackgroundColor3 = C.hover end)
	b.MouseLeave:Connect(function() b.BackgroundColor3 = color or C.surface end)
	return b
end

local autoBtn = button("AUTO ON", head, W - 106, 5, 62, 22, Color3.fromRGB(50, 110, 70))
local stopBtn = button("X", head, W - 40, 5, 26, 22, Color3.fromRGB(120, 40, 40))

local sidebar = Instance.new("Frame")
sidebar.Position = UDim2.fromOffset(10, 40)
sidebar.Size = UDim2.fromOffset(SIDEBAR, H - 50)
sidebar.BackgroundColor3 = C.panel
sidebar.BorderSizePixel = 0
sidebar.Parent = win
Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 8)

local content = Instance.new("Frame")
content.Position = UDim2.fromOffset(10 + SIDEBAR + 8, 40)
content.Size = UDim2.fromOffset(W - SIDEBAR - 28, H - 50)
content.BackgroundColor3 = C.panel
content.BorderSizePixel = 0
content.Parent = win
Instance.new("UICorner", content).CornerRadius = UDim.new(0, 8)

local tabNames = { "JOB", "BAY", "TRAVEL", "LOG" }
local tabs, tabButtons = {}, {}
for i, name in ipairs(tabNames) do
	local t = Instance.new("Frame")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Visible = (i == 1)
	t.Parent = content
	tabs[name] = t
	local b = button(name, sidebar, 8, 8 + (i - 1) * 32, SIDEBAR - 16, 26, i == 1 and C.accent or C.surface)
	tabButtons[name] = b
	b.MouseButton1Click:Connect(function()
		for k, tab in pairs(tabs) do
			tab.Visible = (k == name)
			tabButtons[k].BackgroundColor3 = (k == name) and C.accent or C.surface
		end
	end)
end

local function label(parent, text, x, y, w, h, color, size)
	local l = Instance.new("TextLabel")
	l.Text = text
	l.Position = UDim2.fromOffset(x, y)
	l.Size = UDim2.fromOffset(w, h or 18)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.Code
	l.TextSize = size or 10
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Top
	l.TextWrapped = true
	l.TextColor3 = color or C.text
	l.Parent = parent
	return l
end

local CW = W - SIDEBAR - 50

local jobTab = tabs["JOB"]
local offersFrame = Instance.new("ScrollingFrame")
offersFrame.Position = UDim2.fromOffset(10, 10)
offersFrame.Size = UDim2.new(1, -20, 0, 150)
offersFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
offersFrame.BorderSizePixel = 0
offersFrame.ScrollBarThickness = 4
offersFrame.CanvasSize = UDim2.new()
offersFrame.Parent = jobTab
Instance.new("UICorner", offersFrame).CornerRadius = UDim.new(0, 8)
local offersLayout = Instance.new("UIListLayout", offersFrame)
offersLayout.Padding = UDim.new(0, 3)
offersLayout.SortOrder = Enum.SortOrder.LayoutOrder
offersLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	offersFrame.CanvasSize = UDim2.new(0, 0, 0, offersLayout.AbsoluteContentSize.Y + 10)
end)

label(jobTab, "ACTIVE", 12, 166, 60, 14, C.muted, 9)
local activeLabel = label(jobTab, "...", 12, 182, CW, 110, C.text)
label(jobTab, "TASKS", 12, 296, 60, 14, C.muted, 9)
local taskLabel = label(jobTab, "", 12, 312, CW, 120, C.muted)

local bayTab = tabs["BAY"]
label(bayTab, "ENGINE BAY", 12, 10, 120, 14, C.muted, 9)
local bayList = label(bayTab, "...", 12, 28, CW, 238, C.text)
local bayTools = label(bayTab, "", 12, 266, CW, 32, C.muted)

button("Unskip", bayTab, 12, 300, 150, 22, C.surface).MouseButton1Click:Connect(function()
	skipFactor = setmetatable({}, { __mode = "k" })
	repairAttempts = setmetatable({}, { __mode = "k" })
	log("repair skips cleared")
end)

button("Preview", bayTab, 170, 300, 90, 22, C.surface).MouseButton1Click:Connect(function()
	local job = getActiveJob(getCJ() or {})
	if job then previewNeed(job) else log("no active job") end
end)

button("Store", bayTab, 268, 300, 80, 22, Color3.fromRGB(90, 70, 110)).MouseButton1Click:Connect(function()
	local first = collectLoose()[1]
	if first then task.spawn(storePart, first.inst) else log("no loose part") end
end)

local function manualTeardown(job)
	local car = findJobCar(field(job, "Id", nil), job)
	if not car then log("no car"); return end
	state.action = "manual teardown"
	local empty, prog = teardownPass(car)
	log(empty and "manual teardown done - empty" or ("manual teardown done - " .. prog))
end

local function manualAssemble(job)
	local car = findJobCar(field(job, "Id", nil), job)
	if not car then log("no car"); return end
	state.action = "manual assemble"
	local none, prog = assemblePass(car, job, true)
	log(none and "manual assemble done - full" or ("manual assemble done - " .. prog))
end

local function manualRepair(job)
	local car = findJobCar(field(job, "Id", nil), job)
	if not car then log("no car"); return end
	state.action = "manual repair"
	for _ = 1, 8 do
		if repairRound(car, job) == 0 then break end
	end
	log("manual repair done")
end

button("Scan", bayTab, 12, 330, 80, 26, C.accent).MouseButton1Click:Connect(function()
	state.action = "scan"
end)
button("Disassemble", bayTab, 98, 330, 110, 26, Color3.fromRGB(90, 80, 50)).MouseButton1Click:Connect(function()
	local job = getActiveJob(getCJ() or {})
	if job then task.spawn(manualTeardown, job) end
end)
button("Repair", bayTab, 214, 330, 90, 26, Color3.fromRGB(50, 90, 130)).MouseButton1Click:Connect(function()
	local job = getActiveJob(getCJ() or {})
	if job then task.spawn(manualRepair, job) end
end)
button("Assemble", bayTab, 310, 330, 100, 26, Color3.fromRGB(50, 110, 70)).MouseButton1Click:Connect(function()
	local job = getActiveJob(getCJ() or {})
	if job then task.spawn(manualAssemble, job) end
end)

local travelTab = tabs["TRAVEL"]
local travelLog = label(travelTab, "TravelToLocation(name)", 12, 186, CW, 40, C.muted)
local placeList = { "YourGarage", "PartsStore", "PerformanceShop", "PaintShop",
	"WheelStore", "Auctions", "Dealership", "Junkyard", "DragStrip", "HighBuyer" }
for i, name in ipairs(placeList) do
	local col = (i - 1) % 3
	local row = math.floor((i - 1) / 3)
	local b = button(name, travelTab, 12 + col * 176, 12 + row * 34, 164, 28, C.surface)
	b.MouseButton1Click:Connect(function()
		local ok, res = call("TravelToLocation", name)
		travelLog.Text = ("%s - %s %s"):format(name, tostring(ok), tostring(res))
	end)
end
local travelBox = Instance.new("TextBox")
travelBox.Position = UDim2.fromOffset(12, 150)
travelBox.Size = UDim2.fromOffset(300, 28)
travelBox.BackgroundColor3 = C.surface
travelBox.BorderSizePixel = 0
travelBox.Font = Enum.Font.Code
travelBox.TextSize = 11
travelBox.TextColor3 = C.text
travelBox.PlaceholderText = "custom location name"
travelBox.Text = ""
travelBox.Parent = travelTab
Instance.new("UICorner", travelBox).CornerRadius = UDim.new(0, 6)
button("Go", travelTab, 320, 150, 60, 28, C.accent).MouseButton1Click:Connect(function()
	local name = travelBox.Text
	if name == "" then return end
	local ok, res = call("TravelToLocation", name)
	travelLog.Text = ("%s - %s %s"):format(name, tostring(ok), tostring(res))
end)

local logTab = tabs["LOG"]
local logFrame = Instance.new("ScrollingFrame")
logFrame.Position = UDim2.fromOffset(10, 10)
logFrame.Size = UDim2.new(1, -20, 1, -92)
logFrame.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
logFrame.BorderSizePixel = 0
logFrame.ScrollBarThickness = 4
logFrame.CanvasSize = UDim2.new()
logFrame.Parent = logTab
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

local lastLogText = nil
local function refreshLog()
	local text = #logLines == 0 and "(empty)" or table.concat(logLines, "\n")
	if text == lastLogText then return end
	lastLogText = text
	logLabel.Text = text
	logFrame.CanvasSize = UDim2.new(0, 0, 0, math.max(logLabel.TextBounds.Y + 20, 20))
end

local function clip(text)
	if type(setclipboard) == "function" and pcall(setclipboard, text) then return true end
	if type(toclipboard) == "function" and pcall(toclipboard, text) then return true end
	return false
end

local copyAll = button("Copy log", logTab, 10, H - 74, 100, 26, C.accent)
copyAll.MouseButton1Click:Connect(function()
	local done = clip(table.concat(logLines, "\n"))
	copyAll.Text = done and "Copied" or "Blocked"
	task.delay(1.4, function() if copyAll.Parent then copyAll.Text = "Copy log" end end)
end)
for i = 1, 4 do
	local b = button("P" .. i, logTab, 116 + (i - 1) * 60, H - 74, 54, 26, C.surface)
	b.MouseButton1Click:Connect(function()
		local text = table.concat(logLines, "\n")
		local n = math.clamp(math.ceil(#text / 3000), 1, 4)
		local per = math.ceil(#text / n)
		local chunk = text:sub((i - 1) * per + 1, i * per)
		if chunk ~= "" and clip(("===== PART %d/%d =====\n"):format(i, n) .. chunk) then
			b.Text = "P" .. i .. " OK"
		else
			b.Text = "P" .. i .. " FAIL"
		end
		task.delay(1.2, function() if b.Parent then b.Text = "P" .. i end end)
	end)
end

-- ================= render =================
local lastOffersSig = ""
local function offersSig(offers)
	local t = {}
	for _, o in ipairs(offers) do
		t[#t + 1] = tostring(field(o, "Id", "")) .. ":" .. tostring(field(o, "Payment", 0))
	end
	return table.concat(t, ",")
end

local function render()
	local cj = getCJ()
	if not cj then setStatus("no CustomerJobs", C.bad); return end

	local job = getActiveJob(cj)
	local offers = getOffers(cj)

	local sig = offersSig(offers)
	if sig ~= lastOffersSig then
		lastOffersSig = sig
		for _, ch in ipairs(offersFrame:GetChildren()) do
			if ch:IsA("Frame") then ch:Destroy() end
		end
		table.sort(offers, function(a, b)
			return (tonumber(field(a, "Payment", 0)) or 0) > (tonumber(field(b, "Payment", 0)) or 0)
		end)
		for i, off in ipairs(offers) do
			local row = Instance.new("Frame")
			row.LayoutOrder = i
			row.Size = UDim2.new(1, -8, 0, 26)
			row.BackgroundColor3 = C.surface
			row.BorderSizePixel = 0
			row.Parent = offersFrame
			Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)
			label(row, ("%s   $%s"):format(vehicleName(off), tostring(field(off, "Payment", "?"))), 8, 4, 220, 18, C.text, 11)
			local b = button("Accept", row, 240, 2, 66, 22, C.accent)
			b.MouseButton1Click:Connect(function()
				if state.busy then return end
				state.busy = true
				task.spawn(function() acceptOffer(off); state.busy = false end)
			end)
		end
	end

	local lines = {}
	if job then
		lines[#lines + 1] = ("%s  -  %s"):format(vehicleName(job), tostring(field(job, "CustomerName", "")))
		lines[#lines + 1] = ("payment  $%s"):format(tostring(field(job, "Payment", "?")))
		lines[#lines + 1] = ("engine   %s"):format(tostring(jobEngineId(job) or "?"))
		local miss = missingParts(job)
		lines[#lines + 1] = ("missing  %s"):format(#miss > 0 and table.concat(miss, ", ") or "none")
		lines[#lines + 1] = ("phase    %s%s"):format(pipe.phase, pipe.didWork and " - worked" or "")
	else
		lines[#lines + 1] = "no active job"
		lines[#lines + 1] = ("next offer  %s"):format(shortest((field(cj, "NextOfferAt", 0) or 0) - os.time()))
		lines[#lines + 1] = ("completed   %s"):format(tostring(field(cj, "CompletedCount", 0)))
		lines[#lines + 1] = ("offers      %d"):format(#offers)
	end
	activeLabel.Text = table.concat(lines, "\n")

	local tl = {}
	if job then
		for _, t in ipairs(getTasks(job)) do
			tl[#tl + 1] = ("%s %-24s %s"):format(
				field(t, "IsComplete", false) and "[x]" or "[ ]",
				tostring(field(t, "Type", "?")),
				tostring(normCat(field(t, "Target", nil)) or ""))
		end
	end
	taskLabel.Text = #tl > 0 and table.concat(tl, "\n") or ""

	local car = job and findJobCar(field(job, "Id", nil), job) or nil
	local eng = job and jobEngineId(job) or nil
	local bl = {}
	if car then
		for _, p in ipairs(engineParts(car)) do
			local fscore, feng = entryEngineScore(p, eng)
			local need = "ok"
			if fscore == 0 then need = "WRONG ENGINE " .. tostring(feng or "?")
			elseif isScrapped(p.cat, p.dmg) then need = "REPLACE"
			elseif p.cat == "Battery" then
				need = p.dmg < 100 and ("charge " .. tostring(100 - p.dmg) .. "%") or "ok"
			else
				local bits = {}
				if p.rust > 0 then bits[#bits + 1] = "clean" end
				if (100 - p.dmg - p.rust) > 0 then bits[#bits + 1] = "polish" end
				if #bits > 0 then need = table.concat(bits, "+") end
			end
			bl[#bl + 1] = ("%-16s dmg %3d rust %3d  %s"):format(p.cat, p.dmg, p.rust, need)
		end
	else
		bl[#bl + 1] = "no job car"
	end
	bayList.Text = #bl > 0 and table.concat(bl, "\n") or "bay empty"

	local machines = machinesByFactor()
	local mt = {}
	for _, f in ipairs(FACTORS) do
		local m = machines[f]
		mt[#mt + 1] = ("%s>%s"):format(f, m and m.Name or "missing")
	end
	bayTools.Text = table.concat(mt, "   ")
		.. ("\nslots %d/%d/%d - exact-flow v19"):format(LANES.Rust, LANES.Wear, LANES.Charge)

	refreshLog()
	setStatus((state.auto and "AUTO - " or "MANUAL - ") .. state.action, state.auto and C.ok or C.muted)
end

-- ================= wiring =================
autoBtn.MouseButton1Click:Connect(function()
	state.auto = not state.auto
	autoBtn.Text = state.auto and "AUTO ON" or "AUTO OFF"
	autoBtn.BackgroundColor3 = state.auto and Color3.fromRGB(50, 110, 70) or C.surface
end)

stopBtn.MouseButton1Click:Connect(function()
	pcall(function() gui.Parent = nil end)
	gui:Destroy()
end)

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

-- ================= boot =================
do
	releaseMounts()
	local cj = getCJ()
	if cj then
		log("data ok - completed " .. tostring(field(cj, "CompletedCount", "?")))
		local job = getActiveJob(cj)
		log(job and ("job " .. vehicleName(job) .. " - engine " .. tostring(jobEngineId(job) or "?")
			.. " - tasks " .. #getTasks(job)) or "no active job yet")
		if job then previewNeed(job) end
	else
		log("CustomerJobs not reachable")
	end
	local inv = getInventory(false)
	log("inventory item id: " .. tostring(inv[1] and itemUUID(inv[1])))
	log("CarPartCmds: " .. tostring(CarPartCmds ~= nil))
	local first = collectLoose()[1]
	if first then
		local score, eng = entryEngineScore(first, jobEngineId(getActiveJob(cj or {})))
		log("loose " .. first.cat .. " id=" .. tostring(partId(first.inst))
			.. " eng=" .. tostring(eng or "?") .. " score=" .. score)
	end
	local machines = machinesByFactor()
	log("slots rust " .. LANES.Rust .. " - wear " .. LANES.Wear .. " - charge " .. LANES.Charge)
	log("exact remote flow: detach(part), RepairPart(part, Wear/Rust/Charge, nil), install(car, part, nil)")
	log("completion gated by CarAssembly.GetMissing(carId, {})")
	for _, f in ipairs(FACTORS) do
		local m = machines[f]
		log(f .. " machine: " .. (m and m.Name or "missing"))
	end
end

task.spawn(function()
	while not gui.Parent do task.wait() end
	while gui.Parent do
		if state.auto and not state.busy then
			state.busy = true
			local ok, err = pcall(autoStep)
			if not ok then log("auto error: " .. tostring(err)) end
			state.busy = false
		end
		pcall(render)
		task.wait()
	end
end)

gui.Parent = playerGui