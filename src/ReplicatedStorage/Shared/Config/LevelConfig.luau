--!strict
--[[
	LevelConfig: Single source of truth for player XP requirements, XP gains from
	rolling / rare plates, and balanced permanent milestone perks.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)

type PlateRecord = GameTypes.PlateRecord

export type LevelMilestone = {
	level: number,
	title: string,
	description: string,
	luckBonus: number?,
	sellBonus: number?,
	rollDiscount: number?,
	wallIncomeBonus: number?,
}

export type LevelBonuses = {
	luckBonus: number,
	sellBonus: number,
	rollDiscount: number,
	wallIncomeBonus: number,
}

local LevelConfig = {}

LevelConfig.BASE_ROLL_XP = 10

local RARITY_BONUS_XP: { [string]: number } = {
	Common = 0,
	Uncommon = 8,
	Rare = 25,
	Epic = 80,
	Legendary = 250,
	Mythic = 1000,
}
LevelConfig.RARITY_BONUS_XP = table.freeze(RARITY_BONUS_XP)

local MILESTONES: { LevelMilestone } = {
	table.freeze({
		level = 5,
		title = "Перекуп-новичок",
		description = "+2% к цене продажи номеров",
		sellBonus = 0.02,
	}),
	table.freeze({
		level = 10,
		title = "Глаз-алмаз",
		description = "+1% к удаче редких и элитных номеров",
		luckBonus = 0.01,
	}),
	table.freeze({
		level = 15,
		title = "Свой на МРЭО",
		description = "-2% к стоимости каждой крутки",
		rollDiscount = 0.02,
	}),
	table.freeze({
		level = 20,
		title = "Фарт кооператива",
		description = "+1.5% к удаче (итого +2.5%)",
		luckBonus = 0.015,
	}),
	table.freeze({
		level = 25,
		title = "Оптовик ГСК",
		description = "+3% к цене продажи (итого +5%)",
		sellBonus = 0.03,
	}),
	table.freeze({
		level = 30,
		title = "Стена славы",
		description = "+5% к пассивному доходу со стены",
		wallIncomeBonus = 0.05,
	}),
	table.freeze({
		level = 40,
		title = "Прямой штамп",
		description = "-3% к стоимости крутки (итого -5%)",
		rollDiscount = 0.03,
	}),
	table.freeze({
		level = 50,
		title = "Золотая серия",
		description = "+2.5% к удаче (итого +5%)",
		luckBonus = 0.025,
	}),
	table.freeze({
		level = 75,
		title = "Авторитет рынка",
		description = "+5% к цене продажи (итого +10%)",
		sellBonus = 0.05,
	}),
	table.freeze({
		level = 100,
		title = "Легенда ГСК",
		description = "+3% к удаче (итого +8%)",
		luckBonus = 0.03,
	}),
}
LevelConfig.MILESTONES = table.freeze(MILESTONES)

--- Returns total XP required to advance from `level` to `level + 1`.
function LevelConfig.getXpForNextLevel(level: number): number
	local l = math.max(1, math.floor(level))
	return math.floor(120 + (l - 1) * 65 + ((l - 1) ^ 1.45) * 18)
end

--- Computes cumulative permanent passive bonuses unlocked at `level`.
function LevelConfig.getBonusesForLevel(level: number): LevelBonuses
	local clamped = math.max(1, math.floor(level))
	local bonuses: LevelBonuses = {
		luckBonus = 0,
		sellBonus = 0,
		rollDiscount = 0,
		wallIncomeBonus = 0,
	}

	for _, milestone in MILESTONES do
		if clamped >= milestone.level then
			bonuses.luckBonus += milestone.luckBonus or 0
			bonuses.sellBonus += milestone.sellBonus or 0
			bonuses.rollDiscount += milestone.rollDiscount or 0
			bonuses.wallIncomeBonus += milestone.wallIncomeBonus or 0
		end
	end

	return bonuses
end

--- Returns the next milestone strictly above `level`, or nil if all milestones are unlocked.
function LevelConfig.getNextMilestone(level: number): LevelMilestone?
	local clamped = math.max(1, math.floor(level))
	for _, milestone in MILESTONES do
		if milestone.level > clamped then
			return milestone
		end
	end
	return nil
end

--- Computes XP awarded for a generated batch of `plates` (base roll XP + rarity bonus).
function LevelConfig.getRollXpGain(plates: { PlateRecord }): number
	local total = 0
	for _, plate in plates do
		total += LevelConfig.BASE_ROLL_XP + (RARITY_BONUS_XP[plate.rarity] or 0)
	end
	return total
end

--- Computes XP awarded specifically from opening a single guaranteed rarity ticket.
function LevelConfig.getTicketXpGain(rarityId: string): number
	return LevelConfig.BASE_ROLL_XP + (RARITY_BONUS_XP[rarityId] or 0)
end

--- Applies `gain` XP to `(level, xp)`, returning `(newLevel, newXp, unlockedMilestones)`.
function LevelConfig.applyXp(level: number, xp: number, gain: number): (number, number, { LevelMilestone })
	local curLevel = math.max(1, math.floor(level))
	local curXp = math.max(0, math.floor(xp)) + math.max(0, math.floor(gain))
	local unlocked: { LevelMilestone } = {}

	while curLevel < 10_000 do
		local req = LevelConfig.getXpForNextLevel(curLevel)
		if curXp < req then
			break
		end
		curXp -= req
		curLevel += 1
		for _, milestone in MILESTONES do
			if milestone.level == curLevel then
				table.insert(unlocked, milestone)
			end
		end
	end

	return curLevel, curXp, unlocked
end

return table.freeze(LevelConfig)
