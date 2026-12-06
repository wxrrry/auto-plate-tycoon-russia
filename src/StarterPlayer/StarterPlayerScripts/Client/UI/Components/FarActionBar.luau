--!strict
--[[
	FarActionBar: Kid-friendly banner shown when the player is away from their Garage PC.
	Minimal copy ("ПК №47" + big chunky teleport button with large icon).
]]

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local UiIcons = require(script.Parent:WaitForChild("UiIcons") :: ModuleScript)
local UiWidgets = require(script.Parent:WaitForChild("UiWidgets") :: ModuleScript)

export type FarActionBarHandle = {
	frame: Frame,
	setVisible: (visible: boolean) -> (),
	setGarageNumber: (num: string?) -> (),
	setBusy: (busy: boolean) -> (),
}

local FarActionBar = {}

function FarActionBar.create(options: {
	parent: GuiObject,
	layoutOrder: number?,
	onTeleport: () -> (),
}): FarActionBarHandle
	local bar = Instance.new("Frame")
	bar.Name = "FarActionBar"
	bar.BackgroundColor3 = Theme.Colors.WarningBg
	bar.BorderSizePixel = 0
	bar.Size = UDim2.new(1, 0, 0, 56)
	bar.LayoutOrder = options.layoutOrder or 90
	bar.Visible = false
	Theme.addCorner(bar, Theme.Radii.Medium)
	Theme.addStroke(bar, Theme.Colors.AccentAmber, 2, 0.1)
	Theme.addPadding(bar, 6, 10)
	bar.Parent = options.parent

	local badge = Instance.new("Frame")
	badge.Name = "GarageTag"
	badge.AnchorPoint = Vector2.new(0, 0.5)
	badge.Position = UDim2.new(0, 0, 0.5, 0)
	badge.AutomaticSize = Enum.AutomaticSize.X
	badge.Size = UDim2.fromOffset(0, 40)
	badge.BackgroundColor3 = Theme.Colors.Surface
	badge.BorderSizePixel = 0
	Theme.addCorner(badge, Theme.Radii.Small)
	Theme.addPadding(badge, 4, 10)
	badge.Parent = bar

	local bLayout = Instance.new("UIListLayout")
	bLayout.FillDirection = Enum.FillDirection.Horizontal
	bLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	bLayout.Padding = UDim.new(0, 8)
	bLayout.Parent = badge

	local icon = UiIcons.create("icon_garage_box", 30, Theme.Colors.AccentAmber)
	icon.LayoutOrder = 1
	icon.Parent = badge

	local msgLabel = Instance.new("TextLabel")
	msgLabel.Name = "Message"
	msgLabel.BackgroundTransparency = 1
	msgLabel.AutomaticSize = Enum.AutomaticSize.X
	msgLabel.Size = UDim2.fromScale(0, 1)
	msgLabel.Text = "ПК"
	msgLabel.TextColor3 = Theme.Colors.AccentAmber
	msgLabel.Font = Theme.Fonts.Bold
	msgLabel.TextSize = 15
	msgLabel.LayoutOrder = 2
	msgLabel.Parent = badge

	local teleportBtn = UiWidgets.createButton({
		name = "TeleportButton",
		text = "В бокс",
		size = UDim2.fromOffset(146, 44),
		bgColor = Theme.Colors.Primary,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.PrimaryAccent,
		textSize = 15,
		uiIconKey = "icon_teleport",
		iconSize = 28,
		cornerRadius = Theme.Radii.Medium,
	})
	teleportBtn.button.AnchorPoint = Vector2.new(1, 0.5)
	teleportBtn.button.Position = UDim2.new(1, 0, 0.5, 0)
	teleportBtn.button.Parent = bar

	local currentBusy = false
	teleportBtn.button.Activated:Connect(function()
		if currentBusy then
			return
		end
		options.onTeleport()
	end)

	return {
		frame = bar,
		setVisible = function(visible: boolean)
			bar.Visible = visible
		end,
		setGarageNumber = function(num: string?)
			local numText = if num and #num > 0 then `ПК №{num}` else "ПК"
			msgLabel.Text = numText
		end,
		setBusy = function(busy: boolean)
			currentBusy = busy
			teleportBtn.setEnabled(not busy)
		end,
	}
end

return FarActionBar
