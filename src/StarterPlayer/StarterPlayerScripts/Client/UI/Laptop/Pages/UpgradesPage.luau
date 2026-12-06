--!strict
--[[
	UpgradesPage: Automotive tuning & equipment upgrade center ("Улучшения").
	Features distinct icons per upgrade track, segmented level pip bars (1..N),
	side-by-side Current vs Next tier comparison tiles, and server-verified purchasing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)

local Theme = require(script.Parent.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent.Parent:WaitForChild("Components")
local AutoIcons = require(ComponentsFolder:WaitForChild("AutoIcons") :: ModuleScript)
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type UpgradeKind = GameTypes.UpgradeKind

type UpgradeCardRefs = {
	upgradeId: UpgradeKind,
	accentColor: Color3,
	levelBadge: Frame,
	levelBadgeText: TextLabel,
	pipFrames: { Frame },
	currentEffectLabel: TextLabel,
	nextEffectLabel: TextLabel,
	buyButton: UiWidgets.ButtonHandle,
}

local TRACK_VISUALS: { [UpgradeKind]: { icon: AutoIcons.IconKind, accent: Color3 } } = {
	multiRoll = { icon = "Gauge", accent = Theme.Colors.Info },
	autoRoll = { icon = "Turbo", accent = Theme.Colors.Success },
	autoSell = { icon = "Sell", accent = Theme.Colors.AccentAmber },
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

	local introCard, introBody = UiWidgets.createSectionCard(
		"UpgradesHeader",
		"Тюнинг и модернизация бокса",
		1,
		nil,
		"Wrench",
		Theme.Colors.AccentAmber
	)
	introCard.Parent = parentScroll

	local introDesc = Instance.new("TextLabel")
	introDesc.BackgroundTransparency = 1
	introDesc.Size = UDim2.new(1, 0, 0, 0)
	introDesc.AutomaticSize = Enum.AutomaticSize.Y
	introDesc.TextWrapped = true
	introDesc.Text = "Прокачивайте терминал выпуска и автоматику гаража, чтобы крутить до ×5 номеров за раз, ускорять автопилот и получать бонус к скупу."
	introDesc.TextColor3 = Theme.Colors.TextSecondary
	introDesc.Font = Theme.Fonts.Regular
	introDesc.TextSize = 12
	introDesc.TextXAlignment = Enum.TextXAlignment.Left
	introDesc.Parent = introBody

	for idx, upgradeId in UpgradeConfig.UPGRADE_ORDER do
		local def = UpgradeConfig.DEFINITIONS[upgradeId]
		local visual = TRACK_VISUALS[upgradeId] or { icon = "Wrench" :: AutoIcons.IconKind, accent = Theme.Colors.Primary }

		local card, body = UiWidgets.createSectionCard(
			`Upgrade_{upgradeId}`,
			def.title,
			idx + 1,
			def.description,
			visual.icon,
			visual.accent
		)
		card.Parent = parentScroll

		local topRow = Instance.new("Frame")
		topRow.BackgroundTransparency = 1
		topRow.Size = UDim2.new(1, 0, 0, 24)
		topRow.LayoutOrder = 1
		topRow.Parent = body

		local lvlBadge, lvlTxt = UiWidgets.createBadge("LevelBadge", "Ур. 0/5", Theme.Colors.SurfaceElevated, Theme.Colors.TextPrimary)
		lvlBadge.Parent = topRow

		-- Stepped level pips (visual gauge segments 1..maxLevel)
		local pipRow = Instance.new("Frame")
		pipRow.Name = "LevelPips"
		pipRow.BackgroundTransparency = 1
		pipRow.Size = UDim2.new(1, 0, 0, 10)
		pipRow.LayoutOrder = 2
		pipRow.Parent = body

		local pipLayout = Instance.new("UIListLayout")
		pipLayout.FillDirection = Enum.FillDirection.Horizontal
		pipLayout.SortOrder = Enum.SortOrder.LayoutOrder
		pipLayout.Padding = UDim.new(0, 5)
		pipLayout.Parent = pipRow

		local maxLvl = math.max(1, def.maxLevel or 1)
		local pipFrames: { Frame } = {}
		for lvl = 1, maxLvl do
			local pip = Instance.new("Frame")
			pip.Name = `Pip_{lvl}`
			pip.Size = UDim2.new(1 / maxLvl, -4, 1, 0)
			pip.BackgroundColor3 = Theme.Colors.SurfaceMuted
			pip.BorderSizePixel = 0
			pip.LayoutOrder = lvl
			Theme.addCorner(pip, Theme.Radii.Pill)
			Theme.addStroke(pip, Theme.Colors.Border, 1, 0.35)
			pip.Parent = pipRow
			table.insert(pipFrames, pip)
		end

		-- Side-by-side Current vs Next comparison cards
		local compareRow = Instance.new("Frame")
		compareRow.Name = "CompareRow"
		compareRow.BackgroundTransparency = 1
		compareRow.Size = UDim2.new(1, 0, 0, 0)
		compareRow.AutomaticSize = Enum.AutomaticSize.Y
		compareRow.LayoutOrder = 3
		compareRow.Parent = body

		local cmpGrid = Instance.new("UIGridLayout")
		cmpGrid.CellSize = UDim2.new(0.5, -5, 0, 62)
		cmpGrid.CellPadding = UDim2.fromOffset(8, 8)
		cmpGrid.SortOrder = Enum.SortOrder.LayoutOrder
		cmpGrid.Parent = compareRow

		local function makeCompareBox(headerText: string, headerColor: Color3, order: number): TextLabel
			local box = Instance.new("Frame")
			box.BackgroundColor3 = Theme.Colors.SurfaceElevated
			box.BorderSizePixel = 0
			box.LayoutOrder = order
			Theme.addCorner(box, Theme.Radii.Small)
			Theme.addStroke(box, Theme.Colors.Border, 1, 0.25)
			Theme.addPadding(box, 7, 10)
			box.Parent = compareRow

			local h = Instance.new("TextLabel")
			h.BackgroundTransparency = 1
			h.Size = UDim2.new(1, 0, 0, 12)
			h.Text = headerText
			h.TextColor3 = headerColor
			h.Font = Theme.Fonts.Bold
			h.TextSize = 9
			h.TextXAlignment = Enum.TextXAlignment.Left
			h.Parent = box

			local v = Instance.new("TextLabel")
			v.BackgroundTransparency = 1
			v.Position = UDim2.fromOffset(0, 15)
			v.Size = UDim2.new(1, 0, 0, 34)
			v.Text = "—"
			v.TextColor3 = Theme.Colors.TextPrimary
			v.Font = Theme.Fonts.SemiBold
			v.TextSize = 11
			v.TextWrapped = true
			v.TextXAlignment = Enum.TextXAlignment.Left
			v.TextYAlignment = Enum.TextYAlignment.Top
			v.Parent = box
			return v
		end

		local currentLbl = makeCompareBox("ТЕКУЩИЕ ПАРАМЕТРЫ", Theme.Colors.TextMuted, 1)
		local nextLbl = makeCompareBox("СЛЕДУЮЩИЙ УРОВЕНЬ", Theme.Colors.AccentAmber, 2)

		local buyBtn = UiWidgets.createButton({
			name = `Buy_{upgradeId}`,
			text = "Улучшить",
			size = UDim2.new(1, 0, 0, 44),
			bgColor = Theme.Colors.Primary,
			textColor = Theme.Colors.TextPrimary,
			iconKind = visual.icon,
			layoutOrder = 4,
		})
		buyBtn.button.Parent = body
		buyBtn.button.Activated:Connect(function()
			if onPurchaseCb then
				onPurchaseCb(upgradeId)
			end
		end)

		table.insert(cards, {
			upgradeId = upgradeId,
			accentColor = visual.accent,
			levelBadge = lvlBadge,
			levelBadgeText = lvlTxt,
			pipFrames = pipFrames,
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
			for lvl, pip in ref.pipFrames do
				if lvl <= status.currentLevel then
					pip.BackgroundColor3 = ref.accentColor
				elseif lvl == status.nextLevel then
					pip.BackgroundColor3 = Theme.Colors.SurfaceElevated
				else
					pip.BackgroundColor3 = Theme.Colors.SurfaceMuted
				end
			end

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

			ref.currentEffectLabel.Text = status.currentEffectText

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
				ref.nextEffectLabel.Text = status.nextEffectText or "—"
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
