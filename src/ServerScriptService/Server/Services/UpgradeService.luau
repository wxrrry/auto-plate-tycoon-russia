--!strict
--[[
	UpgradeService: Server-authoritative progression and automation settings service.
	Handles extensible equipment upgrades (multiRoll, autoRoll, autoSell), server-side
	cost calculation & atomic balance deduction, and safe validation of user
	automation preferences (selectedRollCount, autoSellEnabled, autoSellRarities).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local NetFolder = Shared:WaitForChild("Net")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)
local RemotesSchema = require(NetFolder:WaitForChild("RemotesSchema") :: ModuleScript)

local ServerFolder = script.Parent.Parent
local NetServerFolder = ServerFolder:WaitForChild("Net")
local ServicesFolder = ServerFolder:WaitForChild("Services")
local WorldFolder = ServerFolder:WaitForChild("World")

local RemoteRegistry = require(NetServerFolder:WaitForChild("RemoteRegistry") :: ModuleScript)
local RateLimiter = require(NetServerFolder:WaitForChild("RateLimiter") :: ModuleScript)
local InputValidator = require(NetServerFolder:WaitForChild("InputValidator") :: ModuleScript)

local BasementService = require(ServicesFolder:WaitForChild("BasementService") :: ModuleScript)
local PlayerDataService = require(ServicesFolder:WaitForChild("PlayerDataService") :: ModuleScript)
local EconomyService = require(ServicesFolder:WaitForChild("EconomyService") :: ModuleScript)
local GarageOwnershipService = require(ServicesFolder:WaitForChild("GarageOwnershipService") :: ModuleScript)
local RussianGarageBuilder = require(WorldFolder:WaitForChild("RussianGarageBuilder") :: ModuleScript)

export type PlayerProfile = GameTypes.PlayerProfile
export type UpgradeKind = GameTypes.UpgradeKind
export type AutomationSettings = GameTypes.AutomationSettings
export type UpgradeStatusInfo = UpgradeConfig.UpgradeStatusInfo

export type PurchaseUpgradeResult = {
	ok: boolean,
	error: string?,
	requestId: string?,
	upgradeId: string?,
	newLevel: number?,
	costPaid: number?,
	newBalance: number?,
}

export type UpdateSettingsResult = {
	ok: boolean,
	error: string?,
	requestId: string?,
	automation: AutomationSettings?,
}

local MAX_COMPUTER_DISTANCE_STUDS = 22

local UpgradeService = {}

local actionLimiter = RateLimiter.new(6, 2.0)
local activeUpgradeOps: { [Player]: boolean } = {}
local requestDedup = InputValidator.createRequestDeduplicator(32)
local started = false

local function validateLaptopRequest(player: Player, requestIdRaw: unknown): (boolean, string?, string?)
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

--- Returns full upgrade catalog statuses for `player` from their active profile.
function UpgradeService.getUpgradeStatuses(player: Player): { UpgradeStatusInfo }?
	local snapshot = PlayerDataService.getProfileSnapshot(player)
	if not snapshot then
		return nil
	end
	local list: { UpgradeStatusInfo } = {}
	for _, upgradeId in UpgradeConfig.UPGRADE_ORDER do
		local info = UpgradeConfig.getStatusForProfile(snapshot, upgradeId)
		if info then
			table.insert(list, info)
		end
	end
	return list
end

--- Server-authoritatively purchases the next level of `upgradeId` for `player`.
function UpgradeService.purchaseUpgrade(player: Player, upgradeId: UpgradeKind | string): PurchaseUpgradeResult
	if typeof(upgradeId) ~= "string" then
		return { ok = false, error = "InvalidUpgradeId" }
	end
	local def = (UpgradeConfig.DEFINITIONS :: { [string]: UpgradeConfig.UpgradeDefinition })[upgradeId]
	if not def then
		return { ok = false, error = "UnknownUpgrade" }
	end

	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end

	if activeUpgradeOps[player] then
		return { ok = false, error = "OperationInProgress" }
	end
	activeUpgradeOps[player] = true

	local resultNewLevel: number? = nil
	local resultCost: number? = nil
	local resultBalance: number? = nil

	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		if not UpgradeConfig.meetsRequirement(profile, def) then
			return false, "RequirementNotMet"
		end

		local upgradesMap = profile.upgrades :: { [string]: number }
		local currentLevel = upgradesMap[upgradeId] or def.minLevel
		if currentLevel >= def.maxLevel then
			return false, "MaxLevelReached"
		end

		local targetLevel = currentLevel + 1
		local spendOk, cost, spendErr = EconomyService.applyUpgradeSpendToProfile(profile, upgradeId, targetLevel)
		if not spendOk or not cost then
			return false, spendErr or "InsufficientFunds"
		end

		upgradesMap[upgradeId] = targetLevel

		if upgradeId == "multiRoll" then
			-- Automatically scale active roll power up if player was using their previous max
			if profile.automation.selectedRollCount >= currentLevel then
				profile.automation.selectedRollCount = targetLevel
			end
			profile.automation.selectedRollCount = math.clamp(profile.automation.selectedRollCount, 1, targetLevel)
		elseif upgradeId == "autoRoll" then
			profile.unlocks.autoRoll = true
		elseif upgradeId == "autoSell" then
			profile.unlocks.autoSell = true
			if next(profile.automation.autoSellRarities) == nil then
				profile.automation.autoSellRarities.Common = true
			end
		end

		resultNewLevel = targetLevel
		resultCost = cost
		resultBalance = profile.balance
		return true, nil
	end)

	activeUpgradeOps[player] = nil

	if not ok then
		return {
			ok = false,
			error = reason or "PurchaseFailed",
		}
	end

	if
		upgradeId == "rackSections"
		or upgradeId == "wallSlots"
		or upgradeId == "basement"
		or upgradeId == "preserves"
		or upgradeId == "collectionCrates"
		or upgradeId == "secondFloor"
	then
		local ownedGarage = GarageOwnershipService.getPlayerGarage(player)
		local snapshot = PlayerDataService.getProfileSnapshot(player)
		if ownedGarage and snapshot then
			RussianGarageBuilder.applyGarageUpgrades(ownedGarage, {
				isOwned = true,
				rackSections = UpgradeConfig.getUnlockedRackSections(snapshot),
				wallSlots = UpgradeConfig.getUnlockedWallSlots(snapshot),
				basementUnlocked = UpgradeConfig.isBasementUnlocked(snapshot),
				preservesUnlocked = UpgradeConfig.isPreservesUnlocked(snapshot),
				crateCount = UpgradeConfig.getUnlockedCrateCount(snapshot),
				secondFloorUnlocked = UpgradeConfig.isSecondFloorUnlocked(snapshot),
			})
			if upgradeId == "basement" or upgradeId == "collectionCrates" then
				BasementService.syncPlayerBasement(player)
			end
		end
	end

	PlayerDataService.forceSave(player)

	return {
		ok = true,
		upgradeId = upgradeId,
		newLevel = resultNewLevel,
		costPaid = resultCost,
		newBalance = resultBalance,
	}
end

--- Validates and persists automation preferences (`selectedRollCount`, `autoSellEnabled`, `autoSellRarities`).
--- Does not modify existing plates in collection and strictly blocks Epic/Legendary auto-sell.
function UpgradeService.updateAutomationSettings(player: Player, rawSettings: unknown): UpdateSettingsResult
	if typeof(rawSettings) ~= "table" then
		return { ok = false, error = "InvalidSettings" }
	end

	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end

	if activeUpgradeOps[player] then
		return { ok = false, error = "OperationInProgress" }
	end
	activeUpgradeOps[player] = true

	local input = rawSettings :: { [string]: unknown }
	local updatedSettings: AutomationSettings? = nil

	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		local maxCount = math.clamp(profile.upgrades.multiRoll, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL)

		if input.selectedRollCount ~= nil then
			local validCount = InputValidator.sanitizeInt(input.selectedRollCount, 1, maxCount)
			if not validCount then
				return false, "InvalidSelectedRollCount"
			end
			profile.automation.selectedRollCount = validCount
		end

		if input.autoSellEnabled ~= nil then
			if typeof(input.autoSellEnabled) ~= "boolean" then
				return false, "InvalidAutoSellEnabled"
			end
			if input.autoSellEnabled == true and (not profile.unlocks.autoSell or profile.upgrades.autoSell < 1) then
				return false, "AutoSellLocked"
			end
			profile.automation.autoSellEnabled = input.autoSellEnabled :: boolean
		end

		if input.autoSellRarities ~= nil then
			if typeof(input.autoSellRarities) ~= "table" then
				return false, "InvalidAutoSellRarities"
			end
			if not profile.unlocks.autoSell or profile.upgrades.autoSell < 1 then
				return false, "AutoSellLocked"
			end

			local levelSpec = EconomyConfig.AUTO_SELL_LEVELS[profile.upgrades.autoSell]
			if not levelSpec then
				return false, "AutoSellLocked"
			end

			local nextRarities: { [string]: boolean } = {}
			for rarityKey, enabledVal in input.autoSellRarities :: { [unknown]: unknown } do
				if typeof(rarityKey) ~= "string" or typeof(enabledVal) ~= "boolean" then
					return false, "InvalidAutoSellRarities"
				end
				local raritySpec = EconomyConfig.RARITIES[rarityKey]
				if not raritySpec then
					return false, "UnknownRarity"
				end
				if enabledVal == true then
					if not raritySpec.autoSellAllowed then
						return false, "RarityProtectedFromAutoSell"
					end
					if levelSpec.allowedRarities[rarityKey] ~= true then
						return false, "AutoSellLevelTooLowForRarity"
					end
					nextRarities[rarityKey] = true
				end
			end

			profile.automation.autoSellRarities = nextRarities
		end

		updatedSettings = {
			selectedRollCount = profile.automation.selectedRollCount,
			autoSellEnabled = profile.automation.autoSellEnabled,
			autoSellRarities = table.clone(profile.automation.autoSellRarities),
		}
		return true, nil
	end)

	activeUpgradeOps[player] = nil

	if not ok then
		return {
			ok = false,
			error = reason or "UpdateSettingsFailed",
		}
	end

	return {
		ok = true,
		automation = updatedSettings,
	}
end

--- Starts RemoteFunction handlers for equipment upgrades and automation settings.
function UpgradeService.start()
	if started then
		return
	end
	started = true

	RemoteRegistry.init()

	local purchaseFn = RemoteRegistry.getFunction(RemotesSchema.Functions.PurchaseUpgrade)
	purchaseFn.OnServerInvoke = function(player: Player, upgradeIdRaw: unknown, requestIdRaw: unknown): PurchaseUpgradeResult
		local gateOk, requestId, gateErr = validateLaptopRequest(player, requestIdRaw)
		if not gateOk then
			return { ok = false, error = gateErr, requestId = requestId }
		end
		if typeof(upgradeIdRaw) ~= "string" then
			return { ok = false, error = "InvalidUpgradeId", requestId = requestId }
		end
		local res = UpgradeService.purchaseUpgrade(player, upgradeIdRaw)
		res.requestId = requestId
		return res
	end

	local updateSettingsFn = RemoteRegistry.getFunction(RemotesSchema.Functions.UpdateAutomationSettings)
	updateSettingsFn.OnServerInvoke = function(
		player: Player,
		settingsRaw: unknown,
		requestIdRaw: unknown
	): UpdateSettingsResult
		local gateOk, requestId, gateErr = validateLaptopRequest(player, requestIdRaw)
		if not gateOk then
			return { ok = false, error = gateErr, requestId = requestId }
		end
		local res = UpgradeService.updateAutomationSettings(player, settingsRaw)
		res.requestId = requestId
		return res
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		actionLimiter:clearPlayer(player)
		activeUpgradeOps[player] = nil
		requestDedup:clearPlayer(player)
	end)
end

return UpgradeService
