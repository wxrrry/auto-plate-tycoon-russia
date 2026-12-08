--!strict
--[[
	PlateRollService: Server-authoritative manual & automated plate rolling
	(supporting multi-roll batches and new-drop auto-sell filtering), idempotent
	request deduplication, rate limiting, garage/computer proximity verification,
	atomic balance deduction + item issuance, and state sync.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local NetFolder = Shared:WaitForChild("Net")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local BasementConfig = require(ConfigFolder:WaitForChild("BasementConfig") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local LevelConfig = require(ConfigFolder:WaitForChild("LevelConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)
local RemotesSchema = require(NetFolder:WaitForChild("RemotesSchema") :: ModuleScript)

local ServerFolder = script.Parent.Parent
local NetServerFolder = ServerFolder:WaitForChild("Net")
local ServicesFolder = ServerFolder:WaitForChild("Services")

local RemoteRegistry = require(NetServerFolder:WaitForChild("RemoteRegistry") :: ModuleScript)
local RateLimiter = require(NetServerFolder:WaitForChild("RateLimiter") :: ModuleScript)
local InputValidator = require(NetServerFolder:WaitForChild("InputValidator") :: ModuleScript)

local PlayerDataService = require(ServicesFolder:WaitForChild("PlayerDataService") :: ModuleScript)
local EconomyService = require(ServicesFolder:WaitForChild("EconomyService") :: ModuleScript)
local GarageOwnershipService = require(ServicesFolder:WaitForChild("GarageOwnershipService") :: ModuleScript)
local PlateGenerator = require(ServicesFolder:WaitForChild("PlateGenerator") :: ModuleScript)

export type PlayerProfile = GameTypes.PlayerProfile
export type PlateRecord = GameTypes.PlateRecord

export type AutoSoldItem = {
	plate: PlateRecord,
	soldPrice: number,
}

export type RollResponse = {
	ok: boolean,
	error: string?,
	requestId: string?,
	plates: { PlateRecord }?,
	keptPlates: { PlateRecord }?,
	autoSoldPlates: { AutoSoldItem }?,
	totalAutoSoldValue: number?,
	rollCount: number?,
	totalCost: number?,
	newBalance: number?,
	xpGained: number?,
	leveledUp: boolean?,
	newLevel: number?,
	unlockedMilestones: { LevelConfig.LevelMilestone }?,
}

local ROLL_COOLDOWN_SECONDS = 0.65
local MAX_COMPUTER_DISTANCE_STUDS = 22

local PlateRollService = {}

type RackPlacedListener = (player: Player, slotIndex: number, plate: PlateRecord) -> ()

local rollRateLimiter = RateLimiter.new(1, ROLL_COOLDOWN_SECONDS)
local activeRolls: { [Player]: boolean } = {}
local requestDedup = InputValidator.createRequestDeduplicator(32)
local rackPlacedListeners: { RackPlacedListener } = {}
local started = false

local function findFreeRackSlot(garageRackPlacements: { [string]: string }, maxRackSlots: number): number?
	for slot = 1, maxRackSlots do
		if garageRackPlacements[tostring(slot)] == nil then
			return slot
		end
	end
	return nil
end

local function emitRackPlaced(player: Player, slotIndex: number, plate: PlateRecord)
	for _, listener in table.clone(rackPlacedListeners) do
		task.spawn(function()
			local ok, err = pcall(listener, player, slotIndex, plate)
			if not ok then
				warn(`[PlateRollService] onPlatesPlacedOnRack listener error: {err}`)
			end
		end)
	end
end

local function shouldAutoSellNewPlate(profile: PlayerProfile, plate: PlateRecord): boolean
	if not profile.unlocks.autoSell or profile.upgrades.autoSell < 1 then
		return false
	end
	if not profile.automation.autoSellEnabled then
		return false
	end
	if profile.automation.autoSellRarities[plate.rarity] ~= true then
		return false
	end
	local raritySpec = EconomyConfig.RARITIES[plate.rarity]
	if not raritySpec or not raritySpec.autoSellAllowed then
		return false
	end
	local levelSpec = EconomyConfig.AUTO_SELL_LEVELS[profile.upgrades.autoSell]
	if not levelSpec or levelSpec.allowedRarities[plate.rarity] ~= true then
		return false
	end
	return true
end

local function executeRollInternal(player: Player, explicitCount: number?, useSelectedBatchCount: boolean): RollResponse
	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end

	if activeRolls[player] then
		return { ok = false, error = "RollInProgress" }
	end
	activeRolls[player] = true

	local allGenerated: { PlateRecord } = {}
	local keptPlates: { PlateRecord } = {}
	local autoSoldPlates: { AutoSoldItem } = {}
	local autoPlacedOnRack: { { slot: number, plate: PlateRecord } } = {}
	local totalAutoSoldValue = 0
	local totalCost = 0
	local resultingBalance = 0
	local resolvedCount = 0
	local xpGained = 0
	local leveledUp = false
	local resultLevel = 1
	local unlockedMilestones: { LevelConfig.LevelMilestone } = {}

	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		local allowedMaxCount = math.clamp(profile.upgrades.multiRoll, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL)
		local count: number
		if useSelectedBatchCount then
			count = math.clamp(profile.automation.selectedRollCount, 1, allowedMaxCount)
		else
			count = explicitCount or 1
		end

		if count < 1 or count > allowedMaxCount then
			return false, "MultiRollLevelTooLow"
		end

		if #profile.plates + count > ProfileConfig.MAX_COLLECTION_SIZE then
			return false, "CollectionFull"
		end

		local spendOk, chargedCost, spendErr = EconomyService.applyRollSpendToProfile(profile, count)
		if not spendOk or not chargedCost then
			return false, spendErr or "InsufficientFunds"
		end

		local now = os.time()
		local mods = EconomyService.getCombinedModifiers(profile, now)
		local nightMult = if BasementConfig.isNightHour(BasementConfig.getMoscowClockTime())
			then BasementConfig.NIGHT_LUCK_MULTIPLIER
			else 1.0
		local rareMult = mods.rareLuckMultiplier * nightMult
		local eliteMult = mods.eliteLuckMultiplier * nightMult
		local batch, nextSeq = PlateGenerator.generateBatch(profile.nextPlateSeq, count, now, rareMult, eliteMult)
		profile.nextPlateSeq = nextSeq
		profile.stats.totalRolled += count

		local prevLevel = profile.level or 1
		local rollXp = LevelConfig.getRollXpGain(batch)
		local nextLevel, nextXp, unlocked = LevelConfig.applyXp(prevLevel, profile.xp or 0, rollXp)
		profile.level = nextLevel
		profile.xp = nextXp
		xpGained = rollXp
		leveledUp = nextLevel > prevLevel
		resultLevel = nextLevel
		unlockedMilestones = unlocked

		for _, plate in batch do
			if shouldAutoSellNewPlate(profile, plate) then
				local creditOk, credited, creditErr = EconomyService.applySaleCreditToProfile(profile, plate, true)
				if not creditOk or not credited then
					return false, creditErr or "AutoSellCreditFailed"
				end
				totalAutoSoldValue += credited
				table.insert(autoSoldPlates, {
					plate = plate,
					soldPrice = credited,
				})
			else
				local maxRackSlots = UpgradeConfig.getUnlockedRackSlots(profile)
				local freeSlot = findFreeRackSlot(profile.garageRackPlacements, maxRackSlots)
				if freeSlot then
					profile.garageRackPlacements[tostring(freeSlot)] = plate.id
					plate.placement = {
						kind = "Rack",
						slot = freeSlot,
					}
					table.insert(autoPlacedOnRack, {
						slot = freeSlot,
						plate = plate,
					})
				end
				table.insert(profile.plates, plate)
				table.insert(keptPlates, plate)
			end
		end

		allGenerated = batch
		totalCost = chargedCost
		resultingBalance = profile.balance
		resolvedCount = count
		return true, nil
	end)

	activeRolls[player] = nil

	if not ok then
		return {
			ok = false,
			error = reason or "RollFailed",
		}
	end

	for _, placed in autoPlacedOnRack do
		emitRackPlaced(player, placed.slot, placed.plate)
	end

	return {
		ok = true,
		plates = allGenerated,
		keptPlates = keptPlates,
		autoSoldPlates = autoSoldPlates,
		totalAutoSoldValue = totalAutoSoldValue,
		rollCount = resolvedCount,
		totalCost = totalCost,
		newBalance = resultingBalance,
		xpGained = xpGained,
		leveledUp = leveledUp,
		newLevel = resultLevel,
		unlockedMilestones = unlockedMilestones,
	}
end

--- Executes an atomic manual roll batch of `requestedCount` plates for `player`.
function PlateRollService.rollManual(player: Player, requestedCount: number?): RollResponse
	local count = InputValidator.sanitizeInt(requestedCount or 1, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL)
	if not count then
		return { ok = false, error = "InvalidRollCount" }
	end
	return executeRollInternal(player, count, false)
end

--- Server-only entry point used by AutoRollService to execute one automated multi-roll cycle.
function PlateRollService.executeAutoRollCycle(player: Player): RollResponse
	return executeRollInternal(player, nil, true)
end

local function handleRemoteRoll(player: Player, requestedCount: unknown, requestIdRaw: unknown): RollResponse
	local requestId = InputValidator.sanitizeRequestId(requestIdRaw, 64)
	if not requestId then
		return { ok = false, error = "InvalidRequestId" }
	end

	if requestDedup:isDuplicate(player, requestId) then
		return { ok = false, error = "DuplicateRequest", requestId = requestId }
	end

	if not rollRateLimiter:allow(player) then
		return { ok = false, error = "RateLimited", requestId = requestId }
	end

	local count = InputValidator.sanitizeInt(requestedCount, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL)
	if not count then
		return { ok = false, error = "InvalidRollCount", requestId = requestId }
	end

	local ownedGarage = GarageOwnershipService.getPlayerGarage(player)
	if not InputValidator.isNearOwnGarageComputer(player, ownedGarage, MAX_COMPUTER_DISTANCE_STUDS) then
		return { ok = false, error = "NotAtGarageComputer", requestId = requestId }
	end

	local result = PlateRollService.rollManual(player, count)
	result.requestId = requestId
	return result
end

local function pushStateSnapshot(player: Player)
	if player.Parent ~= Players then
		return
	end
	local snapshot = PlayerDataService.getClientSnapshot(player)
	if not snapshot then
		return
	end
	local stateUpdatedEvent = RemoteRegistry.getEvent(RemotesSchema.Events.StateUpdated)
	stateUpdatedEvent:FireClient(player, snapshot)
end

--- Subscribes to newly rolled plates that were automatically placed onto a garage Rack slot.
function PlateRollService.onPlatesPlacedOnRack(listener: RackPlacedListener): () -> ()
	table.insert(rackPlacedListeners, listener)
	return function()
		local idx = table.find(rackPlacedListeners, listener)
		if idx then
			table.remove(rackPlacedListeners, idx)
		end
	end
end

--- Starts RemoteFunction/RemoteEvent handlers and state synchronization for plate rolling.
function PlateRollService.start()
	if started then
		return
	end
	started = true

	RemoteRegistry.init()

	local getInitialStateFn = RemoteRegistry.getFunction(RemotesSchema.Functions.GetInitialState)
	getInitialStateFn.OnServerInvoke = function(player: Player)
		if not PlayerDataService.isProfileReady(player) then
			PlayerDataService.waitForProfile(player, 15)
		end
		return PlayerDataService.getClientSnapshot(player)
	end

	local rollPlatesFn = RemoteRegistry.getFunction(RemotesSchema.Functions.RollPlates)
	rollPlatesFn.OnServerInvoke = function(player: Player, requestedCount: unknown, requestIdRaw: unknown): RollResponse
		return handleRemoteRoll(player, requestedCount, requestIdRaw)
	end

	PlayerDataService.onProfileLoaded(function(player: Player)
		pushStateSnapshot(player)
	end)

	PlayerDataService.onProfileChanged(function(player: Player)
		pushStateSnapshot(player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		rollRateLimiter:clearPlayer(player)
		activeRolls[player] = nil
		requestDedup:clearPlayer(player)
	end)
end

return PlateRollService
