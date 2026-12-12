--!strict
local art=require(script.Parent.Parent:WaitForChild("ReferenceArt") :: ModuleScript)
--[[
	PassportWindow: Authentic vertical Russian internal passport ("Паспорт РФ / ГСК")
	modal spread with two pages (Spread 1: Issuance, Photo, Nick, Level, Balance, MRZ;
	Spread 2: Account & Collection Statistics) and interactive curled page corners.
]]

local GuiService = game:GetService("GuiService")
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

local COVER_WIDTH = 492
local COVER_HEIGHT = 688

local COLORS = {
	LeatherTop = Color3.fromRGB(114, 22, 36),
	LeatherBottom = Color3.fromRGB(70, 12, 22),
	GoldTrim = Color3.fromRGB(204, 166, 92),
	PaperLight = Color3.fromRGB(244, 239, 239),
	PaperMid = Color3.fromRGB(236, 228, 229),
	PaperDark = Color3.fromRGB(242, 236, 234),
	PaperUnder = Color3.fromRGB(204, 193, 191),
	PaperFoldHi = Color3.fromRGB(255, 254, 253),
	PaperFoldLo = Color3.fromRGB(228, 218, 214),
	InkDark = Color3.fromRGB(28, 26, 32),
	InkHeading = Color3.fromRGB(54, 47, 56),
	InkLabel = Color3.fromRGB(98, 86, 92),
	InkSerial = Color3.fromRGB(196, 56, 72),
	InkMoney = Color3.fromRGB(20, 99, 54),
	InkSpent = Color3.fromRGB(148, 32, 47),
	StampCrimson = Color3.fromRGB(196, 58, 92),
	StampPlum = Color3.fromRGB(132, 62, 102),
	StampBlue = Color3.fromRGB(38, 72, 146),
	PhotoFrameRed = Color3.fromRGB(204, 48, 66),
	FoldOrnamentA = Color3.fromRGB(204, 62, 86),
	FoldOrnamentB = Color3.fromRGB(218, 118, 138),
	Guilloche = Color3.fromRGB(204, 168, 180),
	Rule = Color3.fromRGB(164, 152, 156),
	MrzBg = Color3.fromRGB(245, 243, 240),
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
local rail:Frame?=nil
local indicators:{Frame}={}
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

-- Dynamic Page 1 (Spread 1: Top & Bottom) refs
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

-- Dynamic Page 2 (Spread 2: Top & Bottom) refs
local regStampDateLabel: TextLabel? = nil
local statRegDateLabel: TextLabel? = nil
local statRolledLabel: TextLabel? = nil
local statSoldLabel: TextLabel? = nil
local statEarnedLabel: TextLabel? = nil
local statSpentLabel: TextLabel? = nil
local statBalanceLabel: TextLabel? = nil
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
	local topInset, bottomInset = GuiService:GetGuiInset()
	local availW = math.max(280, vp.X - 36)
	local availH = math.max(120, vp.Y - topInset.Y - bottomInset.Y - Theme.Layout.Row - 28)
	local factor = math.min(availW / COVER_WIDTH, availH / COVER_HEIGHT)
	shellScale.Scale = math.clamp(factor,.16,1)
	if rail then rail.Position=UDim2.new(.5,0,.5,math.round(COVER_HEIGHT*shellScale.Scale/2)-Theme.Layout.Row/2+Theme.Layout.Gap) end
end

local function createVerticalSerial(parent: Frame, centerY: number)
	local lbl = Instance.new("TextLabel")
	lbl.Name = "VerticalSerialNumber"
	lbl.BackgroundTransparency = 1
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	lbl.Position = UDim2.fromOffset(448, centerY)
	lbl.Size = UDim2.fromOffset(180, 22)
	lbl.Rotation = 90
	lbl.Font = Theme.Fonts.Mono
	lbl.Text = "77 26  000001"
	lbl.TextColor3 = COLORS.InkSerial
	lbl.TextTransparency = 0.1
	lbl.TextSize = 15
	lbl.ZIndex = 9
	lbl.Parent = parent
	table.insert(serialLabels, lbl)
end

local function addPlumRfSeal(parent: Frame, x: number, y: number)
	local seal = Instance.new("Frame")
	seal.Name = "PlumRfSeal"
	seal.Position = UDim2.fromOffset(x, y)
	seal.Size = UDim2.fromOffset(38, 38)
	seal.BackgroundTransparency = 1
	seal.ZIndex = 7
	Theme.addCorner(seal, Theme.Radii.Pill)
	Theme.addStroke(seal, COLORS.StampPlum, 1.8, 0.2)
	seal.Parent = parent

	local inner = Instance.new("Frame")
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.Size = UDim2.fromOffset(30, 30)
	inner.BackgroundTransparency = 1
	inner.ZIndex = 7
	Theme.addCorner(inner, Theme.Radii.Pill)
	Theme.addStroke(inner, COLORS.StampPlum, 1, 0.35)
	inner.Parent = seal

	local rfLbl = Instance.new("TextLabel")
	rfLbl.BackgroundTransparency = 1
	rfLbl.Size = UDim2.fromScale(1, 1)
	rfLbl.Font = Theme.Fonts.Bold
	rfLbl.Text = "РФ"
	rfLbl.TextColor3 = COLORS.StampPlum
	rfLbl.TextTransparency = 0.12
	rfLbl.TextSize = 12
	rfLbl.ZIndex = 8
	rfLbl.Parent = seal
end

local function createInlineRuledRow(
	parent: Frame,
	yOffset: number,
	height: number,
	captionText: string,
	captionWidth: number,
	defaultValue: string,
	valueSize: number?,
	valueColor: Color3?
): TextLabel
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromOffset(0, yOffset)
	row.Size = UDim2.new(1, 0, 0, height)
	row.ZIndex = 4
	row.Parent = parent

	local cap = Instance.new("TextLabel")
	cap.BackgroundTransparency = 1
	cap.AnchorPoint = Vector2.new(0, 1)
	cap.Position = UDim2.new(0, 0, 1, -3)
	cap.Size = UDim2.fromOffset(captionWidth, height - 2)
	cap.Font = Theme.Fonts.Regular
	cap.Text = captionText
	cap.TextColor3 = COLORS.InkLabel
	cap.TextSize = 10
	cap.TextXAlignment = Enum.TextXAlignment.Left
	cap.TextYAlignment = Enum.TextYAlignment.Bottom
	cap.TextTruncate = Enum.TextTruncate.AtEnd
	cap.ZIndex = 4
	cap.Parent = row

	local val = Instance.new("TextLabel")
	val.BackgroundTransparency = 1
	val.AnchorPoint = Vector2.new(0, 1)
	val.Position = UDim2.new(0, captionWidth + 6, 1, -2)
	val.Size = UDim2.new(1, -(captionWidth + 6), 1, -2)
	val.Font = Theme.Fonts.Bold
	val.Text = defaultValue
	val.TextColor3 = valueColor or COLORS.InkDark
	val.TextSize = valueSize or 14
	val.TextXAlignment = Enum.TextXAlignment.Left
	val.TextYAlignment = Enum.TextYAlignment.Bottom
	val.TextTruncate = Enum.TextTruncate.AtEnd
	val.ZIndex = 5
	val.Parent = row

	local rule = Instance.new("Frame")
	rule.AnchorPoint = Vector2.new(0, 1)
	rule.Position = UDim2.fromScale(0, 1)
	rule.Size = UDim2.new(1, 0, 0, 1)
	rule.BackgroundColor3 = COLORS.Rule
	rule.BackgroundTransparency = 0.35
	rule.BorderSizePixel = 0
	rule.ZIndex = 4
	rule.Parent = row

	return val
end

local function createOrnatePhotoFrame(parent: Frame, x: number, y: number): (ImageLabel, TextLabel)
	local holder = Instance.new("Frame")
	holder.Name = "OrnatePhotoHolder"
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(x, y)
	holder.Size = UDim2.fromOffset(136, 170)
	holder.ZIndex = 5
	holder.Parent = parent

	-- Signature crimson ornamental top & left lace strip (matching RF passport photo border)
	local topStrip = Instance.new("Frame")
	topStrip.Name = "TopOrnamentBar"
	topStrip.Position = UDim2.fromOffset(0, 0)
	topStrip.Size = UDim2.fromOffset(136, 12)
	topStrip.BackgroundColor3 = COLORS.PhotoFrameRed
	topStrip.BackgroundTransparency = 0.85
	topStrip.BorderSizePixel = 0
	topStrip.ZIndex = 5
	topStrip.Parent = holder

	local topHair1 = Instance.new("Frame")
	topHair1.Size = UDim2.new(1, 0, 0, 1.5)
	topHair1.BackgroundColor3 = COLORS.PhotoFrameRed
	topHair1.BorderSizePixel = 0
	topHair1.ZIndex = 6
	topHair1.Parent = topStrip

	local topHair2 = Instance.new("Frame")
	topHair2.Position = UDim2.fromOffset(0, 10)
	topHair2.Size = UDim2.new(1, 0, 0, 1.5)
	topHair2.BackgroundColor3 = COLORS.PhotoFrameRed
	topHair2.BorderSizePixel = 0
	topHair2.ZIndex = 6
	topHair2.Parent = topStrip

	for notch = 0, 16 do
		local n = Instance.new("Frame")
		n.Position = UDim2.fromOffset(2 + notch * 8, 3)
		n.Size = UDim2.fromOffset(5, 5)
		n.Rotation = 45
		n.BackgroundColor3 = COLORS.PhotoFrameRed
		n.BorderSizePixel = 0
		n.ZIndex = 6
		n.Parent = topStrip
	end

	local leftStrip = Instance.new("Frame")
	leftStrip.Name = "LeftOrnamentBar"
	leftStrip.Position = UDim2.fromOffset(0, 0)
	leftStrip.Size = UDim2.fromOffset(12, 168)
	leftStrip.BackgroundColor3 = COLORS.PhotoFrameRed
	leftStrip.BackgroundTransparency = 0.85
	leftStrip.BorderSizePixel = 0
	leftStrip.ZIndex = 5
	leftStrip.Parent = holder

	local leftHair1 = Instance.new("Frame")
	leftHair1.Size = UDim2.new(0, 1.5, 1, 0)
	leftHair1.BackgroundColor3 = COLORS.PhotoFrameRed
	leftHair1.BorderSizePixel = 0
	leftHair1.ZIndex = 6
	leftHair1.Parent = leftStrip

	local leftHair2 = Instance.new("Frame")
	leftHair2.Position = UDim2.fromOffset(10, 0)
	leftHair2.Size = UDim2.new(0, 1.5, 1, 0)
	leftHair2.BackgroundColor3 = COLORS.PhotoFrameRed
	leftHair2.BorderSizePixel = 0
	leftHair2.ZIndex = 6
	leftHair2.Parent = leftStrip

	for notch = 1, 20 do
		local n = Instance.new("Frame")
		n.Position = UDim2.fromOffset(3, 2 + notch * 8)
		n.Size = UDim2.fromOffset(5, 5)
		n.Rotation = 45
		n.BackgroundColor3 = COLORS.PhotoFrameRed
		n.BorderSizePixel = 0
		n.ZIndex = 6
		n.Parent = leftStrip
	end

	-- Portrait Photo inside the ornamental L-border
	local photoFrame = Instance.new("Frame")
	photoFrame.Name = "PassportPhotoFrame"
	photoFrame.Position = UDim2.fromOffset(14, 14)
	photoFrame.Size = UDim2.fromOffset(120, 154)
	photoFrame.BackgroundColor3 = COLORS.PhotoBg
	photoFrame.BorderSizePixel = 0
	photoFrame.ClipsDescendants = true
	photoFrame.ZIndex = 5
	Theme.addStroke(photoFrame, COLORS.Rule, 1, 0.25)
	photoFrame.Parent = holder

	local fallback = Instance.new("TextLabel")
	fallback.Name = "PhotoInitials"
	fallback.BackgroundTransparency = 1
	fallback.Size = UDim2.fromScale(1, 1)
	fallback.Font = Theme.Fonts.Bold
	fallback.Text = "ГСК"
	fallback.TextColor3 = COLORS.InkLabel
	fallback.TextSize = 36
	fallback.ZIndex = 5
	fallback.Parent = photoFrame

	local img = Instance.new("ImageLabel")
	img.Name = "AvatarThumbnail"
	img.BackgroundTransparency = 1
	img.Size = UDim2.fromScale(1, 1)
	img.ScaleType = Enum.ScaleType.Crop
	img.Image = "rbxthumb://type=AvatarHeadShot&id="..Players.LocalPlayer.UserId.."&w=180&h=180"
	img.ZIndex = 6
	img.Parent = photoFrame

	return img, fallback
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
	btn.Size = UDim2.fromOffset(166, 62)
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.ZIndex = 18
	btn.Parent = parent

	local curlBox = Instance.new("Frame")
	curlBox.Name = "CurlCornerBox"
	curlBox.AnchorPoint = Vector2.new(if isRight then 1 else 0, 1)
	curlBox.Position = UDim2.fromScale(if isRight then 1 else 0, 1)
	curlBox.Size = UDim2.fromOffset(48, 48)
	curlBox.BackgroundTransparency = 1
	curlBox.ClipsDescendants = true
	curlBox.ZIndex = 19
	curlBox.Parent = btn

	local underDiamond = Instance.new("Frame")
	underDiamond.Name = "UnderSheetTriangle"
	underDiamond.AnchorPoint = Vector2.new(0.5, 0.5)
	underDiamond.Position = UDim2.fromScale(if isRight then 1 else 0, 1)
	underDiamond.Size = UDim2.fromScale(1.415, 1.415)
	underDiamond.Rotation = 45
	underDiamond.BackgroundColor3 = Color3.new(1, 1, 1)
	underDiamond.BorderSizePixel = 0
	underDiamond.ZIndex = 19
	underDiamond.Parent = curlBox

	local underGrad = Instance.new("UIGradient")
	underGrad.Rotation = if isRight then 135 else 45
	underGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLORS.PaperUnder),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(178, 165, 165)),
	})
	underGrad.Parent = underDiamond

	local flapDiamond = Instance.new("Frame")
	flapDiamond.Name = "FoldedFlapTriangle"
	flapDiamond.AnchorPoint = Vector2.new(0.5, 0.5)
	flapDiamond.Position = UDim2.fromScale(if isRight then 0 else 1, 0)
	flapDiamond.Size = UDim2.fromScale(1.415, 1.415)
	flapDiamond.Rotation = 45
	flapDiamond.BackgroundColor3 = Color3.new(1, 1, 1)
	flapDiamond.BorderSizePixel = 0
	flapDiamond.ZIndex = 21
	flapDiamond.Parent = curlBox

	local flapGrad = Instance.new("UIGradient")
	flapGrad.Rotation = if isRight then 45 else -45
	flapGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLORS.PaperFoldHi),
		ColorSequenceKeypoint.new(0.65, COLORS.PaperLight),
		ColorSequenceKeypoint.new(1, COLORS.PaperFoldLo),
	})
	flapGrad.Parent = flapDiamond

	local creaseShadow = Instance.new("Frame")
	creaseShadow.Name = "CreaseShadow"
	creaseShadow.AnchorPoint = Vector2.new(0.5, 0.5)
	creaseShadow.Position = UDim2.fromScale(0.5, 0.5)
	creaseShadow.Size = UDim2.new(1.5, 0, 0, 3)
	creaseShadow.Rotation = if isRight then -45 else 45
	creaseShadow.BackgroundColor3 = Color3.fromRGB(68, 52, 42)
	creaseShadow.BackgroundTransparency = 0.72
	creaseShadow.BorderSizePixel = 0
	creaseShadow.ZIndex = 22
	creaseShadow.Parent = curlBox

	local hintChip = Instance.new("Frame")
	hintChip.Name = "CurlHintChip"
	hintChip.AnchorPoint = Vector2.new(if isRight then 1 else 0, 1)
	hintChip.Position = if isRight then UDim2.new(1, -54, 1, -8) else UDim2.new(0, 54, 1, -8)
	hintChip.Size = UDim2.fromOffset(92, 22)
	hintChip.BackgroundColor3 = COLORS.LeatherTop
	hintChip.BorderSizePixel = 0
	hintChip.ZIndex = 20
	Theme.addCorner(hintChip, Theme.Radii.Pill)
	Theme.addStroke(hintChip, COLORS.GoldTrim, 1, 0.2)
	hintChip.Parent = btn

	local hintLbl = Instance.new("TextLabel")
	hintLbl.BackgroundTransparency = 1
	hintLbl.Size = UDim2.fromScale(1, 1)
	hintLbl.Font = Theme.Fonts.Bold
	hintLbl.Text = hintText
	hintLbl.TextColor3 = COLORS.PaperLight
	hintLbl.TextSize = 11
	hintLbl.ZIndex = 21
	hintLbl.Parent = hintChip

	local activeHoverTween: Tween? = nil
	btn.MouseEnter:Connect(function()
		if activeHoverTween then
			activeHoverTween:Cancel()
		end
		activeHoverTween = TweenService:Create(curlBox, CURL_HOVER_TWEEN, { Size = UDim2.fromOffset(64, 64) })
		if activeHoverTween then
			activeHoverTween:Play()
		end
		hintChip.BackgroundColor3 = COLORS.InkSerial
	end)
	btn.MouseLeave:Connect(function()
		if activeHoverTween then
			activeHoverTween:Cancel()
		end
		activeHoverTween = TweenService:Create(curlBox, CURL_HOVER_TWEEN, { Size = UDim2.fromOffset(48, 48) })
		if activeHoverTween then
			activeHoverTween:Play()
		end
		hintChip.BackgroundColor3 = COLORS.LeatherTop
	end)
	btn.Activated:Connect(onClick)

	return btn
end

local function applyPageVisibilityImmediate(pageIndex: number)
	for i,bar in indicators do bar.Visible=pageIndex==i end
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

local function addHorizontalOrnamentFold(booklet: Frame)
	-- Soft horizontal fold shadow
	local foldShadow = Instance.new("Frame")
	foldShadow.Name = "HorizontalFoldShadow"
	foldShadow.Position = UDim2.fromOffset(0, 320)
	foldShadow.Size = UDim2.new(1, 0, 0, 26)
	foldShadow.BackgroundColor3 = Color3.fromRGB(92, 74, 78)
	foldShadow.BorderSizePixel = 0
	foldShadow.ZIndex = 10
	foldShadow.Parent = booklet

	local foldGrad = Instance.new("UIGradient")
	foldGrad.Rotation = 90
	foldGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.45, 0.84),
		NumberSequenceKeypoint.new(0.5, 0.72),
		NumberSequenceKeypoint.new(0.55, 0.84),
		NumberSequenceKeypoint.new(1, 1),
	})
	foldGrad.Parent = foldShadow

	-- Signature crimson-pink Russian passport ornamental weave along the fold
	local band = Instance.new("Frame")
	band.Name = "OrnamentalFoldBand"
	band.Position = UDim2.fromOffset(0, 327)
	band.Size = UDim2.new(1, 0, 0, 12)
	band.BackgroundTransparency = 1
	band.ZIndex = 11
	band.Parent = booklet

	local lineTop = Instance.new("Frame")
	lineTop.Size = UDim2.new(1, 0, 0, 1)
	lineTop.BackgroundColor3 = COLORS.FoldOrnamentA
	lineTop.BackgroundTransparency = 0.25
	lineTop.BorderSizePixel = 0
	lineTop.ZIndex = 11
	lineTop.Parent = band

	local lineBot = Instance.new("Frame")
	lineBot.Position = UDim2.fromOffset(0, 11)
	lineBot.Size = UDim2.new(1, 0, 0, 1)
	lineBot.BackgroundColor3 = COLORS.FoldOrnamentA
	lineBot.BackgroundTransparency = 0.25
	lineBot.BorderSizePixel = 0
	lineBot.ZIndex = 11
	lineBot.Parent = band

	for idx = 0, 28 do
		local xPos = 4 + idx * 16
		local block = Instance.new("Frame")
		block.Position = UDim2.fromOffset(xPos, 2)
		block.Size = UDim2.fromOffset(12, 8)
		block.BackgroundColor3 = if idx % 2 == 0 then COLORS.FoldOrnamentA else COLORS.FoldOrnamentB
		block.BackgroundTransparency = 0.28
		block.BorderSizePixel = 0
		block.ZIndex = 11
		block.Parent = band

		local inner = Instance.new("Frame")
		inner.AnchorPoint = Vector2.new(0.5, 0.5)
		inner.Position = UDim2.fromScale(0.5, 0.5)
		inner.Size = UDim2.fromOffset(4, 4)
		inner.BackgroundColor3 = COLORS.PaperLight
		inner.BackgroundTransparency = 0.15
		inner.BorderSizePixel = 0
		inner.ZIndex = 12
		inner.Parent = block
	end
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

	-- CanvasGroup MUST keep BackgroundTransparency = 1 and NO UIGradient directly on it,
	-- otherwise Roblox multiplies child content by the gradient color!
	local cover = Instance.new("CanvasGroup")
	cover.Name = "PassportCover"
	cover.AnchorPoint = Vector2.new(0.5, 0.5)
	cover.Position = UDim2.new(.5,0,.5,-Theme.Layout.Row/2)
	cover.Size = UDim2.fromOffset(COVER_WIDTH, COVER_HEIGHT)
	cover.BackgroundTransparency = 1
	cover.BorderSizePixel = 0
	cover.GroupTransparency = 0
	cover.ZIndex = 2
	cover.Parent = gui

	local coverScale = Instance.new("UIScale")
	coverScale.Parent = cover
	shellScale = coverScale

	-- Burgundy Leather Cover Frame rendered safely as a child behind ParchmentBooklet
	local coverBacking = Instance.new("Frame")
	coverBacking.Name = "CoverBacking"
	coverBacking.Size = UDim2.fromScale(1, 1)
	coverBacking.BackgroundColor3 = Color3.new(1, 1, 1)
	coverBacking.BorderSizePixel = 0
	coverBacking.ZIndex = 1
	Theme.addCorner(coverBacking, UDim.new(0, 14))
	Theme.addStroke(coverBacking, COLORS.GoldTrim, 1.6, 0.18)
	coverBacking.Parent = cover

	local coverGrad = Instance.new("UIGradient")
	coverGrad.Rotation = 90
	coverGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLORS.LeatherTop),
		ColorSequenceKeypoint.new(1, COLORS.LeatherBottom),
	})
	coverGrad.Parent = coverBacking

	-- Swallow clicks inside cover bezel so clicking non-control paper doesn't trigger Backdrop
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
		closeBtn.BackgroundColor3 = COLORS.InkSerial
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

	-- Pale Rosy-Ivory RF Passport Booklet
	local booklet = Instance.new("Frame")
	booklet.Name = "ParchmentBooklet"
	booklet.Position = UDim2.fromOffset(8, 8)
	booklet.Size = UDim2.new(1, -16, 1, -16)
	booklet.BackgroundColor3 = Color3.new(1, 1, 1)
	booklet.BorderSizePixel = 0
	booklet.ClipsDescendants = true
	booklet.ZIndex = 3
	Theme.addCorner(booklet, UDim.new(0, 8))
	Theme.addStroke(booklet, COLORS.Rule, 1, 0.25)
	booklet.Parent = cover

	local paperGrad = Instance.new("UIGradient")
	paperGrad.Rotation = 18
	paperGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLORS.PaperLight),
		ColorSequenceKeypoint.new(0.5, COLORS.PaperMid),
		ColorSequenceKeypoint.new(1, COLORS.PaperDark),
	})
	paperGrad.Parent = booklet

	-- Faint security horizontal guilloche lines + pale "РОССИЯ" watermarks
	for i = 1, 26 do
		local line = Instance.new("Frame")
		line.Name = `Guilloche_{i}`
		line.Position = UDim2.new(0, 0, i / 27, 0)
		line.Size = UDim2.new(1, 0, 0, 1)
		line.BackgroundColor3 = COLORS.Guilloche
		line.BackgroundTransparency = 0.80
		line.BorderSizePixel = 0
		line.ZIndex = 3
		line.Parent = booklet
	end

	for _, wmY in { 148, 492 } do
		local wm = Instance.new("TextLabel")
		wm.BackgroundTransparency = 1
		wm.AnchorPoint = Vector2.new(0.5, 0.5)
		wm.Position = UDim2.fromOffset(230, wmY)
		wm.Size = UDim2.fromOffset(320, 44)
		wm.Font = Theme.Fonts.Bold
		wm.Text = "РОССИЯ"
		wm.TextColor3 = COLORS.Guilloche
		wm.TextTransparency = 0.87
		wm.TextSize = 36
		wm.ZIndex = 3
		wm.Parent = booklet
	end

	addHorizontalOrnamentFold(booklet)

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
	-- SPREAD 1 (Top Page 2: Issuance & Stamp | Bottom Page 3: Photo, Nick, Level, Money, MRZ)
	-- =========================================================================
	local sp1 = Instance.new("Frame")
	sp1.Name = "SpreadOne"
	sp1.Size = UDim2.fromScale(1, 1)
	sp1.BackgroundTransparency = 1
	sp1.Visible = true
	sp1.ZIndex = 4
	sp1.Parent = sHost
	spreadOne = sp1

	createVerticalSerial(sp1, 166)
	createVerticalSerial(sp1, 466)

	local p2 = Instance.new("Frame")
	p2.Name = "Page2_Top"
	p2.BackgroundTransparency = 1
	p2.Position = UDim2.fromOffset(18, 12)
	p2.Size = UDim2.fromOffset(412, 304)
	p2.ZIndex = 4
	p2.Parent = sp1

	local rfHeader = Instance.new("TextLabel")
	rfHeader.BackgroundTransparency = 1
	rfHeader.Size = UDim2.new(1, 0, 0, 22)
	rfHeader.Font = Theme.Fonts.Bold
	rfHeader.Text = "Р О С С И Й С К А Я   Ф Е Д Е Р А Ц И Я"
	rfHeader.TextColor3 = COLORS.InkHeading
	rfHeader.TextSize = 13
	rfHeader.ZIndex = 4
	rfHeader.Parent = p2

	createInlineRuledRow(p2, 32, 26, "Паспорт выдан", 86, "ОТДЕЛОМ ГСК «АВТОНОМЕР-ПРО»", 12)
	createInlineRuledRow(p2, 62, 24, "", 86, "ПО ГОР. МОСКВЕ · ГАРАЖНЫЙ КООПЕРАТИВ", 11)

	local rowIssue = Instance.new("Frame")
	rowIssue.BackgroundTransparency = 1
	rowIssue.Position = UDim2.fromOffset(0, 92)
	rowIssue.Size = UDim2.new(1, 0, 0, 28)
	rowIssue.ZIndex = 4
	rowIssue.Parent = p2

	local leftDateHost = Instance.new("Frame")
	leftDateHost.BackgroundTransparency = 1
	leftDateHost.Size = UDim2.new(0.49, 0, 1, 0)
	leftDateHost.Parent = rowIssue
	issueDateLabel = createInlineRuledRow(leftDateHost, 0, 28, "Дата выдачи", 74, "01.01.2026", 13)

	local rightCodeHost = Instance.new("Frame")
	rightCodeHost.BackgroundTransparency = 1
	rightCodeHost.Position = UDim2.fromScale(0.51, 0)
	rightCodeHost.Size = UDim2.new(0.49, 0, 1, 0)
	rightCodeHost.Parent = rowIssue
	createInlineRuledRow(rightCodeHost, 0, 28, "Код подразделения", 96, "770-077", 13)

	-- Officer calligraphic signature flourish on left (subtle ink strokes)
	local officerInk = Color3.fromRGB(46, 52, 70)
	local sigLoop = Instance.new("Frame")
	sigLoop.Position = UDim2.fromOffset(10, 152)
	sigLoop.Size = UDim2.fromOffset(34, 24)
	sigLoop.Rotation = -14
	sigLoop.BackgroundTransparency = 1
	sigLoop.ZIndex = 5
	Theme.addCorner(sigLoop, Theme.Radii.Pill)
	Theme.addStroke(sigLoop, officerInk, 1.3, 0.28)
	sigLoop.Parent = p2

	local tailSpecs = {
		{ x = 32, y = 166, w = 26, rot = -22 },
		{ x = 44, y = 162, w = 18, rot = 28 },
		{ x = 52, y = 164, w = 24, rot = -18 },
		{ x = 64, y = 164, w = 28, rot = 6 },
	}
	for _, ts in tailSpecs do
		local stroke = Instance.new("Frame")
		stroke.Position = UDim2.fromOffset(ts.x, ts.y)
		stroke.Size = UDim2.fromOffset(ts.w, 1.5)
		stroke.Rotation = ts.rot
		stroke.BackgroundColor3 = officerInk
		stroke.BackgroundTransparency = 0.28
		stroke.BorderSizePixel = 0
		stroke.ZIndex = 5
		stroke.Parent = p2
	end

	-- Official Circular MREO Crimson Stamp (central left-middle)
	local roundStamp = Instance.new("Frame")
	roundStamp.Name = "MreoRoundStamp"
	roundStamp.Position = UDim2.fromOffset(102, 136)
	roundStamp.Size = UDim2.fromOffset(108, 108)
	roundStamp.Rotation = -10
	roundStamp.BackgroundTransparency = 1
	roundStamp.ZIndex = 8
	Theme.addCorner(roundStamp, Theme.Radii.Pill)
	Theme.addStroke(roundStamp, COLORS.StampCrimson, 2.2, 0.22)
	roundStamp.Parent = p2

	local innerRing = Instance.new("Frame")
	innerRing.AnchorPoint = Vector2.new(0.5, 0.5)
	innerRing.Position = UDim2.fromScale(0.5, 0.5)
	innerRing.Size = UDim2.fromOffset(88, 88)
	innerRing.BackgroundTransparency = 1
	innerRing.ZIndex = 8
	Theme.addCorner(innerRing, Theme.Radii.Pill)
	Theme.addStroke(innerRing, COLORS.StampCrimson, 1, 0.30)
	innerRing.Parent = roundStamp

	local stampTxt = Instance.new("TextLabel")
	stampTxt.BackgroundTransparency = 1
	stampTxt.Size = UDim2.fromScale(1, 1)
	stampTxt.Font = Theme.Fonts.Bold
	stampTxt.Text = "ФЕДЕРАЛЬНАЯ СЛУЖБА\nГСК · МРЭО\nМ.П. 770-077"
	stampTxt.TextColor3 = COLORS.StampCrimson
	stampTxt.TextTransparency = 0.16
	stampTxt.TextSize = 9
	stampTxt.ZIndex = 8
	stampTxt.Parent = roundStamp

	-- Right column of Page 2: Personal Code rule + Holder Signature rule
	local codeLine = Instance.new("Frame")
	codeLine.Position = UDim2.fromOffset(238, 184)
	codeLine.Size = UDim2.fromOffset(168, 1)
	codeLine.BackgroundColor3 = COLORS.Rule
	codeLine.BackgroundTransparency = 0.3
	codeLine.BorderSizePixel = 0
	codeLine.ZIndex = 4
	codeLine.Parent = p2

	local codeCap = Instance.new("TextLabel")
	codeCap.BackgroundTransparency = 1
	codeCap.Position = UDim2.fromOffset(238, 187)
	codeCap.Size = UDim2.fromOffset(168, 13)
	codeCap.Font = Theme.Fonts.Regular
	codeCap.Text = "Личный код"
	codeCap.TextColor3 = COLORS.InkLabel
	codeCap.TextSize = 9
	codeCap.ZIndex = 4
	codeCap.Parent = p2

	local sigVal = Instance.new("TextLabel")
	sigVal.BackgroundTransparency = 1
	sigVal.Position = UDim2.fromOffset(238, 224)
	sigVal.Size = UDim2.fromOffset(168, 22)
	sigVal.Font = Theme.Fonts.SemiBold
	sigVal.Text = "/ Игрок /"
	sigVal.TextColor3 = COLORS.StampBlue
	sigVal.TextSize = 13
	sigVal.TextTruncate = Enum.TextTruncate.AtEnd
	sigVal.ZIndex = 5
	sigVal.Parent = p2
	signatureLabel = sigVal

	local sigLine = Instance.new("Frame")
	sigLine.Position = UDim2.fromOffset(238, 246)
	sigLine.Size = UDim2.fromOffset(168, 1)
	sigLine.BackgroundColor3 = COLORS.Rule
	sigLine.BackgroundTransparency = 0.3
	sigLine.BorderSizePixel = 0
	sigLine.ZIndex = 4
	sigLine.Parent = p2

	local sigCap = Instance.new("TextLabel")
	sigCap.BackgroundTransparency = 1
	sigCap.Position = UDim2.fromOffset(238, 249)
	sigCap.Size = UDim2.fromOffset(168, 13)
	sigCap.Font = Theme.Fonts.Regular
	sigCap.Text = "Личная подпись"
	sigCap.TextColor3 = COLORS.InkLabel
	sigCap.TextSize = 9
	sigCap.ZIndex = 4
	sigCap.Parent = p2

	local p2Footer = Instance.new("TextLabel")
	p2Footer.BackgroundTransparency = 1
	p2Footer.AnchorPoint = Vector2.new(0, 1)
	p2Footer.Position = UDim2.fromScale(0, 1)
	p2Footer.Size = UDim2.fromOffset(70, 16)
	p2Footer.Font = Theme.Fonts.Mono
	p2Footer.Text = "Стр. 2"
	p2Footer.TextColor3 = COLORS.InkLabel
	p2Footer.TextSize = 10
	p2Footer.TextXAlignment = Enum.TextXAlignment.Left
	p2Footer.ZIndex = 4
	p2Footer.Parent = p2

	-- Bottom Page 3: Photo + Nick + Level + Balance + Box + MRZ
	local p3 = Instance.new("Frame")
	p3.Name = "Page3_Bottom"
	p3.BackgroundTransparency = 1
	p3.Position = UDim2.fromOffset(18, 350)
	p3.Size = UDim2.fromOffset(412, 314)
	p3.ZIndex = 4
	p3.Parent = sp1

	addPlumRfSeal(p3, 370, 2)

	local pImg, pFallback = createOrnatePhotoFrame(p3, 0, 18)
	photoImage = pImg
	photoFallbackLabel = pFallback

	local fieldsRight = Instance.new("Frame")
	fieldsRight.Name = "IdentityFieldsRight"
	fieldsRight.BackgroundTransparency = 1
	fieldsRight.Position = UDim2.fromOffset(146, 20)
	fieldsRight.Size = UDim2.fromOffset(266, 186)
	fieldsRight.ZIndex = 4
	fieldsRight.Parent = p3

	-- Field 1: Nickname + @username
	local nRow = Instance.new("Frame")
	nRow.BackgroundTransparency = 1
	nRow.Position = UDim2.fromOffset(0, 0)
	nRow.Size = UDim2.new(1, 0, 0, 44)
	nRow.ZIndex = 4
	nRow.Parent = fieldsRight

	local nCap = Instance.new("TextLabel")
	nCap.BackgroundTransparency = 1
	nCap.Position = UDim2.fromOffset(0, 2)
	nCap.Size = UDim2.fromOffset(58, 16)
	nCap.Font = Theme.Fonts.Regular
	nCap.Text = "Никнейм"
	nCap.TextColor3 = COLORS.InkLabel
	nCap.TextSize = 10
	nCap.TextXAlignment = Enum.TextXAlignment.Left
	nCap.ZIndex = 4
	nCap.Parent = nRow

	local dName = Instance.new("TextLabel")
	dName.BackgroundTransparency = 1
	dName.Position = UDim2.fromOffset(62, 0)
	dName.Size = UDim2.new(1, -62, 0, 22)
	dName.Font = Theme.Fonts.Bold
	dName.Text = player.DisplayName
	dName.TextColor3 = COLORS.InkDark
	dName.TextSize = 17
	dName.TextXAlignment = Enum.TextXAlignment.Left
	dName.TextTruncate = Enum.TextTruncate.AtEnd
	dName.ZIndex = 5
	dName.Parent = nRow
	displayNameLabel = dName

	local uName = Instance.new("TextLabel")
	uName.BackgroundTransparency = 1
	uName.Position = UDim2.fromOffset(62, 23)
	uName.Size = UDim2.new(1, -62, 0, 15)
	uName.Font = Theme.Fonts.Mono
	uName.Text = `@{player.Name}`
	uName.TextColor3 = COLORS.InkLabel
	uName.TextSize = 11
	uName.TextXAlignment = Enum.TextXAlignment.Left
	uName.ZIndex = 4
	uName.Parent = nRow
	usernameLabel = uName

	local nRule = Instance.new("Frame")
	nRule.AnchorPoint = Vector2.new(0, 1)
	nRule.Position = UDim2.fromScale(0, 1)
	nRule.Size = UDim2.new(1, 0, 0, 1)
	nRule.BackgroundColor3 = COLORS.Rule
	nRule.BackgroundTransparency = 0.35
	nRule.BorderSizePixel = 0
	nRule.ZIndex = 4
	nRule.Parent = nRow

	-- Field 2: Level (ЛВЛ) + Rank Pill + XP Bar
	local lRow = Instance.new("Frame")
	lRow.BackgroundTransparency = 1
	lRow.Position = UDim2.fromOffset(0, 48)
	lRow.Size = UDim2.new(1, 0, 0, 56)
	lRow.ZIndex = 4
	lRow.Parent = fieldsRight

	local lCap = Instance.new("TextLabel")
	lCap.BackgroundTransparency = 1
	lCap.Position = UDim2.fromOffset(0, 4)
	lCap.Size = UDim2.fromOffset(58, 16)
	lCap.Font = Theme.Fonts.Regular
	lCap.Text = "Уровень"
	lCap.TextColor3 = COLORS.InkLabel
	lCap.TextSize = 10
	lCap.TextXAlignment = Enum.TextXAlignment.Left
	lCap.ZIndex = 4
	lCap.Parent = lRow

	local lVal = Instance.new("TextLabel")
	lVal.BackgroundTransparency = 1
	lVal.Position = UDim2.fromOffset(62, 2)
	lVal.Size = UDim2.fromOffset(102, 20)
	lVal.Font = Theme.Fonts.Bold
	lVal.Text = "Ур. 1"
	lVal.TextColor3 = COLORS.InkDark
	lVal.TextSize = 15
	lVal.TextXAlignment = Enum.TextXAlignment.Left
	lVal.ZIndex = 5
	lVal.Parent = lRow
	levelValueLabel = lVal

	local rBadge = Instance.new("Frame")
	rBadge.AnchorPoint = Vector2.new(1, 0)
	rBadge.Position = UDim2.new(1, 0, 0, 3)
	rBadge.AutomaticSize = Enum.AutomaticSize.X
	rBadge.Size = UDim2.fromOffset(0, 18)
	rBadge.BackgroundColor3 = COLORS.LeatherTop
	rBadge.BorderSizePixel = 0
	rBadge.ZIndex = 5
	Theme.addCorner(rBadge, Theme.Radii.Small)
	Theme.addPadding(rBadge, 2, 7)
	rBadge.Parent = lRow
	art(rBadge,33,-29,-3,20,20,7)

	local rBadgeLbl = Instance.new("TextLabel")
	rBadgeLbl.BackgroundTransparency = 1
	rBadgeLbl.AutomaticSize = Enum.AutomaticSize.X
	rBadgeLbl.Size = UDim2.fromScale(0, 1)
	rBadgeLbl.Font = Theme.Fonts.Bold
	rBadgeLbl.Text = "Новичок ГСК"
	rBadgeLbl.TextColor3 = COLORS.PaperLight
	rBadgeLbl.TextSize = 9
	rBadgeLbl.ZIndex = 6
	rBadgeLbl.Parent = rBadge
	rankBadgeLabel = rBadgeLbl

	local xpTrack = Instance.new("Frame")
	xpTrack.Position = UDim2.fromOffset(62, 26)
	xpTrack.Size = UDim2.new(1, -62, 0, 7)
	xpTrack.BackgroundColor3 = Color3.fromRGB(220, 208, 212)
	xpTrack.BorderSizePixel = 0
	xpTrack.ZIndex = 4
	Theme.addCorner(xpTrack, Theme.Radii.Pill)
	xpTrack.Parent = lRow

	local xpFill = Instance.new("Frame")
	xpFill.Size = UDim2.fromScale(0, 1)
	xpFill.BackgroundColor3 = Color3.fromRGB(184, 50, 72)
	xpFill.BorderSizePixel = 0
	xpFill.ZIndex = 5
	Theme.addCorner(xpFill, Theme.Radii.Pill)
	xpFill.Parent = xpTrack
	xpFillFrame = xpFill

	local xpLbl = Instance.new("TextLabel")
	xpLbl.BackgroundTransparency = 1
	xpLbl.Position = UDim2.fromOffset(62, 35)
	xpLbl.Size = UDim2.new(1, -62, 0, 14)
	xpLbl.Font = Theme.Fonts.Mono
	xpLbl.Text = "XP: 0 / 120"
	xpLbl.TextColor3 = COLORS.InkLabel
	xpLbl.TextSize = 10
	xpLbl.TextXAlignment = Enum.TextXAlignment.Left
	xpLbl.ZIndex = 4
	xpLbl.Parent = lRow
	xpDetailLabel = xpLbl

	local lRule = Instance.new("Frame")
	lRule.AnchorPoint = Vector2.new(0, 1)
	lRule.Position = UDim2.fromScale(0, 1)
	lRule.Size = UDim2.new(1, 0, 0, 1)
	lRule.BackgroundColor3 = COLORS.Rule
	lRule.BackgroundTransparency = 0.35
	lRule.BorderSizePixel = 0
	lRule.ZIndex = 4
	lRule.Parent = lRow

	-- Field 3: Money (Деньги)
	balanceLabel = createInlineRuledRow(fieldsRight, 110, 34, "Деньги", 58, "0 ₽", 18, COLORS.InkMoney)

	-- Field 4: Box (Гараж)
	boxLabel = createInlineRuledRow(fieldsRight, 148, 30, "Гараж", 58, "Не закреплён", 13)

	-- Authentic Off-White Full-Width MRZ Band (above bottom curl area)
	local mrzBand = Instance.new("Frame")
	mrzBand.Name = "MrzBand"
	mrzBand.Position = UDim2.fromOffset(-18, 214)
	mrzBand.Size = UDim2.new(1, 64, 0, 50)
	mrzBand.BackgroundColor3 = COLORS.MrzBg
	mrzBand.BorderSizePixel = 0
	mrzBand.ZIndex = 6
	Theme.addPadding(mrzBand, 6, 20)
	mrzBand.Parent = p3

	local mrzRule = Instance.new("Frame")
	mrzRule.Position = UDim2.fromOffset(-20, -6)
	mrzRule.Size = UDim2.new(1, 40, 0, 1)
	mrzRule.BackgroundColor3 = COLORS.Rule
	mrzRule.BackgroundTransparency = 0.45
	mrzRule.BorderSizePixel = 0
	mrzRule.ZIndex = 6
	mrzRule.Parent = mrzBand

	local mrz1 = Instance.new("TextLabel")
	mrz1.BackgroundTransparency = 1
	mrz1.Position = UDim2.fromOffset(0, 0)
	mrz1.Size = UDim2.new(1, 0, 0, 17)
	mrz1.Font = Theme.Fonts.Mono
	mrz1.Text = "PNRUSIGROK<<<<<<<<<<<<<<<<<<<<<<<<<<<"
	mrz1.TextColor3 = COLORS.InkDark
	mrz1.TextSize = 12
	mrz1.TextXAlignment = Enum.TextXAlignment.Left
	mrz1.TextTruncate = Enum.TextTruncate.AtEnd
	mrz1.ZIndex = 7
	mrz1.Parent = mrzBand
	mrzLineOne = mrz1

	local mrz2 = Instance.new("TextLabel")
	mrz2.BackgroundTransparency = 1
	mrz2.Position = UDim2.fromOffset(0, 19)
	mrz2.Size = UDim2.new(1, 0, 0, 17)
	mrz2.Font = Theme.Fonts.Mono
	mrz2.Text = "7726000001RUS001<<<<<<<<<<<<<<<<<<02"
	mrz2.TextColor3 = COLORS.InkDark
	mrz2.TextSize = 12
	mrz2.TextXAlignment = Enum.TextXAlignment.Left
	mrz2.TextTruncate = Enum.TextTruncate.AtEnd
	mrz2.ZIndex = 7
	mrz2.Parent = mrzBand
	mrzLineTwo = mrz2

	local p3Footer = Instance.new("TextLabel")
	p3Footer.BackgroundTransparency = 1
	p3Footer.AnchorPoint = Vector2.new(0, 1)
	p3Footer.Position = UDim2.fromScale(0, 1)
	p3Footer.Size = UDim2.fromOffset(145, 16)
	p3Footer.Font = Theme.Fonts.Mono
	p3Footer.Text = "Стр. 3 · Осн. лист"
	p3Footer.TextColor3 = COLORS.InkLabel
	p3Footer.TextSize = 10
	p3Footer.TextXAlignment = Enum.TextXAlignment.Left
	p3Footer.ZIndex = 4
	p3Footer.Parent = p3

	createCurledCornerButton(sp1, "Right", "Стр. 4-5 >", function()
		flipToPage(2)
	end)

	-- =========================================================================
	-- SPREAD 2 (Top Page 4: Account Stats | Bottom Page 5: Collection & Equipment)
	-- =========================================================================
	local sp2 = Instance.new("Frame")
	sp2.Name = "SpreadTwo"
	sp2.Size = UDim2.fromScale(1, 1)
	sp2.BackgroundTransparency = 1
	sp2.Visible = false
	sp2.ZIndex = 4
	sp2.Parent = sHost
	spreadTwo = sp2

	createVerticalSerial(sp2, 166)
	createVerticalSerial(sp2, 466)

	local p4 = Instance.new("Frame")
	p4.Name = "Page4_Top"
	p4.BackgroundTransparency = 1
	p4.Position = UDim2.fromOffset(18, 12)
	p4.Size = UDim2.fromOffset(412, 304)
	p4.ZIndex = 4
	p4.Parent = sp2

	local p4Header = Instance.new("TextLabel")
	p4Header.BackgroundTransparency = 1
	p4Header.Size = UDim2.new(1, 0, 0, 22)
	p4Header.Font = Theme.Fonts.Bold
	p4Header.Text = "С В Е Д Е Н И Я   О Б   А К К А У Н Т Е"
	p4Header.TextColor3 = COLORS.InkHeading
	p4Header.TextSize = 12
	p4Header.ZIndex = 4
	p4Header.Parent = p4

	-- Rectangular Blue Ink Registration Stamp on top-right
	local blueStamp = Instance.new("Frame")
	blueStamp.Name = "BlueRegistrationStamp"
	blueStamp.AnchorPoint = Vector2.new(1, 0)
	blueStamp.Position = UDim2.fromOffset(408, 30)
	blueStamp.Size = UDim2.fromOffset(160, 38)
	blueStamp.Rotation = -3
	blueStamp.BackgroundTransparency = 1
	blueStamp.ZIndex = 8
	Theme.addCorner(blueStamp, UDim.new(0, 4))
	Theme.addStroke(blueStamp, COLORS.StampBlue, 1.5, 0.22)
	blueStamp.Parent = p4

	local bStampLbl = Instance.new("TextLabel")
	bStampLbl.BackgroundTransparency = 1
	bStampLbl.Size = UDim2.fromScale(1, 1)
	bStampLbl.Font = Theme.Fonts.Bold
	bStampLbl.Text = "ЗАРЕГИСТРИРОВАН · ГСК РФ\n01.01.2026"
	bStampLbl.TextColor3 = COLORS.StampBlue
	bStampLbl.TextTransparency = 0.12
	bStampLbl.TextSize = 9
	bStampLbl.ZIndex = 9
	bStampLbl.Parent = blueStamp
	regStampDateLabel = bStampLbl

	statRegDateLabel = createInlineRuledRow(p4, 34, 34, "Начало учёта", 124, "01.01.2026", 13)
	statRolledLabel = createInlineRuledRow(p4, 74, 36, "Всего круток", 124, "0", 15)
	statSoldLabel = createInlineRuledRow(p4, 116, 36, "Продано номеров", 124, "0", 15)
	statEarnedLabel = createInlineRuledRow(p4, 158, 36, "Всего заработано", 124, "0 ₽", 15, COLORS.InkMoney)
	statSpentLabel = createInlineRuledRow(p4, 200, 36, "Всего потрачено", 124, "0 ₽", 15, COLORS.InkSpent)
	statBalanceLabel = createInlineRuledRow(p4, 242, 36, "Текущий баланс", 124, "0 ₽", 15, COLORS.InkMoney)

	local p4Footer = Instance.new("TextLabel")
	p4Footer.BackgroundTransparency = 1
	p4Footer.AnchorPoint = Vector2.new(0, 1)
	p4Footer.Position = UDim2.fromScale(0, 1)
	p4Footer.Size = UDim2.fromOffset(120, 16)
	p4Footer.Font = Theme.Fonts.Mono
	p4Footer.Text = "Стр. 4 · Аккаунт"
	p4Footer.TextColor3 = COLORS.InkLabel
	p4Footer.TextSize = 10
	p4Footer.TextXAlignment = Enum.TextXAlignment.Left
	p4Footer.ZIndex = 4
	p4Footer.Parent = p4

	-- Bottom Page 5: Collection & Equipment Statistics
	local p5 = Instance.new("Frame")
	p5.Name = "Page5_Bottom"
	p5.BackgroundTransparency = 1
	p5.Position = UDim2.fromOffset(18, 350)
	p5.Size = UDim2.fromOffset(412, 314)
	p5.ZIndex = 4
	p5.Parent = sp2

	local p5Header = Instance.new("TextLabel")
	p5Header.BackgroundTransparency = 1
	p5Header.Size = UDim2.new(1, -44, 0, 22)
	p5Header.Font = Theme.Fonts.Bold
	p5Header.Text = "У Ч Ё Т   Н О М Е Р О В   И   Б О К С А"
	p5Header.TextColor3 = COLORS.InkHeading
	p5Header.TextSize = 12
	p5Header.ZIndex = 4
	p5Header.Parent = p5

	addPlumRfSeal(p5, 370, 2)

	colGarageLabel = createInlineRuledRow(p5, 30, 32, "Номера в гараже", 124, "0", 13)
	colVaultLabel = createInlineRuledRow(p5, 67, 32, "В подвале (ящики)", 124, "0", 13)
	colTotalLabel = createInlineRuledRow(p5, 104, 32, "Всего в коллекции", 124, "0 ном.", 14)
	colBestPlateLabel = createInlineRuledRow(p5, 141, 32, "Лучший номер", 124, "Пока нет", 13, COLORS.InkSerial)
	colUpgradesLabel = createInlineRuledRow(p5, 178, 32, "Оборудование бокса", 124, "Пресс ×1 · Авто 0", 12)
	colPerksLabel = createInlineRuledRow(p5, 215, 32, "Перки уровня", 124, "С 5 уровня", 12, COLORS.InkMoney)

	local validBadge = Instance.new("Frame")
	validBadge.AnchorPoint = Vector2.new(1, 1)
	validBadge.Position = UDim2.new(1, 0, 1, -24)
	validBadge.Size = UDim2.fromOffset(214, 24)
	validBadge.BackgroundTransparency = 1
	validBadge.ZIndex = 4
	Theme.addCorner(validBadge, UDim.new(0, 4))
	Theme.addStroke(validBadge, COLORS.StampCrimson, 1.2, 0.25)
	validBadge.Parent = p5

	local validLbl = Instance.new("TextLabel")
	validLbl.BackgroundTransparency = 1
	validLbl.Size = UDim2.fromScale(1, 1)
	validLbl.Font = Theme.Fonts.Bold
	validLbl.Text = "ПАСПОРТ ДЕЙСТВИТЕЛЕН БЕССРОЧНО"
	validLbl.TextColor3 = COLORS.StampCrimson
	validLbl.TextSize = 9
	validLbl.ZIndex = 4
	validLbl.Parent = validBadge

	local p5Footer = Instance.new("TextLabel")
	p5Footer.BackgroundTransparency = 1
	p5Footer.AnchorPoint = Vector2.new(1, 1)
	p5Footer.Position = UDim2.fromScale(1, 1)
	p5Footer.Size = UDim2.fromOffset(70, 16)
	p5Footer.Font = Theme.Fonts.Mono
	p5Footer.Text = "Стр. 5"
	p5Footer.TextColor3 = COLORS.InkLabel
	p5Footer.TextSize = 10
	p5Footer.TextXAlignment = Enum.TextXAlignment.Right
	p5Footer.ZIndex = 4
	p5Footer.Parent = p5

	createCurledCornerButton(sp2, "Left", "< Стр. 2-3", function()
		flipToPage(1)
	end)

	-- Async Avatar HeadShot load for Page 3 photo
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

	local K=require(UIRoot.Views.DashboardKit)
	local L=Theme.Layout
	local controls=K.box(gui,0,0,0,L.Touch,K.base,L.Radius)
	controls.AnchorPoint=Vector2.new(.5,0)
	controls.Size=UDim2.new(1,-2*L.Gap,0,L.Touch)
	controls.ZIndex=20
	local limit=Instance.new("UISizeConstraint",controls)
	limit.MaxSize=Vector2.new(COVER_WIDTH,L.Touch)
	rail=controls
	local tabs=K.box(controls,0,0,0,0,K.base)
	tabs.BackgroundTransparency=1
	tabs.Size=UDim2.new(1,-L.Row,1,0)
	for i,caption in {"Паспорт","Статистика"} do
		local tab=K.button(tabs,0,0,0,0,caption,K.raised,function() flipToPage(i) end)
		tab.Size=UDim2.new(.5,-4,1,0)
		tab.Position=UDim2.fromScale((i-1)/2,0)
		local line=K.box(tab,L.Gap,L.Touch-4,0,3,K.gold,2)
		line.Size=UDim2.new(1,-2*L.Gap,0,3)
		line.ZIndex=7
		indicators[i]=line
	end
	local exit=K.button(controls,0,0,L.Touch,L.Touch,"X",Theme.Colors.Danger,function()
		if callbacks then callbacks.onCloseRequested() end
	end)
	exit.Position=UDim2.new(1,-L.Touch,0,0)
	closeBtn.Visible=false
	gui.Parent = playerGui
	screenGui = gui
	backdrop = bg
	coverGroup = cover

	if unbindViewport then
		unbindViewport()
	end
	unbindViewport = Theme.bindViewportChanged(updateResponsiveScale)
	gui.Destroying:Connect(function() if unbindViewport then unbindViewport() end end)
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

	-- Spread 1: Page 3 (Nick, Level, Balance, Box, MRZ)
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
		levelValueLabel.Text = `Ур. {lvl}`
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
		mrzLineOne.Text = `PNRUS{cleanName}<<<<<<<<<`
	end
	if mrzLineTwo then
		mrzLineTwo.Text = `7726{cleanId}RUS{cleanLvl}<<<<<<<<<<<<<<<<02`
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
		colUpgradesLabel.Text = `Пресс ×{snapshot.upgrades.multiRoll} · Авто {snapshot.upgrades.autoRoll} · Скуп {snapshot.upgrades.autoSell} | Стел.{unlockedRack} Стен.{unlockedWall}`
	end
	if colPerksLabel then
		colPerksLabel.Text = formatLevelPerksLine(lvl)
	end
end

--- Flips programmatically to Spread 1 or Spread 2 (also useful for verification).
function PassportWindow.setPage(pageIndex: number)
	if not screenGui then
		return
	end
	isFlipping = false
	applyPageVisibilityImmediate(if pageIndex == 2 then 2 else 1)
	if spreadHost and spreadScale then
		spreadHost.GroupTransparency = 0
		spreadScale.Scale = 1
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
		Position = UDim2.new(.5,0,.5,-Theme.Layout.Row/2),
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
