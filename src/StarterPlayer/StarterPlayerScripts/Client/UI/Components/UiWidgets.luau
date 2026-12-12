--!strict
--[[
	UiWidgets: Polished reusable UI components for Autonomer-Pro following
	UI/UX Pro Max design discipline: smooth non-jittering hover/press transitions,
	4/8px spacing rhythm, structured card headers, accented KPI tiles, and nav items.
]]

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local AutoIcons = require(script.Parent:WaitForChild("AutoIcons") :: ModuleScript)
local UiIcons = require(script.Parent:WaitForChild("UiIcons") :: ModuleScript)

export type ButtonHandle = {
	button: TextButton,
	label: TextLabel,
	stroke: UIStroke,
	setStyle: (text: string, bgColor: Color3, textColor: Color3?, borderColor: Color3?, enabled: boolean?) -> (),
	setEnabled: (enabled: boolean) -> (),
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

local HOVER_TWEEN = TweenInfo.new(Theme.Motion.Fast, Theme.Motion.Ease, Theme.Motion.Direction)
local PRESS_TWEEN = TweenInfo.new(Theme.Motion.Press, Theme.Motion.Ease, Theme.Motion.Direction)

local UiWidgets = {}

local function liftColor(color: Color3, amount: number): Color3
	return color:Lerp(Color3.fromRGB(255, 255, 255), amount)
end

local function pressColor(color: Color3, amount: number): Color3
	return color:Lerp(Color3.fromRGB(0, 0, 0), amount)
end

--- Creates a tactile ГСК-Тюнинг 3D-lip button with smooth TweenService hover/press
--- feedback (Scale 0.96 over 0.12s Quad Out) and zero layout shift.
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
	uiIconKey: string?,
	iconColor: Color3?,
	iconSize: number?,
	tileLayout: boolean?,
	cornerRadius: UDim?,
}): ButtonHandle
	local restBg = options.bgColor or Theme.Colors.Primary
	local restBorder = options.borderColor or Theme.Colors.BorderLight
	local cornerRadius = options.cornerRadius or Theme.Radii.Medium
	local isInteractable = true
	local activeColorTween: Tween? = nil
	local activeScaleTween: Tween? = nil
	local activeFaceTween: Tween? = nil

	local btn = Instance.new("TextButton")
	btn.Name = options.name
	btn.Size = options.size or UDim2.new(1, 0, 0, 44)
	btn.BackgroundTransparency = 1
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	btn.Interactable = true
	btn.LayoutOrder = options.layoutOrder or 0

	local visualBody = Instance.new("Frame")
	visualBody.Name = "VisualBody"
	visualBody.AnchorPoint = Vector2.new(0.5, 0.5)
	visualBody.Position = UDim2.fromScale(0.5, 0.5)
	visualBody.Size = UDim2.fromScale(1, 1)
	visualBody.BackgroundTransparency = 1
	visualBody.BorderSizePixel = 0
	visualBody.ZIndex = 1
	visualBody.Parent = btn

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 1
	uiScale.Parent = visualBody

	local bottomLip = Instance.new("Frame")
	bottomLip.Name = "BottomLip"
	bottomLip.AnchorPoint = Vector2.new(0, 1)
	bottomLip.Position = UDim2.fromScale(0, 1)
	bottomLip.Size = UDim2.new(1, 0, 0.56, 0)
	bottomLip.BackgroundColor3 = Theme.darkenColor(restBg, 0.25)
	bottomLip.BorderSizePixel = 0
	bottomLip.Visible = false
	bottomLip.ZIndex = 1
	Theme.addCorner(bottomLip, cornerRadius)
	bottomLip.Parent = visualBody

	local face = Instance.new("Frame")
	face.Name = "Face"
	face.Size = UDim2.fromScale(1, 1)
	face.Position = UDim2.fromOffset(0, 0)
	face.BackgroundColor3 = restBg
	face.BorderSizePixel = 0
	face.ClipsDescendants = true
	face.ZIndex = 2
	Theme.addCorner(face, cornerRadius)
	local stroke = Theme.addStroke(face, restBorder, 1.5, 0.15)
	face.Parent = visualBody
	local shade=Instance.new("UIGradient")
	shade.Rotation=90
	shade.Color=ColorSequence.new(Theme.Colors.TextPrimary,Color3.fromHex("E6EBF3"))
	shade.Parent=face

	local resolvedTextColor = Theme.readableTextColor(restBg, options.textColor)
	local hasIcon = (options.uiIconKey ~= nil and options.uiIconKey ~= "") or options.iconKind ~= nil
	local isTile = options.tileLayout == true
	local emptyText = options.text == ""
	local icoPx = options.iconSize or (if isTile then 44 else 26)
	local iconObj: GuiObject? = nil
	if options.uiIconKey and options.uiIconKey ~= "" then
		iconObj = UiIcons.create(options.uiIconKey, icoPx, options.iconColor)
	elseif options.iconKind then
		iconObj = AutoIcons.create(options.iconKind, icoPx, options.iconColor or resolvedTextColor)
	end
	if iconObj then
		if emptyText then
			iconObj.AnchorPoint = Vector2.new(0.5, 0.5)
			iconObj.Position = UDim2.fromScale(0.5, 0.5)
		elseif isTile then
			iconObj.AnchorPoint = Vector2.new(0.5, 0)
			iconObj.Position = UDim2.new(0.5, 0, 0, 6)
		else
			iconObj.AnchorPoint = Vector2.new(0, 0.5)
			iconObj.Position = UDim2.new(0, 10, 0.5, 0)
		end
		iconObj.ZIndex = 3
		iconObj.Parent = face
	end

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	if emptyText then
		label.Position = UDim2.fromOffset(6,0)
		label.Size = UDim2.new(1,-12,1,0)
		label.Visible = false
	elseif isTile and hasIcon then
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -2)
		label.Size = UDim2.new(1, -8, 0, 22)
	elseif hasIcon then
		local leftPad = icoPx + 14
		label.Position = UDim2.fromOffset(leftPad, 0)
		label.Size = UDim2.new(1, -(leftPad + 8), 1, 0)
	else
		label.Position = UDim2.fromOffset(8, 0)
		label.Size = UDim2.new(1, -16, 1, 0)
	end
	label.Font = Theme.Fonts.Bold
	label.TextSize = options.textSize or Theme.Type.Action
	label.TextScaled=true
	local cap=Instance.new("UITextSizeConstraint",label)
	cap.MaxTextSize=label.TextSize
	cap.MinTextSize=10
	label.Text = options.text
	label.TextColor3 = resolvedTextColor
	label.TextWrapped=false
	label.ZIndex = 3
	label.Parent = face

	local function animateBg(target: Color3)
		if activeColorTween then
			activeColorTween:Cancel()
		end
		local tween = TweenService:Create(face, HOVER_TWEEN, { BackgroundColor3 = target })
		activeColorTween = tween
		tween:Play()
	end

	local function animatePress(pressed: boolean)
		if activeScaleTween then
			activeScaleTween:Cancel()
		end
		if activeFaceTween then
			activeFaceTween:Cancel()
		end
		local targetScale = if pressed then 0.96 else 1
		local targetPos = if pressed then UDim2.fromOffset(0, 2) else UDim2.fromOffset(0, 0)

		local scaleTw = TweenService:Create(uiScale, PRESS_TWEEN, { Scale = targetScale })
		local faceTw = TweenService:Create(face, PRESS_TWEEN, { Position = targetPos })
		activeScaleTween = scaleTw
		activeFaceTween = faceTw
		scaleTw:Play()
		faceTw:Play()
	end

	btn.MouseEnter:Connect(function()
		if isInteractable then
			animateBg(liftColor(restBg, 0.12))
			stroke.Transparency = 0
		end
	end)

	btn.MouseLeave:Connect(function()
		animateBg(restBg)
		animatePress(false)
		stroke.Transparency = if isInteractable then 0.18 else 0.45
	end)

	btn.MouseButton1Down:Connect(function()
		if isInteractable then
			animateBg(pressColor(restBg, 0.14))
			animatePress(true)
		end
	end)

	btn.MouseButton1Up:Connect(function()
		if isInteractable then
			animateBg(liftColor(restBg, 0.10))
			animatePress(false)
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
		if activeColorTween then
			activeColorTween:Cancel()
			activeColorTween = nil
		end
		if activeScaleTween then
			activeScaleTween:Cancel()
			activeScaleTween = nil
		end
		if activeFaceTween then
			activeFaceTween:Cancel()
			activeFaceTween = nil
		end
		uiScale.Scale = 1
		face.Position = UDim2.fromOffset(0, 0)
		label.Text = text
		label.Visible = text ~= ""
		face.BackgroundColor3 = restBg
		bottomLip.BackgroundColor3 = Theme.darkenColor(restBg, 0.34)
		label.TextColor3 = Theme.readableTextColor(restBg, textColor)
		btn.Active = isInteractable
		btn.Interactable = isInteractable
		stroke.Color = restBorder
		stroke.Transparency = if isInteractable then 0.1 else 0.45
	end

	local function setEnabled(enabled: boolean)
		isInteractable = enabled
		btn.Active = enabled
		btn.Interactable = enabled
		stroke.Transparency = if enabled then 0.1 else 0.45
	end

	return {
		button = btn,
		label = label,
		stroke = stroke,
		setStyle = setStyle,
		setEnabled = setEnabled,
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
	frame.Size = UDim2.fromOffset(0, 28)

	Theme.addCorner(frame, Theme.Radii.Small)
	Theme.addPadding(frame, 2, 10)

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Label"
	lbl.BackgroundTransparency = 1
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.fromScale(0, 1)
	lbl.Text = text
	lbl.TextColor3 = textColor
	lbl.Font = Theme.Fonts.Bold
	lbl.TextSize = 14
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
	Theme.addStroke(card, Theme.Colors.Border, 1.5, 0.15)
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
		titleRow.Size = UDim2.new(1, 0, 0, 34)
		titleRow.LayoutOrder = 1
		titleRow.Parent = headBox

		local titleOffset = 0
		if iconKind then
			local icon = AutoIcons.create(iconKind, 32, accentColor or Theme.Colors.Info)
			icon.Position = UDim2.fromOffset(0, 1)
			icon.Parent = titleRow
			titleOffset = 40
		end

		local title = Instance.new("TextLabel")
		title.Name = "CardTitle"
		title.BackgroundTransparency = 1
		title.Position = UDim2.fromOffset(titleOffset, 0)
		title.Size = UDim2.new(1, -titleOffset, 1, 0)
		title.Text = titleText
		title.TextColor3 = Theme.Colors.TextPrimary
		title.Font = Theme.Fonts.Bold
		title.TextScaled=true
		local titleCap=Instance.new("UITextSizeConstraint",title)
		titleCap.MaxTextSize=Theme.Type.Heading
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.Parent = titleRow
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
