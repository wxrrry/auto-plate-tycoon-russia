--!strict
--[[
	ProfileSchema: Player profile template, deep cloning, DataStore-safe validation,
	reconciliation, and versioned schema migration pipeline for ProfileStore.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local BasementConfig = require(ConfigFolder:WaitForChild("BasementConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local ShopConfig = require(ConfigFolder:WaitForChild("ShopConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

export type PlayerProfile = GameTypes.PlayerProfile
export type PlateRecord = GameTypes.PlateRecord
export type PlatePlacement = GameTypes.PlatePlacement
export type ProfileSnapshot = GameTypes.ProfileSnapshot
export type BasementCrateData = GameTypes.BasementCrateData
export type CellarBuffState = GameTypes.CellarBuffState
export type CrateRule = GameTypes.CrateRule
export type ActiveShopBuff = GameTypes.ActiveShopBuff
export type ShopEffectKind = GameTypes.ShopEffectKind

local Progress=require(script.Parent.DriveProgress)
local Luck=require(script.Parent.LuckService)
local Progression=require(ConfigFolder.ClubProgression)
local ProfileSchema = {}

local function isFiniteNonNegInt(value: unknown): boolean
	if typeof(value) ~= "number" then
		return false
	end
	local n = value :: number
	return n == n and math.abs(n) ~= math.huge and n >= 0 and n == math.floor(n)
end

local function sanitizeString(value: unknown, maxLen: number): string?
	if typeof(value) ~= "string" then
		return nil
	end
	local str = value :: string
	if #str == 0 or #str > maxLen then
		return nil
	end
	if not utf8.len(str) then
		return nil
	end
	return str
end

local function sanitizeNumber(value: unknown, defaultValue: number, minVal: number, maxVal: number, roundInt: boolean): number
	if typeof(value) ~= "number" then
		return defaultValue
	end
	local n = value :: number
	if n ~= n or math.abs(n) == math.huge then
		return defaultValue
	end
	if roundInt then
		n = math.floor(n)
	end
	return math.clamp(n, minVal, maxVal)
end

--- Recursive deep clone for plain Luau data tables.
function ProfileSchema.deepClone<T>(value: T): T
	if typeof(value) ~= "table" then
		return value
	end
	local copy: { [any]: any } = {}
	for k, v in value :: { [any]: any } do
		copy[k] = ProfileSchema.deepClone(v)
	end
	return (copy :: any) :: T
end

--- Creates a fresh default PlayerProfile (with timestamps stamped to `now`).
function ProfileSchema.createDefault(now: number): PlayerProfile
	local emptyCrates: { [string]: BasementCrateData } = {}
	for i = 1, ProfileConfig.MAX_BASEMENT_CRATES do
		emptyCrates[tostring(i)] = {
			rule = nil,
			plates = {},
		}
	end

	return {
		dataVersion = ProfileConfig.DATA_VERSION,
		balance = EconomyConfig.STARTING_BALANCE,
		drive=Progress.clean(nil),
		receipts={},
		xp = ProfileConfig.STARTING_XP,
		level = ProfileConfig.STARTING_LEVEL,
		nextPlateSeq = 1,
		plates = {},
		garageRackPlacements = {},
		wallPlacements = {},
		upgrades = {
			multiRoll = 1,
			autoRoll = 0,
			autoSell = 0,
			rackSections = 1,
			wallSlots = 1,
			basement = 0,
			preserves = 0,
			collectionCrates = 0,
			secondFloor = 0,
			scanner=0, supply=0, appraisal=0, contracts=0,
		},
		unlocks = {
			autoRoll = false,
			autoSell = false,
		},
		automation = {
			selectedRollCount = 1,
			autoSellEnabled = false,
			autoSellLimit=0, keepPatterns=false, keepRegion="",
			autoSellRarities = {
				Common = true,
			},
		},
		achievements = {},
		stats = {
			totalRolled = 0,
			totalEarned = 0,
			totalSpent = 0,
			totalSold = 0,
			autoSold=0, autoRevenue=0,
			createdAt = now,
			lastLoginAt = now,
		},
		cellarBuffs = {
			activeId = nil,
			expiresAt = 0,
			cooldowns = {},
		},
		basementCrates = emptyCrates,
		shopInventory = {},
		activeShopBuffs = {},
	}
end

--- Template passed to ProfileStore.New(). ProfileStore deep-copies this on first join.
--- Keep `autoSellRarities` empty in the template so Profile:Reconcile() never re-enables
--- a rarity the player intentionally unchecked; new profiles receive Common = true below.
function ProfileSchema.createTemplate(): PlayerProfile
	local tpl = ProfileSchema.createDefault(0)
	tpl.automation.autoSellRarities = {}
	return tpl
end

local function sanitizePlates(
	rawPlates: unknown,
	existingValidIds: { [string]: boolean }?
): ({ PlateRecord }, { [string]: boolean })
	local cleanPlates: { PlateRecord } = {}
	local validIds: { [string]: boolean } = existingValidIds or {}

	if typeof(rawPlates) ~= "table" then
		return cleanPlates, validIds
	end

	for _, item in rawPlates :: { unknown } do
		if typeof(item) ~= "table" then
			continue
		end
		local raw = item :: { [string]: unknown }
		local id = sanitizeString(raw.id, 48)
		local letters = sanitizeString(raw.letters, 8)
		local digits = sanitizeString(raw.digits, 8)
		local region = sanitizeString(raw.region, 8)
		local rarity = sanitizeString(raw.rarity, 32) or "Common"
		if not EconomyConfig.RARITIES[rarity] then
			rarity = "Common"
		end

		if id and not validIds[id] and letters and digits and region then
			local rolledAt = sanitizeNumber(raw.rolledAt, 0, 0, 10_000_000_000, true)
			local locked = if typeof(raw.locked) == "boolean" then (raw.locked :: boolean) else false
			local plateType = sanitizeString(raw.plateType, 24)
			local priceVariance: number? = nil
			if typeof(raw.priceVariance) == "number" then
				local pv = raw.priceVariance :: number
				if pv == pv and math.abs(pv) ~= math.huge then
					priceVariance = math.clamp(pv, 0, EconomyConfig.PRICE_VARIANCE_MAX)
				end
			end
			validIds[id] = true
			table.insert(cleanPlates, {
				id = id,
				text = PlateFormatter.formatMain(letters, digits),
				letters = letters,
				digits = digits,
				region = region,
				rarity = rarity,
				plateType = plateType,
				priceVariance = priceVariance,
				luck=Progression.plateLuck[rarity],
				paid=raw.paid==true,
				bound=raw.bound==true,
				rolledAt = rolledAt,
				locked = locked,
				placement = nil,
			})
		end
	end

	return cleanPlates, validIds
end

local function sanitizePlacements(
	rawMap: unknown,
	maxSlots: number,
	validPlateIds: { [string]: boolean },
	alreadyAssigned: { [string]: boolean }
): { [string]: string }
	local clean: { [string]: string } = {}
	if typeof(rawMap) ~= "table" then
		return clean
	end

	for k, v in rawMap :: { [unknown]: unknown } do
		local slotNum: number? = nil
		if typeof(k) == "string" then
			slotNum = tonumber(k)
		elseif typeof(k) == "number" then
			slotNum = k
		end

		if slotNum and isFiniteNonNegInt(slotNum) and slotNum >= 1 and slotNum <= maxSlots then
			local plateId = sanitizeString(v, 48)
			if plateId and validPlateIds[plateId] and not alreadyAssigned[plateId] then
				local keyStr = tostring(slotNum)
				if not clean[keyStr] then
					clean[keyStr] = plateId
					alreadyAssigned[plateId] = true
				end
			end
		end
	end

	return clean
end

local function sanitizeIntMap(rawMap: unknown, maxKeyLen: number): { [string]: number }
	local clean: { [string]: number } = {}
	if typeof(rawMap) ~= "table" then
		return clean
	end
	for k, v in rawMap :: { [unknown]: unknown } do
		local key = sanitizeString(k, maxKeyLen)
		if key and typeof(v) == "number" then
			clean[key] = sanitizeNumber(v, 0, 0, 1_000_000_000, true)
		end
	end
	return clean
end

local function sanitizeAutoSellRarities(rawMap: unknown, autoSellLevel: number, isNewProfile: boolean): { [string]: boolean }
	local levelSpec = EconomyConfig.AUTO_SELL_LEVELS[autoSellLevel] or EconomyConfig.AUTO_SELL_LEVELS[1]
	local clean: { [string]: boolean } = {}

	if typeof(rawMap) == "table" then
		for k, v in rawMap :: { [unknown]: unknown } do
			if typeof(k) == "string" and typeof(v) == "boolean" and v == true then
				local raritySpec = EconomyConfig.RARITIES[k]
				-- Hard safety guard: never allow Epic/Legendary/Mythic in auto-sell filter
				if raritySpec and raritySpec.autoSellAllowed and (autoSellLevel == 0 or levelSpec.allowedRarities[k] == true) then
					clean[k] = true
				end
			end
		end
	end

	if isNewProfile and next(clean) == nil then
		clean.Common = true
	end

	return clean
end

local function sanitizeCellarBuffs(rawBuffs: unknown, now: number): CellarBuffState
	local clean: CellarBuffState = {
		activeId = nil,
		expiresAt = 0,
		cooldowns = {},
	}
	if typeof(rawBuffs) ~= "table" then
		return clean
	end

	local src = rawBuffs :: { [string]: unknown }
	local activeId = sanitizeString(src.activeId, 32)
	local expiresAt = sanitizeNumber(src.expiresAt, 0, 0, 10_000_000_000, true)
	if activeId and BasementConfig.getPreserve(activeId) and expiresAt > now then
		clean.activeId = activeId
		clean.expiresAt = expiresAt
	end

	if typeof(src.cooldowns) == "table" then
		for k, v in src.cooldowns :: { [unknown]: unknown } do
			local preserveId = sanitizeString(k, 32)
			if preserveId and BasementConfig.getPreserve(preserveId) and typeof(v) == "number" then
				local cdUntil = sanitizeNumber(v, 0, 0, 10_000_000_000, true)
				if cdUntil > now then
					clean.cooldowns[preserveId] = cdUntil
				end
			end
		end
	end

	return clean
end

local function sanitizeShopInventory(rawInv: unknown): { [string]: number }
	local clean: { [string]: number } = {}
	if typeof(rawInv) ~= "table" then
		return clean
	end
	for k, v in rawInv :: { [unknown]: unknown } do
		local itemId = sanitizeString(k, 48)
		if itemId and ShopConfig.getItem(itemId) and typeof(v) == "number" then
			local count = sanitizeNumber(v, 0, 0, ShopConfig.MAX_STACK_PER_ITEM, true)
			if count > 0 then
				clean[itemId] = count
			end
		end
	end
	return clean
end

local function sanitizeActiveShopBuffs(rawBuffs: unknown, now: number): { ActiveShopBuff }
	if typeof(rawBuffs) ~= "table" then
		return {}
	end
	local byKind: { [ShopEffectKind]: ActiveShopBuff } = {}
	for _, entry in rawBuffs :: { unknown } do
		if typeof(entry) == "table" then
			local tbl = entry :: { [string]: unknown }
			local itemId = sanitizeString(tbl.itemId, 48)
			local spec = if itemId then ShopConfig.getItem(itemId) else nil
			local expiresAt = sanitizeNumber(tbl.expiresAt, 0, 0, now + ShopConfig.MAX_BUFF_EXTENSION_SECONDS, true)
			if spec and spec.kind == "Buff" and spec.effectKind and typeof(spec.value) == "number" and expiresAt > now then
				local kind = spec.effectKind
				local prev = byKind[kind]
				if not prev or spec.value > prev.value or (spec.value == prev.value and expiresAt > prev.expiresAt) then
					byKind[kind] = {
						itemId = spec.id,
						effectKind = kind,
						value = spec.value,
						expiresAt = expiresAt,
					}
				end
			end
		end
	end
	local list: { ActiveShopBuff } = {}
	for _, buff in byKind do
		table.insert(list, buff)
	end
	return list
end

local function sanitizeBasementCrates(
	rawCrates: unknown,
	validIds: { [string]: boolean }
): { [string]: BasementCrateData }
	local clean: { [string]: BasementCrateData } = {}
	local src = if typeof(rawCrates) == "table" then (rawCrates :: { [unknown]: unknown }) else {}

	for idx = 1, ProfileConfig.MAX_BASEMENT_CRATES do
		local key = tostring(idx)
		local rawCrate = src[key] or src[idx]
		local crateRule: CrateRule? = nil
		local cratePlates: { PlateRecord } = {}

		if typeof(rawCrate) == "table" then
			local cTbl = rawCrate :: { [string]: unknown }
			if BasementConfig.isValidRule(cTbl.rule) then
				local r = cTbl.rule :: { [string]: string }
				crateRule = {
					kind = r.kind :: GameTypes.CrateRuleKind,
					value = r.value,
				}
			end

			local sanitizedList, _ = sanitizePlates(cTbl.plates, validIds)
			for _, plate in sanitizedList do
				if #cratePlates >= ProfileConfig.MAX_PLATES_PER_CRATE then
					break
				end
				if crateRule and BasementConfig.doesPlateMatchRule(plate, crateRule) then
					table.insert(cratePlates, plate)
				elseif not crateRule then
					crateRule = { kind = "Region", value = plate.region }
					table.insert(cratePlates, plate)
				end
			end
		end

		if #cratePlates == 0 then
			crateRule = nil
		end

		clean[key] = {
			rule = crateRule,
			plates = cratePlates,
		}
	end

	return clean
end

--- Reconciles and validates all profile fields against current invariants.
function ProfileSchema.reconcileAndSanitize(raw: unknown, now: number): PlayerProfile
	local defaults = ProfileSchema.createDefault(now)
	if typeof(raw) ~= "table" then
		return defaults
	end

	local src = raw :: { [string]: unknown }
	local cleanPlates, validPlateIds = sanitizePlates(src.plates)
	-- nil keeps automatic best-plate selection for existing profiles. Empty means removed.
	local carPlateId: string? = nil
	if type(src.carPlateId)=="string" then
		carPlateId=if validPlateIds[src.carPlateId] then src.carPlateId else ""
	end
	local cleanCrates = sanitizeBasementCrates(src.basementCrates, validPlateIds)
	local cleanCellarBuffs = sanitizeCellarBuffs(src.cellarBuffs, now)
	local assignedPlates: { [string]: boolean } = {}

	local rackPlacements = sanitizePlacements(
		src.garageRackPlacements,
		ProfileConfig.MAX_RACK_SLOTS,
		validPlateIds,
		assignedPlates
	)
	local wallPlacements = sanitizePlacements(
		src.wallPlacements,
		ProfileConfig.MAX_WALL_SLOTS,
		validPlateIds,
		assignedPlates
	)

	-- Synchronize PlateRecord.placement strictly with canonical placement maps
	local placementByPlateId: { [string]: PlatePlacement } = {}
	for slotKey, plateId in rackPlacements do
		local slotNum = tonumber(slotKey)
		if slotNum then
			placementByPlateId[plateId] = { kind = "Rack", slot = slotNum }
		end
	end
	for slotKey, plateId in wallPlacements do
		local slotNum = tonumber(slotKey)
		if slotNum then
			placementByPlateId[plateId] = { kind = "Wall", slot = slotNum }
		end
	end
	for _, plate in cleanPlates do
		plate.placement = placementByPlateId[plate.id]
	end

	local drive=Progress.clean(src.drive)
	Progress.calendar(drive,now)
	carPlateId=Progress.reconcileMounts(drive,cleanPlates,carPlateId)
	local rawUpgrades = if typeof(src.upgrades) == "table" then (src.upgrades :: { [string]: unknown }) else {}
	local multiRollLevel = sanitizeNumber(rawUpgrades.multiRoll, 1, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL, true)
	local autoRollLevel = sanitizeNumber(rawUpgrades.autoRoll, 0, 0, EconomyConfig.MAX_AUTO_ROLL_LEVEL, true)
	local autoSellLevel = sanitizeNumber(rawUpgrades.autoSell, 0, 0, EconomyConfig.MAX_AUTO_SELL_LEVEL, true)
	local rackSectionsLevel = sanitizeNumber(rawUpgrades.rackSections, 1, 1, EconomyConfig.MAX_RACK_SECTIONS, true)
	local wallSlotsLevel = sanitizeNumber(rawUpgrades.wallSlots, 1, 1, EconomyConfig.MAX_WALL_SLOTS_LEVEL, true)
	local basementLevel = sanitizeNumber(rawUpgrades.basement, 0, 0, EconomyConfig.MAX_BASEMENT_LEVEL, true)
	local preservesLevel = sanitizeNumber(rawUpgrades.preserves, 0, 0, EconomyConfig.MAX_PRESERVES_LEVEL, true)
	local collectionCratesLevel = sanitizeNumber(rawUpgrades.collectionCrates, 0, 0, EconomyConfig.MAX_COLLECTION_CRATES_LEVEL, true)
	local secondFloorLevel = sanitizeNumber(rawUpgrades.secondFloor, 0, 0, EconomyConfig.MAX_SECOND_FLOOR_LEVEL, true)
	if (preservesLevel > 0 or collectionCratesLevel > 0) and basementLevel < 1 then
		basementLevel = 1
	end

	local rawUnlocks = if typeof(src.unlocks) == "table" then (src.unlocks :: { [string]: unknown }) else {}
	local autoRollUnlocked = (rawUnlocks.autoRoll == true) or (autoRollLevel >= 1)
	local autoSellUnlocked = (rawUnlocks.autoSell == true) or (autoSellLevel >= 1)
	if autoRollUnlocked and autoRollLevel < 1 then
		autoRollLevel = 1
	end
	if autoSellUnlocked and autoSellLevel < 1 then
		autoSellLevel = 1
	end

	local rawStats = if typeof(src.stats) == "table" then (src.stats :: { [string]: unknown }) else {}
	local createdAt = sanitizeNumber(rawStats.createdAt, 0, 0, 10_000_000_000, true)
	local isNewProfile = (createdAt == 0)
	if isNewProfile then
		createdAt = now
	end

	local rawAutomation = if typeof(src.automation) == "table" then (src.automation :: { [string]: unknown }) else {}
	local selectedRollCount = sanitizeNumber(rawAutomation.selectedRollCount, 1, 1, multiRollLevel, true)
	local autoSellEnabled = (rawAutomation.autoSellEnabled == true) and autoSellUnlocked
	local autoSellRarities = sanitizeAutoSellRarities(rawAutomation.autoSellRarities, autoSellLevel, isNewProfile)

	local totalCount = #cleanPlates
	for _, crate in cleanCrates do
		totalCount += #crate.plates
	end
	local minNextSeq = totalCount + 1
	local function scanMaxSeq(list: { PlateRecord })
		for _, plate in list do
			local suffix = string.match(plate.id, "^p_(%d+)$")
			if suffix then
				local seq = tonumber(suffix)
				if seq and seq >= minNextSeq then
					minNextSeq = seq + 1
				end
			end
		end
	end
	scanMaxSeq(cleanPlates)
	for _, crate in cleanCrates do
		scanMaxSeq(crate.plates)
	end
	local nextPlateSeq = sanitizeNumber(src.nextPlateSeq, minNextSeq, 1, 1_000_000_000, true)
	if nextPlateSeq < minNextSeq then
		nextPlateSeq = minNextSeq
	end

	return {
		dataVersion = ProfileConfig.DATA_VERSION,
		balance = sanitizeNumber(src.balance, defaults.balance, 0, EconomyConfig.MAX_BALANCE, true),
		xp = sanitizeNumber(src.xp, defaults.xp, 0, 1_000_000_000_000, true),
		level = sanitizeNumber(src.level, defaults.level, 1, 10_000, true),
		nextPlateSeq = nextPlateSeq,
		plates = cleanPlates,
		garageRackPlacements = rackPlacements,
		wallPlacements = wallPlacements,
		carPlateId = carPlateId,
		drive=drive,
		receipts=Progress.cleanReceipts(src.receipts),
		upgrades = {
			multiRoll = multiRollLevel,
			autoRoll = autoRollLevel,
			autoSell = autoSellLevel,
			rackSections = rackSectionsLevel,
			wallSlots = wallSlotsLevel,
			basement = basementLevel,
			preserves = preservesLevel,
			collectionCrates = collectionCratesLevel,
			secondFloor = secondFloorLevel,
			scanner = sanitizeNumber(rawUpgrades.scanner,0,0,#EconomyConfig.EQUIPMENT.scanner.values,true),
			supply = sanitizeNumber(rawUpgrades.supply,0,0,#EconomyConfig.EQUIPMENT.supply.values,true),
			appraisal = sanitizeNumber(rawUpgrades.appraisal,0,0,#EconomyConfig.EQUIPMENT.appraisal.values,true),
			contracts = sanitizeNumber(rawUpgrades.contracts,0,0,#EconomyConfig.EQUIPMENT.contracts.values,true),
		},
		unlocks = {
			autoRoll = autoRollUnlocked,
			autoSell = autoSellUnlocked,
		},
		automation = {
			selectedRollCount = selectedRollCount,
			autoSellEnabled = autoSellEnabled,
			autoSellLimit = sanitizeNumber(rawAutomation.autoSellLimit,0,0,10000000,true),
			keepPatterns = rawAutomation.keepPatterns == true,
			keepRegion = if type(rawAutomation.keepRegion)=="string" and string.match(rawAutomation.keepRegion,"^%d%d%d?$") then rawAutomation.keepRegion else "",
			autoSellRarities = autoSellRarities,
		},
		achievements = sanitizeIntMap(src.achievements, 64),
		stats = {
			totalRolled = sanitizeNumber(rawStats.totalRolled, 0, 0, 1_000_000_000, true),
			totalEarned = sanitizeNumber(rawStats.totalEarned, 0, 0, EconomyConfig.MAX_BALANCE, true),
			totalSpent = sanitizeNumber(rawStats.totalSpent, 0, 0, EconomyConfig.MAX_BALANCE, true),
			autoSold = sanitizeNumber(rawStats.autoSold,0,0,1000000000,true),
			autoRevenue = sanitizeNumber(rawStats.autoRevenue,0,0,EconomyConfig.MAX_BALANCE,true),
			totalSold = sanitizeNumber(rawStats.totalSold, 0, 0, 1_000_000_000, true),
			createdAt = createdAt,
			lastLoginAt = now,
		},
		cellarBuffs = cleanCellarBuffs,
		basementCrates = cleanCrates,
		shopInventory = sanitizeShopInventory(src.shopInventory),
		activeShopBuffs = sanitizeActiveShopBuffs(src.activeShopBuffs, now),
	}
end

-- Step-by-step migration handlers: migrations[n] upgrades v(n) -> v(n + 1).
local migrations: { [number]: (data: { [string]: any }, now: number) -> () } = {
	[1]=function(profile,_now)
		profile.drive=Progress.clean(profile.drive)
		profile.receipts=Progress.cleanReceipts(profile.receipts)
	end,
}

--- Migrates profile data forward to ProfileConfig.DATA_VERSION and validates it.
--- Rejects saves from a newer server version so older servers never corrupt newer data.
function ProfileSchema.migrateAndSanitize(raw: unknown, now: number): (boolean, PlayerProfile?, string?)
	if typeof(raw) ~= "table" then
		return true, ProfileSchema.createDefault(now), nil
	end

	local working = ProfileSchema.deepClone(raw) :: { [string]: any }
	local version = if typeof(working.dataVersion) == "number"
		then math.floor(working.dataVersion)
		else ProfileConfig.DATA_VERSION

	if version > ProfileConfig.DATA_VERSION then
		return false, nil, `FutureDataVersion({version} > {ProfileConfig.DATA_VERSION})`
	end

	while version < ProfileConfig.DATA_VERSION do
		local step = migrations[version]
		if step then
			local ok, err = pcall(step, working, now)
			if not ok then
				return false, nil, `MigrationError_v{version}: {err}`
			end
		end
		version += 1
		working.dataVersion = version
	end

	return true, ProfileSchema.reconcileAndSanitize(working, now), nil
end

--- Builds a read-only client-safe snapshot (deep cloned, without internal server counters).
function ProfileSchema.toClientSnapshot(profile: PlayerProfile): ProfileSnapshot
	return {
		dataVersion = profile.dataVersion,
		balance = profile.balance,
		xp = profile.xp,
		level = profile.level,
		plates = ProfileSchema.deepClone(profile.plates),
		garageRackPlacements = ProfileSchema.deepClone(profile.garageRackPlacements),
		wallPlacements = ProfileSchema.deepClone(profile.wallPlacements),
		carPlateId = profile.carPlateId,
		drive=ProfileSchema.deepClone(profile.drive),
		luckInfo=Luck.calculate(profile,os.time()),
		upgrades = ProfileSchema.deepClone(profile.upgrades),
		unlocks = ProfileSchema.deepClone(profile.unlocks),
		automation = ProfileSchema.deepClone(profile.automation),
		achievements = ProfileSchema.deepClone(profile.achievements),
		stats = ProfileSchema.deepClone(profile.stats),
		cellarBuffs = ProfileSchema.deepClone(profile.cellarBuffs),
		basementCrates = ProfileSchema.deepClone(profile.basementCrates),
		shopInventory = ProfileSchema.deepClone(profile.shopInventory),
		activeShopBuffs = ProfileSchema.deepClone(profile.activeShopBuffs),
	}
end

return ProfileSchema
