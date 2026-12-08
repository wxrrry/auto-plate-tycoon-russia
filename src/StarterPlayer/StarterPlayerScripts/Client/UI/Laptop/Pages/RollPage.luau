--!strict
--[[
	RollPage: Strict 1:1 Stage 1 Empty 3-Column Skeleton ("ВЫБИВАНИЕ / ROLL").
	Renders ONLY the 3 proportional empty column containers matching the reference grid:
	- Left (~25%): "ШАНСЫ ВЫБИВАНИЯ" card + bottom "Коллекция номеров: N/200" label
	- Center (~50%): empty central workspace container
	- Right (~25%): "УЛУЧШЕНИЯ И КРАФТ" card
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

local COLOR_PANEL_BG = Color3.fromRGB(19, 28, 46) -- #131C2E
local COLOR_PANEL_BORDER = Color3.fromRGB(59, 82, 120) -- #3B5278
local COLOR_DIVIDER = Color3.fromRGB(42, 59, 88) -- #2A3B58
local COLOR_CENTER_BG = Color3.fromRGB(14, 21, 37) -- #0E1525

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
	Theme.addStroke(panel, COLOR_PANEL_BORDER, 1, 0)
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
	divider.BackgroundColor3 = COLOR_DIVIDER
	divider.BorderSizePixel = 0
	divider.ZIndex = 5
	divider.Parent = panel

	return panel
end

--- Mounts the Stage 1 empty 3-column grid inside `parentFrame`.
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

	-- Left Column (~25% width: X=0.016, W=0.242)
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

	-- Center Column (~50% width: X=0.270, W=0.460) — completely empty skeleton container
	local centerCol = Instance.new("Frame")
	centerCol.Name = "CenterColumn"
	centerCol.Position = UDim2.fromScale(0.270, 0)
	centerCol.Size = UDim2.fromScale(0.460, 0.985)
	centerCol.BackgroundColor3 = COLOR_CENTER_BG
	centerCol.BackgroundTransparency = 0.35
	centerCol.BorderSizePixel = 0
	centerCol.ZIndex = 4
	Theme.addCorner(centerCol, UDim.new(0, 10))
	Theme.addStroke(centerCol, COLOR_DIVIDER, 1, 0.4)
	centerCol.Parent = root

	-- Right Column (~25% width: X=0.742, W=0.242)
	createHeaderPanel(
		root,
		"CraftPanel",
		UDim2.fromScale(0.742, 0),
		UDim2.fromScale(0.242, 0.985),
		"УЛУЧШЕНИЯ И КРАФТ"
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
