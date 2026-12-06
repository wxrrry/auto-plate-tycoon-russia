--!strict
--[[
	HudView: Automotive cockpit-styled bottom-center HUD dashboard featuring
	character portrait, telemetry cards (balance, collection, roll power),
	live automation LED indicators, and 5 quick-action icon buttons.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent:WaitForChild("Components")
local AutoIcons = require(ComponentsFolder:WaitForChild("AutoIcons") :: ModuleScript)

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
	preserveBuffVisible: boolean,
	preserveBuffText: string,
	preserveBuffColor: Color3?,
	autoRollStatusText: string,
	autoRollStatusTone: "Active" | "Stopped" | "Warning" | "Locked",
	autoSellStatusText: string,
	autoSellStatusTone: "Active" | "Stopped" | "Locked",
}

local DASHBOARD_WIDTH = 684
local PULSE_INFO = TweenInfo.new(0.75, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
local HOVER_TWEEN = TweenInfo.new(Theme.Motion.Fast, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local HudView = {}

local screenGui: ScreenGui? = nil
local rootDock: Frame? = nil
local uiScale: UIScale? = nil

local portraitImage: ImageLabel? = nil
local playerNameLabel: TextLabel? = nil

local balanceValueLabel: TextLabel? = nil
local collectionValueLabel: TextLabel? = nil
local collectionSubLabel: TextLabel? = nil
local rollPowerLabel: TextLabel? = nil
local rollCostLabel: TextLabel? = nil

local upgradeSubLabel: TextLabel? = nil

local lowBalanceBanner: Frame? = nil
local lowBalanceLabel: TextLabel? = nil
local preserveBuffBanner: Frame? = nil
local preserveBuffStroke: UIStroke? = nil
local preserveBuffLabel: TextLabel? = nil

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
local onQuickAction: ((actionId: string) -> ())? = nil

local function updateResponsiveLayout(vp: Vector2)
	if not uiScale or not rootDock then
		return
	end
	if vp.X < 640 then
		uiScale.Scale = math.clamp((vp.X - 16) / DASHBOARD_WIDTH, 0.52, 0.78)
		rootDock.Position = UDim2.new(0.5, 0, 1, -8)
	elseif vp.X < 1000 then
		uiScale.Scale = 0.86
		rootDock.Position = UDim2.new(0.5, 0, 1, -12)
	else
		uiScale.Scale = 1.0
		rootDock.Position = UDim2.new(0.5, 0, 1, -14)
	end
end

local function createTelemetryCard(
	name: string,
	titleText: string,
	iconKind: AutoIcons.IconKind,
	iconColor: Color3,
	layoutOrder: number
): (Frame, TextLabel, TextLabel)
	local card = Instance.new("Frame")
	card.Name = name
	card.BackgroundColor3 = Theme.Colors.SurfaceElevated
	card.BorderSizePixel = 0
	card.Size = UDim2.new(1 / 3, -6, 1, 0)
	card.LayoutOrder = layoutOrder

	Theme.addCorner(card, Theme.Radii.Small)
	Theme.addStroke(card, Theme.Colors.Border, 1, 0.18)
	Theme.addMetallicGradient(card, 90)
	Theme.addPadding(card, 6, 8)

	local icon = AutoIcons.create(iconKind, 22, iconColor)
	icon.Position = UDim2.fromOffset(0, 8)
	icon.Parent = card

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(28, 0)
	title.Size = UDim2.new(1, -28, 0, 12)
	title.Text = titleText
	title.TextColor3 = Theme.Colors.TextMuted
	title.Font = Theme.Fonts.Bold
	title.TextSize = 9
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = card

	local value = Instance.new("TextLabel")
	value.Name = "Value"
	value.BackgroundTransparency = 1
	value.Position = UDim2.fromOffset(28, 12)
	value.Size = UDim2.new(1, -28, 0, 18)
	value.Text = "..."
	value.TextColor3 = Theme.Colors.TextPrimary
	value.Font = Theme.Fonts.Bold
	value.TextSize = 15
	value.TextXAlignment = Enum.TextXAlignment.Left
	value.TextTruncate = Enum.TextTruncate.AtEnd
	value.Parent = card

	local sub = Instance.new("TextLabel")
	sub.Name = "SubLabel"
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromOffset(28, 30)
	sub.Size = UDim2.new(1, -28, 0, 12)
	sub.Text = ""
	sub.TextColor3 = Theme.Colors.TextSecondary
	sub.Font = Theme.Fonts.SemiBold
	sub.TextSize = 9
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextTruncate = Enum.TextTruncate.AtEnd
	sub.Parent = card

	return card, value, sub
end

local function createLedPill(name: string, layoutOrder: number): (Frame, UIStroke, Frame, TextLabel)
	local row = Instance.new("Frame")
	row.Name = name
	row.BackgroundColor3 = Theme.Colors.LockedBg
	row.BorderSizePixel = 0
	row.Size = UDim2.new(1, 0, 0, 21)
	row.LayoutOrder = layoutOrder

	Theme.addCorner(row, Theme.Radii.Small)
	local stroke = Theme.addStroke(row, Theme.Colors.Border, 1, 0.2)
	Theme.addPadding(row, 2, 7)

	local dot = Instance.new("Frame")
	dot.Name = "StatusDot"
	dot.Size = UDim2.fromOffset(7, 7)
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.fromScale(0, 0.5)
	dot.BackgroundColor3 = Theme.Colors.Locked
	dot.BorderSizePixel = 0
	Theme.addCorner(dot, Theme.Radii.Pill)
	dot.Parent = row

	local label = Instance.new("TextLabel")
	label.Name = "StatusText"
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(12, 0)
	label.Size = UDim2.new(1, -12, 1, 0)
	label.Text = "..."
	label.TextColor3 = Theme.Colors.TextSecondary
	label.Font = Theme.Fonts.Bold
	label.TextSize = 10
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = row

	return row, stroke, dot, label
end

local function createDockButton(
	actionId: string,
	titleText: string,
	subText: string,
	iconKind: AutoIcons.IconKind,
	accentColor: Color3,
	isPrimary: boolean,
	layoutOrder: number
): (TextButton, TextLabel)
	local restBg = if isPrimary then Theme.Colors.Primary else Theme.Colors.SurfaceElevated
	local restBorder = if isPrimary then Theme.Colors.Info else Theme.Colors.BorderLight
	local activeTween: Tween? = nil

	local btn = Instance.new("TextButton")
	btn.Name = `Action_{actionId}`
	btn.Size = UDim2.new(1 / 5, -5, 1, 0)
	btn.BackgroundColor3 = restBg
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.LayoutOrder = layoutOrder

	Theme.addCorner(btn, Theme.Radii.Small)
	local stroke = Theme.addStroke(btn, restBorder, 1, 0.2)
	Theme.addMetallicGradient(btn, 90)
	Theme.addPadding(btn, 6, 8)

	local icon = AutoIcons.create(iconKind, 22, if isPrimary then Theme.Colors.TextPrimary else accentColor)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 0, 0.5, 0)
	icon.Parent = btn

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(26, 2)
	title.Size = UDim2.new(1, -26, 0, 15)
	title.Text = titleText
	title.TextColor3 = Theme.Colors.TextPrimary
	title.Font = Theme.Fonts.Bold
	title.TextSize = 11
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Parent = btn

	local sub = Instance.new("TextLabel")
	sub.Name = "Sub"
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromOffset(26, 17)
	sub.Size = UDim2.new(1, -26, 0, 12)
	sub.Text = subText
	sub.TextColor3 = if isPrimary then Theme.Colors.TextPrimary else Theme.Colors.TextMuted
	sub.Font = Theme.Fonts.SemiBold
	sub.TextSize = 9
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextTruncate = Enum.TextTruncate.AtEnd
	sub.Parent = btn

	local function tweenBg(target: Color3)
		if activeTween then
			activeTween:Cancel()
		end
		local t = TweenService:Create(btn, HOVER_TWEEN, { BackgroundColor3 = target })
		activeTween = t
		t:Play()
	end

	btn.MouseEnter:Connect(function()
		tweenBg(restBg:Lerp(Color3.fromRGB(255, 255, 255), 0.14))
		stroke.Transparency = 0
	end)
	btn.MouseLeave:Connect(function()
		tweenBg(restBg)
		stroke.Transparency = 0.2
	end)
	btn.MouseButton1Down:Connect(function()
		tweenBg(restBg:Lerp(Color3.fromRGB(0, 0, 0), 0.15))
	end)
	btn.MouseButton1Up:Connect(function()
		tweenBg(restBg:Lerp(Color3.fromRGB(255, 255, 255), 0.12))
	end)
	btn.Activated:Connect(function()
		if onQuickAction then
			onQuickAction(actionId)
		end
	end)

	return btn, sub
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

--- Registers a callback invoked when the player clicks one of the bottom-dock icon buttons.
function HudView.setOnQuickAction(cb: (actionId: string) -> ())
	onQuickAction = cb
end

--- Builds the bottom-center automotive HUD ScreenGui under LocalPlayer.PlayerGui.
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

	-- Bottom-center dashboard container
	local dock = Instance.new("Frame")
	dock.Name = "AutomotiveHudDock"
	dock.AnchorPoint = Vector2.new(0.5, 1)
	dock.Position = UDim2.new(0.5, 0, 1, -14)
	dock.Size = UDim2.new(0, DASHBOARD_WIDTH, 0, 0)
	dock.AutomaticSize = Enum.AutomaticSize.Y
	dock.BackgroundColor3 = Theme.Colors.Background
	dock.BorderSizePixel = 0

	local scale = Instance.new("UIScale")
	scale.Parent = dock

	Theme.addCorner(dock, Theme.Radii.Large)
	Theme.addStroke(dock, Theme.Colors.BorderLight, 1.5, 0.15)
	Theme.addShadow(dock, 0.35)
	Theme.addMetallicGradient(dock, 90)

	-- Top Russian tricolor automotive accent bar (outside UIListLayout)
	local stripeBar = Instance.new("Frame")
	stripeBar.Name = "RacingAccentBar"
	stripeBar.BackgroundTransparency = 1
	stripeBar.Size = UDim2.new(1, -24, 0, 3)
	stripeBar.Position = UDim2.fromOffset(12, 0)
	stripeBar.Parent = dock

	local stripeColors = {
		Color3.fromRGB(240, 244, 250),
		Theme.Colors.Primary,
		Color3.fromRGB(214, 52, 48),
	}
	for i, col in stripeColors do
		local seg = Instance.new("Frame")
		seg.Name = `Stripe_{i}`
		seg.BorderSizePixel = 0
		seg.BackgroundColor3 = col
		seg.Size = UDim2.new(1 / 3, 0, 1, 0)
		seg.Position = UDim2.fromScale((i - 1) / 3, 0)
		seg.Parent = stripeBar
	end

	local body = Instance.new("Frame")
	body.Name = "DockBody"
	body.BackgroundTransparency = 1
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	Theme.addPadding(body, 10, 12)
	body.Parent = dock

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.FillDirection = Enum.FillDirection.Vertical
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 8)
	bodyLayout.Parent = body

	-- Optional Active Basement Preserve Buff Strip above main cockpit row
	local buffBanner = Instance.new("Frame")
	buffBanner.Name = "PreserveBuffBanner"
	buffBanner.BackgroundColor3 = Theme.Colors.WarningBg
	buffBanner.BorderSizePixel = 0
	buffBanner.Size = UDim2.new(1, 0, 0, 22)
	buffBanner.Visible = false
	buffBanner.LayoutOrder = -1
	Theme.addCorner(buffBanner, Theme.Radii.Small)
	local buffStroke = Theme.addStroke(buffBanner, Theme.Colors.AccentAmber, 1, 0.1)
	Theme.addPadding(buffBanner, 2, 10)

	local buffLbl = Instance.new("TextLabel")
	buffLbl.Name = "PreserveBuffText"
	buffLbl.BackgroundTransparency = 1
	buffLbl.Size = UDim2.fromScale(1, 1)
	buffLbl.Text = "ЗАКАТКА УДАЧИ"
	buffLbl.TextColor3 = Theme.Colors.AccentAmber
	buffLbl.Font = Theme.Fonts.Bold
	buffLbl.TextSize = 11
	buffLbl.TextXAlignment = Enum.TextXAlignment.Center
	buffLbl.Parent = buffBanner
	buffBanner.Parent = body

	-- Optional Low-Balance Alert Strip above main cockpit row
	local lowBanner = Instance.new("Frame")
	lowBanner.Name = "LowBalanceBanner"
	lowBanner.BackgroundColor3 = Theme.Colors.DangerBg
	lowBanner.BorderSizePixel = 0
	lowBanner.Size = UDim2.new(1, 0, 0, 22)
	lowBanner.Visible = false
	lowBanner.LayoutOrder = 0
	Theme.addCorner(lowBanner, Theme.Radii.Small)
	Theme.addStroke(lowBanner, Theme.Colors.Danger, 1, 0.1)
	Theme.addPadding(lowBanner, 2, 10)

	local lowLbl = Instance.new("TextLabel")
	lowLbl.Name = "LowBalanceText"
	lowLbl.BackgroundTransparency = 1
	lowLbl.Size = UDim2.fromScale(1, 1)
	lowLbl.Text = "! Недостаточно денег для крутки"
	lowLbl.TextColor3 = Theme.Colors.TextPrimary
	lowLbl.Font = Theme.Fonts.Bold
	lowLbl.TextSize = 11
	lowLbl.TextXAlignment = Enum.TextXAlignment.Center
	lowLbl.Parent = lowBanner
	lowBanner.Parent = body

	-- Main horizontal cockpit row: Driver Profile (left) + Telemetry & Action Buttons (right)
	local mainRow = Instance.new("Frame")
	mainRow.Name = "CockpitRow"
	mainRow.BackgroundTransparency = 1
	mainRow.Size = UDim2.new(1, 0, 0, 104)
	mainRow.LayoutOrder = 1
	mainRow.Parent = body

	-- Driver Card (Character portrait + name + LED indicators)
	local driverCard = Instance.new("Frame")
	driverCard.Name = "DriverCard"
	driverCard.BackgroundColor3 = Theme.Colors.Surface
	driverCard.BorderSizePixel = 0
	driverCard.Size = UDim2.new(0, 186, 1, 0)
	Theme.addCorner(driverCard, Theme.Radii.Medium)
	Theme.addStroke(driverCard, Theme.Colors.Border, 1, 0.15)
	Theme.addPadding(driverCard, 8, 8)
	driverCard.Parent = mainRow

	local avatarFrame = Instance.new("Frame")
	avatarFrame.Name = "PortraitFrame"
	avatarFrame.BackgroundColor3 = Theme.Colors.SurfaceElevated
	avatarFrame.BorderSizePixel = 0
	avatarFrame.Size = UDim2.fromOffset(44, 44)
	Theme.addCorner(avatarFrame, Theme.Radii.Pill)
	Theme.addStroke(avatarFrame, Theme.Colors.Primary, 2, 0)
	avatarFrame.Parent = driverCard

	local avatarImg = Instance.new("ImageLabel")
	avatarImg.Name = "AvatarPortrait"
	avatarImg.BackgroundTransparency = 1
	avatarImg.Size = UDim2.fromScale(1, 1)
	avatarImg.Image = ""
	Theme.addCorner(avatarImg, Theme.Radii.Pill)
	avatarImg.Parent = avatarFrame

	-- Tiny RUS tag on portrait
	local rusBadge = Instance.new("TextLabel")
	rusBadge.Name = "RusPlateTag"
	rusBadge.AnchorPoint = Vector2.new(0.5, 1)
	rusBadge.Position = UDim2.new(0.5, 0, 1, 3)
	rusBadge.Size = UDim2.fromOffset(28, 12)
	rusBadge.BackgroundColor3 = Color3.fromRGB(242, 245, 250)
	rusBadge.BorderSizePixel = 0
	rusBadge.Text = "RUS"
	rusBadge.TextColor3 = Theme.Colors.TextDark
	rusBadge.Font = Theme.Fonts.Bold
	rusBadge.TextSize = 8
	Theme.addCorner(rusBadge, UDim.new(0, 3))
	Theme.addStroke(rusBadge, Theme.Colors.Primary, 1, 0)
	rusBadge.Parent = avatarFrame

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Name = "DriverName"
	nameLbl.BackgroundTransparency = 1
	nameLbl.Position = UDim2.fromOffset(52, 2)
	nameLbl.Size = UDim2.new(1, -52, 0, 16)
	nameLbl.Text = player.DisplayName
	nameLbl.TextColor3 = Theme.Colors.TextPrimary
	nameLbl.Font = Theme.Fonts.Bold
	nameLbl.TextSize = 12
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.Parent = driverCard

	local clubLbl = Instance.new("TextLabel")
	clubLbl.Name = "ClubTitle"
	clubLbl.BackgroundTransparency = 1
	clubLbl.Position = UDim2.fromOffset(52, 18)
	clubLbl.Size = UDim2.new(1, -52, 0, 12)
	clubLbl.Text = "ГСК «АВТОЛЮБИТЕЛЬ»"
	clubLbl.TextColor3 = Theme.Colors.AccentAmber
	clubLbl.Font = Theme.Fonts.SemiBold
	clubLbl.TextSize = 9
	clubLbl.TextXAlignment = Enum.TextXAlignment.Left
	clubLbl.TextTruncate = Enum.TextTruncate.AtEnd
	clubLbl.Parent = driverCard

	local ledStack = Instance.new("Frame")
	ledStack.Name = "LedStack"
	ledStack.BackgroundTransparency = 1
	ledStack.Position = UDim2.fromOffset(0, 48)
	ledStack.Size = UDim2.new(1, 0, 0, 44)
	ledStack.Parent = driverCard

	local ledLayout = Instance.new("UIListLayout")
	ledLayout.FillDirection = Enum.FillDirection.Vertical
	ledLayout.SortOrder = Enum.SortOrder.LayoutOrder
	ledLayout.Padding = UDim.new(0, 3)
	ledLayout.Parent = ledStack

	local arBadge, arStroke, arDot, arText = createLedPill("AutoRollLed", 1)
	arBadge.Parent = ledStack
	local asBadge, asStroke, asDot, asText = createLedPill("AutoSellLed", 2)
	asBadge.Parent = ledStack

	-- Right Cockpit Panel: Telemetry Row + 5 Action Icon Buttons
	local cockpitRight = Instance.new("Frame")
	cockpitRight.Name = "CockpitRight"
	cockpitRight.BackgroundTransparency = 1
	cockpitRight.Position = UDim2.fromOffset(196, 0)
	cockpitRight.Size = UDim2.new(1, -196, 1, 0)
	cockpitRight.Parent = mainRow

	-- Top Telemetry Row (Balance, Collection, Power/RPM)
	local telemetryRow = Instance.new("Frame")
	telemetryRow.Name = "TelemetryRow"
	telemetryRow.BackgroundTransparency = 1
	telemetryRow.Size = UDim2.new(1, 0, 0, 50)
	telemetryRow.Parent = cockpitRight

	local telLayout = Instance.new("UIListLayout")
	telLayout.FillDirection = Enum.FillDirection.Horizontal
	telLayout.SortOrder = Enum.SortOrder.LayoutOrder
	telLayout.Padding = UDim.new(0, 8)
	telLayout.Parent = telemetryRow

	local balCard, balVal, balSub = createTelemetryCard("BalanceCard", "БАЛАНС", "Coin", Theme.Colors.AccentAmber, 1)
	balVal.TextColor3 = Theme.Colors.AccentAmber
	balSub.Text = "Ноутбук в гараже"
	balCard.Parent = telemetryRow

	local colCard, colVal, colSub = createTelemetryCard("CollectionCard", "НОМЕРА", "Plate", Theme.Colors.Info, 2)
	colCard.Parent = telemetryRow

	local pwrCard, pwrVal, pwrSub = createTelemetryCard("PowerCard", "МОЩНОСТЬ", "Gauge", Theme.Colors.Success, 3)
	pwrCard.Parent = telemetryRow

	-- Bottom Action Dock (5 Automotive Icon Buttons)
	local actionRow = Instance.new("Frame")
	actionRow.Name = "ActionRow"
	actionRow.BackgroundTransparency = 1
	actionRow.Position = UDim2.fromOffset(0, 58)
	actionRow.Size = UDim2.new(1, 0, 0, 46)
	actionRow.Parent = cockpitRight

	local actLayout = Instance.new("UIListLayout")
	actLayout.FillDirection = Enum.FillDirection.Horizontal
	actLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actLayout.Padding = UDim.new(0, 6)
	actLayout.Parent = actionRow

	local rollBtn, _ = createDockButton("Roll", "КРУТКА", "Старт", "Gauge", Theme.Colors.Info, true, 1)
	rollBtn.Parent = actionRow

	local autoBtn, _ = createDockButton("Automation", "АВТО", "Режим", "Turbo", Theme.Colors.Success, false, 2)
	autoBtn.Parent = actionRow

	local upgBtn, upgSub = createDockButton("Upgrades", "ТЮНИНГ", "Ур. 1", "Wrench", Theme.Colors.AccentAmber, false, 3)
	upgBtn.Parent = actionRow

	local colBtn, _ = createDockButton("Collection", "ГАРАЖ", "Каталог", "Garage", Theme.Colors.Info, false, 4)
	colBtn.Parent = actionRow

	local statBtn, _ = createDockButton("Stats", "ОТЧЁТЫ", "Профиль", "Stats", Theme.Colors.TextSecondary, false, 5)
	statBtn.Parent = actionRow

	dock.Parent = gui
	gui.Parent = playerGui

	-- Load character headshot portrait asynchronously
	task.spawn(function()
		local ok, content = pcall(function()
			return Players:GetUserThumbnailAsync(
				player.UserId,
				Enum.ThumbnailType.HeadShot,
				Enum.ThumbnailSize.Size150x150
			)
		end)
		if ok and content and avatarImg.Parent then
			avatarImg.Image = content
		end
	end)

	screenGui = gui
	rootDock = dock
	uiScale = scale

	portraitImage = avatarImg
	playerNameLabel = nameLbl

	balanceValueLabel = balVal
	collectionValueLabel = colVal
	collectionSubLabel = colSub
	rollPowerLabel = pwrVal
	rollCostLabel = pwrSub
	upgradeSubLabel = upgSub

	lowBalanceBanner = lowBanner
	lowBalanceLabel = lowLbl
	preserveBuffBanner = buffBanner
	preserveBuffStroke = buffStroke
	preserveBuffLabel = buffLbl

	autoRollBadge = arBadge
	autoRollStroke = arStroke
	autoRollDot = arDot
	autoRollLabel = arText

	autoSellBadge = asBadge
	autoSellStroke = asStroke
	autoSellDot = asDot
	autoSellLabel = asText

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
	if upgradeSubLabel then
		upgradeSubLabel.Text = model.multiRollLevelText
	end

	if lowBalanceBanner and lowBalanceLabel then
		lowBalanceBanner.Visible = model.lowBalanceVisible
		lowBalanceLabel.Text = model.lowBalanceText
	end

	if preserveBuffBanner and preserveBuffLabel then
		preserveBuffBanner.Visible = model.preserveBuffVisible
		preserveBuffLabel.Text = model.preserveBuffText
		local buffCol = model.preserveBuffColor or Theme.Colors.AccentAmber
		preserveBuffLabel.TextColor3 = buffCol
		if preserveBuffStroke then
			preserveBuffStroke.Color = buffCol
		end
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
