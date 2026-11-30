local ReplicatedStorage = game:GetService("ReplicatedStorage")

local allowedUserIds = {
	-- Add your Roblox UserId here if this is a group-owned experience.
}

local remote = ReplicatedStorage:FindFirstChild("ModelListRequest")
if remote and not remote:IsA("RemoteFunction") then
	error("ReplicatedStorage.ModelListRequest exists but is not a RemoteFunction")
end

if not remote then
	remote = Instance.new("RemoteFunction")
	remote.Name = "ModelListRequest"
	remote.Parent = ReplicatedStorage
end

remote.OnServerInvoke = function(player)
	local isUserCreator = game.CreatorType == Enum.CreatorType.User
		and player.UserId == game.CreatorId
	local isAllowedUser = table.find(allowedUserIds, player.UserId) ~= nil

	if not isUserCreator and not isAllowedUser then
		return nil, "Not authorized to view this list."
	end

	local modelPaths = {}
	for _, instance in ipairs(workspace:GetDescendants()) do
		if instance:IsA("Model") then
			table.insert(modelPaths, instance:GetFullName())
		end
	end

	table.sort(modelPaths)
	return modelPaths
end
