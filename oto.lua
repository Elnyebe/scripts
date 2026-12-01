-- AUTO JOB TEST · one button per step
print("[AutoJobTest] loading")
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local WS=workspace
local UIS=game:GetService("UserInputService")
local pl=Players.LocalPlayer
local playerGui=pl:WaitForChild("PlayerGui")

local old=playerGui:FindFirstChild("AutoJobGui")
if old then old:Destroy() end

local gui=Instance.new("ScreenGui")
gui.Name="AutoJobGui"
gui.ResetOnSpawn=false
gui.IgnoreGuiInset=true
gui.DisplayOrder=60

local boot=Instance.new("TextLabel",gui)
boot.Position=UDim2.fromOffset(8,8)
boot.Size=UDim2.fromOffset(320,34)
boot.BackgroundColor3=Color3.fromRGB(20,20,26)
boot.Font=Enum.Font.Code
boot.TextSize=9
boot.TextWrapped=true
boot.TextColor3=Color3.fromRGB(255,120,120)
boot.Text="BOOT..."

local ok,err=pcall(function()

local gen=0
local th=0.2
local lines={}
local paint=function() end
local info
local state={job=nil,jobId=nil,car=nil,deliveryId=nil}

local function log(s)
	lines[#lines+1]=os.date("%H:%M:%S").." "..tostring(s)
	if #lines>300 then table.remove(lines,1) end
	pcall(paint)
end

local function short(s)
	s=tostring(s or "-")
	if #s>16 then
		return string.sub(s,1,8)..".."..string.sub(s,-5)
	end
	return s
end

local refreshInfo=function()
	if not info then return end
	info.Text="job="..short(state.jobId).."   car="..tostring(state.car and state.car.Name or "-").."   box="..short(state.deliveryId)
end

local function val(v)
	if type(v)~="table" then return tostring(v) end
	local o,s=pcall(function()
		local t={}
		for k,x in pairs(v) do
			t[#t+1]=tostring(k).."="..tostring(x)
			if #t>=10 then break end
		end
		table.sort(t)
		return "{"..table.concat(t,", ").."}"
	end)
	return o and s or "{table}"
end

local function rem(n)
	local r=RS:FindFirstChild("Remotes")
	local f=r and r:FindFirstChild("Functions")
	local e=r and r:FindFirstChild("Events")
	return (f and f:FindFirstChild(n)) or (e and e:FindFirstChild(n)) or RS:FindFirstChild(n,true)
end

local function ask(n,...)
	local a={...}
	local cnt=select("#",...)
	local r=rem(n)
	if not r then log("[ASK] "..n.." -> NO REMOTE") return nil end

	local function call()
		if cnt==0 then return r:InvokeServer() end
		if cnt==1 then return r:InvokeServer(a[1]) end
		if cnt==2 then return r:InvokeServer(a[1],a[2]) end
		if cnt==3 then return r:InvokeServer(a[1],a[2],a[3]) end
		return r:InvokeServer(a[1],a[2],a[3],a[4])
	end

	local o,w,x,y,z=pcall(call)
	if not o then log("[ASK] "..n.." -> ERR "..tostring(w)) return nil end
	log("[ASK] "..n.." -> "..val(w).." "..val(x).." "..val(y))
	return w,x,y,z
end

local function fire(n,...)
	local a={...}
	local cnt=select("#",...)
	local r=rem(n)
	if not r then log("[FIRE] "..n.." -> NO REMOTE") return false end

	local function call()
		if cnt==0 then r:FireServer() end
		if cnt==1 then r:FireServer(a[1]) end
		if cnt==2 then r:FireServer(a[1],a[2]) end
		if cnt==3 then r:FireServer(a[1],a[2],a[3]) end
		return r:FireServer(a[1],a[2],a[3],a[4])
	end

	local o,e=pcall(call)
	log("[FIRE] "..n.." -> "..(o and "sent" or ("ERR "..tostring(e))))
	return o
end

local function req(inst)
	if not inst then return nil end
	local o,m=pcall(require,inst)
	if o and type(m)=="table" then return m end
	return nil
end

local PS=pl:FindFirstChild("PlayerScripts")
local Mods=PS and PS:FindFirstChild("Modules")
local Shar=RS:FindFirstChild("Shared")
local CD=req(Mods and Mods:FindFirstChild("ClientData")) or req(Shar and Shar:FindFirstChild("ClientData"))

local function data()
	if not CD then return nil end
	local o,d

	if type(CD.Get)=="function" then
		o,d=pcall(function() return CD.Get(true) end)
		if not o or type(d)~="table" then
			o,d=pcall(function() return CD.Get() end)
		end
	end

	if (not o or type(d)~="table") and type(CD.Get)=="function" then
		o,d=pcall(function() return CD:Get(true) end)
	end

	if o and type(d)=="table" then return d end
	return nil
end

local function f(t,k,d)
	if type(t)~="table" then return d end
	local o,v=pcall(function() return t[k] end)
	if o and v~=nil then return v end
	return d
end

local function list(t,m)
	m=m or 32
	local out={}
	if type(t)~="table" then return out end
	local o,n=pcall(function() return #t end)
	if not o or type(n)~="number" then n=0 end
	for i=1,math.min(n,m) do
		local a,v=pcall(function() return t[i] end)
		if a and v then out[#out+1]=v end
	end
	return out
end

local function getJob()
	local d=data()
	if not d then return nil,nil end
	local cj=f(d,"CustomerJobs",nil)
	for _,j in ipairs(list(f(cj,"ActiveJobs",nil),8)) do
		local id=f(j,"Id",nil)
		if id then return j,tostring(id) end
	end
	return nil,nil
end

local function canon(c)
	if type(c)~="string" then return nil end
	local s=c:gsub("[%s_]+",""):gsub("^%l",string.upper)
	if s=="EngineBlock" then return "Block" end
	if s=="Intake" then return "IntakeManifold" end
	if s=="Exhaust" then return "ExhaustManifold" end
	if s=="Valve" then return "ValveCover" end
	if s=="Wire" or s=="Harness" then return "Wiring" end
	if s=="Gearbox" then return "Transmission" end
	return s
end

local function carOf(job)
	local cars=WS:FindFirstChild("__PLAYERCARS")
	if not cars then return nil end

	local v=f(job,"Vehicle",nil)
	local id
	if type(v)=="string" then
		id=v
	elseif type(v)=="table" then
		id=f(v,"Name",f(v,"Id",f(v,"VehicleId",nil)))
	end

	if id then
		local c=cars:FindFirstChild(id)
		if c then return c end
	end

	for _,c in ipairs(cars:GetChildren()) do
		if c:IsA("Model") then return c end
	end
	return nil
end

local function looseRoot()
	local d=WS:FindFirstChild("__DEBRIS")
	return d and d:FindFirstChild("LooseParts") or nil
end

local function collectLoose(jid,verbose)
	local root=looseRoot()
	local out={}
	if not root then
		if verbose then log("[SCAN] no LooseParts root") end
		return out
	end

	for _,o in ipairs(root:GetDescendants()) do
		local okC,cid=pcall(function() return o:GetAttribute("CustomerJobId") end)
		if okC and cid==jid then
			local okE,ec=pcall(function() return o:GetAttribute("EngineCategory") end)
			local okS,sl=pcall(function() return o:GetAttribute("ChassisPartSlot") end)
			local cat=canon((okE and ec) or (okS and sl))

			if cat then
				local okU,used=pcall(function() return o:GetAttribute("IsUsedPart") end)
				local okD,dmg=pcall(function() return o:GetAttribute("Damage") end)
				local okR,rust=pcall(function() return o:GetAttribute("Rust") end)

				dmg=tonumber(dmg)
				rust=tonumber(rust) or 0

				local clean=cat=="Battery" or (okU and used==false)
				local score=0
				if dmg and dmg>=100 then score=score+2 end
				if cat~="Battery" and okU and used==false then score=score+1 end

				local rec={
					obj=o,
					cat=cat,
					used=used,
					dmg=dmg,
					rust=rust,
					clean=clean,
					score=score,
				}

				out[#out+1]=rec

				if verbose then
					log(
						"[LOOSE] "..cat
						.." used="..tostring(used)
						.." dmg="..tostring(dmg)
						.." rust="..tostring(rust)
						.." clean="..tostring(clean)
						.." name="..o.Name
					)
				end
			end
		end
	end

	return out
end

local function pick(recs,cat)
	local best,bestScore=nil,-1
	for _,r in ipairs(recs) do
		if r.clean and r.cat==cat and r.score>bestScore then
			best,bestScore=r,r.score
		end
	end
	return best
end

local function collectInstalled(car)
	local out={}
	if not car then return out end

	for _,o in ipairs(car:GetDescendants()) do
		local okE,ec=pcall(function() return o:GetAttribute("EngineCategory") end)
		local okS,sl=pcall(function() return o:GetAttribute("ChassisPartSlot") end)
		local cat=canon((okE and ec) or (okS and sl))

		if cat and not out[cat] then
			local okD,dmg=pcall(function() return o:GetAttribute("Damage") end)
			local okR,rust=pcall(function() return o:GetAttribute("Rust") end)
			out[cat]={
				obj=o,
				dmg=tonumber(dmg) or 100,
				rust=tonumber(rust) or 0,
			}
		end
	end

	return out
end

local ORDER={
	{"Block","InstallEngineComponent","DetachEnginePart"},
	{"Transmission","InstallEngineComponent","DetachEnginePart"},
	{"IntakeManifold","InstallEngineComponent","DetachEnginePart"},
	{"Wiring","InstallEngineComponent","DetachEnginePart"},
	{"ExhaustManifold","InstallEngineComponent","DetachEnginePart"},
	{"Radiator","InstallEngineComponent","DetachEnginePart"},
	{"Intercooler","InstallEngineComponent","DetachEnginePart"},
	{"ValveCover","InstallEngineComponent","DetachEnginePart"},
	{"Battery","InstallChassisPart","DetachChassisPart"},
}

local function waitSome(jid,my)
	for i=1,60 do
		if my and my~=gen then return false end

		local recs=collectLoose(jid,false)
		local n=0
		for _,r in ipairs(recs) do
			if r.clean then n=n+1 end
		end

		if n>0 then
			log("[WAIT] clean customer parts="..n)
			return true
		end

		if i%10==0 then
			log("[WAIT] no clean loose parts yet")
		end

		task.wait(th)
	end

	log("[WAIT] no clean loose parts - continue with installed parts")
	return true
end

local function ensureJob()
	local j,jid=getJob()
	if not j then
		log("[ERR] no active job - click ACCEPT first")
		return nil,nil
	end
	state.job=j
	state.jobId=jid
	refreshInfo()
	return j,jid
end

local function ensureCar()
	local j,jid=ensureJob()
	if not j then return nil end

	local car=carOf(j)
	if not car then
		log("[ERR] car not found in __PLAYERCARS")
		return nil
	end

	state.car=car
	refreshInfo()
	return car
end

local function logAlgo()
	log("[ALGO] 1 ACCEPT: use active job, else accept first offer")
	log("[ALGO] 2 ORDER: OrderJobParts(jobId); delivery id only if r1=true")
	log("[ALGO] 3 BOX: OpenPartDelivery(id); if box is gone, use floor parts")
	log("[ALGO] 4 SCAN: loose parts with CustomerJobId == jobId")
	log("[ALGO] 5 FILTER: engine parts need IsUsedPart=false; battery any")
	log("[ALGO] 6 DETACH: only detach if a clean replacement exists")
	log("[ALGO] 7 INSTALL: Block,Transmission,Intake,Wiring,Exhaust,Radiator,Intercooler,ValveCover,Battery")
	log("[ALGO] 8 REPAIR: Damage<100 Wear; Rust>0 Rust; Battery Charge only")
	log("[ALGO] 9 COMPLETE: CompleteCustomerJob(jobId)")
end

local function acceptStep()
	log("[STEP] ACCEPT")

	local j,jid=getJob()
	if j then
		state.job=j
		state.jobId=jid
		refreshInfo()
		log("[ACCEPT] already active "..jid)
		return true
	end

	local d=data()
	if not d then
		log("[ACCEPT] ClientData unavailable")
		return false
	end

	local cj=f(d,"CustomerJobs",nil)
	local offers=list(f(cj,"Offers",nil),16)
	log("[ACCEPT] offers="..#offers)

	if #offers==0 then
		log("[ACCEPT] no offers")
		return false
	end

	for i,o in ipairs(offers) do
		log("[OFFER] "..i.." "..tostring(f(o,"Id",nil)))
	end

	local first=f(offers[1],"Id",nil)
	if not first then
		log("[ACCEPT] first offer has no Id")
		return false
	end

	log("[ACCEPT] choosing first offer "..tostring(first))
	ask("AcceptCustomerJob",first)

	for i=1,50 do
		local nj,nid=getJob()
		if nj and nid then
			state.job=nj
			state.jobId=nid
			refreshInfo()
			log("[ACCEPT] active job "..nid)
			return true
		end
		task.wait(th)
	end

	log("[ACCEPT] timeout waiting for active job")
	return false
end

local function orderStep()
	log("[STEP] ORDER")

	local j,jid=ensureJob()
	if not jid then return false end

	local a,b=ask("OrderJobParts",jid)

	if a==true then
		local did,count,secs

		if type(b)=="table" then
			did=f(b,"Id",nil)
			count=f(b,"Count",nil)
			secs=f(b,"Seconds",nil)
		else
			did=b
		end

		if did then
			state.deliveryId=tostring(did)
			refreshInfo()
			log("[ORDER] delivery="..state.deliveryId.." count="..tostring(count).." seconds="..tostring(secs))
		else
			log("[ORDER] order ok but no delivery id")
		end
	else
		log("[ORDER] nothing ordered: "..tostring(b))
		log("[ORDER] box may already be gone - use existing floor parts")
		ask("PreviewJobParts",jid)
	end

	return true
end

local function boxStep(my)
	log("[STEP] BOX")

	local j,jid=ensureJob()
	if not jid then return false end

	if state.deliveryId then
		local a,b=ask("OpenPartDelivery",state.deliveryId)
		if a==true then
			log("[BOX] opened "..state.deliveryId)
		else
			log("[BOX] failed: "..tostring(b))
		end
	else
		log("[BOX] no delivery id - box already gone or not ordered")
		ask("PreviewJobParts",jid)
	end

	return waitSome(jid,my)
end

local function scanStep()
	log("[STEP] SCAN")

	local j,jid=ensureJob()
	if not jid then return false end

	local recs=collectLoose(jid,true)
	local clean=0
	for _,r in ipairs(recs) do
		if r.clean then clean=clean+1 end
	end

	log("[SCAN] total="..#recs.." clean="..clean.." ignored="..(#recs-clean))

	local car=ensureCar()
	if car then
		local on=collectInstalled(car)
		for _,e in ipairs(ORDER) do
			local r=on[e[1]]
			if r then
				log("[CAR] "..e[1].." dmg="..tostring(r.dmg).." rust="..tostring(r.rust).." name="..r.obj.Name)
			else
				log("[CAR] "..e[1].." missing")
			end
		end
	end

	return true
end

local function detachStep(my)
	log("[STEP] DETACH")

	local j,jid=ensureJob()
	if not jid then return false end

	local car=ensureCar()
	if not car then return false end

	local recs=collectLoose(jid,false)
	local on=collectInstalled(car)

	for _,e in ipairs(ORDER) do
		if my~=gen then return false end

		local repl=pick(recs,e[1])
		local old=on[e[1]]

		if old then
			if repl then
				log("[DETACH] "..e[1].." name="..old.obj.Name)
				local a,b=ask(e[3],old.obj)
				if a==true then
					log("[DETACH] ok "..e[1])
				else
					log("[DETACH] fail "..e[1].." -> "..tostring(b))
				end
				task.wait(th)
			else
				log("[DETACH] keep "..e[1].." - no clean replacement")
			end
		end
	end

	return true
end

local function installStep(my)
	log("[STEP] INSTALL")

	local j,jid=ensureJob()
	if not jid then return false end

	local car=ensureCar()
	if not car then return false end

	local recs=collectLoose(jid,false)

	for _,e in ipairs(ORDER) do
		if my~=gen then return false end

		local r=pick(recs,e[1])

		if not r then
			log("[INSTALL] skip "..e[1].." - no clean loose part")
		else
			local on=collectInstalled(car)

			if on[e[1]] then
				log("[INSTALL] skip "..e[1].." - already installed")
			else
				log("[INSTALL] "..e[1].." <- "..r.obj.Name.." dmg="..tostring(r.dmg))

				local a,b=ask(e[2],car,r.obj,nil)
				if a==true then
					log("[INSTALL] ok "..e[1])
				else
					log("[INSTALL] fail "..e[1].." -> "..tostring(b))
				end

				task.wait(th)
			end
		end
	end

	return true
end

local function repairStep(my)
	log("[STEP] REPAIR")

	local car=ensureCar()
	if not car then return false end

	local on=collectInstalled(car)

	for _,e in ipairs(ORDER) do
		if my~=gen then return false end

		local r=on[e[1]]

		if not r then
			log("[REPAIR] skip "..e[1].." - not installed")
		else
			log("[REPAIR] "..e[1].." dmg="..tostring(r.dmg).." rust="..tostring(r.rust))

			if e[1]=="Battery" then
				if r.dmg<100 then
					log("[REPAIR] Battery Charge")
					fire("RepairPart",r.obj,"Charge",nil)
					task.wait(th)
				else
					log("[REPAIR] Battery already 100")
				end
			else
				local did=false

				if r.dmg<100 then
					log("[REPAIR] "..e[1].." Wear")
					fire("RepairPart",r.obj,"Wear",nil)
					task.wait(th)
					did=true
				end

				if r.rust>0 then
					log("[REPAIR] "..e[1].." Rust")
					fire("RepairPart",r.obj,"Rust",nil)
					task.wait(th)
					did=true
				end

				if not did then
					log("[REPAIR] "..e[1].." clean")
				end
			end
		end
	end

	return true
end

local function completeStep()
	log("[STEP] COMPLETE")

	local j,jid=ensureJob()
	if not jid then return false end

	local a,b=ask("CompleteCustomerJob",jid)

	if a==true then
		log("[COMPLETE] job done")
		return true
	end

	log("[COMPLETE] not finished: "..tostring(b))
	log("[NEXT] use SCAN, INSTALL, REPAIR, then COMPLETE")
	return false
end

local function runAll(my)
	log("[STEP] RUN ALL")

	if not acceptStep() then return false end
	if my~=gen then return false end

	if not orderStep() then return false end
	if my~=gen then return false end

	if not boxStep(my) then return false end
	if my~=gen then return false end

	if not scanStep() then return false end
	if my~=gen then return false end

	if not detachStep(my) then return false end
	if my~=gen then return false end

	if not installStep(my) then return false end
	if my~=gen then return false end

	if not repairStep(my) then return false end
	if my~=gen then return false end

	return completeStep()
end

local win=Instance.new("Frame",gui)
win.Position=UDim2.new(0,8,0,24)
win.Size=UDim2.fromOffset(360,272)
win.BackgroundColor3=Color3.fromRGB(16,16,20)
win.BorderSizePixel=0
win.Active=true
Instance.new("UICorner",win).CornerRadius=UDim.new(0,8)

local grad=Instance.new("UIGradient",win)
grad.Color=ColorSequence.new(Color3.fromRGB(24,24,32),Color3.fromRGB(10,10,14))
grad.Rotation=90

local head=Instance.new("Frame",win)
head.Size=UDim2.new(1,0,0,26)
head.BackgroundColor3=Color3.fromRGB(28,28,34)
head.BorderSizePixel=0
head.Active=true
Instance.new("UICorner",head).CornerRadius=UDim.new(0,8)

local title=Instance.new("TextLabel",head)
title.Text="AUTO JOB TEST"
title.Position=UDim2.fromOffset(8,0)
title.Size=UDim2.fromOffset(90,26)
title.BackgroundTransparency=1
title.Font=Enum.Font.GothamBold
title.TextSize=9
title.TextXAlignment=Enum.TextXAlignment.Left
title.TextColor3=Color3.fromRGB(236,236,242)

local status=Instance.new("TextLabel",head)
status.Text="IDLE"
status.Position=UDim2.fromOffset(100,0)
status.Size=UDim2.fromOffset(220,26)
status.BackgroundTransparency=1
status.Font=Enum.Font.Code
status.TextSize=8
status.TextXAlignment=Enum.TextXAlignment.Left
status.TextColor3=Color3.fromRGB(140,140,155)

info=Instance.new("TextLabel",win)
info.Position=UDim2.fromOffset(8,30)
info.Size=UDim2.fromOffset(344,26)
info.BackgroundTransparency=1
info.Font=Enum.Font.Code
info.TextSize=7
info.TextXAlignment=Enum.TextXAlignment.Left
info.TextYAlignment=Enum.TextYAlignment.Top
info.TextWrapped=true
info.TextColor3=Color3.fromRGB(170,170,185)
info.Text="job=- car=- box=-"

local logBox=Instance.new("TextBox",win)
logBox.Position=UDim2.fromOffset(4,60)
logBox.Size=UDim2.fromOffset(240,174)
logBox.BackgroundColor3=Color3.fromRGB(13,13,17)
logBox.BorderSizePixel=0
logBox.Font=Enum.Font.Code
logBox.TextSize=8
logBox.TextXAlignment=Enum.TextXAlignment.Left
logBox.TextYAlignment=Enum.TextYAlignment.Top
logBox.TextWrapped=true
logBox.TextColor3=Color3.fromRGB(236,236,242)
logBox.ClearTextOnFocus=false
pcall(function() logBox.MultiLine=true end)
pcall(function() logBox.ReadOnly=true end)
Instance.new("UICorner",logBox).CornerRadius=UDim.new(0,5)

local delay=Instance.new("TextBox",win)
delay.Position=UDim2.fromOffset(248,60)
delay.Size=UDim2.fromOffset(108,18)
delay.BackgroundColor3=Color3.fromRGB(42,42,52)
delay.BorderSizePixel=0
delay.Font=Enum.Font.Code
delay.TextSize=8
delay.TextColor3=Color3.fromRGB(236,236,242)
delay.Text="0.2"
delay.ClearTextOnFocus=false
Instance.new("UICorner",delay).CornerRadius=UDim.new(0,4)

local hint=Instance.new("TextLabel",win)
hint.Text="throttle seconds"
hint.Position=UDim2.fromOffset(248,222)
hint.Size=UDim2.fromOffset(108,14)
hint.BackgroundTransparency=1
hint.Font=Enum.Font.Code
hint.TextSize=7
hint.TextXAlignment=Enum.TextXAlignment.Left
hint.TextColor3=Color3.fromRGB(140,140,155)

local function button(text,x,y,w,h,color,fn)
	local b=Instance.new("TextButton",win)
	b.Text=text
	b.Position=UDim2.fromOffset(x,y)
	b.Size=UDim2.fromOffset(w,h)
	b.BackgroundColor3=color
	b.BorderSizePixel=0
	b.AutoButtonColor=false
	b.Font=Enum.Font.GothamBold
	b.TextSize=8
	b.TextColor3=Color3.fromRGB(236,236,242)
	Instance.new("UICorner",b).CornerRadius=UDim.new(0,4)
	b.MouseButton1Click:Connect(fn)
	return b
end

local function step(name,fn)
	gen=gen+1
	local my=gen
	th=tonumber(delay.Text) or th
	if th<0 then th=0 end
	status.Text=name

	task.spawn(function()
		local a,b=pcall(fn,my)
		if not a then
			log("[ERR] "..name..": "..tostring(b))
		end
		if my==gen then status.Text="IDLE" end
	end)
end

button("ACCEPT",248,82,108,18,Color3.fromRGB(45,120,70),function()
	step("ACCEPT",acceptStep)
end)

button("ORDER",248,102,108,18,Color3.fromRGB(70,90,160),function()
	step("ORDER",orderStep)
end)

button("BOX",248,122,108,18,Color3.fromRGB(70,90,160),function()
	step("BOX",boxStep)
end)

button("SCAN",248,142,108,18,Color3.fromRGB(90,90,110),function()
	step("SCAN",scanStep)
end)

button("DETACH",248,162,108,18,Color3.fromRGB(130,80,50),function()
	step("DETACH",detachStep)
end)

button("INSTALL",248,182,108,18,Color3.fromRGB(45,120,70),function()
	step("INSTALL",installStep)
end)

button("REPAIR",248,202,108,18,Color3.fromRGB(130,80,50),function()
	step("REPAIR",repairStep)
end)

button("COMPLETE",248,222,108,18,Color3.fromRGB(70,90,160),function()
	step("COMPLETE",completeStep)
end)

button("ALGO",4,240,50,22,Color3.fromRGB(42,42,52),function()
	logAlgo()
end)

button("RUN ALL",58,240,64,22,Color3.fromRGB(45,120,70),function()
	step("RUN ALL",runAll)
end)

button("STOP",126,240,50,22,Color3.fromRGB(125,38,38),function()
	gen=gen+1
	status.Text="STOPPED"
	log("[RUN] stopped")
end)

button("CLEAR",180,240,50,22,Color3.fromRGB(42,42,52),function()
	lines={}
	paint()
end)

button("COPY LOG",234,240,122,22,Color3.fromRGB(90,120,255),function()
	local s=table.concat(lines,"\n")
	local done=false

	if type(setclipboard)=="function" then
		done=pcall(setclipboard,s)
	end

	if not done and type(toclipboard)=="function" then
		done=pcall(toclipboard,s)
	end

	if done then
		status.Text="COPIED"
	else
		pcall(function()
			logBox:CaptureFocus()
			logBox.SelectionStart=1
			logBox.SelectionLength=#logBox.Text
		end)
		status.Text="SELECTED"
	end
end)

button("X",330,3,24,20,Color3.fromRGB(125,38,38),function()
	gen=gen+1
	pcall(function() gui.Parent=nil end)
	gui:Destroy()
end)

local drag=false
local ds,sp

head.InputBegan:Connect(function(inp)
	if inp.UserInputType~=Enum.UserInputType.MouseButton1 and inp.UserInputType~=Enum.UserInputType.Touch then return end
	drag=true
	ds=inp.Position
	sp=win.Position
end)

UIS.InputChanged:Connect(function(mv)
	if not drag then return end
	if mv.UserInputType~=Enum.UserInputType.MouseMovement and mv.UserInputType~=Enum.UserInputType.Touch then return end
	local d=mv.Position-ds
	win.Position=UDim2.new(sp.X.Scale,sp.X.Offset+d.X,sp.Y.Scale,sp.Y.Offset+d.Y)
end)

UIS.InputEnded:Connect(function(inp)
	if inp.UserInputType==Enum.UserInputType.MouseButton1 or inp.UserInputType==Enum.UserInputType.Touch then
		drag=false
	end
end)

paint=function()
	local s=table.concat(lines,"\n")
	if s=="" then s="(empty)" end
	if logBox.Text~=s then logBox.Text=s end
end

refreshInfo()
logAlgo()
log("AUTO JOB TEST ready")
log("use one button per step, or RUN ALL")
log("throttle="..tostring(th))

boot.Visible=false

end)

if not ok then
	boot.Text="ERROR: "..tostring(err)
end

gui.Parent = playerGui