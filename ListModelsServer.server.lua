-- ListModelsServer.server.lua · r8 modular loader
print("[JobBot] r8 loader · ListModelsServer.server.lua")

local BASE = "https://raw.githubusercontent.com/Elnyebe/scripts/refs/heads/main/ListModelsServer.server.lua"
local moduleOrder = { "core", "ui", "server", "car", "go", "job" }

local Players = game:GetService("Players")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "RemoteJobGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 50

local boot = Instance.new("TextLabel")
boot.Position = UDim2.fromOffset(10, 10)
boot.Size = UDim2.fromOffset(520, 48)
boot.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
boot.Font = Enum.Font.Code
boot.TextSize = 11
boot.TextWrapped = true
boot.TextXAlignment = Enum.TextXAlignment.Left
boot.TextColor3 = Color3.fromRGB(255, 120, 120)
boot.Text = "BOOT..."
boot.ZIndex = 100
boot.Parent = gui

local bootOk, bootErr = pcall(function()

local old = playerGui:FindFirstChild("RemoteJobGui")
if old and old ~= gui then old:Destroy() end

local B = rawget(_G, "__JOBBOT") or {}
_G.__JOBBOT = B

B.version = "r8 modular"
B.gui = gui
B.playerGui = playerGui
B.boot = boot
B.modules = {}

local function fetch(name)
	local url = BASE .. name .. ".lua?t=" .. tostring(os.time())
	return game:HttpGet(url)
end

for _, name in ipairs(moduleOrder) do
	local src = fetch(name)
	local chunk, loadErr = loadstring(src, "@JobBot/" .. name)

	if not chunk then
		error("load " .. name .. ": " .. tostring(loadErr))
	end

	local ok, mod = pcall(chunk)
	if not ok then
		error("run " .. name .. ": " .. tostring(mod))
	end

	B.modules[name] = mod
end

for _, name in ipairs(moduleOrder) do
	local mod = B.modules[name]
	if type(mod) == "table" and type(mod.init) == "function" then
		local ok, err = pcall(mod.init)
		if not ok then
			error("init " .. name .. ": " .. tostring(err))
		end
	end
end

boot.Visible = false

task.spawn(function()
	while not gui.Parent do task.wait() end

	while gui.Parent do
		pcall(function()
			if B.ui and B.ui.refresh then B.ui.refresh() end
		end)

		if B.state and B.state.auto then
			local job = B.activeJob and B.activeJob()

			if job then
				local car = B.findCar and B.findCar(job)
				local lines = {}

				if car then
					for _, e in ipairs(B.installedParts(car)) do
						lines[#lines + 1] = e.cat
							.. " dmg=" .. tostring(B.damage(e.inst))
							.. " rust=" .. tostring(B.rust(e.inst))
					end
				else
					lines[1] = "no car"
				end

				for _, e in ipairs(B.looseList()) do
					lines[#lines + 1] = "loose " .. e.cat
						.. " dmg=" .. tostring(B.damage(e.inst))
						.. " rust=" .. tostring(B.rust(e.inst))
				end

				if B.ui and B.ui.bayBox then
					B.ui.bayBox.Text = table.concat(lines, "\n")
				end
			else
				if B.ui and B.ui.bayBox then
					B.ui.bayBox.Text = "no active job"
				end
			end

			local ok, err = pcall(function()
				if B.job and B.job.tick then B.job.tick() end
			end)

			if not ok and B.log then
				B.log("tick error: " .. tostring(err))
			end

			if B.ui and B.ui.setStatus then
				B.ui.setStatus(
					"AUTO - " .. tostring(B.state.action),
					B.state.busy and B.C.accent or B.C.ok
				)
			end
		else
			if B.ui and B.ui.setStatus then
				B.ui.setStatus("MANUAL - off", B.C.muted)
			end
		end

		task.wait(0.4)
	end
end)

end)

if not bootOk then
	boot.Text = "ERROR: " .. tostring(bootErr)
	boot.Visible = true
end

gui.Parent = playerGui