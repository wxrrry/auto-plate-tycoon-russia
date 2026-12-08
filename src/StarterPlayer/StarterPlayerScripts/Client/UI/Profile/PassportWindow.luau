--!strict
--[[
	PassportWindow: Russian internal passport ("Паспорт гражданина РФ / ГСК")
	styled Player Profile modal with authentic two-page booklet spreads and
	interactive curled page corners to flip between Page 1 (identity, level,
	balance) and Page 2 (account & collection statistics).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")
local TypesFolder = Shared:WaitForChild("Types")

local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local LevelConfig = require(ConfigFolder:WaitForChild("LevelConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)

local UIRoot = script.Parent.Parent
local Theme = require(UIRoot:WaitForChild("Theme") :: ModuleScript)

export type ProfileSnapshot = GameTypes.ProfileSnapshot
export type PlateRecord = GameTypes.PlateRecord

export type PassportCallbacks = {
	onCloseRequested: () -> (),
}

local COVER_WIDTH = 780
local COVER_HEIGHT = 496

local COLORS = {
	LeatherTop = Color3.fromRGB(116, 22, 36),
	LeatherBottom = Color3.fromRGB(72, 12, 22),
	GoldTrim = Color3.fromRGB(204, 166, 92),
	PaperLight = Color3.fromRGB(246, 240, 226),
	PaperDark = Color3.fromRGB(233, 223, 200),
	PaperUnder = Color3.fromRGB(202, 189, 160),
	PaperFoldHi = Color3.fromRGB(255, 252, 244),
	PaperFoldLo = Color3.fromRGB(232, 221, 196),
	InkDark = Color3.fromRGB(24, 27, 34),
	InkLabel = Color3.fromRGB(92, 77, 60),
	InkRed = Color3.fromRGB(178, 28, 38),
	InkMoney = Color3.fromRGB(16, 98, 48),
	InkSpent = Color3.fromRGB(142, 32, 43),
	StampCrimson = Color3.fromRGB(158, 28, 46),
	StampBlue = Color3.fromRGB(32, 68, 138),
	Line = Color3.fromRGB(146, 130, 106),
	Guilloche = Color3.fromRGB(168, 138, 112),
	MrzBg = Color3.fromRGB(228, 219, 198),
	PhotoBg = Color3.fromRGB(220, 227, 236),
}

local RARITY_RANK: { [string]: number } = {
	Common = 1,
	Uncommon = 2,
	Rare = 3,
	Epic = 4,
	Legendary = 5,
	Mythic = 6,
}

local OPEN_TWEEN = TweenInfo.new(Theme.Motion.Standard, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CLOSE_TWEEN = TweenInfo.new(Theme.Motion.Fast, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local FLIP_OUT_TWEEN = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local FLIP_IN_TWEEN = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local CURL_HOVER_TWEEN = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local PassportWindow = {}

local screenGui: ScreenGui? = nil
local backdrop: TextButton? = nil
local coverGroup: CanvasGroup? = nil
local shellScale: UIScale? = nil
local spreadHost: CanvasGroup? = nil
local spreadScale: UIScale? = nil
local spreadOne: Frame? = nil
local spreadTwo: Frame? = nil

local callbacks: PassportCallbacks? = nil
local isVisibleState = false
local activePage = 1
local isFlipping = false
local unbindViewport: (() -> ())? = nil
local cachedSnapshot: ProfileSnapshot? = nil
local cachedGarageNumber: string? = nil

-- Dynamic Page 1 refs
local serialLabels: { TextLabel } = {}
local issueDateLabel: TextLabel? = nil
local signatureLabel: TextLabel? = nil
local photoImage: ImageLabel? = nil
local photoFallbackLabel: TextLabel? = nil
local displayNameLabel: TextLabel? = nil
local usernameLabel: TextLabel? = nil
local levelValueLabel: TextLabel? = nil
local rankBadgeLabel: TextLabel? = nil
local xpDetailLabel: TextLabel? = nil
local xpFillFrame: Frame? = nil
local balanceLabel: TextLabel? = nil
local boxLabel: TextLabel? = nil
local mrzLineOne: TextLabel? = nil
local mrzLineTwo: TextLabel? = nil

-- Dynamic Page 2 refs
local regStampDateLabel: TextLabel? = nil
local statRolledLabel: TextLabel? = nil
local statSoldLabel: TextLabel? = nil
local statEarnedLabel: TextLabel? = nil
local statSpentLabel: TextLabel? = nil
local statBalanceLabel: TextLabel? = nil
local statRegDateLabel: TextLabel? = nil
local colGarageLabel: TextLabel? = nil
local colVaultLabel: TextLabel? = nil
local colTotalLabel: TextLabel? = nil
local colBestPlateLabel: TextLabel? = nil
local colUpgradesLabel: TextLabel? = nil
local colPerksLabel: TextLabel? = nil

local function formatDateDDMMYYYY(unixTimestamp: number?): string
	if typeof(unixTimestamp) ~= "number" or unixTimestamp <= 0 then
		return "01.01.2026"
	end
	local d = os.date("!*t", unixTimestamp + 3 * 3600) :: { day: number, month: number, year: number }
	return string.format("%02d.%02d.%04d", d.day, d.month, d.year)
end

local function formatPassportSerial(userId: number): string
	local num = math.abs(math.floor(userId)) % 1_000_000
	if num == 0 then
		num = 777001
	end
	return string.format("77 26  %06d", num)
end

local function getRankTitleForLevel(level: number): string
	local title = "Новичок ГСК"
	for _, milestone in LevelConfig.MILESTONES do
		if level >= milestone.level then
			title = milestone.title
		end
	end
	return title
end

local function formatLevelPerksLine(level: number): string
	local bonuses = LevelConfig.getBonusesForLevel(level)
	local parts: { string } = {}
	if bonuses.sellBonus > 0 then
		table.insert(parts, `+{math.round(bonuses.sellBonus * 100)}% продажа`)
	end
	if bonuses.luckBonus > 0 then
		table.insert(parts, string.format("+%.1f%% удача", bonuses.luckBonus * 100))
	end
	if bonuses.rollDiscount > 0 then
		table.insert(parts, `-{math.round(bonuses.rollDiscount * 100)}% крутка`)
	end
	if bonuses.wallIncomeBonus > 0 then
		table.insert(parts, `+{math.round(bonuses.wallIncomeBonus * 100)}% стена`)
	end
	if #parts == 0 then
		return "Откроются с 5 уровня"
	end
	return table.concat(parts, " · ")
end

local function sanitizeMrzToken(raw: string, maxLen: number): string
	local upper = string.upper(raw)
	local ascii = string.gsub(upper, "[^A-Z0-9]", "<")
	if #ascii > maxLen then
		ascii = string.sub(ascii, 1, maxLen)
	end
	while #ascii < maxLen do
		ascii ..= "<"
	end
	return ascii
end

local function getPaperReadableRarityColor(rarity: string): Color3
	local base = Theme.getRarityColor(rarity)
	if COLORS.PaperLight:GetContrastRatio(base) >= 4.8 then
		return base
	end
	for step = 1, 16 do
		local darkened = base:Lerp(COLORS.InkDark, step / 16)
		if COLORS.PaperLight:GetContrastRatio(darkened) >= 4.8 then
			return darkened
		end
	end
	return COLORS.InkDark
end

local function computePlateRankScore(plate: PlateRecord): number
	local rank = RARITY_RANK[plate.rarity] or 1
	local variance = if typeof(plate.priceVariance) == "number"
		then plate.priceVariance
		else EconomyConfig.getDeterministicVariance(plate.id)
	local est = EconomyConfig.getPlateSellPriceForPlate(
		plate.rarity,
		plate.letters,
		plate.digits,
		plate.region,
		variance,
		0,
		false,
		0
	) or 0
	return rank * 10_000_000 + est
end

local function findBestPlateAcrossAccount(snapshot: ProfileSnapshot): PlateRecord?
	local best: PlateRecord? = nil
	local bestScore = -1

	for _, plate in snapshot.plates do
		local score = computePlateRankScore(plate)
		if score > bestScore then
			bestScore = score
			best = plate
		end
	end

	if snapshot.basementCrates then
		for _, crate in snapshot.basementCrates do
			if crate and crate.plates then
				for _, plate in crate.plates do
					local score = computePlateRankScore(plate)
					if score > bestScore then
						bestScore = score
						best = plate
					end
				end
			end
		end
	end

	return best
end

local function updateResponsiveScale(vp: Vector2)
	if not shellScale then
		return
	end
	local availW = math.max(300, vp.X - 32)
	local availH = math.max(220, vp.Y - 32)
	local factor = math.min(availW / COVER_WIDTH, availH / COVER_HEIGHT)
	shellScale.Scale = math.clamp(factor, 0.42, 1.05)
end

local function addPageHeader(pageFrame: Frame, headingText: string): TextLabel
	local head = Instance.new("TextLabel")
	head.Name = "PageHeading"
	head.BackgroundTransparency = 1
	head.Position = UDim2.fromOffset(0, 0)
	head.Size = UDim2.new(1, 0, 0, 20)
	head.Font = Theme.Fonts.Bold
	head.Text = headingText
	head.TextColor3 = COLORS.InkDark
	head.TextSize = 13
	head.TextTruncate = Enum.TextTruncate.AtEnd
	head.ZIndex = 4
	head.Parent = pageFrame

	local rule = Instance.new("Frame")
	rule.Name = "HeaderRule"
	rule.Position = UDim2.fromOffset(0, 22)
	rule.Size = UDim2.new(1, 0, 0, 2)
	rule.BackgroundColor3 = COLORS.GoldTrim
	rule.BorderSizePixel = 0
	rule.ZIndex = 4
	rule.Parent = pageFrame

	local serial = Instance.new("TextLabel")
	serial.Name = "SerialLabel"
	serial.BackgroundTransparency = 1
	serial.Position = UDim2.fromOffset(0, 26)
	serial.Size = UDim2.new(1, 0, 0, 18)
	serial.Font = Theme.Fonts.Mono
	serial.Text = "77 26  000001"
	serial.TextColor3 = COLORS.InkRed
	serial.TextSize = 14
	serial.TextXAlignment = Enum.TextXAlignment.Center
	serial.ZIndex = 4
	serial.Parent = pageFrame
	table.insert(serialLabels, serial)

	return serial
end

local function createOfficialField(
	parent: Frame,
	yOffset: number,
	height: number,
	captionText: string,
	defaultValue: string,
	valueSize: number?,
	valueColor: Color3?
): TextLabel
	local box = Instance.new("Frame")
	box.BackgroundTransparency = 1
	box.Position = UDim2.fromOffset(0, yOffset)
	box.Size = UDim2.new(1, 0, 0, height)
	box.ZIndex = 4
	box.Parent = parent

	local cap = Instance.new("TextLabel")
	cap.BackgroundTransparency = 1
	cap.Position = UDim2.fromOffset(0, 0)
	cap.Size = UDim2.new(1, 0, 0, 13)
	cap.Font = Theme.Fonts.SemiBold
	cap.Text = captionText
	cap.TextColor3 = COLORS.InkLabel
	cap.TextSize = 10
	cap.TextXAlignment = Enum.TextXAlignment.Left
	cap.TextTruncate = Enum.TextTruncate.AtEnd
	cap.ZIndex = 4
	cap.Parent = box

	local val = Instance.new("TextLabel")
	val.BackgroundTransparency = 1
	val.Position = UDim2.fromOffset(0, 14)
	val.Size = UDim2.new(1, 0, 0, math.max(18, height - 18))
	val.Font = Theme.Fonts.Bold
	val.Text = defaultValue
	val.TextColor3 = valueColor or COLORS.InkDark
	val.TextSize = valueSize or 14
	val.TextXAlignment = Enum.TextXAlignment.Left
	val.TextTruncate = Enum.TextTruncate.AtEnd
	val.ZIndex = 4
	val.Parent = box

	local underline = Instance.new("Frame")
	underline.AnchorPoint = Vector2.new(0, 1)
	underline.Position = UDim2.fromScale(0, 1)
	underline.Size = UDim2.new(1, 0, 0, 1)
	underline.BackgroundColor3 = COLORS.Line
	underline.BackgroundTransparency = 0.45
	underline.BorderSizePixel = 0
	underline.ZIndex = 4
	underline.Parent = box

	return val
end

local function createCurledCornerButton(
	parent: Instance,
	side: "Right" | "Left",
	hintText: string,
	onClick: () -> ()
): TextButton
	local isRight = (side == "Right")

	local btn = Instance.new("TextButton")
	btn.Name = if isRight then "NextPageCurlBtn" else "PrevPageCurlBtn"
	btn.AnchorPoint = Vector2.new(if isRight then 1 else 0, 1)
	btn.Position = UDim2.fromScale(if isRight then 1 else 0, 1)
	btn.Size = UDim2.fromOffset(172, 76)
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.ZIndex = 15
	btn.Parent = parent

	-- Animated square curl container locked right on the page corner
	local curlBox = Instance.new("Frame")
	curlBox.Name = "CurlCornerBox"
	curlBox.AnchorPoint = Vector2.new(if isRight then 1 else 0, 1)
	curlBox.Position = UDim2.fromScale(if isRight then 1 else 0, 1)
	curlBox.Size = UDim2.fromOffset(56, 56)
	curlBox.BackgroundTransparency = 1
	curlBox.ClipsDescendants = true
	curlBox.ZIndex = 16
	curlBox.Parent = btn

	-- Revealed sheet underneath the lifted corner
	local underDiamond = Instance.new("Frame")
	underDiamond.Name = "UnderSheetTriangle"
	underDiamond.AnchorPoint = Vector2.new(0.5, 0.5)
	underDiamond.Position = UDim2.fromScale(if isRight then 1 else 0, 1)
	underDiamond.Size = UDim2.fromScale(1.415, 1.415)
	underDiamond.Rotation = 45
	underDiamond.BackgroundColor3 = COLORS.PaperUnder
	underDiamond.BorderSizePixel = 0
	underDiamond.ZIndex = 16
	underDiamond.Parent = curlBox

	-- Subtle dark underside edge against burgundy leather
	local leatherRim = Instance.new("Frame")
	leatherRim.Name = "InnerLeatherPeek"
	leatherRim.AnchorPoint = Vector2.new(if isRight then 1 else 0, 1)
	leatherRim.Position = UDim2.fromScale(if isRight then 1 else 0, 1)
	leatherRim.Size = UDim2.fromOffset(16, 16)
	leatherRim.BackgroundColor3 = COLORS.LeatherBottom
	leatherRim.BorderSizePixel = 0
	leatherRim.ZIndex = 17
	Theme.addCorner(leatherRim, UDim.new(0, 4))
	leatherRim.Parent = curlBox

	-- Lifted folded cream flap
	local flapDiamond = Instance.new("Frame")
	flapDiamond.Name = "FoldedFlapTriangle"
	flapDiamond.AnchorPoint = Vector2.new(0.5, 0.5)
	flapDiamond.Position = UDim2.fromScale(if isRight then 0 else 1, 0)
	flapDiamond.Size = UDim2.fromScale(1.415, 1.415)
	flapDiamond.Rotation = 45
	flapDiamond.BackgroundColor3 = Color3.new(1, 1, 1)
	flapDiamond.BorderSizePixel = 0
	flapDiamond.ZIndex = 18
	flapDiamond.Parent = curlBox

	local flapGrad = Instance.new("UIGradient")
	flapGrad.Rotation = if isRight then 45 else -45
	flapGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLORS.PaperFoldHi),
		ColorSequenceKeypoint.new(0.65, COLORS.PaperLight),
		ColorSequenceKeypoint.new(1, COLORS.PaperFoldLo),
	})
	flapGrad.Parent = flapDiamond

	-- Diagonal crease highlight + drop shadow line
	local creaseShadow = Instance.new("Frame")
	creaseShadow.Name = "CreaseShadow"
	creaseShadow.AnchorPoint = Vector2.new(0.5, 0.5)
	creaseShadow.Position = UDim2.fromScale(0.5, 0.5)
	creaseShadow.Size = UDim2.new(1.5, 0, 0, 4)
	creaseShadow.Rotation = if isRight then -45 else 45
	creaseShadow.BackgroundColor3 = Color3.fromRGB(58, 44, 30)
	creaseShadow.BackgroundTransparency = 0.72
	creaseShadow.BorderSizePixel = 0
	creaseShadow.ZIndex = 19
	creaseShadow.Parent = curlBox

	-- Tactile hint pill seated right next to the curled corner
	local hintChip = Instance.new("Frame")
	hintChip.Name = "CurlHintChip"
	hintChip.AnchorPoint = Vector2.new(if isRight then 1 else 0, 1)
	hintChip.Position = if isRight then UDim2.new(1, -64, 1, -10) else UDim2.new(0, 64, 1, -10)
	hintChip.Size = UDim2.fromOffset(96, 24)
	hintChip.BackgroundColor3 = COLORS.LeatherTop
	hintChip.BorderSizePixel = 0
	hintChip.ZIndex = 17
	Theme.addCorner(hintChip, Theme.Radii.Pill)
	Theme.addStroke(hintChip, COLORS.GoldTrim, 1, 0.25)
	hintChip.Parent = btn

	local hintLbl = Instance.new("TextLabel")
	hintLbl.BackgroundTransparency = 1
	hintLbl.Size = UDim2.fromScale(1, 1)
	hintLbl.Font = Theme.Fonts.Bold
	hintLbl.Text = hintText
	hintLbl.TextColor3 = COLORS.PaperLight
	hintLbl.TextSize = 11
	hintLbl.ZIndex = 18
	hintLbl.Parent = hintChip

	local activeHoverTween: Tween? = nil
	btn.MouseEnter:Connect(function()
		if activeHoverTween then
			activeHoverTween:Cancel()
		end
		activeHoverTween = TweenService:Create(curlBox, CURL_HOVER_TWEEN, { Size = UDim2.fromOffset(72, 72) })
		if activeHoverTween then
			activeHoverTween:Play()
		end
		hintChip.BackgroundColor3 = COLORS.InkRed
	end)
	btn.MouseLeave:Connect(function()
		if activeHoverTween then
			activeHoverTween:Cancel()
		end
		activeHoverTween = TweenService:Create(curlBox, CURL_HOVER_TWEEN, { Size = UDim2.fromOffset(56, 56) })
		if activeHoverTween then
			activeHoverTween:Play()
		end
		hintChip.BackgroundColor3 = COLORS.LeatherTop
	end)
	btn.Activated:Connect(onClick)

	return btn
end

local function applyPageVisibilityImmediate(pageIndex: number)
	activePage = pageIndex
	if spreadOne then
		spreadOne.Visible = (activePage == 1)
	end
	if spreadTwo then
		spreadTwo.Visible = (activePage == 2)
	end
end

local function flipToPage(targetPage: number)
	if isFlipping or targetPage == activePage or not spreadHost or not spreadScale then
		return
	end
	isFlipping = true

	local twOut = TweenService:Create(spreadHost, FLIP_OUT_TWEEN, { GroupTransparency = 0.85 })
	local scOut = TweenService:Create(spreadScale, FLIP_OUT_TWEEN, { Scale = 0.94 })
	twOut:Play()
	scOut:Play()

	twOut.Completed:Once(function()
		applyPageVisibilityImmediate(targetPage)
		local twIn = TweenService:Create(spreadHost, FLIP_IN_TWEEN, { GroupTransparency = 0 })
		local scIn = TweenService:Create(spreadScale, FLIP_IN_TWEEN, { Scale = 1.0 })
		twIn:Play()
		scIn:Play()
		twIn.Completed:Once(function()
			isFlipping = false
		end)
	end)
end

--- Builds the Russian Passport modal ScreenGui lazily in LocalPlayer.PlayerGui.
function PassportWindow.mount(cbs: PassportCallbacks)
	callbacks = cbs
	if screenGui then
		return
	end

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "PassportProfileGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 24
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false

	local bg = Instance.new("TextButton")
	bg.Name = "Backdrop"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.new(0, 0, 0)
	bg.BackgroundTransparency = 0.44
	bg.BorderSizePixel = 0
	bg.Text = ""
	bg.AutoButtonColor = false
	bg.Parent = gui
	bg.Activated:Connect(function()
		if callbacks then
			callbacks.onCloseRequested()
		end
	end)

	local cover = Instance.new("CanvasGroup")
	cover.Name = "PassportCover"
	cover.AnchorPoint = Vector2.new(0.5, 0.5)
	cover.Position = UDim2.fromScale(0.5, 0.5)
	cover.Size = UDim2.fromOffset(COVER_WIDTH, COVER_HEIGHT)
	cover.BackgroundColor3 = Color3.new(1, 1, 1)
	cover.BorderSizePixel = 0
	cover.GroupTransparency = 0
	cover.ZIndex = 2
	cover.Parent = gui

	local coverScale = Instance.new("UIScale")
	coverScale.Parent = cover
	shellScale = coverScale

	local coverGrad = Instance.new("UIGradient")
	coverGrad.Rotation = 90
	coverGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLORS.LeatherTop),
		ColorSequenceKeypoint.new(1, COLORS.LeatherBottom),
	})
	coverGrad.Parent = cover

	Theme.addCorner(cover, UDim.new(0, 14))
	Theme.addStroke(cover, COLORS.GoldTrim, 1.8, 0.15)
	Theme.addShadow(cover, 0.42)

	-- Absorb clicks inside the cover so clicking non-button areas doesn't close the backdrop
	local innerBlocker = Instance.new("TextButton")
	innerBlocker.Name = "CoverHitAbsorber"
	innerBlocker.Size = UDim2.fromScale(1, 1)
	innerBlocker.BackgroundTransparency = 1
	innerBlocker.Text = ""
	innerBlocker.AutoButtonColor = false
	innerBlocker.ZIndex = 2
	innerBlocker.Parent = cover

	-- Top-right Close ("X") button on cover bezel
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "ClosePassportBtn"
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -6, 0, 6)
	closeBtn.Size = UDim2.fromOffset(30, 30)
	closeBtn.BackgroundColor3 = COLORS.LeatherBottom
	closeBtn.BorderSizePixel = 0
	closeBtn.Font = Theme.Fonts.Bold
	closeBtn.Text = "X"
	closeBtn.TextColor3 = COLORS.PaperLight
	closeBtn.TextSize = 14
	closeBtn.AutoButtonColor = false
	closeBtn.ZIndex = 30
	Theme.addCorner(closeBtn, Theme.Radii.Pill)
	Theme.addStroke(closeBtn, COLORS.GoldTrim, 1.4, 0.15)
	closeBtn.MouseEnter:Connect(function()
		closeBtn.BackgroundColor3 = COLORS.InkRed
	end)
	closeBtn.MouseLeave:Connect(function()
		closeBtn.BackgroundColor3 = COLORS.LeatherBottom
	end)
	closeBtn.Activated:Connect(function()
		if callbacks then
			callbacks.onCloseRequested()
		end
	end)
	closeBtn.Parent = cover

	-- Cream parchment booklet container
	local booklet = Instance.new("Frame")
	booklet.Name = "ParchmentBooklet"
	booklet.Position = UDim2.fromOffset(10, 10)
	booklet.Size = UDim2.new(1, -20, 1, -20)
	booklet.BackgroundColor3 = Color3.new(1, 1, 1)
	booklet.BorderSizePixel = 0
	booklet.ClipsDescendants = true
	booklet.ZIndex = 3
	Theme.addCorner(booklet, UDim.new(0, 8))
	Theme.addStroke(booklet, COLORS.Line, 1, 0.25)
	booklet.Parent = cover

	local paperGrad = Instance.new("UIGradient")
	paperGrad.Rotation = 16
	paperGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLORS.PaperLight),
		ColorSequenceKeypoint.new(1, COLORS.PaperDark),
	})
	paperGrad.Parent = booklet

	-- Subtle guilloche horizontal tint lines
	for i = 1, 15 do
		local line = Instance.new("Frame")
		line.Name = `Guilloche_{i}`
		line.Position = UDim2.new(0, 0, i / 16, 0)
		line.Size = UDim2.new(1, 0, 0, 1)
		line.BackgroundColor3 = COLORS.Guilloche
		line.BackgroundTransparency = 0.89
		line.BorderSizePixel = 0
		line.ZIndex = 3
		line.Parent = booklet
	end

	-- Center book spine binding shadow + thread stitches
	local spine = Instance.new("Frame")
	spine.Name = "BindingSpine"
	spine.AnchorPoint = Vector2.new(0.5, 0)
	spine.Position = UDim2.fromScale(0.5, 0)
	spine.Size = UDim2.new(0, 26, 1, 0)
	spine.BackgroundColor3 = Color3.fromRGB(70, 52, 36)
	spine.BorderSizePixel = 0
	spine.ZIndex = 12
	spine.Parent = booklet

	local spineGrad = Instance.new("UIGradient")
	spineGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.45, 0.78),
		NumberSequenceKeypoint.new(0.5, 0.62),
		NumberSequenceKeypoint.new(0.55, 0.78),
		NumberSequenceKeypoint.new(1, 1),
	})
	spineGrad.Parent = spine

	for _, yScale in { 0.24, 0.50, 0.76 } do
		local stitch = Instance.new("Frame")
		stitch.Name = "Stitch"
		stitch.AnchorPoint = Vector2.new(0.5, 0.5)
		stitch.Position = UDim2.fromScale(0.5, yScale)
		stitch.Size = UDim2.fromOffset(2, 12)
		stitch.BackgroundColor3 = Color3.fromRGB(108, 90, 68)
		stitch.BackgroundTransparency = 0.35
		stitch.BorderSizePixel = 0
		stitch.ZIndex = 13
		stitch.Parent = spine
	end

	-- Animated Spread Host
	local sHost = Instance.new("CanvasGroup")
	sHost.Name = "SpreadHost"
	sHost.Size = UDim2.fromScale(1, 1)
	sHost.BackgroundTransparency = 1
	sHost.BorderSizePixel = 0
	sHost.ZIndex = 4
	sHost.Parent = booklet
	spreadHost = sHost

	local sScale = Instance.new("UIScale")
	sScale.Scale = 1
	sScale.Parent = sHost
	spreadScale = sScale

	table.clear(serialLabels)

	-- =========================================================================
	-- SPREAD 1 (Pages 2 & 3: Identity, Level, Balance)
	-- =========================================================================
	local sp1 = Instance.new("Frame")
	sp1.Name = "SpreadOne"
	sp1.Size = UDim2.fromScale(1, 1)
	sp1.BackgroundTransparency = 1
	sp1.Visible = true
	sp1.ZIndex = 4
	sp1.Parent = sHost
	spreadOne = sp1

	local p2 = Instance.new("Frame")
	p2.Name = "Page2_Left"
	p2.BackgroundTransparency = 1
	p2.Position = UDim2.fromOffset(18, 14)
	p2.Size = UDim2.fromOffset(338, 448)
	p2.ZIndex = 4
	p2.Parent = sp1

	addPageHeader(p2, "РОССИЙСКАЯ ФЕДЕРАЦИЯ")

	createOfficialField(p2, 52, 42, "Паспорт выдан", "ОТДЕЛОМ ГСК «АВТОНОМЕР-ПРО»", 12)

	local rowDates = Instance.new("Frame")
	rowDates.BackgroundTransparency = 1
	rowDates.Position = UDim2.fromOffset(0, 98)
	rowDates.Size = UDim2.new(1, 0, 0, 42)
	rowDates.ZIndex = 4
	rowDates.Parent = p2

	local leftDateWrap = Instance.new("Frame")
	leftDateWrap.BackgroundTransparency = 1
	leftDateWrap.Size = UDim2.new(0.48, 0, 1, 0)
	leftDateWrap.Parent = rowDates
	issueDateLabel = createOfficialField(leftDateWrap, 0, 42, "Дата выдачи", "01.01.2026", 13)

	local rightCodeWrap = Instance.new("Frame")
	rightCodeWrap.BackgroundTransparency = 1
	rightCodeWrap.Position = UDim2.fromScale(0.52, 0)
	rightCodeWrap.Size = UDim2.new(0.48, 0, 1, 0)
	rightCodeWrap.Parent = rowDates
	createOfficialField(rightCodeWrap, 0, 42, "Код подразделения", "770-077", 13)

	signatureLabel = createOfficialField(p2, 146, 40, "Личная подпись владельца", "/ Игрок /", 12, COLORS.StampBlue)

	-- 3x4 Passport Photo Frame
	local photoFrame = Instance.new("Frame")
	photoFrame.Name = "PassportPhotoFrame"
	photoFrame.Position = UDim2.fromOffset(10, 204)
	photoFrame.Size = UDim2.fromOffset(128, 160)
	photoFrame.BackgroundColor3 = COLORS.PhotoBg
	photoFrame.BorderSizePixel = 0
	photoFrame.ClipsDescendants = true
	photoFrame.ZIndex = 5
	Theme.addCorner(photoFrame, UDim.new(0, 4))
	Theme.addStroke(photoFrame, COLORS.Line, 1.5, 0.1)
	photoFrame.Parent = p2

	local pFallback = Instance.new("TextLabel")
	pFallback.Name = "PhotoInitials"
	pFallback.BackgroundTransparency = 1
	pFallback.Size = UDim2.fromScale(1, 1)
	pFallback.Font = Theme.Fonts.Bold
	pFallback.Text = "?"
	pFallback.TextColor3 = COLORS.InkLabel
	pFallback.TextSize = 38
	pFallback.ZIndex = 5
	pFallback.Parent = photoFrame
	photoFallbackLabel = pFallback

	local pImg = Instance.new("ImageLabel")
	pImg.Name = "AvatarThumbnail"
	pImg.BackgroundTransparency = 1
	pImg.Size = UDim2.fromScale(1, 1)
	pImg.ScaleType = Enum.ScaleType.Crop
	pImg.Image = ""
	pImg.ZIndex = 6
	pImg.Parent = photoFrame
	photoImage = pImg

	-- Circular Crimson MREO Stamp overlapping photo corner
	local roundStamp = Instance.new("Frame")
	roundStamp.Name = "MreoRoundStamp"
	roundStamp.Position = UDim2.fromOffset(112, 232)
	roundStamp.Size = UDim2.fromOffset(92, 92)
	roundStamp.Rotation = -14
	roundStamp.BackgroundTransparency = 1
	roundStamp.ZIndex = 8
	Theme.addCorner(roundStamp, Theme.Radii.Pill)
	Theme.addStroke(roundStamp, COLORS.StampCrimson, 2.2, 0.25)
	roundStamp.Parent = p2

	local innerRing = Instance.new("Frame")
	innerRing.AnchorPoint = Vector2.new(0.5, 0.5)
	innerRing.Position = UDim2.fromScale(0.5, 0.5)
	innerRing.Size = UDim2.fromOffset(76, 76)
	innerRing.BackgroundTransparency = 1
	innerRing.ZIndex = 8
	Theme.addCorner(innerRing, Theme.Radii.Pill)
	Theme.addStroke(innerRing, COLORS.StampCrimson, 1.1, 0.32)
	innerRing.Parent = roundStamp

	local stampTxt = Instance.new("TextLabel")
	stampTxt.BackgroundTransparency = 1
	stampTxt.Size = UDim2.fromScale(1, 1)
	stampTxt.Font = Theme.Fonts.Bold
	stampTxt.Text = "ГСК РФ\nМРЭО-77"
	stampTxt.TextColor3 = COLORS.StampCrimson
	stampTxt.TextTransparency = 0.2
	stampTxt.TextSize = 11
	stampTxt.ZIndex = 8
	stampTxt.Parent = roundStamp

	local mpNote = Instance.new("TextLabel")
	mpNote.BackgroundTransparency = 1
	mpNote.Position = UDim2.fromOffset(152, 332)
	mpNote.Size = UDim2.fromOffset(180, 32)
	mpNote.Font = Theme.Fonts.SemiBold
	mpNote.Text = "М.П. Подлинность данных\nподтверждена сервером"
	mpNote.TextColor3 = COLORS.InkLabel
	mpNote.TextSize = 10
	mpNote.TextXAlignment = Enum.TextXAlignment.Left
	mpNote.ZIndex = 4
	mpNote.Parent = p2

	local p2Footer = Instance.new("TextLabel")
	p2Footer.BackgroundTransparency = 1
	p2Footer.AnchorPoint = Vector2.new(0, 1)
	p2Footer.Position = UDim2.fromScale(0, 1)
	p2Footer.Size = UDim2.new(1, 0, 0, 18)
	p2Footer.Font = Theme.Fonts.Mono
	p2Footer.Text = "Стр. 2"
	p2Footer.TextColor3 = COLORS.InkLabel
	p2Footer.TextSize = 11
	p2Footer.TextXAlignment = Enum.TextXAlignment.Left
	p2Footer.ZIndex = 4
	p2Footer.Parent = p2

	-- Right half of Spread 1 (Page 3: Nick, Level, Balance, Box, MRZ)
	local p3 = Instance.new("Frame")
	p3.Name = "Page3_Right"
	p3.BackgroundTransparency = 1
	p3.Position = UDim2.fromOffset(404, 14)
	p3.Size = UDim2.fromOffset(338, 448)
	p3.ZIndex = 4
	p3.Parent = sp1

	addPageHeader(p3, "ПАСПОРТ ГРАЖДАНИНА ГСК")

	-- Field 1: Nickname
	local nickBox = Instance.new("Frame")
	nickBox.BackgroundTransparency = 1
	nickBox.Position = UDim2.fromOffset(0, 52)
	nickBox.Size = UDim2.new(1, 0, 0, 56)
	nickBox.ZIndex = 4
	nickBox.Parent = p3

	local nCap = Instance.new("TextLabel")
	nCap.BackgroundTransparency = 1
	nCap.Size = UDim2.new(1, 0, 0, 13)
	nCap.Font = Theme.Fonts.SemiBold
	nCap.Text = "Фамилия / Никнейм"
	nCap.TextColor3 = COLORS.InkLabel
	nCap.TextSize = 10
	nCap.TextXAlignment = Enum.TextXAlignment.Left
	nCap.ZIndex = 4
	nCap.Parent = nickBox

	local dName = Instance.new("TextLabel")
	dName.BackgroundTransparency = 1
	dName.Position = UDim2.fromOffset(0, 14)
	dName.Size = UDim2.new(1, 0, 0, 22)
	dName.Font = Theme.Fonts.Bold
	dName.Text = player.DisplayName
	dName.TextColor3 = COLORS.InkDark
	dName.TextSize = 19
	dName.TextXAlignment = Enum.TextXAlignment.Left
	dName.TextTruncate = Enum.TextTruncate.AtEnd
	dName.ZIndex = 4
	dName.Parent = nickBox
	displayNameLabel = dName

	local uName = Instance.new("TextLabel")
	uName.BackgroundTransparency = 1
	uName.Position = UDim2.fromOffset(0, 36)
	uName.Size = UDim2.new(1, 0, 0, 15)
	uName.Font = Theme.Fonts.Mono
	uName.Text = `@{player.Name}`
	uName.TextColor3 = COLORS.InkLabel
	uName.TextSize = 11
	uName.TextXAlignment = Enum.TextXAlignment.Left
	uName.ZIndex = 4
	uName.Parent = nickBox
	usernameLabel = uName

	local nLine = Instance.new("Frame")
	nLine.AnchorPoint = Vector2.new(0, 1)
	nLine.Position = UDim2.fromScale(0, 1)
	nLine.Size = UDim2.new(1, 0, 0, 1)
	nLine.BackgroundColor3 = COLORS.Line
	nLine.BackgroundTransparency = 0.45
	nLine.BorderSizePixel = 0
	nLine.ZIndex = 4
	nLine.Parent = nickBox

	-- Field 2: Level (ЛВЛ) + Rank Pill + XP Bar
	local lvlBox = Instance.new("Frame")
	lvlBox.BackgroundTransparency = 1
	lvlBox.Position = UDim2.fromOffset(0, 114)
	lvlBox.Size = UDim2.new(1, 0, 0, 74)
	lvlBox.ZIndex = 4
	lvlBox.Parent = p3

	local lCap = Instance.new("TextLabel")
	lCap.BackgroundTransparency = 1
	lCap.Size = UDim2.new(1, 0, 0, 13)
	lCap.Font = Theme.Fonts.SemiBold
	lCap.Text = "Уровень (ЛВЛ) и звание"
	lCap.TextColor3 = COLORS.InkLabel
	lCap.TextSize = 10
	lCap.TextXAlignment = Enum.TextXAlignment.Left
	lCap.ZIndex = 4
	lCap.Parent = lvlBox

	local lVal = Instance.new("TextLabel")
	lVal.BackgroundTransparency = 1
	lVal.Position = UDim2.fromOffset(0, 16)
	lVal.Size = UDim2.fromOffset(130, 22)
	lVal.Font = Theme.Fonts.Bold
	lVal.Text = "Уровень 1"
	lVal.TextColor3 = COLORS.InkDark
	lVal.TextSize = 17
	lVal.TextXAlignment = Enum.TextXAlignment.Left
	lVal.ZIndex = 4
	lVal.Parent = lvlBox
	levelValueLabel = lVal

	local rBadge = Instance.new("Frame")
	rBadge.AnchorPoint = Vector2.new(1, 0)
	rBadge.Position = UDim2.fromOffset(338, 16)
	rBadge.AutomaticSize = Enum.AutomaticSize.X
	rBadge.Size = UDim2.fromOffset(0, 20)
	rBadge.BackgroundColor3 = COLORS.LeatherTop
	rBadge.BorderSizePixel = 0
	rBadge.ZIndex = 4
	Theme.addCorner(rBadge, Theme.Radii.Small)
	Theme.addPadding(rBadge, 2, 8)
	rBadge.Parent = lvlBox

	local rBadgeLbl = Instance.new("TextLabel")
	rBadgeLbl.BackgroundTransparency = 1
	rBadgeLbl.AutomaticSize = Enum.AutomaticSize.X
	rBadgeLbl.Size = UDim2.fromScale(0, 1)
	rBadgeLbl.Font = Theme.Fonts.Bold
	rBadgeLbl.Text = "Новичок ГСК"
	rBadgeLbl.TextColor3 = COLORS.PaperLight
	rBadgeLbl.TextSize = 10
	rBadgeLbl.ZIndex = 5
	rBadgeLbl.Parent = rBadge
	rankBadgeLabel = rBadgeLbl

	local xpTrack = Instance.new("Frame")
	xpTrack.Position = UDim2.fromOffset(0, 42)
	xpTrack.Size = UDim2.new(1, 0, 0, 8)
	xpTrack.BackgroundColor3 = Color3.fromRGB(212, 198, 170)
	xpTrack.BorderSizePixel = 0
	xpTrack.ZIndex = 4
	Theme.addCorner(xpTrack, Theme.Radii.Pill)
	xpTrack.Parent = lvlBox

	local xpFill = Instance.new("Frame")
	xpFill.Size = UDim2.fromScale(0, 1)
	xpFill.BackgroundColor3 = COLORS.LeatherTop
	xpFill.BorderSizePixel = 0
	xpFill.ZIndex = 5
	Theme.addCorner(xpFill, Theme.Radii.Pill)
	xpFill.Parent = xpTrack
	xpFillFrame = xpFill

	local xpLbl = Instance.new("TextLabel")
	xpLbl.BackgroundTransparency = 1
	xpLbl.Position = UDim2.fromOffset(0, 53)
	xpLbl.Size = UDim2.new(1, 0, 0, 15)
	xpLbl.Font = Theme.Fonts.Mono
	xpLbl.Text = "XP: 0 / 120"
	xpLbl.TextColor3 = COLORS.InkLabel
	xpLbl.TextSize = 11
	xpLbl.TextXAlignment = Enum.TextXAlignment.Left
	xpLbl.ZIndex = 4
	xpLbl.Parent = lvlBox
	xpDetailLabel = xpLbl

	local lLine = Instance.new("Frame")
	lLine.AnchorPoint = Vector2.new(0, 1)
	lLine.Position = UDim2.fromScale(0, 1)
	lLine.Size = UDim2.new(1, 0, 0, 1)
	lLine.BackgroundColor3 = COLORS.Line
	lLine.BackgroundTransparency = 0.45
	lLine.BorderSizePixel = 0
	lLine.ZIndex = 4
	lLine.Parent = lvlBox

	-- Field 3: Balance (Деньги)
	balanceLabel = createOfficialField(p3, 194, 52, "Денежный счёт (Баланс)", "0 ₽", 21, COLORS.InkMoney)

	-- Field 4: Registered Garage Box
	boxLabel = createOfficialField(p3, 252, 46, "Прописка (Гаражный бокс)", "Не закреплён", 14)

	-- Machine Readable Zone (MRZ) at bottom of Page 3
	local mrzBox = Instance.new("Frame")
	mrzBox.Name = "MrzZone"
	mrzBox.Position = UDim2.fromOffset(0, 310)
	mrzBox.Size = UDim2.new(1, 0, 0, 48)
	mrzBox.BackgroundColor3 = COLORS.MrzBg
	mrzBox.BorderSizePixel = 0
	mrzBox.ZIndex = 4
	Theme.addCorner(mrzBox, UDim.new(0, 4))
	Theme.addStroke(mrzBox, COLORS.Line, 1, 0.35)
	Theme.addPadding(mrzBox, 6, 8)
	mrzBox.Parent = p3

	local mrz1 = Instance.new("TextLabel")
	mrz1.BackgroundTransparency = 1
	mrz1.Position = UDim2.fromOffset(0, 0)
	mrz1.Size = UDim2.new(1, 0, 0, 17)
	mrz1.Font = Theme.Fonts.Mono
	mrz1.Text = "P<RUSIGROK<<<<<<<<<<<<<<<<<<<<<<<<<<<"
	mrz1.TextColor3 = COLORS.InkDark
	mrz1.TextSize = 11
	mrz1.TextXAlignment = Enum.TextXAlignment.Left
	mrz1.TextTruncate = Enum.TextTruncate.AtEnd
	mrz1.ZIndex = 5
	mrz1.Parent = mrzBox
	mrzLineOne = mrz1

	local mrz2 = Instance.new("TextLabel")
	mrz2.BackgroundTransparency = 1
	mrz2.Position = UDim2.fromOffset(0, 18)
	mrz2.Size = UDim2.new(1, 0, 0, 17)
	mrz2.Font = Theme.Fonts.Mono
	mrz2.Text = "7726000001RUS001<<<<<<<<<<<<<<<<<<02"
	mrz2.TextColor3 = COLORS.InkDark
	mrz2.TextSize = 11
	mrz2.TextXAlignment = Enum.TextXAlignment.Left
	mrz2.TextTruncate = Enum.TextTruncate.AtEnd
	mrz2.ZIndex = 5
	mrz2.Parent = mrzBox
	mrzLineTwo = mrz2

	local p3Footer = Instance.new("TextLabel")
	p3Footer.BackgroundTransparency = 1
	p3Footer.AnchorPoint = Vector2.new(0, 1)
	p3Footer.Position = UDim2.new(0, 0, 1, 0)
	p3Footer.Size = UDim2.fromOffset(145, 18)
	p3Footer.Font = Theme.Fonts.Mono
	p3Footer.Text = "Стр. 3 · Осн. лист"
	p3Footer.TextColor3 = COLORS.InkLabel
	p3Footer.TextSize = 11
	p3Footer.TextXAlignment = Enum.TextXAlignment.Left
	p3Footer.ZIndex = 4
	p3Footer.Parent = p3

	createCurledCornerButton(sp1, "Right", "Стр. 4-5 >", function()
		flipToPage(2)
	end)

	-- =========================================================================
	-- SPREAD 2 (Pages 4 & 5: Account & Collection Statistics)
	-- =========================================================================
	local sp2 = Instance.new("Frame")
	sp2.Name = "SpreadTwo"
	sp2.Size = UDim2.fromScale(1, 1)
	sp2.BackgroundTransparency = 1
	sp2.Visible = false
	sp2.ZIndex = 4
	sp2.Parent = sHost
	spreadTwo = sp2

	local p4 = Instance.new("Frame")
	p4.Name = "Page4_Left"
	p4.BackgroundTransparency = 1
	p4.Position = UDim2.fromOffset(18, 14)
	p4.Size = UDim2.fromOffset(338, 448)
	p4.ZIndex = 4
	p4.Parent = sp2

	addPageHeader(p4, "СВЕДЕНИЯ ОБ АККАУНТЕ")

	-- Blue Ink Registration Stamp
	local blueStamp = Instance.new("Frame")
	blueStamp.Name = "BlueRegistrationStamp"
	blueStamp.AnchorPoint = Vector2.new(1, 0)
	blueStamp.Position = UDim2.fromOffset(336, 52)
	blueStamp.Size = UDim2.fromOffset(162, 42)
	blueStamp.Rotation = -3
	blueStamp.BackgroundTransparency = 1
	blueStamp.ZIndex = 7
	Theme.addCorner(blueStamp, UDim.new(0, 4))
	Theme.addStroke(blueStamp, COLORS.StampBlue, 1.6, 0.25)
	blueStamp.Parent = p4

	local bStampLbl = Instance.new("TextLabel")
	bStampLbl.BackgroundTransparency = 1
	bStampLbl.Size = UDim2.fromScale(1, 1)
	bStampLbl.Font = Theme.Fonts.Bold
	bStampLbl.Text = "ЗАРЕГИСТРИРОВАН · ГСК РФ\n01.01.2026"
	bStampLbl.TextColor3 = COLORS.StampBlue
	bStampLbl.TextTransparency = 0.15
	bStampLbl.TextSize = 10
	bStampLbl.ZIndex = 8
	bStampLbl.Parent = blueStamp
	regStampDateLabel = bStampLbl

	statRegDateLabel = createOfficialField(p4, 52, 44, "Начало учёта", "01.01.2026", 13)
	statRolledLabel = createOfficialField(p4, 102, 44, "Всего круток выполнено", "0", 16)
	statSoldLabel = createOfficialField(p4, 152, 44, "Продано номеров", "0", 16)
	statEarnedLabel = createOfficialField(p4, 202, 44, "Всего заработано за всё время", "0 ₽", 16, COLORS.InkMoney)
	statSpentLabel = createOfficialField(p4, 252, 44, "Всего потрачено за всё время", "0 ₽", 15, COLORS.InkSpent)
	statBalanceLabel = createOfficialField(p4, 302, 44, "Текущий остаток на счёте", "0 ₽", 16, COLORS.InkMoney)

	local p4Footer = Instance.new("TextLabel")
	p4Footer.BackgroundTransparency = 1
	p4Footer.AnchorPoint = Vector2.new(1, 1)
	p4Footer.Position = UDim2.fromScale(1, 1)
	p4Footer.Size = UDim2.fromOffset(130, 18)
	p4Footer.Font = Theme.Fonts.Mono
	p4Footer.Text = "Стр. 4 · Аккаунт"
	p4Footer.TextColor3 = COLORS.InkLabel
	p4Footer.TextSize = 11
	p4Footer.TextXAlignment = Enum.TextXAlignment.Right
	p4Footer.ZIndex = 4
	p4Footer.Parent = p4

	-- Right half of Spread 2 (Page 5: Collection & Equipment)
	local p5 = Instance.new("Frame")
	p5.Name = "Page5_Right"
	p5.BackgroundTransparency = 1
	p5.Position = UDim2.fromOffset(404, 14)
	p5.Size = UDim2.fromOffset(338, 448)
	p5.ZIndex = 4
	p5.Parent = sp2

	addPageHeader(p5, "УЧЁТ НОМЕРОВ И ОБОРУДОВАНИЯ")

	colGarageLabel = createOfficialField(p5, 52, 44, "Номера в гараже", "0", 14)
	colVaultLabel = createOfficialField(p5, 102, 44, "Коллекция в подвале", "0", 14)
	colTotalLabel = createOfficialField(p5, 152, 44, "Всего номеров в собственности", "0", 15)
	colBestPlateLabel = createOfficialField(p5, 202, 44, "Самый редкий номер аккаунта", "Пока нет", 14, COLORS.InkRed)
	colUpgradesLabel = createOfficialField(p5, 252, 48, "Оборудование бокса", "Пресс ×1 · Авто 0 · Скуп 0", 12)
	colPerksLabel = createOfficialField(p5, 306, 48, "Постоянные перки уровня", "Откроются с 5 уровня", 12, COLORS.InkMoney)

	local validBadge = Instance.new("Frame")
	validBadge.Position = UDim2.fromOffset(0, 368)
	validBadge.Size = UDim2.fromOffset(210, 26)
	validBadge.BackgroundTransparency = 1
	validBadge.ZIndex = 4
	Theme.addCorner(validBadge, UDim.new(0, 4))
	Theme.addStroke(validBadge, COLORS.StampCrimson, 1.3, 0.25)
	validBadge.Parent = p5

	local validLbl = Instance.new("TextLabel")
	validLbl.BackgroundTransparency = 1
	validLbl.Size = UDim2.fromScale(1, 1)
	validLbl.Font = Theme.Fonts.Bold
	validLbl.Text = "ПАСПОРТ ДЕЙСТВИТЕЛЕН БЕССРОЧНО"
	validLbl.TextColor3 = COLORS.StampCrimson
	validLbl.TextSize = 10
	validLbl.ZIndex = 4
	validLbl.Parent = validBadge

	local p5Footer = Instance.new("TextLabel")
	p5Footer.BackgroundTransparency = 1
	p5Footer.AnchorPoint = Vector2.new(1, 1)
	p5Footer.Position = UDim2.fromScale(1, 1)
	p5Footer.Size = UDim2.fromOffset(110, 18)
	p5Footer.Font = Theme.Fonts.Mono
	p5Footer.Text = "Стр. 5"
	p5Footer.TextColor3 = COLORS.InkLabel
	p5Footer.TextSize = 11
	p5Footer.TextXAlignment = Enum.TextXAlignment.Right
	p5Footer.ZIndex = 4
	p5Footer.Parent = p5

	createCurledCornerButton(sp2, "Left", "< Стр. 2-3", function()
		flipToPage(1)
	end)

	-- Async Avatar HeadShot load for Page 2 photo
	task.spawn(function()
		local ok, content = pcall(function()
			return Players:GetUserThumbnailAsync(
				player.UserId,
				Enum.ThumbnailType.HeadShot,
				Enum.ThumbnailSize.Size180x180
			)
		end)
		if ok and typeof(content) == "string" and #content > 0 and photoImage and photoImage.Parent then
			photoImage.Image = content
			if photoFallbackLabel then
				photoFallbackLabel.Visible = false
			end
		end
	end)

	gui.Parent = playerGui
	screenGui = gui
	backdrop = bg
	coverGroup = cover

	if unbindViewport then
		unbindViewport()
	end
	unbindViewport = Theme.bindViewportChanged(updateResponsiveScale)
end

--- Renders current player identity, level, balance, and account statistics into both passport spreads.
function PassportWindow.render(snapshot: ProfileSnapshot, garageNumber: string?)
	cachedSnapshot = snapshot
	cachedGarageNumber = garageNumber
	if not screenGui then
		return
	end

	local player = Players.LocalPlayer
	local serialStr = formatPassportSerial(player.UserId)
	for _, lbl in serialLabels do
		lbl.Text = serialStr
	end

	local createdStr = formatDateDDMMYYYY(if snapshot.stats then snapshot.stats.createdAt else nil)
	if issueDateLabel then
		issueDateLabel.Text = createdStr
	end
	if signatureLabel then
		signatureLabel.Text = `/ {player.Name} /`
	end
	if photoFallbackLabel then
		photoFallbackLabel.Text = string.upper(string.sub(player.DisplayName, 1, 2))
	end

	-- Spread 1: Page 3 (Nick, Level, Money, Box)
	if displayNameLabel then
		displayNameLabel.Text = player.DisplayName
	end
	if usernameLabel then
		usernameLabel.Text = `@{player.Name}`
	end

	local lvl = math.max(1, math.floor(snapshot.level or 1))
	local xp = math.max(0, math.floor(snapshot.xp or 0))
	local xpReq = math.max(1, LevelConfig.getXpForNextLevel(lvl))
	if levelValueLabel then
		levelValueLabel.Text = `Уровень {lvl}`
	end
	if rankBadgeLabel then
		rankBadgeLabel.Text = getRankTitleForLevel(lvl)
	end
	if xpFillFrame then
		xpFillFrame.Size = UDim2.fromScale(math.clamp(xp / xpReq, 0, 1), 1)
	end
	if xpDetailLabel then
		xpDetailLabel.Text = `XP: {Theme.formatNumber(xp)} / {Theme.formatNumber(xpReq)}`
	end

	if balanceLabel then
		balanceLabel.Text = Theme.formatCurrency(snapshot.balance)
	end
	if boxLabel then
		boxLabel.Text = if garageNumber and #garageNumber > 0 then `Бокс №{garageNumber}` else "Не закреплён"
	end

	local cleanName = sanitizeMrzToken(player.Name, 22)
	local cleanId = string.format("%06d", math.abs(math.floor(player.UserId)) % 1_000_000)
	local cleanLvl = string.format("%03d", math.min(999, lvl))
	if mrzLineOne then
		mrzLineOne.Text = `P<RUS{cleanName}<<<<<<<<<`
	end
	if mrzLineTwo then
		mrzLineTwo.Text = `7726{cleanId}<RUS{cleanLvl}<<<<<<<<<<<<<<<<02`
	end

	-- Spread 2: Page 4 & 5 (Account & Collection Statistics)
	if regStampDateLabel then
		regStampDateLabel.Text = `ЗАРЕГИСТРИРОВАН · ГСК РФ\n{createdStr}`
	end
	if statRegDateLabel then
		statRegDateLabel.Text = createdStr
	end

	local stats = snapshot.stats
	if statRolledLabel then
		statRolledLabel.Text = Theme.formatNumber(stats.totalRolled)
	end
	if statSoldLabel then
		statSoldLabel.Text = Theme.formatNumber(stats.totalSold)
	end
	if statEarnedLabel then
		statEarnedLabel.Text = Theme.formatCurrency(stats.totalEarned)
	end
	if statSpentLabel then
		statSpentLabel.Text = Theme.formatCurrency(stats.totalSpent)
	end
	if statBalanceLabel then
		statBalanceLabel.Text = Theme.formatCurrency(snapshot.balance)
	end

	local rackCount = 0
	for _ in snapshot.garageRackPlacements do
		rackCount += 1
	end
	local wallCount = 0
	for _ in snapshot.wallPlacements do
		wallCount += 1
	end

	local vaultCount = 0
	if snapshot.basementCrates then
		for _, crate in snapshot.basementCrates do
			if crate and crate.plates then
				vaultCount += #crate.plates
			end
		end
	end

	local crateCount = UpgradeConfig.getUnlockedCrateCount(snapshot)
	local unlockedRack = UpgradeConfig.getUnlockedRackSlots(snapshot)
	local unlockedWall = UpgradeConfig.getUnlockedWallSlots(snapshot)

	if colGarageLabel then
		colGarageLabel.Text = `{#snapshot.plates} (стеллаж: {rackCount}, стена: {wallCount})`
	end
	if colVaultLabel then
		colVaultLabel.Text = `{vaultCount} (откр. ящ.: {crateCount}/4)`
	end
	if colTotalLabel then
		colTotalLabel.Text = `{Theme.formatNumber(#snapshot.plates + vaultCount)} ном.`
	end

	if colBestPlateLabel then
		local best = findBestPlateAcrossAccount(snapshot)
		if best then
			local raritySpec = EconomyConfig.RARITIES[best.rarity]
			local rarityName = if raritySpec then raritySpec.displayName else best.rarity
			colBestPlateLabel.Text = `{PlateFormatter.formatFull(best.letters, best.digits, best.region)} · {rarityName}`
			colBestPlateLabel.TextColor3 = getPaperReadableRarityColor(best.rarity)
		else
			colBestPlateLabel.Text = "Пока нет номеров"
			colBestPlateLabel.TextColor3 = COLORS.InkLabel
		end
	end

	if colUpgradesLabel then
		colUpgradesLabel.Text = `Пресс ×{snapshot.upgrades.multiRoll} · Авто {snapshot.upgrades.autoRoll} · Скуп {snapshot.upgrades.autoSell} | Стел. {unlockedRack} · Стен. {unlockedWall}`
	end
	if colPerksLabel then
		colPerksLabel.Text = formatLevelPerksLine(lvl)
	end
end

--- Opens the passport profile modal reset cleanly to Page 1.
function PassportWindow.open()
	if not screenGui or not coverGroup or not backdrop then
		return
	end
	isFlipping = false
	applyPageVisibilityImmediate(1)
	if spreadHost and spreadScale then
		spreadHost.GroupTransparency = 0
		spreadScale.Scale = 1
	end

	if cachedSnapshot then
		PassportWindow.render(cachedSnapshot, cachedGarageNumber)
	end

	isVisibleState = true
	screenGui.Enabled = true
	backdrop.BackgroundTransparency = 1
	coverGroup.GroupTransparency = 1
	coverGroup.Position = UDim2.new(0.5, 0, 0.53, 0)

	TweenService:Create(backdrop, OPEN_TWEEN, { BackgroundTransparency = 0.44 }):Play()
	TweenService:Create(coverGroup, OPEN_TWEEN, {
		GroupTransparency = 0,
		Position = UDim2.fromScale(0.5, 0.5),
	}):Play()
end

--- Closes the passport profile modal smoothly.
function PassportWindow.close()
	if not isVisibleState or not screenGui or not coverGroup or not backdrop then
		return
	end
	isVisibleState = false

	TweenService:Create(backdrop, CLOSE_TWEEN, { BackgroundTransparency = 1 }):Play()
	local tw = TweenService:Create(coverGroup, CLOSE_TWEEN, {
		GroupTransparency = 1,
		Position = UDim2.new(0.5, 0, 0.53, 0),
	})
	tw.Completed:Once(function()
		if not isVisibleState and screenGui then
			screenGui.Enabled = false
		end
	end)
	tw:Play()
end

function PassportWindow.isOpen(): boolean
	return isVisibleState
end

return PassportWindow
