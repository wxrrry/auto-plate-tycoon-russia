--!strict
--[[
	AutoIcons: Crisp geometric automotive-themed vector icons built with native
	Roblox UI primitives (no external image IDs or unsupported Unicode glyphs).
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

local AutoIcons = {}

local function makeBox(parent: Instance, size: UDim2, pos: UDim2, color: Color3, radius: UDim?): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Size = size
	f.Position = pos
	if radius then
		Theme.addCorner(f, radius)
	end
	f.Parent = parent
	return f
end

local function addGlyphConstraint(lbl: TextLabel)
	lbl.TextScaled = true
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MinTextSize = 8
	constraint.MaxTextSize = 64
	constraint.Parent = lbl
end

--- Builds an automotive vector icon of `kind` inside a container Frame of `size`.
function AutoIcons.create(kind: IconKind, size: number, accentColor: Color3?): Frame
	local root = Instance.new("Frame")
	root.Name = `Icon_{kind}`
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(size, size)

	local accent = accentColor or Theme.Colors.TextPrimary
	local dark = Theme.Colors.TextDark

	if kind == "Plate" then
		local plate = makeBox(root, UDim2.fromScale(0.92, 0.56), UDim2.fromScale(0.04, 0.22), Color3.fromRGB(242, 245, 250), UDim.new(0, 3))
		Theme.addStroke(plate, Theme.Colors.BorderLight, 1, 0)
		-- Left characters bar + right region divider
		makeBox(plate, UDim2.fromScale(0.48, 0.24), UDim2.fromScale(0.09, 0.38), dark, UDim.new(0, 1))
		makeBox(plate, UDim2.fromScale(0.05, 0.76), UDim2.fromScale(0.65, 0.12), dark, nil)
		makeBox(plate, UDim2.fromScale(0.18, 0.24), UDim2.fromScale(0.75, 0.22), dark, UDim.new(0, 1))
		-- Tiny RUS tricolor strip
		makeBox(plate, UDim2.fromScale(0.18, 0.16), UDim2.fromScale(0.75, 0.64), Theme.Colors.Primary, nil)
	elseif kind == "Gauge" then
		local dial = makeBox(root, UDim2.fromScale(0.86, 0.86), UDim2.fromScale(0.07, 0.07), Theme.Colors.SurfaceMuted, Theme.Radii.Pill)
		Theme.addStroke(dial, accent, 1.8, 0)
		-- Redline arc indicator + needle
		makeBox(dial, UDim2.fromScale(0.24, 0.16), UDim2.fromScale(0.64, 0.28), Theme.Colors.Danger, Theme.Radii.Pill)
		local needle = makeBox(dial, UDim2.fromScale(0.42, 0.12), UDim2.fromScale(0.46, 0.44), Theme.Colors.AccentAmber, Theme.Radii.Pill)
		needle.Rotation = -35
		makeBox(dial, UDim2.fromScale(0.24, 0.24), UDim2.fromScale(0.38, 0.38), accent, Theme.Radii.Pill)
	elseif kind == "Turbo" then
		-- Twin-ring turbo / start engine button
		local ring = makeBox(root, UDim2.fromScale(0.86, 0.86), UDim2.fromScale(0.07, 0.07), Theme.Colors.SurfaceMuted, Theme.Radii.Pill)
		Theme.addStroke(ring, accent, 1.8, 0)
		local bolt1 = makeBox(ring, UDim2.fromScale(0.46, 0.16), UDim2.fromScale(0.24, 0.34), accent, UDim.new(0, 1))
		bolt1.Rotation = -28
		local bolt2 = makeBox(ring, UDim2.fromScale(0.46, 0.16), UDim2.fromScale(0.30, 0.50), accent, UDim.new(0, 1))
		bolt2.Rotation = -28
	elseif kind == "Wrench" then
		-- Angled wrench shaft + jaws
		local shaft = makeBox(root, UDim2.fromScale(0.74, 0.18), UDim2.fromScale(0.14, 0.42), accent, Theme.Radii.Pill)
		shaft.Rotation = -42
		local head = makeBox(root, UDim2.fromScale(0.34, 0.34), UDim2.fromScale(0.54, 0.12), accent, Theme.Radii.Pill)
		makeBox(head, UDim2.fromScale(0.48, 0.48), UDim2.fromScale(0.38, 0.14), Theme.Colors.Surface, Theme.Radii.Small)
	elseif kind == "Garage" then
		-- Garage box with roof bar & ribbed door
		makeBox(root, UDim2.fromScale(0.92, 0.16), UDim2.fromScale(0.04, 0.14), accent, UDim.new(0, 2))
		local body = makeBox(root, UDim2.fromScale(0.82, 0.60), UDim2.fromScale(0.09, 0.30), Theme.Colors.SurfaceElevated, UDim.new(0, 2))
		Theme.addStroke(body, accent, 1.4, 0)
		makeBox(body, UDim2.fromScale(0.72, 0.12), UDim2.fromScale(0.14, 0.30), accent, nil)
		makeBox(body, UDim2.fromScale(0.72, 0.12), UDim2.fromScale(0.14, 0.58), accent, nil)
	elseif kind == "Stats" then
		-- 3 telemetry bars
		makeBox(root, UDim2.fromScale(0.20, 0.38), UDim2.fromScale(0.12, 0.50), Theme.Colors.Info, UDim.new(0, 2))
		makeBox(root, UDim2.fromScale(0.20, 0.72), UDim2.fromScale(0.40, 0.16), accent, UDim.new(0, 2))
		makeBox(root, UDim2.fromScale(0.20, 0.54), UDim2.fromScale(0.68, 0.34), Theme.Colors.Success, UDim.new(0, 2))
	elseif kind == "Coin" then
		local coin = makeBox(root, UDim2.fromScale(0.84, 0.84), UDim2.fromScale(0.08, 0.08), Theme.Colors.AccentAmber, Theme.Radii.Pill)
		Theme.addStroke(coin, Color3.fromRGB(255, 232, 148), 1.4, 0.1)
		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.Text = "₽"
		lbl.TextColor3 = dark
		lbl.Font = Theme.Fonts.Bold
		addGlyphConstraint(lbl)
		lbl.Parent = coin
	elseif kind == "Key" then
		local shackle = makeBox(root, UDim2.fromScale(0.46, 0.44), UDim2.fromScale(0.27, 0.10), Theme.Colors.SurfaceMuted, Theme.Radii.Pill)
		Theme.addStroke(shackle, accent, 1.6, 0)
		makeBox(root, UDim2.fromScale(0.68, 0.46), UDim2.fromScale(0.16, 0.42), accent, UDim.new(0, 3))
		makeBox(root, UDim2.fromScale(0.14, 0.20), UDim2.fromScale(0.43, 0.55), dark, Theme.Radii.Pill)
	elseif kind == "Sell" then
		local tag = makeBox(root, UDim2.fromScale(0.78, 0.58), UDim2.fromScale(0.11, 0.21), accent, UDim.new(0, 3))
		makeBox(tag, UDim2.fromScale(0.18, 0.24), UDim2.fromScale(0.12, 0.38), dark, Theme.Radii.Pill)
		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Position = UDim2.fromScale(0.30, 0)
		lbl.Size = UDim2.fromScale(0.65, 1)
		lbl.Text = "₽"
		lbl.TextColor3 = dark
		lbl.Font = Theme.Fonts.Bold
		addGlyphConstraint(lbl)
		lbl.Parent = tag
	elseif kind == "Rack" then
		local frame = makeBox(root, UDim2.fromScale(0.78, 0.80), UDim2.fromScale(0.11, 0.10), Theme.Colors.SurfaceMuted, UDim.new(0, 2))
		Theme.addStroke(frame, accent, 1.4, 0)
		makeBox(frame, UDim2.fromScale(0.86, 0.14), UDim2.fromScale(0.07, 0.26), accent, nil)
		makeBox(frame, UDim2.fromScale(0.86, 0.14), UDim2.fromScale(0.07, 0.62), accent, nil)
	elseif kind == "Wall" then
		local plaque = makeBox(root, UDim2.fromScale(0.86, 0.62), UDim2.fromScale(0.07, 0.19), Theme.Colors.SurfaceElevated, UDim.new(0, 3))
		Theme.addStroke(plaque, accent, 1.6, 0)
		makeBox(plaque, UDim2.fromScale(0.64, 0.32), UDim2.fromScale(0.18, 0.34), Color3.fromRGB(242, 245, 250), UDim.new(0, 2))
	elseif kind == "Filter" then
		makeBox(root, UDim2.fromScale(0.84, 0.18), UDim2.fromScale(0.08, 0.18), accent, Theme.Radii.Pill)
		makeBox(root, UDim2.fromScale(0.56, 0.18), UDim2.fromScale(0.22, 0.44), accent, Theme.Radii.Pill)
		makeBox(root, UDim2.fromScale(0.28, 0.18), UDim2.fromScale(0.36, 0.70), accent, Theme.Radii.Pill)
	elseif kind == "Question" then
		local badge = makeBox(root, UDim2.fromScale(0.86, 0.86), UDim2.fromScale(0.07, 0.07), Theme.Colors.SurfaceElevated, Theme.Radii.Pill)
		Theme.addStroke(badge, accent, 1.6, 0)
		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.Text = "?"
		lbl.TextColor3 = accent
		lbl.Font = Theme.Fonts.Bold
		addGlyphConstraint(lbl)
		lbl.Parent = badge
	elseif kind == "Teleport" then
		-- Portal ring pad at bottom + upward geometric chevron arrow (zero Unicode arrows)
		local pad = makeBox(root, UDim2.fromScale(0.76, 0.24), UDim2.fromScale(0.12, 0.68), Theme.Colors.SurfaceMuted, Theme.Radii.Pill)
		Theme.addStroke(pad, accent, 1.6, 0)
		-- Vertical beam shaft
		makeBox(root, UDim2.fromScale(0.16, 0.48), UDim2.fromScale(0.42, 0.22), accent, Theme.Radii.Pill)
		-- Chevron wings meeting at top center
		local leftWing = makeBox(root, UDim2.fromScale(0.34, 0.14), UDim2.fromScale(0.24, 0.24), accent, Theme.Radii.Pill)
		leftWing.Rotation = -42
		local rightWing = makeBox(root, UDim2.fromScale(0.34, 0.14), UDim2.fromScale(0.42, 0.24), accent, Theme.Radii.Pill)
		rightWing.Rotation = 42
	end

	return root
end

--- Builds a radial sunburst glow effect fallback for Rare+ roll cards.
function AutoIcons.createSunburst(size: number, color: Color3?): Frame
	local resolvedColor = color or Theme.Colors.AccentAmber
	local root = Instance.new("Frame")
	root.Name = "Fx_Sunburst"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(size, size)

	local core = Instance.new("Frame")
	core.Name = "CoreGlow"
	core.AnchorPoint = Vector2.new(0.5, 0.5)
	core.Position = UDim2.fromScale(0.5, 0.5)
	core.Size = UDim2.fromScale(0.44, 0.44)
	core.BackgroundColor3 = resolvedColor
	core.BackgroundTransparency = 0.72
	core.BorderSizePixel = 0
	Theme.addCorner(core, Theme.Radii.Pill)
	core.Parent = root

	local rayTransparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.28, 0.42),
		NumberSequenceKeypoint.new(0.5, 0.28),
		NumberSequenceKeypoint.new(0.72, 0.42),
		NumberSequenceKeypoint.new(1, 1),
	})

	for i = 0, 5 do
		local ray = Instance.new("Frame")
		ray.Name = `Ray_{i + 1}`
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Position = UDim2.fromScale(0.5, 0.5)
		ray.Size = UDim2.fromScale(0.08, 0.94)
		ray.Rotation = i * 30
		ray.BackgroundColor3 = resolvedColor
		ray.BackgroundTransparency = 0.35
		ray.BorderSizePixel = 0
		Theme.addCorner(ray, Theme.Radii.Pill)

		local grad = Instance.new("UIGradient")
		grad.Rotation = 90
		grad.Transparency = rayTransparency
		grad.Parent = ray

		ray.Parent = root
	end

	return root
end

--- Builds an empty garage rack silhouette illustration fallback for empty Collection state.
function AutoIcons.createEmptyRack(size: number): Frame
	local root = Instance.new("Frame")
	root.Name = "Illus_EmptyRack"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(size, size)

	local frameColor = Theme.Colors.BorderLight
	local ghostColor = Theme.Colors.SurfaceElevated

	-- Top header beam with ГСК blue accent
	makeBox(root, UDim2.fromScale(0.84, 0.08), UDim2.fromScale(0.08, 0.10), Theme.Colors.Primary, UDim.new(0, 3))
	-- Left & right vertical uprights
	makeBox(root, UDim2.fromScale(0.07, 0.74), UDim2.fromScale(0.11, 0.16), frameColor, UDim.new(0, 2))
	makeBox(root, UDim2.fromScale(0.07, 0.74), UDim2.fromScale(0.82, 0.16), frameColor, UDim.new(0, 2))

	-- 3 shelves with ghost empty plate outlines
	local shelfYs = { 0.36, 0.60, 0.84 }
	for idx, shelfY in shelfYs do
		makeBox(root, UDim2.fromScale(0.74, 0.05), UDim2.fromScale(0.13, shelfY), frameColor, UDim.new(0, 2))
		for slot = 0, 1 do
			local ghost = makeBox(
				root,
				UDim2.fromScale(0.28, 0.13),
				UDim2.fromScale(0.18 + slot * 0.35, shelfY - 0.16),
				ghostColor,
				UDim.new(0, 3)
			)
			ghost.Name = `GhostSlot_{idx}_{slot + 1}`
			ghost.BackgroundTransparency = 0.65
			Theme.addStroke(ghost, Theme.Colors.BorderLight, 1, 0.45)
		end
	end

	return root
end

return AutoIcons
