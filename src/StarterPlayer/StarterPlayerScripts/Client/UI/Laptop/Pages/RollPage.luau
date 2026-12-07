--!strict
--[[
	RollPage: Central desktop workspace for "ГЕНЕРАТОР НОМЕРОВ".
	Features a centered neon-framed Hero PlateCard at x1 (multi-card grid at x2-x5),
	bottom flat control dock with x1..x5 multipliers, juicy green "КРУТИТЬ - 100 ₽",
	and circular-thumb "Авто-крутка" toggle switch.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)

local UIFolder = script.Parent.Parent.Parent
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = UIFolder:WaitForChild("Components")
local PlateCard = require(ComponentsFolder:WaitForChild("PlateCard") :: ModuleScript)
local UiIcons = require(ComponentsFolder:WaitForChild("UiIcons") :: ModuleScript)
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)
local LaptopWindow = require(script.Parent.Parent:WaitForChild("LaptopWindow") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type PlateRecord = GameTypes.PlateRecord

export type RollCallbacks = {
	onRollRequested: (count: number) -> (),
	onSelectBatchCount: (count: number) -> (),
	onOpenUpgrades: () -> (),
	onToggleAutoRoll: (nextEnabled: boolean) -> (),
}

local RollPage = {}

local mounted = false
local callbacks: RollCallbacks? = nil
local cachedNearComputer = true
local cachedAutoRollActive = false
local cachedAutoRollUnlocked = false
local selectedBatchCount = 1
local batchUnlockedMap: { [number]: boolean } = {}
local batchLockIcons: { [number]: GuiObject } = {}

local emptyStateLabel: TextLabel? = nil
local singleHeroStage: Frame? = nil
local resultsGrid: Frame? = nil
local resultsGridLayout: UIGridLayout? = nil
local controlsDock: Frame? = nil
local rollButton: UiWidgets.ButtonHandle? = nil
local autoSwitchBtn: TextButton? = nil
local autoSwitchTrack: Frame? = nil
local autoSwitchThumb: Frame? = nil
local autoSwitchLabel: TextLabel? = nil
local autoSwitchLock: GuiObject? = nil
local batchButtons: { [number]: UiWidgets.ButtonHandle } = {}
local rulesBackdrop: TextButton? = nil

local function clearResultCards()
	if singleHeroStage then
		for _, child in singleHeroStage:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		singleHeroStage.Visible = false
	end
	if resultsGrid then
		for _, child in resultsGrid:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		resultsGrid.Visible = false
	end
end

local function buildRulesModal(hostWindow: GuiObject)
	if rulesBackdrop then
		return
	end

	local bg = Instance.new("TextButton")
	bg.Name = "OddsRulesBackdrop"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(8, 10, 14)
	bg.BackgroundTransparency = 0.28
	bg.BorderSizePixel = 0
	bg.Text = ""
	bg.AutoButtonColor = false
	bg.Visible = false
	bg.ZIndex = 45
	bg.Parent = hostWindow

	local modal = Instance.new("Frame")
	modal.Name = "OddsRulesModal"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.Size = UDim2.new(0.86, 0, 0.84, 0)
	modal.BackgroundColor3 = Theme.Colors.Surface
	modal.BorderSizePixel = 0
	modal.ZIndex = 46
	Theme.addCorner(modal, Theme.Radii.Large)
	Theme.addStroke(modal, Theme.Colors.BorderLight, 2, 0.1)
	modal.Parent = bg

	local head = Instance.new("Frame")
	head.BackgroundTransparency = 1
	head.Size = UDim2.new(1, 0, 0, 48)
	head.ZIndex = 47
	Theme.addPadding(head, 8, 14)
	head.Parent = modal

	local headTitle = Instance.new("TextLabel")
	headTitle.BackgroundTransparency = 1
	headTitle.Size = UDim2.new(1, -44, 1, 0)
	headTitle.Text = "Шансы"
	headTitle.TextColor3 = Theme.Colors.TextPrimary
	headTitle.Font = Theme.Fonts.Bold
	headTitle.TextSize = 20
	headTitle.TextXAlignment = Enum.TextXAlignment.Left
	headTitle.ZIndex = 47
	headTitle.Parent = head

	local closeX = UiWidgets.createButton({
		name = "CloseRulesX",
		text = "X",
		size = UDim2.fromOffset(36, 34),
		bgColor = Theme.Colors.Danger,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.Danger,
		textSize = 18,
	})
	closeX.button.AnchorPoint = Vector2.new(1, 0.5)
	closeX.button.Position = UDim2.new(1, 0, 0.5, 0)
	closeX.button.ZIndex = 48
	closeX.button.Parent = head

	local scroll = Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(0, 50)
	scroll.Size = UDim2.new(1, 0, 1, -112)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 5
	scroll.ZIndex = 47
	Theme.addPadding(scroll, 4, 14)
	scroll.Parent = modal

	local sLayout = Instance.new("UIListLayout")
	sLayout.FillDirection = Enum.FillDirection.Vertical
	sLayout.SortOrder = Enum.SortOrder.LayoutOrder
	sLayout.Padding = UDim.new(0, 8)
	sLayout.Parent = scroll

	local totalWeight = 0
	for _, rarityId in EconomyConfig.RARITY_ORDER do
		local spec = EconomyConfig.RARITIES[rarityId]
		if spec then
			totalWeight += spec.weight
		end
	end
	totalWeight = math.max(1, totalWeight)

	for idx, rarityId in EconomyConfig.RARITY_ORDER do
		local spec = EconomyConfig.RARITIES[rarityId]
		local rarityColor = Theme.getRarityColor(rarityId)
		local pct = if spec then (spec.weight / totalWeight) * 100 else 0
		local pctText = if math.abs(pct - math.round(pct)) < 0.05
			then string.format("%.0f%%", pct)
			else string.format("%.1f%%", pct)

		local row = Instance.new("Frame")
		row.BackgroundColor3 = Theme.Colors.SurfaceElevated
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, 0, 0, 42)
		row.LayoutOrder = idx
		row.ZIndex = 47
		Theme.addCorner(row, Theme.Radii.Small)
		Theme.addStroke(row, rarityColor, 1.5, 0.2)
		Theme.addPadding(row, 6, 12)
		row.Parent = scroll

		local rangeText = if spec
			then `{Theme.formatNumber(spec.minSellPrice)}–{Theme.formatCurrency(spec.maxSellPrice)}`
			else "0 ₽"

		local topLine = Instance.new("TextLabel")
		topLine.BackgroundTransparency = 1
		topLine.Size = UDim2.fromScale(1, 1)
		topLine.Text = `{if spec then spec.displayName else rarityId} · {pctText} · {rangeText}`
		topLine.TextColor3 = Theme.getReadableRarityTextColor(rarityId, Theme.Colors.SurfaceElevated)
		topLine.Font = Theme.Fonts.Bold
		topLine.TextSize = 16
		topLine.TextXAlignment = Enum.TextXAlignment.Left
		topLine.ZIndex = 48
		topLine.Parent = row
	end

	local okBtn = UiWidgets.createButton({
		name = "CloseRulesOk",
		text = "ОК",
		size = UDim2.new(1, -28, 0, 44),
		bgColor = Theme.Colors.Success,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.Success,
		textSize = 16,
	})
	okBtn.button.AnchorPoint = Vector2.new(0.5, 1)
	okBtn.button.Position = UDim2.new(0.5, 0, 1, -10)
	okBtn.button.ZIndex = 48
	okBtn.button.Parent = modal

	local function hideRules()
		bg.Visible = false
	end
	bg.Activated:Connect(hideRules)
	closeX.button.Activated:Connect(hideRules)
	okBtn.button.Activated:Connect(hideRules)
	LaptopWindow.registerModalOverlay(bg)

	rulesBackdrop = bg
end

local function updateResponsiveRollLayout(containerWidth: number)
	if containerWidth <= 0 then
		return
	end
	if resultsGridLayout then
		if containerWidth >= 820 then
			resultsGridLayout.CellSize = UDim2.new(1 / 3, -7, 0, 178)
		elseif containerWidth >= 520 then
			resultsGridLayout.CellSize = UDim2.new(0.5, -5, 0, 178)
		else
			resultsGridLayout.CellSize = UDim2.new(1, 0, 0, 178)
		end
	end
end

--- Mounts RollPage widgets inside `parentScroll`.
function RollPage.mount(parentScroll: ScrollingFrame, cb: RollCallbacks)
	if mounted then
		return
	end
	mounted = true
	callbacks = cb

	local hostWin = parentScroll:FindFirstAncestor("LaptopWindow")
	if hostWin and hostWin:IsA("GuiObject") then
		buildRulesModal(hostWin)
	else
		buildRulesModal(parentScroll)
	end

	-- 1. Central Drop Stage (clean open Dark Slate area, ? rules button in top-right)
	local stageCard = Instance.new("Frame")
	stageCard.Name = "RollResultCard"
	stageCard.BackgroundColor3 = Theme.Colors.Surface
	stageCard.BorderSizePixel = 0
	stageCard.Size = UDim2.new(1, 0, 0, 456)
	stageCard.LayoutOrder = 1
	Theme.addCorner(stageCard, Theme.Radii.Large)
	Theme.addStroke(stageCard, Theme.Colors.Border, 1.5, 0.2)
	Theme.addPadding(stageCard, 12, 16)
	stageCard.Parent = parentScroll

	local helpBtn = UiWidgets.createButton({
		name = "RulesHelpButton",
		text = "",
		size = UDim2.fromOffset(38, 38),
		bgColor = Theme.Colors.SurfaceElevated,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.BorderLight,
		uiIconKey = "icon_question",
		iconSize = 24,
		cornerRadius = Theme.Radii.Small,
	})
	helpBtn.button.AnchorPoint = Vector2.new(1, 0)
	helpBtn.button.Position = UDim2.new(1, 0, 0, 0)
	helpBtn.button.ZIndex = 6
	helpBtn.button.Parent = stageCard
	helpBtn.button.Activated:Connect(function()
		if rulesBackdrop then
			rulesBackdrop.Visible = true
		end
	end)

	local emptyLbl = Instance.new("TextLabel")
	emptyLbl.Name = "EmptyHint"
	emptyLbl.BackgroundTransparency = 1
	emptyLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	emptyLbl.Position = UDim2.fromScale(0.5, 0.5)
	emptyLbl.Size = UDim2.new(0.85, 0, 0, 64)
	emptyLbl.Text = "Нажмите КРУТИТЬ"
	emptyLbl.TextColor3 = Theme.Colors.TextSecondary
	emptyLbl.Font = Theme.Fonts.Bold
	emptyLbl.TextSize = 24
	emptyLbl.TextWrapped = true
	emptyLbl.Parent = stageCard
	emptyStateLabel = emptyLbl

	local heroStage = Instance.new("Frame")
	heroStage.Name = "SingleHeroStage"
	heroStage.BackgroundTransparency = 1
	heroStage.AnchorPoint = Vector2.new(0.5, 0.5)
	heroStage.Position = UDim2.fromScale(0.5, 0.5)
	heroStage.Size = UDim2.fromScale(1, 1)
	heroStage.Visible = false
	heroStage.Parent = stageCard
	singleHeroStage = heroStage

	local gridScroll = Instance.new("ScrollingFrame")
	gridScroll.Name = "MultiResultsHost"
	gridScroll.BackgroundTransparency = 1
	gridScroll.BorderSizePixel = 0
	gridScroll.Size = UDim2.new(1, -48, 1, 0)
	gridScroll.CanvasSize = UDim2.fromOffset(0, 0)
	gridScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	gridScroll.ScrollBarThickness = 5
	gridScroll.Visible = false
	gridScroll.Parent = stageCard

	local resLayout = Instance.new("UIGridLayout")
	resLayout.CellSize = UDim2.new(0.5, -5, 0, 178)
	resLayout.CellPadding = UDim2.fromOffset(10, 10)
	resLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	resLayout.SortOrder = Enum.SortOrder.LayoutOrder
	resLayout.Parent = gridScroll

	resultsGrid = gridScroll
	resultsGridLayout = resLayout

	-- 2. Bottom Flat Control Dock: [x1..x5]  [КРУТИТЬ - 100 ₽]  [Авто-крутка O]
	local dock = Instance.new("Frame")
	dock.Name = "RollControlCard"
	dock.BackgroundColor3 = Theme.Colors.Surface
	dock.BorderSizePixel = 0
	dock.Size = UDim2.new(1, 0, 0, 74)
	dock.LayoutOrder = 2
	Theme.addCorner(dock, Theme.Radii.Large)
	Theme.addStroke(dock, Theme.Colors.Border, 1.5, 0.2)
	Theme.addPadding(dock, 10, 12)
	dock.Parent = parentScroll
	controlsDock = dock

	-- Left: Horizontal x1..x5 multipliers
	local batchRow = Instance.new("Frame")
	batchRow.Name = "BatchSelector"
	batchRow.AnchorPoint = Vector2.new(0, 0.5)
	batchRow.Position = UDim2.new(0, 0, 0.5, 0)
	batchRow.BackgroundTransparency = 1
	batchRow.Size = UDim2.fromOffset(274, 52)
	batchRow.Parent = dock

	local batchLayout = Instance.new("UIListLayout")
	batchLayout.FillDirection = Enum.FillDirection.Horizontal
	batchLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	batchLayout.SortOrder = Enum.SortOrder.LayoutOrder
	batchLayout.Padding = UDim.new(0, 5)
	batchLayout.Parent = batchRow

	for count = 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL do
		local btn = UiWidgets.createButton({
			name = `Batch_{count}`,
			text = `x{count}`,
			size = UDim2.fromOffset(50, 46),
			bgColor = Theme.Colors.SurfaceElevated,
			textColor = Theme.Colors.TextSecondary,
			textSize = 18,
			cornerRadius = Theme.Radii.Small,
			layoutOrder = count,
		})
		btn.button.Parent = batchRow

		local face = btn.button:FindFirstChild("Face", true)
		if face then
			local lockIco = UiIcons.create("icon_lock", 14, Theme.Colors.Locked)
			lockIco.AnchorPoint = Vector2.new(1, 0)
			lockIco.Position = UDim2.new(1, -3, 0, 3)
			lockIco.Visible = false
			lockIco.ZIndex = 4
			lockIco.Parent = face
			batchLockIcons[count] = lockIco
		end

		btn.button.Activated:Connect(function()
			if not callbacks then
				return
			end
			if batchUnlockedMap[count] == true then
				selectedBatchCount = count
				callbacks.onSelectBatchCount(count)
			else
				callbacks.onOpenUpgrades()
			end
		end)
		batchButtons[count] = btn
	end

	-- Rightmost: Auto-Roll Toggle Switch ("Авто-крутка" + circular slider)
	local autoToggle = Instance.new("TextButton")
	autoToggle.Name = "RollAutoToggleButton"
	autoToggle.Text = ""
	autoToggle.AutoButtonColor = false
	autoToggle.AnchorPoint = Vector2.new(1, 0.5)
	autoToggle.Position = UDim2.new(1, 0, 0.5, 0)
	autoToggle.Size = UDim2.fromOffset(204, 52)
	autoToggle.BackgroundColor3 = Theme.Colors.SurfaceElevated
	autoToggle.BorderSizePixel = 0
	Theme.addCorner(autoToggle, Theme.Radii.Medium)
	Theme.addStroke(autoToggle, Theme.Colors.Border, 1.5, 0.2)
	Theme.addPadding(autoToggle, 6, 10)
	autoToggle.Parent = dock

	local lockBadge = UiIcons.create("icon_lock", 18, Theme.Colors.Locked)
	lockBadge.AnchorPoint = Vector2.new(0, 0.5)
	lockBadge.Position = UDim2.new(0, 0, 0.5, 0)
	lockBadge.Visible = false
	lockBadge.Parent = autoToggle

	local autoLbl = Instance.new("TextLabel")
	autoLbl.Name = "Label"
	autoLbl.BackgroundTransparency = 1
	autoLbl.Position = UDim2.fromOffset(22, 0)
	autoLbl.Size = UDim2.new(1, -74, 1, 0)
	autoLbl.Text = "Авто-крутка"
	autoLbl.TextColor3 = Theme.Colors.TextPrimary
	autoLbl.Font = Theme.Fonts.Bold
	autoLbl.TextSize = 15
	autoLbl.TextXAlignment = Enum.TextXAlignment.Left
	autoLbl.TextTruncate = Enum.TextTruncate.AtEnd
	autoLbl.Parent = autoToggle

	local track = Instance.new("Frame")
	track.Name = "SwitchTrack"
	track.AnchorPoint = Vector2.new(1, 0.5)
	track.Position = UDim2.new(1, 0, 0.5, 0)
	track.Size = UDim2.fromOffset(48, 26)
	track.BackgroundColor3 = Theme.Colors.SurfaceMuted
	track.BorderSizePixel = 0
	Theme.addCorner(track, Theme.Radii.Pill)
	Theme.addStroke(track, Theme.Colors.BorderLight, 1.5, 0.1)
	track.Parent = autoToggle

	local thumb = Instance.new("Frame")
	thumb.Name = "Thumb"
	thumb.AnchorPoint = Vector2.new(0, 0.5)
	thumb.Position = UDim2.new(0, 3, 0.5, 0)
	thumb.Size = UDim2.fromOffset(20, 20)
	thumb.BackgroundColor3 = Theme.Colors.TextPrimary
	thumb.BorderSizePixel = 0
	Theme.addCorner(thumb, Theme.Radii.Pill)
	thumb.Parent = track

	autoToggle.Activated:Connect(function()
		if not callbacks or not cachedNearComputer then
			return
		end
		if not cachedAutoRollUnlocked then
			callbacks.onOpenUpgrades()
		else
			callbacks.onToggleAutoRoll(not cachedAutoRollActive)
		end
	end)

	autoSwitchBtn = autoToggle
	autoSwitchTrack = track
	autoSwitchThumb = thumb
	autoSwitchLabel = autoLbl
	autoSwitchLock = lockBadge

	-- Center-right: Giant Flat Juicy-Green Button ("КРУТИТЬ - 1 000 ₽") with white text
	local rollBtn = UiWidgets.createButton({
		name = "RunRollButton",
		text = `КРУТИТЬ - {Theme.formatCurrency(EconomyConfig.ROLL_COST)}`,
		size = UDim2.new(1, -496, 0, 52),
		bgColor = Theme.Colors.Success,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.darkenColor(Theme.Colors.Success, 0.25),
		textSize = 20,
		cornerRadius = Theme.Radii.Medium,
	})
	rollBtn.button.AnchorPoint = Vector2.new(0, 0.5)
	rollBtn.button.Position = UDim2.new(0, 282, 0.5, 0)
	rollBtn.button.Parent = dock
	rollBtn.button.Activated:Connect(function()
		if callbacks and cachedNearComputer then
			callbacks.onRollRequested(selectedBatchCount)
		end
	end)
	rollButton = rollBtn

	parentScroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		updateResponsiveRollLayout(parentScroll.AbsoluteSize.X - 32)
	end)
	updateResponsiveRollLayout(parentScroll.AbsoluteSize.X - 32)
end

--- Renders server-authoritative roll results: centered Hero PlateCard at x1, grid at x2-x5.
function RollPage.showServerRollResult(result: { [string]: any })
	if not resultsGrid or not singleHeroStage or not emptyStateLabel then
		return
	end
	clearResultCards()

	local allPlates = (result.plates or {}) :: { PlateRecord }
	local autoSoldList = (result.autoSoldPlates or {}) :: { { plate: PlateRecord, soldPrice: number } }

	local autoSoldById: { [string]: number } = {}
	for _, entry in autoSoldList do
		if entry.plate and entry.plate.id then
			autoSoldById[entry.plate.id] = entry.soldPrice or 0
		end
	end

	if #allPlates == 0 then
		emptyStateLabel.Visible = true
		return
	end

	emptyStateLabel.Visible = false
	local isSingleHero = #allPlates == 1
	singleHeroStage.Visible = isSingleHero
	resultsGrid.Visible = not isSingleHero

	for idx, plate in allPlates do
		local soldPrice = autoSoldById[plate.id]
		local statusText: string
		local statusColor: Color3
		if soldPrice then
			statusText = `Автопродажа +{Theme.formatCurrency(soldPrice)}`
			statusColor = Theme.Colors.AccentAmber
		elseif plate.placement then
			statusText = `Стеллаж {plate.placement.slot}`
			statusColor = Theme.Colors.TextSecondary
		else
			statusText = "Склад"
			statusColor = Theme.Colors.TextSecondary
		end

		local cardFrame, playAnim = PlateCard.create({
			plate = plate,
			statusText = statusText,
			statusColor = statusColor,
			hero = isSingleHero,
			showSunburst = true,
			showApproxPrice = true,
			showComboTags = true,
			layoutOrder = idx,
		})
		if isSingleHero then
			cardFrame.AnchorPoint = Vector2.new(0.5, 0.5)
			cardFrame.Position = UDim2.fromScale(0.5, 0.5)
			cardFrame.Size = UDim2.fromScale(1, 1)
			cardFrame.Parent = singleHeroStage
		else
			cardFrame.Parent = resultsGrid
		end
		playAnim((idx - 1) * 0.14)
	end
end

--- Updates controls, pricing, proximity visibility, and availability from server snapshot.
function RollPage.render(
	snapshot: ProfileSnapshot,
	autoRollActive: boolean,
	isBusy: boolean,
	isNearComputer: boolean?,
	_garageNumber: string?
)
	if not mounted then
		return
	end

	local near = if isNearComputer == nil then true else isNearComputer
	cachedNearComputer = near
	cachedAutoRollActive = autoRollActive
	cachedAutoRollUnlocked = snapshot.unlocks.autoRoll and snapshot.upgrades.autoRoll >= 1

	local maxUnlocked = math.clamp(snapshot.upgrades.multiRoll, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL)
	selectedBatchCount = math.clamp(snapshot.automation.selectedRollCount, 1, maxUnlocked)

	local totalCost = EconomyConfig.getRollCost(selectedBatchCount) or (EconomyConfig.ROLL_COST * selectedBatchCount)
	local hasFunds = snapshot.balance >= totalCost
	local hasSpace = (#snapshot.plates + selectedBatchCount) <= ProfileConfig.MAX_COLLECTION_SIZE

	for count, btn in batchButtons do
		local unlocked = count <= maxUnlocked
		batchUnlockedMap[count] = unlocked
		local selected = count == selectedBatchCount
		local lockIco = batchLockIcons[count]
		if lockIco then
			lockIco.Visible = not unlocked
		end

		if not unlocked then
			btn.setStyle(`x{count}`, Theme.Colors.LockedBg, Theme.Colors.Locked, Theme.Colors.Border, true)
		elseif selected then
			btn.setStyle(`x{count}`, Theme.Colors.Primary, Theme.Colors.TextPrimary, Theme.Colors.PrimaryAccent, true)
		else
			btn.setStyle(`x{count}`, Theme.Colors.SurfaceElevated, Theme.Colors.TextSecondary, Theme.Colors.BorderLight, true)
		end
	end

	if controlsDock then
		controlsDock.Visible = near
	end

	if near and rollButton then
		if isBusy then
			rollButton.setStyle(
				"...",
				Theme.Colors.SurfaceElevated,
				Theme.Colors.TextSecondary,
				Theme.Colors.Border,
				false
			)
		elseif not hasSpace then
			rollButton.setStyle(
				"Склад полон",
				Theme.Colors.DangerBg,
				Theme.Colors.Danger,
				Theme.Colors.Danger,
				false
			)
		elseif not hasFunds then
			rollButton.setStyle(
				`Мало ₽ · {Theme.formatCurrency(totalCost)}`,
				Theme.Colors.DangerBg,
				Theme.Colors.Danger,
				Theme.Colors.Danger,
				false
			)
		else
			rollButton.setStyle(
				`КРУТИТЬ - {Theme.formatCurrency(totalCost)}`,
				Theme.Colors.Success,
				Theme.Colors.TextPrimary,
				Theme.darkenColor(Theme.Colors.Success, 0.25),
				true
			)
		end
	end

	if near and autoSwitchBtn and autoSwitchTrack and autoSwitchThumb and autoSwitchLabel then
		local locked = not cachedAutoRollUnlocked
		if autoSwitchLock then
			autoSwitchLock.Visible = locked
		end
		autoSwitchLabel.Position = if locked then UDim2.fromOffset(22, 0) else UDim2.fromOffset(0, 0)
		autoSwitchLabel.Size = if locked then UDim2.new(1, -74, 1, 0) else UDim2.new(1, -54, 1, 0)

		if locked then
			autoSwitchLabel.TextColor3 = Theme.Colors.Locked
			autoSwitchTrack.BackgroundColor3 = Theme.Colors.SurfaceMuted
			autoSwitchThumb.Position = UDim2.new(0, 3, 0.5, 0)
			autoSwitchThumb.BackgroundColor3 = Theme.Colors.Locked
		elseif autoRollActive then
			autoSwitchLabel.TextColor3 = Theme.Colors.Success
			autoSwitchTrack.BackgroundColor3 = Theme.Colors.Success
			autoSwitchThumb.Position = UDim2.new(1, -23, 0.5, 0)
			autoSwitchThumb.BackgroundColor3 = Theme.Colors.TextPrimary
		else
			autoSwitchLabel.TextColor3 = Theme.Colors.TextPrimary
			autoSwitchTrack.BackgroundColor3 = Theme.Colors.SurfaceMuted
			autoSwitchThumb.Position = UDim2.new(0, 3, 0.5, 0)
			autoSwitchThumb.BackgroundColor3 = Theme.Colors.TextSecondary
		end
	end
end

return RollPage
