--!strict
--[[
	RollPage: Strict 1:1 Stage 1 Skeleton ("ВЫБИВАНИЕ / ROLL").
	Renders ONLY the empty structural boxes matching reference geometry and palette:
	- Left (~25%): "ШАНСЫ ВЫБИВАНИЯ" card (#131B2E, border #2D3B55) + bottom "Коллекция номеров: N/200"
	- Center (~50%): transparent wrapper (no outer background/border) containing 5 empty boxes:
	  1) HeroPreviewBox (~50.5% height, #0F1626, light-gray border #64748B)
	  2) RouletteStripBox (13% height, #0D1321, border #2D3B55)
	  3) Roll1xBox (48.8% width, #131B2E, border #2D3B55)
	  4) Roll2xBox (48.8% width, #131B2E, border #2D3B55)
	  5) AutoRollBox (45% centered width, #131B2E, border #2D3B55)
	- Right (~25%): "УЛУЧШЕНИЯ И КРАФТ" card (#131B2E, border #2D3B55) containing:
	  - Nested CraftInnerBox (#0F1626, border #2D3B55)
	  - Bottom UpgradeActionBox (#18233A, border #3B5278)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)

local UIFolder = script.Parent.Parent.Parent
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot

export type RollCallbacks = {
	onRollRequested: (count: number) -> (),
	onSelectBatchCount: (count: number) -> (),
	onOpenUpgrades: () -> (),
	onToggleAutoRoll: (nextEnabled: boolean) -> (),
}

local COLOR_WINDOW_BG = Color3.fromRGB(13, 19, 33) -- #0D1321
local COLOR_PANEL_BG = Color3.fromRGB(19, 27, 46) -- #131B2E
local COLOR_INNER_BG = Color3.fromRGB(15, 22, 38) -- #0F1626
local COLOR_ACTION_BG = Color3.fromRGB(24, 35, 58) -- #18233A
local COLOR_BORDER = Color3.fromRGB(45, 59, 85) -- #2D3B55
local COLOR_BORDER_LIGHT = Color3.fromRGB(59, 82, 120) -- #3B5278
local COLOR_HERO_BORDER = Color3.fromRGB(100, 116, 139) -- #64748B

local RollPage = {}

local mounted = false
local collectionCounterLabel: TextLabel? = nil

local function createHeaderPanel(
	parent: Instance,
	name: string,
	pos: UDim2,
	size: UDim2,
	headingText: string
): Frame
	local panel = Instance.new("Frame")
	panel.Name = name
	panel.Position = pos
	panel.Size = size
	panel.BackgroundColor3 = COLOR_PANEL_BG
	panel.BorderSizePixel = 0
	panel.ZIndex = 4
	Theme.addCorner(panel, UDim.new(0, 10))
	Theme.addStroke(panel, COLOR_BORDER, 1, 0)
	panel.Parent = parent

	local headerLbl = Instance.new("TextLabel")
	headerLbl.Name = "HeaderLabel"
	headerLbl.BackgroundTransparency = 1
	headerLbl.Position = UDim2.fromOffset(8, 0)
	headerLbl.Size = UDim2.new(1, -16, 0, 34)
	headerLbl.Font = Enum.Font.GothamBlack
	headerLbl.Text = headingText
	headerLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	headerLbl.TextSize = 15
	headerLbl.TextXAlignment = Enum.TextXAlignment.Center
	headerLbl.ZIndex = 5
	headerLbl.Parent = panel

	local divider = Instance.new("Frame")
	divider.Name = "HeaderDivider"
	divider.Position = UDim2.fromOffset(12, 36)
	divider.Size = UDim2.new(1, -24, 0, 1)
	divider.BackgroundColor3 = COLOR_BORDER
	divider.BorderSizePixel = 0
	divider.ZIndex = 5
	divider.Parent = panel

	return panel
end

local function createEmptyBox(
	parent: Instance,
	name: string,
	pos: UDim2,
	size: UDim2,
	bgColor: Color3,
	borderColor: Color3,
	borderThickness: number,
	cornerRadius: number,
	anchor: Vector2?
): Frame
	local box = Instance.new("Frame")
	box.Name = name
	if anchor then
		box.AnchorPoint = anchor
	end
	box.Position = pos
	box.Size = size
	box.BackgroundColor3 = bgColor
	box.BorderSizePixel = 0
	box.ZIndex = 5
	Theme.addCorner(box, UDim.new(0, cornerRadius))
	Theme.addStroke(box, borderColor, borderThickness, 0)
	box.Parent = parent
	return box
end

--- Mounts the Stage 1 empty multi-box structural skeleton inside `parentFrame`.
function RollPage.mount(parentFrame: ScrollingFrame, _cb: RollCallbacks)
	if mounted then
		return
	end
	mounted = true

	local root = Instance.new("Frame")
	root.Name = "RollDashboardRoot"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = 3
	root.Parent = parentFrame

	-- =========================================================================
	-- LEFT COLUMN (~25% width: X=0.016, W=0.242)
	-- =========================================================================
	local leftWrapper = Instance.new("Frame")
	leftWrapper.Name = "LeftColumn"
	leftWrapper.BackgroundTransparency = 1
	leftWrapper.Position = UDim2.fromScale(0.016, 0)
	leftWrapper.Size = UDim2.fromScale(0.242, 1.0)
	leftWrapper.ZIndex = 4
	leftWrapper.Parent = root

	createHeaderPanel(
		leftWrapper,
		"OddsPanel",
		UDim2.fromScale(0, 0),
		UDim2.fromScale(1, 0.915),
		"ШАНСЫ ВЫБИВАНИЯ"
	)

	local colFoot = Instance.new("TextLabel")
	colFoot.Name = "CollectionCounterLabel"
	colFoot.BackgroundTransparency = 1
	colFoot.Position = UDim2.fromScale(0.01, 0.935)
	colFoot.Size = UDim2.fromScale(0.99, 0.065)
	colFoot.Font = Theme.Fonts.Bold
	colFoot.Text = `Коллекция номеров: 5/{ProfileConfig.MAX_COLLECTION_SIZE}`
	colFoot.TextColor3 = Color3.fromRGB(203, 213, 225) -- #CBD5E1
	colFoot.TextSize = 14
	colFoot.TextXAlignment = Enum.TextXAlignment.Left
	colFoot.ZIndex = 5
	colFoot.Parent = leftWrapper
	collectionCounterLabel = colFoot

	-- =========================================================================
	-- CENTER COLUMN (~50% width: X=0.270, W=0.460) — NO background or outer border
	-- Contains 5 distinct empty structural boxes matching reference layout
	-- =========================================================================
	local centerCol = Instance.new("Frame")
	centerCol.Name = "CenterColumn"
	centerCol.BackgroundTransparency = 1
	centerCol.BorderSizePixel = 0
	centerCol.Position = UDim2.fromScale(0.270, 0)
	centerCol.Size = UDim2.fromScale(0.460, 0.985)
	centerCol.ZIndex = 4
	centerCol.Parent = root

	-- 1) Top large Hero Preview box (~50.5% height) with prominent light-gray #64748B frame
	createEmptyBox(
		centerCol,
		"HeroPreviewBox",
		UDim2.fromScale(0, 0),
		UDim2.fromScale(1, 0.505),
		COLOR_INNER_BG,
		COLOR_HERO_BORDER,
		1.5,
		10
	)

	-- 2) Narrow horizontal Roulette Strip box (13% height)
	createEmptyBox(
		centerCol,
		"RouletteStripBox",
		UDim2.fromScale(0, 0.527),
		UDim2.fromScale(1, 0.130),
		COLOR_WINDOW_BG,
		COLOR_BORDER,
		1,
		8
	)

	-- 3 & 4) Two equal side-by-side button boxes ("КРУТИТЬ 1X" / "КРУТИТЬ 2X")
	createEmptyBox(
		centerCol,
		"Roll1xBox",
		UDim2.fromScale(0, 0.679),
		UDim2.fromScale(0.488, 0.145),
		COLOR_PANEL_BG,
		COLOR_BORDER,
		1,
		8
	)

	createEmptyBox(
		centerCol,
		"Roll2xBox",
		UDim2.fromScale(0.512, 0.679),
		UDim2.fromScale(0.488, 0.145),
		COLOR_PANEL_BG,
		COLOR_BORDER,
		1,
		8
	)

	-- 5) Centered bottom button box ("АВТОКРУТКА", 45% of center width)
	createEmptyBox(
		centerCol,
		"AutoRollBox",
		UDim2.fromScale(0.5, 0.848),
		UDim2.fromScale(0.450, 0.138),
		COLOR_PANEL_BG,
		COLOR_BORDER,
		1,
		8,
		Vector2.new(0.5, 0)
	)

	-- =========================================================================
	-- RIGHT COLUMN (~25% width: X=0.742, W=0.242)
	-- Nested inner craft box + bottom upgrade button box
	-- =========================================================================
	local rightPanel = createHeaderPanel(
		root,
		"CraftPanel",
		UDim2.fromScale(0.742, 0),
		UDim2.fromScale(0.242, 0.985),
		"УЛУЧШЕНИЯ И КРАФТ"
	)

	createEmptyBox(
		rightPanel,
		"CraftInnerBox",
		UDim2.new(0, 12, 0, 46),
		UDim2.new(1, -24, 1, -124),
		COLOR_INNER_BG,
		COLOR_BORDER,
		1,
		8
	)

	createEmptyBox(
		rightPanel,
		"UpgradeActionBox",
		UDim2.new(0, 12, 1, -12),
		UDim2.new(1, -24, 0, 56),
		COLOR_ACTION_BG,
		COLOR_BORDER_LIGHT,
		1,
		8,
		Vector2.new(0, 1)
	)
end

--- No-op hook preserved for controller compatibility during Stage 1.
function RollPage.showServerRollResult(_result: { [string]: any })
end

--- Updates collection counter inside the Stage 1 skeleton.
function RollPage.render(
	snapshot: ProfileSnapshot,
	_autoRollActive: boolean,
	_isBusy: boolean,
	_isNearComputer: boolean?,
	_garageNumber: string?
)
	if not mounted then
		return
	end
	if collectionCounterLabel then
		collectionCounterLabel.Text = `Коллекция номеров: {#snapshot.plates}/{ProfileConfig.MAX_COLLECTION_SIZE}`
	end
end

return RollPage
