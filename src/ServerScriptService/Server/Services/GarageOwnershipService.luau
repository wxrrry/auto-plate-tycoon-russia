--!strict
--[[
	GarageOwnershipService: Automatically assigns a random unoccupied garage to
	each joining player, updates the exterior entrance portrait & nickname,
	spawns the player at the entrance of their garage, and releases it on leave.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local NetFolder = Shared:WaitForChild("Net")
local RemotesSchema = require(NetFolder:WaitForChild("RemotesSchema") :: ModuleScript)

local RateLimiter = require(script.Parent.Parent.Net.RateLimiter)
local RemoteRegistry = require(script.Parent.Parent.Net.RemoteRegistry)
local RussianGarageBuilder = require(script.Parent.Parent.World.RussianGarageBuilder)

local COMPUTER_DESK_LOCAL_CF = CFrame.lookAt(Vector3.new(-8.8, 3.5, 12.7), Vector3.new(-13.3, 3.5, 12.7))
local ENTRANCE_SPAWN_LOCAL_CF = CFrame.lookAt(Vector3.new(0, 3.5, 26.5), Vector3.new(0, 3.5, 0))

local GarageOwnershipService = {}

local registeredGarages: { Model } = {}
local playerToGarage: { [Player]: Model } = {}
local charConnections: { [Player]: RBXScriptConnection } = {}
local assignedListeners: { (player: Player, garage: Model) -> () } = {}
local releasedListeners: { (player: Player, garage: Model) -> () } = {}
local teleportLimiter = RateLimiter.new(1, 3.0)
local started = false

local function extractGarageNumber(garage: Model): string
	local numberPlate = garage:FindFirstChild("NumberPlate")
	if numberPlate then
		local attr = numberPlate:GetAttribute("GarageNumber")
		if typeof(attr) == "string" and #attr > 0 then
			return attr
		end
	end
	local matched = string.match(garage.Name, "Garage_(%d+)")
	return matched or garage.Name
end

local function emitAssigned(player: Player, garage: Model)
	player:SetAttribute("BoardGarage", extractGarageNumber(garage))
	for _, listener in table.clone(assignedListeners) do
		task.spawn(function()
			local ok, err = pcall(listener, player, garage)
			if not ok then
				warn(`[GarageOwnershipService] onGarageAssigned listener error: {err}`)
			end
		end)
	end
end

local function emitReleased(player: Player, garage: Model)
	player:SetAttribute("BoardGarage", nil)
	for _, listener in table.clone(releasedListeners) do
		local ok, err = pcall(listener, player, garage)
		if not ok then
			warn(`[GarageOwnershipService] onGarageReleased listener error: {err}`)
		end
	end
end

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
	character:PivotTo(garage:GetPivot():ToWorldSpace(ENTRANCE_SPAWN_LOCAL_CF))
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

	if charConnections[player] then
		charConnections[player]:Disconnect()
	end
	charConnections[player] = player.CharacterAdded:Connect(function(character: Model)
		local owned = playerToGarage[player]
		if owned then
			teleportToGarage(character, owned)
		end
	end)

	if player.Character then
		task.spawn(teleportToGarage, player.Character, chosenGarage)
	end

	emitAssigned(player, chosenGarage)
end

--- Releases the garage owned by the given player.
local function releaseGarage(player: Player)
	teleportLimiter:clearPlayer(player)
	if charConnections[player] then
		charConnections[player]:Disconnect()
		charConnections[player] = nil
	end
	local garage = playerToGarage[player]
	if garage then
		playerToGarage[player] = nil
		emitReleased(player, garage)
		RussianGarageBuilder.setOwner(garage, nil)
	end
end

--- Subscribes to garage assignment events; returns an unsubscribe function.
function GarageOwnershipService.onGarageAssigned(callback: (player: Player, garage: Model) -> ()): () -> ()
	table.insert(assignedListeners, callback)
	return function()
		local idx = table.find(assignedListeners, callback)
		if idx then
			table.remove(assignedListeners, idx)
		end
	end
end

--- Subscribes to garage release events; returns an unsubscribe function.
function GarageOwnershipService.onGarageReleased(callback: (player: Player, garage: Model) -> ()): () -> ()
	table.insert(releasedListeners, callback)
	return function()
		local idx = table.find(releasedListeners, callback)
		if idx then
			table.remove(releasedListeners, idx)
		end
	end
end

--- Returns the garage Model currently owned by the player, if any.
function GarageOwnershipService.getPlayerGarage(player: Player): Model?
	return playerToGarage[player]
end

--- Starts listening for players joining and leaving and binds TeleportToGarage RPC.
function GarageOwnershipService.start()
	if started then
		return
	end
	started = true

	RemoteRegistry.init()
	local teleportFn = RemoteRegistry.getFunction(RemotesSchema.Functions.TeleportToGarage)
	teleportFn.OnServerInvoke = function(player: Player): RemotesSchema.TeleportToGarageResult
		if not teleportLimiter:allow(player) then
			return { ok = false, error = "RateLimited" }
		end

		local ownedGarage = GarageOwnershipService.getPlayerGarage(player)
		if not ownedGarage or not ownedGarage.Parent then
			return { ok = false, error = "NoOwnedGarage" }
		end

		local character = player.Character
		if not character or not character.Parent then
			return { ok = false, error = "CharacterNotAlive" }
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local hrp = character:FindFirstChild("HumanoidRootPart")
		if not humanoid or humanoid.Health <= 0 or not hrp or not hrp:IsA("BasePart") then
			return { ok = false, error = "CharacterNotAlive" }
		end

		if humanoid.Sit then
			local seatPart = humanoid.SeatPart
			if seatPart then
				local seatWeld = seatPart:FindFirstChild("SeatWeld")
				if seatWeld and (seatWeld:IsA("JointInstance") or seatWeld:IsA("WeldConstraint")) then
					seatWeld:Destroy()
				end
			end
			for _, desc in character:GetDescendants() do
				if desc.Name == "SeatWeld" and (desc:IsA("JointInstance") or desc:IsA("WeldConstraint")) then
					desc:Destroy()
				end
			end
			humanoid.Sit = false
		end
		hrp.AssemblyLinearVelocity = Vector3.zero
		character:PivotTo(ownedGarage:GetPivot():ToWorldSpace(COMPUTER_DESK_LOCAL_CF))

		return {
			ok = true,
			garageNumber = extractGarageNumber(ownedGarage),
		}
	end

	Players.PlayerAdded:Connect(assignFreeGarage)
	Players.PlayerRemoving:Connect(releaseGarage)

	-- Handle players already present when the service starts (e.g. Studio Solo)
	for _, player in Players:GetPlayers() do
		assignFreeGarage(player)
	end
end

return GarageOwnershipService
