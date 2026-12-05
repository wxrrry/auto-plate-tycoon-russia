--!strict
--[[
	HudView: Adaptive workshop-styled HUD showing balance, collection count,
	roll power, upgrade levels, live automation indicators, and low-balance alerts.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)

export type HudRenderModel = {
	balanceText: string,
	collectionText: string,
	placedHintText: string,
	rollPowerText: string,
	rollCostText: string,
	multiRollLevelText: string,
	autoRollLevelText: string,
	autoSellLevelText: string,
	lowBalanceVisible: boolean,
	lowBalanceText: string,
	autoRollStatusText: string,
	autoRollStatusTone: "Active" | "Stopped" | "Warning" | "Locked",
	autoSellStatusText: string,
	autoSellStatusTone: "Active" | "Stopped" | "Locked",
}

local PULSE_INFO = TweenInfo.new(0.75, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

local HudView = {}

local screenGui: ScreenGui? = nil
local rootPanel: Frame? = nil
local uiScale: UIScale? = nil

local balanceValueLabel: TextLabel? = nil
local collectionValueLabel: TextLabel? = nil
local collectionSubLabel: TextLabel? = nil
local rollPowerLabel: TextLabel? = nil
local rollCostLabel: TextLabel? = nil

local multiChipValue: TextLabel? = nil
local autoRollChipValue: TextLabel? = nil
local autoSellChipValue: TextLabel? = nil

local lowBalanceBanner: Frame? = nil
local lowBalanceLabel: TextLabel? = nil

local autoRollBadge: Frame? = nil
local autoRollStroke: UIStroke? = nil
local autoRollDot: Frame? = nil
local autoRollLabel: TextLabel? = nil

local autoSellBadge: Frame? = nil
local autoSellStroke: UIStroke? = nil
local autoSellDot: Frame? = nil
local autoSellLabel: TextLabel? = nil

local pulseTween: Tween? = nil
local unbindViewport: (() -> ())? = nil

local function updateResponsiveLayout(vp: Vector2)
	if not uiScale or not rootPanel then
		return
	end
	if vp.X < 640 then
		uiScale.Scale = 0.78
		rootPanel.Position = UDim2.fromOffset(10, 10)
	elseif vp.X < 1000 then
		uiScale.Scale = 0.90
		rootPanel.Position = UDim2.fromOffset(12, 12)
	else
		uiScale.Scale = 1.0
		rootPanel.Position = UDim2.fromOffset(16, 14)
	end
end

local function createStatCard(name: string, titleText: string, layoutOrder: number): (Frame, TextLabel, TextLabel)
	local card = Instance.new("Frame")
	card.Name = name
	card.BackgroundColor3 = Theme.Colors.SurfaceElevated
	card.BorderSizePixel = 0
	card.Size = UDim2.new(0.5, -4, 0, 62)
	card.LayoutOrder = layoutOrder

	Theme.addCorner(card, Theme.Radii.Small)
	Theme.addStroke(card, Theme.Colors.Border, 1, 0.2)
	Theme.addPadding(card, 7, 10)

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 14)
	title.Text = titleText
	title.TextColor3 = Theme.Colors.TextMuted
	title.Font = Theme.Fonts.Bold
	title.TextSize = 10
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = card

	local value = Instance.new("TextLabel")
	value.Name = "Value"
	value.BackgroundTransparency = 1
	value.Position = UDim2.fromOffset(0, 15)
	value.Size = UDim2.new(1, 0, 0, 20)
	value.Text = "..."
	value.TextColor3 = Theme.Colors.TextPrimary
	value.Font = Theme.Fonts.Bold
	value.TextSize = 17
	value.TextXAlignment = Enum.TextXAlignment.Left
	value.TextTruncate = Enum.TextTruncate.AtEnd
	value.Parent = card

	local sub = Instance.new("TextLabel")
	sub.Name = "SubLabel"
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromOffset(0, 35)
	sub.Size = UDim2.new(1, 0, 0, 12)
	sub.Text = ""
	sub.TextColor3 = Theme.Colors.TextSecondary
	sub.Font = Theme.Fonts.SemiBold
	sub.TextSize = 10
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextTruncate = Enum.TextTruncate.AtEnd
	sub.Parent = card

	return card, value, sub
end

local function createUpgradeChip(name: string, titleText: string, layoutOrder: number): (Frame, TextLabel)
	local chip = Instance.new("Frame")
	chip.Name = name
	chip.BackgroundColor3 = Theme.Colors.SurfaceMuted
	chip.BorderSizePixel = 0
	chip.Size = UDim2.new(1 / 3, -4, 0, 40)
	chip.LayoutOrder = layoutOrder

	Theme.addCorner(chip, Theme.Radii.Small)
	Theme.addStroke(chip, Theme.Colors.Border, 1, 0.35)
	Theme.addPadding(chip, 5, 6)

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 12)
	title.Text = titleText
	title.TextColor3 = Theme.Colors.TextMuted
	title.Font = Theme.Fonts.SemiBold
	title.TextSize = 9
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Parent = chip

	local value = Instance.new("TextLabel")
	value.Name = "Value"
	value.BackgroundTransparency = 1
	value.Position = UDim2.fromOffset(0, 14)
	value.Size = UDim2.new(1, 0, 0, 16)
	value.Text = "—"
	value.TextColor3 = Theme.Colors.TextPrimary
	value.Font = Theme.Fonts.Bold
	value.TextSize = 12
	value.TextXAlignment = Enum.TextXAlignment.Center
	value.TextTruncate = Enum.TextTruncate.AtEnd
	value.Parent = chip

	return chip, value
end

local function createStatusRow(name: string, layoutOrder: number): (Frame, UIStroke, Frame, TextLabel)
	local row = Instance.new("Frame")
	row.Name = name
	row.BackgroundColor3 = Theme.Colors.LockedBg
	row.BorderSizePixel = 0
	row.Size = UDim2.new(1, 0, 0, 26)
	row.LayoutOrder = layoutOrder

	Theme.addCorner(row, Theme.Radii.Small)
	local stroke = Theme.addStroke(row, Theme.Colors.Border, 1, 0.15)
	Theme.addPadding(row, 4, 9)

	local dot = Instance.new("Frame")
	dot.Name = "StatusDot"
	dot.Size = UDim2.fromOffset(8, 8)
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.fromScale(0, 0.5)
	dot.BackgroundColor3 = Theme.Colors.Locked
	dot.BorderSizePixel = 0
	Theme.addCorner(dot, Theme.Radii.Pill)
	dot.Parent = row

	local label = Instance.new("TextLabel")
	label.Name = "StatusText"
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(15, 0)
	label.Size = UDim2.new(1, -15, 1, 0)
	label.Text = "..."
	label.TextColor3 = Theme.Colors.TextSecondary
	label.Font = Theme.Fonts.Bold
	label.TextSize = 11
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = row

	return row, stroke, dot, label
end

local function applyTone(
	badge: Frame?,
	stroke: UIStroke?,
	dot: Frame?,
	label: TextLabel?,
	tone: "Active" | "Stopped" | "Warning" | "Locked"
)
	if not badge or not stroke or not dot or not label then
		return
	end
	if tone == "Active" then
		badge.BackgroundColor3 = Theme.Colors.SuccessBg
		stroke.Color = Theme.Colors.Success
		dot.BackgroundColor3 = Theme.Colors.Success
		label.TextColor3 = Theme.Colors.TextPrimary
	elseif tone == "Warning" then
		badge.BackgroundColor3 = Theme.Colors.DangerBg
		stroke.Color = Theme.Colors.Danger
		dot.BackgroundColor3 = Theme.Colors.Danger
		label.TextColor3 = Theme.Colors.TextPrimary
	elseif tone == "Stopped" then
		badge.BackgroundColor3 = Theme.Colors.SurfaceMuted
		stroke.Color = Theme.Colors.BorderLight
		dot.BackgroundColor3 = Theme.Colors.AccentAmber
		label.TextColor3 = Theme.Colors.TextSecondary
	else
		badge.BackgroundColor3 = Theme.Colors.LockedBg
		stroke.Color = Theme.Colors.Border
		dot.BackgroundColor3 = Theme.Colors.Locked
		label.TextColor3 = Theme.Colors.TextMuted
	end
end

local function setAutoRollPulse(isRunning: boolean)
	if pulseTween then
		pulseTween:Cancel()
		pulseTween = nil
	end
	if autoRollDot then
		autoRollDot.BackgroundTransparency = 0
		if isRunning then
			local tween = TweenService:Create(autoRollDot, PULSE_INFO, {
				BackgroundTransparency = 0.65,
			})
			pulseTween = tween
			tween:Play()
		end
	end
end

--- Builds the HUD ScreenGui under LocalPlayer.PlayerGui.
function HudView.mount()
	if screenGui then
		return
	end

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "HudGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local panel = Instance.new("Frame")
	panel.Name = "WorkshopHudPanel"
	panel.BackgroundColor3 = Theme.Colors.Background
	panel.BorderSizePixel = 0
	panel.Position = UDim2.fromOffset(16, 14)
	panel.Size = UDim2.new(0, 316, 0, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y

	local scale = Instance.new("UIScale")
	scale.Parent = panel

	Theme.addCorner(panel, Theme.Radii.Medium)
	Theme.addStroke(panel, Theme.Colors.Border, 1, 0.1)
	Theme.addShadow(panel, 0.45)
	Theme.addPadding(panel, 10, 12)

	local panelLayout = Instance.new("UIListLayout")
	panelLayout.FillDirection = Enum.FillDirection.Vertical
	panelLayout.SortOrder = Enum.SortOrder.LayoutOrder
	panelLayout.Padding = UDim.new(0, 8)
	panelLayout.Parent = panel

	-- Header: GAI plate-style badge + ГСК title
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, 0, 0, 22)
	header.LayoutOrder = 1

	local headerLayout = Instance.new("UIListLayout")
	headerLayout.FillDirection = Enum.FillDirection.Horizontal
	headerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	headerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	headerLayout.Padding = UDim.new(0, 8)
	headerLayout.Parent = header

	local platePill = Instance.new("TextLabel")
	platePill.Name = "PlateBadge"
	platePill.Size = UDim2.fromOffset(42, 20)
	platePill.BackgroundColor3 = Theme.Colors.TextPrimary
	platePill.BorderSizePixel = 0
	platePill.Text = "RUS"
	platePill.TextColor3 = Theme.Colors.TextDark
	platePill.Font = Theme.Fonts.Bold
	platePill.TextSize = 11
	platePill.LayoutOrder = 1
	Theme.addCorner(platePill, Theme.Radii.Small)
	Theme.addStroke(platePill, Theme.Colors.Primary, 1.5, 0)
	platePill.Parent = header

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Name = "HeaderTitle"
	headerTitle.BackgroundTransparency = 1
	headerTitle.Size = UDim2.new(1, -52, 1, 0)
	headerTitle.Text = "ГСК «АВТОЛЮБИТЕЛЬ»"
	headerTitle.TextColor3 = Theme.Colors.TextPrimary
	headerTitle.Font = Theme.Fonts.Bold
	headerTitle.TextSize = 13
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.LayoutOrder = 2
	headerTitle.Parent = header

	header.Parent = panel

	-- Primary KPI row: Balance & Collection
	local kpiRow = Instance.new("Frame")
	kpiRow.Name = "KpiRow"
	kpiRow.BackgroundTransparency = 1
	kpiRow.Size = UDim2.new(1, 0, 0, 56)
	kpiRow.LayoutOrder = 2

	local kpiLayout = Instance.new("UIListLayout")
	kpiLayout.FillDirection = Enum.FillDirection.Horizontal
	kpiLayout.SortOrder = Enum.SortOrder.LayoutOrder
	kpiLayout.Padding = UDim.new(0, 8)
	kpiLayout.Parent = kpiRow

	local balCard, balVal, balSub = createStatCard("BalanceCard", "БАЛАНС", 1)
	balVal.TextColor3 = Theme.Colors.AccentAmber
	balCard.Parent = kpiRow

	local colCard, colVal, colSub = createStatCard("CollectionCard", "КОЛЛЕКЦИЯ", 2)
	colCard.Parent = kpiRow

	kpiRow.Parent = panel

	-- Roll power summary bar
	local powerBar = Instance.new("Frame")
	powerBar.Name = "RollPowerBar"
	powerBar.BackgroundColor3 = Theme.Colors.Surface
	powerBar.BorderSizePixel = 0
	powerBar.Size = UDim2.new(1, 0, 0, 30)
	powerBar.LayoutOrder = 3
	Theme.addCorner(powerBar, Theme.Radii.Small)
	Theme.addStroke(powerBar, Theme.Colors.Border, 1, 0.25)
	Theme.addPadding(powerBar, 4, 10)

	local pLabel = Instance.new("TextLabel")
	pLabel.Name = "RollPowerLabel"
	pLabel.BackgroundTransparency = 1
	pLabel.Size = UDim2.new(0.55, 0, 1, 0)
	pLabel.Text = "Мощность: ×1"
	pLabel.TextColor3 = Theme.Colors.TextPrimary
	pLabel.Font = Theme.Fonts.Bold
	pLabel.TextSize = 12
	pLabel.TextXAlignment = Enum.TextXAlignment.Left
	pLabel.Parent = powerBar

	local cLabel = Instance.new("TextLabel")
	cLabel.Name = "RollCostLabel"
	cLabel.BackgroundTransparency = 1
	cLabel.Position = UDim2.fromScale(0.55, 0)
	cLabel.Size = UDim2.new(0.45, 0, 1, 0)
	cLabel.Text = "100 ₽ / крутка"
	cLabel.TextColor3 = Theme.Colors.TextSecondary
	cLabel.Font = Theme.Fonts.SemiBold
	cLabel.TextSize = 11
	cLabel.TextXAlignment = Enum.TextXAlignment.Right
	cLabel.Parent = powerBar

	powerBar.Parent = panel

	-- Upgrade levels row
	local upgradesRow = Instance.new("Frame")
	upgradesRow.Name = "UpgradesRow"
	upgradesRow.BackgroundTransparency = 1
	upgradesRow.Size = UDim2.new(1, 0, 0, 40)
	upgradesRow.LayoutOrder = 4

	local upgLayout = Instance.new("UIListLayout")
	upgLayout.FillDirection = Enum.FillDirection.Horizontal
	upgLayout.SortOrder = Enum.SortOrder.LayoutOrder
	upgLayout.Padding = UDim.new(0, 6)
	upgLayout.Parent = upgradesRow

	local mChip, mVal = createUpgradeChip("MultiChip", "МУЛЬТИ", 1)
	mChip.Parent = upgradesRow
	local arChip, arVal = createUpgradeChip("AutoRollChip", "АВТОКРУТКА", 2)
	arChip.Parent = upgradesRow
	local asChip, asVal = createUpgradeChip("AutoSellChip", "АВТОПРОДАЖА", 3)
	asChip.Parent = upgradesRow

	upgradesRow.Parent = panel

	-- Low-balance warning banner (visible only when balance < roll cost)
	local lowBanner = Instance.new("Frame")
	lowBanner.Name = "LowBalanceBanner"
	lowBanner.BackgroundColor3 = Theme.Colors.DangerBg
	lowBanner.BorderSizePixel = 0
	lowBanner.Size = UDim2.new(1, 0, 0, 24)
	lowBanner.Visible = false
	lowBanner.LayoutOrder = 5
	Theme.addCorner(lowBanner, Theme.Radii.Small)
	Theme.addStroke(lowBanner, Theme.Colors.Danger, 1, 0.1)
	Theme.addPadding(lowBanner, 3, 9)

	local lowLbl = Instance.new("TextLabel")
	lowLbl.Name = "LowBalanceText"
	lowLbl.BackgroundTransparency = 1
	lowLbl.Size = UDim2.fromScale(1, 1)
	lowLbl.Text = "! Недостаточно денег для крутки"
	lowLbl.TextColor3 = Theme.Colors.TextPrimary
	lowLbl.Font = Theme.Fonts.Bold
	lowLbl.TextSize = 11
	lowLbl.TextXAlignment = Enum.TextXAlignment.Left
	lowLbl.Parent = lowBanner

	lowBanner.Parent = panel

	-- Automation status badges
	local arBadge, arStroke, arDot, arText = createStatusRow("AutoRollStatus", 6)
	arBadge.Parent = panel

	local asBadge, asStroke, asDot, asText = createStatusRow("AutoSellStatus", 7)
	asBadge.Parent = panel

	panel.Parent = gui
	gui.Parent = playerGui

	screenGui = gui
	rootPanel = panel
	uiScale = scale

	balanceValueLabel = balVal
	collectionValueLabel = colVal
	collectionSubLabel = colSub
	rollPowerLabel = pLabel
	rollCostLabel = cLabel

	multiChipValue = mVal
	autoRollChipValue = arVal
	autoSellChipValue = asVal

	lowBalanceBanner = lowBanner
	lowBalanceLabel = lowLbl

	autoRollBadge = arBadge
	autoRollStroke = arStroke
	autoRollDot = arDot
	autoRollLabel = arText

	autoSellBadge = asBadge
	autoSellStroke = asStroke
	autoSellDot = asDot
	autoSellLabel = asText

	-- Keep balSub clean until needed
	balSub.Text = "Ноутбук в гараже"

	if unbindViewport then
		unbindViewport()
	end
	unbindViewport = Theme.bindViewportChanged(updateResponsiveLayout)
end

--- Updates all HUD labels and visual status indicators from the rendered model.
function HudView.render(model: HudRenderModel)
	if not screenGui then
		HudView.mount()
	end

	if balanceValueLabel then
		balanceValueLabel.Text = model.balanceText
	end
	if collectionValueLabel then
		collectionValueLabel.Text = model.collectionText
	end
	if collectionSubLabel then
		collectionSubLabel.Text = model.placedHintText
	end
	if rollPowerLabel then
		rollPowerLabel.Text = model.rollPowerText
	end
	if rollCostLabel then
		rollCostLabel.Text = model.rollCostText
	end

	if multiChipValue then
		multiChipValue.Text = model.multiRollLevelText
	end
	if autoRollChipValue then
		autoRollChipValue.Text = model.autoRollLevelText
	end
	if autoSellChipValue then
		autoSellChipValue.Text = model.autoSellLevelText
	end

	if lowBalanceBanner and lowBalanceLabel then
		lowBalanceBanner.Visible = model.lowBalanceVisible
		lowBalanceLabel.Text = model.lowBalanceText
	end

	if autoRollLabel then
		autoRollLabel.Text = model.autoRollStatusText
	end
	applyTone(autoRollBadge, autoRollStroke, autoRollDot, autoRollLabel, model.autoRollStatusTone)
	setAutoRollPulse(model.autoRollStatusTone == "Active")

	if autoSellLabel then
		autoSellLabel.Text = model.autoSellStatusText
	end
	applyTone(autoSellBadge, autoSellStroke, autoSellDot, autoSellLabel, model.autoSellStatusTone)
end

return HudView
