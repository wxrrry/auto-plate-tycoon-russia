--!strict
--[[
	UiWidgets: Reusable UI building blocks for the Garage PC application
	so every page shares identical cards, buttons, badges, stat tiles,
	and interactive states without duplicated styling code.
]]

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)

export type ButtonHandle = {
	button: TextButton,
	stroke: UIStroke,
	setStyle: (text: string, bgColor: Color3, textColor: Color3?, borderColor: Color3?, enabled: boolean?) -> (),
}

export type StatTileHandle = {
	frame: Frame,
	valueLabel: TextLabel,
	subLabel: TextLabel,
	setValues: (valueText: string, subText: string?) -> (),
}

local UiWidgets = {}

--- Creates a styled, rounded interactive TextButton with an imperative update helper.
function UiWidgets.createButton(options: {
	name: string,
	text: string,
	size: UDim2?,
	bgColor: Color3?,
	textColor: Color3?,
	borderColor: Color3?,
	textSize: number?,
	layoutOrder: number?,
}): ButtonHandle
	local btn = Instance.new("TextButton")
	btn.Name = options.name
	btn.Size = options.size or UDim2.new(1, 0, 0, 36)
	btn.BackgroundColor3 = options.bgColor or Theme.Colors.Primary
	btn.TextColor3 = options.textColor or Theme.Colors.TextPrimary
	btn.Font = Theme.Fonts.Bold
	btn.TextSize = options.textSize or 13
	btn.Text = options.text
	btn.AutoButtonColor = true
	btn.BorderSizePixel = 0
	btn.LayoutOrder = options.layoutOrder or 0

	Theme.addCorner(btn, Theme.Radii.Small)
	local stroke = Theme.addStroke(btn, options.borderColor or Theme.Colors.BorderLight, 1, 0.2)

	local function setStyle(
		text: string,
		bgColor: Color3,
		textColor: Color3?,
		borderColor: Color3?,
		enabled: boolean?
	)
		local isEnabled = if enabled == nil then true else enabled
		btn.Text = text
		btn.BackgroundColor3 = bgColor
		btn.TextColor3 = textColor or Theme.Colors.TextPrimary
		btn.Active = isEnabled
		btn.AutoButtonColor = isEnabled
		stroke.Color = borderColor or Theme.Colors.BorderLight
		stroke.Transparency = if isEnabled then 0.15 else 0.45
	end

	return {
		button = btn,
		stroke = stroke,
		setStyle = setStyle,
	}
end

--- Creates a compact pill badge with customizable background and text colors.
function UiWidgets.createBadge(name: string, text: string, bgColor: Color3, textColor: Color3): (Frame, TextLabel)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = bgColor
	frame.BorderSizePixel = 0
	frame.AutomaticSize = Enum.AutomaticSize.X
	frame.Size = UDim2.fromOffset(0, 22)

	Theme.addCorner(frame, Theme.Radii.Small)
	Theme.addPadding(frame, 2, 8)

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Label"
	lbl.BackgroundTransparency = 1
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.fromScale(0, 1)
	lbl.Text = text
	lbl.TextColor3 = textColor
	lbl.Font = Theme.Fonts.Bold
	lbl.TextSize = 11
	lbl.Parent = frame

	return frame, lbl
end

--- Creates a section surface card with optional title and vertical auto-layout body.
function UiWidgets.createSectionCard(name: string, titleText: string?, layoutOrder: number?): (Frame, Frame)
	local card = Instance.new("Frame")
	card.Name = name
	card.BackgroundColor3 = Theme.Colors.Surface
	card.BorderSizePixel = 0
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.LayoutOrder = layoutOrder or 0

	Theme.addCorner(card, Theme.Radii.Medium)
	Theme.addStroke(card, Theme.Colors.Border, 1, 0.15)
	Theme.addPadding(card, 12, 14)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = card

	if titleText and #titleText > 0 then
		local title = Instance.new("TextLabel")
		title.Name = "CardTitle"
		title.BackgroundTransparency = 1
		title.Size = UDim2.new(1, 0, 0, 20)
		title.Text = titleText
		title.TextColor3 = Theme.Colors.TextPrimary
		title.Font = Theme.Fonts.Bold
		title.TextSize = 14
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.LayoutOrder = 0
		title.Parent = card
	end

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.LayoutOrder = 1
	body.Parent = card

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.FillDirection = Enum.FillDirection.Vertical
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 8)
	bodyLayout.Parent = body

	return card, body
end

--- Creates a concise KPI metric tile for Home and Stats screens.
function UiWidgets.createStatTile(
	name: string,
	titleText: string,
	accentColor: Color3?,
	layoutOrder: number?
): StatTileHandle
	local tile = Instance.new("Frame")
	tile.Name = name
	tile.BackgroundColor3 = Theme.Colors.SurfaceElevated
	tile.BorderSizePixel = 0
	tile.Size = UDim2.fromOffset(180, 74)
	tile.LayoutOrder = layoutOrder or 0

	Theme.addCorner(tile, Theme.Radii.Small)
	Theme.addStroke(tile, accentColor or Theme.Colors.Border, 1, if accentColor then 0.35 else 0.18)
	Theme.addPadding(tile, 8, 10)

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 14)
	title.Text = titleText
	title.TextColor3 = Theme.Colors.TextMuted
	title.Font = Theme.Fonts.SemiBold
	title.TextSize = 11
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Parent = tile

	local val = Instance.new("TextLabel")
	val.Name = "Value"
	val.BackgroundTransparency = 1
	val.Position = UDim2.fromOffset(0, 18)
	val.Size = UDim2.new(1, 0, 0, 22)
	val.Text = "—"
	val.TextColor3 = accentColor or Theme.Colors.TextPrimary
	val.Font = Theme.Fonts.Bold
	val.TextSize = 17
	val.TextXAlignment = Enum.TextXAlignment.Left
	val.TextTruncate = Enum.TextTruncate.AtEnd
	val.Parent = tile

	local sub = Instance.new("TextLabel")
	sub.Name = "Sub"
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromOffset(0, 42)
	sub.Size = UDim2.new(1, 0, 0, 14)
	sub.Text = ""
	sub.TextColor3 = Theme.Colors.TextSecondary
	sub.Font = Theme.Fonts.Regular
	sub.TextSize = 10
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextTruncate = Enum.TextTruncate.AtEnd
	sub.Parent = tile

	return {
		frame = tile,
		valueLabel = val,
		subLabel = sub,
		setValues = function(valueText: string, subText: string?)
			val.Text = valueText
			sub.Text = subText or ""
		end,
	}
end

--- Creates a horizontal level/capacity progress bar and returns (container, updateFn).
function UiWidgets.createProgressBar(name: string, height: number?, fillColor: Color3?): (Frame, (number) -> ())
	local track = Instance.new("Frame")
	track.Name = name
	track.BackgroundColor3 = Theme.Colors.SurfaceMuted
	track.BorderSizePixel = 0
	track.Size = UDim2.new(1, 0, 0, height or 8)

	Theme.addCorner(track, Theme.Radii.Pill)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = fillColor or Theme.Colors.Primary
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = track

	Theme.addCorner(fill, Theme.Radii.Pill)

	local function setProgress(ratio: number)
		fill.Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
	end

	return track, setProgress
end

return UiWidgets
