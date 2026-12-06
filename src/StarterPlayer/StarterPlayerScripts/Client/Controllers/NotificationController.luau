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
	| "OperationError"

type CategoryStyle = {
	tag: string,
	color: Color3,
	duration: number,
}

local CATEGORY_STYLES: { [NotificationCategory]: CategoryStyle } = {
	RollSuccess = { tag = "НОМЕР", color = Theme.Colors.Info, duration = 3.2 },
	MultiRollSuccess = { tag = "МУЛЬТИКРУТКА", color = Theme.Colors.Primary, duration = 3.6 },
	InsufficientFunds = { tag = "НЕТ СРЕДСТВ", color = Theme.Colors.Danger, duration = 4.0 },
	PlateSold = { tag = "ПРОДАЖА", color = Theme.Colors.Success, duration = 3.0 },
	AutoSold = { tag = "АВТОПРОДАЖА", color = Theme.Colors.AccentAmber, duration = 3.0 },
	UpgradePurchased = { tag = "УЛУЧШЕНИЕ", color = Theme.Colors.Success, duration = 3.6 },
	AutomationUnlocked = { tag = "РАЗБЛОКИРОВАНО", color = Theme.Colors.AccentAmber, duration = 4.2 },
	MultiRollChanged = { tag = "МОЩНОСТЬ", color = Theme.Colors.Info, duration = 2.8 },
	AutoRollStarted = { tag = "АВТОКРУТКА", color = Theme.Colors.Success, duration = 3.0 },
	AutoRollStopped = { tag = "АВТОКРУТКА", color = Theme.Colors.Warning, duration = 3.6 },
	PreserveActivated = { tag = "ЗАКАТКА", color = Theme.Colors.AccentAmber, duration = 4.0 },
	CrateUpdated = { tag = "ЯЩИК ПОДВАЛА", color = Theme.Colors.Info, duration = 3.0 },
	OperationError = { tag = "ОШИБКА", color = Theme.Colors.Danger, duration = 3.8 },
}

local ERROR_MESSAGES: { [string]: string } = {
	InsufficientFunds = "Недостаточно рублей для выполнения операции.",
	CollectionFull = "Коллекция заполнена — продайте лишние номера или сложите в ящики подвала.",
	NotAtGarageComputer = "Подойдите к компьютеру внутри своего гаража.",
	NotInOwnBasement = "Спуститесь в подвал собственного гаража.",
	MultiRollLevelTooLow = "Требуется повысить уровень мультикрутки.",
	AutoRollLocked = "Сначала разблокируйте автокрутку в улучшениях.",
	AutoSellLocked = "Сначала разблокируйте автопродажу в улучшениях.",
	PlateIsPlacedInGarage = "Сначала снимите номер со стеллажа или стены.",
	PlateIsLocked = "Номер защищён от продажи (снимите замок).",
	PlateAlreadyPlaced = "Этот номер уже размещён в гараже.",
	SlotOccupied = "Выбранный слот уже занят другим номером.",
	NoFreeRackSlot = "На стеллаже нет свободных слотов.",
	NoFreeWallSlot = "Все 6 мест на стене славы уже заняты.",
	SlotIndexRequired = "Не указано свободное место на стене.",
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
}

local RARITY_RANK: { [string]: number } = {
	Common = 1,
	Uncommon = 2,
	Rare = 3,
	Epic = 4,
	Legendary = 5,
}

local NotificationController = {}

local connections: { RBXScriptConnection } = {}
local initialized = false

--- Dispatches a notification through the unified queue using category styling.
function NotificationController.push(
	category: NotificationCategory,
	title: string,
	message: string,
	accentOverride: Color3?
)
	local style = CATEGORY_STYLES[category] or CATEGORY_STYLES.OperationError
	NotificationsView.showToast({
		tag = style.tag,
		title = title,
		message = message,
		accentColor = accentOverride or style.color,
		duration = style.duration,
	})
end

--- Maps a server error code to an InsufficientFunds or OperationError notification.
function NotificationController.notifyErrorCode(errorCode: string, fallbackMessage: string?)
	local category: NotificationCategory = if errorCode == "InsufficientFunds"
		then "InsufficientFunds"
		else "OperationError"
	local title = if category == "InsufficientFunds" then "Недостаточно средств" else "Операция отклонена"
	local message = ERROR_MESSAGES[errorCode] or fallbackMessage or `Код ошибки: {errorCode}`
	NotificationController.push(category, title, message)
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
		local raritySpec = EconomyConfig.RARITIES[bestPlate.rarity]
		local rarityName = if raritySpec then raritySpec.displayName else bestPlate.rarity
		local accent = Theme.getRarityColor(bestPlate.rarity)
		local bestText = PlateFormatter.formatFull(bestPlate.letters, bestPlate.digits, bestPlate.region)

		if totalCount > 1 then
			local autoNote = if #autoSold > 0
				then ` · автопродано {#autoSold} (+{Theme.formatCurrency(result.totalAutoSoldValue or 0)})`
				else ""
			NotificationController.push(
				"MultiRollSuccess",
				`Получено номеров: {totalCount}`,
				`В коллекцию: {#kept} (лучший: {bestText}, {rarityName}){autoNote}`,
				accent
			)
		else
			NotificationController.push(
				"RollSuccess",
				`Выбит номер ({rarityName})`,
				bestText,
				accent
			)
		end
	elseif #autoSold > 0 then
		local earned = result.totalAutoSoldValue or 0
		NotificationController.push(
			"AutoSold",
			`Автопродажа сработала ({#autoSold} шт.)`,
			`Начислено +{Theme.formatCurrency(earned)}`,
			Theme.Colors.AccentAmber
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
			end
		end)
	)
end

return NotificationController
