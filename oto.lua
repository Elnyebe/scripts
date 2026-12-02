-- SERVER TALK BUILD · single command box + Lua runner (no setfenv)
print("[ServerTalkBuild] loading")
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local WS=workspace
local UIS=game:GetService("UserInputService")
local pl=Players.LocalPlayer
local playerGui=pl:WaitForChild("PlayerGui")

local old=playerGui:FindFirstChild("ServerTalkBuildGui")
if old then old:Destroy() end

local gui=Instance.new("ScreenGui")
gui.Name="ServerTalkBuildGui"
gui.ResetOnSpawn=false
gui.IgnoreGuiInset=true
gui.DisplayOrder=70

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

local runGen=0
local lines={}
local paint=function() end
local currentTab="SERVER"
local serverPage,scriptPage,dataPage
local status

local function log(s)
	lines[#lines+1]=os.date("%H:%M:%S").." "..tostring(s)
	if #lines>350 then table.remove(lines,1) end
	pcall(paint)
end

local function hint(s)
	log("[NEXT] "..tostring(s))
end

local function val(v,depth)
	depth=depth or 0
	if depth>2 then return "<deep>" end
	local t=type(v)
	if t~="table" then
		if t=="string" then return v end
		return tostring(v)
	end
	local o,s=pcall(function()
		local out={}
		local n=0
		for k,x in pairs(v) do
			n=n+1
			out[#out+1]=tostring(k).."="..val(x,depth+1)
			if n>=10 then out[#out+1]="..." break end
		end
		table.sort(out)
		return "{"..table.concat(out,", ").."}"
	end)
	return o and s or "{table}"
end

local function fmtRet(...)
	local n=select("#",...)
	if n==0 then return "nil" end
	local out={}
	for i=1,math.min(n,5) do
		out[#out+1]="r"..i.."="..val(select(i,...))
	end
	return table.concat(out," ")
end

local function trim(s)
	return tostring(s or ""):gsub("^%s+",""):gsub("%s+$","")
end

local function splitPipe(line)
	local out={}
	for part in tostring(line or ""):gmatch("[^|]+") do
		out[#out+1]=trim(part)
	end
	return out
end

local function findRemote(name)
	local rem=RS:FindFirstChild("Remotes")
	local f=rem and rem:FindFirstChild("Functions")
	local e=rem and rem:FindFirstChild("Events")
	return (f and f:FindFirstChild(name)) or (e and e:FindFirstChild(name)) or RS:FindFirstChild(name,true)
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

local function getData()
	if not CD then return nil end
	local o,d
	if type(CD.Get)=="function" then
		o,d=pcall(function() return CD.Get(true) end)
		if not o or type(d)~="table" then o,d=pcall(function() return CD.Get() end) end
	end
	if (not o or type(d)~="table") and type(CD.Get)=="function" then
		o,d=pcall(function() return CD:Get(true) end)
	end
	if o and type(d)=="table" then return d end
	return nil
end

local function fget(t,k,d)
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
	local s=c:gsub("[%s_]+",""):gsub("^%l",string.upper)
	if s=="EngineBlock" then return "Block" end
	if s=="Intake" then return "IntakeManifold" end
	if s=="Exhaust" then return "ExhaustManifold" end
	if s=="Valve" then return "ValveCover" end
	if s=="Wire" or s=="Harness" then return "Wiring" end
	if s=="Gearbox" then return "Transmission" end
	return s
end

local function getActiveJob()
	local d=getData()
	if not d then return nil,nil end
	local cj=fget(d,"CustomerJobs",nil)
	for _,j in ipairs(arr(fget(cj,"ActiveJobs",nil),8)) do
		local id=fget(j,"Id",nil)
		if id then return j,tostring(id) end
	end
	return nil,nil
end

local function getCar(job)
	local cars=WS:FindFirstChild("__PLAYERCARS")
	if not cars then return nil end
	local v=fget(job,"Vehicle",nil)
	local id
	if type(v)=="string" then id=v
	elseif type(v)=="table" then id=fget(v,"Name",fget(v,"Id",fget(v,"VehicleId",nil))) end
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

local function matchLooseName(obj,want)
	if not obj or not want or want=="" then return false end
	local wl=want:lower()
	local nl=obj.Name:lower()
	if nl==wl then return true end
	if nl:find(wl,1,true) then return true end
	local okE,ec=pcall(function() return obj:GetAttribute("EngineCategory") end)
	local okS,sl=pcall(function() return obj:GetAttribute("ChassisPartSlot") end)
	local c=canon((okE and ec) or (okS and sl))
	if c and c:lower()==wl then return true end
	return false
end

local function findLoose(want,idx)
	local root=looseRoot()
	if not root then return nil end
	idx=tonumber(idx) or 1
	local n=0
	for _,d in ipairs(root:GetDescendants()) do
		if matchLooseName(d,want) then
			n=n+1
			if n==idx then return d end
		end
	end
	return nil
end

local function findInstalled(want)
	local job=getActiveJob()
	local car=getCar(job)
	if not car then return nil end
	local wl=tostring(want or ""):lower()
	for _,d in ipairs(car:GetDescendants()) do
		local okE,ec=pcall(function() return d:GetAttribute("EngineCategory") end)
		local okS,sl=pcall(function() return d:GetAttribute("ChassisPartSlot") end)
		local c=canon((okE and ec) or (okS and sl))
		if d.Name:lower()==wl or (c and c:lower()==wl) then
			return d
		end
	end
	return nil
end

local function inventory()
	local d=getData()
	if not d then return {} end
	local inv=fget(d,"Inventory",nil)
	local out={}
	for _,item in ipairs(arr(inv,200)) do
		local md=fget(item,"Metadata",nil)
		local cjid=fget(item,"CustomerJobId",fget(md,"CustomerJobId",nil))
		local itemId=fget(item,"ItemId",fget(item,"Id",fget(item,"Name","?")))
		out[#out+1]={
			raw=item,
			uuid=fget(item,"ItemUUID",fget(item,"UUID",fget(item,"Uuid",nil))),
			item=itemId,
			class=fget(item,"Class","?"),
			job=cjid,
			name=fget(item,"PartName",fget(item,"Name","?")),
		}
	end
	return out
end

local function resolveToken(tok)
	local s=trim(tok)

	if s=="nil" then return nil,true end
	if s=="true" then return true,true end
	if s=="false" then return false,true end

	local n=tonumber(s)
	if n~=nil and tostring(n)==s:gsub("^+","") then return n,true end

	if #s>=2 and ((s:sub(1,1)=='"' and s:sub(-1)=='"') or (s:sub(1,1)=="'" and s:sub(-1)=="'")) then
		return s:sub(2,-2),true
	end

	if s=="!job" then
		local _,jid=getActiveJob()
		if jid then return jid,true end
		log("[ARG] !job unresolved")
		return nil,false
	end

	if s=="!car" then
		local j=getActiveJob()
		local car=getCar(j)
		if car then return car,true end
		log("[ARG] !car unresolved")
		return nil,false
	end

	if s:sub(1,7)=="!loose:" or s:sub(1,1)=="@" then
		local body=s:sub(1,1)=="@" and s:sub(2) or s:sub(8)
		local name,idx=body:match("^(.-)#(%d+)$")
		name=name or body
		idx=tonumber(idx) or 1
		local p=findLoose(name,idx)
		if p then
			log("[ARG] "..s.." -> "..p:GetFullName())
			return p,true
		end
		log("[ARG] unresolved "..s)
		return nil,false
	end

	if s:sub(1,1)=="#" then
		local name=s:sub(2)
		local p=findInstalled(name)
		if p then
			log("[ARG] "..s.." -> "..p:GetFullName())
			return p,true
		end
		log("[ARG] unresolved "..s)
		return nil,false
	end

	if s:sub(1,5)=="!inv#" then
		local idx=tonumber(s:sub(6))
		local inv=inventory()
		local it=idx and inv[idx] or nil
		if it and it.uuid then
			log("[ARG] "..s.." -> "..tostring(it.uuid))
			return it.uuid,true
		end
		log("[ARG] unresolved "..s)
		return nil,false
	end

	if s:sub(1,8)=="!invjob:" then
		local want=s:sub(9):lower()
		local _,jid=getActiveJob()
		local inv=inventory()
		for i,it in ipairs(inv) do
			local cj=tostring(it.job or "")
			local nm=tostring(it.item or ""):lower()
			local alt=tostring(it.name or ""):lower()
			local matchName=nm:find(want,1,true) or alt:find(want,1,true) or canon(it.item)==canon(want) or canon(it.name)==canon(want)
			if jid and cj==jid and matchName then
				log("[ARG] "..s.." -> inv#"..i.." "..tostring(it.uuid))
				return it.uuid,true
			end
		end
		log("[ARG] unresolved "..s)
		return nil,false
	end

	return s,true
end

local function resolveArgs(parts,startAt)
	local out={}
	for i=startAt,#parts do
		local v,ok=resolveToken(parts[i])
		if not ok then return nil,false end
		out[#out+1]=v
	end
	return out,true
end

local function doAsk(name,args)
	local r=findRemote(name)
	if not r then log("[ASK] "..name.." -> NO REMOTE") return end
	local a=args or {}
	local fn=function()
		if #a==0 then return r:InvokeServer() end
		if #a==1 then return r:InvokeServer(a[1]) end
		if #a==2 then return r:InvokeServer(a[1],a[2]) end
		if #a==3 then return r:InvokeServer(a[1],a[2],a[3]) end
		if #a==4 then return r:InvokeServer(a[1],a[2],a[3],a[4]) end
		return r:InvokeServer(a[1],a[2],a[3],a[4],a[5])
	end
	local packed={pcall(fn)}
	if not packed[1] then
		log("[ASK] "..name.." -> ERR "..tostring(packed[2]))
		return
	end
	log("[ASK] "..name.." ("..#a.." args) -> "..fmtRet(select(2,table.unpack(packed))))
	local r1,r2=packed[2],packed[3]
	if name=="AcceptCustomerJob" and r1==true then hint("ASK | OrderJobParts | !job") end
	if name=="OrderJobParts" and r1==true then
		local did=type(r2)=="table" and fget(r2,"Id",nil) or r2
		if did then hint("ASK | OpenPartDelivery | "..tostring(did)) else hint("Check DATA -> JOB / ATTRS for delivery state") end
	elseif name=="OrderJobParts" and r1==false then
		hint("Order skipped/failed. Try DATA -> ATTRS, then install/repair, then ASK | CompleteCustomerJob | !job")
	end
	if name=="OpenPartDelivery" then hint("DATA -> ATTRS (look for CustomerJobId + IsUsedPart=false)") end
	if name=="CompleteCustomerJob" and r1==false then hint("Incomplete. Use DATA -> TASK and SERVER -> ATTRS to find missing/install/repair gates") end
end

local function doFire(name,args)
	local r=findRemote(name)
	if not r then log("[FIRE] "..name.." -> NO REMOTE") return end
	local a=args or {}
	local fn=function()
		if #a==0 then r:FireServer() end
		if #a==1 then r:FireServer(a[1]) end
		if #a==2 then r:FireServer(a[1],a[2]) end
		if #a==3 then r:FireServer(a[1],a[2],a[3]) end
		if #a==4 then r:FireServer(a[1],a[2],a[3],a[4]) end
		return r:FireServer(a[1],a[2],a[3],a[4],a[5])
	end
	local o,e=pcall(fn)
	log("[FIRE] "..name.." ("..#a.." args) -> "..(o and "sent" or ("ERR "..tostring(e))))
	if o and name=="RepairPart" then hint("After repair, check ATTRS/TASK; installed parts may need withdraw+reinstall depending on flow") end
end

local function doAttr(tok)
	local v,ok=resolveToken(tok)
	if not ok then return end
	if typeof and typeof(v)=="Instance" then
		local attrs={}
		local aok,at=pcall(function() return v:GetAttributes() end)
		if aok and type(at)=="table" then
			for k,x in pairs(at) do attrs[#attrs+1]=tostring(k).."="..tostring(x) end
		end
		table.sort(attrs)
		log("[ATTR] "..v:GetFullName().." | "..table.concat(attrs," | "))
	else
		log("[ATTR] "..val(v))
	end
end

local function runLua(code)
	local wrapper="return function(log,hint,ask,fire,getData,getActiveJob,getCar,looseRoot,inventory,resolveToken,val,fget,arr,canon,Players,RS,WS,pl,playerGui,print)\n"..tostring(code).."\nend"
	local fn,compileErr=(loadstring or load)(wrapper,"ServerTalkLua")
	if not fn then
		log("[LUA] compile err: "..tostring(compileErr))
		return false
	end

	local okWrap,runner=pcall(fn)
	if not okWrap or type(runner)~="function" then
		log("[LUA] wrapper err: "..tostring(runner))
		return false
	end

	local function guiPrint(...)
		local t={}
		for i=1,select("#",...) do t[#t+1]=tostring(select(i,...)) end
		log("[PRINT] "..table.concat(t," "))
	end

	local o,a,b,c,d=pcall(
		runner,
		log,hint,doAsk,doFire,getData,getActiveJob,getCar,looseRoot,inventory,resolveToken,
		val,fget,arr,canon,Players,RS,WS,pl,playerGui,guiPrint
	)

	if not o then
		log("[LUA] err: "..tostring(a))
		return false
	end

	if a~=nil or b~=nil or c~=nil or d~=nil then
		log("[LUA] ret: "..fmtRet(a,b,c,d))
	else
		log("[LUA] ok")
	end
	return true
end

local function runLine(line,my)
	line=trim(line)
	if line=="" or line:sub(1,2)=="--" then return true end
	local parts=splitPipe(line)
	local cmd=trim(parts[1] or ""):upper()
	if cmd=="" then return true end

	if cmd=="LOG" then
		log("[LOG] "..table.concat(parts," | ",2))
		return true
	end
	if cmd=="WAIT" then
		local sec=tonumber(parts[2]) or 0
		log("[WAIT] "..sec)
		local t0=os.clock()
		while os.clock()-t0 < sec do
			if my~=runGen then return false end
			task.wait(0.05)
		end
		return true
	end
	if cmd=="CLEAR" then
		lines={}
		paint()
		return true
	end
	if cmd=="ATTR" then
		doAttr(parts[2] or "")
		return true
	end
	if cmd=="LUA" then
		local code=table.concat(parts," | ",2)
		return runLua(code)
	end
	if cmd=="ASK" or cmd=="FIRE" then
		local name=trim(parts[2] or "")
		if name=="" then log("["..cmd.."] missing remote name") return true end
		local args,okArgs=resolveArgs(parts,3)
		if not okArgs then log("["..cmd.."] arg resolve failed - cancelled") return true end
		if cmd=="ASK" then doAsk(name,args) else doFire(name,args) end
		return true
	end

	log("[RUN] unknown cmd: "..cmd.." (use ASK/FIRE/ATTR/LOG/WAIT/CLEAR/LUA)")
	return true
end

local function runScript(text,asLua)
	runGen=runGen+1
	local my=runGen
	if asLua then
		log("[RUN] LUA script")
		runLua(text)
		if my==runGen then status.Text="IDLE" end
		return
	end
	local raw={}
	for l in tostring(text or ""):gmatch("[^\r\n]+") do raw[#raw+1]=l end
	log("[RUN] start · "..#raw.." lines")
	task.spawn(function()
		local i=1
		while i<=#raw do
			if my~=runGen then log("[RUN] stopped") break end
			local line=raw[i]
			local parts=splitPipe(line)
			local cmd=trim(parts[1] or ""):upper()
			if cmd=="REPEAT" then
				local n=math.max(1,tonumber(parts[2]) or 1)
				local block={}
				i=i+1
				while i<=#raw do
					local l2=raw[i]
					local p2=splitPipe(l2)
					if trim(p2[1] or ""):upper()=="END" then break end
					block[#block+1]=l2
					i=i+1
				end
				for r=1,n do
					if my~=runGen then break end
					log("[REPEAT] "..r.."/"..n)
					for _,bl in ipairs(block) do
						if my~=runGen then break end
						runLine(bl,my)
					end
				end
			else
				runLine(line,my)
			end
			i=i+1
		end
		if my==runGen then log("[RUN] done") status.Text="IDLE" end
	end)
end

local function normalizeCmd(line,defaultCmd)
	line=trim(line)
	if line=="" then return "" end
	local parts=splitPipe(line)
	local cmd=trim(parts[1] or ""):upper()
	if cmd=="ASK" or cmd=="FIRE" or cmd=="ATTR" or cmd=="LOG" or cmd=="WAIT" or cmd=="CLEAR" or cmd=="LUA" then
		return line
	end
	return (defaultCmd or "ASK").." | "..line
end

local function forceCmd(line,cmd)
	line=trim(line)
	if line=="" then return "" end
	local parts=splitPipe(line)
	local c=trim(parts[1] or ""):upper()
	if c=="ASK" or c=="FIRE" or c=="ATTR" or c=="LOG" or c=="WAIT" or c=="CLEAR" or c=="LUA" then
		parts[1]=cmd
		return table.concat(parts," | ")
	end
	return cmd.." | "..line
end

local function runSingle(line)
	line=trim(line)
	if line=="" then return end
	runGen=runGen+1
	local my=runGen
	status.Text="RUN"
	task.spawn(function()
		runLine(line,my)
		if my==runGen then status.Text="IDLE" end
	end)
end

-- UI
local win=Instance.new("Frame",gui)
win.Position=UDim2.new(0,8,0,20)
win.Size=UDim2.fromOffset(390,300)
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
title.Text="SERVER TALK BUILD"
title.Position=UDim2.fromOffset(8,0)
title.Size=UDim2.fromOffset(120,26)
title.BackgroundTransparency=1
title.Font=Enum.Font.GothamBold
title.TextSize=9
title.TextXAlignment=Enum.TextXAlignment.Left
title.TextColor3=Color3.fromRGB(236,236,242)

status=Instance.new("TextLabel",head)
status.Text="IDLE"
status.Position=UDim2.fromOffset(130,0)
status.Size=UDim2.fromOffset(220,26)
status.BackgroundTransparency=1
status.Font=Enum.Font.Code
status.TextSize=8
status.TextXAlignment=Enum.TextXAlignment.Left
status.TextColor3=Color3.fromRGB(140,140,155)

local logBox=Instance.new("TextBox",win)
logBox.Position=UDim2.fromOffset(4,52)
logBox.Size=UDim2.fromOffset(382,108)
logBox.BackgroundColor3=Color3.fromRGB(13,13,17)
logBox.BorderSizePixel=0
logBox.Font=Enum.Font.Code
logBox.TextSize=8
logBox.TextXAlignment=Enum.TextXAlignment.Left
logBox.TextYAlignment=Enum.TextYAlignment.Top
logBox.TextWrapped=true
logBox.ClearTextOnFocus=false
logBox.TextColor3=Color3.fromRGB(236,236,242)
logBox.Text=""
pcall(function() logBox.MultiLine=true end)
pcall(function() logBox.ReadOnly=true end)
Instance.new("UICorner",logBox).CornerRadius=UDim.new(0,5)

local tabs=Instance.new("Frame",win)
tabs.Position=UDim2.fromOffset(4,30)
tabs.Size=UDim2.fromOffset(382,18)
tabs.BackgroundTransparency=1

local function mkBtn(parent,text,x,y,w,h,col,fn)
	local b=Instance.new("TextButton",parent)
	b.Text=text
	b.Position=UDim2.fromOffset(x,y)
	b.Size=UDim2.fromOffset(w,h)
	b.BackgroundColor3=col
	b.BorderSizePixel=0
	b.AutoButtonColor=false
	b.Font=Enum.Font.GothamBold
	b.TextSize=8
	b.TextColor3=Color3.fromRGB(236,236,242)
	Instance.new("UICorner",b).CornerRadius=UDim.new(0,4)
	if fn then b.MouseButton1Click:Connect(fn) end
	return b
end

local tabBtns={}
local function showTab(name)
	currentTab=name
	if serverPage then serverPage.Visible=(name=="SERVER") end
	if scriptPage then scriptPage.Visible=(name=="SCRIPT") end
	if dataPage then dataPage.Visible=(name=="DATA") end
	for k,b in pairs(tabBtns) do
		b.BackgroundColor3=(k==name) and Color3.fromRGB(90,120,255) or Color3.fromRGB(42,42,52)
	end
end

tabBtns.SERVER=mkBtn(tabs,"SERVER",0,0,62,18,Color3.fromRGB(90,120,255),function() showTab("SERVER") end)
tabBtns.SCRIPT=mkBtn(tabs,"SCRIPT",66,0,62,18,Color3.fromRGB(42,42,52),function() showTab("SCRIPT") end)
tabBtns.DATA=mkBtn(tabs,"DATA",132,0,62,18,Color3.fromRGB(42,42,52),function() showTab("DATA") end)
mkBtn(tabs,"COPY",298,0,40,18,Color3.fromRGB(42,42,52),function()
	local s=table.concat(lines,"\n")
	local done=false
	if type(setclipboard)=="function" then done=pcall(setclipboard,s) end
	if not done and type(toclipboard)=="function" then done=pcall(toclipboard,s) end
	if done then status.Text="COPIED" else
		pcall(function() logBox:CaptureFocus() logBox.SelectionStart=1 logBox.CursorPosition=#logBox.Text+1 end)
		status.Text="SELECTED"
	end
end)
mkBtn(tabs,"CLR",342,0,40,18,Color3.fromRGB(42,42,52),function() lines={} paint() status.Text="IDLE" end)

serverPage=Instance.new("Frame",win)
serverPage.Position=UDim2.fromOffset(4,164)
serverPage.Size=UDim2.fromOffset(382,130)
serverPage.BackgroundTransparency=1

scriptPage=Instance.new("Frame",win)
scriptPage.Position=UDim2.fromOffset(4,164)
scriptPage.Size=UDim2.fromOffset(382,130)
scriptPage.BackgroundTransparency=1
scriptPage.Visible=false

dataPage=Instance.new("Frame",win)
dataPage.Position=UDim2.fromOffset(4,164)
dataPage.Size=UDim2.fromOffset(382,130)
dataPage.BackgroundTransparency=1
dataPage.Visible=false

local function mkBox(parent,x,y,w,h,text)
	local b=Instance.new("TextBox",parent)
	b.Position=UDim2.fromOffset(x,y)
	b.Size=UDim2.fromOffset(w,h)
	b.BackgroundColor3=Color3.fromRGB(42,42,52)
	b.BorderSizePixel=0
	b.Font=Enum.Font.Code
	b.TextSize=8
	b.TextXAlignment=Enum.TextXAlignment.Left
	b.TextYAlignment=Enum.TextYAlignment.Top
	b.TextWrapped=true
	b.ClearTextOnFocus=false
	b.TextColor3=Color3.fromRGB(236,236,242)
	b.Text=text or ""
	pcall(function() b.MultiLine=true end)
	Instance.new("UICorner",b).CornerRadius=UDim.new(0,4)
	return b
end

local cmdBox=mkBox(serverPage,0,0,382,22,"ASK | PreviewJobParts | !job")
local hintLbl=Instance.new("TextLabel",serverPage)
hintLbl.Position=UDim2.fromOffset(0,26)
hintLbl.Size=UDim2.fromOffset(382,28)
hintLbl.BackgroundTransparency=1
hintLbl.Font=Enum.Font.Code
hintLbl.TextSize=7
hintLbl.TextWrapped=true
hintLbl.TextXAlignment=Enum.TextXAlignment.Left
hintLbl.TextYAlignment=Enum.TextYAlignment.Top
hintLbl.TextColor3=Color3.fromRGB(150,150,165)
hintLbl.Text="Paste command here. Examples: ASK | PreviewJobParts | !job   or   CompleteCustomerJob | !job\nTokens: !job !car !loose:Name#N @Name #Installed !inv#N !invjob:Name nil true false"

mkBtn(serverPage,"RUN",0,58,58,20,Color3.fromRGB(45,120,70),function()
	runSingle(normalizeCmd(cmdBox.Text,"ASK"))
end)
mkBtn(serverPage,"ASK",62,58,58,20,Color3.fromRGB(70,90,160),function()
	runSingle(forceCmd(cmdBox.Text,"ASK"))
end)
mkBtn(serverPage,"FIRE",124,58,58,20,Color3.fromRGB(130,80,50),function()
	runSingle(forceCmd(cmdBox.Text,"FIRE"))
end)
mkBtn(serverPage,"ATTR",186,58,58,20,Color3.fromRGB(90,120,255),function()
	local line=trim(cmdBox.Text)
	local parts=splitPipe(line)
	local cmd=trim(parts[1] or ""):upper()
	if cmd=="ATTR" then runSingle(line)
	elseif cmd=="ASK" or cmd=="FIRE" or cmd=="LOG" or cmd=="WAIT" or cmd=="CLEAR" or cmd=="LUA" then
		parts[1]="ATTR"
		runSingle(table.concat(parts," | "))
	else
		runSingle("ATTR | "..line)
	end
end)
mkBtn(serverPage,"PLAN",248,58,58,20,Color3.fromRGB(90,120,255),function()
	log("[PLAN] step-by-step")
	local j,jid=getActiveJob()
	if not j then
		hint("No active job. ASK | AcceptCustomerJob | <offerId>  (or use DATA->JOB)")
		return
	end
	log("[PLAN] job="..tostring(jid))
	local car=getCar(j)
	log("[PLAN] car="..tostring(car and car.Name or "nil"))
	local root=looseRoot()
	local n=0
	if root then
		for _,d in ipairs(root:GetDescendants()) do
			local okC,cid=pcall(function() return d:GetAttribute("CustomerJobId") end)
			if okC and cid==jid then n=n+1 end
		end
	end
	log("[PLAN] loose customer-tagged parts="..n)
	hint("If missing new parts: ASK | OrderJobParts | !job then ASK | OpenPartDelivery | <id>")
	hint("Scan: DATA->ATTRS / TASK. Install: ASK | InstallEngineComponent | !car | !loose:Name | nil")
	hint("Repair installed: FIRE | RepairPart | #Name | Wear/Rust | nil (Battery uses Charge)")
	hint("Finish: ASK | CompleteCustomerJob | !job")
end)

local quick=Instance.new("TextLabel",serverPage)
quick.Position=UDim2.fromOffset(0,82)
quick.Size=UDim2.fromOffset(382,44)
quick.BackgroundTransparency=1
quick.Font=Enum.Font.Code
quick.TextSize=7
quick.TextWrapped=true
quick.TextXAlignment=Enum.TextXAlignment.Left
quick.TextYAlignment=Enum.TextYAlignment.Top
quick.TextColor3=Color3.fromRGB(120,120,135)
quick.Text="RUN executes the command as typed (defaults to ASK if no command). ASK/FIRE/ATTR force that command.\nSCRIPT tab for multi-line scripts. RUN LUA runs script box as Lua."

local scriptBox=mkBox(scriptPage,0,0,382,86,"LOG | EXAMPLE\nASK | PreviewJobParts | !job\n-- LUA example below:\n-- LUA | log('job', select(2,getActiveJob()))")
local delayBox=mkBox(scriptPage,0,90,48,18,"0.2")

mkBtn(scriptPage,"RUN",52,90,44,18,Color3.fromRGB(45,120,70),function()
	status.Text="RUN"
	runScript(scriptBox.Text,false)
end)
mkBtn(scriptPage,"RUN LUA",100,90,56,18,Color3.fromRGB(130,80,50),function()
	status.Text="LUA"
	runScript(scriptBox.Text,true)
end)
mkBtn(scriptPage,"STOP",160,90,44,18,Color3.fromRGB(125,38,38),function()
	runGen=runGen+1
	status.Text="STOPPED"
	log("[RUN] stopped")
end)
mkBtn(scriptPage,"CLEAR",208,90,44,18,Color3.fromRGB(42,42,52),function()
	scriptBox.Text=""
end)
mkBtn(scriptPage,"EX JOB",256,90,52,18,Color3.fromRGB(70,90,160),function()
	scriptBox.Text="LOG | STEP-BY-STEP JOB\nASK | AcceptCustomerJob | !job\nASK | OrderJobParts | !job\n-- if delivery id returned:\n-- ASK | OpenPartDelivery | <id>\nWAIT | 1\nASK | CompleteCustomerJob | !job"
end)
mkBtn(scriptPage,"EX LUA",312,90,52,18,Color3.fromRGB(70,90,160),function()
	scriptBox.Text="-- Lua has: log, hint, ask, fire, getData, getActiveJob, getCar, looseRoot, inventory, resolveToken\nlocal j,jid=getActiveJob()\nlog('job='..tostring(jid))\nlocal inv=inventory()\nfor i,it in ipairs(inv) do\n  if it.job and tostring(it.job)~='-' then\n    log(i..' '..tostring(it.item)..' job='..tostring(it.job)..' uuid='..tostring(it.uuid))\n  end\nend\nhint('Use ASK | WithdrawPart | !inv#N or !invjob:Name')"
end)

local scriptHint=Instance.new("TextLabel",scriptPage)
scriptHint.Position=UDim2.fromOffset(0,112)
scriptHint.Size=UDim2.fromOffset(382,18)
scriptHint.BackgroundTransparency=1
scriptHint.Font=Enum.Font.Code
scriptHint.TextSize=7
scriptHint.TextXAlignment=Enum.TextXAlignment.Left
scriptHint.TextColor3=Color3.fromRGB(120,120,135)
scriptHint.Text="Commands: ASK|remote|args  FIRE|remote|args  ATTR|token  LOG|msg  WAIT|sec  CLEAR  LUA|code  REPEAT|n..END"

local function dumpInv()
	local inv=inventory()
	if #inv==0 then log("[INV] empty/unavailable") return end
	for i,it in ipairs(inv) do
		log("[INV] "..i.." uuid="..tostring(it.uuid).." item="..tostring(it.item).." class="..tostring(it.class).." job="..tostring(it.job or "-").." name="..tostring(it.name))
	end
	hint("Use !inv#N or !invjob:PartName (matches Metadata.CustomerJobId)")
end

local function dumpAttrs()
	local root=looseRoot()
	if not root then log("[ATTRS] no LooseParts") return end
	local n=0
	for _,d in ipairs(root:GetDescendants()) do
		local aok,at=pcall(function() return d:GetAttributes() end)
		if aok and type(at)=="table" and next(at)~=nil then
			local t={}
			for k,x in pairs(at) do t[#t+1]=tostring(k).."="..tostring(x) end
			table.sort(t)
			log("[ATTRS] "..d:GetFullName().." | "..table.concat(t," | "))
			n=n+1
		end
	end
	log("[ATTRS] "..n.." objects with attributes")
	hint("Look for CustomerJobId==!job and IsUsedPart=false for new replacement parts")
end

local function dumpJob()
	local j,jid=getActiveJob()
	if not j then log("[JOB] no active job") return end
	log("[JOB] "..tostring(jid))
	log("[JOB] "..val(j))
	local car=getCar(j)
	log("[JOB] car="..tostring(car and car:GetFullName() or "nil"))
	hint("ASK | PreviewJobParts | !job  or  ASK | OrderJobParts | !job")
end

local function dumpLoose()
	local _,jid=getActiveJob()
	local root=looseRoot()
	if not root then log("[LOOSE] no root") return end
	local n=0
	for _,d in ipairs(root:GetDescendants()) do
		local okC,cid=pcall(function() return d:GetAttribute("CustomerJobId") end)
		local okE,ec=pcall(function() return d:GetAttribute("EngineCategory") end)
		local okS,sl=pcall(function() return d:GetAttribute("ChassisPartSlot") end)
		local okU,used=pcall(function() return d:GetAttribute("IsUsedPart") end)
		if okC or okE or okS then
			n=n+1
			log("[LOOSE] "..d:GetFullName().." cat="..tostring(ec or sl).." job="..tostring(cid).." used="..tostring(used))
		end
	end
	log("[LOOSE] "..n.." part-like objects")
	if jid then hint("Filter by job="..jid.." and IsUsedPart=false") end
end

local function dumpTask()
	local j,jid=getActiveJob()
	if not j then log("[TASK] no active job") return end
	local tasks=fget(j,"Tasks",fget(j,"JobTasks",nil))
	local listT=arr(tasks,40)
	if #listT==0 then
		log("[TASK] no tasks array found; raw job:")
		log("[TASK] "..val(j))
		return
	end
	for i,t in ipairs(listT) do
		local done=fget(t,"Done",fget(t,"Completed",false))
		local tt=fget(t,"Type",fget(t,"TaskType","?"))
		local target=fget(t,"Target",fget(t,"Part",fget(t,"PartName","?")))
		log("[TASK] "..i.." type="..tostring(tt).." target="..tostring(target).." done="..tostring(done))
		if not done then
			if tostring(tt):lower():find("repair",1,true) then
				hint("Repair "..tostring(target)..": FIRE | RepairPart | #"..tostring(target).." | Wear/Rust | nil")
			elseif tostring(tt):lower():find("install",1,true) then
				hint("Install "..tostring(target)..": ASK | InstallEngineComponent | !car | !loose:"..tostring(target).." | nil")
			end
		end
	end
end

mkBtn(dataPage,"INV",0,0,60,20,Color3.fromRGB(70,90,160),dumpInv)
mkBtn(dataPage,"ATTRS",64,0,60,20,Color3.fromRGB(70,90,160),dumpAttrs)
mkBtn(dataPage,"TASK",128,0,60,20,Color3.fromRGB(70,90,160),dumpTask)
mkBtn(dataPage,"JOB",192,0,60,20,Color3.fromRGB(70,90,160),dumpJob)
mkBtn(dataPage,"LOOSE",256,0,60,20,Color3.fromRGB(70,90,160),dumpLoose)
mkBtn(dataPage,"CLEAR",320,0,62,20,Color3.fromRGB(42,42,52),function() lines={} paint() end)

local dataHint=Instance.new("TextLabel",dataPage)
dataHint.Position=UDim2.fromOffset(0,28)
dataHint.Size=UDim2.fromOffset(382,90)
dataHint.BackgroundTransparency=1
dataHint.Font=Enum.Font.Code
dataHint.TextSize=7
dataHint.TextWrapped=true
dataHint.TextXAlignment=Enum.TextXAlignment.Left
dataHint.TextYAlignment=Enum.TextYAlignment.Top
dataHint.TextColor3=Color3.fromRGB(120,120,135)
dataHint.Text="DATA buttons dump state. [NEXT] lines suggest the next command.\nUse SCRIPT->RUN LUA for custom probes.\nLua env: log(), hint(), ask(name,argsTbl), fire(name,argsTbl), getData(), getActiveJob(), getCar(job), inventory(), looseRoot(), resolveToken(str), print().\nExample: ask('CompleteCustomerJob',{select(2,getActiveJob())})"

mkBtn(head,"X",360,3,24,20,Color3.fromRGB(125,38,38),function()
	runGen=runGen+1
	pcall(function() gui.Parent=nil end)
	gui:Destroy()
end)

local dragging,ds,sp
head.InputBegan:Connect(function(inp)
	if inp.UserInputType~=Enum.UserInputType.MouseButton1 and inp.UserInputType~=Enum.UserInputType.Touch then return end
	dragging=true ds=inp.Position sp=win.Position
end)
UIS.InputChanged:Connect(function(mv)
	if not dragging then return end
	if mv.UserInputType~=Enum.UserInputType.MouseMovement and mv.UserInputType~=Enum.UserInputType.Touch then return end
	local d=mv.Position-ds
	win.Position=UDim2.new(sp.X.Scale,sp.X.Offset+d.X,sp.Y.Scale,sp.Y.Offset+d.Y)
end)
UIS.InputEnded:Connect(function(inp)
	if inp.UserInputType==Enum.UserInputType.MouseButton1 or inp.UserInputType==Enum.UserInputType.Touch then dragging=false end
end)

paint=function()
	local s=table.concat(lines,"\n")
	if s=="" then s="(empty)" end
	if logBox.Text~=s then logBox.Text=s end
end

log("SERVER TALK BUILD ready")
log("Single command box on SERVER tab")
log("Paste: ASK | PreviewJobParts | !job")
hint("Start with DATA -> JOB or PLAN, then do one step at a time")
boot.Visible=false

end)

if not ok then
	boot.Text="ERROR: "..tostring(err)
end

gui.Parent = playerGui