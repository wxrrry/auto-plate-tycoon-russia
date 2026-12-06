--!strict
--[[
	AutomationPage: Dedicated Automation control center ("Автоматизация").
	Handles locked state messaging (unlock source, cost, benefits), live ON/OFF
	control of online auto-roll, speed upgrade progression, and auto-sell rarity
	filter configuration with protected/level-gated clarity.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)

local Theme = require(script.Parent.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent.Parent:WaitForChild("Components")
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type UpgradeKind = GameTypes.UpgradeKind

export type AutomationCallbacks = {
	onToggleAutoRoll: (nextEnabled: boolean) -> (),
	onToggleAutoSell: (nextEnabled: boolean) -> (),
	onUpdateAutoSellRarities: (raritiesMap: { [string]: boolean }) -> (),
	onPurchaseUpgrade: (upgradeId: UpgradeKind) -> (),
}

type RarityFilterRow = {
	rarityId: string,
	statusLabel: TextLabel,
	toggleButton: UiWidgets.ButtonHandle,
}

local AutomationPage = {}

local callbacks: AutomationCallbacks? = nil
local mounted = false

-- Auto-roll controls
local arStatusBadge: Frame? = nil
local arStatusText: TextLabel? = nil
local arLockedBox: Frame? = nil
local arUnlockCostLabel: TextLabel? = nil
local arUnlockBtn: UiWidgets.ButtonHandle? = nil
local arUnlockedBox: Frame? = nil
local arInfoLabel: TextLabel? = nil
local arToggleBtn: UiWidgets.ButtonHandle? = nil
local arUpgradeBtn: UiWidgets.ButtonHandle? = nil

-- Auto-sell controls
local asStatusBadge: Frame? = nil
local asStatusText: TextLabel? = nil
local asLockedBox: Frame? = nil
local asUnlockCostLabel: TextLabel? = nil
local asUnlockBtn: UiWidgets.ButtonHandle? = nil
local asUnlockedBox: Frame? = nil
local asInfoLabel: TextLabel? = nil
local asToggleBtn: UiWidgets.ButtonHandle? = nil
local asUpgradeBtn: UiWidgets.ButtonHandle? = nil
local rarityRows: { RarityFilterRow } = {}

local cachedAutoRollActive = false
local cachedAutoSellEnabled = false
local cachedAutoSellRarities: { [string]: boolean } = {}

local function buildLockedPanel(
	parent: Frame,
	title: string,
	unlockHint: string,
	benefitsText: string,
	onUnlockClick: () -> ()
): (Frame, TextLabel, UiWidgets.ButtonHandle)
	local box = Instance.new("Frame")
	box.BackgroundColor3 = Theme.Colors.LockedBg
	box.BorderSizePixel = 0
	box.Size = UDim2.new(1, 0, 0, 0)
	box.AutomaticSize = Enum.AutomaticSize.Y
	box.LayoutOrder = 2
	Theme.addCorner(box, Theme.Radii.Small)
	Theme.addStroke(box, Theme.Colors.Border, 1, 0.15)
	Theme.addPadding(box, 12, 12)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = box

	local lockTitle = Instance.new("TextLabel")
	lockTitle.BackgroundTransparency = 1
	lockTitle.Size = UDim2.new(1, 0, 0, 18)
	lockTitle.Text = `Функция закрыта — {title}`
	lockTitle.TextColor3 = Theme.Colors.AccentAmber
	lockTitle.Font = Theme.Fonts.Bold
	lockTitle.TextSize = 13
	lockTitle.TextXAlignment = Enum.TextXAlignment.Left
	lockTitle.LayoutOrder = 1
	lockTitle.Parent = box

	local reqLbl = Instance.new("TextLabel")
	reqLbl.BackgroundTransparency = 1
	reqLbl.Size = UDim2.new(1, 0, 0, 0)
	reqLbl.AutomaticSize = Enum.AutomaticSize.Y
	reqLbl.TextWrapped = true
	reqLbl.Text = unlockHint
	reqLbl.TextColor3 = Theme.Colors.TextPrimary
	reqLbl.Font = Theme.Fonts.SemiBold
	reqLbl.TextSize = 12
	reqLbl.TextXAlignment = Enum.TextXAlignment.Left
	reqLbl.LayoutOrder = 2
	reqLbl.Parent = box

	local benLbl = Instance.new("TextLabel")
	benLbl.BackgroundTransparency = 1
	benLbl.Size = UDim2.new(1, 0, 0, 0)
	benLbl.AutomaticSize = Enum.AutomaticSize.Y
	benLbl.TextWrapped = true
	benLbl.Text = benefitsText
	benLbl.TextColor3 = Theme.Colors.TextSecondary
	benLbl.Font = Theme.Fonts.Regular
	benLbl.TextSize = 11
	benLbl.TextXAlignment = Enum.TextXAlignment.Left
	benLbl.LayoutOrder = 3
	benLbl.Parent = box

	local costLbl = Instance.new("TextLabel")
	costLbl.BackgroundTransparency = 1
	costLbl.Size = UDim2.new(1, 0, 0, 16)
	costLbl.Text = "Стоимость разблокировки: —"
	costLbl.TextColor3 = Theme.Colors.AccentAmber
	costLbl.Font = Theme.Fonts.Bold
	costLbl.TextSize = 12
	costLbl.TextXAlignment = Enum.TextXAlignment.Left
	costLbl.LayoutOrder = 4
	costLbl.Parent = box

	local btn = UiWidgets.createButton({
		name = "UnlockButton",
		text = "Разблокировать",
		size = UDim2.new(1, 0, 0, 36),
		bgColor = Theme.Colors.Primary,
		textColor = Theme.Colors.TextPrimary,
		layoutOrder = 5,
	})
	btn.button.Parent = box
	btn.button.Activated:Connect(onUnlockClick)

	box.Parent = parent
	return box, costLbl, btn
end

--- Mounts AutomationPage inside `parentScroll`.
function AutomationPage.mount(parentScroll: ScrollingFrame, cb: AutomationCallbacks)
	if mounted then
		return
	end
	mounted = true
	callbacks = cb

	-- 1. AUTO-ROLL SECTION
	local arCard, arBody = UiWidgets.createSectionCard(
		"AutoRollCard",
		"Автопилот крутки номеров",
		1,
		"Автоматическая генерация номеров по расписанию с выбранной мощностью серии.",
		"Turbo",
		Theme.Colors.Success
	)
	arCard.Parent = parentScroll

	local arBadge, arBadgeTxt = UiWidgets.createBadge("StatusBadge", "ЗАБЛОКИРОВАНО", Theme.Colors.LockedBg, Theme.Colors.Locked)
	arBadge.LayoutOrder = 1
	arBadge.Parent = arBody
	arStatusBadge = arBadge
	arStatusText = arBadgeTxt

	arLockedBox, arUnlockCostLabel, arUnlockBtn = buildLockedPanel(
		arBody,
		"требуется улучшение «Автокрутка»",
		"Что открывает: покупка 1 уровня в разделе «Улучшения» (или прямо здесь).",
		"Преимущества: автоматически запускает крутки с выбранной мощностью (×1..×5), работает в активной сессии, безопасно останавливается при нехватке рублей или заполнении коллекции.",
		function()
			if callbacks then
				callbacks.onPurchaseUpgrade("autoRoll")
			end
		end
	)

	local arBox = Instance.new("Frame")
	arBox.Name = "UnlockedControls"
	arBox.BackgroundTransparency = 1
	arBox.Size = UDim2.new(1, 0, 0, 0)
	arBox.AutomaticSize = Enum.AutomaticSize.Y
	arBox.LayoutOrder = 3
	arBox.Visible = false
	arBox.Parent = arBody
	arUnlockedBox = arBox

	local arLayout = Instance.new("UIListLayout")
	arLayout.FillDirection = Enum.FillDirection.Vertical
	arLayout.SortOrder = Enum.SortOrder.LayoutOrder
	arLayout.Padding = UDim.new(0, 8)
	arLayout.Parent = arBox

	local arInfo = Instance.new("TextLabel")
	arInfo.BackgroundTransparency = 1
	arInfo.Size = UDim2.new(1, 0, 0, 0)
	arInfo.AutomaticSize = Enum.AutomaticSize.Y
	arInfo.TextWrapped = true
	arInfo.Text = ""
	arInfo.TextColor3 = Theme.Colors.TextSecondary
	arInfo.Font = Theme.Fonts.SemiBold
	arInfo.TextSize = 12
	arInfo.TextXAlignment = Enum.TextXAlignment.Left
	arInfo.LayoutOrder = 1
	arInfo.Parent = arBox
	arInfoLabel = arInfo

	local arBtnRow = Instance.new("Frame")
	arBtnRow.BackgroundTransparency = 1
	arBtnRow.Size = UDim2.new(1, 0, 0, 38)
	arBtnRow.LayoutOrder = 2
	arBtnRow.Parent = arBox

	local arRowLayout = Instance.new("UIListLayout")
	arRowLayout.FillDirection = Enum.FillDirection.Horizontal
	arRowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	arRowLayout.Padding = UDim.new(0, 8)
	arRowLayout.Parent = arBtnRow

	local arToggle = UiWidgets.createButton({
		name = "ToggleAutoRollBtn",
		text = "Включить автокрутку",
		size = UDim2.new(0.5, -4, 1, 0),
		bgColor = Theme.Colors.Success,
		textColor = Theme.Colors.TextDark,
		iconKind = "Turbo",
		iconColor = Theme.Colors.TextDark,
		layoutOrder = 1,
	})
	arToggle.button.Parent = arBtnRow
	arToggle.button.Activated:Connect(function()
		if callbacks then
			callbacks.onToggleAutoRoll(not cachedAutoRollActive)
		end
	end)
	arToggleBtn = arToggle

	local arUpgrade = UiWidgets.createButton({
		name = "UpgradeAutoRollBtn",
		text = "Ускорить",
		size = UDim2.new(0.5, -4, 1, 0),
		bgColor = Theme.Colors.Primary,
		textColor = Theme.Colors.TextPrimary,
		iconKind = "Wrench",
		layoutOrder = 2,
	})
	arUpgrade.button.Parent = arBtnRow
	arUpgrade.button.Activated:Connect(function()
		if callbacks then
			callbacks.onPurchaseUpgrade("autoRoll")
		end
	end)
	arUpgradeBtn = arUpgrade

	-- 2. AUTO-SELL SECTION
	local asCard, asBody = UiWidgets.createSectionCard(
		"AutoSellCard",
		"Автоматический скуп номеров",
		2,
		"Мгновенная продажа выбранных редкостей при выпуске; Эпические и Легендарные защищены.",
		"Sell",
		Theme.Colors.AccentAmber
	)
	asCard.Parent = parentScroll

	local asBadge, asBadgeTxt = UiWidgets.createBadge("StatusBadge", "ЗАБЛОКИРОВАНО", Theme.Colors.LockedBg, Theme.Colors.Locked)
	asBadge.LayoutOrder = 1
	asBadge.Parent = asBody
	asStatusBadge = asBadge
	asStatusText = asBadgeTxt

	asLockedBox, asUnlockCostLabel, asUnlockBtn = buildLockedPanel(
		asBody,
		"требуется улучшение «Автопродажа»",
		"Что открывает: покупка 1 уровня в разделе «Улучшения» (или прямо здесь).",
		"Преимущества: мгновенно продаёт новые выпадающие номера выбранных редкостей (Обычные и Необычные на Ур.1, Редкие на Ур.2, +20% дохода на Ур.3). Редкие Эпические и Легендарные защищены.",
		function()
			if callbacks then
				callbacks.onPurchaseUpgrade("autoSell")
			end
		end
	)

	local asBox = Instance.new("Frame")
	asBox.Name = "UnlockedControls"
	asBox.BackgroundTransparency = 1
	asBox.Size = UDim2.new(1, 0, 0, 0)
	asBox.AutomaticSize = Enum.AutomaticSize.Y
	asBox.LayoutOrder = 3
	asBox.Visible = false
	asBox.Parent = asBody
	asUnlockedBox = asBox

	local asLayout = Instance.new("UIListLayout")
	asLayout.FillDirection = Enum.FillDirection.Vertical
	asLayout.SortOrder = Enum.SortOrder.LayoutOrder
	asLayout.Padding = UDim.new(0, 8)
	asLayout.Parent = asBox

	local asInfo = Instance.new("TextLabel")
	asInfo.BackgroundTransparency = 1
	asInfo.Size = UDim2.new(1, 0, 0, 0)
	asInfo.AutomaticSize = Enum.AutomaticSize.Y
	asInfo.TextWrapped = true
	asInfo.Text = ""
	asInfo.TextColor3 = Theme.Colors.TextSecondary
	asInfo.Font = Theme.Fonts.SemiBold
	asInfo.TextSize = 12
	asInfo.TextXAlignment = Enum.TextXAlignment.Left
	asInfo.LayoutOrder = 1
	asInfo.Parent = asBox
	asInfoLabel = asInfo

	local asBtnRow = Instance.new("Frame")
	asBtnRow.BackgroundTransparency = 1
	asBtnRow.Size = UDim2.new(1, 0, 0, 38)
	asBtnRow.LayoutOrder = 2
	asBtnRow.Parent = asBox

	local asRowLayout = Instance.new("UIListLayout")
	asRowLayout.FillDirection = Enum.FillDirection.Horizontal
	asRowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	asRowLayout.Padding = UDim.new(0, 8)
	asRowLayout.Parent = asBtnRow

	local asToggle = UiWidgets.createButton({
		name = "ToggleAutoSellBtn",
		text = "Автопродажа: ВЫКЛ",
		size = UDim2.new(0.5, -4, 1, 0),
		bgColor = Theme.Colors.SurfaceElevated,
		textColor = Theme.Colors.TextPrimary,
		iconKind = "Sell",
		layoutOrder = 1,
	})
	asToggle.button.Parent = asBtnRow
	asToggle.button.Activated:Connect(function()
		if callbacks then
			callbacks.onToggleAutoSell(not cachedAutoSellEnabled)
		end
	end)
	asToggleBtn = asToggle

	local asUpgrade = UiWidgets.createButton({
		name = "UpgradeAutoSellBtn",
		text = "Улучшить автопродажу",
		size = UDim2.new(0.5, -4, 1, 0),
		bgColor = Theme.Colors.Primary,
		textColor = Theme.Colors.TextPrimary,
		iconKind = "Wrench",
		layoutOrder = 2,
	})
	asUpgrade.button.Parent = asBtnRow
	asUpgrade.button.Activated:Connect(function()
		if callbacks then
			callbacks.onPurchaseUpgrade("autoSell")
		end
	end)
	asUpgradeBtn = asUpgrade

	local rulesHeader = Instance.new("TextLabel")
	rulesHeader.BackgroundTransparency = 1
	rulesHeader.Size = UDim2.new(1, 0, 0, 18)
	rulesHeader.Text = "Правила обработки новых номеров по редкостям:"
	rulesHeader.TextColor3 = Theme.Colors.TextPrimary
	rulesHeader.Font = Theme.Fonts.Bold
	rulesHeader.TextSize = 12
	rulesHeader.TextXAlignment = Enum.TextXAlignment.Left
	rulesHeader.LayoutOrder = 3
	rulesHeader.Parent = asBox

	for idx, rarityId in EconomyConfig.RARITY_ORDER do
		local spec = EconomyConfig.RARITIES[rarityId]
		local rarityColor = Theme.getRarityColor(rarityId)
		local row = Instance.new("Frame")
		row.Name = `RarityRule_{rarityId}`
		row.BackgroundColor3 = Theme.Colors.SurfaceElevated
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, 0, 0, 42)
		row.LayoutOrder = 3 + idx
		Theme.addCorner(row, Theme.Radii.Small)
		Theme.addStroke(row, rarityColor, 1, 0.35)
		Theme.addPadding(row, 6, 10)
		row.Parent = asBox

		local dot = Instance.new("Frame")
		dot.Size = UDim2.fromOffset(8, 8)
		dot.Position = UDim2.new(0, 0, 0.5, -4)
		dot.BackgroundColor3 = rarityColor
		dot.BorderSizePixel = 0
		Theme.addCorner(dot, Theme.Radii.Pill)
		dot.Parent = row

		local nameLbl = Instance.new("TextLabel")
		nameLbl.BackgroundTransparency = 1
		nameLbl.Position = UDim2.fromOffset(14, 0)
		nameLbl.Size = UDim2.new(0.52, -14, 0, 16)
		nameLbl.Text = if spec then spec.displayName else rarityId
		nameLbl.TextColor3 = rarityColor
		nameLbl.Font = Theme.Fonts.Bold
		nameLbl.TextSize = 12
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.Parent = row

		local statusLbl = Instance.new("TextLabel")
		statusLbl.BackgroundTransparency = 1
		statusLbl.Position = UDim2.fromOffset(14, 15)
		statusLbl.Size = UDim2.new(0.58, -14, 0, 14)
		statusLbl.Text = "..."
		statusLbl.TextColor3 = Theme.Colors.TextSecondary
		statusLbl.Font = Theme.Fonts.Regular
		statusLbl.TextSize = 10
		statusLbl.TextXAlignment = Enum.TextXAlignment.Left
		statusLbl.TextTruncate = Enum.TextTruncate.AtEnd
		statusLbl.Parent = row

		local toggleBtn = UiWidgets.createButton({
			name = "RuleToggle",
			text = "Сохранять",
			size = UDim2.new(0.38, 0, 0, 28),
			bgColor = Theme.Colors.SurfaceMuted,
			textColor = Theme.Colors.TextSecondary,
			textSize = 11,
		})
		toggleBtn.button.AnchorPoint = Vector2.new(1, 0.5)
		toggleBtn.button.Position = UDim2.new(1, 0, 0.5, 0)
		toggleBtn.button.Parent = row
		toggleBtn.button.Activated:Connect(function()
			if not callbacks then
				return
			end
			local nextMap = table.clone(cachedAutoSellRarities)
			if nextMap[rarityId] == true then
				nextMap[rarityId] = nil
			else
				nextMap[rarityId] = true
			end
			callbacks.onUpdateAutoSellRarities(nextMap)
		end)

		table.insert(rarityRows, {
			rarityId = rarityId,
			statusLabel = statusLbl,
			toggleButton = toggleBtn,
		})
	end
end

--- Updates AutoRoll & AutoSell views from live server ProfileSnapshot.
function AutomationPage.render(snapshot: ProfileSnapshot, autoRollActive: boolean, isBusy: boolean)
	if not mounted then
		return
	end
	cachedAutoRollActive = autoRollActive
	cachedAutoSellEnabled = snapshot.automation.autoSellEnabled
	cachedAutoSellRarities = table.clone(snapshot.automation.autoSellRarities)

	-- 1. Render Auto-Roll
	local arUnlocked = snapshot.unlocks.autoRoll and snapshot.upgrades.autoRoll >= 1
	local arStatus = UpgradeConfig.getStatusForProfile(snapshot :: any, "autoRoll")

	if arLockedBox and arUnlockedBox then
		arLockedBox.Visible = not arUnlocked
		arUnlockedBox.Visible = arUnlocked
	end

	if not arUnlocked then
		if arStatusBadge and arStatusText then
			arStatusBadge.BackgroundColor3 = Theme.Colors.LockedBg
			arStatusText.Text = "ЗАБЛОКИРОВАНО"
			arStatusText.TextColor3 = Theme.Colors.Locked
		end
		local cost = (arStatus and arStatus.nextCost) or EconomyConfig.AUTO_ROLL_LEVELS[1].cost
		if arUnlockCostLabel then
			arUnlockCostLabel.Text = `Стоимость разблокировки: {Theme.formatCurrency(cost)}`
		end
		if arUnlockBtn then
			local canAfford = snapshot.balance >= cost and not isBusy
			arUnlockBtn.setStyle(
				if snapshot.balance >= cost
					then `Разблокировать автокрутку ({Theme.formatCurrency(cost)})`
					else `Недостаточно средств ({Theme.formatCurrency(cost)})`,
				if canAfford then Theme.Colors.Primary else Theme.Colors.LockedBg,
				if canAfford then Theme.Colors.TextPrimary else Theme.Colors.Danger,
				if canAfford then Theme.Colors.Info else Theme.Colors.Border,
				canAfford
			)
		end
	else
		local lvl = snapshot.upgrades.autoRoll
		local spec = EconomyConfig.AUTO_ROLL_LEVELS[lvl]
		local interval = if spec and spec.intervalSeconds then spec.intervalSeconds else 4.0
		local batch = math.clamp(snapshot.automation.selectedRollCount, 1, snapshot.upgrades.multiRoll)

		if arStatusBadge and arStatusText then
			if autoRollActive then
				arStatusBadge.BackgroundColor3 = Theme.Colors.SuccessBg
				arStatusText.Text = `РАБОТАЕТ · ×{batch} каждые {string.format("%.1f", interval)}с`
				arStatusText.TextColor3 = Theme.Colors.Success
			else
				arStatusBadge.BackgroundColor3 = Theme.Colors.WarningBg
				arStatusText.Text = "ОСТАНОВЛЕНА"
				arStatusText.TextColor3 = Theme.Colors.Warning
			end
		end

		if arInfoLabel then
			local nextText = if arStatus and arStatus.nextEffectText and arStatus.nextCost
				then `Следующий уровень: {arStatus.nextEffectText} · цена {Theme.formatCurrency(arStatus.nextCost)}`
				else "Достигнута максимальная скорость автокрутки."
			arInfoLabel.Text = `Уровень: {lvl} / {EconomyConfig.MAX_AUTO_ROLL_LEVEL} · Текущая скорость: {string.format("%.1f", interval)} сек · Мощность: ×{batch}\n{nextText}`
		end

		if arToggleBtn then
			if autoRollActive then
				arToggleBtn.setStyle(
					"Остановить автокрутку",
					Theme.Colors.DangerBg,
					Theme.Colors.Danger,
					Theme.Colors.Danger,
					not isBusy
				)
			else
				arToggleBtn.setStyle(
					"Запустить автокрутку",
					Theme.Colors.Success,
					Theme.Colors.TextDark,
					Theme.Colors.Success,
					not isBusy
				)
			end
		end

		if arUpgradeBtn then
			if arStatus and not arStatus.isMaxLevel and arStatus.nextCost then
				local canAfford = snapshot.balance >= arStatus.nextCost and not isBusy
				arUpgradeBtn.setStyle(
					`Ускорить (Ур. {arStatus.nextLevel}) · {Theme.formatCurrency(arStatus.nextCost)}`,
					if canAfford then Theme.Colors.Primary else Theme.Colors.LockedBg,
					if canAfford then Theme.Colors.TextPrimary else Theme.Colors.TextMuted,
					if canAfford then Theme.Colors.Info else Theme.Colors.Border,
					canAfford
				)
			else
				arUpgradeBtn.setStyle("Макс. скорость", Theme.Colors.LockedBg, Theme.Colors.Locked, Theme.Colors.Border, false)
			end
		end
	end

	-- 2. Render Auto-Sell
	local asUnlocked = snapshot.unlocks.autoSell and snapshot.upgrades.autoSell >= 1
	local asStatus = UpgradeConfig.getStatusForProfile(snapshot :: any, "autoSell")

	if asLockedBox and asUnlockedBox then
		asLockedBox.Visible = not asUnlocked
		asUnlockedBox.Visible = asUnlocked
	end

	if not asUnlocked then
		if asStatusBadge and asStatusText then
			asStatusBadge.BackgroundColor3 = Theme.Colors.LockedBg
			asStatusText.Text = "ЗАБЛОКИРОВАНО"
			asStatusText.TextColor3 = Theme.Colors.Locked
		end
		local cost = (asStatus and asStatus.nextCost) or EconomyConfig.AUTO_SELL_LEVELS[1].cost
		if asUnlockCostLabel then
			asUnlockCostLabel.Text = `Стоимость разблокировки: {Theme.formatCurrency(cost)}`
		end
		if asUnlockBtn then
			local canAfford = snapshot.balance >= cost and not isBusy
			asUnlockBtn.setStyle(
				if snapshot.balance >= cost
					then `Разблокировать автопродажу ({Theme.formatCurrency(cost)})`
					else `Недостаточно средств ({Theme.formatCurrency(cost)})`,
				if canAfford then Theme.Colors.Primary else Theme.Colors.LockedBg,
				if canAfford then Theme.Colors.TextPrimary else Theme.Colors.Danger,
				if canAfford then Theme.Colors.Info else Theme.Colors.Border,
				canAfford
			)
		end
	else
		local lvl = snapshot.upgrades.autoSell
		local lvlSpec = EconomyConfig.AUTO_SELL_LEVELS[lvl]
		local bonusPct = if lvlSpec then math.round(lvlSpec.bonusMultiplier * 100) else 0

		if asStatusBadge and asStatusText then
			if snapshot.automation.autoSellEnabled then
				asStatusBadge.BackgroundColor3 = Theme.Colors.SuccessBg
				asStatusText.Text = `АКТИВНА · бонус скупа +{bonusPct}%`
				asStatusText.TextColor3 = Theme.Colors.Success
			else
				asStatusBadge.BackgroundColor3 = Theme.Colors.SurfaceElevated
				asStatusText.Text = "ВЫКЛЮЧЕНА (все номера сохраняются)"
				asStatusText.TextColor3 = Theme.Colors.TextSecondary
			end
		end

		if asInfoLabel then
			local nextText = if asStatus and asStatus.nextEffectText and asStatus.nextCost
				then `Следующий уровень: {asStatus.nextEffectText} · цена {Theme.formatCurrency(asStatus.nextCost)}`
				else "Максимальный уровень автопродажи (+20% и фильтр до Редких)."
			asInfoLabel.Text = `Уровень: {lvl} / {EconomyConfig.MAX_AUTO_SELL_LEVEL} · Текущий бонус: +{bonusPct}%\n{nextText}`
		end

		if asToggleBtn then
			if snapshot.automation.autoSellEnabled then
				asToggleBtn.setStyle(
					"Выключить автопродажу",
					Theme.Colors.WarningBg,
					Theme.Colors.Warning,
					Theme.Colors.Warning,
					not isBusy
				)
			else
				asToggleBtn.setStyle(
					"Включить автопродажу",
					Theme.Colors.Success,
					Theme.Colors.TextDark,
					Theme.Colors.Success,
					not isBusy
				)
			end
		end

		if asUpgradeBtn then
			if asStatus and not asStatus.isMaxLevel and asStatus.nextCost then
				local canAfford = snapshot.balance >= asStatus.nextCost and not isBusy
				asUpgradeBtn.setStyle(
					`Улучшить (Ур. {asStatus.nextLevel}) · {Theme.formatCurrency(asStatus.nextCost)}`,
					if canAfford then Theme.Colors.Primary else Theme.Colors.LockedBg,
					if canAfford then Theme.Colors.TextPrimary else Theme.Colors.TextMuted,
					if canAfford then Theme.Colors.Info else Theme.Colors.Border,
					canAfford
				)
			else
				asUpgradeBtn.setStyle("Макс. уровень", Theme.Colors.LockedBg, Theme.Colors.Locked, Theme.Colors.Border, false)
			end
		end

		for _, row in rarityRows do
			local raritySpec = EconomyConfig.RARITIES[row.rarityId]
			local allowedByLevel = lvlSpec ~= nil and lvlSpec.allowedRarities[row.rarityId] == true
			local allowedGlobally = raritySpec ~= nil and raritySpec.autoSellAllowed == true
			local estPrice = EconomyConfig.getPlateSellPrice(row.rarityId, lvl, true, 0) or 0

			if not allowedGlobally then
				row.statusLabel.Text = "Защищено: редкие номера всегда сохраняются"
				row.statusLabel.TextColor3 = Theme.Colors.TextMuted
				row.toggleButton.setStyle("Всегда оставлять", Theme.Colors.LockedBg, Theme.Colors.Locked, Theme.Colors.Border, false)
			elseif not allowedByLevel then
				row.statusLabel.Text = "Закрыто: требуется Автопродажа Ур. 2"
				row.statusLabel.TextColor3 = Theme.Colors.Warning
				row.toggleButton.setStyle("Нужен Ур. 2", Theme.Colors.LockedBg, Theme.Colors.Locked, Theme.Colors.Border, false)
			else
				local active = snapshot.automation.autoSellRarities[row.rarityId] == true
				if active then
					row.statusLabel.Text = `Будет продаваться (~{Theme.formatCurrency(estPrice)})`
					row.statusLabel.TextColor3 = Theme.Colors.AccentAmber
					row.toggleButton.setStyle(
						"Продаётся",
						Theme.Colors.WarningBg,
						Theme.Colors.AccentAmber,
						Theme.Colors.AccentAmber,
						not isBusy
					)
				else
					row.statusLabel.Text = "Будет сохраняться в коллекцию"
					row.statusLabel.TextColor3 = Theme.Colors.Success
					row.toggleButton.setStyle(
						"Сохраняется",
						Theme.Colors.SuccessBg,
						Theme.Colors.Success,
						Theme.Colors.Success,
						not isBusy
					)
				end
			end
		end
	end
end

return AutomationPage
