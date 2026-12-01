-- go.lua · travel tab
local B = _G.__JOBBOT
if not B then error("go.lua must be loaded by main.lua") end

local Go = {}
B.go = Go

function Go.init()
	local ui = B.ui
	if not ui then return end

	local tab = ui.tabs.GO
	local C = B.C
	local R = B.R

	local info = Instance.new("TextLabel")
	info.Text = "TravelToLocation"
	info.Position = UDim2.fromOffset(8, 144)
	info.Size = UDim2.fromOffset(636, 48)
	info.BackgroundTransparency = 1
	info.Font = Enum.Font.Code
	info.TextSize = 10
	info.TextXAlignment = Enum.TextXAlignment.Left
	info.TextWrapped = true
	info.TextColor3 = C.muted
	info.Parent = tab

	local places = {
		"YourGarage",
		"PartsStore",
		"PerformanceShop",
		"PaintShop",
		"WheelStore",
		"Auctions",
		"Dealership",
		"Junkyard",
		"DragStrip",
		"HighBuyer",
	}

	local function travel(name)
		if name == "" then return end

		local ok, a = pcall(function()
			if R.Travel then return R.Travel:InvokeServer(name) end
			return "missing remote"
		end)

		info.Text = name .. " -> " .. tostring(a)
	end

	for i, name in ipairs(places) do
		local col = (i - 1) % 4
		local row = math.floor((i - 1) / 4)

		local b = ui.btn(
			name,
			tab,
			8 + col * 160,
			8 + row * 32,
			152,
			26,
			C.surf
		)

		b.MouseButton1Click:Connect(function()
			travel(name)
		end)
	end

	local custom = ui.inputBox(tab, 8, 112, 560, 24, "custom location")

	ui.btn("Go", tab, 574, 112, 64, 24, C.accent).MouseButton1Click:Connect(function()
		travel(custom.Text)
	end)
end

return Go