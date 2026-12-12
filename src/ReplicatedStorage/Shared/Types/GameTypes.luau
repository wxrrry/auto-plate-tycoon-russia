--!strict
--[[
	GameTypes: Shared type definitions for player profiles, plate records,
	upgrades, unlocks, automation settings, garage placements, and snapshots.
]]

export type RarityId =
	"Common"
	| "Uncommon"
	| "Rare"
	| "Epic"
	| "Legendary"
	| "Mythic"

export type UpgradeKind =
	"multiRoll"
	| "autoRoll"
	| "autoSell"
	| "rackSections"
	| "wallSlots"
	| "basement"
	| "preserves"
	| "collectionCrates"
	| "secondFloor"
	| "scanner" | "supply" | "appraisal" | "contracts"

export type SlotKind = "Rack" | "Wall"

export type PlateTypeId =
	"Civilian"
	| "Police"
	| "Taxi"
	| "Military"
	| "Diplomatic"
	| "Transit"

export type PlatePlacement = {
	kind: SlotKind,
	slot: number,
}

export type PlateRecord = {
	id: string,
	text: string?,
	letters: string,
	digits: string,
	region: string,
	rarity: RarityId | string,
	plateType: (PlateTypeId | string)?,
	priceVariance: number?,
	luck: number?,
	paid: boolean?,
	bound: boolean?,
	rolledAt: number,
	locked: boolean?,
	placement: PlatePlacement?,
}

export type UpgradeLevels = {
	multiRoll: number,
	autoRoll: number,
	autoSell: number,
	rackSections: number,
	wallSlots: number,
	basement: number,
	preserves: number,
	collectionCrates: number,
	secondFloor: number,
	scanner: number, supply: number, appraisal: number, contracts: number,
}

export type PlayerUnlocks = {
	autoRoll: boolean,
	autoSell: boolean,
}

export type AutomationSettings = {
	selectedRollCount: number,
	autoSellEnabled: boolean,
	autoSellLimit: number, keepPatterns: boolean, keepRegion: string,
	autoSellRarities: { [string]: boolean },
}

export type CrateRuleKind =
	"Any"
	| "Region"
	| "Letters"
	| "Digits"
	| "TripleLetters"
	| "TripleDigits"

export type CrateRule = {
	kind: CrateRuleKind,
	value: string,
}

export type BasementCrateData = {
	rule: CrateRule?,
	plates: { PlateRecord },
}

export type CellarBuffState = {
	activeId: string?,
	expiresAt: number,
	cooldowns: { [string]: number },
}

export type ShopEffectKind = "luck" | "sell" | "rollDiscount" | "autoRollSpeed"

export type ActiveShopBuff = {
	itemId: string,
	effectKind: ShopEffectKind,
	value: number,
	expiresAt: number,
}

export type ShopOffer = {
	itemId: string,
	stock: number,
	maxStock: number,
	price: number,
}

export type ShopStateSnapshot = {
	restockId: number,
	nextRestockAt: number,
	serverNow: number,
	offers: { ShopOffer },
}

export type LeaderboardScope = "Global" | "Server"
export type LeaderboardCategory = "Balance" | "Level" | "Collection"

export type LeaderboardEntry = {
	rank: number,
	userId: number,
	displayName: string,
	value: number,
	extraText: string?,
}

export type LeaderboardResponse = {
	ok: boolean,
	error: string?,
	scope: LeaderboardScope,
	category: LeaderboardCategory,
	entries: { LeaderboardEntry },
	myRank: number?,
	myValue: number?,
	isFallback: boolean?,
	updatedAt: number?,
}

export type PlayerStats = {
	totalRolled: number,
	totalEarned: number,
	totalSpent: number,
	totalSold: number,
	autoSold: number, autoRevenue: number,
	createdAt: number,
	lastLoginAt: number,
}

export type Drive = {
 workshop:{[string]:number},
 cars:{[string]:{levels:{[string]:number},paint:number}}, mounts:{[string]:string}, selected:string,
 parts:number, stars:number, tokens:number, passes:{[string]:boolean}, paintOwned:boolean,
 boostAllowed:boolean?,boostUntil:number,dailyUntil:number,day:number,roll:number,sell:number,rollClaim:boolean,sellClaim:boolean,
 season:number,seasonRolls:number,claimed:{[string]:boolean},pendingPlates:number,
}
export type PlayerProfile = {
	drive:Drive,
	receipts:{[string]:boolean},
	dataVersion: number,
	balance: number,
	xp: number,
	level: number,
	nextPlateSeq: number,
	plates: { PlateRecord },
	-- String keys ("1".."125" and "1".."6") prevent DataStore sparse-array errors.
	garageRackPlacements: { [string]: string },
	carPlateId: string?,
	wallPlacements: { [string]: string },
	upgrades: UpgradeLevels,
	unlocks: PlayerUnlocks,
	automation: AutomationSettings,
	achievements: { [string]: number },
	stats: PlayerStats,
	cellarBuffs: CellarBuffState,
	-- String keys ("1".."4") prevent DataStore sparse-array errors.
	basementCrates: { [string]: BasementCrateData },
	shopInventory: { [string]: number },
	activeShopBuffs: { ActiveShopBuff },
}

export type ProfileSnapshot = {
	drive:Drive,
	luckInfo:any,
	dataVersion: number,
	balance: number,
	xp: number,
	level: number,
	plates: { PlateRecord },
	garageRackPlacements: { [string]: string },
	carPlateId: string?,
	wallPlacements: { [string]: string },
	upgrades: UpgradeLevels,
	unlocks: PlayerUnlocks,
	automation: AutomationSettings,
	achievements: { [string]: number },
	stats: PlayerStats,
	cellarBuffs: CellarBuffState,
	basementCrates: { [string]: BasementCrateData },
	shopInventory: { [string]: number },
	activeShopBuffs: { ActiveShopBuff },
}

return {}
