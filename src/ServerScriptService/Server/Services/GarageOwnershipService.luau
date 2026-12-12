--!strict
--[[
	GarageOwnershipService: Automatically assigns a random unoccupied garage to
	each joining player, updates the exterior entrance portrait & nickname,
	spawns the player at the entrance of their garage, and releases it on leave.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local RussianGarageBuilder = require(script.Parent.Parent.World.RussianGarageBuilder)

local GarageOwnershipService = {}

local registeredGarages: { Model } = {}
local playerToGarage: { [Player]: Model } = {}
local started = false

--- Registers a garage model as claimable by players.
function GarageOwnershipService.registerGarage(garageModel: Model)
	if not table.find(registeredGarages, garageModel) then
		garageModel:SetAttribute("OwnerUserId", 0)
		garageModel:SetAttribute("OwnerName", "")
		table.insert(registeredGarages, garageModel)
	end
end

--- Teleports the player's character cleanly in front of their owned garage entrance.
local function teleportToGarage(character: Model, garage: Model)
	local hrp = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not hrp then
		return
	end
	-- Wait one frame so Roblox's default SpawnLocation placement doesn't overwrite us
	RunService.Heartbeat:Wait()
	if not character.Parent then
		return
	end
	local spawnLocal = CFrame.lookAt(Vector3.new(0, 3.5, 22), Vector3.new(0, 3.5, 0))
	character:PivotTo(garage:GetPivot():ToWorldSpace(spawnLocal))
end

--- Picks a random unoccupied garage and assigns it to the joining player.
local function assignFreeGarage(player: Player)
	if playerToGarage[player] then
		return
	end

	local freeGarages: { Model } = {}
	for _, garage in registeredGarages do
		local currentOwner = garage:GetAttribute("OwnerUserId")
		if not currentOwner or currentOwner == 0 then
			table.insert(freeGarages, garage)
		end
	end

	if #freeGarages == 0 then
		return
	end

	local chosenGarage = freeGarages[math.random(1, #freeGarages)]
	playerToGarage[player] = chosenGarage
	RussianGarageBuilder.setOwner(chosenGarage, player)

	player.CharacterAdded:Connect(function(character: Model)
		local owned = playerToGarage[player]
		if owned then
			teleportToGarage(character, owned)
		end
	end)

	if player.Character then
		task.spawn(teleportToGarage, player.Character, chosenGarage)
	end
end

--- Releases the garage owned by the given player.
local function releaseGarage(player: Player)
	local garage = playerToGarage[player]
	if garage then
		require(script.Parent.Showroom).update(garage, nil)
		playerToGarage[player] = nil
		RussianGarageBuilder.setOwner(garage, nil)
	end
end

--- Returns the garage Model currently owned by the player, if any.
function GarageOwnershipService.getPlayerGarage(player: Player): Model?
	return playerToGarage[player]
end

--- Starts listening for players joining and leaving.
function GarageOwnershipService.start()
	if started then
		return
	end
	started = true

	Players.PlayerAdded:Connect(assignFreeGarage)
	Players.PlayerRemoving:Connect(releaseGarage)

	-- Handle players already present when the service starts (e.g. Studio Solo)
	for _, player in Players:GetPlayers() do
		assignFreeGarage(player)
	end
end

return GarageOwnershipService
