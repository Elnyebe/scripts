-- Job Sniper
print("[Sniper] loaded")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local WINDOW_WIDTH = 340
local WINDOW_HEIGHT = 460
local PILL_WIDTH = 190
local PILL_HEIGHT = 46
local MAX_JOBS = 120
local ACCEPT_COOLDOWN = 0.8

local COLORS = {
	accent = Color3.fromRGB(90, 120, 255),
	accentHover = Color3.fromRGB(110, 140, 255),
	windowTop = Color3.fromRGB(34, 34, 40),
	windowBottom = Color3.fromRGB(20, 20, 24),
	text = Color3.fromRGB(240, 240, 245),
	muted = Color3.fromRGB(150, 150, 162),
	surface = Color3.fromRGB(42, 42, 50),
	surfaceHover = Color3.fromRGB(58, 58, 70),
	list = Color3.fromRGB(30, 30, 36),
	danger = Color3.fromRGB(220, 60, 60),
	live = Color3.fromRGB(90, 220, 130),
	alert = Color3.fromRGB(255, 200, 90),
}

-- UUID detection
local UUID_PATTERN = "%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x"
local UUID_EXACT = "^" .. UUID_PATTERN .. "$"

local NAME_KEYS = { "name", "car", "carname", "model", "title", "label", "customer", "customername" }
local PRICE_KEYS = { "price", "value", "reward", "payout", "amount", "money", "cash" }
local RARITY_KEYS = { "rarity", "tier", "class", "grade" }

local function isUuid(value)
	return type(value) == "string" and value:match(UUID_EXACT) ~= nil
end

local function extractUuids(text)
	local found = {}
	for uuid in text:gmatch(UUID_PATTERN) do
		found[#found + 1] = uuid
	end
	return found
end

local function pickField(tbl, keys)
	for _, wanted in ipairs(keys) do
		for key, value in pairs(tbl) do
			if type(key) == "string" and key:lower() == wanted then
				if type(value) == "string" or type(value) == "number" then
					return value
				end
			end
		end
	end
	return nil
end

local function formatPrice(value)
	local n = math.floor(tonumber(value) or 0)
	local s = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (s:gsub("^,", ""))
end

-- Replace any previous copy
local existing = playerGui:FindFirstChild("JobSniperGui")
if existing then
	existing:Destroy()
end

local gui = Instance.new("ScreenGui")
gui.Name = "JobSniperGui"
gui.ResetOnSpawn = false

-- Window
local window = Instance.new("Frame")
window.Name = "Window"
window.Position = UDim2.new(0.5, -WINDOW_WIDTH / 2, 0.5, -WINDOW_HEIGHT / 2)
window.Size = UDim2.fromOffset(WINDOW_WIDTH, WINDOW_HEIGHT)
window.BackgroundColor3 = COLORS.windowBottom
window.BorderSizePixel = 0
window.Parent = gui

local windowCorner = Instance.new("UICorner")
windowCorner.CornerRadius = UDim.new(0, 14)
windowCorner.Parent = window

local windowGradient = Instance.new("UIGradient")
windowGradient.Color = ColorSequence.new(COLORS.windowTop, COLORS.windowBottom)
windowGradient.Rotation = 90
windowGradient.Parent = window

local windowStroke = Instance.new("UIStroke")
windowStroke.Color = Color3.fromRGB(70, 70, 82)
windowStroke.Thickness = 1
windowStroke.Transparency = 0.4
windowStroke.Parent = window

-- Header
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 50)
header.BackgroundTransparency = 1
header.Active = true
header.Parent = window

local title = Instance.new("TextLabel")
title.Text = "Job Sniper"
title.Position = UDim2.fromOffset(14, 6)
title.Size = UDim2.new(0, 210, 0, 20)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 16
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = COLORS.text
title.Parent = header

local subtitle = Instance.new("TextLabel")
subtitle.Text = "Watching remote traffic…"
subtitle.Position = UDim2.fromOffset(14, 26)
subtitle.Size = UDim2.new(0, 220, 0, 14)
subtitle.BackgroundTransparency = 1
subtitle.Font = Enum.Font.Gotham
subtitle.TextSize = 11
subtitle.TextXAlignment = Enum.TextXAlignment.Left
subtitle.TextColor3 = COLORS.muted
subtitle.Parent = header

local copyButton = Instance.new("TextButton")
copyButton.Name = "CopyButton"
copyButton.Text = "Copy"
copyButton.Position = UDim2.fromOffset(WINDOW_WIDTH - 88, 13)
copyButton.Size = UDim2.fromOffset(24, 24)
copyButton.BackgroundColor3 = COLORS.surface
copyButton.BorderSizePixel = 0
copyButton.AutoButtonColor = false
copyButton.Font = Enum.Font.GothamBold
copyButton.TextSize = 8
copyButton.TextColor3 = COLORS.muted
copyButton.Parent = header

local copyCorner = Instance.new("UICorner")
copyCorner.CornerRadius = UDim.new(0, 7)
copyCorner.Parent = copyButton

local minimizeButton = Instance.new("TextButton")
minimizeButton.Name = "MinimizeButton"
minimizeButton.Text = "—"
minimizeButton.Position = UDim2.fromOffset(WINDOW_WIDTH - 60, 13)
minimizeButton.Size = UDim2.fromOffset(24, 24)
minimizeButton.BackgroundColor3 = COLORS.surface
minimizeButton.BorderSizePixel = 0
minimizeButton.AutoButtonColor = false
minimizeButton.Font = Enum.Font.GothamBold
minimizeButton.TextSize = 14
minimizeButton.TextColor3 = COLORS.muted
minimizeButton.Parent = header

local minimizeCorner = Instance.new("UICorner")
minimizeCorner.CornerRadius = UDim.new(0, 7)
minimizeCorner.Parent = minimizeButton

local closeButton = Instance.new("TextButton")
closeButton.Name = "CloseButton"
closeButton.Text = "✕"
closeButton.Position = UDim2.fromOffset(WINDOW_WIDTH - 32, 13)
closeButton.Size = UDim2.fromOffset(24, 24)
closeButton.BackgroundColor3 = COLORS.surface
closeButton.BorderSizePixel = 0
closeButton.AutoButtonColor = false
closeButton.Font = Enum.Font.GothamBold
closeButton.TextSize = 12
closeButton.TextColor3 = COLORS.muted
closeButton.Parent = header

local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 7)
closeCorner.Parent = closeButton

-- Controls
local autoButton = Instance.new("TextButton")
autoButton.Name = "AutoButton"
autoButton.Text = "Auto: OFF"
autoButton.Position = UDim2.fromOffset(10, 54)
autoButton.Size = UDim2.fromOffset(70, 26)
autoButton.BackgroundColor3 = COLORS.surface
autoButton.BorderSizePixel = 0
autoButton.AutoButtonColor = false
autoButton.Font = Enum.Font.GothamBold
autoButton.TextSize = 11
autoButton.TextColor3 = COLORS.text
autoButton.Parent = window

local autoCorner = Instance.new("UICorner")
autoCorner.CornerRadius = UDim.new(0, 7)
autoCorner.Parent = autoButton

local priceBox = Instance.new("TextBox")
priceBox.Name = "PriceBox"
priceBox.Text = ""
priceBox.PlaceholderText = "Min $"
priceBox.PlaceholderColor3 = COLORS.muted
priceBox.Position = UDim2.fromOffset(86, 54)
priceBox.Size = UDim2.fromOffset(76, 26)
priceBox.BackgroundColor3 = COLORS.list
priceBox.BorderSizePixel = 0
priceBox.ClearTextOnFocus = false
priceBox.Font = Enum.Font.Gotham
priceBox.TextSize = 12
priceBox.TextXAlignment = Enum.TextXAlignment.Left
priceBox.TextColor3 = COLORS.text
priceBox.Parent = window

local priceCorner = Instance.new("UICorner")
priceCorner.CornerRadius = UDim.new(0, 7)
priceCorner.Parent = priceBox

local pricePad = Instance.new("UIPadding")
pricePad.PaddingLeft = UDim.new(0, 8)
pricePad.PaddingRight = UDim.new(0, 8)
pricePad.Parent = priceBox

local keywordBox = Instance.new("TextBox")
keywordBox.Name = "KeywordBox"
keywordBox.Text = ""
keywordBox.PlaceholderText = "Car / rarity"
keywordBox.PlaceholderColor3 = COLORS.muted
keywordBox.Position = UDim2.fromOffset(168, 54)
keywordBox.Size = UDim2.fromOffset(162, 26)
keywordBox.BackgroundColor3 = COLORS.list
keywordBox.BorderSizePixel = 0
keywordBox.ClearTextOnFocus = false
keywordBox.Font = Enum.Font.Gotham
keywordBox.TextSize = 12
keywordBox.TextXAlignment = Enum.TextXAlignment.Left
keywordBox.TextColor3 = COLORS.text
keywordBox.Parent = window

local keywordCorner = Instance.new("UICorner")
keywordCorner.CornerRadius = UDim.new(0, 7)
keywordCorner.Parent = keywordBox

local keywordPad = Instance.new("UIPadding")
keywordPad.PaddingLeft = UDim.new(0, 8)
keywordPad.PaddingRight = UDim.new(0, 8)
keywordPad.Parent = keywordBox

-- List
local list = Instance.new("ScrollingFrame")
list.Name = "List"
list.Position = UDim2.fromOffset(10, 88)
list.Size = UDim2.new(1, -20, 1, -126)
list.BackgroundColor3 = COLORS.list
list.BorderSizePixel = 0
list.ScrollBarThickness = 3
list.ScrollBarImageColor3 = Color3.fromRGB(90, 90, 105)
list.CanvasSize = UDim2.new()
list.Parent = window

local listCorner = Instance.new("UICorner")
listCorner.CornerRadius = UDim.new(0, 10)
listCorner.Parent = list

local listPadding = Instance.new("UIPadding")
listPadding.PaddingTop = UDim.new(0, 5)
listPadding.PaddingBottom = UDim.new(0, 5)
listPadding.PaddingLeft = UDim.new(0, 5)
listPadding.PaddingRight = UDim.new(0, 5)
listPadding.Parent = list

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 3)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = list

listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	list.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y + 10)
end)

-- Status
local statusLabel = Instance.new("TextLabel")
statusLabel.Name = "Status"
statusLabel.Text = "Watching remote traffic for jobs…"
statusLabel.Position = UDim2.new(0, 10, 1, -32)
statusLabel.Size = UDim2.new(1, -20, 0, 24)
statusLabel.BackgroundColor3 = COLORS.surface
statusLabel.BackgroundTransparency = 0.35
statusLabel.BorderSizePixel = 0
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 11
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
statusLabel.TextColor3 = COLORS.muted
statusLabel.Parent = window

local statusCorner = Instance.new("UICorner")
statusCorner.CornerRadius = UDim.new(0, 8)
statusCorner.Parent = statusLabel

local statusPad = Instance.new("UIPadding")
statusPad.PaddingLeft = UDim.new(0, 10)
statusPad.PaddingRight = UDim.new(0, 10)
statusPad.Parent = statusLabel

-- Pill
local pill = Instance.new("Frame")
pill.Name = "Minimized"
pill.Position = window.Position
pill.Size = UDim2.fromOffset(PILL_WIDTH, PILL_HEIGHT)
pill.BackgroundColor3 = COLORS.windowBottom
pill.BorderSizePixel = 0
pill.Active = true
pill.Visible = false
pill.Parent = gui

local pillCorner = Instance.new("UICorner")
pillCorner.CornerRadius = UDim.new(0, 12)
pillCorner.Parent = pill

local pillGradient = Instance.new("UIGradient")
pillGradient.Color = ColorSequence.new(COLORS.windowTop, COLORS.windowBottom)
pillGradient.Rotation = 90
pillGradient.Parent = pill

local pillStroke = Instance.new("UIStroke")
pillStroke.Color = Color3.fromRGB(70, 70, 82)
pillStroke.Thickness = 1
pillStroke.Transparency = 0.4
pillStroke.Parent = pill

local pillDot = Instance.new("Frame")
pillDot.Position = UDim2.fromOffset(14, 18)
pillDot.Size = UDim2.fromOffset(10, 10)
pillDot.BackgroundColor3 = COLORS.live
pillDot.BorderSizePixel = 0
pillDot.Parent = pill

local pillDotCorner = Instance.new("UICorner")
pillDotCorner.CornerRadius = UDim.new(1, 0)
pillDotCorner.Parent = pillDot

local pillTitle = Instance.new("TextLabel")
pillTitle.Text = "Job Sniper"
pillTitle.Position = UDim2.fromOffset(32, 8)
pillTitle.Size = UDim2.new(0, 100, 0, 16)
pillTitle.BackgroundTransparency = 1
pillTitle.Font = Enum.Font.GothamBold
pillTitle.TextSize = 13
pillTitle.TextXAlignment = Enum.TextXAlignment.Left
pillTitle.TextColor3 = COLORS.text
pillTitle.Parent = pill

local pillCount = Instance.new("TextLabel")
pillCount.Text = "0 jobs"
pillCount.Position = UDim2.fromOffset(32, 24)
pillCount.Size = UDim2.new(0, 100, 0, 14)
pillCount.BackgroundTransparency = 1
pillCount.Font = Enum.Font.Gotham
pillCount.TextSize = 11
pillCount.TextXAlignment = Enum.TextXAlignment.Left
pillCount.TextColor3 = COLORS.muted
pillCount.Parent = pill

local openButton = Instance.new("TextButton")
openButton.Name = "OpenButton"
openButton.Text = "Open"
openButton.Position = UDim2.fromOffset(PILL_WIDTH - 46, 13)
openButton.Size = UDim2.fromOffset(34, 20)
openButton.BackgroundColor3 = COLORS.accent
openButton.BorderSizePixel = 0
openButton.AutoButtonColor = false
openButton.Font = Enum.Font.GothamBold
openButton.TextSize = 10
openButton.TextColor3 = Color3.fromRGB(255, 255, 255)
openButton.Parent = pill

local openCorner = Instance.new("UICorner")
openCorner.CornerRadius = UDim.new(0, 6)
openCorner.Parent = openButton

-- State
local jobs = {}
local jobIndex = {}
local autoAccept = false
local minPrice = 0
local keyword = ""
local lastAccept = 0
local consecutiveFailures = 0
local minimized = false
local unreadJobs = 0
local running = true
local acceptRemote = nil
local watchedEvents = {}

local acceptJob
local tryAutoAccept

-- Functions
local function setStatus(text, color)
	statusLabel.Text = text
	statusLabel.TextColor3 = color or COLORS.muted
end

local function updateHeader()
	local n = #jobs
	local accepted = 0
	for _, job in ipairs(jobs) do
		if job.status == "accepted" then
			accepted += 1
		end
	end

	subtitle.Text = n .. (n == 1 and " job" or " jobs")
		.. (accepted > 0 and (" · " .. accepted .. " accepted") or "")
		.. " · Auto " .. (autoAccept and "ON" or "OFF")

	if unreadJobs > 0 then
		pillCount.Text = unreadJobs .. " new"
		pillDot.BackgroundColor3 = COLORS.alert
	else
		pillCount.Text = n .. (n == 1 and " job" or " jobs")
		pillDot.BackgroundColor3 = COLORS.live
	end
end

local function updateAutoButton()
	if autoAccept then
		autoButton.Text = "Auto: ON"
		autoButton.BackgroundColor3 = COLORS.accent
		autoButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	else
		autoButton.Text = "Auto: OFF"
		autoButton.BackgroundColor3 = COLORS.surface
		autoButton.TextColor3 = COLORS.text
	end
	updateHeader()
end

local function setMinimized(value)
	minimized = value

	if value then
		pill.Position = window.Position
		pill.Visible = true
		window.Visible = false
	else
		window.Position = pill.Position
		window.Visible = true
		pill.Visible = false
		unreadJobs = 0
		updateHeader()
	end
end

local function passesFilter(job)
	if job.price < minPrice then
		return false
	end
	if keyword ~= "" then
		local haystack = (job.name .. " " .. job.rarity):lower()
		if not haystack:find(keyword, 1, true) then
			return false
		end
	end
	return true
end

local function statusSuffix(job)
	if job.status == "sending" then
		return "  ·  sending…"
	elseif job.status == "accepted" then
		return "  ·  ✓ accepted"
	elseif job.status == "failed" then
		return "  ·  ✕ " .. (job.reason or "failed")
	end
	return ""
end

local function rowColors(job)
	if job.status == "accepted" then
		return COLORS.live, 0.82
	elseif job.status == "failed" then
		return COLORS.danger, 0.82
	elseif job.status == "sending" then
		return COLORS.accent, 0.65
	end
	return COLORS.surface, 0.15
end

local function rebuildRows()
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("TextButton") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	if #jobs == 0 then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, 0, 0, 100)
		empty.BackgroundTransparency = 1
		empty.Font = Enum.Font.Gotham
		empty.TextSize = 12
		empty.TextColor3 = COLORS.muted
		empty.TextWrapped = true
		empty.TextYAlignment = Enum.TextYAlignment.Center
		empty.Text = "No jobs discovered yet.\n\nOpen the job board in-game once — the sniper watches every remote for UUIDs."
		empty.Parent = list
		return
	end

	for index, job in ipairs(jobs) do
		local row = Instance.new("TextButton")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, 0, 0, 32)
		row.BorderSizePixel = 0
		row.AutoButtonColor = false
		row.Text = ""
		row.Parent = list

		local background, transparency = rowColors(job)
		row.BackgroundColor3 = background
		row.BackgroundTransparency = transparency

		local rowCorner = Instance.new("UICorner")
		rowCorner.CornerRadius = UDim.new(0, 7)
		rowCorner.Parent = row

		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 9)
		pad.PaddingRight = UDim.new(0, 9)
		pad.Parent = row

		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.Gotham
		label.TextSize = 12
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.TextColor3 = (job.status == "failed") and Color3.fromRGB(255, 200, 200)
			or (job.status == "accepted") and Color3.fromRGB(210, 255, 225)
			or COLORS.text
		label.Text = job.name
			.. (job.rarity ~= "" and ("  ·  " .. job.rarity) or "")
			.. "  ·  $" .. formatPrice(job.price)
			.. statusSuffix(job)
		label.Parent = row

		if job.status == "pending" then
			row.MouseEnter:Connect(function()
				row.BackgroundColor3 = COLORS.surfaceHover
				row.BackgroundTransparency = 0
			end)
			row.MouseLeave:Connect(function()
				row.BackgroundColor3 = COLORS.surface
				row.BackgroundTransparency = 0.15
			end)
			row.MouseButton1Click:Connect(function()
				acceptJob(job)
			end)
		end
	end
end

local function addJobFrom(uuid, record, source)
	local name, price, rarity = "?", 0, ""
	if type(record) == "table" then
		local n = pickField(record, NAME_KEYS)
		if n then
			name = tostring(n)
		end
		local p = pickField(record, PRICE_KEYS)
		if p then
			price = tonumber(p) or 0
		end
		local r = pickField(record, RARITY_KEYS)
		if r then
			rarity = tostring(r)
		end
	end

	local existingJob = jobIndex[uuid]
	if existingJob then
		local changed = false
		if existingJob.name == "?" and name ~= "?" then
			existingJob.name = name
			changed = true
		end
		if existingJob.price == 0 and price > 0 then
			existingJob.price = price
			changed = true
		end
		if existingJob.rarity == "" and rarity ~= "" then
			existingJob.rarity = rarity
			changed = true
		end
		if changed then
			rebuildRows()
		end
		return
	end

	local job = {
		uuid = uuid,
		name = name,
		price = price,
		rarity = rarity,
		source = source or "?",
		status = "pending",
		time = os.date("%H:%M:%S"),
	}

	jobIndex[uuid] = job
	table.insert(jobs, 1, job)

	while #jobs > MAX_JOBS do
		local removed = table.remove(jobs)
		if removed then
			jobIndex[removed.uuid] = nil
		end
	end

	if minimized then
		unreadJobs += 1
	end

	rebuildRows()
	updateHeader()
	tryAutoAccept()
end

local function scanForJobs(value, source, depth, record)
	if depth > 8 then
		return
	end

	local valueType = type(value)

	if valueType == "string" then
		for _, uuid in ipairs(extractUuids(value)) do
			addJobFrom(uuid, record, source)
		end
		return
	elseif valueType ~= "table" then
		return
	end

	local directUuid = nil
	for key, field in pairs(value) do
		if isUuid(field) then
			directUuid = field
			break
		end
		if isUuid(key) then
			directUuid = key
			break
		end
	end

	if directUuid then
		addJobFrom(directUuid, value, source)
	end

	for _, field in pairs(value) do
		if type(field) == "table" then
			scanForJobs(field, source, depth + 1, value)
		elseif type(field) == "string" then
			for _, uuid in ipairs(extractUuids(field)) do
				addJobFrom(uuid, value, source)
			end
		end
	end
end

acceptJob = function(job)
	if not job or job.status == "sending" or job.status == "accepted" then
		return
	end

	if not acceptRemote then
		setStatus("AcceptCustomerJob not found.", COLORS.danger)
		return
	end

	job.status = "sending"
	rebuildRows()
	setStatus("Accepting " .. job.name .. "…", COLORS.accent)

	task.spawn(function()
		local ok, result = pcall(function()
			return { acceptRemote:InvokeServer(job.uuid) }
		end)

		if not ok then
			job.status = "failed"
			job.reason = "invoke error"
			consecutiveFailures += 1
			setStatus("Invoke failed: " .. tostring(result), COLORS.danger)
		else
			local success = result[1] == true
			local reason = result[2]

			if success then
				job.status = "accepted"
				job.reason = nil
				consecutiveFailures = 0
				setStatus("Accepted " .. job.name .. " ($" .. formatPrice(job.price) .. ").", COLORS.live)
			else
				job.status = "failed"
				job.reason = type(reason) == "string" and reason or "rejected"
				consecutiveFailures += 1
				setStatus("Rejected: " .. job.reason, COLORS.danger)
			end
		end

		lastAccept = os.clock()

		if consecutiveFailures >= 3 and autoAccept then
			autoAccept = false
			updateAutoButton()
			setStatus("Auto-accept paused after 3 failures.", COLORS.alert)
		end

		rebuildRows()
		updateHeader()
	end)
end

tryAutoAccept = function()
	if not autoAccept or not acceptRemote then
		return
	end

	if os.clock() - lastAccept < ACCEPT_COOLDOWN then
		return
	end

	for _, job in ipairs(jobs) do
		if job.status == "pending" and passesFilter(job) then
			acceptJob(job)
			return
		end
	end
end

local function resolveAcceptRemote()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local functions = remotes and remotes:FindFirstChild("Functions")
	local remote = functions and functions:FindFirstChild("AcceptCustomerJob")
	if remote and remote:IsA("RemoteFunction") then
		acceptRemote = remote
		return true
	end
	return false
end

local function watchRemoteEvent(object)
	if watchedEvents[object] then
		return
	end
	if not (object:IsA("RemoteEvent") or object:IsA("UnreliableRemoteEvent")) then
		return
	end

	watchedEvents[object] = true
	object.OnClientEvent:Connect(function(...)
		for i = 1, select("#", ...) do
			pcall(scanForJobs, select(i, ...), object:GetFullName(), 0)
		end
	end)
end

-- Copy overlay fallback
local function showTextOverlay(text)
	local overlay = Instance.new("Frame")
	overlay.Name = "CopyOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0.2
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 20
	overlay.Parent = window

	local box = Instance.new("TextBox")
	box.Position = UDim2.fromOffset(10, 10)
	box.Size = UDim2.new(1, -20, 1, -74)
	box.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
	box.BorderSizePixel = 0
	box.TextColor3 = COLORS.text
	box.Font = Enum.Font.Code
	box.TextSize = 10
	box.TextWrapped = true
	box.MultiLine = true
	box.ClearTextOnFocus = false
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextYAlignment = Enum.TextYAlignment.Top
	box.Text = text
	box.ZIndex = 21
	box.Parent = overlay

	local boxCorner = Instance.new("UICorner")
	boxCorner.CornerRadius = UDim.new(0, 8)
	boxCorner.Parent = box

	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(0.5, 0, 1, -26)
	close.Size = UDim2.new(0.4, 0, 0, 26)
	close.BackgroundColor3 = COLORS.surface
	close.BorderSizePixel = 0
	close.AutoButtonColor = false
	close.Font = Enum.Font.GothamBold
	close.TextSize = 12
	close.TextColor3 = COLORS.text
	close.Text = "Close"
	close.ZIndex = 21
	close.Parent = overlay

	local closeCorner = Instance.new("UICorner")
	closeCorner.CornerRadius = UDim.new(0, 7)
	closeCorner.Parent = close

	close.MouseButton1Click:Connect(function()
		overlay:Destroy()
	end)
end

local function copyText(text, button, defaultLabel)
	local ok = pcall(function()
		setclipboard(text)
	end)

	if ok then
		button.Text = "✓"
		task.delay(1.2, function()
			button.Text = defaultLabel
		end)
	else
		showTextOverlay(text)
	end
end

-- Dragging
local dragTarget = nil
local dragStartPos = nil
local dragStartInputPos = nil

local function beginDrag(input, target)
	dragTarget = target
	dragStartPos = target.Position
	dragStartInputPos = input.Position

	input.Changed:Connect(function()
		if input.UserInputState == Enum.UserInputState.End and dragTarget == target then
			dragTarget = nil
		end
	end)
end

header.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		beginDrag(input, window)
	end
end)

pill.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		beginDrag(input, pill)
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if not dragTarget then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.MouseMovement
		and input.UserInputType ~= Enum.UserInputType.Touch then
		return
	end

	local delta = input.Position - dragStartInputPos
	dragTarget.Position = UDim2.new(
		dragStartPos.X.Scale,
		dragStartPos.X.Offset + delta.X,
		dragStartPos.Y.Scale,
		dragStartPos.Y.Offset + delta.Y
	)
end)

-- Hover styles
local function addHover(button, normal, hover, normalText, hoverText)
	button.MouseEnter:Connect(function()
		button.BackgroundColor3 = hover
		if hoverText then
			button.TextColor3 = hoverText
		end
	end)
	button.MouseLeave:Connect(function()
		button.BackgroundColor3 = normal
		if normalText then
			button.TextColor3 = normalText
		end
	end)
end

addHover(copyButton, COLORS.surface, COLORS.surfaceHover, COLORS.muted, COLORS.text)
addHover(minimizeButton, COLORS.surface, COLORS.surfaceHover, COLORS.muted, COLORS.text)
addHover(closeButton, COLORS.surface, COLORS.danger, COLORS.muted, Color3.fromRGB(255, 255, 255))
addHover(openButton, COLORS.accent, COLORS.accentHover)

-- Events
autoButton.MouseButton1Click:Connect(function()
	autoAccept = not autoAccept
	consecutiveFailures = 0
	updateAutoButton()

	if autoAccept then
		setStatus("Auto-accept ON — watching for matches.", COLORS.accent)
		tryAutoAccept()
	else
		setStatus("Auto-accept OFF.")
	end
end)

priceBox:GetPropertyChangedSignal("Text"):Connect(function()
	local cleaned = priceBox.Text:gsub("[^%d%.]", "")
	minPrice = tonumber(cleaned) or 0
	tryAutoAccept()
end)

keywordBox:GetPropertyChangedSignal("Text"):Connect(function()
	keyword = (keywordBox.Text:gsub("^%s+", ""):gsub("%s+$", "")):lower()
	tryAutoAccept()
end)

minimizeButton.MouseButton1Click:Connect(function()
	setMinimized(true)
end)

openButton.MouseButton1Click:Connect(function()
	setMinimized(false)
end)

closeButton.MouseButton1Click:Connect(function()
	running = false
	gui:Destroy()
	pcall(function()
		script:Disable()
	end)
end)

copyButton.MouseButton1Click:Connect(function()
	if #jobs == 0 then
		return
	end

	local lines = {}
	for _, job in ipairs(jobs) do
		table.insert(lines, table.concat({
			job.name,
			"$" .. formatPrice(job.price),
			job.rarity ~= "" and job.rarity or "-",
			job.uuid,
			job.status,
			job.source,
		}, " | "))
	end

	copyText(table.concat(lines, "\n"), copyButton, "Copy")
end)

-- Initial state
updateAutoButton()
rebuildRows()
updateHeader()

if not resolveAcceptRemote() then
	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
		local functions = remotes and remotes:WaitForChild("Functions", 30)
		local remote = functions and functions:WaitForChild("AcceptCustomerJob", 30)
		if remote and remote:IsA("RemoteFunction") then
			acceptRemote = remote
			setStatus("AcceptCustomerJob ready.")
		else
			setStatus("AcceptCustomerJob not found.", COLORS.danger)
		end
	end)
end

-- Watch all remote events for job payloads
for _, object in ipairs(ReplicatedStorage:GetDescendants()) do
	pcall(watchRemoteEvent, object)
end

ReplicatedStorage.DescendantAdded:Connect(function(object)
	pcall(watchRemoteEvent, object)
end)

-- Watch all RemoteFunction calls + results
task.spawn(function()
	if not (hookmetamethod and getnamecallmethod) then
		warn("[Sniper] namecall hook unavailable")
		return
	end

	local ok = pcall(function()
		local old
		old = hookmetamethod(game, "__namecall", function(self, ...)
			local method = getnamecallmethod()

			if method == "InvokeServer"
				and typeof(self) == "Instance"
				and self.ClassName == "RemoteFunction" then
				local args = { ... }
				local results = { old(self, ...) }
				local source = self:GetFullName()

				pcall(scanForJobs, args, source, 0)
				pcall(scanForJobs, results, source, 0)

				return table.unpack(results)
			end

			return old(self, ...)
		end)
	end)

	if ok then
		print("[Sniper] invoke hook ready")
	else
		warn("[Sniper] invoke hook failed")
	end
end)

-- Auto-accept retry loop
task.spawn(function()
	while running do
		task.wait(0.25)
		if acceptRemote then
			tryAutoAccept()
		end
	end
end)

gui.Parent = playerGui