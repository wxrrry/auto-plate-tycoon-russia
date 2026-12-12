--!strict
--[[
	PlateInventoryService: Server-authoritative license plate collection management,
	manual plate selling (atomic credit + removal), plate locking, and garage slot
	placement/removal for PlateStorageSlots and WallPlateMounts.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local NetFolder = Shared:WaitForChild("Net")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local BasementConfig = require(ConfigFolder:WaitForChild("BasementConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)
local RemotesSchema = require(NetFolder:WaitForChild("RemotesSchema") :: ModuleScript)

local ServerFolder = script.Parent.Parent
local NetServerFolder = ServerFolder:WaitForChild("Net")
local ServicesFolder = ServerFolder:WaitForChild("Services")

local RemoteRegistry = require(NetServerFolder:WaitForChild("RemoteRegistry") :: ModuleScript)
local RateLimiter = require(NetServerFolder:WaitForChild("RateLimiter") :: ModuleScript)
local InputValidator = require(NetServerFolder:WaitForChild("InputValidator") :: ModuleScript)

local BasementService = require(ServicesFolder:WaitForChild("BasementService") :: ModuleScript)
local PlayerDataService = require(ServicesFolder:WaitForChild("PlayerDataService") :: ModuleScript)
local EconomyService = require(ServicesFolder:WaitForChild("EconomyService") :: ModuleScript)
local GarageOwnershipService = require(ServicesFolder:WaitForChild("GarageOwnershipService") :: ModuleScript)
local ProfileSchema = require(ServicesFolder:WaitForChild("ProfileSchema") :: ModuleScript)

export type PlayerProfile = GameTypes.PlayerProfile
export type PlateRecord = GameTypes.PlateRecord
export type SlotKind = GameTypes.SlotKind

export type SellEstimateResult = {
	ok: boolean,
	error: string?,
	plateId: string?,
	sellPrice: number?,
	rarity: string?,
	canSell: boolean?,
	blockReason: string?,
}

export type SellPlateResult = {
	ok: boolean,
	error: string?,
	requestId: string?,
	soldPlateId: string?,
	creditedAmount: number?,
	newBalance: number?,
}

export type PlacementResult = {
	ok: boolean,
	error: string?,
	requestId: string?,
	plate: PlateRecord?,
	slotKind: SlotKind?,
	slotIndex: number?,
	storedCrateIndex: number?,
}

export type LockPlateResult = {
	ok: boolean,
	error: string?,
	requestId: string?,
	plate: PlateRecord?,
}

type PlacementListener = (player: Player, slotKind: SlotKind, slotIndex: number, plate: PlateRecord?) -> ()

local MAX_COMPUTER_DISTANCE_STUDS = 22

local PlateInventoryService = {}

local actionLimiter = RateLimiter.new(6, 2.0)
local activePlayerOps: { [Player]: boolean } = {}
local lockedPlateOps: { [Player]: { [string]: boolean } } = {}
local requestDedup = InputValidator.createRequestDeduplicator(32)
local placementListeners: { PlacementListener } = {}
local started = false

local function acquirePlateOpLock(player: Player, plateId: string): boolean
	if activePlayerOps[player] then
		return false
	end
	local playerPlateLocks = lockedPlateOps[player]
	if not playerPlateLocks then
		playerPlateLocks = {}
		lockedPlateOps[player] = playerPlateLocks
	end
	if playerPlateLocks[plateId] then
		return false
	end
	activePlayerOps[player] = true
	playerPlateLocks[plateId] = true
	return true
end

local function releasePlateOpLock(player: Player, plateId: string)
	activePlayerOps[player] = nil
	local playerPlateLocks = lockedPlateOps[player]
	if playerPlateLocks then
		playerPlateLocks[plateId] = nil
	end
end

local function emitPlacementChanged(player: Player, slotKind: SlotKind, slotIndex: number, plate: PlateRecord?)
	local plateCopy = if plate then ProfileSchema.deepClone(plate) else nil
	for _, listener in table.clone(placementListeners) do
		task.spawn(function()
			local ok, err = pcall(listener, player, slotKind, slotIndex, plateCopy)
			if not ok then
				warn(`[PlateInventoryService] onPlacementChanged listener error: {err}`)
			end
		end)
	end
end

local function findPlateIndex(plates: { PlateRecord }, plateId: string): (number?, PlateRecord?)
	for idx, plate in plates do
		if plate.id == plateId then
			return idx, plate
		end
	end
	return nil, nil
end

local function findPlateInPlacementMaps(profile: PlayerProfile, plateId: string): (SlotKind?, number?)
	for slotKey, storedId in profile.garageRackPlacements do
		if storedId == plateId then
			return "Rack", tonumber(slotKey)
		end
	end
	for slotKey, storedId in profile.wallPlacements do
		if storedId == plateId then
			return "Wall", tonumber(slotKey)
		end
	end
	return nil, nil
end

local function isPlatePlaced(profile: PlayerProfile, plate: PlateRecord): boolean
	if plate.placement ~= nil then
		return true
	end
	local mapKind, _ = findPlateInPlacementMaps(profile, plate.id)
	return mapKind ~= nil
end

--- Returns a deep-cloned array of all plates owned by `player`, or nil if profile is not ready.
function PlateInventoryService.getPlates(player: Player): { PlateRecord }?
	local snapshot = PlayerDataService.getProfileSnapshot(player)
	if not snapshot then
		return nil
	end
	return snapshot.plates
end

--- Returns a deep-cloned PlateRecord by `plateId` for `player`, or nil if not found.
function PlateInventoryService.getPlateById(player: Player, plateId: string): PlateRecord?
	local plates = PlateInventoryService.getPlates(player)
	if not plates then
		return nil
	end
	local _, plate = findPlateIndex(plates, plateId)
	return plate
end

--- Computes the estimated/authoritative sell price and sellability for `plateId`.
function PlateInventoryService.getSellEstimate(player: Player, plateId: string): SellEstimateResult
	local validId = InputValidator.sanitizeRequestId(plateId, 48)
	if not validId then
		return { ok = false, error = "InvalidPlateId" }
	end

	local snapshot = PlayerDataService.getProfileSnapshot(player)
	if not snapshot then
		return { ok = false, error = "ProfileNotReady" }
	end

	local _, plate = findPlateIndex(snapshot.plates, validId)
	if not plate then
		return { ok = false, error = "PlateNotFound" }
	end

	local activePreserve = EconomyService.getActivePreserveBuff(snapshot.cellarBuffs)
	local extraSellBonus = if activePreserve then activePreserve.sellBonusMultiplier else 0
	local sellPrice, evaluatedRarity = EconomyService.getPlateSellPriceForRecord(
		plate,
		snapshot.upgrades.autoSell,
		false,
		extraSellBonus
	)
	if not sellPrice then
		return { ok = false, error = "InvalidSellPrice" }
	end

	local placedKind: SlotKind? = nil
	if plate.placement then
		placedKind = plate.placement.kind
	else
		placedKind, _ = findPlateInPlacementMaps(snapshot, validId)
	end

	local canSell = (placedKind == "Rack") and not plate.paid and not plate.locked
	for _,id in snapshot.drive.mounts do if id==plate.id then canSell=false end end
	local blockReason: string? = if not canSell then "PlateMustBeOnRack" else nil

	return {
		ok = true,
		plateId = validId,
		sellPrice = sellPrice,
		rarity = evaluatedRarity,
		canSell = canSell,
		blockReason = blockReason,
	}
end

--- Atomically sells `plateId` directly from its Rack slot and credits the authoritative sell price.
--- Selling is strictly restricted to plates placed on the garage Rack (`placement.kind == "Rack"`).
function PlateInventoryService.sellPlate(player: Player, plateId: string): SellPlateResult
	local validId = InputValidator.sanitizeRequestId(plateId, 48)
	if not validId then
		return { ok = false, error = "InvalidPlateId" }
	end

	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end

	if not acquirePlateOpLock(player, validId) then
		return { ok = false, error = "OperationInProgress" }
	end

	local creditedAmount: number? = nil
	local newBalance: number? = nil
	local soldRackSlot: number? = nil

	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		local plateIdx, plate = findPlateIndex(profile.plates, validId)
		if not plateIdx or not plate then
			return false, "PlateNotFound"
		end

		if plate.paid or plate.locked then return false,"PlateLocked" end
		local rackSlot: number? = nil
		if plate.placement and plate.placement.kind == "Rack" then
			rackSlot = plate.placement.slot
		else
			local mapKind, mapSlot = findPlateInPlacementMaps(profile, validId)
			if mapKind == "Rack" then
				rackSlot = mapSlot
			end
		end

		if not rackSlot then
			return false, "PlateMustBeOnRack"
		end

		local creditOk, credited, creditErr = EconomyService.applySaleCreditToProfile(profile, plate, false)
		if not creditOk or not credited then
			return false, creditErr or "SaleCreditFailed"
		end

		for k, storedId in profile.garageRackPlacements do
			if storedId == validId then
				profile.garageRackPlacements[k] = nil
			end
		end
		table.remove(profile.plates, plateIdx)

		soldRackSlot = rackSlot
		creditedAmount = credited
		newBalance = profile.balance
		return true, nil
	end)

	releasePlateOpLock(player, validId)

	if not ok then
		return { ok = false, error = reason or "SellFailed" }
	end

	if soldRackSlot then
		emitPlacementChanged(player, "Rack", soldRackSlot, nil)
	end

	return {
		ok = true,
		soldPlateId = validId,
		creditedAmount = creditedAmount,
		newBalance = newBalance,
	}
end

--- Places `plateId` onto a free garage Rack (1..150) or Wall (1..6) slot.
--- If `slotKind == "Rack"` and `slotIndex == nil`, selects the first free rack slot.
function PlateInventoryService.placePlate(
	player: Player,
	plateId: string,
	slotKind: SlotKind,
	slotIndex: number?
): PlacementResult
	local validId = InputValidator.sanitizeRequestId(plateId, 48)
	if not validId then
		return { ok = false, error = "InvalidPlateId" }
	end
	if slotKind ~= "Rack" and slotKind ~= "Wall" then
		return { ok = false, error = "InvalidSlotKind" }
	end

	local maxSlots = if slotKind == "Rack" then ProfileConfig.MAX_RACK_SLOTS else ProfileConfig.MAX_WALL_SLOTS
	local validatedSlot: number? = nil
	if slotIndex ~= nil then
		validatedSlot = InputValidator.sanitizeInt(slotIndex, 1, maxSlots)
		if not validatedSlot then
			return { ok = false, error = "InvalidSlotIndex" }
		end
	elseif slotKind == "Wall" then
		return { ok = false, error = "SlotIndexRequired" }
	end

	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end

	if not acquirePlateOpLock(player, validId) then
		return { ok = false, error = "OperationInProgress" }
	end

	local chosenSlot: number? = nil
	local placedPlate: PlateRecord? = nil

	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		local _, plate = findPlateIndex(profile.plates, validId)
		if not plate then
			return false, "PlateNotFound"
		end

		if isPlatePlaced(profile, plate) then
			return false, "PlateAlreadyPlaced"
		end

		local unlockedMax = if slotKind == "Rack"
			then UpgradeConfig.getUnlockedRackSlots(profile)
			else UpgradeConfig.getUnlockedWallSlots(profile)
		local targetMap = if slotKind == "Rack" then profile.garageRackPlacements else profile.wallPlacements
		local resolvedSlot = validatedSlot

		if resolvedSlot == nil then
			for i = 1, unlockedMax do
				if targetMap[tostring(i)] == nil then
					resolvedSlot = i
					break
				end
			end
			if resolvedSlot == nil then
				return false, if slotKind=="Wall" then "NoFreeWallSlot" else "NoFreeRackSlot"
			end
		else
			if resolvedSlot > unlockedMax then
				return false, "SlotLocked"
			end
			if targetMap[tostring(resolvedSlot)] ~= nil then
				return false, "SlotOccupied"
			end
		end

		local finalSlot = resolvedSlot :: number
		targetMap[tostring(finalSlot)] = validId
		plate.placement = {
			kind = slotKind,
			slot = finalSlot,
		}

		chosenSlot = finalSlot
		placedPlate = plate
		return true, nil
	end)

	releasePlateOpLock(player, validId)

	if not ok or not chosenSlot then
		return { ok = false, error = reason or "PlaceFailed" }
	end

	emitPlacementChanged(player, slotKind, chosenSlot, placedPlate)

	return {
		ok = true,
		plate = placedPlate,
		slotKind = slotKind,
		slotIndex = chosenSlot,
	}
end

local function findTargetBasementCrate(
	profile: PlayerProfile,
	plate: PlateRecord
): (number?, GameTypes.BasementCrateData?)
	local unlockedCrates = UpgradeConfig.getUnlockedCrateCount(profile)
	if unlockedCrates <= 0 then
		return nil, nil
	end
	if not profile.basementCrates then
		profile.basementCrates = {}
	end

	-- Pass 1: Matching specific-rule crate (e.g. Region, Letters, Digits, Triple*)
	for idx = 1, unlockedCrates do
		local crate = profile.basementCrates[tostring(idx)]
		if
			crate
			and crate.rule
			and crate.rule.kind ~= "Any"
			and #crate.plates < ProfileConfig.MAX_PLATES_PER_CRATE
			and BasementConfig.doesPlateMatchRule(plate, crate.rule)
		then
			return idx, crate
		end
	end

	-- Pass 2: Existing general collection crate ("Any") with free space
	for idx = 1, unlockedCrates do
		local crate = profile.basementCrates[tostring(idx)]
		if crate and crate.rule and crate.rule.kind == "Any" and #crate.plates < ProfileConfig.MAX_PLATES_PER_CRATE then
			return idx, crate
		end
	end

	-- Pass 3: First empty crate becomes a general collection crate ("Any")
	for idx = 1, unlockedCrates do
		local key = tostring(idx)
		local crate = profile.basementCrates[key]
		if not crate or #crate.plates == 0 then
			local resolved: GameTypes.BasementCrateData = crate or { rule = nil, plates = {} }
			resolved.rule = { kind = "Any" :: GameTypes.CrateRuleKind, value = "*" }
			profile.basementCrates[key] = resolved
			return idx, resolved
		end
	end

	return nil, nil
end

--- Removes `plateId` from its current garage Rack or Wall slot and stores it directly
--- into an available basement collection crate (or leaves it unplaced in storage if crates are full).
function PlateInventoryService.removePlateFromGarage(player: Player, plateId: string): PlacementResult
	local validId = InputValidator.sanitizeRequestId(plateId, 48)
	if not validId then
		return { ok = false, error = "InvalidPlateId" }
	end

	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end

	if not acquirePlateOpLock(player, validId) then
		return { ok = false, error = "OperationInProgress" }
	end

	local removedKind: SlotKind? = nil
	local removedSlot: number? = nil
	local updatedPlate: PlateRecord? = nil
	local storedCrateIndex: number? = nil

	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		local plateIdx, plate = findPlateIndex(profile.plates, validId)
		if not plateIdx or not plate then
			return false, "PlateNotFound"
		end

		local foundKind: SlotKind? = nil
		local foundSlot: number? = nil
		if plate.placement then
			foundKind = plate.placement.kind
			foundSlot = plate.placement.slot
		else
			foundKind, foundSlot = findPlateInPlacementMaps(profile, validId)
		end

		if not foundKind or not foundSlot then
			return false, "PlateNotPlaced"
		end

		-- Clean both maps defensively so no dangling references remain
		for k, id in profile.garageRackPlacements do
			if id == validId then
				profile.garageRackPlacements[k] = nil
			end
		end
		for k, id in profile.wallPlacements do
			if id == validId then
				profile.wallPlacements[k] = nil
			end
		end
		plate.placement = nil

		local targetCrateIdx, targetCrate = findTargetBasementCrate(profile, plate)
		if targetCrateIdx and targetCrate then
			table.remove(profile.plates, plateIdx)
			table.insert(targetCrate.plates, plate)
			storedCrateIndex = targetCrateIdx
		end

		removedKind = foundKind
		removedSlot = foundSlot
		updatedPlate = plate
		return true, nil
	end)

	releasePlateOpLock(player, validId)

	if not ok or not removedKind or not removedSlot then
		return { ok = false, error = reason or "RemoveFailed" }
	end

	emitPlacementChanged(player, removedKind, removedSlot, nil)
	if storedCrateIndex ~= nil then
		BasementService.syncPlayerBasement(player)
	end

	return {
		ok = true,
		plate = updatedPlate,
		slotKind = removedKind,
		slotIndex = removedSlot,
		storedCrateIndex = storedCrateIndex,
	}
end

--- Atomically moves `plateId` from basement crate `crateIndex` directly onto a free garage Rack slot.
function PlateInventoryService.returnPlateFromCrateToRack(
	player: Player,
	crateIndex: number,
	plateId: string
): PlacementResult
	local validCrate = InputValidator.sanitizeInt(crateIndex, 1, ProfileConfig.MAX_BASEMENT_CRATES)
	if not validCrate then
		return { ok = false, error = "InvalidCrateIndex" }
	end
	local validId = InputValidator.sanitizeRequestId(plateId, 48)
	if not validId then
		return { ok = false, error = "InvalidPlateId" }
	end

	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end

	if not acquirePlateOpLock(player, validId) then
		return { ok = false, error = "OperationInProgress" }
	end

	local chosenSlot: number? = nil
	local returnedPlate: PlateRecord? = nil

	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		local crateKey = tostring(validCrate)
		local crate = if profile.basementCrates
			then (profile.basementCrates[crateKey] or (profile.basementCrates :: any)[validCrate])
			else nil
		if not crate then
			return false, "PlateNotFound"
		end

		if #profile.plates >= ProfileConfig.MAX_COLLECTION_SIZE then
			return false, "CollectionFull"
		end

		local foundIdx, foundPlate = findPlateIndex(crate.plates, validId)
		if not foundIdx or not foundPlate then
			return false, "PlateNotFound"
		end

		local unlockedRackSlots = UpgradeConfig.getUnlockedRackSlots(profile)
		local freeSlot: number? = nil
		for i = 1, unlockedRackSlots do
			if profile.garageRackPlacements[tostring(i)] == nil then
				freeSlot = i
				break
			end
		end
		if not freeSlot then
			return false, "NoFreeRackSlot"
		end

		table.remove(crate.plates, foundIdx)
		if #crate.plates == 0 then
			crate.rule = nil
		end

		local finalSlot = freeSlot :: number
		profile.garageRackPlacements[tostring(finalSlot)] = validId
		foundPlate.placement = {
			kind = "Rack",
			slot = finalSlot,
		}
		table.insert(profile.plates, foundPlate)

		chosenSlot = finalSlot
		returnedPlate = foundPlate
		return true, nil
	end)

	releasePlateOpLock(player, validId)

	if not ok or not chosenSlot then
		return { ok = false, error = reason or "ReturnToRackFailed" }
	end

	emitPlacementChanged(player, "Rack", chosenSlot, returnedPlate)
	BasementService.syncPlayerBasement(player)

	return {
		ok = true,
		plate = returnedPlate,
		slotKind = "Rack",
		slotIndex = chosenSlot,
		storedCrateIndex = validCrate,
	}
end

--- Atomically moves `plateId` from its current placement (or storage) to `targetKind` (Rack/Wall).
--- If `targetSlot` is nil, automatically selects the first free slot in `targetKind`.
function PlateInventoryService.movePlate(
	player: Player,
	plateId: string,
	targetKind: SlotKind,
	targetSlot: number?
): PlacementResult
	local validId = InputValidator.sanitizeRequestId(plateId, 48)
	if not validId then
		return { ok = false, error = "InvalidPlateId" }
	end
	if targetKind ~= "Rack" and targetKind ~= "Wall" then
		return { ok = false, error = "InvalidSlotKind" }
	end

	local maxSlots = if targetKind == "Rack" then ProfileConfig.MAX_RACK_SLOTS else ProfileConfig.MAX_WALL_SLOTS
	local validatedSlot: number? = nil
	if targetSlot ~= nil then
		validatedSlot = InputValidator.sanitizeInt(targetSlot, 1, maxSlots)
		if not validatedSlot then
			return { ok = false, error = "InvalidSlotIndex" }
		end
	end

	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end

	if not acquirePlateOpLock(player, validId) then
		return { ok = false, error = "OperationInProgress" }
	end

	local oldKind: SlotKind? = nil
	local oldSlot: number? = nil
	local chosenSlot: number? = nil
	local movedPlate: PlateRecord? = nil

	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		local _, plate = findPlateIndex(profile.plates, validId)
		if not plate then
			return false, "PlateNotFound"
		end

		if plate.placement then
			oldKind = plate.placement.kind
			oldSlot = plate.placement.slot
		else
			oldKind, oldSlot = findPlateInPlacementMaps(profile, validId)
		end

		local unlockedMax = if targetKind == "Rack"
			then UpgradeConfig.getUnlockedRackSlots(profile)
			else UpgradeConfig.getUnlockedWallSlots(profile)
		local targetMap = if targetKind == "Rack" then profile.garageRackPlacements else profile.wallPlacements
		local resolvedSlot = validatedSlot

		if resolvedSlot == nil then
			for i = 1, unlockedMax do
				if targetMap[tostring(i)] == nil then
					resolvedSlot = i
					break
				end
			end
			if resolvedSlot == nil then
				return false, if targetKind == "Wall" then "NoFreeWallSlot" else "NoFreeRackSlot"
			end
		else
			if resolvedSlot > unlockedMax then
				return false, "SlotLocked"
			end
			local currentOccupant = targetMap[tostring(resolvedSlot)]
			if currentOccupant ~= nil and currentOccupant ~= validId then
				return false, "SlotOccupied"
			end
		end

		-- Remove any prior placement references cleanly
		for k, id in profile.garageRackPlacements do
			if id == validId then
				profile.garageRackPlacements[k] = nil
			end
		end
		for k, id in profile.wallPlacements do
			if id == validId then
				profile.wallPlacements[k] = nil
			end
		end

		local finalSlot = resolvedSlot :: number
		targetMap[tostring(finalSlot)] = validId
		plate.placement = {
			kind = targetKind,
			slot = finalSlot,
		}

		chosenSlot = finalSlot
		movedPlate = plate
		return true, nil
	end)

	releasePlateOpLock(player, validId)

	if not ok or not chosenSlot then
		return { ok = false, error = reason or "MoveFailed" }
	end

	if oldKind and oldSlot and (oldKind ~= targetKind or oldSlot ~= chosenSlot) then
		emitPlacementChanged(player, oldKind, oldSlot, nil)
	end
	emitPlacementChanged(player, targetKind, chosenSlot, movedPlate)

	return {
		ok = true,
		plate = movedPlate,
		slotKind = targetKind,
		slotIndex = chosenSlot,
	}
end

--- Sets or clears the protective `locked` flag on a plate in `player`'s collection.
function PlateInventoryService.setPlateLocked(player: Player, plateId: string, locked: boolean): LockPlateResult
	local validId = InputValidator.sanitizeRequestId(plateId, 48)
	if not validId then
		return { ok = false, error = "InvalidPlateId" }
	end
	if typeof(locked) ~= "boolean" then
		return { ok = false, error = "InvalidLockedFlag" }
	end

	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end

	if not acquirePlateOpLock(player, validId) then
		return { ok = false, error = "OperationInProgress" }
	end

	local updatedPlate: PlateRecord? = nil
	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		local _, plate = findPlateIndex(profile.plates, validId)
		if not plate then
			return false, "PlateNotFound"
		end
		plate.locked = locked
		updatedPlate = plate
		return true, nil
	end)

	releasePlateOpLock(player, validId)

	if not ok then
		return { ok = false, error = reason or "LockUpdateFailed" }
	end

	return {
		ok = true,
		plate = updatedPlate,
	}
end

--- Subscribes to garage placement/removal changes; returns an unsubscribe function.
function PlateInventoryService.onPlacementChanged(listener: PlacementListener): () -> ()
	table.insert(placementListeners, listener)
	return function()
		local idx = table.find(placementListeners, listener)
		if idx then
			table.remove(placementListeners, idx)
		end
	end
end

local function validateLaptopRemoteRequest(player: Player, requestIdRaw: unknown): (boolean, string?, string?)
	local requestId = InputValidator.sanitizeRequestId(requestIdRaw, 64)
	if not requestId then
		return false, nil, "InvalidRequestId"
	end
	if requestDedup:isDuplicate(player, requestId) then
		return false, requestId, "DuplicateRequest"
	end
	if not actionLimiter:allow(player) then
		return false, requestId, "RateLimited"
	end
	local ownedGarage = GarageOwnershipService.getPlayerGarage(player)
	if not InputValidator.isNearOwnGarageComputer(player, ownedGarage, MAX_COMPUTER_DISTANCE_STUDS) then
		return false, requestId, "NotAtGarageComputer"
	end
	return true, requestId, nil
end

--- Starts RemoteFunction handlers for inventory sales, placement, and locking.
function PlateInventoryService.start()
	if started then
		return
	end
	started = true

	RemoteRegistry.init()

	local getSellEstimateFn = RemoteRegistry.getFunction(RemotesSchema.Functions.GetSellEstimate)
	getSellEstimateFn.OnServerInvoke = function(player: Player, plateIdRaw: unknown): SellEstimateResult
		if not actionLimiter:allow(player) then
			return { ok = false, error = "RateLimited" }
		end
		if typeof(plateIdRaw) ~= "string" then
			return { ok = false, error = "InvalidPlateId" }
		end
		return PlateInventoryService.getSellEstimate(player, plateIdRaw)
	end

	local sellPlateFn = RemoteRegistry.getFunction(RemotesSchema.Functions.SellPlate)
	sellPlateFn.OnServerInvoke = function(player: Player, plateIdRaw: unknown, requestIdRaw: unknown): SellPlateResult
		local gateOk, requestId, gateErr = validateLaptopRemoteRequest(player, requestIdRaw)
		if not gateOk then
			return { ok = false, error = gateErr, requestId = requestId }
		end
		if typeof(plateIdRaw) ~= "string" then
			return { ok = false, error = "InvalidPlateId", requestId = requestId }
		end
		local res = PlateInventoryService.sellPlate(player, plateIdRaw)
		res.requestId = requestId
		return res
	end

	local placePlateFn = RemoteRegistry.getFunction(RemotesSchema.Functions.PlacePlate)
	placePlateFn.OnServerInvoke = function(
		player: Player,
		plateIdRaw: unknown,
		slotKindRaw: unknown,
		slotIndexRaw: unknown,
		requestIdRaw: unknown
	): PlacementResult
		local gateOk, requestId, gateErr = validateLaptopRemoteRequest(player, requestIdRaw)
		if not gateOk then
			return { ok = false, error = gateErr, requestId = requestId }
		end
		if typeof(plateIdRaw) ~= "string" then
			return { ok = false, error = "InvalidPlateId", requestId = requestId }
		end
		if slotKindRaw ~= "Rack" and slotKindRaw ~= "Wall" then
			return { ok = false, error = "InvalidSlotKind", requestId = requestId }
		end
		if slotIndexRaw ~= nil and typeof(slotIndexRaw) ~= "number" then
			return { ok = false, error = "InvalidSlotIndex", requestId = requestId }
		end
		local res = PlateInventoryService.placePlate(
			player,
			plateIdRaw,
			slotKindRaw :: SlotKind,
			slotIndexRaw :: number?
		)
		res.requestId = requestId
		return res
	end

	local movePlateFn = RemoteRegistry.getFunction(RemotesSchema.Functions.MovePlate)
	movePlateFn.OnServerInvoke = function(
		player: Player,
		plateIdRaw: unknown,
		targetKindRaw: unknown,
		targetSlotRaw: unknown,
		requestIdRaw: unknown
	): PlacementResult
		local gateOk, requestId, gateErr = validateLaptopRemoteRequest(player, requestIdRaw)
		if not gateOk then
			return { ok = false, error = gateErr, requestId = requestId }
		end
		if typeof(plateIdRaw) ~= "string" then
			return { ok = false, error = "InvalidPlateId", requestId = requestId }
		end
		if targetKindRaw ~= "Rack" and targetKindRaw ~= "Wall" then
			return { ok = false, error = "InvalidSlotKind", requestId = requestId }
		end
		if targetSlotRaw ~= nil and typeof(targetSlotRaw) ~= "number" then
			return { ok = false, error = "InvalidSlotIndex", requestId = requestId }
		end
		local res = PlateInventoryService.movePlate(
			player,
			plateIdRaw,
			targetKindRaw :: SlotKind,
			targetSlotRaw :: number?
		)
		res.requestId = requestId
		return res
	end

	local removePlateFn = RemoteRegistry.getFunction(RemotesSchema.Functions.RemovePlateFromGarage)
	removePlateFn.OnServerInvoke = function(player: Player, plateIdRaw: unknown, requestIdRaw: unknown): PlacementResult
		local gateOk, requestId, gateErr = validateLaptopRemoteRequest(player, requestIdRaw)
		if not gateOk then
			return { ok = false, error = gateErr, requestId = requestId }
		end
		if typeof(plateIdRaw) ~= "string" then
			return { ok = false, error = "InvalidPlateId", requestId = requestId }
		end
		local res = PlateInventoryService.removePlateFromGarage(player, plateIdRaw)
		res.requestId = requestId
		return res
	end

	local returnFromCrateFn = RemoteRegistry.getFunction(RemotesSchema.Functions.ReturnPlateFromCrateToRack)
	returnFromCrateFn.OnServerInvoke = function(
		player: Player,
		crateIndexRaw: unknown,
		plateIdRaw: unknown,
		requestIdRaw: unknown
	): PlacementResult
		local gateOk, requestId, gateErr = validateLaptopRemoteRequest(player, requestIdRaw)
		if not gateOk then
			return { ok = false, error = gateErr, requestId = requestId }
		end
		if typeof(crateIndexRaw) ~= "number" then
			return { ok = false, error = "InvalidCrateIndex", requestId = requestId }
		end
		if typeof(plateIdRaw) ~= "string" then
			return { ok = false, error = "InvalidPlateId", requestId = requestId }
		end
		local res = PlateInventoryService.returnPlateFromCrateToRack(player, crateIndexRaw, plateIdRaw)
		res.requestId = requestId
		return res
	end

	local setLockFn = RemoteRegistry.getFunction(RemotesSchema.Functions.SetPlateLocked)
	setLockFn.OnServerInvoke = function(
		player: Player,
		plateIdRaw: unknown,
		lockedRaw: unknown,
		requestIdRaw: unknown
	): LockPlateResult
		local gateOk, requestId, gateErr = validateLaptopRemoteRequest(player, requestIdRaw)
		if not gateOk then
			return { ok = false, error = gateErr, requestId = requestId }
		end
		if typeof(plateIdRaw) ~= "string" then
			return { ok = false, error = "InvalidPlateId", requestId = requestId }
		end
		if typeof(lockedRaw) ~= "boolean" then
			return { ok = false, error = "InvalidLockedFlag", requestId = requestId }
		end
		local res = PlateInventoryService.setPlateLocked(player, plateIdRaw, lockedRaw)
		res.requestId = requestId
		return res
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		actionLimiter:clearPlayer(player)
		activePlayerOps[player] = nil
		lockedPlateOps[player] = nil
		requestDedup:clearPlayer(player)
	end)
end

return PlateInventoryService
