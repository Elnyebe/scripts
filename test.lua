-- JOB DRAFT 01F · offers -> accept -> preview
print("[JobDraft01F] loading")
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local UIS=game:GetService("UserInputService")
local pl=Players.LocalPlayer
local playerGui=pl:WaitForChild("PlayerGui")

local old=playerGui:FindFirstChild("JobDraft01Gui")
if old then old:Destroy() end

local gui=Instance.new("ScreenGui")
gui.Name="JobDraft01Gui"
gui.ResetOnSpawn=false
gui.IgnoreGuiInset=true
gui.DisplayOrder=65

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
local TH=0.2
local lines={}
local paint=function() end

local function log(s)
	lines[#lines+1]=os.date("%H:%M:%S").." "..tostring(s)
	if #lines>250 then table.remove(lines,1) end
	pcall(paint)
end

local function val(v,depth)
	if type(depth)~="number" then depth=0 end
	if depth>2 then return "<deep>" end
	if type(v)~="table" then return tostring(v) end
	local o,s=pcall(function()
		local t={}
		local n=0
		for k,x in pairs(v) do
			n=n+1
			t[#t+1]=tostring(k).."="..val(x,depth+1)
			if n>=10 then t[#t+1]="..." break end
		end
		table.sort(t)
		return "{"..table.concat(t,", ").."}"
	end)
	return o and s or "{table}"
end

local function fmtRet(...)
	local n=select("#",...)
	if n==0 then return "nil" end
	local out={}
	for i=1,math.min(n,4) do
		local x=select(i,...)
		out[#out+1]="r"..i.."="..val(x)
	end
	return table.concat(out," ")
end

local function field(t,k,d)
	if type(t)~="table" then return d end
	local o,v=pcall(function() return t[k] end)
	if o and v~=nil then return v end
	return d
end

local function idx(t,i)
	if type(t)~="table" then return nil end
	local o,v=pcall(function() return t[i] end)
	if o then return v end
	return nil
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

local function collectOffers()
	local d=getData()
	if not d then return {} end

	local cj=field(d,"CustomerJobs",nil)
	local offers=field(cj,"Offers",nil)
	local out={}

	for i=1,20 do
		local o=idx(offers,i)
		if o then
			local v=field(o,"Vehicle",nil)
			local veh
			if type(v)=="string" then
				veh=v
			elseif type(v)=="table" then
				veh=field(v,"Name",field(v,"Id",field(v,"VehicleId",nil)))
			end

			out[#out+1]={
				raw=o,
				id=field(o,"Id",nil),
				vehicle=veh,
			}
		end
	end

	return out
end

local function collectActiveJobs()
	local d=getData()
	if not d then return {} end

	local cj=field(d,"CustomerJobs",nil)
	local active=field(cj,"ActiveJobs",nil)
	local out={}

	for i=1,8 do
		local j=idx(active,i)
		if j then
			out[#out+1]={
				raw=j,
				id=field(j,"Id",nil),
			}
		end
	end

	return out
end

local function getActiveJob()
	local jobs=collectActiveJobs()
	if #jobs>0 then
		return jobs[1].raw,tostring(jobs[1].id)
	end
	return nil,nil
end

local function findRemote(name)
	local rem=RS:FindFirstChild("Remotes")
	local f=rem and rem:FindFirstChild("Functions")
	local e=rem and rem:FindFirstChild("Events")
	return (f and f:FindFirstChild(name)) or (e and e:FindFirstChild(name)) or RS:FindFirstChild(name,true)
end

local function ask(name,...)
	local args={...}
	local cnt=select("#",...)
	local r=findRemote(name)

	if not r then
		log("[ASK] "..name.." -> NO REMOTE")
		return nil
	end

	local function call()
		if cnt==0 then return r:InvokeServer() end
		if cnt==1 then return r:InvokeServer(args[1]) end
		if cnt==2 then return r:InvokeServer(args[1],args[2]) end
		return r:InvokeServer(args[1],args[2],args[3])
	end

	local packed={pcall(call)}
	if not packed[1] then
		log("[ASK] "..name.." -> ERR "..tostring(packed[2]))
		return nil
	end

	log("[ASK] "..name.." -> "..fmtRet(select(2,table.unpack(packed))))
	return packed[2],packed[3],packed[4]
end

local function draft(my)
	log("[DRAFT 01F] start")

	local jobs=collectActiveJobs()

	if #jobs>0 then
		log("[STEP 1] active job already exists")
		log("[JOB] "..tostring(jobs[1].id))
	else
		log("[STEP 1] read offers")

		local offers=collectOffers()
		if #offers==0 then
			log("[OFFER] none found")
			log("[DRAFT] stopping")
			return
		end

		for i,o in ipairs(offers) do
			log("[OFFER] "..i.." id="..tostring(o.id).." car="..tostring(o.vehicle or "-"))
		end

		local chosen=offers[1]
		if not chosen or not chosen.id then
			log("[OFFER] first offer has no Id")
			return
		end

		log("[PICK] first offer "..tostring(chosen.id))
		ask("AcceptCustomerJob",tostring(chosen.id))

		for i=1,50 do
			if my~=gen then return end
			local j,jid=getActiveJob()
			if jid then break end
			task.wait(TH)
		end
	end

	local job,jid=getActiveJob()

	if not jid then
		log("[DRAFT] no active job after accept")
		return
	end

	log("[STEP 2] active job "..jid)
	log("[STEP 3] PreviewJobParts")

	ask("PreviewJobParts",jid)

	log("[DRAFT] done")
	log("[NEXT] ORDER: OrderJobParts(jobId)")
end

local win=Instance.new("Frame",gui)
win.Position=UDim2.new(0,8,0,24)
win.Size=UDim2.fromOffset(320,210)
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
title.Text="JOB DRAFT 01F"
title.Position=UDim2.fromOffset(8,0)
title.Size=UDim2.fromOffset(100,26)
title.BackgroundTransparency=1
title.Font=Enum.Font.GothamBold
title.TextSize=9
title.TextXAlignment=Enum.TextXAlignment.Left
title.TextColor3=Color3.fromRGB(236,236,242)

local status=Instance.new("TextLabel",head)
status.Text="IDLE"
status.Position=UDim2.fromOffset(110,0)
status.Size=UDim2.fromOffset(160,26)
status.BackgroundTransparency=1
status.Font=Enum.Font.Code
status.TextSize=8
status.TextXAlignment=Enum.TextXAlignment.Left
status.TextColor3=Color3.fromRGB(140,140,155)

local logBox=Instance.new("TextBox",win)
logBox.Position=UDim2.fromOffset(4,32)
logBox.Size=UDim2.fromOffset(232,174)
logBox.BackgroundColor3=Color3.fromRGB(13,13,17)
logBox.BorderSizePixel=0
logBox.Font=Enum.Font.Code
logBox.TextSize=8
logBox.TextXAlignment=Enum.TextXAlignment.Left
logBox.TextYAlignment=Enum.TextYAlignment.Top
logBox.TextWrapped=true
logBox.ClearTextOnFocus=false
logBox.TextColor3=Color3.fromRGB(236,236,242)
pcall(function() logBox.MultiLine=true end)
pcall(function() logBox.ReadOnly=true end)
Instance.new("UICorner",logBox).CornerRadius=UDim.new(0,5)

local function button(text,y,color,fn)
	local b=Instance.new("TextButton",win)
	b.Text=text
	b.Position=UDim2.fromOffset(240,y)
	b.Size=UDim2.fromOffset(76,22)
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

button("START DRAFT",32,Color3.fromRGB(45,120,70),function()
	gen=gen+1
	local my=gen
	status.Text="RUNNING"
	task.spawn(function()
		local a,b=pcall(draft,my)
		if not a then log("[ERR] "..tostring(b)) end
		if my==gen then status.Text="IDLE" end
	end)
end)

button("STOP",58,Color3.fromRGB(125,38,38),function()
	gen=gen+1
	status.Text="STOPPED"
	log("[DRAFT] stopped")
end)

button("CLEAR",84,Color3.fromRGB(42,42,52),function()
	lines={}
	paint()
	status.Text="IDLE"
end)

button("COPY",110,Color3.fromRGB(90,120,255),function()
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

button("X",136,Color3.fromRGB(125,38,38),function()
	gen=gen+1
	pcall(function() gui.Parent=nil end)
	gui:Destroy()
end)

local info=Instance.new("TextLabel",win)
info.Position=UDim2.fromOffset(240,162)
info.Size=UDim2.fromOffset(76,44)
info.BackgroundTransparency=1
info.Font=Enum.Font.Code
info.TextSize=7
info.TextWrapped=true
info.TextXAlignment=Enum.TextXAlignment.Left
info.TextYAlignment=Enum.TextYAlignment.Top
info.TextColor3=Color3.fromRGB(120,120,135)
info.Text="stops after\nPREVIEW\n\nNEXT:\nORDER"

local dragging,ds,sp
head.InputBegan:Connect(function(inp)
	if inp.UserInputType~=Enum.UserInputType.MouseButton1 and inp.UserInputType~=Enum.UserInputType.Touch then return end
	dragging=true
	ds=inp.Position
	sp=win.Position
end)

UIS.InputChanged:Connect(function(mv)
	if not dragging then return end
	if mv.UserInputType~=Enum.UserInputType.MouseMovement and mv.UserInputType~=Enum.UserInputType.Touch then return end
	local d=mv.Position-ds
	win.Position=UDim2.new(sp.X.Scale,sp.X.Offset+d.X,sp.Y.Scale,sp.Y.Offset+d.Y)
end)

UIS.InputEnded:Connect(function(inp)
	if inp.UserInputType==Enum.UserInputType.MouseButton1 or inp.UserInputType==Enum.UserInputType.Touch then
		dragging=false
	end
end)

paint=function()
	local s=table.concat(lines,"\n")
	if s=="" then s="(empty)" end
	if logBox.Text~=s then logBox.Text=s end
end

log("JOB DRAFT 01F ready")
log("Flow: offers -> accept first -> wait -> preview")
log("Click START DRAFT")
boot.Visible=false

end)

if not ok then
	boot.Text="ERROR: "..tostring(err)
end

gui.Parent = playerGui