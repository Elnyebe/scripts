-- core.lua · shared data/helpers/remotes
local B = _G.__JOBBOT
if not B then error("core.lua must be loaded by main.lua") end

local Core = {}
Core.version = "r8 core"
B.core = Core

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local CS = game:GetService("CollectionService")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local PS = player:WaitForChild("PlayerScripts")
local Modules = PS:FindFirstChild("Modules")
local Shared = RS:FindFirstChild("Shared")

B.player = player
B.playerGui = playerGui
B.PS = PS
B.Modules = Modules
B.Shared = Shared
B.RS = RS
B.WS = WS
B.CS = CS
B.UIS = UIS

B.state = B.state or { auto = false, busy = false, action = "off" }
B.logs = B.logs or {}
B.taskLines = B.taskLines or {}
B.srvLines = B.srvLines or {}
B.tracked = B.tracked or {}
B.cache = { at = 0, d = nil }

B.C = {
	bg = Color3.fromRGB(16, 16, 20),
	head = Color3.fromRGB(28, 28, 34),
	panel = Color3.fromRGB(24, 24, 30),
	surf = Color3.fromRGB(42, 42, 52),
	hover = Color3.fromRGB(58, 58, 70),
	text = Color3.fromRGB(236, 236, 242),
	muted = Color3.fromRGB(140, 140, 155),
	accent = Color3.fromRGB(90, 120, 255),
	ok = Color3.fromRGB(80, 200, 120),
	line = Color3.fromRGB(60, 60, 74),
}

local unpackFn = unpack or table.unpack
local NIL_SENTINEL = setmetatable({}, {
	__tostring = function() return "nil" end
})

local function safeRequire(inst)
	if not inst then return nil end
	local ok, m = pcall(require, inst)
	if ok and type(m) == "table" then return m end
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

B.safeRequire = safeRequire
B.findRemote = findRemote
B.findModule = findModule

B.ClientData = safeRequire(Modules and Modules:FindFirstChild("ClientData"))
B.CarAssembly = safeRequire(Shared and Shared:FindFirstChild("CarAssembly"))
B.PartCondition = safeRequire(Shared and Shared:FindFirstChild("PartCondition"))

B.R = {
	Accept = findRemote("AcceptCustomerJob"),
	Complete = findRemote("CompleteCustomerJob"),
	DetachEngine = findRemote("DetachEnginePart"),
	DetachChassis = findRemote("DetachChassisPart"),
	Repair = findRemote("RepairPart"),
	InstallEngine = findRemote("InstallEngineComponent"),
	InstallChassis = findRemote("InstallChassisPart"),
	Withdraw = findRemote("WithdrawPart"),
	PreviewJobParts = findRemote("PreviewJobParts"),
	OrderJobParts = findRemote("OrderJobParts"),
	BuyStorePart = findRemote("BuyStorePart"),
	PickupLoosePart = findRemote("PickupLoosePart"),
	AuctionOpen = findRemote("AuctionOpen"),
	LiveAuctionBid = findRemote("LiveAuctionBid"),
	TuneStationFlash = findRemote("TuneStationFlash"),
	FlashTune = findRemote("FlashTune"),
	GetLocalCarConfig = findRemote("GetLocalCarConfig"),
	Travel = findRemote("TravelToLocation"),
}

local function log(msg)
	B.logs[#B.logs + 1] = os.date("%H:%M:%S") .. " " .. tostring(msg)
	if #B.logs > 300 then table.remove(B.logs, 1) end
end

local function srvLog(msg)
	B.srvLines[#B.srvLines + 1] = os.date("%H:%M:%S") .. " " .. tostring(msg)
	if #B.srvLines > 400 then table.remove(B.srvLines, 1) end
end

local function field(t, k, d)
	if type(t) ~= "table" then return d end
	local ok, v = pcall(function() return t[k] end)
	if ok and v ~= nil then return v end
	return d
end

local function catOf(v)
	if type(v) == "string" then return v end

	if type(v) == "table" then
		return field(v, "Name", nil)
			or field(v, "Id", nil)
			or field(v, "Category", nil)
	end

	if v then
		local ok, n = pcall(function() return v.Name end)
		if ok then return tostring(n) end
	end

	return nil
end

local function attr(inst, name)
	if not inst then return nil end
	local ok, v = pcall(function() return inst:GetAttribute(name) end)
	if ok then return v end
	return nil
end

local function isModel(inst)
	if not inst then return false end
	local ok, r = pcall(function() return inst:IsA("Model") end)
	return ok and r
end

local function isBase(inst)
	if not inst then return false end
	local ok, r = pcall(function() return inst:IsA("BasePart") end)
	return ok and r
end

local function alive(inst)
	if not inst then return false end
	local ok, p = pcall(function() return inst.Parent end)
	return ok and p ~= nil
end

local function data(force)
	local now = os.clock()
	if not force and B.cache.d and now - B.cache.at < 0.4 then
		return B.cache.d
	end

	local d = nil
	if B.ClientData and type(B.ClientData.Get) == "function" then
		local ok, r = pcall(function() return B.ClientData.Get(true) end)
		if ok and type(r) == "table" then d = r end
	end

	B.cache.d, B.cache.at = d, now
	return d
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

local function activeJob()
	local d = data()
	if not d then return nil end

	local cj = field(d, "CustomerJobs", nil)
	for _, j in ipairs(array(field(cj, "ActiveJobs", nil), 8)) do
		if type(j) == "table" and field(j, "Id", nil) then return j end
	end

	return nil
end

local function findActive(id)
	local d = data(true)
	if not d then return nil end

	local cj = field(d, "CustomerJobs", nil)
	for _, j in ipairs(array(field(cj, "ActiveJobs", nil), 8)) do
		if tostring(field(j, "Id", "")) == tostring(id) then return j end
	end

	return nil
end

local function firstOffer()
	local d = data()
	if not d then return nil end

	local cj = field(d, "CustomerJobs", nil)
	for _, o in ipairs(array(field(cj, "Offers", nil), 16)) do
		if type(o) == "table" and field(o, "Id", nil) then return o end
	end

	return nil
end

local function vehicleId(job)
	return catOf(field(job, "Vehicle", nil))
end

local KNOWN = {
	Battery = true,
	Block = true,
	EngineBlock = true,
	Radiator = true,
	Transmission = true,
	ValveCover = true,
	IntakeManifold = true,
	ExhaustManifold = true,
	Intercooler = true,
	Wiring = true,
	ECU = true,
}

local function canon(c)
	if type(c) ~= "string" then return nil end

	local t = c:gsub("[%s_]+", "")
	t = t:gsub("^%l", string.upper)

	if t == "Engine" or t == "EngineBlock" or t == "Motor" then
		return "Block"
	end
	if t == "Intake" then return "IntakeManifold" end
	if t == "Exhaust" then return "ExhaustManifold" end
	if t == "Valve" then return "ValveCover" end
	if t == "Wire" or t == "Harness" then return "Wiring" end
	if t == "Gearbox" then return "Transmission" end

	return t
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

	for _, m in ipairs(CS:GetTagged("CustomerJobCar")) do
		local ok, a = pcall(function() return m:GetAttribute("CustomerJobId") end)
		if ok and a == jid then return m end
	end

	return nil
end

local function topPart(root, inst, cat)
	local top = inst
	local p = inst.Parent

	while p and p ~= root and p:IsDescendantOf(root) do
		local c = attr(p, "EngineCategory")
		if c and canon(c) == cat then top = p end
		p = p.Parent
	end

	return top
end

local function collect(root, out, seen)
	if not root then return end

	for _, d in ipairs(root:GetDescendants()) do
		local cat = canon(attr(d, "EngineCategory"))
		if cat and KNOWN[cat] and (isModel(d) or isBase(d)) then
			local top = topPart(root, d, cat)
			if not seen[top] then
				seen[top] = true
				out[#out + 1] = { inst = top, cat = cat }
			end
		end
	end
end

local function installedParts(car)
	local out, seen = {}, {}
	collect(car, out, seen)
	return out
end

local looseCache = { at = 0, list = {} }

local function looseList(force)
	local now = os.clock()
	if not force and now - looseCache.at < 0.5 then
		return looseCache.list
	end

	local out, seen = {}, {}
	local debris = WS:FindFirstChild("__DEBRIS")
	collect(debris, out, seen)

	for _, d in ipairs(CS:GetTagged("DetachedEnginePart")) do
		local cat = canon(attr(d, "EngineCategory"))
		if cat and KNOWN[cat] and not seen[d] then
			seen[d] = true
			out[#out + 1] = { inst = d, cat = cat }
		end
	end

	for cat, inst in pairs(B.tracked) do
		if alive(inst) then
			if not seen[inst] then
				seen[inst] = true
				out[#out + 1] = { inst = inst, cat = cat }
			end
		else
			B.tracked[cat] = nil
		end
	end

	looseCache.at, looseCache.list = now, out
	return out
end

local function inLoose(inst)
	local debris = WS:FindFirstChild("__DEBRIS")
	local loose = debris and debris:FindFirstChild("LooseParts")
	if not loose then return true end

	local ok, r = pcall(function() return inst:IsDescendantOf(loose) end)
	return ok and r
end

local function damage(inst)
	return tonumber(attr(inst, "Damage")) or 100
end

local function rust(inst)
	return tonumber(attr(inst, "Rust")) or 0
end

local function scrapped(cat, dmg)
	if cat == "Battery" then return false end

	if B.PartCondition and type(B.PartCondition.IsScrapped) == "function" then
		local ok, r = pcall(function()
			return B.PartCondition.IsScrapped(cat, dmg)
		end)

		if ok and type(r) == "boolean" then return r end
	end

	return dmg < 15
end

local function deficit(inst, sector)
	local d, r = damage(inst), rust(inst)

	if sector == "Rust" then return r end
	if sector == "Wear" then return math.max(0, 100 - d - r) end
	return math.max(0, 100 - d)
end

local function repairable(inst, cat)
	if B.PartCondition and type(B.PartCondition.RepairableDeficit) == "function" then
		local ok, a, b = pcall(function()
			return B.PartCondition.RepairableDeficit(cat, inst)
		end)

		if ok then
			if type(a) == "number" then return a end
			if type(b) == "number" then return b end
		end

		local ok2, c = pcall(function()
			return B.PartCondition.RepairableDeficit(inst)
		end)

		if ok2 and type(c) == "number" then return c end
	end

	return math.max(0, 100 - damage(inst)) + math.max(0, rust(inst))
end

local function cleanEnough(e)
	if e.cat == "Battery" then return damage(e.inst) >= 100 end
	if scrapped(e.cat, damage(e.inst)) then return true end
	return repairable(e.inst, e.cat) <= 0
end

local function resolveToken(p)
	local c = p:sub(1, 1)

	if c == "@" then
		local name = p:sub(2)
		local debris = WS:FindFirstChild("__DEBRIS")
		local loose = debris and debris:FindFirstChild("LooseParts")

		if loose then
			local hit = loose:FindFirstChild(name, true)
			if hit then return hit end
		end

		if debris then
			local hit = debris:FindFirstChild(name, true)
			if hit then return hit end
		end

		return WS:FindFirstChild(name, true)

	elseif c == "#" then
		local name = p:sub(2)
		local cars = WS:FindFirstChild("__PLAYERCARS")
		if cars then return cars:FindFirstChild(name, true) end
		return nil

	elseif c == "!" then
		local key = p:sub(2)
		local d = data(true)
		local cj = type(d) == "table" and field(d, "CustomerJobs", nil) or nil
		local jobs = array(field(cj, "ActiveJobs", nil), 8)

		if key == "job" then
			for _, j in ipairs(jobs) do
				return tostring(field(j, "Id", ""))
			end

		elseif key == "offer" then
			for _, o in ipairs(array(field(cj, "Offers", nil), 16)) do
				return tostring(field(o, "Id", ""))
			end

		elseif key == "vehicle" then
			for _, j in ipairs(jobs) do
				return vehicleId(j)
			end

		elseif key == "car" then
			for _, j in ipairs(jobs) do
				local car = findCar(j)
				if car then return car end
			end

		elseif key == "inv" or key == "item" then
			for _, item in ipairs(array(field(d, "Inventory", nil), 250)) do
				local md = field(item, "Metadata", nil)
				return tostring(field(item, "UUID", field(md, "UUID", "")))
			end
		end

		return nil
	end

	return nil
end

local function parseArgs(raw)
	local parts = {}
	for p in raw:gmatch("[^|]+") do
		p = p:gsub("^%s+", ""):gsub("%s+$", "")
		if p ~= "" then parts[#parts + 1] = p end
	end

	local target = table.remove(parts, 1)
	local args = { n = 0 }

	for _, p in ipairs(parts) do
		local c = p:sub(1, 1)

		if c == "@" or c == "#" or c == "!" then
			local v = resolveToken(p)
			if v == nil or v == "" then
				srvLog("[ARG] unresolved " .. p .. " - call cancelled")
				return nil, nil
			end

			srvLog("[ARG] " .. p .. " -> " .. tostring(v))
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

B.log = log
B.srvLog = srvLog
B.field = field
B.catOf = catOf
B.attr = attr
B.isModel = isModel
B.isBase = isBase
B.alive = alive
B.data = data
B.array = array
B.activeJob = activeJob
B.findActive = findActive
B.firstOffer = firstOffer
B.vehicleId = vehicleId
B.KNOWN = KNOWN
B.canon = canon
B.findCar = findCar
B.installedParts = installedParts
B.looseList = looseList
B.inLoose = inLoose
B.damage = damage
B.rust = rust
B.scrapped = scrapped
B.deficit = deficit
B.repairable = repairable
B.cleanEnough = cleanEnough
B.resolveToken = resolveToken
B.parseArgs = parseArgs
B.unpackArgs = unpackArgs
B.NIL_SENTINEL = NIL_SENTINEL

return Core