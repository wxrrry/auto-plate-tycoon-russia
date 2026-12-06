--!strict
--[[
	ProximityController: Tracks the local player's owned garage and polls
	distance to its MonitorScreen / ComputerDeskTop every 0.25s with 20/22-stud
	hysteresis matching server InputValidator.isNearOwnGarageComputer.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local NEAR_THRESHOLD_STUDS = 20
local FAR_THRESHOLD_STUDS = 22
local POLL_INTERVAL_SECONDS = 0.25

local ProximityController = {}

local localPlayer = Players.LocalPlayer
local initialized = false
local nearComputer = false
local ownedGarage: Model? = nil
local ownedGarageNumber: string? = nil

local trackedGarages: { [Model]: boolean } = {}
local connections: { RBXScriptConnection } = {}
local listeners: { (near: boolean, garageNumber: string?) -> () } = {}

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

local function getComputerTargetPosition(garage: Model): Vector3
	local target = garage:FindFirstChild("MonitorScreen") or garage:FindFirstChild("ComputerDeskTop")
	if target and target:IsA("BasePart") then
		return target.Position
	end
	return garage:GetPivot().Position
end

local function emitNearChanged()
	for _, listener in table.clone(listeners) do
		task.spawn(function()
			local ok, err = pcall(listener, nearComputer, ownedGarageNumber)
			if not ok then
				warn(`[ProximityController] onNearChanged listener error: {err}`)
			end
		end)
	end
end

local function evaluateProximity(): boolean
	local garage = ownedGarage
	local nextNear = false

	if garage and garage.Parent and garage:GetAttribute("OwnerUserId") == localPlayer.UserId then
		local character = localPlayer.Character
		if character and character.Parent then
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local hrp = character:FindFirstChild("HumanoidRootPart")
			if humanoid and humanoid.Health > 0 and hrp and hrp:IsA("BasePart") then
				local targetPos = getComputerTargetPosition(garage)
				local dist = (hrp.Position - targetPos).Magnitude
				if nearComputer then
					nextNear = dist <= FAR_THRESHOLD_STUDS
				else
					nextNear = dist <= NEAR_THRESHOLD_STUDS
				end
			end
		end
	end

	if nextNear ~= nearComputer then
		nearComputer = nextNear
		emitNearChanged()
		return true
	end
	return false
end

local function refreshOwnedGarage(garagesRoot: Instance)
	local foundGarage: Model? = nil
	local foundNum: string? = nil

	for _, child in garagesRoot:GetChildren() do
		if child:IsA("Model") and string.match(child.Name, "^Garage_%d+$") then
			if child:GetAttribute("OwnerUserId") == localPlayer.UserId then
				foundGarage = child
				foundNum = extractGarageNumber(child)
				break
			end
		end
	end

	if foundGarage ~= ownedGarage or foundNum ~= ownedGarageNumber then
		ownedGarage = foundGarage
		ownedGarageNumber = foundNum
		local emitted = evaluateProximity()
		if not emitted then
			emitNearChanged()
		end
	end
end

local function trackGarageModel(garage: Model, garagesRoot: Instance)
	if trackedGarages[garage] or not string.match(garage.Name, "^Garage_%d+$") then
		return
	end
	trackedGarages[garage] = true

	table.insert(
		connections,
		garage:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			refreshOwnedGarage(garagesRoot)
		end)
	)
end

--- Starts non-blocking garage discovery and 0.25s proximity polling.
function ProximityController.init()
	if initialized then
		return
	end
	initialized = true

	task.spawn(function()
		local coopFolder = Workspace:WaitForChild("GarageCooperative", 30)
		if not coopFolder then
			warn("[ProximityController] Workspace.GarageCooperative not found within 30s.")
			return
		end

		for _, child in coopFolder:GetChildren() do
			if child:IsA("Model") then
				trackGarageModel(child, coopFolder)
			end
		end
		refreshOwnedGarage(coopFolder)

		table.insert(
			connections,
			coopFolder.ChildAdded:Connect(function(child: Instance)
				if child:IsA("Model") then
					trackGarageModel(child, coopFolder)
					refreshOwnedGarage(coopFolder)
				end
			end)
		)
	end)

	task.spawn(function()
		while initialized do
			evaluateProximity()
			task.wait(POLL_INTERVAL_SECONDS)
		end
	end)
end

--- Synchronously re-evaluates proximity to the owned computer and returns nearComputer.
function ProximityController.refresh(): boolean
	evaluateProximity()
	return nearComputer
end

--- Returns true when the player is within the garage computer radius (20/22-stud hysteresis).
function ProximityController.isNearComputer(): boolean
	return nearComputer
end

--- Returns the owned garage number string (e.g. "47"), if assigned.
function ProximityController.getGarageNumber(): string?
	return ownedGarageNumber
end

--- Returns the owned garage Model, if assigned.
function ProximityController.getGarageModel(): Model?
	return ownedGarage
end

--- Subscribes to near/far transitions and garage number updates; returns an unsubscribe callback.
function ProximityController.onNearChanged(listener: (near: boolean, garageNumber: string?) -> ()): () -> ()
	table.insert(listeners, listener)
	return function()
		local idx = table.find(listeners, listener)
		if idx then
			table.remove(listeners, idx)
		end
	end
end

return ProximityController
