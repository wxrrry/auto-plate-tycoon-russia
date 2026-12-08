--!strict
--[[
	LaptopWindow: Strict 1:1 Stage 1 Computer Shell & Header ("МЕНЮ НОМЕРОВ • ВЫБИВАНИЕ И УЛУЧШЕНИЕ РФ").
	Preserves MonitorScreen SurfaceGui (1120x630, LightInfluence = 0, Brightness = 1) and scaled
	ScreenGui fallback, flush top-left gradient ribbon (bottom-right rounded, no stroke),
	yellow ₽ coin + white balance chip, LVL chip, red "X" close button, and 3 left-aligned icon tabs.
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

local COLOR_WINDOW_BG = Color3.fromRGB(13, 19, 33) -- #0D1321
local COLOR_PANEL_BG = Color3.fromRGB(19, 27, 46) -- #131B2E
local COLOR_BORDER = Color3.fromRGB(45, 59, 85) -- #2D3B55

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

local balanceValueLabel: TextLabel? = nil
local levelChipLabel: TextLabel? = nil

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

local function styleTabButton(handle: TabButtonHandle, selected: boolean)
	if selected then
		handle.bgFrame.BackgroundColor3 = Color3.new(1, 1, 1)
		handle.bgGrad.Enabled = true
		handle.bgGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(251, 191, 36)), -- #FBBF24
			ColorSequenceKeypoint.new(0.48, Color3.fromRGB(245, 130, 31)), -- #F5821F
			ColorSequenceKeypoint.new(1, Color3.fromRGB(234, 88, 12)), -- #EA580C
		})
		handle.stroke.Color = Color3.fromRGB(253, 224, 71) -- #FDE047
		handle.stroke.Thickness = 1.5
		handle.stroke.Transparency = 0
		handle.titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
		handle.subLabel.TextColor3 = Color3.fromRGB(254, 243, 199) -- #FEF3C7
	else
		handle.bgGrad.Enabled = false
		handle.bgFrame.BackgroundColor3 = COLOR_PANEL_BG
		handle.stroke.Color = COLOR_BORDER
		handle.stroke.Thickness = 1
		handle.stroke.Transparency = 0
		handle.titleLabel.TextColor3 = Color3.fromRGB(226, 232, 240) -- #E2E8F0
		handle.subLabel.TextColor3 = Color3.fromRGB(148, 163, 184) -- #94A3B8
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

function LaptopWindow.setOnTeleportRequested(_cb: () -> ())
end

function LaptopWindow.setOnMaximizeToggle(_cb: () -> ())
end

function LaptopWindow.setOnAutoToggleRequested(_cb: () -> ())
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

--- Mounts the strict 1:1 Stage 1 Computer Window shell into PlayerGui (SurfaceGui + ScreenGui fallback).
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
	bg.BackgroundColor3 = Color3.fromRGB(6, 9, 18)
	bg.BackgroundTransparency = 0.25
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
	sGui.Brightness = 1
	sGui.AlwaysOnTop = false
	sGui.Active = true
	sGui.Enabled = false
	sGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sGui.Parent = playerGui

	-- Tint-free CanvasGroup (no UIGradient directly on CanvasGroup)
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

	-- Flat Dark-Navy Shell Backdrop (#0D1321, muted 1.2px #2D3B55 border, 12px corner, ClipsDescendants for flush ribbon)
	local shellBack = Instance.new("Frame")
	shellBack.Name = "ShellBackdrop"
	shellBack.Size = UDim2.fromScale(1, 1)
	shellBack.BackgroundColor3 = COLOR_WINDOW_BG
	shellBack.BorderSizePixel = 0
	shellBack.ClipsDescendants = true
	shellBack.ZIndex = 1
	Theme.addCorner(shellBack, UDim.new(0, 12))
	Theme.addStroke(shellBack, COLOR_BORDER, 1.2, 0)
	shellBack.Parent = win

	-- Flush Top-Left Gradient Title Bar inside ShellBackdrop (top-left + bottom-right rounded 12px, NO UIStroke)
	local ribbon = Instance.new("Frame")
	ribbon.Name = "HeaderRibbon"
	ribbon.Position = UDim2.fromOffset(0, 0)
	ribbon.Size = UDim2.new(0.60, 0, 0, 46)
	ribbon.BackgroundColor3 = Color3.new(1, 1, 1)
	ribbon.BorderSizePixel = 0
	ribbon.ZIndex = 3
	Theme.addCorner(ribbon, UDim.new(0, 12))
	ribbon.Parent = shellBack

	local ribbonGrad = Instance.new("UIGradient")
	ribbonGrad.Rotation = 0
	ribbonGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(139, 66, 245)), -- #8B42F5
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(71, 181, 248)), -- #47B5F8
		ColorSequenceKeypoint.new(1, Color3.fromRGB(91, 234, 214)), -- #5BEAD6
	})
	ribbonGrad.Parent = ribbon

	-- Fill top-right & bottom-left inner corners so ONLY top-left (matching window) & bottom-right stay rounded
	local topRightPatch = Instance.new("Frame")
	topRightPatch.Name = "TopRightCornerPatch"
	topRightPatch.AnchorPoint = Vector2.new(1, 0)
	topRightPatch.Position = UDim2.fromScale(1, 0)
	topRightPatch.Size = UDim2.fromOffset(12, 12)
	topRightPatch.BackgroundColor3 = Color3.fromRGB(91, 234, 214)
	topRightPatch.BorderSizePixel = 0
	topRightPatch.ZIndex = 3
	topRightPatch.Parent = ribbon

	local bottomLeftPatch = Instance.new("Frame")
	bottomLeftPatch.Name = "BottomLeftCornerPatch"
	bottomLeftPatch.AnchorPoint = Vector2.new(0, 1)
	bottomLeftPatch.Position = UDim2.fromScale(0, 1)
	bottomLeftPatch.Size = UDim2.fromOffset(12, 12)
	bottomLeftPatch.BackgroundColor3 = Color3.fromRGB(139, 66, 245)
	bottomLeftPatch.BorderSizePixel = 0
	bottomLeftPatch.ZIndex = 3
	bottomLeftPatch.Parent = ribbon

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Name = "HeaderTitle"
	titleLbl.BackgroundTransparency = 1
	titleLbl.Position = UDim2.fromOffset(18, 0)
	titleLbl.Size = UDim2.new(1, -28, 1, 0)
	titleLbl.Font = Enum.Font.GothamBlack
	titleLbl.Text = "МЕНЮ НОМЕРОВ • ВЫБИВАНИЕ И УЛУЧШЕНИЕ РФ"
	titleLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	titleLbl.TextSize = 20
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
	titleLbl.ZIndex = 4
	titleLbl.Parent = ribbon

	-- 1. Top Header Bar (Y: 0..0.095)
	local header = Instance.new("Frame")
	header.Name = "TopHeader"
	header.BackgroundTransparency = 1
	header.Position = UDim2.fromScale(0, 0)
	header.Size = UDim2.fromScale(1, 0.095)
	header.ZIndex = 5
	header.Parent = win

	-- Top-right Status Chips: Yellow "₽" coin + light Balance, "LVL 1", and Red Close "X"
	local rightCluster = Instance.new("Frame")
	rightCluster.Name = "RightStatusCluster"
	rightCluster.BackgroundTransparency = 1
	rightCluster.AnchorPoint = Vector2.new(1, 0.5)
	rightCluster.Position = UDim2.new(1, -14, 0.5, 0)
	rightCluster.Size = UDim2.fromOffset(410, 38)
	rightCluster.ZIndex = 6
	rightCluster.Parent = header

	local rightLayout = Instance.new("UIListLayout")
	rightLayout.FillDirection = Enum.FillDirection.Horizontal
	rightLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rightLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rightLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rightLayout.Padding = UDim.new(0, 8)
	rightLayout.Parent = rightCluster

	-- Balance Chip (Circular yellow ₽ coin on left + white/light amount text)
	local balChip = Instance.new("Frame")
	balChip.Name = "BalanceChip"
	balChip.AutomaticSize = Enum.AutomaticSize.X
	balChip.Size = UDim2.fromOffset(104, 34)
	balChip.BackgroundColor3 = COLOR_PANEL_BG
	balChip.BorderSizePixel = 0
	balChip.LayoutOrder = 1
	balChip.ZIndex = 6
	Theme.addCorner(balChip, UDim.new(0, 6))
	Theme.addStroke(balChip, COLOR_BORDER, 1, 0)
	Theme.addPadding(balChip, 4, 10)
	balChip.Parent = rightCluster

	local balLayout = Instance.new("UIListLayout")
	balLayout.FillDirection = Enum.FillDirection.Horizontal
	balLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	balLayout.SortOrder = Enum.SortOrder.LayoutOrder
	balLayout.Padding = UDim.new(0, 7)
	balLayout.Parent = balChip

	local coinIcon = Instance.new("Frame")
	coinIcon.Name = "CoinIcon"
	coinIcon.Size = UDim2.fromOffset(20, 20)
	coinIcon.BackgroundColor3 = Color3.fromRGB(250, 204, 21) -- #FACC15
	coinIcon.BorderSizePixel = 0
	coinIcon.LayoutOrder = 1
	coinIcon.ZIndex = 7
	Theme.addCorner(coinIcon, Theme.Radii.Pill)
	Theme.addStroke(coinIcon, Color3.fromRGB(202, 138, 4), 1, 0) -- #CA8A04
	coinIcon.Parent = balChip

	local coinGlyph = Instance.new("TextLabel")
	coinGlyph.Name = "RubleSymbol"
	coinGlyph.BackgroundTransparency = 1
	coinGlyph.Size = UDim2.fromScale(1, 1)
	coinGlyph.Font = Enum.Font.GothamBlack
	coinGlyph.Text = "₽"
	coinGlyph.TextColor3 = Color3.fromRGB(38, 24, 4)
	coinGlyph.TextSize = 12
	coinGlyph.ZIndex = 8
	coinGlyph.Parent = coinIcon

	local balLbl = Instance.new("TextLabel")
	balLbl.Name = "BalanceText"
	balLbl.BackgroundTransparency = 1
	balLbl.AutomaticSize = Enum.AutomaticSize.X
	balLbl.Size = UDim2.fromScale(0, 1)
	balLbl.Font = Theme.Fonts.Bold
	balLbl.Text = "0 ₽"
	balLbl.TextColor3 = Color3.fromRGB(241, 245, 249) -- #F1F5F9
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
	lvlChip.BackgroundColor3 = COLOR_PANEL_BG
	lvlChip.BorderSizePixel = 0
	lvlChip.LayoutOrder = 2
	lvlChip.ZIndex = 6
	Theme.addCorner(lvlChip, UDim.new(0, 6))
	Theme.addStroke(lvlChip, COLOR_BORDER, 1, 0)
	Theme.addPadding(lvlChip, 4, 14)
	lvlChip.Parent = rightCluster

	local lvlLbl = Instance.new("TextLabel")
	lvlLbl.Name = "LevelText"
	lvlLbl.BackgroundTransparency = 1
	lvlLbl.AutomaticSize = Enum.AutomaticSize.X
	lvlLbl.Size = UDim2.fromScale(0, 1)
	lvlLbl.Font = Theme.Fonts.Bold
	lvlLbl.Text = "LVL 1"
	lvlLbl.TextColor3 = Color3.fromRGB(241, 245, 249) -- #F1F5F9
	lvlLbl.TextSize = 14
	lvlLbl.ZIndex = 7
	lvlLbl.Parent = lvlChip
	levelChipLabel = lvlLbl

	-- Close "X" Red Gradient Button (child TextLabel prevents UIGradient tinting letter)
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.Size = UDim2.fromOffset(36, 36)
	closeBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = ""
	closeBtn.AutoButtonColor = false
	closeBtn.LayoutOrder = 3
	closeBtn.ZIndex = 7
	Theme.addCorner(closeBtn, UDim.new(0, 8))
	Theme.addStroke(closeBtn, Color3.fromRGB(252, 165, 165), 1, 0)
	closeBtn.Parent = rightCluster

	local closeGrad = Instance.new("UIGradient")
	closeGrad.Rotation = 90
	closeGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(239, 68, 68)), -- #EF4444
		ColorSequenceKeypoint.new(1, Color3.fromRGB(185, 28, 28)), -- #B91C1C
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

	-- 2. Top Centered 3-Tab Navigation Strip (Y: 0.098..0.195), Left-Aligned Icon + Left-Aligned Text
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TopNavTabs"
	tabBar.BackgroundTransparency = 1
	tabBar.Position = UDim2.fromScale(0, 0.098)
	tabBar.Size = UDim2.fromScale(1, 0.097)
	tabBar.ZIndex = 5
	tabBar.Parent = win

	local tabRow = Instance.new("Frame")
	tabRow.Name = "TabButtonsRow"
	tabRow.BackgroundTransparency = 1
	tabRow.AnchorPoint = Vector2.new(0.5, 0.5)
	tabRow.Position = UDim2.fromScale(0.5, 0.5)
	tabRow.Size = UDim2.fromOffset(752, 48)
	tabRow.ZIndex = 5
	tabRow.Parent = tabBar

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Padding = UDim.new(0, 16)
	tabLayout.Parent = tabRow

	table.clear(tabHandles)
	for idx, tabSpec in NAV_TABS do
		local btn = Instance.new("TextButton")
		btn.Name = `Tab_{tabSpec.id}`
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.BackgroundTransparency = 1
		btn.Size = UDim2.fromOffset(240, 48)
		btn.LayoutOrder = idx
		btn.ZIndex = 5
		btn.Parent = tabRow

		local bgFrame = Instance.new("Frame")
		bgFrame.Name = "Bg"
		bgFrame.Size = UDim2.fromScale(1, 1)
		bgFrame.BackgroundColor3 = COLOR_PANEL_BG
		bgFrame.BorderSizePixel = 0
		bgFrame.ZIndex = 5
		Theme.addCorner(bgFrame, UDim.new(0, 8))
		local tabStroke = Theme.addStroke(bgFrame, COLOR_BORDER, 1, 0)
		bgFrame.Parent = btn

		local bgGrad = Instance.new("UIGradient")
		bgGrad.Rotation = 90
		bgGrad.Enabled = false
		bgGrad.Parent = bgFrame

		local iconSlot = AutoIcons.create(tabSpec.iconKind, 28, tabSpec.accent)
		iconSlot.Name = "TabIcon"
		iconSlot.AnchorPoint = Vector2.new(0, 0.5)
		iconSlot.Position = UDim2.new(0, 12, 0.5, 0)
		iconSlot.ZIndex = 6
		iconSlot.Parent = bgFrame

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

	-- 3. Content Host (Y: 0.206..0.984)
	local host = Instance.new("Frame")
	host.Name = "ContentHost"
	host.BackgroundTransparency = 1
	host.Position = UDim2.fromScale(0, 0.206)
	host.Size = UDim2.fromScale(1, 0.778)
	host.ClipsDescendants = true
	host.ZIndex = 3
	host.Parent = win

	gui.Parent = playerGui

	screenGui = gui
	surfaceGui = sGui
	backdrop = bg
	windowGroup = win
	uiScale = scale
	contentHost = host

	-- Register clean empty frames for Upcoming Tabs
	LaptopWindow.registerPage("Upgrade", function() end)
	LaptopWindow.registerPage("Inventory", function() end)

	if unbindViewport then
		unbindViewport()
	end
	unbindViewport = Theme.bindViewportChanged(updateResponsiveLayout)
end

--- Status helper kept for controller compatibility.
function LaptopWindow.showStatusMessage(_message: string, _isError: boolean?)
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

--- Updates header balance/level chips and renders registered pages.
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
