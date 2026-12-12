--!strict
--[[
	BasementService: Server-authoritative manager for Garage Basement features:
	1) Lucky Preserves ("Закатки удачи"): timed roll/economy buffs with cooldowns.
	2) Collector Crates ("Ящики коллекций"): 4 persistent 100-slot crates per player,
	   each locked to 1 collection rule (Region, Letters, Digits, TripleLetters, TripleDigits).
	Synchronizes 3D crate plaques and sample plates inside the player's basement.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")
local NetFolder = Shared:WaitForChild("Net")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local BasementConfig = require(ConfigFolder:WaitForChild("BasementConfig") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)
local PlateModelBuilder = require(PlatesFolder:WaitForChild("PlateModelBuilder") :: ModuleScript)
local RemotesSchema = require(NetFolder:WaitForChild("RemotesSchema") :: ModuleScript)

local ServerFolder = script.Parent.Parent
local NetServerFolder = ServerFolder:WaitForChild("Net")
local ServicesFolder = ServerFolder:WaitForChild("Services")

local RemoteRegistry = require(NetServerFolder:WaitForChild("RemoteRegistry") :: ModuleScript)
local RateLimiter = require(NetServerFolder:WaitForChild("RateLimiter") :: ModuleScript)
local InputValidator = require(NetServerFolder:WaitForChild("InputValidator") :: ModuleScript)

local PlayerDataService = require(ServicesFolder:WaitForChild("PlayerDataService") :: ModuleScript)
local GarageOwnershipService = require(ServicesFolder:WaitForChild("GarageOwnershipService") :: ModuleScript)
local ProfileSchema = require(ServicesFolder:WaitForChild("ProfileSchema") :: ModuleScript)

type PlayerProfile = GameTypes.PlayerProfile
type PlateRecord = GameTypes.PlateRecord
type CrateRule = GameTypes.CrateRule
type CrateRuleKind = GameTypes.CrateRuleKind
type BasementCrateData = GameTypes.BasementCrateData

export type BasementActionResult = {
	ok: boolean,
	error: string?,
	requestId: string?,
	preserveId: string?,
	expiresAt: number?,
	crateIndex: number?,
	plate: PlateRecord?,
	movedCount: number?,
	crateCount: number?,
}

local MAX_BASEMENT_DISTANCE_STUDS = 28
local DISPLAY_FOLDER_NAME = "BasementCrateDisplays"

local BASEMENT_PROXIMITY_PARTS = {
	"CellarShelf",
	"CellarShelfAnchor",
	"CrateBody",
	"CrateInteractAnchor_1",
	"CrateInteractAnchor_2",
	"CrateInteractAnchor_3",
	"CrateInteractAnchor_4",
}

local BasementService = {}

local actionLimiter = RateLimiter.new(8, 2.0)
local activePlayerOps: { [Player]: boolean } = {}
local requestDedup = InputValidator.createRequestDeduplicator(48)
local started = false

local function getOrCreateDisplayFolder(basement: Instance): Folder
	local existing = basement:FindFirstChild(DISPLAY_FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = DISPLAY_FOLDER_NAME
	folder.Parent = basement
	return folder
end

local function updateCratePlaqueText(crateModel: Instance, idx: number, crate: BasementCrateData?)
	local plaque = crateModel:FindFirstChild("CratePlaque")
	local gui = if plaque then plaque:FindFirstChild("PlaqueGui") else nil
	local bg = if gui then gui:FindFirstChild("Background") else nil
	if not bg then
		return
	end

	local titleLbl = bg:FindFirstChild("TitleLabel") :: TextLabel?
	local ruleLbl = bg:FindFirstChild("RuleLabel") :: TextLabel?
	local countLbl = bg:FindFirstChild("CountLabel") :: TextLabel?

	local rule = if crate then crate.rule else nil
	local count = if crate then #crate.plates else 0
	local shortRule, _ = BasementConfig.describeRule(rule)

	if titleLbl then
		titleLbl.Text = `ЯЩИК №{idx}`
	end
	if ruleLbl then
		ruleLbl.Text = shortRule
		ruleLbl.TextColor3 = if rule then Color3.fromRGB(255, 208, 92) else Color3.fromRGB(168, 178, 192)
	end
	if countLbl then
		countLbl.Text = `{count} / {BasementConfig.MAX_PLATES_PER_CRATE} ШТ.`
		countLbl.TextColor3 = if count >= BasementConfig.MAX_PLATES_PER_CRATE
			then Color3.fromRGB(246, 118, 98)
			else Color3.fromRGB(224, 232, 242)
	end
end

--- Resets 3D basement crate labels & sample plates in `garage` to unoccupied state.
function BasementService.clearGarageDisplay(garage: Model)
	local basement = garage:FindFirstChild("Basement")
	if not basement then
		return
	end

	local displays = basement:FindFirstChild(DISPLAY_FOLDER_NAME)
	if displays then
		displays:Destroy()
	end

	for idx = 1, ProfileConfig.MAX_BASEMENT_CRATES do
		local crateModel = basement:FindFirstChild(`CollectionCrate_{idx}`)
		if crateModel then
			updateCratePlaqueText(crateModel, idx, nil)
		end
	end
end

--- Synchronizes 3D crate plaques and preview plates inside the player's garage basement.
function BasementService.syncPlayerBasement(player: Player)
	local garage = GarageOwnershipService.getPlayerGarage(player)
	if not garage then
		return
	end

	local snapshot = PlayerDataService.getProfileSnapshot(player)
	if not snapshot then
		return
	end

	local basement = garage:FindFirstChild("Basement")
	if not basement then
		return
	end

	BasementService.clearGarageDisplay(garage)
	local displayFolder = getOrCreateDisplayFolder(basement)
	local unlockedCrates = UpgradeConfig.getUnlockedCrateCount(snapshot)

	for idx = 1, ProfileConfig.MAX_BASEMENT_CRATES do
		local crate = snapshot.basementCrates[tostring(idx)]
		local crateModel = basement:FindFirstChild(`CollectionCrate_{idx}`)
		if crateModel then
			updateCratePlaqueText(crateModel, idx, crate)

			if idx <= unlockedCrates and crate and #crate.plates > 0 then
				local mountPart = crateModel:FindFirstChild("CrateSampleMount")
				if mountPart and mountPart:IsA("BasePart") then
					local samplePlate = crate.plates[#crate.plates]
					PlateModelBuilder.build({
						name = `CrateSamplePlate_{idx}`,
						letters = samplePlate.letters,
						digits = samplePlate.digits,
						region = samplePlate.region,
						rarity = samplePlate.rarity,
						plateType = samplePlate.plateType,
						width = 2.0,
						thickness = 0.05,
						cframe = mountPart.CFrame,
						includeBolts = true,
						highDetail = false,
						emitPointLight = false,
						parent = displayFolder,
					})
				end
			end
		end
	end
end

local function isPlatePlacedOnGarage(profile: PlayerProfile, plate: PlateRecord): boolean
	for _,id in profile.drive.mounts do if plate.id==id then return true end end
	if plate.placement ~= nil then
		return true
	end
	for _, storedId in profile.garageRackPlacements do
		if storedId == plate.id then
			return true
		end
	end
	for _, storedId in profile.wallPlacements do
		if storedId == plate.id then
			return true
		end
	end
	return false
end

local function validateRemoteGuard(player: Player, requestIdRaw: unknown): (boolean, string?, string?)
	local requestId = InputValidator.sanitizeRequestId(requestIdRaw, 64)
	if not requestId then
		return false, "InvalidRequestId", nil
	end
	if requestDedup:isDuplicate(player, requestId) then
		return false, "DuplicateRequest", requestId
	end
	if not actionLimiter:allow(player) then
		return false, "RateLimited", requestId
	end
	if not PlayerDataService.isProfileReady(player) then
		return false, "ProfileNotReady", requestId
	end
	if activePlayerOps[player] then
		return false, "OperationInProgress", requestId
	end

	local ownedGarage = GarageOwnershipService.getPlayerGarage(player)
	if not InputValidator.isNearOwnGaragePart(player, ownedGarage, BASEMENT_PROXIMITY_PARTS, MAX_BASEMENT_DISTANCE_STUDS) then
		return false, "NotInOwnBasement", requestId
	end

	return true, nil, requestId
end

--- Activates a Lucky Preserve ("Закатка удачи") buff from the player's basement shelf.
function BasementService.activatePreserve(player: Player, preserveId: string): BasementActionResult
	local spec = BasementConfig.getPreserve(preserveId)
	if not spec then
		return { ok = false, error = "UnknownPreserve" }
	end
	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end
	if activePlayerOps[player] then
		return { ok = false, error = "OperationInProgress" }
	end
	activePlayerOps[player] = true

	local finalExpiresAt = 0
	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		if not UpgradeConfig.isPreservesUnlocked(profile) then
			return false, "PreservesLocked"
		end
		local now = os.time()
		local buffs = profile.cellarBuffs
		local cooldownUntil = buffs.cooldowns[spec.id] or 0
		if cooldownUntil > now then
			return false, "PreserveOnCooldown"
		end
		if profile.balance < spec.cost then
			return false, "InsufficientFunds"
		end

		profile.balance -= spec.cost
		profile.stats.totalSpent = math.min(EconomyConfig.MAX_BALANCE, profile.stats.totalSpent + spec.cost)

		finalExpiresAt = now + spec.durationSeconds
		buffs.activeId = spec.id
		buffs.expiresAt = finalExpiresAt
		buffs.cooldowns[spec.id] = now + spec.cooldownSeconds
		return true, nil
	end)

	activePlayerOps[player] = nil

	if not ok then
		return { ok = false, error = reason or "ActivatePreserveFailed" }
	end

	return {
		ok = true,
		preserveId = spec.id,
		expiresAt = finalExpiresAt,
	}
end

--- Stores `plateId` from inventory into basement crate `crateIndex` (`1..4`).
--- When the crate is empty, `ruleKind` determines the permanent rule derived from that plate.
function BasementService.storePlateInCrate(
	player: Player,
	crateIndex: number,
	plateId: string,
	ruleKind: CrateRuleKind?
): BasementActionResult
	local validCrate = InputValidator.sanitizeInt(crateIndex, 1, ProfileConfig.MAX_BASEMENT_CRATES)
	if not validCrate then
		return { ok = false, error = "InvalidCrateIndex" }
	end
	local validPlateId = InputValidator.sanitizeRequestId(plateId, 48)
	if not validPlateId then
		return { ok = false, error = "InvalidPlateId" }
	end
	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end
	if activePlayerOps[player] then
		return { ok = false, error = "OperationInProgress" }
	end
	activePlayerOps[player] = true

	local movedPlate: PlateRecord? = nil
	local finalCount = 0

	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		if validCrate > UpgradeConfig.getUnlockedCrateCount(profile) then
			return false, "CrateLocked"
		end
		local crateKey = tostring(validCrate)
		local crate = profile.basementCrates[crateKey]
		if not crate then
			crate = { rule = nil, plates = {} }
			profile.basementCrates[crateKey] = crate
		end

		if #crate.plates >= ProfileConfig.MAX_PLATES_PER_CRATE then
			return false, "CrateFull"
		end

		local foundIdx: number? = nil
		local foundPlate: PlateRecord? = nil
		for idx, p in profile.plates do
			if p.id == validPlateId then
				foundIdx = idx
				foundPlate = p
				break
			end
		end

		if not foundIdx or not foundPlate then
			return false, "PlateNotFound"
		end
		if isPlatePlacedOnGarage(profile, foundPlate) then
			return false, "PlateIsPlacedInGarage"
		end

		if not crate.rule then
			local chosenKind: string = if typeof(ruleKind) == "string" then ruleKind else "Region"
			local newRule, ruleErr = BasementConfig.buildRuleFromPlate(chosenKind, foundPlate)
			if not newRule then
				return false, ruleErr or "InvalidCrateRuleKind"
			end
			crate.rule = newRule
		elseif not BasementConfig.doesPlateMatchRule(foundPlate, crate.rule) then
			return false, "CrateRuleMismatch"
		end

		table.remove(profile.plates, foundIdx)
		foundPlate.placement = nil
		table.insert(crate.plates, foundPlate)
		movedPlate = ProfileSchema.deepClone(foundPlate)
		finalCount = #crate.plates
		return true, nil
	end)

	activePlayerOps[player] = nil

	if not ok then
		return { ok = false, error = reason or "StorePlateFailed" }
	end

	BasementService.syncPlayerBasement(player)
	return {
		ok = true,
		crateIndex = validCrate,
		plate = movedPlate,
		movedCount = 1,
		crateCount = finalCount,
	}
end

--- Moves all matching unplaced inventory plates into `crateIndex` up to the 100-plate crate cap.
function BasementService.storeMatchingInCrate(player: Player, crateIndex: number): BasementActionResult
	local validCrate = InputValidator.sanitizeInt(crateIndex, 1, ProfileConfig.MAX_BASEMENT_CRATES)
	if not validCrate then
		return { ok = false, error = "InvalidCrateIndex" }
	end
	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end
	if activePlayerOps[player] then
		return { ok = false, error = "OperationInProgress" }
	end
	activePlayerOps[player] = true

	local movedCount = 0
	local finalCount = 0

	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		if validCrate > UpgradeConfig.getUnlockedCrateCount(profile) then
			return false, "CrateLocked"
		end
		local crate = profile.basementCrates[tostring(validCrate)]
		if not crate or not crate.rule then
			return false, "CrateRuleNotSet"
		end

		if #crate.plates >= ProfileConfig.MAX_PLATES_PER_CRATE then
			return false, "CrateFull"
		end

		local rule = crate.rule :: CrateRule
		for idx = #profile.plates, 1, -1 do
			if #crate.plates >= ProfileConfig.MAX_PLATES_PER_CRATE then
				break
			end
			local plate = profile.plates[idx]
			if not isPlatePlacedOnGarage(profile, plate) and BasementConfig.doesPlateMatchRule(plate, rule) then
				table.remove(profile.plates, idx)
				plate.placement = nil
				table.insert(crate.plates, plate)
				movedCount += 1
			end
		end

		if movedCount == 0 then
			return false, "NoMatchingPlates"
		end

		finalCount = #crate.plates
		return true, nil
	end)

	activePlayerOps[player] = nil

	if not ok then
		return { ok = false, error = reason or "BatchStoreFailed" }
	end

	BasementService.syncPlayerBasement(player)
	return {
		ok = true,
		crateIndex = validCrate,
		movedCount = movedCount,
		crateCount = finalCount,
	}
end

--- Withdraws `plateId` from `crateIndex` back into the player's upper collection inventory.
--- Clears the crate's collection rule automatically when the last plate is removed.
function BasementService.withdrawPlateFromCrate(player: Player, crateIndex: number, plateId: string): BasementActionResult
	local validCrate = InputValidator.sanitizeInt(crateIndex, 1, ProfileConfig.MAX_BASEMENT_CRATES)
	if not validCrate then
		return { ok = false, error = "InvalidCrateIndex" }
	end
	local validPlateId = InputValidator.sanitizeRequestId(plateId, 48)
	if not validPlateId then
		return { ok = false, error = "InvalidPlateId" }
	end
	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end
	if activePlayerOps[player] then
		return { ok = false, error = "OperationInProgress" }
	end
	activePlayerOps[player] = true

	local withdrawnPlate: PlateRecord? = nil
	local finalCount = 0

	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		if validCrate > UpgradeConfig.getUnlockedCrateCount(profile) then
			return false, "CrateLocked"
		end
		local crate = profile.basementCrates[tostring(validCrate)]
		if not crate then
			return false, "PlateNotFound"
		end

		if #profile.plates >= ProfileConfig.MAX_COLLECTION_SIZE then
			return false, "CollectionFull"
		end

		local foundIdx: number? = nil
		local foundPlate: PlateRecord? = nil
		for idx, p in crate.plates do
			if p.id == validPlateId then
				foundIdx = idx
				foundPlate = p
				break
			end
		end

		if not foundIdx or not foundPlate then
			return false, "PlateNotFound"
		end

		table.remove(crate.plates, foundIdx)
		foundPlate.placement = nil
		table.insert(profile.plates, foundPlate)
		withdrawnPlate = ProfileSchema.deepClone(foundPlate)

		if #crate.plates == 0 then
			crate.rule = nil
		end
		finalCount = #crate.plates
		return true, nil
	end)

	activePlayerOps[player] = nil

	if not ok then
		return { ok = false, error = reason or "WithdrawFailed" }
	end

	BasementService.syncPlayerBasement(player)
	return {
		ok = true,
		crateIndex = validCrate,
		plate = withdrawnPlate,
		crateCount = finalCount,
	}
end

--- Starts RemoteFunction handlers and garage lifecycle synchronization for the basement.
function BasementService.start()
	if started then
		return
	end
	started = true

	RemoteRegistry.init()

	local activatePreserveFn = RemoteRegistry.getFunction(RemotesSchema.Functions.ActivatePreserve)
	activatePreserveFn.OnServerInvoke = function(player: Player, preserveIdRaw: unknown, requestIdRaw: unknown): BasementActionResult
		local pass, err, reqId = validateRemoteGuard(player, requestIdRaw)
		if not pass then
			return { ok = false, error = err, requestId = reqId }
		end
		if typeof(preserveIdRaw) ~= "string" then
			return { ok = false, error = "InvalidPreserveId", requestId = reqId }
		end
		local res = BasementService.activatePreserve(player, preserveIdRaw)
		res.requestId = reqId
		return res
	end

	local storePlateFn = RemoteRegistry.getFunction(RemotesSchema.Functions.StorePlateInCrate)
	storePlateFn.OnServerInvoke = function(
		player: Player,
		crateIndexRaw: unknown,
		plateIdRaw: unknown,
		ruleKindRaw: unknown,
		requestIdRaw: unknown
	): BasementActionResult
		local pass, err, reqId = validateRemoteGuard(player, requestIdRaw)
		if not pass then
			return { ok = false, error = err, requestId = reqId }
		end
		local crateIdx = InputValidator.sanitizeInt(crateIndexRaw, 1, ProfileConfig.MAX_BASEMENT_CRATES)
		local plateId = InputValidator.sanitizeRequestId(plateIdRaw, 48)
		if not crateIdx or not plateId then
			return { ok = false, error = "InvalidArguments", requestId = reqId }
		end
		local ruleKind: CrateRuleKind? = if typeof(ruleKindRaw) == "string" then (ruleKindRaw :: CrateRuleKind) else nil
		local res = BasementService.storePlateInCrate(player, crateIdx, plateId, ruleKind)
		res.requestId = reqId
		return res
	end

	local storeMatchingFn = RemoteRegistry.getFunction(RemotesSchema.Functions.StoreMatchingInCrate)
	storeMatchingFn.OnServerInvoke = function(
		player: Player,
		crateIndexRaw: unknown,
		requestIdRaw: unknown
	): BasementActionResult
		local pass, err, reqId = validateRemoteGuard(player, requestIdRaw)
		if not pass then
			return { ok = false, error = err, requestId = reqId }
		end
		local crateIdx = InputValidator.sanitizeInt(crateIndexRaw, 1, ProfileConfig.MAX_BASEMENT_CRATES)
		if not crateIdx then
			return { ok = false, error = "InvalidCrateIndex", requestId = reqId }
		end
		local res = BasementService.storeMatchingInCrate(player, crateIdx)
		res.requestId = reqId
		return res
	end

	local withdrawFn = RemoteRegistry.getFunction(RemotesSchema.Functions.WithdrawPlateFromCrate)
	withdrawFn.OnServerInvoke = function(
		player: Player,
		crateIndexRaw: unknown,
		plateIdRaw: unknown,
		requestIdRaw: unknown
	): BasementActionResult
		local pass, err, reqId = validateRemoteGuard(player, requestIdRaw)
		if not pass then
			return { ok = false, error = err, requestId = reqId }
		end
		local crateIdx = InputValidator.sanitizeInt(crateIndexRaw, 1, ProfileConfig.MAX_BASEMENT_CRATES)
		local plateId = InputValidator.sanitizeRequestId(plateIdRaw, 48)
		if not crateIdx or not plateId then
			return { ok = false, error = "InvalidArguments", requestId = reqId }
		end
		local res = BasementService.withdrawPlateFromCrate(player, crateIdx, plateId)
		res.requestId = reqId
		return res
	end

	GarageOwnershipService.onGarageAssigned(function(player: Player, _garage: Model)
		if PlayerDataService.isProfileReady(player) then
			BasementService.syncPlayerBasement(player)
		end
	end)

	GarageOwnershipService.onGarageReleased(function(_player: Player, garage: Model)
		BasementService.clearGarageDisplay(garage)
	end)

	PlayerDataService.onProfileLoaded(function(player: Player)
		BasementService.syncPlayerBasement(player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		actionLimiter:clearPlayer(player)
		activePlayerOps[player] = nil
		requestDedup:clearPlayer(player)
	end)
end

return BasementService
