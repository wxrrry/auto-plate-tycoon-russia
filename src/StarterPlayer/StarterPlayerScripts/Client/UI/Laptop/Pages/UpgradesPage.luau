--!strict
--[[
	UpgradesPage: Equipment & progression upgrades catalog ("Улучшения").
	Data-driven rendering of all upgrade tracks from UpgradeConfig (Multi-Roll,
	Auto-Roll unlock & speed, Auto-Sell unlock & bonuses) with locked states,
	current vs. next effects, and strict balance/server validation feedback.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)

local Theme = require(script.Parent.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent.Parent:WaitForChild("Components")
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type UpgradeKind = GameTypes.UpgradeKind

type UpgradeCardRefs = {
	upgradeId: UpgradeKind,
	levelBadge: Frame,
	levelBadgeText: TextLabel,
	setProgress: (number) -> (),
	currentEffectLabel: TextLabel,
	nextEffectLabel: TextLabel,
	buyButton: UiWidgets.ButtonHandle,
}

local UpgradesPage = {}

local mounted = false
local cards: { UpgradeCardRefs } = {}
local onPurchaseCb: ((upgradeId: UpgradeKind) -> ())? = nil

--- Mounts UpgradesPage inside `parentScroll`.
function UpgradesPage.mount(parentScroll: ScrollingFrame, onPurchase: (upgradeId: UpgradeKind) -> ())
	if mounted then
		return
	end
	mounted = true
	onPurchaseCb = onPurchase

	local introCard, introBody = UiWidgets.createSectionCard("UpgradesHeader", "Модернизация оборудования гаража", 1)
	introCard.Parent = parentScroll

	local introDesc = Instance.new("TextLabel")
	introDesc.BackgroundTransparency = 1
	introDesc.Size = UDim2.new(1, 0, 0, 0)
	introDesc.AutomaticSize = Enum.AutomaticSize.Y
	introDesc.TextWrapped = true
	introDesc.Text = "Прокачивайте терминал и автоматизацию, чтобы крутить несколько номеров сразу и быстрее наращивать капитал."
	introDesc.TextColor3 = Theme.Colors.TextSecondary
	introDesc.Font = Theme.Fonts.Regular
	introDesc.TextSize = 12
	introDesc.TextXAlignment = Enum.TextXAlignment.Left
	introDesc.Parent = introBody

	for idx, upgradeId in UpgradeConfig.UPGRADE_ORDER do
		local def = UpgradeConfig.DEFINITIONS[upgradeId]
		local card, body = UiWidgets.createSectionCard(`Upgrade_{upgradeId}`, def.title, idx + 1)
		card.Parent = parentScroll

		local topRow = Instance.new("Frame")
		topRow.BackgroundTransparency = 1
		topRow.Size = UDim2.new(1, 0, 0, 24)
		topRow.LayoutOrder = 1
		topRow.Parent = body

		local lvlBadge, lvlTxt = UiWidgets.createBadge("LevelBadge", "Ур. 0/5", Theme.Colors.SurfaceElevated, Theme.Colors.TextPrimary)
		lvlBadge.Parent = topRow

		local descLbl = Instance.new("TextLabel")
		descLbl.BackgroundTransparency = 1
		descLbl.Size = UDim2.new(1, 0, 0, 0)
		descLbl.AutomaticSize = Enum.AutomaticSize.Y
		descLbl.TextWrapped = true
		descLbl.Text = def.description
		descLbl.TextColor3 = Theme.Colors.TextSecondary
		descLbl.Font = Theme.Fonts.Regular
		descLbl.TextSize = 12
		descLbl.TextXAlignment = Enum.TextXAlignment.Left
		descLbl.LayoutOrder = 2
		descLbl.Parent = body

		local barTrack, setProgress = UiWidgets.createProgressBar("UpgradeBar", 8, Theme.Colors.Primary)
		barTrack.LayoutOrder = 3
		barTrack.Parent = body

		local currentLbl = Instance.new("TextLabel")
		currentLbl.BackgroundTransparency = 1
		currentLbl.Size = UDim2.new(1, 0, 0, 0)
		currentLbl.AutomaticSize = Enum.AutomaticSize.Y
		currentLbl.TextWrapped = true
		currentLbl.Text = "Сейчас: —"
		currentLbl.TextColor3 = Theme.Colors.TextPrimary
		currentLbl.Font = Theme.Fonts.SemiBold
		currentLbl.TextSize = 12
		currentLbl.TextXAlignment = Enum.TextXAlignment.Left
		currentLbl.LayoutOrder = 4
		currentLbl.Parent = body

		local nextLbl = Instance.new("TextLabel")
		nextLbl.BackgroundTransparency = 1
		nextLbl.Size = UDim2.new(1, 0, 0, 0)
		nextLbl.AutomaticSize = Enum.AutomaticSize.Y
		nextLbl.TextWrapped = true
		nextLbl.Text = "Следующий уровень: —"
		nextLbl.TextColor3 = Theme.Colors.AccentAmber
		nextLbl.Font = Theme.Fonts.SemiBold
		nextLbl.TextSize = 12
		nextLbl.TextXAlignment = Enum.TextXAlignment.Left
		nextLbl.LayoutOrder = 5
		nextLbl.Parent = body

		local buyBtn = UiWidgets.createButton({
			name = `Buy_{upgradeId}`,
			text = "Улучшить",
			size = UDim2.new(1, 0, 0, 38),
			bgColor = Theme.Colors.Primary,
			textColor = Theme.Colors.TextPrimary,
			layoutOrder = 6,
		})
		buyBtn.button.Parent = body
		buyBtn.button.Activated:Connect(function()
			if onPurchaseCb then
				onPurchaseCb(upgradeId)
			end
		end)

		table.insert(cards, {
			upgradeId = upgradeId,
			levelBadge = lvlBadge,
			levelBadgeText = lvlTxt,
			setProgress = setProgress,
			currentEffectLabel = currentLbl,
			nextEffectLabel = nextLbl,
			buyButton = buyBtn,
		})
	end
end

--- Renders all upgrade statuses and purchase states from live server snapshot.
function UpgradesPage.render(snapshot: ProfileSnapshot, _autoRollActive: boolean, isBusy: boolean)
	if not mounted then
		return
	end

	for _, ref in cards do
		local status = UpgradeConfig.getStatusForProfile(snapshot :: any, ref.upgradeId)
		if status then
			ref.setProgress(status.currentLevel / math.max(1, status.maxLevel))

			local isLockedTrack = (status.currentLevel == 0)
			if isLockedTrack then
				ref.levelBadge.BackgroundColor3 = Theme.Colors.LockedBg
				ref.levelBadgeText.Text = `ЗАБЛОКИРОВАНО (0 / {status.maxLevel})`
				ref.levelBadgeText.TextColor3 = Theme.Colors.Warning
			elseif status.isMaxLevel then
				ref.levelBadge.BackgroundColor3 = Theme.Colors.SuccessBg
				ref.levelBadgeText.Text = `МАКС. УРОВЕНЬ ({status.currentLevel} / {status.maxLevel})`
				ref.levelBadgeText.TextColor3 = Theme.Colors.Success
			else
				ref.levelBadge.BackgroundColor3 = Theme.Colors.InfoBg
				ref.levelBadgeText.Text = `Уровень {status.currentLevel} / {status.maxLevel}`
				ref.levelBadgeText.TextColor3 = Theme.Colors.Info
			end

			ref.currentEffectLabel.Text = `Текущие параметры: {status.currentEffectText}`

			if status.isMaxLevel then
				ref.nextEffectLabel.Text = "Достигнут максимальный уровень оборудования."
				ref.nextEffectLabel.TextColor3 = Theme.Colors.Success
				ref.buyButton.setStyle(
					"Максимальный уровень",
					Theme.Colors.LockedBg,
					Theme.Colors.Locked,
					Theme.Colors.Border,
					false
				)
			elseif not status.isUnlocked then
				ref.nextEffectLabel.Text = "Требуется выполнение предварительного условия."
				ref.nextEffectLabel.TextColor3 = Theme.Colors.Danger
				ref.buyButton.setStyle(
					"Условие не выполнено",
					Theme.Colors.LockedBg,
					Theme.Colors.Locked,
					Theme.Colors.Border,
					false
				)
			elseif status.nextCost then
				local verb = if isLockedTrack then "Разблокировать" else `Улучшить до Ур. {status.nextLevel}`
				ref.nextEffectLabel.Text = `Следующий эффект: {status.nextEffectText or "—"}`
				ref.nextEffectLabel.TextColor3 = Theme.Colors.AccentAmber

				local canAfford = snapshot.balance >= status.nextCost and not isBusy
				if isBusy then
					ref.buyButton.setStyle(
						"Выполнение...",
						Theme.Colors.SurfaceElevated,
						Theme.Colors.TextMuted,
						Theme.Colors.Border,
						false
					)
				elseif canAfford then
					ref.buyButton.setStyle(
						`{verb} — {Theme.formatCurrency(status.nextCost)}`,
						if isLockedTrack then Theme.Colors.AccentAmber else Theme.Colors.Primary,
						if isLockedTrack then Theme.Colors.TextDark else Theme.Colors.TextPrimary,
						if isLockedTrack then Theme.Colors.AccentAmber else Theme.Colors.Info,
						true
					)
				else
					ref.buyButton.setStyle(
						`Недостаточно средств (нужно {Theme.formatCurrency(status.nextCost)})`,
						Theme.Colors.DangerBg,
						Theme.Colors.Danger,
						Theme.Colors.Danger,
						false
					)
				end
			end
		end
	end
end

return UpgradesPage
