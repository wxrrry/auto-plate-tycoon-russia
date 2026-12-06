--!strict
--[[
	UiWidgets: Polished reusable UI components for Autonomer-Pro following
	UI/UX Pro Max design discipline: smooth non-jittering hover/press transitions,
	4/8px spacing rhythm, structured card headers, accented KPI tiles, and nav items.
]]

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local AutoIcons = require(script.Parent:WaitForChild("AutoIcons") :: ModuleScript)

export type ButtonHandle = {
	button: TextButton,
	stroke: UIStroke,
	setStyle: (text: string, bgColor: Color3, textColor: Color3?, borderColor: Color3?, enabled: boolean?) -> (),
}

export type NavButtonHandle = {
	button: TextButton,
	setSelected: (selected: boolean) -> (),
	setBadge: (text: string?, bgColor: Color3?, textColor: Color3?) -> (),
}

export type StatTileHandle = {
	frame: Frame,
	valueLabel: TextLabel,
	subLabel: TextLabel,
	setValues: (valueText: string, subText: string?) -> (),
}

local HOVER_TWEEN = TweenInfo.new(Theme.Motion.Fast, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local UiWidgets = {}

local function liftColor(color: Color3, amount: number): Color3
	return color:Lerp(Color3.fromRGB(255, 255, 255), amount)
end

local function pressColor(color: Color3, amount: number): Color3
	return color:Lerp(Color3.fromRGB(0, 0, 0), amount)
end

--- Creates a tactile interactive button with smooth TweenService hover/press feedback
--- and zero layout shift.
function UiWidgets.createButton(options: {
	name: string,
	text: string,
	size: UDim2?,
	bgColor: Color3?,
	textColor: Color3?,
	borderColor: Color3?,
	textSize: number?,
	layoutOrder: number?,
	iconKind: AutoIcons.IconKind?,
	iconColor: Color3?,
}): ButtonHandle
	local restBg = options.bgColor or Theme.Colors.Primary
	local restBorder = options.borderColor or Theme.Colors.BorderLight
	local isInteractable = true
	local activeTween: Tween? = nil

	local btn = Instance.new("TextButton")
	btn.Name = options.name
	btn.Size = options.size or UDim2.new(1, 0, 0, 38)
	btn.BackgroundColor3 = restBg
	btn.TextColor3 = options.textColor or Theme.Colors.TextPrimary
	btn.Font = Theme.Fonts.Bold
	btn.TextSize = options.textSize or 13
	btn.Text = options.text
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	btn.LayoutOrder = options.layoutOrder or 0

	Theme.addCorner(btn, Theme.Radii.Small)
	local stroke = Theme.addStroke(btn, restBorder, 1, 0.18)

	if options.iconKind then
		local icon = AutoIcons.create(options.iconKind, 18, options.iconColor or options.textColor or Theme.Colors.TextPrimary)
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 10, 0.5, 0)
		icon.Parent = btn
		Theme.addPadding(btn, 0, 14)
	end

	local function animateBg(target: Color3)
		if activeTween then
			activeTween:Cancel()
		end
		local tween = TweenService:Create(btn, HOVER_TWEEN, { BackgroundColor3 = target })
		activeTween = tween
		tween:Play()
	end

	btn.MouseEnter:Connect(function()
		if isInteractable then
			animateBg(liftColor(restBg, 0.12))
			stroke.Transparency = 0
		end
	end)

	btn.MouseLeave:Connect(function()
		animateBg(restBg)
		stroke.Transparency = if isInteractable then 0.18 else 0.45
	end)

	btn.MouseButton1Down:Connect(function()
		if isInteractable then
			animateBg(pressColor(restBg, 0.14))
		end
	end)

	btn.MouseButton1Up:Connect(function()
		if isInteractable then
			animateBg(liftColor(restBg, 0.10))
		end
	end)

	local function setStyle(
		text: string,
		bgColor: Color3,
		textColor: Color3?,
		borderColor: Color3?,
		enabled: boolean?
	)
		isInteractable = if enabled == nil then true else enabled
		restBg = bgColor
		restBorder = borderColor or Theme.Colors.BorderLight
		if activeTween then
			activeTween:Cancel()
			activeTween = nil
		end
		btn.Text = text
		btn.BackgroundColor3 = restBg
		btn.TextColor3 = textColor or Theme.Colors.TextPrimary
		btn.Active = isInteractable
		stroke.Color = restBorder
		stroke.Transparency = if isInteractable then 0.18 else 0.45
	end

	return {
		button = btn,
		stroke = stroke,
		setStyle = setStyle,
	}
end

--- Creates a sidebar navigation button with active accent bar, tag chip, and live status badge.
function UiWidgets.createNavButton(options: {
	name: string,
	code: string,
	iconKind: AutoIcons.IconKind?,
	title: string,
	layoutOrder: number,
	onClick: () -> (),
}): NavButtonHandle
	local isSelected = false
	local hoverTween: Tween? = nil

	local btn = Instance.new("TextButton")
	btn.Name = options.name
	btn.Size = UDim2.new(1, 0, 0, 42)
	btn.BackgroundColor3 = Theme.Colors.SurfaceMuted
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.LayoutOrder = options.layoutOrder

	Theme.addCorner(btn, Theme.Radii.Small)
	local stroke = Theme.addStroke(btn, Theme.Colors.Border, 1, 0.65)

	local activeBar = Instance.new("Frame")
	activeBar.Name = "ActiveBar"
	activeBar.Size = UDim2.new(0, 3, 0.62, 0)
	activeBar.Position = UDim2.new(0, 3, 0.19, 0)
	activeBar.BackgroundColor3 = Theme.Colors.Info
	activeBar.BorderSizePixel = 0
	activeBar.Visible = false
	Theme.addCorner(activeBar, Theme.Radii.Pill)
	activeBar.Parent = btn

	local codeBox = Instance.new("Frame")
	codeBox.Name = "CodeTag"
	codeBox.Size = UDim2.fromOffset(26, 24)
	codeBox.Position = UDim2.new(0, 12, 0.5, -12)
	codeBox.BackgroundColor3 = Theme.Colors.SurfaceElevated
	codeBox.BorderSizePixel = 0
	Theme.addCorner(codeBox, Theme.Radii.Small)
	codeBox.Parent = btn

	local codeLabel: TextLabel? = nil
	if options.iconKind then
		local icon = AutoIcons.create(options.iconKind, 18, Theme.Colors.TextSecondary)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Parent = codeBox
	else
		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.Text = options.code
		lbl.TextColor3 = Theme.Colors.TextSecondary
		lbl.Font = Theme.Fonts.Mono
		lbl.TextSize = 10
		lbl.Parent = codeBox
		codeLabel = lbl
	end

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "TitleLabel"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromOffset(45, 0)
	titleLabel.Size = UDim2.new(1, -92, 1, 0)
	titleLabel.Text = options.title
	titleLabel.TextColor3 = Theme.Colors.TextSecondary
	titleLabel.Font = Theme.Fonts.SemiBold
	titleLabel.TextSize = 13
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	titleLabel.Parent = btn

	local badgeFrame = Instance.new("Frame")
	badgeFrame.Name = "NavBadge"
	badgeFrame.AnchorPoint = Vector2.new(1, 0.5)
	badgeFrame.Position = UDim2.new(1, -8, 0.5, 0)
	badgeFrame.AutomaticSize = Enum.AutomaticSize.X
	badgeFrame.Size = UDim2.fromOffset(0, 18)
	badgeFrame.BackgroundColor3 = Theme.Colors.SurfaceElevated
	badgeFrame.BorderSizePixel = 0
	badgeFrame.Visible = false
	Theme.addCorner(badgeFrame, Theme.Radii.Small)
	Theme.addPadding(badgeFrame, 1, 6)
	badgeFrame.Parent = btn

	local badgeLabel = Instance.new("TextLabel")
	badgeLabel.Name = "Text"
	badgeLabel.BackgroundTransparency = 1
	badgeLabel.AutomaticSize = Enum.AutomaticSize.X
	badgeLabel.Size = UDim2.fromScale(0, 1)
	badgeLabel.Text = ""
	badgeLabel.TextColor3 = Theme.Colors.TextPrimary
	badgeLabel.Font = Theme.Fonts.Bold
	badgeLabel.TextSize = 10
	badgeLabel.Parent = badgeFrame

	local function getRestBg(): Color3
		return if isSelected then Theme.Colors.SurfaceElevated else Theme.Colors.SurfaceMuted
	end

	local function animBg(target: Color3)
		if hoverTween then
			hoverTween:Cancel()
		end
		local tw = TweenService:Create(btn, HOVER_TWEEN, { BackgroundColor3 = target })
		hoverTween = tw
		tw:Play()
	end

	btn.MouseEnter:Connect(function()
		if not isSelected then
			animBg(liftColor(Theme.Colors.SurfaceMuted, 0.07))
		end
	end)

	btn.MouseLeave:Connect(function()
		animBg(getRestBg())
	end)

	btn.Activated:Connect(options.onClick)

	local function setSelected(selected: boolean)
		isSelected = selected
		activeBar.Visible = selected
		btn.BackgroundColor3 = getRestBg()
		stroke.Color = if selected then Theme.Colors.Primary else Theme.Colors.Border
		stroke.Transparency = if selected then 0.1 else 0.65
		codeBox.BackgroundColor3 = if selected then Theme.Colors.Primary else Theme.Colors.SurfaceElevated
		if codeLabel then
			codeLabel.TextColor3 = if selected then Theme.Colors.TextPrimary else Theme.Colors.TextMuted
		end
		titleLabel.TextColor3 = if selected then Theme.Colors.TextPrimary else Theme.Colors.TextSecondary
		titleLabel.Font = if selected then Theme.Fonts.Bold else Theme.Fonts.SemiBold
	end

	local function setBadge(text: string?, bgColor: Color3?, textColor: Color3?)
		if not text or #text == 0 then
			badgeFrame.Visible = false
			return
		end
		badgeLabel.Text = text
		badgeFrame.BackgroundColor3 = bgColor or Theme.Colors.SurfaceElevated
		badgeLabel.TextColor3 = textColor or Theme.Colors.TextPrimary
		badgeFrame.Visible = true
	end

	return {
		button = btn,
		setSelected = setSelected,
		setBadge = setBadge,
	}
end

--- Creates a compact pill badge with customizable background and text colors.
function UiWidgets.createBadge(name: string, text: string, bgColor: Color3, textColor: Color3): (Frame, TextLabel)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = bgColor
	frame.BorderSizePixel = 0
	frame.AutomaticSize = Enum.AutomaticSize.X
	frame.Size = UDim2.fromOffset(0, 24)

	Theme.addCorner(frame, Theme.Radii.Small)
	Theme.addPadding(frame, 2, 9)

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

--- Creates a section surface card with optional title/subtitle, automotive icon, and consistent spacing.
function UiWidgets.createSectionCard(
	name: string,
	titleText: string?,
	layoutOrder: number?,
	subtitleText: string?,
	iconKind: AutoIcons.IconKind?,
	accentColor: Color3?
): (Frame, Frame)
	local card = Instance.new("Frame")
	card.Name = name
	card.BackgroundColor3 = Theme.Colors.Surface
	card.BorderSizePixel = 0
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.LayoutOrder = layoutOrder or 0

	Theme.addCorner(card, Theme.Radii.Medium)
	Theme.addStroke(card, Theme.Colors.Border, 1, 0.1)
	Theme.addMetallicGradient(card, 90)
	Theme.addPadding(card, 14, 16)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 10)
	layout.Parent = card

	if titleText and #titleText > 0 then
		local headBox = Instance.new("Frame")
		headBox.Name = "CardHeader"
		headBox.BackgroundTransparency = 1
		headBox.Size = UDim2.new(1, 0, 0, 0)
		headBox.AutomaticSize = Enum.AutomaticSize.Y
		headBox.LayoutOrder = 0
		headBox.Parent = card

		local headLayout = Instance.new("UIListLayout")
		headLayout.FillDirection = Enum.FillDirection.Vertical
		headLayout.SortOrder = Enum.SortOrder.LayoutOrder
		headLayout.Padding = UDim.new(0, 3)
		headLayout.Parent = headBox

		local titleRow = Instance.new("Frame")
		titleRow.Name = "TitleRow"
		titleRow.BackgroundTransparency = 1
		titleRow.Size = UDim2.new(1, 0, 0, 22)
		titleRow.LayoutOrder = 1
		titleRow.Parent = headBox

		local titleOffset = 0
		if iconKind then
			local icon = AutoIcons.create(iconKind, 20, accentColor or Theme.Colors.Info)
			icon.Position = UDim2.fromOffset(0, 1)
			icon.Parent = titleRow
			titleOffset = 28
		end

		local title = Instance.new("TextLabel")
		title.Name = "CardTitle"
		title.BackgroundTransparency = 1
		title.Position = UDim2.fromOffset(titleOffset, 0)
		title.Size = UDim2.new(1, -titleOffset, 1, 0)
		title.Text = titleText
		title.TextColor3 = Theme.Colors.TextPrimary
		title.Font = Theme.Fonts.Bold
		title.TextSize = 15
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.Parent = titleRow

		if subtitleText and #subtitleText > 0 then
			local sub = Instance.new("TextLabel")
			sub.Name = "CardSubtitle"
			sub.BackgroundTransparency = 1
			sub.Size = UDim2.new(1, 0, 0, 0)
			sub.AutomaticSize = Enum.AutomaticSize.Y
			sub.TextWrapped = true
			sub.Text = subtitleText
			sub.TextColor3 = Theme.Colors.TextMuted
			sub.Font = Theme.Fonts.Regular
			sub.TextSize = 11
			sub.TextXAlignment = Enum.TextXAlignment.Left
			sub.LayoutOrder = 2
			sub.Parent = headBox
		end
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

--- Creates a concise KPI metric tile with left accent indicator and optional automotive icon.
function UiWidgets.createStatTile(
	name: string,
	titleText: string,
	accentColor: Color3?,
	layoutOrder: number?,
	iconKind: AutoIcons.IconKind?
): StatTileHandle
	local resolvedAccent = accentColor or Theme.Colors.BorderLight

	local tile = Instance.new("Frame")
	tile.Name = name
	tile.BackgroundColor3 = Theme.Colors.SurfaceElevated
	tile.BorderSizePixel = 0
	tile.Size = UDim2.fromOffset(180, 78)
	tile.LayoutOrder = layoutOrder or 0

	Theme.addCorner(tile, Theme.Radii.Small)
	Theme.addStroke(tile, Theme.Colors.Border, 1, 0.1)
	Theme.addMetallicGradient(tile, 90)

	local accentBar = Instance.new("Frame")
	accentBar.Name = "AccentStripe"
	accentBar.Size = UDim2.new(0, 3, 1, -14)
	accentBar.Position = UDim2.fromOffset(6, 7)
	accentBar.BackgroundColor3 = resolvedAccent
	accentBar.BorderSizePixel = 0
	Theme.addCorner(accentBar, Theme.Radii.Pill)
	accentBar.Parent = tile

	if iconKind then
		local icon = AutoIcons.create(iconKind, 22, resolvedAccent)
		icon.AnchorPoint = Vector2.new(1, 0)
		icon.Position = UDim2.new(1, -10, 0, 8)
		icon.Parent = tile
	end

	local inner = Instance.new("Frame")
	inner.Name = "Content"
	inner.BackgroundTransparency = 1
	inner.Position = UDim2.fromOffset(16, 8)
	inner.Size = UDim2.new(1, -24, 1, -16)
	inner.Parent = tile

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
	title.Parent = inner

	local val = Instance.new("TextLabel")
	val.Name = "Value"
	val.BackgroundTransparency = 1
	val.Position = UDim2.fromOffset(0, 18)
	val.Size = UDim2.new(1, 0, 0, 24)
	val.Text = "—"
	val.TextColor3 = Theme.Colors.TextPrimary
	val.Font = Theme.Fonts.Bold
	val.TextSize = 17
	val.TextXAlignment = Enum.TextXAlignment.Left
	val.TextTruncate = Enum.TextTruncate.AtEnd
	val.Parent = inner

	local sub = Instance.new("TextLabel")
	sub.Name = "Sub"
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromOffset(0, 44)
	sub.Size = UDim2.new(1, 0, 0, 14)
	sub.Text = ""
	sub.TextColor3 = Theme.Colors.TextSecondary
	sub.Font = Theme.Fonts.Regular
	sub.TextSize = 10
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextTruncate = Enum.TextTruncate.AtEnd
	sub.Parent = inner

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
	track.BackgroundColor3 = Theme.Colors.Background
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
