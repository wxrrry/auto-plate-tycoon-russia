--!strict
--[[
	ShopConfig: Configuration for the Tea Shop ("Чайная лавка") near the KPP barrier.
	Defines restock cadence (2h 13m), tiered consumable buffs, rare guaranteed-rarity
	tickets (Epic/Legendary/Mythic priced above tier sell averages to prevent exploit),
	per-restock server stock generation, and buff formatting helpers.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)

type RarityId = GameTypes.RarityId
type ShopEffectKind = GameTypes.ShopEffectKind
type ShopOffer = GameTypes.ShopOffer

export type ShopItemKind = "Buff" | "Ticket"

export type ShopItemSpec = {
	id: string,
	kind: ShopItemKind,
	title: string,
	subtitle: string,
	description: string,
	tier: number,
	badgeText: string,
	accentColor: Color3,
	price: number,
	appearChance: number,
	minStock: number,
	maxStock: number,
	effectKind: ShopEffectKind?,
	value: number?,
	durationSeconds: number?,
	targetRarity: RarityId?,
}

local ShopConfig = {}

-- 2 hours 13 minutes (7980 seconds)
ShopConfig.RESTOCK_INTERVAL_SECONDS = 2 * 3600 + 13 * 60
ShopConfig.MAX_STACK_PER_ITEM = 99
ShopConfig.MAX_BUFF_EXTENSION_SECONDS = 1800
ShopConfig.MIN_OFFERS_PER_RESTOCK = 4

local ITEM_ORDER: { string } = {
	"tea_luck_1",
	"tea_luck_2",
	"tea_luck_3",
	"tea_sell_1",
	"tea_sell_2",
	"tea_sell_3",
	"tea_discount_1",
	"tea_discount_2",
	"tea_speed_1",
	"tea_speed_2",
	"ticket_epic",
	"ticket_legendary",
	"ticket_mythic",
}
ShopConfig.ITEM_ORDER = table.freeze(ITEM_ORDER)

local ITEMS: { [string]: ShopItemSpec } = {
	tea_luck_1 = table.freeze({
		id = "tea_luck_1",
		kind = "Buff" :: ShopItemKind,
		title = "Чай удачи I",
		subtitle = "Бафф удачи · 5 мин",
		description = "×1.5 к шансу редких и элитных номеров при крутках",
		tier = 1,
		badgeText = "×1.5 УДАЧА",
		accentColor = Color3.fromRGB(68, 178, 108),
		price = 3500,
		appearChance = 0.85,
		minStock = 4,
		maxStock = 6,
		effectKind = "luck" :: ShopEffectKind,
		value = 0.5,
		durationSeconds = 300,
	}),
	tea_luck_2 = table.freeze({
		id = "tea_luck_2",
		kind = "Buff" :: ShopItemKind,
		title = "Чай удачи II",
		subtitle = "Крепкий бафф · 5 мин",
		description = "×2.0 к шансу редких и элитных номеров при крутках",
		tier = 2,
		badgeText = "×2.0 УДАЧА",
		accentColor = Color3.fromRGB(56, 172, 246),
		price = 8000,
		appearChance = 0.45,
		minStock = 2,
		maxStock = 4,
		effectKind = "luck" :: ShopEffectKind,
		value = 1.0,
		durationSeconds = 300,
	}),
	tea_luck_3 = table.freeze({
		id = "tea_luck_3",
		kind = "Buff" :: ShopItemKind,
		title = "Чай удачи III",
		subtitle = "Элитный сбор · 4 мин",
		description = "×3.0 к шансу редких и элитных номеров при крутках",
		tier = 3,
		badgeText = "×3.0 УДАЧА",
		accentColor = Color3.fromRGB(196, 140, 250),
		price = 18000,
		appearChance = 0.15,
		minStock = 1,
		maxStock = 2,
		effectKind = "luck" :: ShopEffectKind,
		value = 2.0,
		durationSeconds = 240,
	}),
	tea_sell_1 = table.freeze({
		id = "tea_sell_1",
		kind = "Buff" :: ShopItemKind,
		title = "Наценка перекупа I",
		subtitle = "Бафф продажи · 5 мин",
		description = "+25% к цене продажи любых номеров (ручной и авто)",
		tier = 1,
		badgeText = "+25% ПРОДАЖА",
		accentColor = Color3.fromRGB(245, 194, 46),
		price = 4000,
		appearChance = 0.80,
		minStock = 4,
		maxStock = 6,
		effectKind = "sell" :: ShopEffectKind,
		value = 0.25,
		durationSeconds = 300,
	}),
	tea_sell_2 = table.freeze({
		id = "tea_sell_2",
		kind = "Buff" :: ShopItemKind,
		title = "Наценка перекупа II",
		subtitle = "Бафф продажи · 5 мин",
		description = "+50% к цене продажи любых номеров (ручной и авто)",
		tier = 2,
		badgeText = "+50% ПРОДАЖА",
		accentColor = Color3.fromRGB(245, 152, 38),
		price = 10000,
		appearChance = 0.40,
		minStock = 2,
		maxStock = 3,
		effectKind = "sell" :: ShopEffectKind,
		value = 0.50,
		durationSeconds = 300,
	}),
	tea_sell_3 = table.freeze({
		id = "tea_sell_3",
		kind = "Buff" :: ShopItemKind,
		title = "Наценка перекупа III",
		subtitle = "Особый договор · 3 мин",
		description = "+100% к цене продажи любых номеров (ручной и авто)",
		tier = 3,
		badgeText = "+100% ПРОДАЖА",
		accentColor = Color3.fromRGB(255, 108, 128),
		price = 24000,
		appearChance = 0.12,
		minStock = 1,
		maxStock = 2,
		effectKind = "sell" :: ShopEffectKind,
		value = 1.00,
		durationSeconds = 180,
	}),
	tea_discount_1 = table.freeze({
		id = "tea_discount_1",
		kind = "Buff" :: ShopItemKind,
		title = "Талон штамповки I",
		subtitle = "Скидка круток · 5 мин",
		description = "-15% к стоимости крутки номеров на весь таймер",
		tier = 1,
		badgeText = "-15% ЦЕНА",
		accentColor = Color3.fromRGB(56, 189, 248),
		price = 3500,
		appearChance = 0.75,
		minStock = 4,
		maxStock = 6,
		effectKind = "rollDiscount" :: ShopEffectKind,
		value = 0.15,
		durationSeconds = 300,
	}),
	tea_discount_2 = table.freeze({
		id = "tea_discount_2",
		kind = "Buff" :: ShopItemKind,
		title = "Талон штамповки II",
		subtitle = "Оптовый талон · 4 мин",
		description = "-30% к стоимости крутки номеров на весь таймер",
		tier = 2,
		badgeText = "-30% ЦЕНА",
		accentColor = Color3.fromRGB(26, 164, 230),
		price = 9000,
		appearChance = 0.30,
		minStock = 2,
		maxStock = 3,
		effectKind = "rollDiscount" :: ShopEffectKind,
		value = 0.30,
		durationSeconds = 240,
	}),
	tea_speed_1 = table.freeze({
		id = "tea_speed_1",
		kind = "Buff" :: ShopItemKind,
		title = "Турбо-чай I",
		subtitle = "Ускорение · 5 мин",
		description = "Ускоряет интервал автокрутки на 20%",
		tier = 1,
		badgeText = "УСКОР. 20%",
		accentColor = Color3.fromRGB(52, 211, 153),
		price = 3500,
		appearChance = 0.70,
		minStock = 3,
		maxStock = 5,
		effectKind = "autoRollSpeed" :: ShopEffectKind,
		value = 0.20,
		durationSeconds = 300,
	}),
	tea_speed_2 = table.freeze({
		id = "tea_speed_2",
		kind = "Buff" :: ShopItemKind,
		title = "Турбо-чай II",
		subtitle = "Двойной эспрессо · 4 мин",
		description = "Ускоряет интервал автокрутки на 35%",
		tier = 2,
		badgeText = "УСКОР. 35%",
		accentColor = Color3.fromRGB(16, 185, 129),
		price = 8500,
		appearChance = 0.25,
		minStock = 1,
		maxStock = 3,
		effectKind = "autoRollSpeed" :: ShopEffectKind,
		value = 0.35,
		durationSeconds = 240,
	}),
	ticket_epic = table.freeze({
		id = "ticket_epic",
		kind = "Ticket" :: ShopItemKind,
		title = "Билет «Эпический номер»",
		subtitle = "Гарант редкости · Epic",
		description = "Активация выдаёт случайный Эпический номер прямо на свободный слот стеллажа",
		tier = 2,
		badgeText = "БИЛЕТ EPIC",
		accentColor = Color3.fromRGB(168, 85, 247),
		price = 10000,
		appearChance = 0.50,
		minStock = 2,
		maxStock = 4,
		targetRarity = "Epic" :: RarityId,
	}),
	ticket_legendary = table.freeze({
		id = "ticket_legendary",
		kind = "Ticket" :: ShopItemKind,
		title = "Билет «Легендарный номер»",
		subtitle = "Гарант редкости · Legendary",
		description = "Активация выдаёт случайный Легендарный номер прямо на свободный слот стеллажа",
		tier = 3,
		badgeText = "БИЛЕТ LEGENDARY",
		accentColor = Color3.fromRGB(245, 176, 38),
		price = 30000,
		appearChance = 0.20,
		minStock = 1,
		maxStock = 2,
		targetRarity = "Legendary" :: RarityId,
	}),
	ticket_mythic = table.freeze({
		id = "ticket_mythic",
		kind = "Ticket" :: ShopItemKind,
		title = "Билет «Мифический номер»",
		subtitle = "Гарант редкости · Mythic",
		description = "Активация выдаёт случайный Мифический номер прямо на свободный слот стеллажа",
		tier = 4,
		badgeText = "БИЛЕТ MYTHIC",
		accentColor = Color3.fromRGB(255, 72, 98),
		price = 140000,
		appearChance = 0.05,
		minStock = 1,
		maxStock = 1,
		targetRarity = "Mythic" :: RarityId,
	}),
}
ShopConfig.ITEMS = table.freeze(ITEMS)

--- Returns ShopItemSpec for `itemId`, or nil if unknown.
function ShopConfig.getItem(itemId: string?): ShopItemSpec?
	if typeof(itemId) ~= "string" then
		return nil
	end
	return ITEMS[itemId]
end

--- Formats a concise human-readable label for an active buff effect.
function ShopConfig.describeEffect(effectKind: ShopEffectKind, value: number): string
	if effectKind == "luck" then
		return string.format("Удача ×%.1f", 1 + value)
	elseif effectKind == "sell" then
		return `Продажа +{math.round(value * 100)}%`
	elseif effectKind == "rollDiscount" then
		return `Крутка -{math.round(value * 100)}%`
	elseif effectKind == "autoRollSpeed" then
		return `Авто -{math.round(value * 100)}%`
	end
	return "Бафф"
end

--- Generates randomized server-shared stock offers for one restock cycle.
--- Guarantees at least `MIN_OFFERS_PER_RESTOCK` buff items while keeping rare ticket odds strict.
function ShopConfig.generateRestockOffers(rngOverride: Random?): { ShopOffer }
	local rng = rngOverride or Random.new()
	local offers: { ShopOffer } = {}
	local included: { [string]: boolean } = {}

	for _, itemId in ITEM_ORDER do
		local spec = ITEMS[itemId]
		if spec and rng:NextNumber() <= spec.appearChance then
			local stock = rng:NextInteger(spec.minStock, spec.maxStock)
			included[itemId] = true
			table.insert(offers, {
				itemId = spec.id,
				stock = stock,
				maxStock = stock,
				price = spec.price,
			})
		end
	end

	-- Guarantee at least MIN_OFFERS_PER_RESTOCK buff items if RNG under-rolled
	if #offers < ShopConfig.MIN_OFFERS_PER_RESTOCK then
		local fallbackBuffs: { ShopItemSpec } = {}
		for _, itemId in ITEM_ORDER do
			local spec = ITEMS[itemId]
			if spec and spec.kind == "Buff" and not included[itemId] then
				table.insert(fallbackBuffs, spec)
			end
		end
		-- Shuffle deterministically via provided RNG
		for i = #fallbackBuffs, 2, -1 do
			local j = rng:NextInteger(1, i)
			fallbackBuffs[i], fallbackBuffs[j] = fallbackBuffs[j], fallbackBuffs[i]
		end
		for _, spec in fallbackBuffs do
			if #offers >= ShopConfig.MIN_OFFERS_PER_RESTOCK then
				break
			end
			local stock = rng:NextInteger(spec.minStock, spec.maxStock)
			included[spec.id] = true
			table.insert(offers, {
				itemId = spec.id,
				stock = stock,
				maxStock = stock,
				price = spec.price,
			})
		end
	end

	return offers
end

return table.freeze(ShopConfig)
