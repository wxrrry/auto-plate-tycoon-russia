--!strict
--[[
	FarActionBar: Shared bottom bar shown in Laptop pages when the player is > 22
	studs from their owned garage computer. Replaces action buttons with a clear
	box indicator and a 44px+ "ТЕЛЕПОРТ К ПК" button.
]]

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local UiIcons = require(script.Parent:WaitForChild("UiIcons") :: ModuleScript)
local UiWidgets = require(script.Parent:WaitForChild("UiWidgets") :: ModuleScript)

export type FarActionBarHandle = {
	frame: Frame,
	setVisible: (visible: boolean) -> (),
	setGarageNumber: (garageNum: string?) -> (),
	setBusy: (busy: boolean) -> (),
}

local FarActionBar = {}

local function formatPromptText(garageNum: string?): string
	if garageNum and #garageNum > 0 then
		return `Действия доступны за компьютером в боксе №{garageNum}`
	end
	return "Действия доступны за компьютером в вашем боксе"
end

--- Builds a FarActionBar inside `options.parent` and returns its control handle.
function FarActionBar.create(options: {
	parent: Instance,
	layoutOrder: number?,
	onTeleport: () -> (),
}): FarActionBarHandle
	local isBusy = false

	local frame = Instance.new("Frame")
	frame.Name = "FarActionBar"
	frame.Size = UDim2.new(1, 0, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.BackgroundColor3 = Theme.Colors.SurfaceElevated
	frame.BorderSizePixel = 0
	frame.LayoutOrder = options.layoutOrder or 999
	frame.Visible = false

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(0, 62)
	sizeConstraint.Parent = frame

	Theme.addCorner(frame, Theme.Radii.Medium)
	Theme.addStroke(frame, Theme.Colors.AccentAmber, 1.5, 0.25)
	Theme.addPadding(frame, 8, 12)

	local frameLayout = Instance.new("UIListLayout")
	frameLayout.FillDirection = Enum.FillDirection.Horizontal
	frameLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	frameLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	frameLayout.SortOrder = Enum.SortOrder.LayoutOrder
	frameLayout.Padding = UDim.new(0, 10)
	frameLayout.Parent = frame

	local promptRow = Instance.new("Frame")
	promptRow.Name = "PromptRow"
	promptRow.BackgroundTransparency = 1
	promptRow.BorderSizePixel = 0
	promptRow.Size = UDim2.new(1, -186, 0, 0)
	promptRow.AutomaticSize = Enum.AutomaticSize.Y
	promptRow.LayoutOrder = 1
	promptRow.Parent = frame

	local icon = UiIcons.create("icon_teleport", 20, Theme.Colors.AccentAmber)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 0, 0.5, 0)
	icon.Parent = promptRow

	local messageLabel = Instance.new("TextLabel")
	messageLabel.Name = "MessageLabel"
	messageLabel.BackgroundTransparency = 1
	messageLabel.Position = UDim2.fromOffset(28, 0)
	messageLabel.Size = UDim2.new(1, -28, 0, 0)
	messageLabel.AutomaticSize = Enum.AutomaticSize.Y
	messageLabel.Text = formatPromptText(nil)
	messageLabel.TextColor3 = Theme.Colors.TextPrimary
	messageLabel.Font = Theme.Fonts.SemiBold
	messageLabel.TextSize = 13
	messageLabel.TextWrapped = true
	messageLabel.TextXAlignment = Enum.TextXAlignment.Left
	messageLabel.TextYAlignment = Enum.TextYAlignment.Center
	messageLabel.Parent = promptRow

	local msgMinConstraint = Instance.new("UISizeConstraint")
	msgMinConstraint.MinSize = Vector2.new(0, 24)
	msgMinConstraint.Parent = messageLabel

	local teleportBtn = UiWidgets.createButton({
		name = "TeleportButton",
		text = "ТЕЛЕПОРТ К ПК",
		size = UDim2.fromOffset(176, 44),
		bgColor = Theme.Colors.Primary,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.PrimaryHover,
		textSize = 12,
		uiIconKey = "icon_teleport",
		iconColor = Theme.Colors.TextPrimary,
		layoutOrder = 2,
	})
	teleportBtn.button.Parent = frame

	local isStacked: boolean? = nil
	local function updateResponsiveLayout()
		local absWidth = frame.AbsoluteSize.X
		if absWidth <= 0 then
			return
		end
		local shouldStack = absWidth < 420
		if isStacked == shouldStack then
			return
		end
		isStacked = shouldStack
		if shouldStack then
			frameLayout.FillDirection = Enum.FillDirection.Vertical
			frameLayout.VerticalAlignment = Enum.VerticalAlignment.Top
			promptRow.Size = UDim2.new(1, 0, 0, 0)
			teleportBtn.button.Size = UDim2.new(1, 0, 0, 44)
		else
			frameLayout.FillDirection = Enum.FillDirection.Horizontal
			frameLayout.VerticalAlignment = Enum.VerticalAlignment.Center
			promptRow.Size = UDim2.new(1, -186, 0, 0)
			teleportBtn.button.Size = UDim2.fromOffset(176, 44)
		end
	end

	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateResponsiveLayout)

	teleportBtn.button.Activated:Connect(function()
		if not isBusy then
			options.onTeleport()
		end
	end)

	frame.Parent = options.parent
	updateResponsiveLayout()

	local function setVisible(visible: boolean)
		frame.Visible = visible
		if visible then
			updateResponsiveLayout()
		end
	end

	local function setGarageNumber(garageNum: string?)
		messageLabel.Text = formatPromptText(garageNum)
	end

	local function setBusy(busy: boolean)
		isBusy = busy
		if busy then
			teleportBtn.setStyle(
				"ТЕЛЕПОРТ...",
				Theme.Colors.LockedBg,
				Theme.Colors.TextMuted,
				Theme.Colors.Border,
				false
			)
		else
			teleportBtn.setStyle(
				"ТЕЛЕПОРТ К ПК",
				Theme.Colors.Primary,
				Theme.Colors.TextPrimary,
				Theme.Colors.PrimaryHover,
				true
			)
		end
	end

	return {
		frame = frame,
		setVisible = setVisible,
		setGarageNumber = setGarageNumber,
		setBusy = setBusy,
	}
end

return FarActionBar
