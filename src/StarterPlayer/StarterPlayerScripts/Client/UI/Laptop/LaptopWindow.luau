--!strict
--[[
	LaptopWindow: Dark Slate & Metallic Garage Computer Window UI
	("ВЫБИВАНИЕ НОМЕРОВ РФ • SPIN & ROLL PLATES").
	Preserves MonitorScreen SurfaceGui (1120x630, LightInfluence = 0, Brightness = 1)
	and centered 85% ScreenGui fallback, plus bottom live drop ticker bar.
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

export type PageId =
	"Roll"
	| "Perks"
	| "Upgrade"
	| "Inventory"
	| "Collection"
	| "Vault"
	| "Upgrades"
	| "Leaderboard"
	| "Stats"

export type CanonicalTabId = "Perks" | "Roll" | "Upgrade"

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

local COLOR_SHELL_BG = Color3.fromRGB(30, 36, 43) -- #1E242B
local COLOR_CARD_BG = Color3.fromRGB(40, 48, 58) -- #28303A
local COLOR_DEEP_BG = Color3.fromRGB(20, 24, 29) -- #14181D
local COLOR_STROKE = Color3.fromRGB(60, 71, 86) -- #3C4756
local COLOR_GOLD = Color3.fromRGB(255, 184, 0) -- #FFB800
local COLOR_EMERALD = Color3.fromRGB(46, 204, 113) -- #2ECC71
local COLOR_PURPLE = Color3.fromRGB(155, 89, 182) -- #9B59B6
local COLOR_BLUE = Color3.fromRGB(52, 152, 219) -- #3498DB
local COLOR_CRIMSON = Color3.fromRGB(231, 76, 60) -- #E74C3C

local NAV_TABS: { { id: CanonicalTabId, title: string, sub: string, iconKind: string } } = {
	{
		id = "Perks",
		title = "БОНУСЫ И ШАНСЫ",
		sub = "(PERKS)",
		iconKind = "Dice",
	},
	{
		id = "Roll",
		title = "КРУТИТЬ НОМЕР",
		sub = "(ROLL PLATE)",
		iconKind = "Slot777",
	},
	{
		id = "Upgrade",
		title = "УЛУЧШЕНИЕ",
		sub = "(UPGRADE)",
		iconKind = "Wrench",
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
local robuxValueLabel: TextLabel? = nil
local levelChipLabel: TextLabel? = nil
local tickerLabel: TextLabel? = nil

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
	elseif pageId == "Perks" or pageId == "Inventory" or pageId == "Collection" or pageId == "Vault" then
		return "Perks"
	end
	return "Roll"
end

local function createDiceIcon(size: number): Frame
	local root = Instance.new("Frame")
	root.Name = "DiceIcon"
	root.Size = UDim2.fromOffset(size, size)
	root.BackgroundColor3 = Color3.fromRGB(236, 240, 245)
	root.BorderSizePixel = 0
	Theme.addCorner(root, UDim.new(0, 5))
	Theme.addStroke(root, COLOR_DEEP_BG, 1.4, 0)

	local pipCoords = {
		{ 0.28, 0.28 },
		{ 0.72, 0.28 },
		{ 0.50, 0.50 },
		{ 0.28, 0.72 },
		{ 0.72, 0.72 },
	}
	for idx, coords in pipCoords do
		local pip = Instance.new("Frame")
		pip.Name = `Pip_{idx}`
		pip.AnchorPoint = Vector2.new(0.5, 0.5)
		pip.Position = UDim2.fromScale(coords[1], coords[2])
		pip.Size = UDim2.fromOffset(4, 4)
		pip.BackgroundColor3 = COLOR_DEEP_BG
		pip.BorderSizePixel = 0
		pip.ZIndex = 2
		Theme.addCorner(pip, Theme.Radii.Pill)
		pip.Parent = root
	end
	return root
end

local function createSlot777Icon(width: number, height: number): Frame
	local badge = Instance.new("Frame")
	badge.Name = "Slot777Icon"
	badge.Size = UDim2.fromOffset(width, height)
	badge.BackgroundColor3 = COLOR_DEEP_BG
	badge.BorderSizePixel = 0
	Theme.addCorner(badge, UDim.new(0, 5))
	Theme.addStroke(badge, Color3.fromRGB(255, 224, 102), 1.3, 0)

	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = "777"
	lbl.TextColor3 = COLOR_GOLD
	lbl.TextSize = math.max(10, math.floor(height * 0.58))
	lbl.ZIndex = 2
	lbl.Parent = badge
	return badge
end

local function createHeaderPill(parent: Instance, name: string, layoutOrder: number, width: number): Frame
	local pill = Instance.new("Frame")
	pill.Name = name
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.Size = UDim2.fromOffset(width, 34)
	pill.BackgroundColor3 = COLOR_DEEP_BG
	pill.BorderSizePixel = 0
	pill.LayoutOrder = layoutOrder
	pill.ZIndex = 6
	Theme.addCorner(pill, UDim.new(0, 8))
	Theme.addStroke(pill, COLOR_STROKE, 1.5, 0)
	Theme.addPadding(pill, 4, 11)
	pill.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = pill

	return pill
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
			ColorSequenceKeypoint.new(0, COLOR_GOLD), -- #FFB800
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(245, 140, 15)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(214, 96, 12)),
		})
		handle.stroke.Color = Color3.fromRGB(255, 224, 102)
		handle.stroke.Thickness = 1.6
		handle.titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
		handle.subLabel.TextColor3 = Color3.fromRGB(255, 243, 196)
	else
		handle.bgGrad.Enabled = false
		handle.bgFrame.BackgroundColor3 = COLOR_CARD_BG
		handle.stroke.Color = COLOR_STROKE
		handle.stroke.Thickness = 1.5
		handle.titleLabel.TextColor3 = Color3.fromRGB(232, 238, 245)
		handle.subLabel.TextColor3 = Color3.fromRGB(154, 166, 182)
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
		local availableW = math.max(300, vp.X * 0.85)
		local availableH = math.max(240, (vp.Y - safeTop - safeBottom) * 0.88)
		local scaleFactor = math.clamp(math.min(availableW / CANVAS_WIDTH, availableH / CANVAS_HEIGHT), 0.34, 1.0)

		windowGroup.AnchorPoint = Vector2.new(0.5, 0.5)
		windowGroup.Position = UDim2.new(0.5, 0, 0, math.floor(safeTop + (vp.Y - safeTop - safeBottom) * 0.5))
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

--- Switches the active navigation tab inside the Garage Computer window.
function LaptopWindow.setActivePage(pageId: PageId)
	currentTab = normalizePageId(pageId)
	applyNavigationSelection()
end

--- Returns the currently active CanonicalTabId.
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

--- Updates the bottom server ticker bar with a live drop event or custom notice.
function LaptopWindow.pushTickerMessage(text: string)
	if tickerLabel and typeof(text) == "string" and #text > 0 then
		tickerLabel.Text = text
	end
end

--- Status message helper kept for controller compatibility (updates bottom ticker cleanly).
function LaptopWindow.showStatusMessage(message: string, isError: boolean?)
	if tickerLabel and typeof(message) == "string" and #message > 0 then
		tickerLabel.TextColor3 = if isError then Color3.fromRGB(252, 165, 165) else COLOR_GOLD
		tickerLabel.Text = `* {message}`
	end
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

local function createPlaceholderTabContent(tabId: CanonicalTabId, heading: string, sub: string)
	local frame = LaptopWindow.registerPage(tabId, function() end)
	local card = Instance.new("Frame")
	card.Name = `Placeholder_{tabId}`
	card.Position = UDim2.fromOffset(12, 4)
	card.Size = UDim2.fromOffset(CANVAS_WIDTH - 24, 460)
	card.BackgroundColor3 = COLOR_CARD_BG
	card.BorderSizePixel = 0
	card.ZIndex = 4
	Theme.addCorner(card, UDim.new(0, 10))
	Theme.addStroke(card, COLOR_STROKE, 1.5, 0)
	card.Parent = frame

	local hLbl = Instance.new("TextLabel")
	hLbl.BackgroundTransparency = 1
	hLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	hLbl.Position = UDim2.fromScale(0.5, 0.44)
	hLbl.Size = UDim2.fromOffset(640, 34)
	hLbl.Font = Enum.Font.GothamBlack
	hLbl.Text = heading
	hLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	hLbl.TextSize = 22
	hLbl.ZIndex = 5
	hLbl.Parent = card

	local sLbl = Instance.new("TextLabel")
	sLbl.BackgroundTransparency = 1
	sLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	sLbl.Position = UDim2.fromScale(0.5, 0.56)
	sLbl.Size = UDim2.fromOffset(640, 30)
	sLbl.Font = Theme.Fonts.SemiBold
	sLbl.Text = sub
	sLbl.TextColor3 = Color3.fromRGB(168, 178, 194)
	sLbl.TextSize = 14
	sLbl.ZIndex = 5
	sLbl.Parent = card
end

--- Mounts the Dark Slate & Metallic Garage Computer OS window into PlayerGui.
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
	bg.BackgroundColor3 = Color3.fromRGB(8, 10, 14)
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

	-- Keep CanvasGroup completely tint-free (BackgroundTransparency = 1, no UIGradient child)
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

	-- Dark Slate Shell Backdrop (#1E242B, 1.5px metallic stroke, 12px rounded corners)
	local shellBack = Instance.new("Frame")
	shellBack.Name = "ShellBackdrop"
	shellBack.Size = UDim2.fromScale(1, 1)
	shellBack.BackgroundColor3 = COLOR_SHELL_BG
	shellBack.BorderSizePixel = 0
	shellBack.ZIndex = 1
	Theme.addCorner(shellBack, UDim.new(0, 12))
	Theme.addStroke(shellBack, COLOR_STROKE, 1.5, 0)
	Theme.addShadow(shellBack, 0.45)
	shellBack.Parent = win

	-- =========================================================================
	-- 1. TOP HEADER BAR (Y: 0..54px)
	-- =========================================================================
	local header = Instance.new("Frame")
	header.Name = "TopHeader"
	header.BackgroundTransparency = 1
	header.Position = UDim2.fromOffset(0, 0)
	header.Size = UDim2.new(1, 0, 0, 54)
	header.ZIndex = 5
	header.Parent = win

	-- Left Purple-to-Blue Gradient Banner + Slot 777 Badge + Title
	local banner = Instance.new("Frame")
	banner.Name = "HeaderBanner"
	banner.Position = UDim2.fromOffset(12, 6)
	banner.Size = UDim2.fromOffset(590, 44)
	banner.BackgroundColor3 = Color3.new(1, 1, 1)
	banner.BorderSizePixel = 0
	banner.ZIndex = 6
	Theme.addCorner(banner, UDim.new(0, 10))
	Theme.addStroke(banner, Color3.fromRGB(165, 198, 255), 1.5, 0.25)
	banner.Parent = header

	local bannerGrad = Instance.new("UIGradient")
	bannerGrad.Rotation = 0
	bannerGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLOR_PURPLE), -- #9B59B6
		ColorSequenceKeypoint.new(1, COLOR_BLUE), -- #3498DB
	})
	bannerGrad.Parent = banner

	local slotBadge = createSlot777Icon(36, 26)
	slotBadge.AnchorPoint = Vector2.new(0, 0.5)
	slotBadge.Position = UDim2.new(0, 10, 0.5, 0)
	slotBadge.ZIndex = 7
	slotBadge.Parent = banner

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Name = "HeaderTitle"
	titleLbl.BackgroundTransparency = 1
	titleLbl.Position = UDim2.fromOffset(54, 0)
	titleLbl.Size = UDim2.new(1, -62, 1, 0)
	titleLbl.Font = Enum.Font.GothamBlack
	titleLbl.Text = "ВЫБИВАНИЕ НОМЕРОВ РФ • SPIN & ROLL PLATES"
	titleLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	titleLbl.TextSize = 16
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
	titleLbl.ZIndex = 7
	titleLbl.Parent = banner

	-- Right Currency & Player Status Pills + Red [X] Close Button
	local rightCluster = Instance.new("Frame")
	rightCluster.Name = "RightStatusCluster"
	rightCluster.BackgroundTransparency = 1
	rightCluster.AnchorPoint = Vector2.new(1, 0.5)
	rightCluster.Position = UDim2.new(1, -12, 0.5, 2)
	rightCluster.Size = UDim2.fromOffset(492, 38)
	rightCluster.ZIndex = 6
	rightCluster.Parent = header

	local rightLayout = Instance.new("UIListLayout")
	rightLayout.FillDirection = Enum.FillDirection.Horizontal
	rightLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rightLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rightLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rightLayout.Padding = UDim.new(0, 8)
	rightLayout.Parent = rightCluster

	-- Cash Pill (Emerald Green #2ECC71)
	local cashPill = createHeaderPill(rightCluster, "CashPill", 1, 112)
	local cashLbl = Instance.new("TextLabel")
	cashLbl.Name = "CashText"
	cashLbl.BackgroundTransparency = 1
	cashLbl.AutomaticSize = Enum.AutomaticSize.X
	cashLbl.Size = UDim2.fromScale(0, 1)
	cashLbl.Font = Enum.Font.GothamBlack
	cashLbl.Text = "5 000 ₽"
	cashLbl.TextColor3 = COLOR_EMERALD
	cashLbl.TextSize = 14
	cashLbl.ZIndex = 7
	cashLbl.Parent = cashPill
	balanceValueLabel = cashLbl

	-- Robux Pill (Gold #FFB800)
	local rbxPill = createHeaderPill(rightCluster, "RobuxPill", 2, 76)
	local rbxLbl = Instance.new("TextLabel")
	rbxLbl.Name = "RobuxText"
	rbxLbl.BackgroundTransparency = 1
	rbxLbl.AutomaticSize = Enum.AutomaticSize.X
	rbxLbl.Size = UDim2.fromScale(0, 1)
	rbxLbl.Font = Enum.Font.GothamBlack
	rbxLbl.Text = "R$ 0"
	rbxLbl.TextColor3 = COLOR_GOLD
	rbxLbl.TextSize = 14
	rbxLbl.ZIndex = 7
	rbxLbl.Parent = rbxPill
	robuxValueLabel = rbxLbl

	-- Level Pill (Star Icon + "LVL N")
	local lvlPill = createHeaderPill(rightCluster, "LevelPill", 3, 88)
	local starIco = AutoIcons.create("Star", 16, COLOR_GOLD)
	starIco.LayoutOrder = 1
	starIco.ZIndex = 7
	starIco.Parent = lvlPill

	local lvlLbl = Instance.new("TextLabel")
	lvlLbl.Name = "LevelText"
	lvlLbl.BackgroundTransparency = 1
	lvlLbl.AutomaticSize = Enum.AutomaticSize.X
	lvlLbl.Size = UDim2.fromScale(0, 1)
	lvlLbl.Font = Enum.Font.GothamBlack
	lvlLbl.Text = "LVL 1"
	lvlLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	lvlLbl.TextSize = 14
	lvlLbl.LayoutOrder = 2
	lvlLbl.ZIndex = 7
	lvlLbl.Parent = lvlPill
	levelChipLabel = lvlLbl

	-- Crimson Red [X] Close Button (child TextLabel prevents UIGradient tinting letter)
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.Size = UDim2.fromOffset(36, 36)
	closeBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = ""
	closeBtn.AutoButtonColor = false
	closeBtn.LayoutOrder = 4
	closeBtn.ZIndex = 7
	Theme.addCorner(closeBtn, UDim.new(0, 8))
	Theme.addStroke(closeBtn, Color3.fromRGB(245, 183, 177), 1.5, 0)
	closeBtn.Parent = rightCluster

	local closeGrad = Instance.new("UIGradient")
	closeGrad.Rotation = 90
	closeGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLOR_CRIMSON), -- #E74C3C
		ColorSequenceKeypoint.new(1, Color3.fromRGB(176, 48, 36)),
	})
	closeGrad.Parent = closeBtn

	local closeLbl = Instance.new("TextLabel")
	closeLbl.Name = "CloseLabel"
	closeLbl.BackgroundTransparency = 1
	closeLbl.Size = UDim2.fromScale(1, 1)
	closeLbl.Font = Enum.Font.GothamBlack
	closeLbl.Text = "X"
	closeLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeLbl.TextSize = 18
	closeLbl.ZIndex = 8
	closeLbl.Parent = closeBtn

	closeBtn.Activated:Connect(function()
		if onCloseRequested then
			onCloseRequested()
		else
			LaptopWindow.close()
		end
	end)

	-- =========================================================================
	-- 2. SUB-HEADER NAVIGATION TABS (3 Horizontal Buttons, Y: 58..110px)
	-- =========================================================================
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TopNavTabs"
	tabBar.BackgroundTransparency = 1
	tabBar.Position = UDim2.fromOffset(12, 58)
	tabBar.Size = UDim2.fromOffset(CANVAS_WIDTH - 24, 50)
	tabBar.ZIndex = 5
	tabBar.Parent = win

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Padding = UDim.new(0, 14)
	tabLayout.Parent = tabBar

	table.clear(tabHandles)
	for idx, tabSpec in NAV_TABS do
		local btn = Instance.new("TextButton")
		btn.Name = `Tab_{tabSpec.id}`
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.BackgroundTransparency = 1
		btn.Size = UDim2.fromOffset(356, 44)
		btn.LayoutOrder = idx
		btn.ZIndex = 5
		btn.Parent = tabBar

		local bgFrame = Instance.new("Frame")
		bgFrame.Name = "Bg"
		bgFrame.Size = UDim2.fromScale(1, 1)
		bgFrame.BackgroundColor3 = COLOR_CARD_BG
		bgFrame.BorderSizePixel = 0
		bgFrame.ZIndex = 5
		Theme.addCorner(bgFrame, UDim.new(0, 8))
		local tabStroke = Theme.addStroke(bgFrame, COLOR_STROKE, 1.5, 0)
		bgFrame.Parent = btn

		local bgGrad = Instance.new("UIGradient")
		bgGrad.Rotation = 90
		bgGrad.Enabled = false
		bgGrad.Parent = bgFrame

		local iconSlot: Frame
		if tabSpec.iconKind == "Dice" then
			iconSlot = createDiceIcon(24)
		elseif tabSpec.iconKind == "Slot777" then
			iconSlot = createSlot777Icon(34, 24)
		else
			iconSlot = AutoIcons.create("Wrench", 24, Color3.fromRGB(148, 163, 184))
		end
		iconSlot.Name = "TabIcon"
		iconSlot.AnchorPoint = Vector2.new(0, 0.5)
		iconSlot.Position = UDim2.new(0, 14, 0.5, 0)
		iconSlot.ZIndex = 6
		iconSlot.Parent = bgFrame

		local tLbl = Instance.new("TextLabel")
		tLbl.Name = "Title"
		tLbl.BackgroundTransparency = 1
		tLbl.Position = UDim2.fromOffset(58, 5)
		tLbl.Size = UDim2.new(1, -68, 0, 18)
		tLbl.Font = Enum.Font.GothamBlack
		tLbl.Text = tabSpec.title
		tLbl.TextSize = 13
		tLbl.TextXAlignment = Enum.TextXAlignment.Left
		tLbl.ZIndex = 6
		tLbl.Parent = bgFrame

		local sLbl = Instance.new("TextLabel")
		sLbl.Name = "SubTitle"
		sLbl.BackgroundTransparency = 1
		sLbl.Position = UDim2.fromOffset(58, 24)
		sLbl.Size = UDim2.new(1, -68, 0, 14)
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

	-- =========================================================================
	-- 3. MAIN CONTENT HOST (Y: 114..582px, Height: 468px)
	-- =========================================================================
	local host = Instance.new("Frame")
	host.Name = "ContentHost"
	host.BackgroundTransparency = 1
	host.Position = UDim2.fromOffset(0, 114)
	host.Size = UDim2.fromOffset(CANVAS_WIDTH, 468)
	host.ClipsDescendants = true
	host.ZIndex = 3
	host.Parent = win

	-- =========================================================================
	-- 4. BOTTOM LIVE TICKER BAR (Y: 586..620px)
	-- =========================================================================
	local ticker = Instance.new("Frame")
	ticker.Name = "BottomTickerBar"
	ticker.Position = UDim2.fromOffset(12, 586)
	ticker.Size = UDim2.fromOffset(CANVAS_WIDTH - 24, 34)
	ticker.BackgroundColor3 = COLOR_DEEP_BG
	ticker.BorderSizePixel = 0
	ticker.ZIndex = 5
	Theme.addCorner(ticker, UDim.new(0, 8))
	Theme.addStroke(ticker, COLOR_STROKE, 1.5, 0)
	ticker.Parent = win

	local tText = Instance.new("TextLabel")
	tText.Name = "TickerLabel"
	tText.BackgroundTransparency = 1
	tText.Position = UDim2.fromOffset(14, 0)
	tText.Size = UDim2.new(1, -28, 1, 0)
	tText.Font = Theme.Fonts.Bold
	tText.Text = "* История выигрышей: Игрок Vasya_Pro выбил Легендарный [А 777 АА 777]!"
	tText.TextColor3 = COLOR_GOLD
	tText.TextSize = 13
	tText.TextXAlignment = Enum.TextXAlignment.Left
	tText.TextTruncate = Enum.TextTruncate.AtEnd
	tText.ZIndex = 6
	tText.Parent = ticker
	tickerLabel = tText

	gui.Parent = playerGui

	screenGui = gui
	surfaceGui = sGui
	backdrop = bg
	windowGroup = win
	uiScale = scale
	contentHost = host

	-- Register secondary tab pages cleanly
	createPlaceholderTabContent(
		"Perks",
		"БОНУСЫ И ШАНСЫ (PERKS)",
		"Раздел бонусов, статистики и коллекции будет расширен на следующем шаге."
	)
	createPlaceholderTabContent(
		"Upgrade",
		"УЛУЧШЕНИЕ (UPGRADE)",
		"Раздел прокачки и тюнинга номеров будет расширен на следующем шаге."
	)

	if unbindViewport then
		unbindViewport()
	end
	unbindViewport = Theme.bindViewportChanged(updateResponsiveLayout)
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

--- Updates header balance/Robux/level pills and renders registered pages.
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
	if robuxValueLabel then
		robuxValueLabel.Text = "R$ 0"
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
