--!strict
--[[
	UpgradeConfig: Expandable, data-driven definitions for all equipment and
	automation upgrades. Reads authoritative costs and parameters from EconomyConfig
	so there is a single economic source of truth.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)

export type UpgradeKind = GameTypes.UpgradeKind
export type PlayerProfile = GameTypes.PlayerProfile
export type ProfileSnapshot = GameTypes.ProfileSnapshot

export type UnlockRequirement = {
	upgradeId: UpgradeKind,
	minLevel: number,
}

export type UpgradeDefinition = {
	id: UpgradeKind,
	title: string,
	description: string,
	minLevel: number,
	maxLevel: number,
	unlockRequirement: UnlockRequirement?,
	describeLevel: (level: number) -> string,
}

export type UpgradeStatusInfo = {
	id: UpgradeKind,
	title: string,
	description: string,
	currentLevel: number,
	maxLevel: number,
	isMaxLevel: boolean,
	isUnlocked: boolean,
	nextLevel: number?,
	nextCost: number?,
	currentEffectText: string,
	nextEffectText: string?,
}

local UpgradeConfig = {}

local UPGRADE_ORDER: { UpgradeKind } = {
	"supply", "appraisal", "contracts", "scanner",
	"multiRoll",
	"autoRoll",
	"autoSell",
	"rackSections",
	"wallSlots",
	"basement",
	"preserves",
	"collectionCrates",
	"secondFloor",
}
UpgradeConfig.UPGRADE_ORDER = table.freeze(UPGRADE_ORDER)

local GARAGE_UPGRADE_ORDER: { UpgradeKind } = {
	"rackSections",
	"wallSlots",
	"basement",
	"preserves",
	"collectionCrates",
	"secondFloor",
}
UpgradeConfig.GARAGE_UPGRADE_ORDER = table.freeze(GARAGE_UPGRADE_ORDER)

local DEFINITIONS: { [UpgradeKind]: UpgradeDefinition } = {
	multiRoll = table.freeze({
		id = "multiRoll" :: UpgradeKind,
		title = "Мультикрутка",
		description = "Увеличивает максимальное количество одновременно получаемых номеров за одну операцию.",
		minLevel = 1,
		maxLevel = EconomyConfig.MAX_MULTI_ROLL_LEVEL,
		unlockRequirement = nil,
		describeLevel = function(level: number): string
			local spec = EconomyConfig.MULTI_ROLL_LEVELS[level]
			local count = if spec then spec.count else 1
			return `{count} ном. за крутку ({EconomyConfig.ROLL_COST * count} {EconomyConfig.CURRENCY_SYMBOL})`
		end,
	}),
	autoRoll = table.freeze({
		id = "autoRoll" :: UpgradeKind,
		title = "Автокрутка",
		description = "Разблокирует автоматическую крутку номеров в активной сессии и ускоряет интервал циклов.",
		minLevel = 0,
		maxLevel = EconomyConfig.MAX_AUTO_ROLL_LEVEL,
		unlockRequirement = nil,
		describeLevel = function(level: number): string
			if level <= 0 then
				return "Заблокировано"
			end
			local spec = EconomyConfig.AUTO_ROLL_LEVELS[level]
			local interval = if spec and spec.intervalSeconds then spec.intervalSeconds else 4.0
			return string.format("Активна · интервал %.2f сек", interval)
		end,
	}),
	autoSell = table.freeze({
		id = "autoSell" :: UpgradeKind,
		title = "Автопродажа",
		description = "Разблокирует автоматическую продажу новых номеров по фильтру редкостей и повышает скупку.",
		minLevel = 0,
		maxLevel = EconomyConfig.MAX_AUTO_SELL_LEVEL,
		unlockRequirement = nil,
		describeLevel = function(level: number): string
			if level <= 0 then
				return "Заблокировано"
			elseif level == 1 then
				return "Фильтр: Обычные и Необычные"
			else
				local spec = EconomyConfig.AUTO_SELL_LEVELS[level]
				local pct = if spec then math.round(spec.bonusMultiplier * 100) else 0
				return `Фильтр: до Редких · +{pct}% к автопродаже`
			end
		end,
	}),
	scanner = table.freeze({
		id = "scanner" :: UpgradeKind, title = "Сканер удачи", description = "Повышает шанс редких номеров",
		minLevel = 0, maxLevel = #EconomyConfig.EQUIPMENT.scanner.values, unlockRequirement = nil,
		describeLevel = function(level:number):string
			return "+"..(EconomyConfig.EQUIPMENT.scanner.values[level] or 0).."% к удаче"
		end,
	}),
	supply = table.freeze({
		id = "supply" :: UpgradeKind, title = "Снабжение", description = "экономии на крутке",
		minLevel = 0, maxLevel = #EconomyConfig.EQUIPMENT.supply.values, unlockRequirement = nil,
		describeLevel = function(level:number):string
			return tostring(EconomyConfig.EQUIPMENT.supply.values[level] or 0).."% экономии на крутке"
		end,
	}),
	appraisal = table.freeze({
		id = "appraisal" :: UpgradeKind, title = "Оценщик", description = "к продаже",
		minLevel = 0, maxLevel = #EconomyConfig.EQUIPMENT.appraisal.values, unlockRequirement = nil,
		describeLevel = function(level:number):string
			return tostring(EconomyConfig.EQUIPMENT.appraisal.values[level] or 0).."% к продаже"
		end,
	}),
	contracts = table.freeze({
		id = "contracts" :: UpgradeKind, title = "Контракты ГСК", description = "к доходу стены",
		minLevel = 0, maxLevel = #EconomyConfig.EQUIPMENT.contracts.values, unlockRequirement = nil,
		describeLevel = function(level:number):string
			return tostring(EconomyConfig.EQUIPMENT.contracts.values[level] or 0).."% к доходу стены"
		end,
	}),
	rackSections = table.freeze({
		id = "rackSections" :: UpgradeKind,
		title = "Секции стеллажа",
		description = "Устанавливает дополнительные секции стеллажа для хранения номеров в гараже.",
		minLevel = 1,
		maxLevel = EconomyConfig.MAX_RACK_SECTIONS,
		unlockRequirement = nil,
		describeLevel = function(level: number): string
			local sections = math.clamp(level, 1, EconomyConfig.MAX_RACK_SECTIONS)
			return `{sections} секц. ({sections * EconomyConfig.SLOTS_PER_RACK_SECTION} мест)`
		end,
	}),
	wallSlots = table.freeze({
		id = "wallSlots" :: UpgradeKind,
		title = "Стена Почёта",
		description = "Открывает новые места на Стене Почёта для пассивного дохода с лучших номеров.",
		minLevel = 1,
		maxLevel = EconomyConfig.MAX_WALL_SLOTS_LEVEL,
		unlockRequirement = nil,
		describeLevel = function(level: number): string
			local slots = math.clamp(level, 1, EconomyConfig.MAX_WALL_SLOTS_LEVEL)
			return `{slots} мест на стене`
		end,
	}),
	basement = table.freeze({
		id = "basement" :: UpgradeKind,
		title = "Подвал гаража",
		description = "Прорубает лестницу и открывает тёплый подвал гаража (доступ к закаткам и ящикам).",
		minLevel = 0,
		maxLevel = EconomyConfig.MAX_BASEMENT_LEVEL,
		unlockRequirement = nil,
		describeLevel = function(level: number): string
			if level >= 1 then
				return "Открыт спуск в подвал"
			end
			return "Нет подвала"
		end,
	}),
	preserves = table.freeze({
		id = "preserves" :: UpgradeKind,
		title = "Закатки удачи",
		description = "Устанавливает в подвале полку с домашними закатками (баффы удачи и наценки).",
		minLevel = 0,
		maxLevel = EconomyConfig.MAX_PRESERVES_LEVEL,
		unlockRequirement = table.freeze({
			upgradeId = "basement" :: UpgradeKind,
			minLevel = 1,
		}),
		describeLevel = function(level: number): string
			if level >= 1 then
				return "Полка закаток в подвале"
			end
			return "Закрыто"
		end,
	}),
	collectionCrates = table.freeze({
		id = "collectionCrates" :: UpgradeKind,
		title = "Ящики коллекций",
		description = "Ставит в подвале вместительные ящики (по 100 номеров в каждом по сериям и регионам).",
		minLevel = 0,
		maxLevel = EconomyConfig.MAX_COLLECTION_CRATES_LEVEL,
		unlockRequirement = table.freeze({
			upgradeId = "basement" :: UpgradeKind,
			minLevel = 1,
		}),
		describeLevel = function(level: number): string
			if level <= 0 then
				return "Нет ящиков"
			end
			local crates = math.clamp(level, 0, EconomyConfig.MAX_COLLECTION_CRATES_LEVEL)
			return `{crates} ящ. ({crates * 100} мест)`
		end,
	}),
	secondFloor = table.freeze({
		id = "secondFloor" :: UpgradeKind,
		title = "Второй этаж",
		description = "Надстраивает VIP-мансарду над гаражом с бильярдом, баром, лаунж-зоной и +25% к доходу со Стены Почёта.",
		minLevel = 0,
		maxLevel = EconomyConfig.MAX_SECOND_FLOOR_LEVEL,
		unlockRequirement = nil,
		describeLevel = function(level: number): string
			if level >= 1 then
				return "VIP-этаж открыт (+25% к стене)"
			end
			return "1 этаж (обычная крыша)"
		end,
	}),
}
UpgradeConfig.DEFINITIONS = table.freeze(DEFINITIONS)

type ProfileWithUpgrades = PlayerProfile | ProfileSnapshot

--- Returns unlocked rack sections count (`1..5`) for `profile`.
function UpgradeConfig.getUnlockedRackSections(profile: ProfileWithUpgrades?): number
	local upgrades = if profile and profile.upgrades then profile.upgrades else nil
	local raw = if upgrades and typeof(upgrades.rackSections) == "number" then upgrades.rackSections else 1
	return math.clamp(math.floor(raw), 1, EconomyConfig.MAX_RACK_SECTIONS)
end

--- Returns unlocked rack slot capacity (`25..125`) for `profile`.
function UpgradeConfig.getUnlockedRackSlots(profile: ProfileWithUpgrades?): number
	return UpgradeConfig.getUnlockedRackSections(profile) * EconomyConfig.SLOTS_PER_RACK_SECTION
end

--- Returns unlocked Wall of Fame slot count (`1..6`) for `profile`.
function UpgradeConfig.getUnlockedWallSlots(profile: ProfileWithUpgrades?): number
	local upgrades = if profile and profile.upgrades then profile.upgrades else nil
	local raw = if upgrades and typeof(upgrades.wallSlots) == "number" then upgrades.wallSlots else 1
	return math.clamp(math.floor(raw), 1, EconomyConfig.MAX_WALL_SLOTS_LEVEL)
end

--- Returns true if the garage basement hatch/room is unlocked.
function UpgradeConfig.isBasementUnlocked(profile: ProfileWithUpgrades?): boolean
	local upgrades = if profile and profile.upgrades then profile.upgrades else nil
	local raw = if upgrades and typeof(upgrades.basement) == "number" then upgrades.basement else 0
	return raw >= 1
end

--- Returns true if both the basement and Lucky Preserves shelf are unlocked.
function UpgradeConfig.isPreservesUnlocked(profile: ProfileWithUpgrades?): boolean
	if not UpgradeConfig.isBasementUnlocked(profile) then
		return false
	end
	local upgrades = if profile and profile.upgrades then profile.upgrades else nil
	local raw = if upgrades and typeof(upgrades.preserves) == "number" then upgrades.preserves else 0
	return raw >= 1
end

--- Returns unlocked basement collection crates count (`0..4`) for `profile`.
function UpgradeConfig.getUnlockedCrateCount(profile: ProfileWithUpgrades?): number
	if not UpgradeConfig.isBasementUnlocked(profile) then
		return 0
	end
	local upgrades = if profile and profile.upgrades then profile.upgrades else nil
	local raw = if upgrades and typeof(upgrades.collectionCrates) == "number" then upgrades.collectionCrates else 0
	return math.clamp(math.floor(raw), 0, EconomyConfig.MAX_COLLECTION_CRATES_LEVEL)
end

--- Returns true if the garage's furnished VIP 2nd floor is unlocked.
function UpgradeConfig.isSecondFloorUnlocked(profile: ProfileWithUpgrades?): boolean
	local upgrades = if profile and profile.upgrades then profile.upgrades else nil
	local raw = if upgrades and typeof(upgrades.secondFloor) == "number" then upgrades.secondFloor else 0
	return raw >= 1
end

--- Checks whether an upgrade's unlock prerequisite is satisfied for `profile`.
function UpgradeConfig.meetsRequirement(profile: PlayerProfile, def: UpgradeDefinition): boolean
	if not def.unlockRequirement then
		return true
	end
	local req = def.unlockRequirement
	local currentReqLevel = (profile.upgrades :: { [string]: number })[req.upgradeId] or 0
	return currentReqLevel >= req.minLevel
end

--- Builds a read-only status summary for a given upgrade and player profile.
function UpgradeConfig.getStatusForProfile(profile: PlayerProfile, upgradeId: UpgradeKind): UpgradeStatusInfo?
	local def = DEFINITIONS[upgradeId]
	if not def then
		return nil
	end

	local currentLevel = (profile.upgrades :: { [string]: number })[upgradeId] or def.minLevel
	currentLevel = math.clamp(currentLevel, def.minLevel, def.maxLevel)

	local isMax = currentLevel >= def.maxLevel
	local isUnlocked = UpgradeConfig.meetsRequirement(profile, def)
	local nextLevel: number? = if isMax then nil else currentLevel + 1
	local nextCost: number? = if nextLevel then EconomyConfig.getUpgradeCost(upgradeId, nextLevel) else nil

	return {
		id = upgradeId,
		title = def.title,
		description = def.description,
		currentLevel = currentLevel,
		maxLevel = def.maxLevel,
		isMaxLevel = isMax,
		isUnlocked = isUnlocked,
		nextLevel = nextLevel,
		nextCost = nextCost,
		currentEffectText = def.describeLevel(currentLevel),
		nextEffectText = if nextLevel then def.describeLevel(nextLevel) else nil,
	}
end

return table.freeze(UpgradeConfig)
