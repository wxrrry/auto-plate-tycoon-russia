--!strict
--[[
	AutoIcons: Chunky, colorful, toy-style procedural UI icons that scale cleanly
	from tiny chips (16px) up to giant casual simulator button graphics (70-80% button area).
]]

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)

export type IconKind =
	"Plate"
	| "Gauge"
	| "Turbo"
	| "Wrench"
	| "Garage"
	| "Stats"
	| "Coin"
	| "Key"
	| "Sell"
	| "Rack"
	| "Wall"
	| "Filter"
	| "Question"
	| "Teleport"
	| "Trophy"
	| "Lock"
	| "Play"
	| "Info"
	| "Star"
	| "Passport"

local AutoIcons = {}

local function addBox(
	parent: GuiObject,
	name: string,
	size: UDim2,
	pos: UDim2,
	color: Color3,
	radiusScale: number?,
	rotation: number?,
	anchor: Vector2?
): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = size
	f.Position = pos
	if anchor then
		f.AnchorPoint = anchor
	end
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Rotation = rotation or 0
	if radiusScale and radiusScale > 0 then
		Theme.addCorner(f, UDim.new(radiusScale, 0))
	end
	f.Parent = parent
	return f
end

local function addDarkOutline(parent: GuiObject, thickness: number?, color: Color3?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Color3.fromRGB(16, 24, 38)
	stroke.Thickness = thickness or 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
end

--- Creates a proportional chunky vector icon Frame sized `size x size`.
function AutoIcons.create(kind: IconKind, size: number, accentColor: Color3?): Frame
	local root = Instance.new("Frame")
	root.Name = `Icon_{kind}`
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(size, size)

	local accent = accentColor or Theme.Colors.AccentAmber
	local strokeThick = math.max(1.5, math.floor(size * 0.045))

	if kind == "Plate" then
		local plate = addBox(
			root,
			"PlateBody",
			UDim2.fromScale(0.92, 0.44),
			UDim2.fromScale(0.5, 0.5),
			Color3.fromRGB(250, 252, 255),
			0.22,
			-4,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(plate, strokeThick, Color3.fromRGB(18, 26, 40))
		-- Shine strip
		addBox(plate, "Shine", UDim2.fromScale(0.88, 0.16), UDim2.fromScale(0.06, 0.08), Color3.fromRGB(255, 255, 255), 0.5)
		-- Divider
		addBox(plate, "Divider", UDim2.fromScale(0.04, 1), UDim2.fromScale(0.68, 0), Color3.fromRGB(20, 26, 36))
		-- Mini Russian flag
		addBox(plate, "FlagW", UDim2.fromScale(0.20, 0.12), UDim2.fromScale(0.75, 0.54), Color3.fromRGB(245, 247, 252))
		addBox(plate, "FlagB", UDim2.fromScale(0.20, 0.12), UDim2.fromScale(0.75, 0.66), Color3.fromRGB(28, 92, 224))
		addBox(plate, "FlagR", UDim2.fromScale(0.20, 0.12), UDim2.fromScale(0.75, 0.78), Color3.fromRGB(224, 48, 56))
		-- Bold mock digits
		addBox(plate, "D1", UDim2.fromScale(0.11, 0.44), UDim2.fromScale(0.10, 0.28), Color3.fromRGB(18, 24, 34), 0.35)
		addBox(plate, "D2", UDim2.fromScale(0.11, 0.44), UDim2.fromScale(0.25, 0.28), Color3.fromRGB(18, 24, 34), 0.35)
		addBox(plate, "D3", UDim2.fromScale(0.11, 0.44), UDim2.fromScale(0.40, 0.28), Color3.fromRGB(18, 24, 34), 0.35)
		addBox(plate, "Reg", UDim2.fromScale(0.16, 0.28), UDim2.fromScale(0.77, 0.14), accent, 0.35)
	elseif kind == "Gauge" or kind == "Play" then
		-- Colorful playful speedometer / spin dial
		local outer = addBox(
			root,
			"DialOuter",
			UDim2.fromScale(0.88, 0.88),
			UDim2.fromScale(0.5, 0.5),
			Color3.fromRGB(36, 52, 82),
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(outer, strokeThick, Color3.fromRGB(16, 22, 34))
		local inner = addBox(
			outer,
			"DialFace",
			UDim2.fromScale(0.8, 0.8),
			UDim2.fromScale(0.5, 0.5),
			Color3.fromRGB(24, 36, 58),
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
		-- Colored arc segments (green / amber / red)
		addBox(inner, "ArcL", UDim2.fromScale(0.22, 0.14), UDim2.fromScale(0.16, 0.45), Theme.Colors.Success, 0.5, -55)
		addBox(inner, "ArcM", UDim2.fromScale(0.24, 0.14), UDim2.fromScale(0.38, 0.14), Theme.Colors.AccentAmber, 0.5, 0)
		addBox(inner, "ArcR", UDim2.fromScale(0.22, 0.14), UDim2.fromScale(0.62, 0.45), Theme.Colors.Danger, 0.5, 55)
		-- Bright needle
		addBox(
			inner,
			"Needle",
			UDim2.fromScale(0.42, 0.12),
			UDim2.fromScale(0.52, 0.52),
			Theme.Colors.AccentAmber,
			0.5,
			-38,
			Vector2.new(0.15, 0.5)
		)
		local hub = addBox(
			inner,
			"Hub",
			UDim2.fromScale(0.24, 0.24),
			UDim2.fromScale(0.5, 0.56),
			Color3.fromRGB(250, 252, 255),
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(hub, math.max(1, strokeThick * 0.6))
	elseif kind == "Turbo" then
		-- Juicy golden-emerald lightning bolt + ring
		local circle = addBox(
			root,
			"Badge",
			UDim2.fromScale(0.88, 0.88),
			UDim2.fromScale(0.5, 0.5),
			Theme.Colors.Success,
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(circle, strokeThick, Color3.fromRGB(16, 62, 34))
		addBox(
			circle,
			"BoltTop",
			UDim2.fromScale(0.28, 0.46),
			UDim2.fromScale(0.47, 0.36),
			Color3.fromRGB(255, 224, 66),
			0.25,
			22,
			Vector2.new(0.5, 0.5)
		)
		addBox(
			circle,
			"BoltBot",
			UDim2.fromScale(0.28, 0.46),
			UDim2.fromScale(0.53, 0.64),
			Color3.fromRGB(255, 224, 66),
			0.25,
			22,
			Vector2.new(0.5, 0.5)
		)
	elseif kind == "Wrench" then
		-- Bright cyan & silver chunky toy wrench
		local handle = addBox(
			root,
			"Handle",
			UDim2.fromScale(0.26, 0.72),
			UDim2.fromScale(0.52, 0.54),
			Color3.fromRGB(92, 198, 255),
			0.45,
			40,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(handle, strokeThick, Color3.fromRGB(18, 42, 74))
		local head = addBox(
			root,
			"Head",
			UDim2.fromScale(0.44, 0.44),
			UDim2.fromScale(0.7, 0.28),
			Color3.fromRGB(235, 244, 255),
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(head, strokeThick, Color3.fromRGB(18, 42, 74))
		addBox(
			head,
			"Mouth",
			UDim2.fromScale(0.45, 0.52),
			UDim2.fromScale(0.72, 0.32),
			Color3.fromRGB(26, 38, 60),
			0.2,
			40,
			Vector2.new(0.5, 0.5)
		)
		local knob = addBox(
			root,
			"Tail",
			UDim2.fromScale(0.28, 0.28),
			UDim2.fromScale(0.26, 0.78),
			Color3.fromRGB(255, 204, 42),
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(knob, math.max(1, strokeThick * 0.7))
	elseif kind == "Garage" then
		-- Colorful cute garage box (bright red/orange roof, sky-blue walls, striped door)
		local body = addBox(
			root,
			"Body",
			UDim2.fromScale(0.78, 0.56),
			UDim2.fromScale(0.5, 0.66),
			Color3.fromRGB(72, 152, 248),
			0.18,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(body, strokeThick, Color3.fromRGB(16, 28, 52))
		local roof = addBox(
			root,
			"Roof",
			UDim2.fromScale(0.92, 0.24),
			UDim2.fromScale(0.5, 0.30),
			Color3.fromRGB(246, 86, 76),
			0.35,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(roof, strokeThick, Color3.fromRGB(72, 18, 22))
		local door = addBox(
			body,
			"Door",
			UDim2.fromScale(0.68, 0.66),
			UDim2.fromScale(0.5, 0.68),
			Color3.fromRGB(245, 249, 255),
			0.14,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(door, math.max(1, strokeThick * 0.6))
		addBox(door, "Slat1", UDim2.fromScale(0.84, 0.14), UDim2.fromScale(0.08, 0.22), Color3.fromRGB(168, 192, 226), 0.4)
		addBox(door, "Slat2", UDim2.fromScale(0.84, 0.14), UDim2.fromScale(0.08, 0.54), Color3.fromRGB(168, 192, 226), 0.4)
	elseif kind == "Stats" or kind == "Trophy" then
		-- Bright toy podium / RGB chart bars + golden star cap
		local b1 = addBox(
			root,
			"Bar1",
			UDim2.fromScale(0.22, 0.38),
			UDim2.fromScale(0.2, 0.88),
			Theme.Colors.Info,
			0.25,
			0,
			Vector2.new(0.5, 1)
		)
		addDarkOutline(b1, strokeThick)
		local b2 = addBox(
			root,
			"Bar2",
			UDim2.fromScale(0.24, 0.72),
			UDim2.fromScale(0.5, 0.88),
			Theme.Colors.AccentAmber,
			0.25,
			0,
			Vector2.new(0.5, 1)
		)
		addDarkOutline(b2, strokeThick)
		local b3 = addBox(
			root,
			"Bar3",
			UDim2.fromScale(0.22, 0.54),
			UDim2.fromScale(0.8, 0.88),
			Theme.Colors.Success,
			0.25,
			0,
			Vector2.new(0.5, 1)
		)
		addDarkOutline(b3, strokeThick)
		-- Gold crown dot on tallest bar
		local crown = addBox(
			root,
			"TopStar",
			UDim2.fromScale(0.18, 0.18),
			UDim2.fromScale(0.5, 0.10),
			Color3.fromRGB(255, 232, 110),
			0.5,
			45,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(crown, math.max(1, strokeThick * 0.6))
	elseif kind == "Coin" then
		-- Chunky shiny golden ₽ coin
		local outer = addBox(
			root,
			"Outer",
			UDim2.fromScale(0.88, 0.88),
			UDim2.fromScale(0.5, 0.5),
			Color3.fromRGB(255, 196, 36),
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(outer, strokeThick, Color3.fromRGB(122, 74, 8))
		local inner = addBox(
			outer,
			"Inner",
			UDim2.fromScale(0.74, 0.74),
			UDim2.fromScale(0.5, 0.5),
			Color3.fromRGB(255, 224, 84),
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
		local glyph = Instance.new("TextLabel")
		glyph.Name = "RubGlyph"
		glyph.BackgroundTransparency = 1
		glyph.Size = UDim2.fromScale(1, 1)
		glyph.Text = "₽"
		glyph.TextScaled = true
		glyph.TextColor3 = Color3.fromRGB(118, 66, 8)
		glyph.Font = Theme.Fonts.Bold
		glyph.Parent = inner
	elseif kind == "Key" or kind == "Lock" then
		-- Friendly chunky golden/amber padlock
		local shackle = addBox(
			root,
			"Shackle",
			UDim2.fromScale(0.48, 0.44),
			UDim2.fromScale(0.5, 0.34),
			Color3.fromRGB(220, 232, 248),
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(shackle, strokeThick, Color3.fromRGB(36, 48, 68))
		addBox(
			shackle,
			"Hole",
			UDim2.fromScale(0.52, 0.58),
			UDim2.fromScale(0.5, 0.56),
			Color3.fromRGB(28, 40, 62),
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
		local body = addBox(
			root,
			"PadBody",
			UDim2.fromScale(0.68, 0.52),
			UDim2.fromScale(0.5, 0.66),
			accent,
			0.24,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(body, strokeThick, Color3.fromRGB(58, 42, 12))
		addBox(
			body,
			"Keyhole",
			UDim2.fromScale(0.18, 0.38),
			UDim2.fromScale(0.5, 0.52),
			Color3.fromRGB(30, 24, 12),
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
	elseif kind == "Sell" then
		-- Toy shopping price tag / cash emblem
		local tag = addBox(
			root,
			"PriceTag",
			UDim2.fromScale(0.64, 0.64),
			UDim2.fromScale(0.5, 0.5),
			Theme.Colors.AccentAmber,
			0.24,
			45,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(tag, strokeThick, Color3.fromRGB(112, 64, 10))
		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.fromScale(0.85, 0.85)
		lbl.Position = UDim2.fromScale(0.5, 0.5)
		lbl.AnchorPoint = Vector2.new(0.5, 0.5)
		lbl.Rotation = -45
		lbl.Text = "₽"
		lbl.TextScaled = true
		lbl.TextColor3 = Color3.fromRGB(92, 48, 8)
		lbl.Font = Theme.Fonts.Bold
		lbl.Parent = tag
	elseif kind == "Rack" then
		-- Colorful shelf rack with 2 mini plates
		local frame = addBox(
			root,
			"RackFrame",
			UDim2.fromScale(0.82, 0.78),
			UDim2.fromScale(0.5, 0.5),
			Color3.fromRGB(52, 74, 114),
			0.18,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(frame, strokeThick)
		addBox(frame, "Slot1", UDim2.fromScale(0.76, 0.22), UDim2.fromScale(0.5, 0.28), Color3.fromRGB(246, 250, 255), 0.35, 0, Vector2.new(0.5, 0.5))
		addBox(frame, "Slot2", UDim2.fromScale(0.76, 0.22), UDim2.fromScale(0.5, 0.68), Theme.Colors.AccentAmber, 0.35, 0, Vector2.new(0.5, 0.5))
	elseif kind == "Wall" then
		-- Trophy wall plaque
		local wall = addBox(
			root,
			"WallPlaque",
			UDim2.fromScale(0.86, 0.64),
			UDim2.fromScale(0.5, 0.5),
			Color3.fromRGB(168, 114, 248),
			0.22,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(wall, strokeThick, Color3.fromRGB(58, 28, 110))
		local inner = addBox(
			wall,
			"GoldPlate",
			UDim2.fromScale(0.72, 0.54),
			UDim2.fromScale(0.5, 0.5),
			Color3.fromRGB(255, 222, 82),
			0.3,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(inner, math.max(1, strokeThick * 0.6))
	elseif kind == "Filter" then
		addBox(root, "F1", UDim2.fromScale(0.82, 0.16), UDim2.fromScale(0.5, 0.24), accent, 0.5, 0, Vector2.new(0.5, 0.5))
		addBox(root, "F2", UDim2.fromScale(0.56, 0.16), UDim2.fromScale(0.5, 0.50), Theme.Colors.Info, 0.5, 0, Vector2.new(0.5, 0.5))
		addBox(root, "F3", UDim2.fromScale(0.32, 0.16), UDim2.fromScale(0.5, 0.76), Theme.Colors.Success, 0.5, 0, Vector2.new(0.5, 0.5))
	elseif kind == "Question" then
		local badge = addBox(
			root,
			"Badge",
			UDim2.fromScale(0.88, 0.88),
			UDim2.fromScale(0.5, 0.5),
			Theme.Colors.Info,
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(badge, strokeThick, Color3.fromRGB(18, 52, 92))
		local q = Instance.new("TextLabel")
		q.BackgroundTransparency = 1
		q.Size = UDim2.fromScale(0.82, 0.82)
		q.Position = UDim2.fromScale(0.5, 0.5)
		q.AnchorPoint = Vector2.new(0.5, 0.5)
		q.Text = "?"
		q.TextScaled = true
		q.TextColor3 = Color3.fromRGB(255, 255, 255)
		q.Font = Theme.Fonts.Bold
		q.Parent = badge
	elseif kind == "Info" then
		local badge = addBox(
			root,
			"InfoCircle",
			UDim2.fromScale(0.84, 0.84),
			UDim2.fromScale(0.5, 0.5),
			accent,
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(badge, strokeThick, Color3.fromRGB(20, 26, 36))
		local iLbl = Instance.new("TextLabel")
		iLbl.BackgroundTransparency = 1
		iLbl.Size = UDim2.fromScale(0.75, 0.82)
		iLbl.Position = UDim2.fromScale(0.5, 0.5)
		iLbl.AnchorPoint = Vector2.new(0.5, 0.5)
		iLbl.Text = "i"
		iLbl.TextScaled = true
		iLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
		iLbl.Font = Theme.Fonts.Bold
		iLbl.Parent = badge
	elseif kind == "Star" then
		-- Vector star emblem (never tofu glyph in Gotham)
		local d1 = addBox(root, "D1", UDim2.fromScale(0.66, 0.66), UDim2.fromScale(0.5, 0.5), accent, 0.14, 0, Vector2.new(0.5, 0.5))
		addBox(root, "D2", UDim2.fromScale(0.66, 0.66), UDim2.fromScale(0.5, 0.5), accent, 0.14, 45, Vector2.new(0.5, 0.5))
		d1.BorderSizePixel = 0
	elseif kind == "Passport" then
		-- Russian burgundy passport booklet with spine crease and gold emblem
		local cover = addBox(
			root,
			"PassportCover",
			UDim2.fromScale(0.68, 0.88),
			UDim2.fromScale(0.5, 0.5),
			Color3.fromRGB(140, 29, 46),
			0.14,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(cover, strokeThick, Color3.fromRGB(58, 11, 20))
		addBox(cover, "SpineCrease", UDim2.fromScale(0.08, 0.92), UDim2.fromScale(0.07, 0.04), Color3.fromRGB(92, 16, 28), 0.1)
		local gold = Color3.fromRGB(240, 199, 94)
		addBox(cover, "TopBar", UDim2.fromScale(0.58, 0.08), UDim2.fromScale(0.55, 0.20), gold, 0.4, 0, Vector2.new(0.5, 0.5))
		local emblem = addBox(cover, "Emblem", UDim2.fromScale(0.32, 0.28), UDim2.fromScale(0.55, 0.48), gold, 0.25, 0, Vector2.new(0.5, 0.5))
		addBox(emblem, "EmblemInner", UDim2.fromScale(0.52, 0.52), UDim2.fromScale(0.5, 0.5), Color3.fromRGB(140, 29, 46), 0.3, 0, Vector2.new(0.5, 0.5))
		addBox(cover, "BottomBar1", UDim2.fromScale(0.52, 0.07), UDim2.fromScale(0.55, 0.74), gold, 0.4, 0, Vector2.new(0.5, 0.5))
		addBox(cover, "BottomBar2", UDim2.fromScale(0.38, 0.06), UDim2.fromScale(0.55, 0.85), gold, 0.4, 0, Vector2.new(0.5, 0.5))
	elseif kind == "Teleport" then
		-- Bright cyan portal swirl + white fast arrow
		local portal = addBox(
			root,
			"Portal",
			UDim2.fromScale(0.88, 0.88),
			UDim2.fromScale(0.5, 0.5),
			Theme.Colors.PrimaryAccent,
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
		addDarkOutline(portal, strokeThick, Color3.fromRGB(16, 48, 96))
		addBox(
			portal,
			"Shaft",
			UDim2.fromScale(0.5, 0.18),
			UDim2.fromScale(0.44, 0.5),
			Color3.fromRGB(255, 255, 255),
			0.5,
			0,
			Vector2.new(0.5, 0.5)
		)
		addBox(
			portal,
			"HeadTop",
			UDim2.fromScale(0.32, 0.16),
			UDim2.fromScale(0.62, 0.41),
			Color3.fromRGB(255, 255, 255),
			0.5,
			40,
			Vector2.new(0.5, 0.5)
		)
		addBox(
			portal,
			"HeadBot",
			UDim2.fromScale(0.32, 0.16),
			UDim2.fromScale(0.62, 0.59),
			Color3.fromRGB(255, 255, 255),
			0.5,
			-40,
			Vector2.new(0.5, 0.5)
		)
	end

	return root
end

--- Procedural starburst glow disc for Rare+ reveal cards (replaces missing fx_sunburst asset).
function AutoIcons.createSunburst(size: number, color: Color3?): Frame
	local c = color or Theme.Colors.AccentAmber
	local root = Instance.new("Frame")
	root.Name = "SunburstFX"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(size, size)

	local outer = Instance.new("Frame")
	outer.Name = "OuterDisc"
	outer.AnchorPoint = Vector2.new(0.5, 0.5)
	outer.Position = UDim2.fromScale(0.5, 0.5)
	outer.Size = UDim2.fromScale(0.92, 0.92)
	outer.BackgroundColor3 = c
	outer.BackgroundTransparency = 0.78
	outer.BorderSizePixel = 0
	Theme.addCorner(outer, Theme.Radii.Pill)
	outer.Parent = root

	local mid = Instance.new("Frame")
	mid.Name = "MidDisc"
	mid.AnchorPoint = Vector2.new(0.5, 0.5)
	mid.Position = UDim2.fromScale(0.5, 0.5)
	mid.Size = UDim2.fromScale(0.62, 0.62)
	mid.BackgroundColor3 = c
	mid.BackgroundTransparency = 0.64
	mid.BorderSizePixel = 0
	Theme.addCorner(mid, Theme.Radii.Pill)
	mid.Parent = root

	for i = 1, 4 do
		local ray = Instance.new("Frame")
		ray.Name = `Ray_{i}`
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Position = UDim2.fromScale(0.5, 0.5)
		ray.Size = UDim2.new(1, 0, 0, math.max(4, math.floor(size * 0.08)))
		ray.Rotation = (i - 1) * 45
		ray.BackgroundColor3 = c
		ray.BackgroundTransparency = 0.72
		ray.BorderSizePixel = 0
		Theme.addCorner(ray, Theme.Radii.Pill)
		ray.Parent = root
	end

	return root
end

--- Procedural empty rack badge for empty collection state (replaces missing ill_empty_rack asset).
function AutoIcons.createEmptyRack(size: number): Frame
	local root = Instance.new("Frame")
	root.Name = "EmptyRackIllustration"
	root.BackgroundColor3 = Theme.Colors.SurfaceMuted
	root.Size = UDim2.fromOffset(size, math.floor(size * 0.72))
	Theme.addCorner(root, Theme.Radii.Large)
	Theme.addStroke(root, Theme.Colors.BorderLight, 2, 0.2)

	for row = 1, 2 do
		local slot = Instance.new("Frame")
		slot.Name = `SlotOutline_{row}`
		slot.AnchorPoint = Vector2.new(0.5, 0)
		slot.Position = UDim2.new(0.5, 0, 0.16 + (row - 1) * 0.42, 0)
		slot.Size = UDim2.fromScale(0.76, 0.28)
		slot.BackgroundColor3 = Theme.Colors.SurfaceElevated
		slot.BorderSizePixel = 0
		Theme.addCorner(slot, Theme.Radii.Small)
		Theme.addStroke(slot, Theme.Colors.Border, 1.5, 0.25)
		slot.Parent = root
	end

	return root
end

return AutoIcons
