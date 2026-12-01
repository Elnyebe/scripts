-- AUTO JOB remake · delivery-box fix
print("[AutoJob] remake loading")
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
local paint=function() end

local function log(s)
	lines[#lines+1]=os.date("%H:%M:%S").." "..tostring(s)
	if #lines>250 then table.remove(lines,1) end
	pcall(paint)
end

local function val(v)
	if type(v)~="table" then return tostring(v) end
	local o,s=pcall(function()
		local t={}
		for k,x in pairs(v) do
			t[#t+1]=tostring(k).."="..tostring(x)
			if #t>=12 then break end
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

local function getOffer()
	local d=data()
	if not d then return nil end
	local cj=f(d,"CustomerJobs",nil)
	for _,o in ipairs(list(f(cj,"Offers",nil),16)) do
		local id=f(o,"Id",nil)
		if id then return tostring(id) end
	end
	return nil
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

local function findLoose(cat,jid)
	local root=looseRoot()
	local want=canon(cat)
	if not root or not want then return nil end

	local best,bestScore=nil,-1

	for _,o in ipairs(root:GetDescendants()) do
		local okC,cid=pcall(function() return o:GetAttribute("CustomerJobId") end)
		if okC and cid==jid then
			local okE,ec=pcall(function() return o:GetAttribute("EngineCategory") end)
			local okS,sl=pcall(function() return o:GetAttribute("ChassisPartSlot") end)

			if (okE and canon(ec)==want) or (okS and canon(sl)==want) then
				local okU,used=pcall(function() return o:GetAttribute("IsUsedPart") end)

				local acceptable=false
				if want=="Battery" then
					acceptable=true
				else
					acceptable=okU and used==false
				end

				if acceptable then
					local score=0
					local okD,dmg=pcall(function() return o:GetAttribute("Damage") end)
					if okD and (tonumber(dmg) or 0)>=100 then score=score+2 end
					if want~="Battery" and okU and used==false then score=score+1 end

					if score>bestScore then
						best,bestScore=o,score
					end
				end
			end
		end
	end

	return best
end

local function findOn(car,cat)
	if not car then return nil end
	local want=canon(cat)
	if not want then return nil end

	for _,o in ipairs(car:GetDescendants()) do
		local okE,ec=pcall(function() return o:GetAttribute("EngineCategory") end)
		local okS,sl=pcall(function() return o:GetAttribute("ChassisPartSlot") end)
		if (okE and canon(ec)==want) or (okS and canon(sl)==want) then
			return o
		end
	end
	return nil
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
		if my~=gen then return false end

		local root=looseRoot()
		local n=0

		if root then
			for _,o in ipairs(root:GetDescendants()) do
				local okC,cid=pcall(function() return o:GetAttribute("CustomerJobId") end)
				if okC and cid==jid then
					local okE,ec=pcall(function() return o:GetAttribute("EngineCategory") end)
					local okS,sl=pcall(function() return o:GetAttribute("ChassisPartSlot") end)
					local cat=(okE and ec) or (okS and sl)

					if cat then
						local want=canon(cat)
						local okU,used=pcall(function() return o:GetAttribute("IsUsedPart") end)

						if want=="Battery" or (okU and used==false) then
							n=n+1
						end
					end
				end
			end
		end

		if n>0 then
			log("[WAIT] "..n.." usable customer part(s) ready")
			return true
		end

		task.wait(th)
	end

	log("[WAIT] no usable loose parts - using installed repair only")
	return true
end

local function swap(car,jid,my)
	if not car then log("[SWAP] no car") return false end

	for _,e in ipairs(ORDER) do
		if my~=gen then return false end

		local newPart=findLoose(e[1],jid)
		if newPart then
			log("[SWAP] "..e[1])

			local old=findOn(car,e[1])

			if old then
				ask(e[3],old)
				task.wait(th)
			end

			ask(e[2],car,newPart,nil)
			task.wait(th)
		end
	end

	return true
end

local function repairOn(car,my)
	if not car then return false end

	for _,e in ipairs(ORDER) do
		if my~=gen then return false end

		local p=findOn(car,e[1])
		if p then
			local okD,dmg=pcall(function() return p:GetAttribute("Damage") end)
			local okR,rust=pcall(function() return p:GetAttribute("Rust") end)

			dmg=tonumber(dmg) or 100
			rust=tonumber(rust) or 0

			log("[FIX] "..e[1].." dmg="..dmg.." rust="..rust)

			if e[1]=="Battery" then
				if dmg<100 then
					fire("RepairPart",p,"Charge",nil)
					task.wait(th)
				end
			else
				if dmg<100 then
					fire("RepairPart",p,"Wear",nil)
					task.wait(th)
				end

				if rust>0 then
					fire("RepairPart",p,"Rust",nil)
					task.wait(th)
				end
			end
		end
	end

	return true
end

local function run(my)
	log("[RUN] start")

	local job,jid=getJob()

	if not job then
		local offer=getOffer()
		if not offer then
			log("[RUN] no active job and no offer")
			return
		end

		log("[RUN] accept "..offer)
		ask("AcceptCustomerJob",offer)

		for i=1,50 do
			if my~=gen then return end
			job,jid=getJob()
			if job and jid then break end
			task.wait(th)
		end
	end

	if not jid then
		log("[RUN] no active job")
		return
	end

	log("[RUN] job "..jid)

	local a,b=ask("OrderJobParts",jid)

	if a==true then
		local did

		if type(b)=="table" then
			did=f(b,"Id",nil)
		else
			did=b
		end

		if did then
			ask("OpenPartDelivery",tostring(did))
		else
			log("[RUN] order ok but no delivery id")
		end
	else
		log("[RUN] delivery skipped: "..tostring(b))
		ask("PreviewJobParts",jid)
	end

	if not waitSome(jid,my) then return end

	local car=carOf(job)

	if not swap(car,jid,my) then return end
	if not repairOn(car,my) then return end

	task.wait(th)

	local done,msg=ask("CompleteCustomerJob",jid)
	if done==false then
		log("[RUN] incomplete: "..tostring(msg))
	end

	log("[RUN] done")
end

local win=Instance.new("Frame",gui)
win.Position=UDim2.new(0,8,0,24)
win.Size=UDim2.fromOffset(340,222)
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
title.Text="AUTO JOB"
title.Position=UDim2.fromOffset(8,0)
title.Size=UDim2.fromOffset(70,26)
title.BackgroundTransparency=1
title.Font=Enum.Font.GothamBold
title.TextSize=9
title.TextXAlignment=Enum.TextXAlignment.Left
title.TextColor3=Color3.fromRGB(236,236,242)

local status=Instance.new("TextLabel",head)
status.Text="OFF"
status.Position=UDim2.fromOffset(82,0)
status.Size=UDim2.fromOffset(220,26)
status.BackgroundTransparency=1
status.Font=Enum.Font.Code
status.TextSize=8
status.TextXAlignment=Enum.TextXAlignment.Left
status.TextColor3=Color3.fromRGB(140,140,155)

local logBox=Instance.new("TextBox",win)
logBox.Position=UDim2.fromOffset(4,32)
logBox.Size=UDim2.fromOffset(258,180)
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
delay.Position=UDim2.fromOffset(270,32)
delay.Size=UDim2.fromOffset(62,20)
delay.BackgroundColor3=Color3.fromRGB(42,42,52)
delay.BorderSizePixel=0
delay.Font=Enum.Font.Code
delay.TextSize=8
delay.TextColor3=Color3.fromRGB(236,236,242)
delay.Text="0.2"
delay.ClearTextOnFocus=false
Instance.new("UICorner",delay).CornerRadius=UDim.new(0,4)

local hint=Instance.new("TextLabel",win)
hint.Text="throttle"
hint.Position=UDim2.fromOffset(270,54)
hint.Size=UDim2.fromOffset(62,14)
hint.BackgroundTransparency=1
hint.Font=Enum.Font.Code
hint.TextSize=7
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

button("START",270,72,62,20,Color3.fromRGB(45,120,70),function()
	gen=gen+1
	local my=gen
	th=tonumber(delay.Text) or 0.2
	if th<0 then th=0 end
	status.Text="RUNNING"
	lines={}
	paint()
	task.spawn(function()
		run(my)
		if my==gen then status.Text="DONE" end
	end)
end)

button("STOP",270,96,62,20,Color3.fromRGB(125,38,38),function()
	gen=gen+1
	status.Text="STOPPED"
	log("[RUN] stopped")
end)

button("CLEAR",270,120,62,20,Color3.fromRGB(42,42,52),function()
	lines={}
	paint()
	status.Text="OFF"
end)

button("COPY",270,144,62,20,Color3.fromRGB(90,120,255),function()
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

button("X",310,3,24,20,Color3.fromRGB(125,38,38),function()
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

log("AUTO JOB ready")
log("AUTO is OFF - click START")
log("throttle="..tostring(th))

boot.Visible=false

end)

if not ok then
	boot.Text="ERROR: "..tostring(err)
end

gui.Parent = playerGui