--!strict
--[[
	LaptopWindow: Neon Dark-Slate Garage Computer UI ("МЕНЮ НОМЕРОВ · ВЫБИВАНИЕ И УЛУЧШЕНИЕ РФ").
	Preserves MonitorScreen SurfaceGui (1120x630) camera-zoom rendering alongside scaled
	ScreenGui fallback, 3 top navigation tabs ("ВЫБИВАНИЕ", "УЛУЧШЕНИЕ", "МОИ НОМЕРА"),
	top header gradient ribbon, balance/LVL pills, and FarActionBar dock.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)

local UIFolder = script.Parent.Parent
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = UIFolder:WaitForChild("Components")
local AutoIcons = require(ComponentsFolder:WaitForChild("AutoIcons") :: ModuleScript)
local ConfirmModal = require(ComponentsFolder:WaitForChild("ConfirmModal") :: ModuleScript)
local FarActionBar = require(ComponentsFolder:WaitForChild("FarActionBar") :: ModuleScript)

export type ProfileSnapshot = GameTypes.ProfileSnapshot

export type PageId = "Roll" | "Upgrade" | "Inventory" | "Collection" | "Vault" | "Upgrades" | "Leaderboard" | "Stats"

export type CanonicalTabId = "Roll" | "Upgrade" | "Inventory"

export type PageEntry = {
	id: CanonicalTabId,
	frame: ScrollingFrame,
	render: (
		snapshot: ProfileSnapshot,
		autoRollActive: boolean,
		isBusy: boolean,
		isNearComputer: boolean?,
		garageNumber: string?
	) -> (),
}

type TabButtonHandle = {
	id: CanonicalTabId,
	button: TextButton,
	bgFrame: Frame,
	bgGrad: UIGradient,
	stroke: UIStroke,
	titleLabel: TextLabel,
	subLabel: TextLabel,
}

local CANVAS_WIDTH = 1120
local CANVAS_HEIGHT = 630
local HEADER_HEIGHT = 54
local TABS_BAND_HEIGHT = 58
local TOP_TOTAL_HEIGHT = HEADER_HEIGHT + TABS_BAND_HEIGHT

local NAV_TABS: { { id: CanonicalTabId, title: string, sub: string, iconKind: AutoIcons.IconKind, accent: Color3 } } = {
	{
		id = "Roll",
		title = "ВЫБИВАНИЕ",
		sub = "(ROLL)",
		iconKind = "Gauge",
		accent = Color3.fromRGB(251, 146, 60),
	},
	{
		id = "Upgrade",
		title = "УЛУЧШЕНИЕ",
		sub = "(UPGRADE)",
		iconKind = "Wrench",
		accent = Color3.fromRGB(148, 163, 184),
	},
	{
		id = "Inventory",
		title = "МОИ НОМЕРА",
		sub = "(INVENTORY)",
		iconKind = "Garage",
		accent = Color3.fromRGB(245, 158, 11),
	},
}

local OPEN_TWEEN = TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local LaptopWindow = {}

local screenGui: ScreenGui? = nil
local surfaceGui: SurfaceGui? = nil
local backdrop: TextButton? = nil
local windowGroup: CanvasGroup? = nil
local uiScale: UIScale? = nil
local contentHost: Frame? = nil
local farBarDock: Frame? = nil
local farActionBar: FarActionBar.FarActionBarHandle? = nil

local balanceValueLabel: TextLabel? = nil
local levelChipLabel: TextLabel? = nil
local statusBanner: Frame? = nil
local statusBannerLabel: TextLabel? = nil

local tabHandles: { [CanonicalTabId]: TabButtonHandle } = {}
local pages: { [CanonicalTabId]: PageEntry } = {}

local currentTab: CanonicalTabId = "Roll"
local isVisibleState = false
local onMonitorState = false
local activeMonitorPart: BasePart? = nil
local cachedNearComputer = true
local cachedGarageNumber: string? = nil
local lastViewport = Vector2.new(1280, 720)

local unbindViewport: (() -> ())? = nil
local onCloseRequested: (() -> ())? = nil
local onTeleportRequested: (() -> ())? = nil
local onMaximizeToggleRequested: (() -> ())? = nil
local onAutoToggleRequested: (() -> ())? = nil
local registeredModalOverlays: { GuiObject } = {}
local pageVisibilityListeners: { [string]: { (visible: boolean) -> () } } = {}

local function normalizePageId(pageId: PageId | string): CanonicalTabId
	if pageId == "Upgrade" or pageId == "Upgrades" then
		return "Upgrade"
	elseif pageId == "Inventory" or pageId == "Collection" or pageId == "Vault" then
		return "Inventory"
	end
	return "Roll"
end

local function setIdleMonitorGuiVisible(monitorPart: BasePart?, visible: boolean)
	if not monitorPart then
		return
	end
	local idle = monitorPart:FindFirstChild("IdleMonitorGui")
	if idle and idle:IsA("SurfaceGui") then
		idle.Enabled = visible
	else
		for _, ch in monitorPart:GetChildren() do
			if ch:IsA("SurfaceGui") and ch.Name ~= "MonitorOsGui" then
				ch.Enabled = visible
			end
		end
	end
end

local function updateContentHostGeometry()
	if not contentHost then
		return
	end
	local showFar = not cachedNearComputer
	if farBarDock then
		farBarDock.Visible = showFar
	end
	if farActionBar then
		farActionBar.setVisible(showFar)
	end

	local bottomReserve = if showFar then 66 else 8
	contentHost.Position = UDim2.fromOffset(0, TOP_TOTAL_HEIGHT)
	contentHost.Size = UDim2.new(1, 0, 1, -(TOP_TOTAL_HEIGHT + bottomReserve))
end

local function styleTabButton(handle: TabButtonHandle, selected: boolean)
	if selected then
		handle.bgGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(251, 191, 36)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(245, 130, 31)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(217, 78, 12)),
		})
		handle.stroke.Color = Color3.fromRGB(253, 224, 71)
		handle.stroke.Thickness = 2
		handle.stroke.Transparency = 0
		handle.titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
		handle.subLabel.TextColor3 = Color3.fromRGB(254, 243, 199)
	else
		handle.bgGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(43, 56, 78)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(26, 35, 51)),
		})
		handle.stroke.Color = Color3.fromRGB(76, 98, 132)
		handle.stroke.Thickness = 1.4
		handle.stroke.Transparency = 0.1
		handle.titleLabel.TextColor3 = Color3.fromRGB(232, 240, 252)
		handle.subLabel.TextColor3 = Color3.fromRGB(148, 166, 192)
	end
end

local function applyNavigationSelection()
	for _, tabSpec in NAV_TABS do
		local isSelected = (tabSpec.id == currentTab)
		local handle = tabHandles[tabSpec.id]
		if handle then
			styleTabButton(handle, isSelected)
		end

		local page = pages[tabSpec.id]
		if page then
			page.frame.Visible = isSelected
		end
		local listeners = pageVisibilityListeners[tabSpec.id]
		if listeners then
			local activeAndOpen = isSelected and isVisibleState
			for _, cb in listeners do
				cb(activeAndOpen)
			end
		end
	end

	updateContentHostGeometry()
end

local function applyTargetHostLayout()
	if not windowGroup or not backdrop or not screenGui or not surfaceGui or not uiScale then
		return
	end

	if onMonitorState and activeMonitorPart and activeMonitorPart.Parent then
		if windowGroup.Parent ~= surfaceGui then
			windowGroup.Parent = surfaceGui
		end
		windowGroup.AnchorPoint = Vector2.new(0, 0)
		windowGroup.Position = UDim2.fromScale(0, 0)
		windowGroup.Size = UDim2.fromOffset(CANVAS_WIDTH, CANVAS_HEIGHT)
		uiScale.Scale = 1
		surfaceGui.Adornee = activeMonitorPart
		surfaceGui.Enabled = isVisibleState
		screenGui.Enabled = false
		setIdleMonitorGuiVisible(activeMonitorPart, not isVisibleState)
	else
		if windowGroup.Parent ~= backdrop then
			windowGroup.Parent = backdrop
		end
		local vp = lastViewport
		local topLeftInset, bottomRightInset = GuiService:GetGuiInset()
		local safeTop = math.max(topLeftInset.Y, 36)
		local safeBottom = math.max(bottomRightInset.Y, 10)
		local availableW = math.max(300, vp.X - 24)
		local availableH = math.max(240, vp.Y - safeTop - safeBottom - 12)
		local scaleFactor = math.clamp(math.min(availableW / CANVAS_WIDTH, availableH / CANVAS_HEIGHT), 0.34, 1.0)

		windowGroup.AnchorPoint = Vector2.new(0.5, 0.5)
		windowGroup.Position = UDim2.new(0.5, 0, 0, math.floor(safeTop + availableH * 0.5))
		windowGroup.Size = UDim2.fromOffset(CANVAS_WIDTH, CANVAS_HEIGHT)
		uiScale.Scale = scaleFactor

		surfaceGui.Enabled = false
		if activeMonitorPart then
			setIdleMonitorGuiVisible(activeMonitorPart, true)
		end
		screenGui.Enabled = isVisibleState
	end

	updateContentHostGeometry()
end

local function updateResponsiveLayout(vp: Vector2)
	lastViewport = vp
	applyTargetHostLayout()
end

--- Switches the active program tab inside the Computer window.
function LaptopWindow.setActivePage(pageId: PageId)
	currentTab = normalizePageId(pageId)
	applyNavigationSelection()
end

--- Returns the currently selected CanonicalTabId.
function LaptopWindow.getActivePage(): CanonicalTabId
	return currentTab
end

function LaptopWindow.setOnCloseRequested(cb: () -> ())
	onCloseRequested = cb
end

function LaptopWindow.setOnTeleportRequested(cb: () -> ())
	onTeleportRequested = cb
end

function LaptopWindow.setOnMaximizeToggle(cb: () -> ())
	onMaximizeToggleRequested = cb
end

function LaptopWindow.setOnAutoToggleRequested(cb: () -> ())
	onAutoToggleRequested = cb
end

function LaptopWindow.registerModalOverlay(overlay: GuiObject)
	if not table.find(registeredModalOverlays, overlay) then
		table.insert(registeredModalOverlays, overlay)
	end
end

function LaptopWindow.onPageVisibilityChanged(pageId: PageId, cb: (visible: boolean) -> ())
	local norm = normalizePageId(pageId)
	if not pageVisibilityListeners[norm] then
		pageVisibilityListeners[norm] = {}
	end
	table.insert(pageVisibilityListeners[norm], cb)
end

--- Registers a page with its render callback and returns its container frame.
function LaptopWindow.registerPage(
	pageId: PageId,
	renderFn: (
		snapshot: ProfileSnapshot,
		autoRollActive: boolean,
		isBusy: boolean,
		isNearComputer: boolean?,
		garageNumber: string?
	) -> ()
): ScrollingFrame
	if not contentHost then
		LaptopWindow.mount()
	end
	local host = contentHost :: Frame
	local norm = normalizePageId(pageId)

	local existing = pages[norm]
	if existing then
		existing.render = renderFn
		return existing.frame
	end

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = `Page_{norm}`
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.ScrollingEnabled = false
	scroll.ScrollBarThickness = 0
	scroll.Visible = (norm == currentTab)
	scroll.ZIndex = 3
	scroll.Parent = host

	pages[norm] = {
		id = norm,
		frame = scroll,
		render = renderFn,
	}

	return scroll
end

local function createPlaceholderPage(tabId: CanonicalTabId, headingText: string, subtitleText: string)
	local frame = LaptopWindow.registerPage(tabId, function() end)

	local card = Instance.new("Frame")
	card.Name = `Placeholder_{tabId}`
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(580, 200)
	card.BackgroundColor3 = Color3.fromRGB(22, 32, 48)
	card.BorderSizePixel = 0
	card.ZIndex = 4
	Theme.addCorner(card, UDim.new(0, 14))
	Theme.addStroke(card, Color3.fromRGB(72, 98, 136), 1.6, 0.15)
	card.Parent = frame

	local titleLbl = Instance.new("TextLabel")
	titleLbl.BackgroundTransparency = 1
	titleLbl.Position = UDim2.fromOffset(24, 48)
	titleLbl.Size = UDim2.new(1, -48, 0, 32)
	titleLbl.Font = Theme.Fonts.Bold
	titleLbl.Text = headingText
	titleLbl.TextColor3 = Theme.Colors.TextPrimary
	titleLbl.TextSize = 22
	titleLbl.ZIndex = 5
	titleLbl.Parent = card

	local subLbl = Instance.new("TextLabel")
	subLbl.BackgroundTransparency = 1
	subLbl.Position = UDim2.fromOffset(24, 92)
	subLbl.Size = UDim2.new(1, -48, 0, 44)
	subLbl.Font = Theme.Fonts.SemiBold
	subLbl.Text = subtitleText
	subLbl.TextColor3 = Theme.Colors.TextSecondary
	subLbl.TextSize = 14
	subLbl.TextWrapped = true
	subLbl.ZIndex = 5
	subLbl.Parent = card
end

--- Mounts the Neon Garage Computer OS shell into PlayerGui (SurfaceGui + ScreenGui fallback).
function LaptopWindow.mount()
	if screenGui then
		return
	end

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "LaptopGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	gui.Enabled = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local bg = Instance.new("TextButton")
	bg.Name = "ModalBackdrop"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(8, 10, 16)
	bg.BackgroundTransparency = 0.28
	bg.BorderSizePixel = 0
	bg.Text = ""
	bg.AutoButtonColor = false
	bg.Modal = true
	bg.Parent = gui

	local sGui = Instance.new("SurfaceGui")
	sGui.Name = "MonitorOsGui"
	sGui.ResetOnSpawn = false
	sGui.Face = Enum.NormalId.Right
	sGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sGui.CanvasSize = Vector2.new(CANVAS_WIDTH, CANVAS_HEIGHT)
	sGui.LightInfluence = 0
	sGui.AlwaysOnTop = false
	sGui.Active = true
	sGui.Enabled = false
	sGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sGui.Parent = playerGui

	-- Keep CanvasGroup completely tint-free (BackgroundTransparency = 1, no UIGradient child!)
	local win = Instance.new("CanvasGroup")
	win.Name = "LaptopWindow"
	win.AnchorPoint = Vector2.new(0, 0)
	win.Position = UDim2.fromScale(0, 0)
	win.Size = UDim2.fromOffset(CANVAS_WIDTH, CANVAS_HEIGHT)
	win.BackgroundTransparency = 1
	win.BorderSizePixel = 0
	win.GroupTransparency = 0
	win.Parent = bg

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = win

	-- Dark Navy-Slate Outer Shell Backdrop
	local shellBack = Instance.new("Frame")
	shellBack.Name = "ShellBackdrop"
	shellBack.Size = UDim2.fromScale(1, 1)
	shellBack.BackgroundColor3 = Color3.new(1, 1, 1)
	shellBack.BorderSizePixel = 0
	shellBack.ZIndex = 1
	Theme.addCorner(shellBack, UDim.new(0, 14))
	Theme.addStroke(shellBack, Color3.fromRGB(98, 136, 184), 2, 0.12)
	shellBack.Parent = win

	local shellGrad = Instance.new("UIGradient")
	shellGrad.Rotation = 90
	shellGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(22, 32, 48)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(11, 17, 28)),
	})
	shellGrad.Parent = shellBack

	-- 1. Top Header Bar
	local header = Instance.new("Frame")
	header.Name = "TopHeader"
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, 0, 0, HEADER_HEIGHT)
	header.ZIndex = 5
	header.Parent = win

	-- Top-left Gradient Neon Title Banner
	local ribbon = Instance.new("Frame")
	ribbon.Name = "HeaderRibbon"
	ribbon.Position = UDim2.fromOffset(0, 0)
	ribbon.Size = UDim2.fromOffset(652, 44)
	ribbon.BackgroundColor3 = Color3.new(1, 1, 1)
	ribbon.BorderSizePixel = 0
	ribbon.ZIndex = 6
	Theme.addCorner(ribbon, UDim.new(0, 10))
	Theme.addStroke(ribbon, Color3.fromRGB(165, 243, 252), 1.5, 0.2)
	ribbon.Parent = header

	local ribbonGrad = Instance.new("UIGradient")
	ribbonGrad.Rotation = 0
	ribbonGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(124, 58, 237)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(56, 189, 248)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(94, 234, 212)),
	})
	ribbonGrad.Parent = ribbon

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Name = "HeaderTitle"
	titleLbl.BackgroundTransparency = 1
	titleLbl.Position = UDim2.fromOffset(18, 0)
	titleLbl.Size = UDim2.new(1, -28, 1, 0)
	titleLbl.Font = Enum.Font.GothamBlack
	titleLbl.Text = "МЕНЮ НОМЕРОВ · ВЫБИВАНИЕ И УЛУЧШЕНИЕ РФ"
	titleLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	titleLbl.TextSize = 20
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
	titleLbl.ZIndex = 7
	titleLbl.Parent = ribbon

	-- Top-right Status Chips (Balance, LVL, Close X)
	local rightCluster = Instance.new("Frame")
	rightCluster.Name = "RightStatusCluster"
	rightCluster.BackgroundTransparency = 1
	rightCluster.AnchorPoint = Vector2.new(1, 0.5)
	rightCluster.Position = UDim2.new(1, -12, 0.5, 0)
	rightCluster.Size = UDim2.fromOffset(390, 38)
	rightCluster.ZIndex = 6
	rightCluster.Parent = header

	local rightLayout = Instance.new("UIListLayout")
	rightLayout.FillDirection = Enum.FillDirection.Horizontal
	rightLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rightLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rightLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rightLayout.Padding = UDim.new(0, 8)
	rightLayout.Parent = rightCluster

	-- Balance Chip
	local balChip = Instance.new("Frame")
	balChip.Name = "BalanceChip"
	balChip.AutomaticSize = Enum.AutomaticSize.X
	balChip.Size = UDim2.fromOffset(120, 34)
	balChip.BackgroundColor3 = Color3.fromRGB(20, 30, 46)
	balChip.BorderSizePixel = 0
	balChip.LayoutOrder = 1
	balChip.ZIndex = 6
	Theme.addCorner(balChip, Theme.Radii.Medium)
	Theme.addStroke(balChip, Color3.fromRGB(64, 90, 126), 1.3, 0.15)
	Theme.addPadding(balChip, 4, 10)
	balChip.Parent = rightCluster

	local balInnerLayout = Instance.new("UIListLayout")
	balInnerLayout.FillDirection = Enum.FillDirection.Horizontal
	balInnerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	balInnerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	balInnerLayout.Padding = UDim.new(0, 6)
	balInnerLayout.Parent = balChip

	local coinIco = AutoIcons.create("Coin", 18, Color3.fromRGB(74, 222, 128))
	coinIco.LayoutOrder = 1
	coinIco.ZIndex = 7
	coinIco.Parent = balChip

	local balLbl = Instance.new("TextLabel")
	balLbl.Name = "BalanceText"
	balLbl.BackgroundTransparency = 1
	balLbl.AutomaticSize = Enum.AutomaticSize.X
	balLbl.Size = UDim2.fromScale(0, 1)
	balLbl.Font = Theme.Fonts.Bold
	balLbl.Text = "0 ₽"
	balLbl.TextColor3 = Color3.fromRGB(134, 239, 172)
	balLbl.TextSize = 15
	balLbl.LayoutOrder = 2
	balLbl.ZIndex = 7
	balLbl.Parent = balChip
	balanceValueLabel = balLbl

	-- Level Chip
	local lvlChip = Instance.new("Frame")
	lvlChip.Name = "LevelChip"
	lvlChip.AutomaticSize = Enum.AutomaticSize.X
	lvlChip.Size = UDim2.fromOffset(82, 34)
	lvlChip.BackgroundColor3 = Color3.fromRGB(20, 30, 46)
	lvlChip.BorderSizePixel = 0
	lvlChip.LayoutOrder = 2
	lvlChip.ZIndex = 6
	Theme.addCorner(lvlChip, Theme.Radii.Medium)
	Theme.addStroke(lvlChip, Color3.fromRGB(64, 90, 126), 1.3, 0.15)
	Theme.addPadding(lvlChip, 4, 12)
	lvlChip.Parent = rightCluster

	local lvlLbl = Instance.new("TextLabel")
	lvlLbl.Name = "LevelText"
	lvlLbl.BackgroundTransparency = 1
	lvlLbl.AutomaticSize = Enum.AutomaticSize.X
	lvlLbl.Size = UDim2.fromScale(0, 1)
	lvlLbl.Font = Theme.Fonts.Bold
	lvlLbl.Text = "LVL 1"
	lvlLbl.TextColor3 = Color3.fromRGB(248, 250, 252)
	lvlLbl.TextSize = 14
	lvlLbl.ZIndex = 7
	lvlLbl.Parent = lvlChip
	levelChipLabel = lvlLbl

	-- Close "X" Red Bevel Button (use inner TextLabel so UIGradient only tints background)
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.Size = UDim2.fromOffset(36, 36)
	closeBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = ""
	closeBtn.AutoButtonColor = false
	closeBtn.LayoutOrder = 3
	closeBtn.ZIndex = 7
	Theme.addCorner(closeBtn, Theme.Radii.Medium)
	Theme.addStroke(closeBtn, Color3.fromRGB(252, 165, 165), 1.5, 0.1)
	closeBtn.Parent = rightCluster

	local closeGrad = Instance.new("UIGradient")
	closeGrad.Rotation = 90
	closeGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(248, 113, 113)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(220, 38, 38)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(153, 27, 27)),
	})
	closeGrad.Parent = closeBtn

	local closeLabel = Instance.new("TextLabel")
	closeLabel.Name = "CloseLabel"
	closeLabel.BackgroundTransparency = 1
	closeLabel.Size = UDim2.fromScale(1, 1)
	closeLabel.Font = Enum.Font.GothamBlack
	closeLabel.Text = "X"
	closeLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeLabel.TextSize = 18
	closeLabel.ZIndex = 8
	closeLabel.Parent = closeBtn

	closeBtn.Activated:Connect(function()
		if onCloseRequested then
			onCloseRequested()
		else
			LaptopWindow.close()
		end
	end)

	-- 2. Top Centered 3-Tab Navigation Strip
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TopNavTabs"
	tabBar.BackgroundTransparency = 1
	tabBar.Position = UDim2.fromOffset(0, HEADER_HEIGHT)
	tabBar.Size = UDim2.new(1, 0, 0, TABS_BAND_HEIGHT)
	tabBar.ZIndex = 5
	tabBar.Parent = win

	local tabRow = Instance.new("Frame")
	tabRow.Name = "TabButtonsRow"
	tabRow.BackgroundTransparency = 1
	tabRow.AnchorPoint = Vector2.new(0.5, 0.5)
	tabRow.Position = UDim2.fromScale(0.5, 0.5)
	tabRow.Size = UDim2.fromOffset(720, 48)
	tabRow.ZIndex = 5
	tabRow.Parent = tabBar

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Padding = UDim.new(0, 14)
	tabLayout.Parent = tabRow

	table.clear(tabHandles)
	for idx, tabSpec in NAV_TABS do
		local btn = Instance.new("TextButton")
		btn.Name = `Tab_{tabSpec.id}`
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.BackgroundTransparency = 1
		btn.Size = UDim2.fromOffset(226, 48)
		btn.LayoutOrder = idx
		btn.ZIndex = 5
		btn.Parent = tabRow

		local bgFrame = Instance.new("Frame")
		bgFrame.Name = "Bg"
		bgFrame.Size = UDim2.fromScale(1, 1)
		bgFrame.BackgroundColor3 = Color3.new(1, 1, 1)
		bgFrame.BorderSizePixel = 0
		bgFrame.ZIndex = 5
		Theme.addCorner(bgFrame, UDim.new(0, 10))
		local tabStroke = Theme.addStroke(bgFrame, Color3.fromRGB(76, 98, 132), 1.4, 0.1)
		bgFrame.Parent = btn

		local bgGrad = Instance.new("UIGradient")
		bgGrad.Rotation = 90
		bgGrad.Parent = bgFrame

		local ico = AutoIcons.create(tabSpec.iconKind, 28, tabSpec.accent)
		ico.AnchorPoint = Vector2.new(0, 0.5)
		ico.Position = UDim2.new(0, 14, 0.5, 0)
		ico.ZIndex = 6
		ico.Parent = bgFrame

		local tLbl = Instance.new("TextLabel")
		tLbl.Name = "Title"
		tLbl.BackgroundTransparency = 1
		tLbl.Position = UDim2.fromOffset(50, 6)
		tLbl.Size = UDim2.new(1, -58, 0, 20)
		tLbl.Font = Enum.Font.GothamBlack
		tLbl.Text = tabSpec.title
		tLbl.TextSize = 14
		tLbl.TextXAlignment = Enum.TextXAlignment.Left
		tLbl.ZIndex = 6
		tLbl.Parent = bgFrame

		local sLbl = Instance.new("TextLabel")
		sLbl.Name = "SubTitle"
		sLbl.BackgroundTransparency = 1
		sLbl.Position = UDim2.fromOffset(50, 26)
		sLbl.Size = UDim2.new(1, -58, 0, 15)
		sLbl.Font = Theme.Fonts.SemiBold
		sLbl.Text = tabSpec.sub
		sLbl.TextSize = 11
		sLbl.TextXAlignment = Enum.TextXAlignment.Left
		sLbl.ZIndex = 6
		sLbl.Parent = bgFrame

		local handle: TabButtonHandle = {
			id = tabSpec.id,
			button = btn,
			bgFrame = bgFrame,
			bgGrad = bgGrad,
			stroke = tabStroke,
			titleLabel = tLbl,
			subLabel = sLbl,
		}
		styleTabButton(handle, tabSpec.id == currentTab)
		tabHandles[tabSpec.id] = handle

		btn.Activated:Connect(function()
			LaptopWindow.setActivePage(tabSpec.id)
		end)
	end

	-- 3. Content Host
	local host = Instance.new("Frame")
	host.Name = "ContentHost"
	host.BackgroundTransparency = 1
	host.Position = UDim2.fromOffset(0, TOP_TOTAL_HEIGHT)
	host.Size = UDim2.new(1, 0, 1, -(TOP_TOTAL_HEIGHT + 8))
	host.ClipsDescendants = true
	host.ZIndex = 3
	host.Parent = win

	-- Inline Status / Error Banner
	local banner = Instance.new("Frame")
	banner.Name = "InlineErrorBanner"
	banner.AnchorPoint = Vector2.new(0.5, 1)
	banner.Position = UDim2.new(0.5, 0, 1, -8)
	banner.Size = UDim2.new(1, -36, 0, 36)
	banner.BackgroundColor3 = Theme.Colors.DangerBg
	banner.BorderSizePixel = 0
	banner.Visible = false
	banner.ZIndex = 30
	Theme.addCorner(banner, Theme.Radii.Small)
	Theme.addStroke(banner, Theme.Colors.Danger, 1.5, 0.1)
	Theme.addPadding(banner, 4, 12)
	banner.Parent = host

	local bannerLbl = Instance.new("TextLabel")
	bannerLbl.BackgroundTransparency = 1
	bannerLbl.Size = UDim2.fromScale(1, 1)
	bannerLbl.Text = ""
	bannerLbl.TextColor3 = Theme.Colors.TextPrimary
	bannerLbl.Font = Theme.Fonts.Bold
	bannerLbl.TextSize = 14
	bannerLbl.TextTruncate = Enum.TextTruncate.AtEnd
	bannerLbl.ZIndex = 31
	bannerLbl.Parent = banner

	local farDock = Instance.new("Frame")
	farDock.Name = "FarActionBarDock"
	farDock.AnchorPoint = Vector2.new(0.5, 1)
	farDock.Position = UDim2.new(0.5, 0, 1, -8)
	farDock.Size = UDim2.new(1, -32, 0, 54)
	farDock.BackgroundTransparency = 1
	farDock.ZIndex = 24
	farDock.Visible = false
	farDock.Parent = win

	local sharedFarBar = FarActionBar.create({
		parent = farDock,
		layoutOrder = 1,
		onTeleport = function()
			if onTeleportRequested then
				onTeleportRequested()
			end
		end,
	})

	ConfirmModal.mount(win)

	gui.Parent = playerGui

	screenGui = gui
	surfaceGui = sGui
	backdrop = bg
	windowGroup = win
	uiScale = scale
	contentHost = host
	farBarDock = farDock
	farActionBar = sharedFarBar
	statusBanner = banner
	statusBannerLabel = bannerLbl

	-- Register staged placeholders for the 2 upcoming tabs (to be built in subsequent steps)
	createPlaceholderPage(
		"Upgrade",
		"РАЗДЕЛ «УЛУЧШЕНИЕ»",
		"Эта страница находится в поэтапной переработке и будет добавлена на следующем этапе."
	)
	createPlaceholderPage(
		"Inventory",
		"РАЗДЕЛ «МОИ НОМЕРА»",
		"Эта страница находится в поэтапной переработке и будет добавлена на следующем этапе."
	)

	if unbindViewport then
		unbindViewport()
	end
	unbindViewport = Theme.bindViewportChanged(updateResponsiveLayout)
end

--- Displays an inline error or status message at the bottom of the active window.
function LaptopWindow.showStatusMessage(message: string, isError: boolean?)
	if not statusBanner or not statusBannerLabel then
		return
	end
	statusBanner.BackgroundColor3 = if isError == false then Theme.Colors.SuccessBg else Theme.Colors.DangerBg
	local stroke = statusBanner:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = if isError == false then Theme.Colors.Success else Theme.Colors.Danger
	end
	statusBannerLabel.Text = message
	statusBanner.Visible = true

	local capturedText = message
	task.delay(3.5, function()
		if statusBanner and statusBannerLabel and statusBannerLabel.Text == capturedText then
			statusBanner.Visible = false
		end
	end)
end

--- Switches between 3D Monitor SurfaceGui (when `monitorScreen` is provided) and ScreenGui fallback.
function LaptopWindow.setDisplayMode(monitorScreen: BasePart?)
	if monitorScreen and monitorScreen.Parent then
		activeMonitorPart = monitorScreen
		onMonitorState = true
	else
		onMonitorState = false
	end
	applyTargetHostLayout()
end

function LaptopWindow.isOnMonitor(): boolean
	return onMonitorState
end

--- Updates window balance/level header chips, FarActionBar, and registered pages.
function LaptopWindow.render(
	snapshot: ProfileSnapshot,
	autoRollActive: boolean,
	isBusy: boolean,
	garageNumberText: string?,
	isNearComputer: boolean?
)
	if garageNumberText ~= nil then
		cachedGarageNumber = garageNumberText
	end
	if isNearComputer ~= nil then
		cachedNearComputer = isNearComputer
	end

	if balanceValueLabel then
		balanceValueLabel.Text = Theme.formatCurrency(snapshot.balance)
	end
	if levelChipLabel then
		levelChipLabel.Text = `LVL {math.max(1, math.floor(snapshot.level or 1))}`
	end

	if farActionBar then
		farActionBar.setGarageNumber(cachedGarageNumber)
		farActionBar.setBusy(isBusy)
	end
	updateContentHostGeometry()

	for _, entry in pages do
		entry.render(snapshot, autoRollActive, isBusy, cachedNearComputer, cachedGarageNumber)
	end
end

--- Opens the Computer UI either directly on the 3D `monitorScreen` or in ScreenGui fallback.
function LaptopWindow.open(garageNumberText: string?, monitorScreen: BasePart?)
	if not screenGui then
		LaptopWindow.mount()
	end
	if garageNumberText then
		cachedGarageNumber = garageNumberText
	end
	if monitorScreen ~= nil then
		activeMonitorPart = monitorScreen
		onMonitorState = true
	elseif monitorScreen == nil and not activeMonitorPart then
		onMonitorState = false
	end
	if not screenGui or not windowGroup then
		return
	end
	isVisibleState = true
	applyTargetHostLayout()
	applyNavigationSelection()

	windowGroup.GroupTransparency = 0.15
	TweenService:Create(windowGroup, OPEN_TWEEN, {
		GroupTransparency = 0,
	}):Play()
end

--- Closes the Computer UI and restores IdleMonitorGui if attached to a monitor.
function LaptopWindow.close()
	if not isVisibleState or not screenGui or not surfaceGui or not windowGroup then
		return
	end
	isVisibleState = false
	ConfirmModal.hide()
	for _, overlay in registeredModalOverlays do
		overlay.Visible = false
	end
	applyNavigationSelection()

	screenGui.Enabled = false
	surfaceGui.Enabled = false
	if activeMonitorPart then
		setIdleMonitorGuiVisible(activeMonitorPart, true)
	end
end

function LaptopWindow.isOpen(): boolean
	return isVisibleState
end

return LaptopWindow
