-- AUTO JOB compact standalone
print("[AutoJob] compact loading")
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local WS=game:GetService("Workspace")
local UIS=game:GetService("UserInputService")
local pl=Players.LocalPlayer
local pg=pl:WaitForChild("PlayerGui")
local old=pg:FindFirstChild("AutoJobGui")
if old then old:Destroy() end

local gui=Instance.new("ScreenGui")
gui.Name="AutoJobGui"
gui.ResetOnSpawn=false
gui.IgnoreGuiInset=true
gui.DisplayOrder=60

local boot=Instance.new("TextLabel",gui)
boot.Position=UDim2.fromOffset(8,8)
boot.Size=UDim2.fromOffset(300,34)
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
local refresh=function() end

local function log(s)
	lines[#lines+1]=os.date("%H:%M:%S").." "..tostring(s)
	if #lines>250 then table.remove(lines,1) end
	pcall(refresh)
end

local function fmt(v)
	if type(v)~="table" then
		local o,i=pcall(function() local f=typeof return f and f(v)=="Instance" end)
		if o and i then
			local a,full=pcall(function() return v:GetFullName() end)
			if a then return "Instance("..tostring(full)..")" end
		end
		return tostring(v)
	end
	local out={}
	for k,x in pairs(v) do
		out[#out+1]=tostring(k).."="..tostring(x)
		if #out>20 then break end
	end
	table.sort(out)
	return "{"..table.concat(out,", ").."}"
end

local function field(t,k,d)
	if type(t)~="table" then return d end
	local o,v=pcall(function() return t[k] end)
	if o and v~=nil then return v end
	return d
end

local function arr(t,m)
	m=m or 64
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

local function canon(c)
	if type(c)~="string" then return nil end
	local t=c:gsub("[%s_]+",""):gsub("^%l",string.upper)
	if t=="EngineBlock" then return "Block" end
	if t=="Intake" then return "IntakeManifold" end
	if t=="Exhaust" then return "ExhaustManifold" end
	if t=="Valve" then return "ValveCover" end
	if t=="Wire" or t=="Harness" then return "Wiring" end
	if t=="Gearbox" then return "Transmission" end
	return t
end

local function req(inst)
	if not inst then return nil end
	local o,m=pcall(require,inst)
	if o and type(m)=="table" then return m end
	return nil
end

local function remote(n)
	local rem=RS:FindFirstChild("Remotes")
	local f=rem and rem:FindFirstChild("Functions")
	local e=rem and rem:FindFirstChild("Events")
	return (f and f:FindFirstChild(n)) or (e and e:FindFirstChild(n)) or RS:FindFirstChild(n,true)
end

local function ask(n,a,b,c,d)
	local r=remote(n)
	if not r then log("[ASK] "..n.." -> NO REMOTE") return nil end
	local o,w,x,y,z=pcall(function() return r:InvokeServer(a,b,c,d) end)
	if not o then log("[ASK] "..n.." -> ERR "..tostring(w)) return nil end
	log("[ASK] "..n.." -> "..fmt(w).." "..fmt(x).." "..fmt(y))
	return w,x,y,z
end

local function fire(n,a,b,c)
	local r=remote(n)
	if not r then log("[FIRE] "..n.." -> NO REMOTE") return false end
	local o,e=pcall(function() r:FireServer(a,b,c) end)
	log("[FIRE] "..n.." -> "..(o and "sent" or ("ERR "..tostring(e))))
	return o
end

local PS=pl:FindFirstChild("PlayerScripts")
local Mods=PS and PS:FindFirstChild("Modules")
local Shar=RS:FindFirstChild("Shared")
local CD=req(Mods and Mods:FindFirstChild("ClientData")) or req(Shar and Shar:FindFirstChild("ClientData"))

local function data()
	if not CD or type(CD.Get)~="function" then return nil end
	local o,d=pcall(function() return CD.Get(true) end)
	if o and type(d)=="table" then return d end
	return nil
end

local function getJob()
	local d=data()
	if not d then return nil,nil end
	local cj=field(d,"CustomerJobs",nil)
	for _,j in ipairs(arr(field(cj,"ActiveJobs",nil),8)) do
		local id=field(j,"Id",nil)
		if id then return j,tostring(id) end
	end
	return nil,nil
end

local function getOffer()
	local d=data()
	if not d then return nil end
	local cj=field(d,"CustomerJobs",nil)
	for _,o in ipairs(arr(field(cj,"Offers",nil),16)) do
		local id=field(o,"Id",nil)
		if id then return tostring(id) end
	end
	return nil
end

local function vehId(j)
	local v=field(j,"Vehicle",nil)
	if type(v)=="string" then return v end
	if type(v)=="table" then return field(v,"Name",field(v,"Id",field(v,"VehicleId",nil))) end
	return nil
end

local function carOf(j)
	local cars=WS:FindFirstChild("__PLAYERCARS")
	local id=vehId(j)
	if cars and id then return cars:FindFirstChild(id) end
	return nil
end

local function loose()
	local d=WS:FindFirstChild("__DEBRIS")
	return d and d:FindFirstChild("LooseParts") or nil
end

local function findLoose(cat,jid)
	local root=loose()
	local want=canon(cat)
	if not root or not want then return nil end
	local best,score=nil,-1
	for _,d in ipairs(root:GetDescendants()) do
		local a,cid=pcall(function() return d:GetAttribute("CustomerJobId") end)
		if a and cid==jid then
			local b,ec=pcall(function() return d:GetAttribute("EngineCategory") end)
			local c,sl=pcall(function() return d:GetAttribute("ChassisPartSlot") end)
			if (b and canon(ec)==want) or (c and canon(sl)==want) then
				local s=0
				local u,used=pcall(function() return d:GetAttribute("IsUsedPart") end)
				if u and used==false then s=s+2 end
				local v,dmg=pcall(function() return d:GetAttribute("Damage") end)
				if v and (tonumber(dmg) or 0)>=100 then s=s+1 end
				if s>score then best,score=d,s end
			end
		end
	end
	return best
end

local function findOn(car,cat)
	if not car then return nil end
	local want=canon(cat)
	if not want then return nil end
	for _,d in ipairs(car:GetDescendants()) do
		local a,ec=pcall(function() return d:GetAttribute("EngineCategory") end)
		local b,sl=pcall(function() return d:GetAttribute("ChassisPartSlot") end)
		if (a and canon(ec)==want) or (b and canon(sl)==want) then return d end
	end
	return nil
end

local INSTALL={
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

local function waitParts(jid,my)
	for i=1,80 do
		if my~=gen then return false end
		local miss={}
		for _,e in ipairs(INSTALL) do
			if not findLoose(e[1],jid) then miss[#miss+1]=e[1] end
		end
		if #miss==0 then log("[WAIT] parts ready") return true end
		if i%10==1 then log("[WAIT] "..table.concat(miss,",")) end
		task.wait(th)
	end
	log("[WAIT] timeout")
	return false
end

local function detachAll(car,my)
	if not car then log("[DETACH] no car") return false end
	for _,e in ipairs(INSTALL) do
		if my~=gen then return false end
		local p=findOn(car,e[1])
		if p then
			ask(e[3],p)
			task.wait(th)
		end
	end
	return true
end

local function installAll(car,jid,my)
	if not car then log("[INSTALL] no car") return false end
	for _,e in ipairs(INSTALL) do
		if my~=gen then return false end
		local p=findLoose(e[1],jid)
		if not p then
			log("[INSTALL] missing "..e[1])
		else
			if e[1]=="Battery" then
				local o,d=pcall(function() return p:GetAttribute("Damage") end)
				if o and (tonumber(d) or 0)<100 then fire("RepairPart",p,"Charge",nil) task.wait(th) end
			end
			if findOn(car,e[1]) then
				log("[INSTALL] skip "..e[1])
			else
				ask(e[2],car,p,nil)
				task.wait(th)
			end
		end
	end
	return true
end

local function run(my)
	log("[RUN] start")
	local j,jid=getJob()

	if not j then
		local offer=getOffer()
		if not offer then log("[RUN] no job or offer") return end
		log("[RUN] accept "..offer)
		ask("AcceptCustomerJob",offer)
		for i=1,50 do
			if my~=gen then return end
			j,jid=getJob()
			if j and jid then break end
			task.wait(th)
		end
	end

	if not jid then log("[RUN] no active job") return end
	log("[RUN] job "..jid)

	local a,b=ask("OrderJobParts",jid)
	if a==nil then log("[RUN] order failed") return end

	local did
	if type(b)=="table" then did=field(b,"Id",nil) else did=b end
	if not did then log("[RUN] no delivery id") return end

	ask("OpenPartDelivery",tostring(did))
	if not waitParts(jid,my) then return end

	local car=carOf(j)
	if not detachAll(car,my) then return end
	if not installAll(car,jid,my) then return end

	task.wait(th)
	ask("CompleteCustomerJob",jid)
	log("[RUN] done")
end

local win=Instance.new("Frame",gui)
win.Position=UDim2.new(0,8,0,24)
win.Size=UDim2.fromOffset(360,230)
win.BackgroundColor3=Color3.fromRGB(16,16,20)
win.BorderSizePixel=0
win.Active=true
Instance.new("UICorner",win).CornerRadius=UDim.new(0,8)

local head=Instance.new("Frame",win)
head.Size=UDim2.new(1,0,0,26)
head.BackgroundColor3=Color3.fromRGB(28,28,34)
head.BorderSizePixel=0
head.Active=true
Instance.new("UICorner",head).CornerRadius=UDim.new(0,8)

local title=Instance.new("TextLabel",head)
title.Text="AUTO JOB"
title.Position=UDim2.fromOffset(8,0)
title.Size=UDim2.fromOffset(80,26)
title.BackgroundTransparency=1
title.Font=Enum.Font.GothamBold
title.TextSize=9
title.TextXAlignment=Enum.TextXAlignment.Left
title.TextColor3=Color3.fromRGB(236,236,242)

local status=Instance.new("TextLabel",head)
status.Text="off"
status.Position=UDim2.fromOffset(92,0)
status.Size=UDim2.fromOffset(210,26)
status.BackgroundTransparency=1
status.Font=Enum.Font.Code
status.TextSize=8
status.TextXAlignment=Enum.TextXAlignment.Left
status.TextColor3=Color3.fromRGB(140,140,155)

local logBox=Instance.new("TextBox",win)
logBox.Position=UDim2.fromOffset(4,32)
logBox.Size=UDim2.fromOffset(264,180)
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
delay.Position=UDim2.fromOffset(274,32)
delay.Size=UDim2.fromOffset(44,20)
delay.BackgroundColor3=Color3.fromRGB(42,42,52)
delay.BorderSizePixel=0
delay.Font=Enum.Font.Code
delay.TextSize=8
delay.TextColor3=Color3.fromRGB(236,236,242)
delay.Text="0.2"
delay.ClearTextOnFocus=false
Instance.new("UICorner",delay).CornerRadius=UDim.new(0,4)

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

button("START",274,58,60,20,Color3.fromRGB(45,120,70),function()
	gen=gen+1
	local my=gen
	th=tonumber(delay.Text) or 0.2
	if th<0 then th=0 end
	status.Text="running"
	lines={}
	refresh()
	task.spawn(function()
		run(my)
		if my==gen then status.Text="done" end
	end)
end)

button("STOP",274,82,60,20,Color3.fromRGB(125,38,38),function()
	gen=gen+1
	status.Text="stopped"
	log("[RUN] stopped")
end)

button("CLEAR",274,106,60,20,Color3.fromRGB(42,42,52),function()
	lines={}
	refresh()
	status.Text="idle"
end)

button("COPY",274,130,60,20,Color3.fromRGB(90,120,255),function()
	local text=table.concat(lines,"\n")
	if type(setclipboard)=="function" and pcall(setclipboard,text) then
		status.Text="copied"
	else
		pcall(function()
			logBox:CaptureFocus()
			logBox.SelectionStart=1
			logBox.SelectionLength=#logBox.Text
		end)
		status.Text="text selected"
	end
end)

button("X",330,3,24,20,Color3.fromRGB(125,38,38),function()
	gen=gen+1
	pcall(function() gui.Parent=nil end)
	gui:Destroy()
end)

local drag,ds,sp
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
	if inp.UserInputType==Enum.UserInputType.MouseButton1 or inp.UserInputType==Enum.UserInputType.Touch then drag=false end
end)

refresh=function()
	local text=#lines>0 and table.concat(lines,"\n") or "(empty)"
	if logBox.Text~=text then logBox.Text=text end
end

log("AUTO JOB ready")
log("AUTO OFF - click START")
log("throttle="..tostring(th))
boot.Visible=false

end)

if not ok then
	boot.Text="ERROR: "..tostring(err)
	boot.Visible=true
end

gui.Parent = playerGui