--!strict
--[[
	NotificationController: Unified client notification bus covering all game
	events (rolls, multi-rolls, low funds, manual/auto sales, upgrades, automation
	unlocks/toggles, and errors) through a single consistent UI pipeline.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")
local NetFolder = Shared:WaitForChild("Net")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local BasementConfig = require(ConfigFolder:WaitForChild("BasementConfig") :: ModuleScript)
local LevelConfig = require(ConfigFolder:WaitForChild("LevelConfig") :: ModuleScript)
local ShopConfig = require(ConfigFolder:WaitForChild("ShopConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)
local RemotesSchema = require(NetFolder:WaitForChild("RemotesSchema") :: ModuleScript)

local ClientRoot = script.Parent.Parent
local UIFolder = ClientRoot:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local ViewsFolder = UIFolder:WaitForChild("Views")
local NotificationsView = require(ViewsFolder:WaitForChild("NotificationsView") :: ModuleScript)

type PlateRecord = GameTypes.PlateRecord

export type NotificationCategory =
	"RollSuccess"
	| "MultiRollSuccess"
	| "InsufficientFunds"
	| "PlateSold"
	| "AutoSold"
	| "UpgradePurchased"
	| "AutomationUnlocked"
	| "MultiRollChanged"
	| "AutoRollStarted"
	| "AutoRollStopped"
	| "PreserveActivated"
	| "CrateUpdated"
	| "LevelUp"
	| "ShopPurchased"
	| "BuffActivated"
	| "TicketOpened"
	| "Teleport"
	| "OperationError"

type CategoryStyle = {
	tag: string,
	color: Color3,
	duration: number,
	iconKey: string,
}

local CATEGORY_STYLES: { [NotificationCategory]: CategoryStyle } = {
	RollSuccess = { tag = "НОМЕР", color = Theme.Colors.Info, duration = 3.2, iconKey = "icon_roll_press" },
	MultiRollSuccess = { tag = "МУЛЬТИКРУТКА", color = Theme.Colors.PrimaryAccent, duration = 3.6, iconKey = "icon_roll_press" },
	InsufficientFunds = { tag = "НЕТ СРЕДСТВ", color = Theme.Colors.Danger, duration = 4.0, iconKey = "icon_coin_rub" },
	PlateSold = { tag = "ПРОДАЖА", color = Theme.Colors.Success, duration = 3.0, iconKey = "icon_coin_rub" },
	AutoSold = { tag = "АВТОПРОДАЖА", color = Theme.Colors.AccentAmber, duration = 3.0, iconKey = "icon_autosell_tag" },
	UpgradePurchased = { tag = "УЛУЧШЕНИЕ", color = Theme.Colors.Success, duration = 3.6, iconKey = "icon_upgrade_wrench" },
	AutomationUnlocked = { tag = "РАЗБЛОКИРОВАНО", color = Theme.Colors.AccentAmber, duration = 4.2, iconKey = "icon_auto_turbo" },
	MultiRollChanged = { tag = "МОЩНОСТЬ", color = Theme.Colors.Info, duration = 2.8, iconKey = "icon_roll_press" },
	AutoRollStarted = { tag = "АВТОКРУТКА", color = Theme.Colors.Success, duration = 3.0, iconKey = "icon_auto_turbo" },
	AutoRollStopped = { tag = "АВТОКРУТКА", color = Theme.Colors.Warning, duration = 3.6, iconKey = "icon_auto_turbo" },
	PreserveActivated = { tag = "ЗАКАТКА", color = Theme.Colors.AccentAmber, duration = 4.0, iconKey = "icon_auto_turbo" },
	CrateUpdated = { tag = "ЯЩИК ПОДВАЛА", color = Theme.Colors.Info, duration = 3.0, iconKey = "icon_garage_box" },
	LevelUp = { tag = "УРОВЕНЬ", color = Theme.Colors.AccentAmber, duration = 4.5, iconKey = "icon_upgrade_wrench" },
	ShopPurchased = { tag = "ЧАЙНАЯ ЛАВКА", color = Theme.Colors.Success, duration = 3.2, iconKey = "icon_coin_rub" },
	BuffActivated = { tag = "БАФФ АКТИВЕН", color = Theme.Colors.Info, duration = 3.8, iconKey = "icon_auto_turbo" },
	TicketOpened = { tag = "БИЛЕТ", color = Theme.Colors.AccentAmber, duration = 5.2, iconKey = "icon_roll_press" },
	Teleport = { tag = "БОКС", color = Theme.Colors.PrimaryAccent, duration = 2.6, iconKey = "icon_teleport" },
	OperationError = { tag = "ОШИБКА", color = Theme.Colors.Danger, duration = 3.8, iconKey = "icon_lock" },
}

local ERROR_MESSAGES: { [string]: string } = {
	InsufficientFunds = "Недостаточно рублей для выполнения операции.",
	CollectionFull = "Коллекция заполнена — продайте лишние номера или сложите в ящики подвала.",
	PlateMounted = "Номер уже установлен. Снимите его с машины перед этим действием.",
	NotAtGarageComputer = "Подойдите к компьютеру внутри своего гаража.",
	NotInOwnBasement = "Спуститесь в подвал собственного гаража.",
	NotAtTeaShop = "Подойдите к Чайной лавке у шлагбаума, чтобы купить товар.",
	OutOfStock = "Товар закончился для всего лобби — ждите нового завоза.",
	StrongerBuffActive = "Сейчас уже действует более сильный чайный бафф этого типа.",
	ItemNotOwned = "Этого предмета нет в вашем инвентаре.",
	ShopInventoryFull = "Достигнут лимит хранения этого предмета (99 шт.).",
	MultiRollLevelTooLow = "Требуется повысить уровень мультикрутки.",
	AutoRollLocked = "Сначала разблокируйте автокрутку в улучшениях.",
	AutoSellLocked = "Сначала разблокируйте автопродажу в улучшениях.",
	PlateIsPlacedInGarage = "Сначала снимите номер со стеллажа или стены.",
	PlateMustBeOnRack = "Продавать можно только номера со стеллажа.",
	PlateIsLocked = "Номер защищён от продажи.",
	PlateAlreadyPlaced = "Этот номер уже размещён в гараже.",
	SlotOccupied = "Выбранный слот уже занят другим номером.",
	SlotLocked = "Этот слот ещё закрыт — купите расширение гаража в разделе «Улучшения».",
	NoFreeRackSlot = "Стеллаж заполнен — продайте лишние номера или откройте новую секцию в «Улучшения».",
	NoFreeWallSlot = "Все открытые места на Стене Почёта заняты — расширьте стену в «Улучшения».",
	SlotIndexRequired = "Не указано свободное место на стене.",
	RequirementNotMet = "Сначала выполните обязательное условие (откройте подвал гаража).",
	PreservesLocked = "Сначала откройте подвал и купите полку «Закатки удачи» в «Улучшения».",
	CrateLocked = "Этот ящик ещё не куплен — разблокируйте его в разделе «Улучшения».",
	MaxLevelReached = "Достигнут максимальный уровень улучшения.",
	PreserveOnCooldown = "Эта закатка ещё настаивается — подождите окончания таймера.",
	UnknownPreserve = "Выбран неизвестный рецепт закатки.",
	CrateFull = "Ящик заполнен (максимум 100 номеров).",
	CrateRuleMismatch = "Номер не подходит под серию или критерий этого ящика.",
	CrateRuleNotSet = "Сначала положите первый номер, чтобы задать серию ящика.",
	PlateNotTripleLetters = "Для этого критерия у номера должны быть 3 одинаковые буквы.",
	PlateNotTripleDigits = "Для этого критерия у номера должны быть 3 одинаковые цифры.",
	NoMatchingPlates = "На складе нет подходящих неразмещённых номеров.",
	RateLimited = "Слишком частые запросы. Подождите секунду.",
	DuplicateRequest = "Операция уже была обработана.",
	NoOwnedGarage = "У вас ещё нет назначенного гаража в ГСК.",
	CharacterNotAlive = "Персонаж сейчас недоступен для телепортации.",
}

local RARITY_RANK = EconomyConfig.RARITY_RANK

local NotificationController = {}
local audio=require(script.Parent.AudioController)

local connections: { RBXScriptConnection } = {}
local initialized = false

--- Dispatches a notification through the unified queue using category styling.
function NotificationController.push(
	category: NotificationCategory,
	title: string,
	message: string,
	accentOverride: Color3?,
	iconKeyOverride: string?,
	tagOverride: string?,
	durationOverride: number?,
	highlight: boolean?
)
	if category=="PlateSold" or category=="ShopPurchased" then audio.cue("sale")
	elseif category=="UpgradePurchased" or category=="LevelUp" then audio.cue("upgrade")
	elseif category=="OperationError" or category=="InsufficientFunds" then audio.cue("error") end
	local style = CATEGORY_STYLES[category] or CATEGORY_STYLES.OperationError
	NotificationsView.showToast({
		tag = tagOverride or style.tag,
		title = title,
		message = message,
		accentColor = accentOverride or style.color,
		duration = durationOverride or style.duration,
		iconKey = iconKeyOverride or style.iconKey,
		highlight = highlight,
	})
end

--- Maps a server error code to an InsufficientFunds or OperationError notification.
function NotificationController.notifyErrorCode(errorCode: string, fallbackMessage: string?)
	local category: NotificationCategory = if errorCode == "InsufficientFunds"
		then "InsufficientFunds"
		else "OperationError"
	local title = if category == "InsufficientFunds" then "Недостаточно средств" else "Операция отклонена"
	local message = ERROR_MESSAGES[errorCode] or fallbackMessage or `Код ошибки: {errorCode}`
	local iconOverride: string? = nil
	if errorCode == "NotAtGarageComputer" or errorCode == "NoOwnedGarage" or errorCode == "CharacterNotAlive" then
		iconOverride = "icon_teleport"
	elseif errorCode == "InsufficientFunds" then
		iconOverride = "icon_coin_rub"
	end
	NotificationController.push(category, title, message, nil, iconOverride)
end

--- Pushes a notification confirming teleportation to the player's garage computer.
function NotificationController.notifyTeleported(garageNumber: string?)
	local title = if garageNumber and #garageNumber > 0
		then `Переход в бокс №{garageNumber}`
		else "Переход к компьютеру"
	NotificationController.push(
		"Teleport",
		title,
		"Вы у рабочего места в своём гараже.",
		nil,
		"icon_teleport"
	)
end

--- Formats and pushes notifications for a manual or automated roll result.
function NotificationController.notifyRollResult(result: { [string]: any })
	if not result or result.ok ~= true then
		NotificationController.notifyErrorCode(tostring(result and result.error or "RollFailed"))
		return
	end

	local kept = (result.keptPlates or result.plates or {}) :: { PlateRecord }
	local autoSold = (result.autoSoldPlates or {}) :: { { plate: PlateRecord, soldPrice: number } }
	local totalCount = #kept + #autoSold

	if #kept > 0 then
		local bestPlate = kept[1]
		for _, p in kept do
			if (RARITY_RANK[p.rarity] or 1) > (RARITY_RANK[bestPlate.rarity] or 1) then
				bestPlate = p
			end
		end
		local bestRank = RARITY_RANK[bestPlate.rarity] or 1
		local isRarePlus = bestRank >= 3
		local raritySpec = EconomyConfig.RARITIES[bestPlate.rarity]
		local rarityName = if raritySpec then raritySpec.displayName else bestPlate.rarity
		local accent = Theme.getRarityColor(bestPlate.rarity)
		local bestText = PlateFormatter.formatFull(bestPlate.letters, bestPlate.digits, bestPlate.region)

		if totalCount > 1 then
			local autoNote = if #autoSold > 0
				then ` · автопродано {#autoSold} (+{Theme.formatCurrency(result.totalAutoSoldValue or 0)})`
				else ""
			if isRarePlus then
				NotificationController.push(
					"MultiRollSuccess",
					`{bestText} ({rarityName})`,
					`Крутка ×{totalCount}: в коллекцию {#kept}{autoNote}`,
					accent,
					"icon_roll_press",
					string.upper(rarityName),
					if bestRank >= 6 then 6.5 elseif bestRank >= 5 then 5.5 else 4.5,
					true
				)
			else
				NotificationController.push(
					"MultiRollSuccess",
					`Получено номеров: {totalCount}`,
					`В коллекцию: {#kept} (лучший: {bestText}, {rarityName}){autoNote}`,
					accent,
					"icon_roll_press"
				)
			end
		else
			if isRarePlus then
				NotificationController.push(
					"RollSuccess",
					bestText,
					`Редкий дроп ({rarityName}) добавлен в коллекцию`,
					accent,
					"icon_roll_press",
					string.upper(rarityName),
					if bestRank >= 6 then 6.5 elseif bestRank >= 5 then 5.5 else 4.5,
					true
				)
			else
				NotificationController.push(
					"RollSuccess",
					`Выбит номер ({rarityName})`,
					bestText,
					accent,
					"icon_roll_press"
				)
			end
		end
	elseif #autoSold > 0 then
		local earned = result.totalAutoSoldValue or 0
		NotificationController.push(
			"AutoSold",
			`Автопродажа сработала ({#autoSold} шт.)`,
			`Начислено +{Theme.formatCurrency(earned)}`,
			Theme.Colors.AccentAmber,
			"icon_autosell_tag"
		)
	end

	if result.leveledUp == true and typeof(result.newLevel) == "number" then
		NotificationController.notifyLevelUp(
			result.newLevel :: number,
			result.unlockedMilestones :: { LevelConfig.LevelMilestone }?
		)
	end
end

--- Pushes a level-up celebration toast (including any milestone perks unlocked).
function NotificationController.notifyLevelUp(newLevel: number, unlockedMilestones: { LevelConfig.LevelMilestone }?)
	local perksText = ""
	if typeof(unlockedMilestones) == "table" and #unlockedMilestones > 0 then
		local parts: { string } = {}
		for _, m in unlockedMilestones do
			table.insert(parts, m.description)
		end
		perksText = ` · Перк: {table.concat(parts, "; ")}`
	end
	NotificationController.push(
		"LevelUp",
		`Новый уровень: {newLevel}!`,
		`Поздравляем с повышением{perksText}`,
		Theme.Colors.AccentAmber,
		"icon_upgrade_wrench",
		"УРОВЕНЬ",
		4.8,
		true
	)
end

--- Pushes a confirmation toast when an item is purchased from the Tea Shop.
function NotificationController.notifyShopBought(itemId: string)
	local spec = ShopConfig.getItem(itemId)
	local title = if spec then spec.title else itemId
	local accent = if spec then spec.accentColor else Theme.Colors.Success
	NotificationController.push(
		"ShopPurchased",
		`Куплено: {title}`,
		"Предмет добавлен в ваш инвентарь (можно активировать в любой момент).",
		accent,
		"icon_coin_rub"
	)
end

--- Pushes a notification when activating a Tea Shop buff or guaranteed rarity ticket.
function NotificationController.notifyShopUsed(res: { [string]: any })
	local itemId = if typeof(res.itemId) == "string" then (res.itemId :: string) else ""
	local spec = ShopConfig.getItem(itemId)
	if res.kind == "Ticket" and res.plate then
		local plate = res.plate :: PlateRecord
		local fullText = PlateFormatter.formatFull(plate.letters, plate.digits, plate.region)
		local raritySpec = EconomyConfig.RARITIES[plate.rarity]
		local rarityName = if raritySpec then raritySpec.displayName else plate.rarity
		local accent = Theme.getRarityColor(plate.rarity)
		local slotNum = res.slotIndex or "?"
		NotificationController.push(
			"TicketOpened",
			fullText,
			`Билет выбил {rarityName} номер! Размещён на стеллаж (слот №{slotNum}).`,
			accent,
			"icon_roll_press",
			string.upper(rarityName),
			5.5,
			true
		)
		if res.leveledUp == true and typeof(res.newLevel) == "number" then
			NotificationController.notifyLevelUp(
				res.newLevel :: number,
				res.unlockedMilestones :: { LevelConfig.LevelMilestone }?
			)
		end
	elseif spec then
		NotificationController.push(
			"BuffActivated",
			`Активировано: {spec.title}`,
			spec.description,
			spec.accentColor,
			"icon_auto_turbo"
		)
	end
end

--- Pushes a manual plate sale notification.
function NotificationController.notifyPlateSold(plateText: string, amount: number)
	NotificationController.push(
		"PlateSold",
		"Номер продан",
		`{plateText} продан за +{Theme.formatCurrency(amount)}`
	)
end

--- Pushes an upgrade purchase or automation unlock notification.
function NotificationController.notifyUpgradePurchased(upgradeId: string, newLevel: number)
	local def = (UpgradeConfig.DEFINITIONS :: { [string]: UpgradeConfig.UpgradeDefinition })[upgradeId]
	local title = if def then def.title else upgradeId
	local effectText = if def then def.describeLevel(newLevel) else `Уровень {newLevel}`

	if (upgradeId == "autoRoll" or upgradeId == "autoSell") and newLevel == 1 then
		NotificationController.push(
			"AutomationUnlocked",
			`Разблокировано: {title}`,
			effectText
		)
	else
		NotificationController.push(
			"UpgradePurchased",
			`Улучшено: {title} (Ур. {newLevel})`,
			effectText
		)
	end
end

--- Pushes a notification when active multi-roll power setting is changed.
function NotificationController.notifyMultiRollChanged(newCount: number)
	local cost = EconomyConfig.getRollCost(newCount) or (EconomyConfig.ROLL_COST * newCount)
	NotificationController.push(
		"MultiRollChanged",
		`Мощность крутки: ×{newCount}`,
		`Стоимость одной операции: {Theme.formatCurrency(cost)}`
	)
end

--- Pushes a notification when a Lucky Preserve buff is activated in the basement.
function NotificationController.notifyPreserveActivated(preserveId: string)
	local spec = BasementConfig.getPreserve(preserveId)
	if not spec then
		return
	end
	local mins = math.floor(spec.durationSeconds / 60)
	local secs = spec.durationSeconds % 60
	NotificationController.push(
		"PreserveActivated",
		`Закатка открыта: {spec.title}`,
		`{spec.shortHudLabel} (действует {string.format("%02d:%02d", mins, secs)})`,
		spec.jarColor
	)
end

--- Pushes a notification when plate(s) are stored in a basement collection crate.
function NotificationController.notifyCrateStored(crateIndex: number, movedCount: number, crateCount: number)
	NotificationController.push(
		"CrateUpdated",
		`Ящик №{crateIndex} обновлён`,
		`Убрано номеров: {movedCount} · В ящике: {crateCount}/100`
	)
end

--- Pushes a notification when a plate is returned from a basement crate to inventory.
function NotificationController.notifyCrateWithdrawn(crateIndex: number, plateText: string)
	NotificationController.push(
		"CrateUpdated",
		`Номер возвращён на склад`,
		`{plateText} перенесён из ящика №{crateIndex} в основную коллекцию`
	)
end

--- Mounts the notification UI and subscribes to server notification/automation events.
function NotificationController.init()
	if initialized then
		return
	end
	initialized = true

	NotificationsView.mount()

	local remotesRoot = ReplicatedStorage:WaitForChild(RemotesSchema.ROOT_FOLDER_NAME)
	local eventsFolder = remotesRoot:WaitForChild(RemotesSchema.EVENTS_FOLDER_NAME)

	local notifyEvent = eventsFolder:WaitForChild(RemotesSchema.Events.Notify) :: RemoteEvent
	local autoRollStateEvent = eventsFolder:WaitForChild(RemotesSchema.Events.AutoRollStateChanged) :: RemoteEvent
	local autoRollTickEvent = eventsFolder:WaitForChild(RemotesSchema.Events.AutoRollTick) :: RemoteEvent

	table.insert(
		connections,
		notifyEvent.OnClientEvent:Connect(function(payload: unknown)
			if typeof(payload) ~= "table" then
				return
			end
			local data = payload :: { [string]: unknown }
			local msg = if typeof(data.message) == "string" then (data.message :: string) else nil
			if not msg then
				return
			end
			-- AutoRollStateChanged already renders structured start/stop/low-funds toasts
			if string.find(msg, "Автокрутка остановлена", 1, true) then
				return
			end

			local explicitCat = if typeof(data.category) == "string"
				and CATEGORY_STYLES[data.category :: NotificationCategory] ~= nil
				then (data.category :: NotificationCategory)
				else nil
			local title = if typeof(data.title) == "string" then (data.title :: string) else "Уведомление"
			local level = if typeof(data.level) == "string" then (data.level :: string) else "Info"

			local category: NotificationCategory = explicitCat
				or (if level == "Error" then "OperationError" elseif level == "Warning" then "AutoRollStopped" else "RollSuccess")
			NotificationController.push(category, title, msg)
		end)
	)

	table.insert(
		connections,
		autoRollStateEvent.OnClientEvent:Connect(function(active: unknown, reason: unknown)
			if typeof(active) ~= "boolean" then
				return
			end
			local reasonStr = if typeof(reason) == "string" then (reason :: string) else nil
			if active == true then
				NotificationController.push(
					"AutoRollStarted",
					"Автокрутка запущена",
					"Оборудование в гараже работает в автоматическом режиме."
				)
			elseif reasonStr == "InsufficientFunds" then
				NotificationController.push(
					"InsufficientFunds",
					"Автокрутка остановлена",
					"Недостаточно средств для следующего цикла."
				)
			elseif reasonStr == "UserDisabled" then
				NotificationController.push(
					"AutoRollStopped",
					"Автокрутка остановлена",
					"Автоматический режим выключен вручную."
				)
			elseif reasonStr then
				local reasonDesc = ERROR_MESSAGES[reasonStr] or `Причина: {reasonStr}`
				NotificationController.push("AutoRollStopped", "Автокрутка остановлена", reasonDesc)
			end
		end)
	)

	table.insert(
		connections,
		autoRollTickEvent.OnClientEvent:Connect(function(tickResult: unknown)
			if typeof(tickResult) == "table" then
				NotificationController.notifyRollResult(tickResult :: { [string]: any })
				local window=require(UIFolder.Laptop.LaptopWindow)
				if window.isOpen() and window.getActivePage()=="Roll" then
					require(UIFolder.Laptop.Pages.RollPage).showServerRollResult(tickResult :: {[string]:any})
				else
					audio.cue("win")
				end
			end
		end)
	)
end

return NotificationController
