-- LocalScript
-- Location: StarterPlayer > StarterPlayerScripts
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Root GUI
local gui = Instance.new("ScreenGui")
gui.Name = "HelloGui"
gui.ResetOnSpawn = false

-- Window
local window = Instance.new("Frame")
window.Name = "Window"
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.Position = UDim2.fromScale(0.5, 0.5)
window.Size = UDim2.fromOffset(320, 180)
window.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
window.BorderSizePixel = 0
window.Parent = gui

local windowCorner = Instance.new("UICorner")
windowCorner.CornerRadius = UDim.new(0, 12)
windowCorner.Parent = window

-- "Hello" text
local helloLabel = Instance.new("TextLabel")
helloLabel.Text = "Hello"
helloLabel.Size = UDim2.new(1, 0, 0.55, 0)
helloLabel.Position = UDim2.fromScale(0, 0.1)
helloLabel.BackgroundTransparency = 1
helloLabel.Font = Enum.Font.GothamBold
helloLabel.TextSize = 34
helloLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
helloLabel.Parent = window

-- Close button
local closeButton = Instance.new("TextButton")
closeButton.Name = "CloseButton"
closeButton.Text = "Close"
closeButton.AnchorPoint = Vector2.new(0.5, 0.5)
closeButton.Position = UDim2.fromScale(0.5, 0.8)
closeButton.Size = UDim2.new(0.5, 0, 0.22, 0)
closeButton.BackgroundColor3 = Color3.fromRGB(220, 60, 60)
closeButton.TextColor3 = Color3.fromRGB(255, 255, 255)
closeButton.Font = Enum.Font.GothamBold
closeButton.TextSize = 20
closeButton.Parent = window

local buttonCorner = Instance.new("UICorner")
buttonCorner.CornerRadius = UDim.new(0, 8)
buttonCorner.Parent = closeButton

-- Close: remove the GUI, then stop this script
closeButton.MouseButton1Click:Connect(function()
	gui:Destroy()
	script.Disabled = true
end)

gui.Parent = playerGui