--!strict
--[[
	RussianGarageBuilder: Builds a detailed, typical Russian ГСК-style
	single-car brick garage with sloped roof, inspection pit, interior workbench
	and shelving, facade number plate, exterior lamp, and interactive swinging
	metal gates.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared", 10)
assert(Shared, "[RussianGarageBuilder] ReplicatedStorage.Shared did not load within 10s")
local Kit = require(Shared.WorkshopKit)
local PlatesFolder = Shared:WaitForChild("Plates", 10)
assert(PlatesFolder, "[RussianGarageBuilder] Shared.Plates did not load within 10s")

local PlateModelBuilderModule = PlatesFolder:WaitForChild("PlateModelBuilder", 10)
assert(PlateModelBuilderModule and PlateModelBuilderModule:IsA("ModuleScript"), "[RussianGarageBuilder] Missing PlateModelBuilder")
local PlateStylesModule = PlatesFolder:WaitForChild("PlateStyles", 10)
assert(PlateStylesModule and PlateStylesModule:IsA("ModuleScript"), "[RussianGarageBuilder] Missing PlateStyles")

local PlateModelBuilder = require(PlateModelBuilderModule)
local PlateStyles = require(PlateStylesModule)
local BuildUtils = require(script.Parent.BuildUtils)

local RussianGarageBuilder = {}

local gateClosers: { [Model]: () -> () } = {}

export type GarageOptions = {
	Name: string?,
	Origin: Vector3?,
	RotationY: number?,
	GarageNumber: string?,
	GateColor: Color3?,
	Parent: Instance?,
}

export type GarageUpgradeVisualState = {
	isOwned: boolean,
	rackSections: number,
	wallSlots: number,
	basementUnlocked: boolean,
	preservesUnlocked: boolean,
	crateCount: number,
	secondFloorUnlocked: boolean,
}

local DEFAULT_STARTER_STATE: GarageUpgradeVisualState = {
	isOwned = false,
	rackSections = 1,
	wallSlots = 1,
	basementUnlocked = false,
	preservesUnlocked = false,
	crateCount = 0,
	secondFloorUnlocked = false,
}

local WALL_THICKNESS = 1.0
local OUTER_WIDTH = 30.0
local OUTER_DEPTH = 34.0
local FRONT_HEIGHT = 14.5
local BACK_HEIGHT = 12.5
local SLAB_TOP_Y = 0.55

local DOOR_WIDTH = 17.0
local DOOR_HEIGHT = 10.2

local BRICK_COLOR = Color3.fromRGB(193, 184, 169)
local TRIM_BRICK_COLOR = Kit.steel
local CONCRETE_COLOR = Color3.fromRGB(125, 132, 140)
local DARK_STEEL_COLOR = Kit.ink
local ROOF_COLOR = Color3.fromRGB(46, 61, 78)

local function buildSlabAndPit(model: Model, origin: Vector3)
	-- Foundation slab (Y = 0.0 to 0.55) composed around the back-left basement stairwell
	-- Stairwell opening: X = -10.6..-6.8, Z = -14.4..-1.8
	local slabParts = {
		{ Name = "Slab_Right", Size = Vector3.new(22.2, 0.55, 34.8), Offset = Vector3.new(4.3, 0.275, 0) },
		{ Name = "Slab_LeftFront", Size = Vector3.new(8.6, 0.55, 19.2), Offset = Vector3.new(-11.1, 0.275, 7.8) },
		{ Name = "Slab_LeftOuter", Size = Vector3.new(4.8, 0.55, 15.6), Offset = Vector3.new(-13.0, 0.275, -9.6) },
		{ Name = "Slab_LeftBack", Size = Vector3.new(3.8, 0.55, 3.0), Offset = Vector3.new(-8.7, 0.275, -15.9) },
	}
	for _, spec in slabParts do
		BuildUtils.createPart({
			Name = spec.Name,
			Size = spec.Size,
			Position = origin + spec.Offset,
			Color = CONCRETE_COLOR,
			Material = Enum.Material.Concrete,
			Parent = model,
		})
	end

	-- Steel guardrail around the basement stairwell opening (hidden when basement is locked)
	local railsFolder = BuildUtils.getOrCreateFolder(model, "BasementStairwellRails")
	BuildUtils.createPart({
		Name = "StairwellRailTopSide",
		Size = Vector3.new(0.14, 0.12, 12.7),
		Position = origin + Vector3.new(-6.75, SLAB_TOP_Y + 2.8, -8.1),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = railsFolder,
	})
	BuildUtils.createPart({
		Name = "StairwellRailTopBack",
		Size = Vector3.new(3.9, 0.12, 0.14),
		Position = origin + Vector3.new(-8.7, SLAB_TOP_Y + 2.8, -14.4),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = railsFolder,
	})
	for _, postZ in { -1.85, -6.05, -10.25, -14.35 } do
		BuildUtils.createPart({
			Name = "StairwellRailPost",
			Size = Vector3.new(0.14, 2.8, 0.14),
			Position = origin + Vector3.new(-6.75, SLAB_TOP_Y + 1.4, postZ),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			Parent = railsFolder,
		})
	end

	-- Solid concrete floor cap sealing the stairwell opening until basement is unlocked
	BuildUtils.createPart({
		Name = "BasementHatchCover",
		Size = Vector3.new(3.8, 0.55, 12.6),
		Position = origin + Vector3.new(-8.7, 0.275, -8.1),
		Color = CONCRETE_COLOR,
		Material = Enum.Material.Concrete,
		Parent = model,
	})

	-- Entrance concrete ramp (пандус) at Z = +13.4 to +15.4
	BuildUtils.createWedge({
		Name = "EntranceRamp",
		Size = Vector3.new(DOOR_WIDTH + 2.0, 0.5, 2.2),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.3, OUTER_DEPTH / 2 + 1.5))
			* CFrame.Angles(0, math.pi, 0),
		Color = CONCRETE_COLOR,
		Material = Enum.Material.Concrete,
		Parent = model,
	})

	-- Inspection pit (смотровая яма) cover planks + steel frame in the center of the floor
	local pitWidth = 3.8
	local pitLength = 10.0
	local frameThickness = 0.22

	-- Steel angle frame around pit
	for _, xSign in { -1, 1 } do
		BuildUtils.createPart({
			Name = "PitFrameSide",
			Size = Vector3.new(frameThickness, 0.08, pitLength + frameThickness * 2),
			Position = origin + Vector3.new(xSign * (pitWidth / 2 + frameThickness / 2), SLAB_TOP_Y + 0.02, 0),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			Parent = model,
		})
	end
	for _, zSign in { -1, 1 } do
		BuildUtils.createPart({
			Name = "PitFrameEnd",
			Size = Vector3.new(pitWidth, 0.08, frameThickness),
			Position = origin + Vector3.new(0, SLAB_TOP_Y + 0.02, zSign * (pitLength / 2 + frameThickness / 2)),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			Parent = model,
		})
	end

	-- Removable non-slip steel pit covers
	local plankCount = 8
	local plankLength = (pitLength - 0.3) / plankCount
	for i = 1, plankCount do
		local zOffset = -pitLength / 2 + (i - 0.5) * (pitLength / plankCount)
		BuildUtils.createPart({
			Name = string.format("PitPlank_%d", i),
			Size = Vector3.new(pitWidth - 0.1, 0.07, plankLength - 0.08),
			Position = origin + Vector3.new(0, SLAB_TOP_Y + 0.035, zOffset),
			Color = Kit.steel,
			Material = Enum.Material.DiamondPlate,
			Parent = model,
		})
	end

	-- Yellow hazard border strips along pit sides
	for _, xSign in { -1, 1 } do
		BuildUtils.createPart({
			Name = "PitHazardLine",
			Size = Vector3.new(0.16, 0.02, pitLength + 0.6),
			Position = origin + Vector3.new(xSign * (pitWidth / 2 + frameThickness + 0.25), SLAB_TOP_Y + 0.01, 0),
			Color = Color3.fromRGB(218, 174, 38),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CastShadow = false,
			Parent = model,
		})
	end

	-- Diamond-plate metal threshold under the gates
	BuildUtils.createPart({
		Name = "GateThreshold",
		Size = Vector3.new(DOOR_WIDTH + 0.4, 0.06, 0.85),
		Position = origin + Vector3.new(0, SLAB_TOP_Y + 0.02, OUTER_DEPTH / 2 - WALL_THICKNESS / 2 + 0.15),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.DiamondPlate,
		Parent = model,
	})

	-- Non-slip rubber / diamond-plate work mat in front of workbench & computer desk
	BuildUtils.createPart({
		Name = "WorkbenchFloorMat",
		Size = Vector3.new(4.2, 0.04, 2.2),
		Position = origin + Vector3.new(1.75, SLAB_TOP_Y + 0.02, -OUTER_DEPTH / 2 + WALL_THICKNESS + 4.1),
		Color = Color3.fromRGB(48, 52, 58),
		Material = Enum.Material.DiamondPlate,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "DeskFloorMat",
		Size = Vector3.new(2.8, 0.03, 3.6),
		Position = origin + Vector3.new(-OUTER_WIDTH / 2 + WALL_THICKNESS + 3.0, SLAB_TOP_Y + 0.015, 12.6),
		Color = Color3.fromRGB(36, 38, 42),
		Material = Enum.Material.Rubber,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})

end

local function buildWalls(model: Model, origin: Vector3)
	local halfW = OUTER_WIDTH / 2
	local halfD = OUTER_DEPTH / 2
	local slopeDelta = FRONT_HEIGHT - BACK_HEIGHT
	local roofGroup = BuildUtils.getOrCreateFolder(model, "RoofGroup")

	-- Side walls (rectangular base + sloped wedge top)
	for _, sideSign in { -1, 1 } do
		local sideName = if sideSign < 0 then "Left" else "Right"
		local wallX = sideSign * (halfW - WALL_THICKNESS / 2)

		BuildUtils.createPart({
			Name = sideName .. "WallBase",
			Size = Vector3.new(WALL_THICKNESS, BACK_HEIGHT, OUTER_DEPTH),
			Position = origin + Vector3.new(wallX, SLAB_TOP_Y + BACK_HEIGHT / 2, 0),
			Color = BRICK_COLOR,
			Material = Enum.Material.Brick,
			Parent = model,
		})

		BuildUtils.createWedge({
			Name = sideName .. "WallSlope",
			Size = Vector3.new(WALL_THICKNESS, slopeDelta, OUTER_DEPTH),
			Position = origin + Vector3.new(wallX, SLAB_TOP_Y + BACK_HEIGHT + slopeDelta / 2, 0),
			Color = BRICK_COLOR,
			Material = Enum.Material.Brick,
			Parent = roofGroup,
		})

		-- Interior two-tone paint ("сапожок" + разделительный кант + побелка)
		local innerX = sideSign * (halfW - WALL_THICKNESS - 0.03)
		BuildUtils.createPart({
			Name = sideName .. "InnerLowerPaint",
			Size = Vector3.new(0.06, 3.6, OUTER_DEPTH - WALL_THICKNESS * 2),
			Position = origin + Vector3.new(innerX, SLAB_TOP_Y + 1.8, 0),
			Color = Kit.steel,
			Material = Enum.Material.Concrete,
			CastShadow = false,
			Parent = model,
		})
		BuildUtils.createPart({
			Name = sideName .. "InnerTrimLine",
			Size = Vector3.new(0.08, 0.18, OUTER_DEPTH - WALL_THICKNESS * 2),
			Position = origin + Vector3.new(innerX, SLAB_TOP_Y + 3.6, 0),
			Color = Kit.amber,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CastShadow = false,
			Parent = model,
		})
		BuildUtils.createPart({
			Name = sideName .. "InnerUpperPaint",
			Size = Vector3.new(0.06, BACK_HEIGHT - 3.6, OUTER_DEPTH - WALL_THICKNESS * 2),
			Position = origin + Vector3.new(innerX, SLAB_TOP_Y + 3.6 + (BACK_HEIGHT - 3.6) / 2, 0),
			Color = Color3.fromRGB(213, 221, 223),
			Material = Enum.Material.Concrete,
			CastShadow = false,
			Parent = model,
		})
	end

	-- Back wall
	local backZ = -(halfD - WALL_THICKNESS / 2)
	BuildUtils.createPart({
		Name = "BackWall",
		Size = Vector3.new(OUTER_WIDTH - WALL_THICKNESS * 2, BACK_HEIGHT, WALL_THICKNESS),
		Position = origin + Vector3.new(0, SLAB_TOP_Y + BACK_HEIGHT / 2, backZ),
		Color = BRICK_COLOR,
		Material = Enum.Material.Brick,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "BackInnerLowerPaint",
		Size = Vector3.new(OUTER_WIDTH - WALL_THICKNESS * 2, 3.6, 0.06),
		Position = origin + Vector3.new(0, SLAB_TOP_Y + 1.8, backZ + WALL_THICKNESS / 2 + 0.03),
		Color = Kit.steel,
		Material = Enum.Material.Concrete,
		CastShadow = false,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "BackInnerTrimLine",
		Size = Vector3.new(OUTER_WIDTH - WALL_THICKNESS * 2, 0.18, 0.08),
		Position = origin + Vector3.new(0, SLAB_TOP_Y + 3.6, backZ + WALL_THICKNESS / 2 + 0.03),
		Color = Kit.amber,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "BackInnerUpperPaint",
		Size = Vector3.new(OUTER_WIDTH - WALL_THICKNESS * 2, BACK_HEIGHT - 3.6, 0.06),
		Position = origin + Vector3.new(0, SLAB_TOP_Y + 3.6 + (BACK_HEIGHT - 3.6) / 2, backZ + WALL_THICKNESS / 2 + 0.03),
		Color = Color3.fromRGB(213, 221, 223),
		Material = Enum.Material.Concrete,
		CastShadow = false,
		Parent = model,
	})

	-- Front wall pillars around doorway
	local frontZ = halfD - WALL_THICKNESS / 2
	local pillarWidth = (OUTER_WIDTH - WALL_THICKNESS * 2 - DOOR_WIDTH) / 2
	for _, sideSign in { -1, 1 } do
		local pillarX = sideSign * (DOOR_WIDTH / 2 + pillarWidth / 2)
		BuildUtils.createPart({
			Name = if sideSign < 0 then "FrontPillarLeft" else "FrontPillarRight",
			Size = Vector3.new(pillarWidth, FRONT_HEIGHT, WALL_THICKNESS),
			Position = origin + Vector3.new(pillarX, SLAB_TOP_Y + FRONT_HEIGHT / 2, frontZ),
			Color = BRICK_COLOR,
			Material = Enum.Material.Brick,
			Parent = model,
		})
	end

	-- Concrete lintel (бетонная перемычка) over garage doorway
	local lintelHeight = 0.85
	BuildUtils.createPart({
		Name = "DoorLintel",
		Size = Vector3.new(DOOR_WIDTH + 1.2, lintelHeight, WALL_THICKNESS + 0.16),
		Position = origin + Vector3.new(0, SLAB_TOP_Y + DOOR_HEIGHT + lintelHeight / 2, frontZ),
		Color = CONCRETE_COLOR,
		Material = Enum.Material.Concrete,
		Parent = model,
	})

	-- Graphite brick above the lintel
	local headerHeight = FRONT_HEIGHT - DOOR_HEIGHT - lintelHeight
	BuildUtils.createPart({
		Name = "FrontHeaderBrick",
		Size = Vector3.new(DOOR_WIDTH, headerHeight, WALL_THICKNESS),
		Position = origin + Vector3.new(0, SLAB_TOP_Y + DOOR_HEIGHT + lintelHeight + headerHeight / 2, frontZ),
		Color = TRIM_BRICK_COLOR,
		Material = Enum.Material.Brick,
		Parent = model,
	})

	-- Front brick pilasters & lower concrete plinth trim for facade depth
	for _, sideSign in { -1, 1 } do
		BuildUtils.createPart({
			Name = if sideSign < 0 then "CornerPilasterLeft" else "CornerPilasterRight",
			Size = Vector3.new(0.9, FRONT_HEIGHT, 0.16),
			Position = origin + Vector3.new(sideSign * (halfW - 0.55), SLAB_TOP_Y + FRONT_HEIGHT / 2, frontZ + WALL_THICKNESS / 2 + 0.06),
			Color = TRIM_BRICK_COLOR,
			Material = Enum.Material.Brick,
			Parent = model,
		})
		BuildUtils.createPart({
			Name = if sideSign < 0 then "FrontPlinthLeft" else "FrontPlinthRight",
			Size = Vector3.new(pillarWidth + 0.1, 1.1, 0.18),
			Position = origin + Vector3.new(sideSign * (DOOR_WIDTH / 2 + pillarWidth / 2), SLAB_TOP_Y + 0.55, frontZ + WALL_THICKNESS / 2 + 0.06),
			Color = Color3.fromRGB(108, 106, 102),
			Material = Enum.Material.Concrete,
			Parent = model,
		})
	end

	-- Vertical metal downspout pipe (водосточная труба) on the front-left corner
	BuildUtils.createVerticalCylinder(
		"DownspoutPipe",
		0.22,
		FRONT_HEIGHT - 0.6,
		origin + Vector3.new(-halfW + 0.35, SLAB_TOP_Y + (FRONT_HEIGHT - 0.6) / 2, frontZ + WALL_THICKNESS / 2 + 0.25),
		Color3.fromRGB(92, 96, 102),
		Enum.Material.Metal,
		model,
		false
	)
end

local function buildRoof(model: Model, origin: Vector3)
	local roofGroup = BuildUtils.getOrCreateFolder(model, "RoofGroup")
	local slopeDelta = FRONT_HEIGHT - BACK_HEIGHT
	local slopeAngle = math.atan2(slopeDelta, OUTER_DEPTH)
	local roofMidY = SLAB_TOP_Y + (FRONT_HEIGHT + BACK_HEIGHT) / 2 + 0.25
	local roofDepth = OUTER_DEPTH + 2.2 -- Overhang front visor + slight back drip

	-- Main sloped roof deck (negative X rotation lifts +Z and lowers -Z)
	local roofCFrame = CFrame.new(origin + Vector3.new(0, roofMidY, 0.4))
		* CFrame.Angles(-slopeAngle, 0, 0)

	BuildUtils.createPart({
		Name = "RoofDeck",
		Size = Vector3.new(OUTER_WIDTH + 1.2, 0.45, roofDepth),
		CFrame = roofCFrame,
		Color = ROOF_COLOR,
		Material = Enum.Material.Metal,
		Parent = roofGroup,
	})

	-- Winter snow blanket on the sloped garage roof & icicles along the front gutter
	BuildUtils.createPart({
		Name = "RoofSnow",
		Size = Vector3.new(OUTER_WIDTH + 0.6, 0.42, roofDepth - 0.3),
		CFrame = roofCFrame * CFrame.new(0, 0.42, 0),
		Color = Color3.fromRGB(208, 218, 232),
		Material = Enum.Material.Snow,
		CanCollide = false,
		CastShadow = false,
		Parent = roofGroup,
	})
	local garlandPalette = {
		Kit.white, Kit.amber, Color3.fromRGB(98, 212, 250), Kit.white,
	}
	local cordZ = roofDepth / 2 + 0.05
	for _, mountX in { -13.2, 13.2 } do
		BuildUtils.createPart({
			Name = "FacadeGarlandMount",
			Size = Vector3.new(0.16, 0.24, 0.22),
			CFrame = roofCFrame * CFrame.new(mountX, -0.34, cordZ),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			CanCollide = false,
			CastShadow = false,
			Parent = roofGroup,
		})
	end
	local garlandAnchorXs = { -13.2, -12.8, -9.6, -6.4, -3.2, 0, 3.2, 6.4, 9.6, 12.8, 13.2 }
	for idx = 1, #garlandAnchorXs - 1 do
		local ax1 = garlandAnchorXs[idx]
		local ax2 = garlandAnchorXs[idx + 1]
		local hasSag = math.abs(ax2 - ax1) > 1.0
		local steps = 2
		for s = 1, steps do
			local t1 = (s - 1) / steps
			local t2 = s / steps
			local sag1 = if hasSag then math.sin(t1 * math.pi) * 0.12 else 0
			local sag2 = if hasSag then math.sin(t2 * math.pi) * 0.12 else 0
			local p1 = (roofCFrame * CFrame.new(ax1 + (ax2 - ax1) * t1, -0.32 - sag1, cordZ)).Position
			local p2 = (roofCFrame * CFrame.new(ax1 + (ax2 - ax1) * t2, -0.32 - sag2, cordZ)).Position
			local segLen = (p2 - p1).Magnitude
			BuildUtils.createPart({
				Name = "FacadeGarlandCord",
				Size = Vector3.new(0.06, 0.06, segLen + 0.03),
				CFrame = CFrame.lookAt((p1 + p2) / 2, p2),
				Color = DARK_STEEL_COLOR,
				Material = Enum.Material.Metal,
				CanCollide = false,
				CastShadow = false,
				Parent = roofGroup,
			})
		end
	end
	for gIdx = 1, 9 do
		local gx = -12.8 + (gIdx - 1) * 3.2
		BuildUtils.createPart({
			Name = string.format("FacadeGarlandSocket_%d", gIdx),
			Size = Vector3.new(0.10, 0.14, 0.10),
			CFrame = roofCFrame * CFrame.new(gx, -0.34, cordZ),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			CanCollide = false,
			CastShadow = false,
			Parent = roofGroup,
		})
		BuildUtils.createBall({
			Name = string.format("FacadeGarland_%d", gIdx),
			Size = Vector3.new(0.28, 0.28, 0.28),
			CFrame = roofCFrame * CFrame.new(gx, -0.45, cordZ),
			Color = garlandPalette[((gIdx - 1) % #garlandPalette) + 1],
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = roofGroup,
		})
		if gIdx % 2 == 1 then
			BuildUtils.createPart({
				Name = string.format("RoofIcicle_%d", gIdx),
				Size = Vector3.new(0.14, 0.55 + (gIdx % 3) * 0.2, 0.14),
				CFrame = roofCFrame * CFrame.new(gx + 1.1, -0.68, roofDepth / 2 - 0.12),
				Color = Color3.fromRGB(196, 228, 248),
				Material = Enum.Material.Ice,
				Transparency = 0.28,
				CanCollide = false,
				CastShadow = false,
				Parent = roofGroup,
			})
		end
	end

	-- Front metal visor trim (козырёк) & rain gutter (водосточный жёлоб)
	BuildUtils.createPart({
		Name = "RoofFrontTrim",
		Size = Vector3.new(OUTER_WIDTH + 1.3, 0.55, 0.25),
		CFrame = roofCFrame * CFrame.new(0, 0.02, roofDepth / 2),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = roofGroup,
	})
	BuildUtils.createPart({
		Name = "RoofGutter",
		Size = Vector3.new(OUTER_WIDTH + 1.4, 0.32, 0.42),
		CFrame = roofCFrame * CFrame.new(0, -0.32, roofDepth / 2 - 0.1),
		Color = Color3.fromRGB(84, 88, 94),
		Material = Enum.Material.Metal,
		Parent = roofGroup,
	})
	for _, sideSign in { -1, 1 } do
		BuildUtils.createPart({
			Name = if sideSign < 0 then "RoofSideTrimLeft" else "RoofSideTrimRight",
			Size = Vector3.new(0.24, 0.55, roofDepth + 0.1),
			CFrame = roofCFrame * CFrame.new(sideSign * (OUTER_WIDTH / 2 + 0.6), 0.02, 0),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			Parent = roofGroup,
		})
	end

	-- Interior wooden roof rafters running longitudinally under the roof deck
	for _, rX in { -9.5, -3.2, 3.2, 9.5 } do
		BuildUtils.createPart({
			Name = "CeilingRafter",
			Size = Vector3.new(0.28, 0.26, OUTER_DEPTH - WALL_THICKNESS * 2),
			CFrame = roofCFrame * CFrame.new(rX, -0.35, -0.4),
			Color = Color3.fromRGB(96, 74, 52),
			Material = Enum.Material.WoodPlanks,
			Parent = roofGroup,
		})
	end

	-- Interior ceiling beams
	for i = -1, 1 do
		local zPos = i * 6.5
		local beamY = SLAB_TOP_Y + BACK_HEIGHT + (FRONT_HEIGHT - BACK_HEIGHT) * ((zPos + OUTER_DEPTH / 2) / OUTER_DEPTH) - 0.35
		BuildUtils.createPart({
			Name = string.format("CeilingBeam_%d", i + 2),
			Size = Vector3.new(OUTER_WIDTH - WALL_THICKNESS * 2, 0.4, 0.35),
			Position = origin + Vector3.new(0, beamY, zPos),
			Color = Color3.fromRGB(68, 62, 56),
			Material = Enum.Material.Metal,
			Parent = roofGroup,
		})
	end

	-- Roof ventilation pipe (вытяжка) near back-right corner
	local ventX = OUTER_WIDTH / 2 - 2.4
	local ventZ = -OUTER_DEPTH / 2 + 2.4
	local ventBaseY = SLAB_TOP_Y + BACK_HEIGHT + 0.5
	BuildUtils.createPart({
		Name = "VentPipe",
		Size = Vector3.new(0.7, 2.2, 0.7),
		Position = origin + Vector3.new(ventX, ventBaseY + 1.1, ventZ),
		Color = Color3.fromRGB(120, 124, 128),
		Material = Enum.Material.Metal,
		Parent = roofGroup,
	})
	BuildUtils.createPart({
		Name = "VentCap",
		Size = Vector3.new(1.2, 0.18, 1.2),
		Position = origin + Vector3.new(ventX, ventBaseY + 2.35, ventZ),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = roofGroup,
	})
end

local function buildSwingingGates(model: Model, origin: Vector3, gateColor: Color3, worldCFrame: CFrame, accent: Color3)
	local frontZ = OUTER_DEPTH / 2 - WALL_THICKNESS / 2
	local gateZ = frontZ + 0.15

	-- Steel doorway frame
	for _, sideSign in { -1, 1 } do
		BuildUtils.createPart({
			Name = if sideSign < 0 then "GateFrameLeft" else "GateFrameRight",
			Size = Vector3.new(0.22, DOOR_HEIGHT, 0.45),
			Position = origin + Vector3.new(sideSign * (DOOR_WIDTH / 2 - 0.05), SLAB_TOP_Y + DOOR_HEIGHT / 2, gateZ),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			Parent = model,
		})
	end
	BuildUtils.createPart({
		Name = "GateFrameTop",
		Size = Vector3.new(DOOR_WIDTH, 0.22, 0.45),
		Position = origin + Vector3.new(0, SLAB_TOP_Y + DOOR_HEIGHT - 0.05, gateZ),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = model,
	})

	local leafWidth = (DOOR_WIDTH - 0.35) / 2
	local leafHeight = DOOR_HEIGHT - 0.2
	local leafCenterY = SLAB_TOP_Y + leafHeight / 2 + 0.05

	local function createLeaf(sideSign: number): (Model, CFrame)
		local hingeX = sideSign * (DOOR_WIDTH / 2 - 0.12)
		local closedPivot = CFrame.new(origin + Vector3.new(hingeX, leafCenterY, gateZ))

		local leafModel = Instance.new("Model")
		leafModel.Name = if sideSign < 0 then "GateLeafLeft" else "GateLeafRight"

		local pivotPart = BuildUtils.createPart({
			Name = "Pivot",
			Size = Vector3.new(0.15, 0.15, 0.15),
			CFrame = closedPivot,
			Transparency = 1,
			CanCollide = false,
			CastShadow = false,
			Parent = leafModel,
		})
		leafModel.PrimaryPart = pivotPart

		local offsetToCenter = -sideSign * (leafWidth / 2)
		BuildUtils.createPart({
			Name = "Panel",
			Size = Vector3.new(leafWidth, leafHeight, 0.2),
			CFrame = closedPivot * CFrame.new(offsetToCenter, 0, 0),
			Color = gateColor,
			Material = Enum.Material.Metal,
			Parent = leafModel,
		})

		-- Vertical & horizontal steel stiffening ribs + lower diamond-plate kickplate
		for _, ribFrac in { 0.1, 0.5, 0.9 } do
			local ribOffset = -sideSign * (leafWidth * ribFrac)
			BuildUtils.createPart({
				Name = "Rib",
				Size = Vector3.new(0.14, leafHeight - 0.2, 0.26),
				CFrame = closedPivot * CFrame.new(ribOffset, 0, 0),
				Color = DARK_STEEL_COLOR,
				Material = Enum.Material.Metal,
				Parent = leafModel,
			})
		end
		BuildUtils.createPart({
			Name = "MidRail",
			Size = Vector3.new(leafWidth - 0.1, 0.18, 0.26),
			CFrame = closedPivot * CFrame.new(offsetToCenter, 0.25, 0),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			Parent = leafModel,
		})
		BuildUtils.createPart({
			Name = "GateKickplate",
			Size = Vector3.new(leafWidth - 0.1, 1.35, 0.24),
			CFrame = closedPivot * CFrame.new(offsetToCenter, -leafHeight / 2 + 0.7, 0),
			Color = gateColor:Lerp(Color3.new(0, 0, 0), 0.24),
			Material = Enum.Material.DiamondPlate,
			Parent = leafModel,
		})

		-- Hinges
		for _, hY in { -leafHeight * 0.35, 0, leafHeight * 0.35 } do
			BuildUtils.createPart({
				Name = "Hinge",
				Size = Vector3.new(0.24, 0.45, 0.3),
				CFrame = closedPivot * CFrame.new(0, hY, 0.08),
				Color = DARK_STEEL_COLOR,
				Material = Enum.Material.Metal,
				Parent = leafModel,
			})
		end

		-- Louvered ventilation grille on the left leaf
		if sideSign < 0 then
			BuildUtils.createPart({
				Name = "VentFrame",
				Size = Vector3.new(1.65, 1.1, 0.26),
				CFrame = closedPivot * CFrame.new(-sideSign * (leafWidth * 0.5), -leafHeight * 0.26, 0.02),
				Color = DARK_STEEL_COLOR,
				Material = Enum.Material.Metal,
				Parent = leafModel,
			})
			for slat = -1, 1 do
				BuildUtils.createPart({
					Name = "VentSlat",
					Size = Vector3.new(1.35, 0.12, 0.3),
					CFrame = closedPivot * CFrame.new(-sideSign * (leafWidth * 0.5), -leafHeight * 0.26 + slat * 0.28, 0.04) * CFrame.Angles(math.rad(-25), 0, 0),
					Color = Color3.fromRGB(32, 34, 38),
					Material = Enum.Material.Metal,
					Parent = leafModel,
				})
			end
		end

		-- Wicket door (калитка) outline + handle + center padlock hasp on the right leaf
		if sideSign > 0 then
			BuildUtils.createPart({
				Name = "WicketOutline",
				Size = Vector3.new(2.7, 6.2, 0.25),
				CFrame = closedPivot * CFrame.new(-leafWidth * 0.5, -0.7, 0.02),
				Color = gateColor:Lerp(Color3.new(0, 0, 0), 0.12),
				Material = Enum.Material.Metal,
				Parent = leafModel,
			})
			BuildUtils.createPart({
				Name = "WicketHandle",
				Size = Vector3.new(0.16, 0.55, 0.22),
				CFrame = closedPivot * CFrame.new(-leafWidth * 0.5 + 1.05, -0.7, 0.16),
				Color = Color3.fromRGB(190, 190, 195),
				Material = Enum.Material.Metal,
				Parent = leafModel,
			})
			BuildUtils.createPart({
				Name = "PadlockHasp",
				Size = Vector3.new(0.45, 0.18, 0.26),
				CFrame = closedPivot * CFrame.new(-leafWidth + 0.15, -0.45, 0.15),
				Color = DARK_STEEL_COLOR,
				Material = Enum.Material.Metal,
				Parent = leafModel,
			})
			BuildUtils.createPart({
				Name = "BrassPadlock",
				Size = Vector3.new(0.32, 0.42, 0.18),
				CFrame = closedPivot * CFrame.new(-leafWidth + 0.15, -0.72, 0.18),
				Color = Color3.fromRGB(194, 152, 48),
				Material = Enum.Material.Metal,
				Parent = leafModel,
			})
		end

		Kit.gate(leafModel, closedPivot * CFrame.new(offsetToCenter, 0, 0), accent)
		leafModel.Parent = model
		return leafModel, closedPivot
	end

	local leftLeaf, leftClosedLocal = createLeaf(-1)
	local rightLeaf, rightClosedLocal = createLeaf(1)
	local leftClosed = worldCFrame * leftClosedLocal
	local rightClosed = worldCFrame * rightClosedLocal

	-- Interactive ProximityPrompt centered on the gates so it works from both outside and inside
	local promptAnchor = BuildUtils.createPart({
		Name = "GateTrigger",
		Size = Vector3.new(4, 3, 2.2),
		Position = origin + Vector3.new(0, SLAB_TOP_Y + 3.2, gateZ),
		Transparency = 1,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "GatePrompt"
	prompt.ActionText = "Открыть ворота"
	prompt.ObjectText = "Гаражные ворота"
	prompt.MaxActivationDistance = 12
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false -- Enabled only when a player claims this garage
	prompt.Parent = promptAnchor

	local isOpen = false
	local isAnimating = false
	local currentTween: Tween? = nil
	local openProgress = Instance.new("NumberValue")
	openProgress.Value = 0
	openProgress.Parent = promptAnchor

	openProgress.Changed:Connect(function(alpha: number)
		local openAngle = math.rad(100) * alpha
		leftLeaf:PivotTo(leftClosed * CFrame.Angles(0, -openAngle, 0))
		rightLeaf:PivotTo(rightClosed * CFrame.Angles(0, openAngle, 0))
	end)

	gateClosers[model] = function()
		if currentTween then
			currentTween:Cancel()
			currentTween = nil
		end
		isOpen = false
		isAnimating = false
		prompt.ActionText = "Открыть ворота"
		openProgress.Value = 0
		leftLeaf:PivotTo(leftClosed)
		rightLeaf:PivotTo(rightClosed)
	end

	model.Destroying:Connect(function()
		gateClosers[model] = nil
	end)

	prompt.Triggered:Connect(function(triggeringPlayer: Player)
		if model:GetAttribute("OwnerUserId") ~= triggeringPlayer.UserId then
			return
		end
		if isAnimating then
			return
		end
		isAnimating = true
		isOpen = not isOpen
		prompt.ActionText = if isOpen then "Закрыть ворота" else "Открыть ворота"

		local tween = TweenService:Create(
			openProgress,
			TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Value = if isOpen then 1 else 0 }
		)
		currentTween = tween
		tween:Play()
		tween.Completed:Connect(function()
			if currentTween == tween then
				currentTween = nil
				isAnimating = false
			end
		end)
	end)
end

local function buildFacadeDetails(model: Model, origin: Vector3, garageNumber: string)
	local frontFaceZ = OUTER_DEPTH / 2 + 0.08

	-- High-contrast enamel badge and workshop rank.
	-- Note: +Z in Roblox part space is Enum.NormalId.Back
	local plate = BuildUtils.createPart({
		Name = "NumberPlate",
		Size = Vector3.new(10.8, 1.75, 0.14),
		Position = origin + Vector3.new(0, SLAB_TOP_Y + DOOR_HEIGHT + 1.55, frontFaceZ),
		Color = Kit.ink,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	plate:SetAttribute("GarageNumber", garageNumber)

	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Adornee = plate
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(720, 116)
	gui.LightInfluence = 0
	gui.Parent = plate

	local bg = Instance.new("Frame")
	bg.Name = "Background"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Kit.ink
	bg.BorderSizePixel = 3
	bg.BorderColor3 = Kit.accent(garageNumber)
	bg.Parent = gui

	local numBadge = Instance.new("TextLabel")
	numBadge.Name = "NumberBadge"
	numBadge.Size = UDim2.fromScale(0.18, 0.78)
	numBadge.Position = UDim2.fromScale(0.02, 0.11)
	numBadge.BackgroundColor3 = Kit.accent(garageNumber)
	numBadge.BorderSizePixel = 0
	numBadge.Text = garageNumber
	numBadge.TextColor3 = Color3.fromRGB(22, 28, 38)
	numBadge.Font = Enum.Font.GothamBold
	numBadge.TextScaled = true
	numBadge.Parent = bg

	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0.15, 0)
	badgeCorner.Parent = numBadge

	local ownerText = Instance.new("TextLabel")
	ownerText.Name = "OwnerText"
	ownerText.Size = UDim2.fromScale(0.55, 0.8)
	ownerText.Position = UDim2.fromScale(0.22, 0.1)
	ownerText.BackgroundTransparency = 1
	ownerText.Text = "СВОБОДНО"
	ownerText.TextColor3 = Color3.fromRGB(245, 248, 255)
	ownerText.Font = Enum.Font.GothamBold
	ownerText.TextScaled = true
	ownerText.Parent = bg
	local rank = ownerText:Clone()
	rank.Name = "WorkshopRank"
	rank.Text = "УР. 1"
	rank.TextColor3 = Kit.accent(garageNumber)
	rank.Size = UDim2.fromScale(0.18, 0.6)
	rank.Position = UDim2.fromScale(0.8, 0.2)
	rank.Parent = bg

	-- Exterior lamp hood & bulb above number plate
	local lampY = SLAB_TOP_Y + FRONT_HEIGHT - 0.55
	BuildUtils.createPart({
		Name = "ExteriorLampArm",
		Size = Vector3.new(0.18, 0.18, 1.1),
		Position = origin + Vector3.new(0, lampY, frontFaceZ + 0.5),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "ExteriorLampHood",
		Size = Vector3.new(1.15, 0.14, 0.65),
		Position = origin + Vector3.new(0, lampY + 0.02, frontFaceZ + 0.95),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})

	local bulb = BuildUtils.createPart({
		Name = "ExteriorLampBulb",
		Size = Vector3.new(0.9, 0.22, 0.45),
		Position = origin + Vector3.new(0, lampY - 0.12, frontFaceZ + 0.95),
		Color = Color3.fromRGB(255, 225, 170),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})

	local spot = Instance.new("SpotLight")
	spot.Color = Color3.fromRGB(255, 220, 165)
	spot.Brightness = 2.85
	spot.Range = 36
	spot.Angle = 98
	spot.Face = Enum.NormalId.Bottom
	spot.Shadows = false
	spot.Parent = bulb

	-- Electrical meter box with conduit & danger sticker on left front pillar
	local boxX = -OUTER_WIDTH / 2 + 1.6
	local boxY = SLAB_TOP_Y + 4.4
	local meterBox = BuildUtils.createPart({
		Name = "ElectricBox",
		Size = Vector3.new(1.15, 1.55, 0.45),
		Position = origin + Vector3.new(boxX, boxY, frontFaceZ + 0.2),
		Color = Color3.fromRGB(164, 168, 172),
		Material = Enum.Material.Metal,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "ElectricBoxHandle",
		Size = Vector3.new(0.08, 0.28, 0.08),
		Position = origin + Vector3.new(boxX + 0.4, boxY, frontFaceZ + 0.46),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	BuildUtils.createVerticalCylinder(
		"ElectricConduit",
		0.08,
		FRONT_HEIGHT - 4.8,
		origin + Vector3.new(boxX, SLAB_TOP_Y + 5.15 + (FRONT_HEIGHT - 4.8) / 2, frontFaceZ + 0.12),
		Color3.fromRGB(82, 86, 92),
		Enum.Material.Metal,
		model,
		false
	)
	BuildUtils.attachSignGui(
		meterBox,
		Enum.NormalId.Back,
		"220В\nОПАСНО",
		Color3.fromRGB(224, 184, 38),
		Color3.fromRGB(22, 24, 28),
		Color3.fromRGB(186, 42, 38),
		Vector2.new(160, 200)
	)

	-- Protective yellow-black bollards flanking the outer doorway (clear of swinging gates)
	for _, xSign in { -1, 1 } do
		local bolX = xSign * 10.6
		local bolZ = frontFaceZ + 0.85
		BuildUtils.createVerticalCylinder(
			"DoorBollardBase",
			0.3,
			1.5,
			origin + Vector3.new(bolX, SLAB_TOP_Y + 0.75, bolZ),
			Color3.fromRGB(224, 178, 36),
			Enum.Material.Metal,
			model
		)
		BuildUtils.createVerticalCylinder(
			"DoorBollardStripe",
			0.31,
			0.4,
			origin + Vector3.new(bolX, SLAB_TOP_Y + 1.15, bolZ),
			Color3.fromRGB(28, 30, 34),
			Enum.Material.Metal,
			model,
			false
		)
	end

	-- Leaning weathered spare tire by the front-right brick pillar
	local spare = BuildUtils.createCylinder({
		Name = "ExteriorSpareTire",
		Size = Vector3.new(0.75, 2.2, 2.2),
		CFrame = CFrame.new(origin + Vector3.new(OUTER_WIDTH / 2 - 1.5, 1.2, frontFaceZ + 0.7))
			* CFrame.Angles(0, math.rad(78), math.rad(14)),
		Color = Color3.fromRGB(34, 34, 36),
		Material = Enum.Material.Rubber,
		Parent = model,
	})
	for i, radius in { 1.48, 1.25, 0.56 } do
		BuildUtils.createCylinder({
			Name = "SpareRim",
			Size = Vector3.new(0.06, radius, radius),
			CFrame = spare.CFrame * CFrame.new(-0.385 - 0.04 * (i-1), 0, 0),
			Color = if i == 2 then Kit.ink else Color3.fromRGB(178, 192, 204),
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end
end

local function buildInteriorProps(model: Model, origin: Vector3)
	-- Two suspended fluorescent ceiling fixtures with metal reflector shades
	for _, zPos in { -10.15, 10.15 } do
		local lampY = 11.48
		BuildUtils.createPart({
			Name = "LampCrossbar",
			Size = Vector3.new(10.5, 0.2, 0.8),
			Position = origin + Vector3.new(0, 12.12, zPos),
			Color = Kit.steel,
			Material = Enum.Material.Metal,
			CanCollide = false,
			CastShadow = false,
			Parent = model,
		})
		BuildUtils.createPart({
			Name = "InteriorLampHood",
			Size = Vector3.new(4.5, 0.12, 0.72),
			Position = origin + Vector3.new(0, lampY + 0.1, zPos),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			CanCollide = false,
			CastShadow = false,
			Parent = model,
		})
		for _, rodX in { -1.8, 1.8 } do
			BuildUtils.createVerticalCylinder(
				"InteriorLampRod",
				0.04,
				0.55,
				origin + Vector3.new(rodX, lampY + 0.35, zPos),
				DARK_STEEL_COLOR,
				Enum.Material.Metal,
				model,
				false,
				false
			)
		end
		local tube = BuildUtils.createPart({
			Name = "InteriorLamp",
			Size = Vector3.new(4.2, 0.14, 0.35),
			Position = origin + Vector3.new(0, lampY, zPos),
			Color = Color3.fromRGB(238, 246, 255),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = model,
		})

		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(235, 242, 255)
		light.Brightness = 1.45
		light.Range = 26
		light.Shadows = false
		light.Parent = tube
	end

	-- Interior light switch & junction box near front-right doorway
	local switchX = OUTER_WIDTH / 2 - WALL_THICKNESS - 0.08
	local switchZ = OUTER_DEPTH / 2 - WALL_THICKNESS - 1.3
	BuildUtils.createPart({
		Name = "InteriorLightSwitch",
		Size = Vector3.new(0.12, 0.45, 0.32),
		Position = origin + Vector3.new(switchX, SLAB_TOP_Y + 4.3, switchZ),
		Color = Color3.fromRGB(224, 224, 218),
		Material = Enum.Material.SmoothPlastic,
		CastShadow = false,
		Parent = model,
	})
	BuildUtils.createVerticalCylinder(
		"InteriorConduit",
		0.05,
		7.5,
		origin + Vector3.new(switchX, SLAB_TOP_Y + 8.3, switchZ),
		Color3.fromRGB(112, 116, 122),
		Enum.Material.Metal,
		model,
		false,
		false
	)

	-- Workbench (верстак) along back wall (clear of shelving at X <= -0.60 and PlateStorageRacks Sec5 at X >= +4.125)
	local benchZ = -OUTER_DEPTH / 2 + WALL_THICKNESS + 1.5
	local benchX = 1.75
	local benchWidth = 4.2
	local benchDepth = 2.6
	local benchHeight = 2.8

	BuildUtils.createPart({
		Name = "WorkbenchTop",
		Size = Vector3.new(benchWidth, 0.25, benchDepth),
		Position = origin + Vector3.new(benchX, SLAB_TOP_Y + benchHeight, benchZ),
		Color = Color3.fromRGB(122, 92, 62),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	-- Lower storage shelf under workbench
	BuildUtils.createPart({
		Name = "WorkbenchLowerShelf",
		Size = Vector3.new(benchWidth - 0.4, 0.14, benchDepth - 0.3),
		Position = origin + Vector3.new(benchX, SLAB_TOP_Y + 0.75, benchZ),
		Color = Color3.fromRGB(102, 78, 54),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})

	for _, xOff in { -benchWidth / 2 + 0.25, benchWidth / 2 - 0.25 } do
		for _, zOff in { -benchDepth / 2 + 0.25, benchDepth / 2 - 0.25 } do
			BuildUtils.createPart({
				Name = "WorkbenchLeg",
				Size = Vector3.new(0.22, benchHeight, 0.22),
				Position = origin + Vector3.new(benchX + xOff, SLAB_TOP_Y + benchHeight / 2, benchZ + zOff),
				Color = DARK_STEEL_COLOR,
				Material = Enum.Material.Metal,
				Parent = model,
			})
		end
	end

	-- Small red vise (тиски), red metal toolbox, spray cans & articulated work lamp on workbench
	BuildUtils.createPart({
		Name = "BenchVise",
		Size = Vector3.new(0.65, 0.55, 0.8),
		Position = origin + Vector3.new(benchX + 1.45, SLAB_TOP_Y + benchHeight + 0.4, benchZ + 0.5),
		Color = Color3.fromRGB(158, 46, 42),
		Material = Enum.Material.Metal,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "BenchToolbox",
		Size = Vector3.new(1.25, 0.75, 0.85),
		Position = origin + Vector3.new(benchX - 0.90, SLAB_TOP_Y + benchHeight + 0.5, benchZ - 0.2),
		Color = Color3.fromRGB(186, 42, 38),
		Material = Enum.Material.Metal,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "BenchToolboxHandle",
		Size = Vector3.new(0.50, 0.14, 0.14),
		Position = origin + Vector3.new(benchX - 0.90, SLAB_TOP_Y + benchHeight + 0.94, benchZ - 0.2),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	for idx, canCol in { Color3.fromRGB(48, 108, 178), Color3.fromRGB(224, 178, 42) } do
		BuildUtils.createVerticalCylinder(
			string.format("BenchSprayCan_%d", idx),
			0.14,
			0.55,
			origin + Vector3.new(benchX + 0.15 + idx * 0.36, SLAB_TOP_Y + benchHeight + 0.4, benchZ - 0.45),
			canCol,
			Enum.Material.Metal,
			model,
			false,
			false
		)
	end
	-- Articulated workbench desk lamp with warm glow
	BuildUtils.createVerticalCylinder(
		"BenchLampArm",
		0.05,
		1.4,
		origin + Vector3.new(benchX - 1.82, SLAB_TOP_Y + benchHeight + 0.82, benchZ - 0.7),
		DARK_STEEL_COLOR,
		Enum.Material.Metal,
		model,
		false,
		false
	)
	local benchBulb = BuildUtils.createPart({
		Name = "BenchLampHead",
		Size = Vector3.new(0.5, 0.24, 0.5),
		Position = origin + Vector3.new(benchX - 1.65, SLAB_TOP_Y + benchHeight + 1.55, benchZ - 0.5),
		Color = Color3.fromRGB(255, 224, 160),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	local benchLight = Instance.new("PointLight")
	benchLight.Color = Color3.fromRGB(255, 214, 148)
	benchLight.Brightness = 0.85
	benchLight.Range = 9
	benchLight.Shadows = false
	benchLight.Parent = benchBulb

	-- Tool pegboard (перфопанель с рамкой и инструментами) above workbench
	local pegboardZ = -OUTER_DEPTH / 2 + WALL_THICKNESS + 0.08
	BuildUtils.createPart({
		Name = "ToolPegboardFrame",
		Size = Vector3.new(4.0, 3.0, 0.08),
		Position = origin + Vector3.new(benchX, SLAB_TOP_Y + 5.2, pegboardZ - 0.02),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "ToolPegboard",
		Size = Vector3.new(3.7, 2.7, 0.1),
		Position = origin + Vector3.new(benchX, SLAB_TOP_Y + 5.2, pegboardZ),
		Color = Color3.fromRGB(72, 76, 82),
		Material = Enum.Material.DiamondPlate,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	for i = 1, 6 do
		local toolX = benchX - 1.45 + (i - 1) * 0.58
		BuildUtils.createPart({
			Name = string.format("ToolSilhouette_%d", i),
			Size = Vector3.new(0.16, 1.1 + (i % 3) * 0.25, 0.06),
			Position = origin + Vector3.new(toolX, SLAB_TOP_Y + 5.2, pegboardZ + 0.08),
			Color = Color3.fromRGB(190, 194, 200),
			Material = Enum.Material.Metal,
			CanCollide = false,
			CastShadow = false,
			Parent = model,
		})
		-- Colored rubber handles on half the tools
		if i % 2 == 0 then
			BuildUtils.createPart({
				Name = string.format("ToolHandle_%d", i),
				Size = Vector3.new(0.22, 0.42, 0.09),
				Position = origin + Vector3.new(toolX, SLAB_TOP_Y + 5.65, pegboardZ + 0.09),
				Color = Color3.fromRGB(196, 54, 48),
				Material = Enum.Material.Rubber,
				CanCollide = false,
				CastShadow = false,
				Parent = model,
			})
		end
	end

	-- Wall clock & retro schematic poster on back wall
	BuildUtils.createCylinder({
		Name = "GarageWallClock",
		Size = Vector3.new(0.16, 1.5, 1.5),
		CFrame = CFrame.new(origin + Vector3.new(-3.8, SLAB_TOP_Y + 7.6, pegboardZ + 0.04)) * CFrame.Angles(0, math.pi / 2, 0),
		Color = Color3.fromRGB(238, 238, 234),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	local techPoster = BuildUtils.createPart({
		Name = "TechSchematicPoster",
		Size = Vector3.new(2.8, 2.0, 0.06),
		Position = origin + Vector3.new(-3.8, SLAB_TOP_Y + 5.2, pegboardZ + 0.04),
		Color = Color3.fromRGB(224, 218, 204),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	BuildUtils.attachSignGui(
		techPoster,
		Enum.NormalId.Back,
		"ВАЗ-2107 · СХЕМА\nТО И РЕГЛАМЕНТ",
		Color3.fromRGB(222, 216, 200),
		Color3.fromRGB(34, 48, 72),
		Color3.fromRGB(72, 76, 84),
		Vector2.new(280, 200)
	)

	-- Air compressor (компрессор) next to workbench
	local compX = -3.8
	local compZ = -OUTER_DEPTH / 2 + WALL_THICKNESS + 1.5
	BuildUtils.createCylinder({
		Name = "CompressorTank",
		Size = Vector3.new(2.6, 1.5, 1.5),
		CFrame = CFrame.new(origin + Vector3.new(compX, SLAB_TOP_Y + 1.05, compZ)) * CFrame.Angles(0, math.pi / 2, 0),
		Color = Color3.fromRGB(46, 98, 152),
		Material = Enum.Material.Metal,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "CompressorMotor",
		Size = Vector3.new(0.9, 0.75, 1.1),
		Position = origin + Vector3.new(compX, SLAB_TOP_Y + 2.15, compZ - 0.3),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = model,
	})

	-- Metal shelving unit (стеллаж) on the back wall cleanly between CompressorTank (-3.05) and Workbench (-0.35)
	local shelfX = -1.6
	local shelfWidth = 2.0
	local shelfDepth = 1.8
	local shelfHeight = 6.2
	local shelfCenterZ = -OUTER_DEPTH / 2 + WALL_THICKNESS + shelfDepth / 2 + 0.25

	for _, xOff in { -shelfWidth / 2 + 0.12, shelfWidth / 2 - 0.12 } do
		for _, zOff in { -shelfDepth / 2 + 0.12, shelfDepth / 2 - 0.12 } do
			BuildUtils.createPart({
				Name = "ShelfPost",
				Size = Vector3.new(0.16, shelfHeight, 0.16),
				Position = origin + Vector3.new(shelfX + xOff, SLAB_TOP_Y + shelfHeight / 2, shelfCenterZ + zOff),
				Color = DARK_STEEL_COLOR,
				Material = Enum.Material.Metal,
				Parent = model,
			})
		end
	end

	for _, levelY in { 1.2, 3.4, 5.6 } do
		BuildUtils.createPart({
			Name = "ShelfBoard",
			Size = Vector3.new(shelfWidth, 0.14, shelfDepth),
			Position = origin + Vector3.new(shelfX, SLAB_TOP_Y + levelY, shelfCenterZ),
			Color = Color3.fromRGB(110, 90, 68),
			Material = Enum.Material.Wood,
			Parent = model,
		})
	end

	-- Oil canisters, 12V battery & cardboard spare parts box on shelf
	for i, color in { Color3.fromRGB(186, 54, 48), Color3.fromRGB(48, 108, 168), Color3.fromRGB(204, 162, 46) } do
		BuildUtils.createPart({
			Name = string.format("Canister_%d", i),
			Size = Vector3.new(0.45, 1.05, 0.7),
			Position = origin + Vector3.new(shelfX - 0.56 + (i - 1) * 0.56, SLAB_TOP_Y + 3.4 + 0.6, shelfCenterZ),
			Color = color,
			Material = Enum.Material.Plastic,
			CastShadow = false,
			Parent = model,
		})
	end
	BuildUtils.createPart({
		Name = "SparePartsBox",
		Size = Vector3.new(1.3, 0.95, 1.2),
		Position = origin + Vector3.new(shelfX - 0.1, SLAB_TOP_Y + 1.2 + 0.55, shelfCenterZ),
		Color = Color3.fromRGB(174, 140, 100),
		Material = Enum.Material.Cardboard,
		CastShadow = false,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "CarBattery12V",
		Size = Vector3.new(1.15, 0.85, 0.9),
		Position = origin + Vector3.new(shelfX + 0.2, SLAB_TOP_Y + 5.6 + 0.5, shelfCenterZ),
		Color = Color3.fromRGB(34, 36, 40),
		Material = Enum.Material.SmoothPlastic,
		CastShadow = false,
		Parent = model,
	})

	-- Hydraulic floor jack (подкатной домкрат) parked beside the inspection pit
	BuildUtils.createPart({
		Name = "HydraulicJackBody",
		Size = Vector3.new(0.85, 0.42, 2.2),
		Position = origin + Vector3.new(9.45, SLAB_TOP_Y + 0.21, -4.5),
		Color = Color3.fromRGB(186, 42, 38),
		Material = Enum.Material.Metal,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "HydraulicJackHandle",
		Size = Vector3.new(0.1, 2.6, 0.1),
		CFrame = CFrame.new(origin + Vector3.new(9.45, SLAB_TOP_Y + 1.4, -3.2)) * CFrame.Angles(math.rad(-22), 0, 0),
		Color = Color3.fromRGB(190, 194, 200),
		Material = Enum.Material.Metal,
		Parent = model,
	})

	-- Red fire extinguisher (огнетушитель) near front-right entrance pillar
	BuildUtils.createVerticalCylinder(
		"FireExtinguisherBody",
		0.34,
		1.7,
		origin + Vector3.new(OUTER_WIDTH / 2 - WALL_THICKNESS - 0.6, SLAB_TOP_Y + 3.2, OUTER_DEPTH / 2 - WALL_THICKNESS - 0.25),
		Color3.fromRGB(186, 36, 34),
		Enum.Material.Metal,
		model
	)
	BuildUtils.createVerticalCylinder(
		"FireExtinguisherNozzle",
		0.11,
		0.35,
		origin + Vector3.new(OUTER_WIDTH / 2 - WALL_THICKNESS - 0.6, SLAB_TOP_Y + 4.2, OUTER_DEPTH / 2 - WALL_THICKNESS - 0.25),
		DARK_STEEL_COLOR,
		Enum.Material.Metal,
		model,
		false,
		false
	)

	-- Safety poster on left inner wall near front entrance
	local poster = BuildUtils.createPart({
		Name = "SafetyPoster",
		Size = Vector3.new(0.06, 2.2, 1.4),
		Position = origin + Vector3.new(-OUTER_WIDTH / 2 + WALL_THICKNESS + 0.08, SLAB_TOP_Y + 5.2, 14.1),
		Color = Color3.fromRGB(230, 224, 210),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	local posterGui = Instance.new("SurfaceGui")
	posterGui.Face = Enum.NormalId.Right
	posterGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	posterGui.PixelsPerStud = 60
	posterGui.Parent = poster
	local posterText = Instance.new("TextLabel")
	posterText.Size = UDim2.fromScale(1, 1)
	posterText.BackgroundColor3 = Color3.fromRGB(224, 216, 198)
	posterText.BorderSizePixel = 0
	posterText.Text = "ГСК-47\nСОБЛЮДАЙ\nПОЖАРНУЮ\nБЕЗОПАСНОСТЬ"
	posterText.TextColor3 = Color3.fromRGB(165, 38, 34)
	posterText.Font = Enum.Font.GothamBold
	posterText.TextScaled = true
	posterText.Parent = posterGui
end

--- Builds 5 sections x 5 tiers x 5 front-facing slots = 125 license plate storage slots (25 per section)
--- (Sections 1-4 along the right wall, Section 5 around the corner on the back wall).
local function buildPlateRacks(model: Model, origin: Vector3)
	local rackFolder = BuildUtils.getOrCreateFolder(model, "PlateStorageRacks")
	local slotsFolder = BuildUtils.getOrCreateFolder(model, "PlateStorageSlots")

	local rackDepth = 1.6
	local sectionWidth = 7.45
	local sectionStepZ = 7.50
	local rightSectionStartZ = -11.45 -- 4 sections span Z = [-15.18 .. +14.78], clear of back wall & extinguisher
	local tierLevels = { 1.15, 2.40, 3.65, 4.90, 6.15 }
	local slotsPerTier = 5
	local rackHeight = 7.45

	-- 5 crisp GOST plates per shelf bay (width = 1.20, step = 1.42 -> 0.22-stud clear spacing, 25 plates per section)
	local plateWidth = PlateStyles.RACK_PLATE_WIDTH
	local plateHeight = plateWidth / PlateStyles.ASPECT_RATIO
	local slotOffsets = { -2.84, -1.42, 0, 1.42, 2.84 }

	local samplePlates = {
		{ Letters = "ААА", Digits = "777", Region = "77", Rarity = "Legendary" },
		{ Letters = "ООО", Digits = "001", Region = "97", Rarity = "Epic" },
		{ Letters = "СРМ", Digits = "007", Region = "177", Rarity = "Rare" },
	}

	local rightRackX = OUTER_WIDTH / 2 - WALL_THICKNESS - 0.85 -- +13.15 against right wall
	local backRackZ = -OUTER_DEPTH / 2 + WALL_THICKNESS + 0.85 -- -15.15 against back wall
	local backSectionX = 7.85 -- spans X = [+4.12 .. +11.58], clear of right rack & shelf

	local slotIndex = 0
	for section = 1, 5 do
		local sectionFolder = BuildUtils.getOrCreateFolder(rackFolder, string.format("RackSection_%d", section))
		local isBackWall = (section == 5)
		local sectionCF = if isBackWall
			then CFrame.lookAt(
				origin + Vector3.new(backSectionX, 0, backRackZ),
				origin + Vector3.new(backSectionX, 0, backRackZ + 1)
			)
			else CFrame.lookAt(
				origin + Vector3.new(rightRackX, 0, rightSectionStartZ + (section - 1) * sectionStepZ),
				origin + Vector3.new(rightRackX - 1, 0, rightSectionStartZ + (section - 1) * sectionStepZ)
			)

		-- In sectionCF local coordinates: -Z points forward into the garage, +X points right along the bay
		-- Vertical steel posts for each rack section
		for _, zOff in { -rackDepth / 2 + 0.08, rackDepth / 2 - 0.08 } do
			for _, xOff in { -sectionWidth / 2 + 0.08, sectionWidth / 2 - 0.08 } do
				BuildUtils.createPart({
					Name = string.format("RackPost_%d", section),
					Size = Vector3.new(0.14, rackHeight, 0.14),
					CFrame = sectionCF * CFrame.new(xOff, SLAB_TOP_Y + rackHeight / 2, zOff),
					Color = DARK_STEEL_COLOR,
					Material = Enum.Material.Metal,
					Parent = sectionFolder,
				})
			end
		end

		-- Dark graphite back panel behind the section so white GOST plates pop with high contrast
		BuildUtils.createPart({
			Name = string.format("RackBackPanel_%d", section),
			Size = Vector3.new(sectionWidth - 0.16, rackHeight - 0.65, 0.06),
			CFrame = sectionCF * CFrame.new(0, SLAB_TOP_Y + (rackHeight - 0.45) / 2 + 0.2, rackDepth / 2 - 0.05),
			Color = Color3.fromRGB(32, 36, 44),
			Material = Enum.Material.Metal,
			CastShadow = false,
			Parent = sectionFolder,
		})

		-- Top cornice plate & crisp 1:1-aspect section label facing into the garage (-Z in sectionCF)
		local rackHeader = BuildUtils.createPart({
			Name = string.format("RackHeader_%d", section),
			Size = Vector3.new(sectionWidth, 0.45, 0.12),
			CFrame = sectionCF * CFrame.new(0, SLAB_TOP_Y + rackHeight - 0.15, -rackDepth / 2 + 0.06),
			Color = Color3.fromRGB(42, 68, 108),
			Material = Enum.Material.Metal,
			Parent = sectionFolder,
		})
		local headerGui = Instance.new("SurfaceGui")
		headerGui.Name = "SectionHeaderGui"
		headerGui.Adornee = rackHeader
		headerGui.Face = Enum.NormalId.Front
		headerGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		headerGui.CanvasSize = Vector2.new(745, 45)
		headerGui.LightInfluence = 0.2
		headerGui.Parent = rackHeader

		local headerLabel = Instance.new("TextLabel")
		headerLabel.Size = UDim2.fromScale(1, 1)
		headerLabel.BackgroundColor3 = Kit.ink
		headerLabel.BorderSizePixel = 0
		headerLabel.Font = Enum.Font.GothamBold
		headerLabel.Text = string.format("ХРАНЕНИЕ     /     СЕКЦИЯ  %02d", section)
		headerLabel.TextColor3 = Kit.amber
		headerLabel.TextSize = 28
		headerLabel.TextScaled = false
		headerLabel.Parent = headerGui

		for _, sign in { -1, 1 } do
			BuildUtils.createPart({
				Name = "RackCorner",
				Size = Vector3.new(0.16, 1.46, 0.07),
				CFrame = sectionCF * CFrame.new(sign * (sectionWidth/2 - 0.08), SLAB_TOP_Y + 0.77, -rackDepth/2 - 0.035),
				Color = Kit.amber,
				Material = Enum.Material.Metal,
				CanCollide = false,
				CastShadow = false,
				Parent = sectionFolder,
			})
		end
		-- Warm showcase LED strip under the top cornice (visual Neon accent, zero extra PointLight cost)
		BuildUtils.createPart({
			Name = string.format("RackLedStrip_%d", section),
			Size = Vector3.new(sectionWidth - 0.36, 0.05, 0.08),
			CFrame = sectionCF * CFrame.new(0, SLAB_TOP_Y + rackHeight - 0.40, -rackDepth / 2 + 0.04),
			Color = Color3.fromRGB(255, 240, 206),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = sectionFolder,
		})

		for tierIdx, levelY in tierLevels do
			BuildUtils.createPart({
				Name = string.format("RackShelf_%d_%d", section, tierIdx),
				Size = Vector3.new(sectionWidth, 0.1, rackDepth),
				CFrame = sectionCF * CFrame.new(0, SLAB_TOP_Y + levelY, 0),
				Color = Color3.fromRGB(82, 86, 92),
				Material = Enum.Material.Metal,
				Parent = sectionFolder,
			})

			local shelfTopY = SLAB_TOP_Y + levelY + 0.05
			local slotY = shelfTopY + 0.044 + plateHeight / 2
			local slotFrontZ = -0.44

			-- Unified full-width metal display rail slightly behind the plates (replaces per-slot stands)
			BuildUtils.createPart({
				Name = string.format("ShelfRail_%d_%d", section, tierIdx),
				Size = Vector3.new(sectionWidth - 0.30, 0.045, 0.14),
				CFrame = sectionCF * CFrame.new(0, shelfTopY + 0.022, slotFrontZ + 0.07),
				Color = Color3.fromRGB(54, 58, 66),
				Material = Enum.Material.Metal,
				CastShadow = false,
				Parent = sectionFolder,
			})

			-- 5 front-facing plate slots per shelf bay (25 per section, Slot_001 .. Slot_125)
			for slotInTier = 1, slotsPerTier do
				slotIndex += 1
				local slotXOffset = slotOffsets[slotInTier]
				local slotCF = sectionCF * CFrame.new(slotXOffset, slotY, slotFrontZ)

				-- Slot anchor marker for plate placement system (Slot_001 .. Slot_125)
				local slotMarker = BuildUtils.createPart({
					Name = string.format("Slot_%03d", slotIndex),
					Size = Vector3.new(plateWidth, plateHeight, 0.06),
					CFrame = slotCF,
					Transparency = 1,
					CanCollide = false,
					CastShadow = false,
					Parent = slotsFolder,
				})
				slotMarker:SetAttribute("SlotIndex", slotIndex)

				-- Populate first 3 slots with authentic sample Russian GOST plates when unowned
				local sample = samplePlates[slotIndex]
				if sample then
					PlateModelBuilder.build({
						name = string.format("SamplePlate_%03d", slotIndex),
						letters = sample.Letters,
						digits = sample.Digits,
						region = sample.Region,
						rarity = sample.Rarity,
						width = plateWidth,
						thickness = 0.065,
						cframe = slotCF,
						includeBolts = true,
						highDetail = true,
						emitPointLight = false,
						parent = rackFolder,
					})
				end
			end
		end
	end
end

--- Builds the walkable basement (погреб/подвал) with staircase, lights, and props.
local function buildBasement(model: Model, origin: Vector3)
	local basementFolder = BuildUtils.getOrCreateFolder(model, "Basement")

	-- Outer wall faces sit at +-10.6 (X) and +-14.6 (Z), matching PlateauBuilder's cutout
	-- so there is zero overlap or Z-fighting with EarthBase/GrassSurface.
	local floorY = -10.0
	local ceilingY = 0.0
	local wallHeight = ceilingY - floorY -- 10.0
	local halfW = 9.8
	local halfD = 13.8
	local wallThick = 0.8

	-- Basement concrete floor
	BuildUtils.createPart({
		Name = "BasementFloor",
		Size = Vector3.new(halfW * 2 + wallThick * 2, 0.6, halfD * 2 + wallThick * 2),
		Position = origin + Vector3.new(0, floorY - 0.3, 0),
		Color = Color3.fromRGB(98, 98, 96),
		Material = Enum.Material.Concrete,
		Parent = basementFolder,
	})

	-- Basement perimeter concrete walls (Y = -10.0 to 0.0)
	BuildUtils.createPart({
		Name = "BasementWallNorth",
		Size = Vector3.new(halfW * 2 + wallThick * 2, wallHeight, wallThick),
		Position = origin + Vector3.new(0, floorY + wallHeight / 2, -(halfD + wallThick / 2)),
		Color = Color3.fromRGB(118, 116, 110),
		Material = Enum.Material.Concrete,
		Parent = basementFolder,
	})
	BuildUtils.createPart({
		Name = "BasementWallSouth",
		Size = Vector3.new(halfW * 2 + wallThick * 2, wallHeight, wallThick),
		Position = origin + Vector3.new(0, floorY + wallHeight / 2, halfD + wallThick / 2),
		Color = Color3.fromRGB(118, 116, 110),
		Material = Enum.Material.Concrete,
		Parent = basementFolder,
	})
	BuildUtils.createPart({
		Name = "BasementWallWest",
		Size = Vector3.new(wallThick, wallHeight, halfD * 2),
		Position = origin + Vector3.new(-(halfW + wallThick / 2), floorY + wallHeight / 2, 0),
		Color = Color3.fromRGB(118, 116, 110),
		Material = Enum.Material.Concrete,
		Parent = basementFolder,
	})
	BuildUtils.createPart({
		Name = "BasementWallEast",
		Size = Vector3.new(wallThick, wallHeight, halfD * 2),
		Position = origin + Vector3.new(halfW + wallThick / 2, floorY + wallHeight / 2, 0),
		Color = Color3.fromRGB(118, 116, 110),
		Material = Enum.Material.Concrete,
		Parent = basementFolder,
	})

	-- Staircase descending from Z = -1.9 (Y = 0.55) to Z = -10.6 (Y = -10.0) along X = -8.7
	-- Leaves ~3.2 studs of open landing space before the North basement wall (Z = -13.8)
	local stepCount = 17
	local startZ = -1.9
	local endZ = -10.6
	local startY = SLAB_TOP_Y - 0.3
	local endY = floorY + 0.3
	for i = 1, stepCount do
		local alpha = (i - 1) / (stepCount - 1)
		local stepZ = startZ + (endZ - startZ) * alpha
		local stepY = startY + (endY - startY) * alpha
		BuildUtils.createPart({
			Name = string.format("BasementStep_%d", i),
			Size = Vector3.new(3.6, 0.65, 0.72),
			Position = origin + Vector3.new(-8.7, stepY, stepZ),
			Color = Color3.fromRGB(112, 86, 62),
			Material = Enum.Material.WoodPlanks,
			Parent = basementFolder,
		})
	end

	-- Basement ceiling lights (warm industrial bulbs)
	for _, zPos in { -6.5, 5.5 } do
		local lamp = BuildUtils.createPart({
			Name = "BasementLamp",
			Size = Vector3.new(1.4, 0.18, 0.5),
			Position = origin + Vector3.new(1.0, ceilingY - 0.15, zPos),
			Color = Color3.fromRGB(255, 224, 172),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = basementFolder,
		})
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 214, 158)
		light.Brightness = 1.5
		light.Range = 24
		light.Shadows = false
		light.Parent = lamp
	end

	-- Overhead utility pipes along basement ceiling
	BuildUtils.createPart({
		Name = "BasementPipe",
		Size = Vector3.new(0.28, 0.28, halfD * 2 - 1),
		Position = origin + Vector3.new(8.6, ceilingY - 0.45, 0),
		Color = Color3.fromRGB(88, 94, 98),
		Material = Enum.Material.Metal,
		Parent = basementFolder,
	})

	-- Old garage sofa (диванчик) with armrests & pillows on right side of basement
	local sofaX = 7.4
	local sofaZ = 4.0
	BuildUtils.createPart({
		Name = "BasementSofaBase",
		Size = Vector3.new(3.0, 1.1, 6.2),
		Position = origin + Vector3.new(sofaX, floorY + 0.55, sofaZ),
		Color = Color3.fromRGB(98, 68, 52),
		Material = Enum.Material.Fabric,
		Parent = basementFolder,
	})
	BuildUtils.createPart({
		Name = "BasementSofaBack",
		Size = Vector3.new(0.6, 1.5, 6.2),
		Position = origin + Vector3.new(sofaX + 1.2, floorY + 1.8, sofaZ),
		Color = Color3.fromRGB(98, 68, 52),
		Material = Enum.Material.Fabric,
		Parent = basementFolder,
	})
	for _, zArm in { -2.85, 2.85 } do
		BuildUtils.createPart({
			Name = "BasementSofaArm",
			Size = Vector3.new(3.0, 0.75, 0.5),
			Position = origin + Vector3.new(sofaX, floorY + 1.45, sofaZ + zArm),
			Color = Color3.fromRGB(84, 58, 44),
			Material = Enum.Material.Fabric,
			Parent = basementFolder,
		})
	end
	for _, zPillow in { -1.6, 1.6 } do
		BuildUtils.createPart({
			Name = "BasementSofaPillow",
			Size = Vector3.new(0.45, 0.85, 1.15),
			CFrame = CFrame.new(origin + Vector3.new(sofaX + 0.75, floorY + 1.5, sofaZ + zPillow)) * CFrame.Angles(0, 0, math.rad(-14)),
			Color = Color3.fromRGB(162, 118, 68),
			Material = Enum.Material.Fabric,
			CanCollide = false,
			CastShadow = false,
			Parent = basementFolder,
		})
	end

	-- Stacked spare tires in basement corner
	for i = 1, 4 do
		BuildUtils.createVerticalCylinder(
			string.format("BasementTire_%d", i),
			1.15,
			0.65,
			origin + Vector3.new(7.4, floorY + 0.33 + (i - 1) * 0.65, -10.5),
			Color3.fromRGB(34, 34, 36),
			Enum.Material.Rubber,
			basementFolder
		)
	end

	-- Metal oil barrels
	for idx, zOff in { 8.5, 11.0 } do
		BuildUtils.createVerticalCylinder(
			string.format("BasementBarrel_%d", idx),
			0.92,
			2.8,
			origin + Vector3.new(-8.2, floorY + 1.4, zOff),
			if idx == 1 then Color3.fromRGB(52, 88, 128) else Color3.fromRGB(142, 62, 52),
			Enum.Material.Metal,
			basementFolder
		)
	end

	-- Cozy patterned rug (ковёр) in front of the sofa
	BuildUtils.createPart({
		Name = "BasementRug",
		Size = Vector3.new(5.6, 0.04, 7.6),
		Position = origin + Vector3.new(3.2, floorY + 0.02, sofaZ),
		Color = Color3.fromRGB(128, 44, 42),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		CastShadow = false,
		Parent = basementFolder,
	})
	BuildUtils.createPart({
		Name = "BasementRugPattern",
		Size = Vector3.new(4.4, 0.05, 6.4),
		Position = origin + Vector3.new(3.2, floorY + 0.025, sofaZ),
		Color = Color3.fromRGB(168, 128, 72),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		CastShadow = false,
		Parent = basementFolder,
	})
	BuildUtils.createPart({
		Name = "BasementRugCenter",
		Size = Vector3.new(3.6, 0.06, 5.4),
		Position = origin + Vector3.new(3.2, floorY + 0.03, sofaZ),
		Color = Color3.fromRGB(112, 36, 36),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		CastShadow = false,
		Parent = basementFolder,
	})

	-- Coffee table with mug & retro TV stand facing the sofa
	BuildUtils.createPart({
		Name = "BasementCoffeeTable",
		Size = Vector3.new(1.8, 1.1, 3.2),
		Position = origin + Vector3.new(3.6, floorY + 0.55, sofaZ),
		Color = Color3.fromRGB(110, 80, 54),
		Material = Enum.Material.Wood,
		Parent = basementFolder,
	})
	BuildUtils.createVerticalCylinder(
		"BasementTableMug",
		0.14,
		0.26,
		origin + Vector3.new(3.7, floorY + 1.23, sofaZ - 0.6),
		Color3.fromRGB(232, 232, 226),
		Enum.Material.SmoothPlastic,
		basementFolder,
		false,
		false
	)
	BuildUtils.createPart({
		Name = "BasementTVStand",
		Size = Vector3.new(1.6, 1.6, 2.6),
		Position = origin + Vector3.new(0.4, floorY + 0.8, sofaZ),
		Color = Color3.fromRGB(84, 62, 44),
		Material = Enum.Material.Wood,
		Parent = basementFolder,
	})
	BuildUtils.createPart({
		Name = "BasementRetroTV",
		Size = Vector3.new(1.3, 1.4, 1.9),
		Position = origin + Vector3.new(0.4, floorY + 2.3, sofaZ),
		Color = Color3.fromRGB(48, 44, 42),
		Material = Enum.Material.SmoothPlastic,
		Parent = basementFolder,
	})
	BuildUtils.createPart({
		Name = "BasementTVScreen",
		Size = Vector3.new(0.06, 1.0, 1.4),
		Position = origin + Vector3.new(1.06, floorY + 2.35, sofaZ),
		Color = Color3.fromRGB(68, 92, 112),
		Material = Enum.Material.Neon,
		Parent = basementFolder,
	})

	-- Vintage fridge (холодильник) in front-right corner
	BuildUtils.createPart({
		Name = "BasementFridge",
		Size = Vector3.new(2.2, 4.8, 2.2),
		Position = origin + Vector3.new(8.2, floorY + 2.4, 11.4),
		Color = Color3.fromRGB(224, 224, 218),
		Material = Enum.Material.Metal,
		Parent = basementFolder,
	})
	BuildUtils.createPart({
		Name = "BasementFridgeHandle",
		Size = Vector3.new(0.16, 0.9, 0.14),
		Position = origin + Vector3.new(7.05, floorY + 3.0, 11.0),
		Color = Color3.fromRGB(180, 184, 190),
		Material = Enum.Material.Metal,
		Parent = basementFolder,
	})

	-- Preserves & jars rack (полка "Закатки удачи") along back wall
	local preservesFolder = BuildUtils.getOrCreateFolder(basementFolder, "CellarPreservesGroup")
	local cellarRackX = 2.0
	local cellarRackZ = -12.6
	for _, xPost in { cellarRackX - 3.35, cellarRackX + 3.35 } do
		BuildUtils.createPart({
			Name = "CellarShelfPost",
			Size = Vector3.new(0.18, 5.2, 1.55),
			Position = origin + Vector3.new(xPost, floorY + 2.6, cellarRackZ),
			Color = Color3.fromRGB(92, 68, 46),
			Material = Enum.Material.WoodPlanks,
			Parent = preservesFolder,
		})
	end
	local midShelf: Part? = nil
	for idx, levelY in { 1.1, 2.8, 4.5 } do
		local shelfPart = BuildUtils.createPart({
			Name = "CellarShelf",
			Size = Vector3.new(6.52, 0.15, 1.6),
			Position = origin + Vector3.new(cellarRackX, floorY + levelY, cellarRackZ),
			Color = Color3.fromRGB(116, 88, 60),
			Material = Enum.Material.WoodPlanks,
			Parent = preservesFolder,
		})
		if idx == 2 then
			midShelf = shelfPart
		end
	end
	-- Header board on top of shelf facing +Z into the basement room
	local shelfHeader = BuildUtils.createPart({
		Name = "CellarShelfHeader",
		Size = Vector3.new(5.6, 0.9, 0.14),
		Position = origin + Vector3.new(cellarRackX, floorY + 5.15, cellarRackZ + 0.72),
		Color = Color3.fromRGB(48, 34, 24),
		Material = Enum.Material.Wood,
		Parent = preservesFolder,
	})
	BuildUtils.attachSignGui(
		shelfHeader,
		Enum.NormalId.Back,
		"ЗАКАТКИ УДАЧИ",
		Color3.fromRGB(48, 34, 24),
		Color3.fromRGB(246, 214, 108),
		Color3.fromRGB(184, 134, 52),
		Vector2.new(420, 84)
	)
	local preserveJarSpecs = {
		{ X = -2.4, Y = 2.8, Color = Color3.fromRGB(76, 158, 72) }, -- Бочковые огурчики
		{ X = -0.8, Y = 2.8, Color = Color3.fromRGB(196, 48, 68) }, -- Вишнёвый компот
		{ X = 0.8, Y = 2.8, Color = Color3.fromRGB(204, 62, 118) }, -- Малиновое варенье
		{ X = 2.4, Y = 2.8, Color = Color3.fromRGB(232, 174, 58) }, -- Царские грузди
		{ X = -2.2, Y = 1.1, Color = Color3.fromRGB(184, 52, 44) },
		{ X = -0.7, Y = 1.1, Color = Color3.fromRGB(76, 134, 62) },
		{ X = 0.9, Y = 1.1, Color = Color3.fromRGB(214, 154, 48) },
		{ X = 2.3, Y = 1.1, Color = Color3.fromRGB(156, 48, 86) },
	}
	for i, jar in preserveJarSpecs do
		local jarPos = origin + Vector3.new(cellarRackX + jar.X, floorY + jar.Y + 0.46, cellarRackZ)
		BuildUtils.createVerticalCylinder(
			string.format("PreserveJar_%d", i),
			0.3,
			0.78,
			jarPos,
			jar.Color,
			Enum.Material.Glass,
			preservesFolder,
			false,
			false
		)
		BuildUtils.createVerticalCylinder(
			string.format("PreserveJarLid_%d", i),
			0.27,
			0.1,
			jarPos + Vector3.new(0, 0.44, 0),
			Color3.fromRGB(218, 184, 92),
			Enum.Material.Metal,
			preservesFolder,
			false,
			false
		)
	end

	local shelfAnchor = BuildUtils.createPart({
		Name = "CellarShelfAnchor",
		Size = Vector3.new(6.8, 3.2, 2.0),
		Position = origin + Vector3.new(cellarRackX, floorY + 2.6, cellarRackZ + 0.4),
		Transparency = 1,
		CanCollide = false,
		CastShadow = false,
		Parent = preservesFolder,
	})
	local preservesPrompt = Instance.new("ProximityPrompt")
	preservesPrompt.Name = "CellarPreservesPrompt"
	preservesPrompt.ActionText = "Открыть закатки"
	preservesPrompt.ObjectText = "Закатки удачи"
	preservesPrompt.KeyboardKeyCode = Enum.KeyCode.E
	preservesPrompt.MaxActivationDistance = 10
	preservesPrompt.HoldDuration = 0
	preservesPrompt.RequiresLineOfSight = false
	preservesPrompt.Enabled = false
	preservesPrompt.Parent = midShelf or shelfAnchor

	-- Workshop drill/lathe bench along left wall
	BuildUtils.createPart({
		Name = "BasementWorkbench",
		Size = Vector3.new(2.4, 2.6, 5.4),
		Position = origin + Vector3.new(-8.2, floorY + 1.3, 1.5),
		Color = Color3.fromRGB(104, 78, 54),
		Material = Enum.Material.Wood,
		Parent = basementFolder,
	})
	BuildUtils.createPart({
		Name = "BasementDrillPress",
		Size = Vector3.new(1.1, 2.1, 1.1),
		Position = origin + Vector3.new(-8.2, floorY + 3.65, 2.6),
		Color = Color3.fromRGB(52, 92, 74),
		Material = Enum.Material.Metal,
		Parent = basementFolder,
	})

	-- 4 Interactive Collection Crates ("Ящики коллекций", up to 100 matching plates each)
	local crateCentersX = { -4.5, -1.5, 1.5, 4.5 }
	local crateZ = 12.1
	for crateIdx, crateX in crateCentersX do
		local crateModel = Instance.new("Model")
		crateModel.Name = string.format("CollectionCrate_%d", crateIdx)
		crateModel.Parent = basementFolder

		local crateBody = BuildUtils.createPart({
			Name = "CrateBody",
			Size = Vector3.new(2.3, 1.85, 2.0),
			Position = origin + Vector3.new(crateX, floorY + 0.925, crateZ),
			Color = Color3.fromRGB(134, 102, 66),
			Material = Enum.Material.WoodPlanks,
			Parent = crateModel,
		})
		BuildUtils.createPart({
			Name = "CrateLid",
			Size = Vector3.new(2.44, 0.22, 2.14),
			Position = origin + Vector3.new(crateX, floorY + 1.96, crateZ),
			Color = Color3.fromRGB(112, 82, 52),
			Material = Enum.Material.WoodPlanks,
			Parent = crateModel,
		})
		for _, bandY in { 0.45, 1.45 } do
			BuildUtils.createPart({
				Name = "CrateSteelBand",
				Size = Vector3.new(2.36, 0.14, 2.06),
				Position = origin + Vector3.new(crateX, floorY + bandY, crateZ),
				Color = DARK_STEEL_COLOR,
				Material = Enum.Material.Metal,
				CastShadow = false,
				Parent = crateModel,
			})
		end

		-- Front nameplate plaque facing North (-Z = Enum.NormalId.Front)
		local plaque = BuildUtils.createPart({
			Name = "CratePlaque",
			Size = Vector3.new(1.92, 1.16, 0.08),
			Position = origin + Vector3.new(crateX, floorY + 0.95, crateZ - 1.07),
			Color = Color3.fromRGB(28, 34, 44),
			Material = Enum.Material.SmoothPlastic,
			Parent = crateModel,
		})
		local plaqueGui = Instance.new("SurfaceGui")
		plaqueGui.Name = "PlaqueGui"
		plaqueGui.Adornee = plaque
		plaqueGui.Face = Enum.NormalId.Front
		plaqueGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		plaqueGui.CanvasSize = Vector2.new(320, 190)
		plaqueGui.LightInfluence = 0.2
		plaqueGui.Parent = plaque

		local bg = Instance.new("Frame")
		bg.Name = "Background"
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundColor3 = Color3.fromRGB(20, 26, 36)
		bg.BorderSizePixel = 0
		bg.Parent = plaqueGui

		local border = Instance.new("UIStroke")
		border.Color = Color3.fromRGB(218, 172, 62)
		border.Thickness = 4
		border.Parent = bg

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Name = "TitleLabel"
		titleLbl.BackgroundTransparency = 1
		titleLbl.Position = UDim2.fromOffset(10, 12)
		titleLbl.Size = UDim2.new(1, -20, 0, 42)
		titleLbl.Font = Enum.Font.GothamBold
		titleLbl.Text = string.format("ЯЩИК №%d", crateIdx)
		titleLbl.TextColor3 = Color3.fromRGB(242, 246, 252)
		titleLbl.TextScaled = true
		titleLbl.Parent = bg

		local ruleLbl = Instance.new("TextLabel")
		ruleLbl.Name = "RuleLabel"
		ruleLbl.BackgroundTransparency = 1
		ruleLbl.Position = UDim2.fromOffset(10, 66)
		ruleLbl.Size = UDim2.new(1, -20, 0, 52)
		ruleLbl.Font = Enum.Font.GothamBold
		ruleLbl.Text = "ПУСТОЙ"
		ruleLbl.TextColor3 = Color3.fromRGB(168, 178, 192)
		ruleLbl.TextScaled = true
		ruleLbl.Parent = bg

		local countLbl = Instance.new("TextLabel")
		countLbl.Name = "CountLabel"
		countLbl.BackgroundTransparency = 1
		countLbl.Position = UDim2.fromOffset(10, 126)
		countLbl.Size = UDim2.new(1, -20, 0, 46)
		countLbl.Font = Enum.Font.Code
		countLbl.Text = "0 / 100 ШТ."
		countLbl.TextColor3 = Color3.fromRGB(224, 232, 242)
		countLbl.TextScaled = true
		countLbl.Parent = bg

		-- Angled showcase mount on top of lid for live 3D GOST sample plate (-Z is LookVector)
		local mountPos = origin + Vector3.new(crateX, floorY + 2.34, crateZ - 0.15)
		BuildUtils.createPart({
			Name = "CrateSampleMount",
			Size = Vector3.new(2.0, 0.48, 0.05),
			CFrame = CFrame.lookAt(mountPos, mountPos + Vector3.new(0, 0.35, -1)),
			Transparency = 1,
			CanCollide = false,
			CastShadow = false,
			Parent = crateModel,
		})

		local crateAnchor = BuildUtils.createPart({
			Name = string.format("CrateInteractAnchor_%d", crateIdx),
			Size = Vector3.new(2.3, 2.2, 2.2),
			Position = origin + Vector3.new(crateX, floorY + 1.1, crateZ),
			Transparency = 1,
			CanCollide = false,
			CastShadow = false,
			Parent = crateModel,
		})
		local cratePrompt = Instance.new("ProximityPrompt")
		cratePrompt.Name = "CratePrompt"
		cratePrompt.ActionText = string.format("Открыть ящик №%d", crateIdx)
		cratePrompt.ObjectText = "Ящик коллекций (до 100 шт.)"
		cratePrompt.KeyboardKeyCode = Enum.KeyCode.E
		cratePrompt.MaxActivationDistance = 9
		cratePrompt.HoldDuration = 0
		cratePrompt.RequiresLineOfSight = false
		cratePrompt.Enabled = false
		cratePrompt:SetAttribute("CrateIndex", crateIdx)
		cratePrompt.Parent = crateBody
	end
end

--- Builds 6 large wall-mounted showcase plaques on the open left wall for personal plates.
local function buildWallPlateMounts(model: Model, origin: Vector3)
	local wallFolder = BuildUtils.getOrCreateFolder(model, "WallPlateMounts")
	local wallX = -OUTER_WIDTH / 2 + WALL_THICKNESS + 0.06 -- -13.94

	local wallPlateWidth = 4.35
	local wallPlateHeight = wallPlateWidth / PlateStyles.ASPECT_RATIO

	-- Overhead gallery light bar & title header above the 6 showcase mounts
	BuildUtils.createPart({
		Name = "GalleryLightHood",
		Size = Vector3.new(0.75, 0.22, 14.4),
		Position = origin + Vector3.new(wallX + 0.42, 8.75, 3.0),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		CastShadow = false,
		Parent = wallFolder,
	})
	local galleryStrip = BuildUtils.createPart({
		Name = "GalleryLightStrip",
		Size = Vector3.new(0.35, 0.1, 13.8),
		Position = origin + Vector3.new(wallX + 0.45, 8.62, 3.0),
		Color = Color3.fromRGB(255, 232, 186),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CastShadow = false,
		Parent = wallFolder,
	})
	local galleryLight = Instance.new("PointLight")
	galleryLight.Color = Color3.fromRGB(255, 228, 178)
	galleryLight.Brightness = 0.9
	galleryLight.Range = 14
	galleryLight.Shadows = false
	galleryLight.Parent = galleryStrip

	local galleryHeader = BuildUtils.createPart({
		Name = "GalleryHeaderSign",
		Size = Vector3.new(0.08, 0.65, 7.6),
		Position = origin + Vector3.new(wallX + 0.04, 9.35, 3.0),
		Color = Color3.fromRGB(28, 52, 92),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CastShadow = false,
		Parent = wallFolder,
	})
	BuildUtils.attachSignGui(
		galleryHeader,
		Enum.NormalId.Right,
		"ДОСКА ПОЧЁТА // ЛУЧШИЕ НОМЕРА",
		Color3.fromRGB(28, 52, 92),
		Color3.fromRGB(244, 210, 76),
		Color3.fromRGB(220, 224, 232),
		Vector2.new(480, 56)
	)

	local colZPositions = { -1.8, 3.0, 7.8 }
	local rowYPositions = { 7.4, 5.4 }

	local slotIndex = 0
	for _, posY in rowYPositions do
		for _, posZ in colZPositions do
			slotIndex += 1
			local mountFolder = BuildUtils.getOrCreateFolder(wallFolder, string.format("WallMount_%d", slotIndex))

			-- Backing plaque on the wall (matched to GOST 520:112 proportions)
			BuildUtils.createPart({
				Name = string.format("WallPlaque_%d", slotIndex),
				Size = Vector3.new(0.1, wallPlateHeight + 0.34, wallPlateWidth + 0.36),
				Position = origin + Vector3.new(wallX, posY, posZ),
				Color = Color3.fromRGB(48, 44, 40),
				Material = Enum.Material.Wood,
				Parent = mountFolder,
			})

			-- Inner mount slot (anchor for hanging a custom/favorite license plate)
			local mountSlot = BuildUtils.createPart({
				Name = string.format("WallSlot_%d", slotIndex),
				Size = Vector3.new(0.08, wallPlateHeight, wallPlateWidth),
				Position = origin + Vector3.new(wallX + 0.06, posY, posZ),
				Color = Color3.fromRGB(64, 68, 74),
				Material = Enum.Material.SmoothPlastic,
				Parent = mountFolder,
			})
			mountSlot:SetAttribute("WallSlotIndex", slotIndex)

			local gui = Instance.new("SurfaceGui")
			gui.Adornee = mountSlot
			gui.Face = Enum.NormalId.Right
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 70
			gui.Parent = mountSlot

			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundColor3 = Color3.fromRGB(52, 56, 62)
			label.BorderSizePixel = 1
			label.BorderColor3 = Color3.fromRGB(110, 116, 126)
			label.Text = string.format("МЕСТО #%d", slotIndex)
			label.TextColor3 = Color3.fromRGB(165, 172, 182)
			label.Font = Enum.Font.GothamMedium
			label.TextScaled = true
			label.Parent = gui
		end
	end
end

--- Builds a framed owner portrait plaque on the exterior front-right pillar at the entrance.
local function buildOwnerPortrait(model: Model, origin: Vector3)
	local portraitX = OUTER_WIDTH / 2 - 3.25 -- +11.75 (centered on right front brick pillar)
	local frontZ = OUTER_DEPTH / 2 + 0.08
	local portraitY = SLAB_TOP_Y + 5.6

	-- Enamel portrait frame and lamp
	BuildUtils.createPart({
		Name = "OwnerPortraitFrame",
		Size = Vector3.new(2.6, 3.4, 0.14),
		Position = origin + Vector3.new(portraitX, portraitY, frontZ),
		Color = Kit.ink,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "OwnerPortraitLampArm",
		Size = Vector3.new(0.16, 0.12, 0.55),
		Position = origin + Vector3.new(portraitX, portraitY + 1.85, frontZ + 0.25),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "OwnerPortraitLampBar",
		Size = Vector3.new(1.3, 0.14, 0.24),
		Position = origin + Vector3.new(portraitX, portraitY + 1.82, frontZ + 0.52),
		Color = Color3.fromRGB(255, 228, 174),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})

	local canvas = BuildUtils.createPart({
		Name = "OwnerPortraitCanvas",
		Size = Vector3.new(2.2, 3.0, 0.1),
		Position = origin + Vector3.new(portraitX, portraitY, frontZ + 0.1),
		Color = Color3.fromRGB(36, 44, 58),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local gui = Instance.new("SurfaceGui")
	gui.Name = "PortraitGui"
	gui.Adornee = canvas
	gui.Face = Enum.NormalId.Back -- +Z in Roblox is NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(300, 420)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.Parent = canvas

	local root = Instance.new("Frame")
	root.Name = "Root"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromRGB(32, 40, 54)
	root.BorderSizePixel = 0
	root.Parent = gui

	local header = Instance.new("TextLabel")
	header.Name = "Header"
	header.Size = UDim2.fromScale(1, 0.15)
	header.BackgroundColor3 = Color3.fromRGB(44, 96, 168)
	header.BorderSizePixel = 0
	header.Text = "ВЛАДЕЛЕЦ ГАРАЖА"
	header.TextColor3 = Color3.fromRGB(245, 248, 255)
	header.Font = Enum.Font.GothamBold
	header.TextScaled = true
	header.Parent = root

	local avatar = Instance.new("ImageLabel")
	avatar.Name = "AvatarImage"
	avatar.Size = UDim2.fromScale(0.76, 0.56)
	avatar.Position = UDim2.fromScale(0.12, 0.19)
	avatar.BackgroundColor3 = Color3.fromRGB(48, 58, 74)
	avatar.BorderSizePixel = 0
	avatar.Image = ""
	avatar.Parent = root

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.08, 0)
	corner.Parent = avatar

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "NicknameLabel"
	nameLabel.Size = UDim2.fromScale(0.92, 0.18)
	nameLabel.Position = UDim2.fromScale(0.04, 0.78)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text = "СВОБОДНО"
	nameLabel.TextColor3 = Color3.fromRGB(245, 248, 255)
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextScaled = true
	nameLabel.Parent = root
end

--- Closes the swinging gates of `model` immediately if left open.
function RussianGarageBuilder.closeGates(model: Model)
	local closer = gateClosers[model]
	if closer then
		closer()
	end
end

--- Builds the furnished VIP 2nd floor ("Мансарда") with L-shaped staircase,
--- panoramic window, billiard table, VIP lounge + 65" TV, mini-bar, and trophy display.
local function buildSecondFloor(model: Model, origin: Vector3)
	local folder = BuildUtils.getOrCreateFolder(model, "SecondFloorGroup")

	local floorTopY = SLAB_TOP_Y + BACK_HEIGHT -- 13.05
	local floorThick = 0.40
	local floorCenterY = floorTopY - floorThick / 2 -- 12.85 (bottom = 12.65)
	local wallBackH = 10.0
	local wallFrontH = 11.5
	local slopeDelta2 = wallFrontH - wallBackH
	local halfW = OUTER_WIDTH / 2
	local halfD = OUTER_DEPTH / 2

	-- 1. Walkable L-shaped staircase from 1st floor (0.55) to 2nd floor (13.05)
	local landingY = 6.80
	local landingCenterZ = -14.3
	local flight1X = -12.3
	local flight1Steps = 11
	local f1StartZ = -4.6
	local f1EndZ = -12.8
	for i = 1, flight1Steps do
		local alpha = i / (flight1Steps + 1)
		local stepY = SLAB_TOP_Y + (landingY - SLAB_TOP_Y) * alpha
		local stepZ = f1StartZ + (f1EndZ - f1StartZ) * alpha
		BuildUtils.createPart({
			Name = string.format("Floor2Stair1_%d", i),
			Size = Vector3.new(3.1, 0.42, 0.92),
			Position = origin + Vector3.new(flight1X, stepY - 0.18, stepZ),
			Color = Color3.fromRGB(122, 88, 58),
			Material = Enum.Material.WoodPlanks,
			Parent = folder,
		})
	end

	-- Mid-landing in back-left corner
	BuildUtils.createPart({
		Name = "Floor2StairLanding",
		Size = Vector3.new(3.2, 0.40, 3.0),
		Position = origin + Vector3.new(flight1X, landingY - 0.20, landingCenterZ),
		Color = Color3.fromRGB(110, 78, 50),
		Material = Enum.Material.WoodPlanks,
		Parent = folder,
	})

	-- Flight 2 rising eastward along back wall
	local flight2Steps = 10
	local f2StartX = -10.5
	local f2EndX = -2.5
	for i = 1, flight2Steps do
		local alpha = i / (flight2Steps + 1)
		local stepX = f2StartX + (f2EndX - f2StartX) * alpha
		local stepY = landingY + (floorTopY - landingY) * alpha
		BuildUtils.createPart({
			Name = string.format("Floor2Stair2_%d", i),
			Size = Vector3.new(0.95, 0.42, 3.0),
			Position = origin + Vector3.new(stepX, stepY - 0.18, landingCenterZ),
			Color = Color3.fromRGB(122, 88, 58),
			Material = Enum.Material.WoodPlanks,
			Parent = folder,
		})
	end

	-- Tie both flights to the landing with steel stringers and supported rails.
	local function stairFrame(a: Vector3, b: Vector3, offset: Vector3)
		local center = (a + b) / 2
		for _, sign in { -1, 1 } do
			local shift = offset * sign - Vector3.new(0, 0.39, 0)
			BuildUtils.createPart({
				Name = "Floor2Stringer",
				Size = Vector3.new(0.18, 0.32, (a-b).Magnitude + 0.48),
				CFrame = CFrame.lookAt(center + shift, b + shift),
				Color = Kit.steel,
				Material = Enum.Material.Metal,
				CanCollide = false,
				Parent = folder,
			})
		end
		for _, alpha in { 0.08, 0.5, 0.92 } do
			BuildUtils.createPart({
				Name = "Floor2Baluster",
				Size = Vector3.new(0.12, 3.08, 0.12),
				Position = a + (b-a)*alpha + offset + Vector3.new(0, 1.26, 0),
				Color = Kit.steel,
				Material = Enum.Material.Metal,
				CanCollide = false,
				Parent = folder,
			})
		end
	end
	stairFrame(origin + Vector3.new(flight1X, SLAB_TOP_Y, f1StartZ), origin + Vector3.new(flight1X, landingY, f1EndZ), Vector3.new(1.5, 0, 0))
	stairFrame(origin + Vector3.new(f2StartX, landingY, landingCenterZ), origin + Vector3.new(f2EndX, floorTopY, landingCenterZ), Vector3.new(0, 0, 1.46))

	-- Sloped stair handrails
	local rail1Start = origin + Vector3.new(-10.8, SLAB_TOP_Y + 2.8, f1StartZ)
	local rail1End = origin + Vector3.new(-10.8, landingY + 2.8, f1EndZ)
	BuildUtils.createPart({
		Name = "Floor2StairRail1",
		Size = Vector3.new(0.12, 0.12, (rail1End - rail1Start).Magnitude),
		CFrame = CFrame.lookAt((rail1Start + rail1End) / 2, rail1End),
		Color = Kit.amber,
		Material = Enum.Material.Metal,
		Parent = folder,
	})
	local rail2Start = origin + Vector3.new(f2StartX, landingY + 2.8, -12.84)
	local rail2End = origin + Vector3.new(f2EndX, floorTopY + 2.8, -12.84)
	BuildUtils.createPart({
		Name = "Floor2StairRail2",
		Size = Vector3.new(0.12, 0.12, (rail2End - rail2Start).Magnitude),
		CFrame = CFrame.lookAt((rail2Start + rail2End) / 2, rail2End),
		Color = Kit.amber,
		Material = Enum.Material.Metal,
		Parent = folder,
	})

	-- 2. 2nd-floor wooden parquet deck around the L-shaped stairwell cutout
	local parquetColor = Color3.fromRGB(118, 86, 58)
	local floorSlabs = {
		{ Name = "Floor2Deck_Right", Size = Vector3.new(16.5, floorThick, 32.0), Offset = Vector3.new(5.75, floorCenterY, 0) },
		{ Name = "Floor2Deck_CenterFront", Size = Vector3.new(8.2, floorThick, 28.6), Offset = Vector3.new(-6.6, floorCenterY, 1.7) },
		{ Name = "Floor2Deck_LeftFront", Size = Vector3.new(3.3, floorThick, 20.6), Offset = Vector3.new(-12.35, floorCenterY, 5.7) },
	}
	for _, spec in floorSlabs do
		BuildUtils.createPart({
			Name = spec.Name,
			Size = spec.Size,
			Position = origin + spec.Offset,
			Color = parquetColor,
			Material = Enum.Material.WoodPlanks,
			Parent = folder,
		})
	end

	-- Stairwell safety guardrails on 2nd floor
	BuildUtils.createPart({
		Name = "Floor2GuardRailSide",
		Size = Vector3.new(0.14, 0.12, 8.6),
		Position = origin + Vector3.new(-10.65, floorTopY + 2.8, -8.3),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "Floor2GuardRailBack",
		Size = Vector3.new(8.3, 0.12, 0.14),
		Position = origin + Vector3.new(-6.55, floorTopY + 2.8, -12.6),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = folder,
	})
	for _, postPos in {
		Vector3.new(-10.65, floorTopY + 1.4, -4.05),
		Vector3.new(-10.65, floorTopY + 1.4, -8.3),
		Vector3.new(-10.65, floorTopY + 1.4, -12.6),
		Vector3.new(-6.6, floorTopY + 1.4, -12.6),
		Vector3.new(-2.45, floorTopY + 1.4, -12.6),
	} do
		BuildUtils.createPart({
			Name = "Floor2GuardPost",
			Size = Vector3.new(0.14, 2.8, 0.14),
			Position = origin + postPos,
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			Parent = folder,
		})
	end

	-- 3. 2nd-floor exterior brick walls & warm loft interior paneling
	for _, sideSign in { -1, 1 } do
		local sideName = if sideSign < 0 then "Left" else "Right"
		local wallX = sideSign * (halfW - WALL_THICKNESS / 2)
		BuildUtils.createPart({
			Name = "Floor2" .. sideName .. "WallBase",
			Size = Vector3.new(WALL_THICKNESS, wallBackH, OUTER_DEPTH),
			Position = origin + Vector3.new(wallX, floorTopY + wallBackH / 2, 0),
			Color = BRICK_COLOR,
			Material = Enum.Material.Brick,
			Parent = folder,
		})
		BuildUtils.createWedge({
			Name = "Floor2" .. sideName .. "WallSlope",
			Size = Vector3.new(WALL_THICKNESS, slopeDelta2, OUTER_DEPTH),
			Position = origin + Vector3.new(wallX, floorTopY + wallBackH + slopeDelta2 / 2, 0),
			Color = BRICK_COLOR,
			Material = Enum.Material.Brick,
			Parent = folder,
		})
		BuildUtils.createPart({
			Name = "Floor2" .. sideName .. "InnerPanel",
			Size = Vector3.new(0.08, wallBackH - 0.4, OUTER_DEPTH - WALL_THICKNESS * 2),
			Position = origin + Vector3.new(sideSign * (halfW - WALL_THICKNESS - 0.04), floorTopY + wallBackH / 2, 0),
			Color = Color3.fromRGB(54, 58, 66),
			Material = Enum.Material.SmoothPlastic,
			CastShadow = false,
			Parent = folder,
		})
	end

	local backZ = -(halfD - WALL_THICKNESS / 2)
	BuildUtils.createPart({
		Name = "Floor2BackWall",
		Size = Vector3.new(OUTER_WIDTH - WALL_THICKNESS * 2, wallBackH, WALL_THICKNESS),
		Position = origin + Vector3.new(0, floorTopY + wallBackH / 2, backZ),
		Color = BRICK_COLOR,
		Material = Enum.Material.Brick,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "Floor2BackInnerPanel",
		Size = Vector3.new(OUTER_WIDTH - WALL_THICKNESS * 2, wallBackH - 0.4, 0.08),
		Position = origin + Vector3.new(0, floorTopY + wallBackH / 2, backZ + WALL_THICKNESS / 2 + 0.04),
		Color = Color3.fromRGB(54, 58, 66),
		Material = Enum.Material.SmoothPlastic,
		CastShadow = false,
		Parent = folder,
	})

	-- Front facade (starts above 1st-floor front header Y = 15.05 to avoid Z-fighting)
	local frontZ = halfD - WALL_THICKNESS / 2
	local f1FrontTopY = SLAB_TOP_Y + FRONT_HEIGHT -- 15.05
	local upperWallH = (floorTopY + wallFrontH) - f1FrontTopY -- 9.5
	for _, sideSign in { -1, 1 } do
		BuildUtils.createPart({
			Name = if sideSign < 0 then "Floor2FrontPierLeft" else "Floor2FrontPierRight",
			Size = Vector3.new(3.0, upperWallH, WALL_THICKNESS),
			Position = origin + Vector3.new(sideSign * (halfW - WALL_THICKNESS - 1.5), f1FrontTopY + upperWallH / 2, frontZ),
			Color = BRICK_COLOR,
			Material = Enum.Material.Brick,
			Parent = folder,
		})
		BuildUtils.createPart({
			Name = if sideSign < 0 then "Floor2PilasterLeft" else "Floor2PilasterRight",
			Size = Vector3.new(0.9, upperWallH, 0.16),
			Position = origin + Vector3.new(sideSign * (halfW - 0.55), f1FrontTopY + upperWallH / 2, frontZ + WALL_THICKNESS / 2 + 0.06),
			Color = TRIM_BRICK_COLOR,
			Material = Enum.Material.Brick,
			Parent = folder,
		})
	end

	-- Panoramic window & upper front header (X = -11 .. +11)
	local winSpan = 22.0
	local winBottomY = f1FrontTopY + 0.45
	local winTopY = f1FrontTopY + 6.95
	local winH = winTopY - winBottomY
	BuildUtils.createPart({
		Name = "Floor2WindowSill",
		Size = Vector3.new(winSpan + 0.4, 0.45, WALL_THICKNESS + 0.25),
		Position = origin + Vector3.new(0, f1FrontTopY + 0.225, frontZ),
		Color = CONCRETE_COLOR,
		Material = Enum.Material.Concrete,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "Floor2FrontHeader",
		Size = Vector3.new(winSpan, (floorTopY + wallFrontH) - winTopY, WALL_THICKNESS),
		Position = origin + Vector3.new(0, winTopY + ((floorTopY + wallFrontH) - winTopY) / 2, frontZ),
		Color = TRIM_BRICK_COLOR,
		Material = Enum.Material.Brick,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "Floor2PanoramicGlass",
		Size = Vector3.new(winSpan - 0.3, winH, 0.16),
		Position = origin + Vector3.new(0, winBottomY + winH / 2, frontZ),
		Color = Color3.fromRGB(168, 208, 236),
		Material = Enum.Material.Glass,
		Transparency = 0.65,
		CastShadow = false,
		Parent = folder,
	})
	for _, mX in { -10.85, -5.4, 0, 5.4, 10.85 } do
		BuildUtils.createPart({
			Name = "Floor2WindowMullion",
			Size = Vector3.new(0.18, winH, 0.30),
			Position = origin + Vector3.new(mX, winBottomY + winH / 2, frontZ),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			Parent = folder,
		})
	end

	for _, height in { winBottomY, winTopY } do
		BuildUtils.createPart({
			Name = "LoftLightRail",
			Size = Vector3.new(22.4, 0.13, 0.18),
			Position = origin + Vector3.new(0, height, frontZ + 0.6),
			Color = Kit.white,
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = folder,
		})
	end

	-- 4. 2nd-floor sloped roof, snow, festive garland, chimney & warm loft lighting
	local slopeAngle2 = math.atan2(slopeDelta2, OUTER_DEPTH)
	local roofMidY2 = floorTopY + (wallFrontH + wallBackH) / 2 + 0.25
	local roofDepth2 = OUTER_DEPTH + 2.2
	local roofCF2 = CFrame.new(origin + Vector3.new(0, roofMidY2, 0.4)) * CFrame.Angles(-slopeAngle2, 0, 0)

	BuildUtils.createPart({
		Name = "Floor2RoofDeck",
		Size = Vector3.new(OUTER_WIDTH + 1.2, 0.45, roofDepth2),
		CFrame = roofCF2,
		Color = ROOF_COLOR,
		Material = Enum.Material.Metal,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "Floor2RoofSnow",
		Size = Vector3.new(OUTER_WIDTH + 0.6, 0.42, roofDepth2 - 0.3),
		CFrame = roofCF2 * CFrame.new(0, 0.42, 0),
		Color = Color3.fromRGB(208, 218, 232),
		Material = Enum.Material.Snow,
		CanCollide = false,
		CastShadow = false,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "Floor2RoofFrontTrim",
		Size = Vector3.new(OUTER_WIDTH + 1.3, 0.55, 0.25),
		CFrame = roofCF2 * CFrame.new(0, 0.02, roofDepth2 / 2),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = folder,
	})
	local f2CordZ = roofDepth2 / 2 + 0.05
	local f2GarlandPalette = {
		Kit.white, Kit.amber, Color3.fromRGB(98, 212, 250), Kit.white,
	}
	for gIdx = 1, 9 do
		local gx = -12.8 + (gIdx - 1) * 3.2
		BuildUtils.createBall({
			Name = string.format("Floor2Garland_%d", gIdx),
			Size = Vector3.new(0.28, 0.28, 0.28),
			CFrame = roofCF2 * CFrame.new(gx, -0.37, f2CordZ),
			Color = f2GarlandPalette[((gIdx - 1) % #f2GarlandPalette) + 1],
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = folder,
		})
	end

	-- Elevated chimney pipe & cap for 2nd floor
	local chimPos2 = origin + Vector3.new(-10.2, floorTopY + wallBackH + 1.7, -11.4)
	BuildUtils.createVerticalCylinder("Floor2ChimneyPipe", 0.34, 3.2, chimPos2, Color3.fromRGB(54, 58, 64), Enum.Material.Metal, folder)
	local chimCap2 = BuildUtils.createVerticalCylinder(
		"Floor2ChimneyCap",
		0.52,
		0.22,
		chimPos2 + Vector3.new(0, 1.69, 0),
		Color3.fromRGB(46, 50, 56),
		Enum.Material.Metal,
		folder
	)
	local smoke2 = Instance.new("ParticleEmitter")
	smoke2.Name = "ChimneySmoke"
	smoke2.Enabled = false
	smoke2.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(224, 230, 238)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 198, 210)),
	})
	smoke2.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.5, 1.55),
		NumberSequenceKeypoint.new(1, 2.65),
	})
	smoke2.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.72),
		NumberSequenceKeypoint.new(0.35, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke2.Lifetime = NumberRange.new(3.2, 4.8)
	smoke2.Rate = 4.5
	smoke2.Speed = NumberRange.new(1.6, 2.5)
	smoke2.SpreadAngle = Vector2.new(16, 16)
	smoke2.Acceleration = Vector3.new(0.7, 0.35, 0.25)
	smoke2.Parent = chimCap2

	-- 2nd-floor ceiling pendant lights
	for i, zLamp in { -6.0, 7.0 } do
		local lamp = BuildUtils.createPart({
			Name = string.format("Floor2CeilingLamp_%d", i),
			Size = Vector3.new(4.2, 0.22, 0.9),
			Position = origin + Vector3.new(1.5, floorTopY + wallBackH - 0.25, zLamp),
			Color = Color3.fromRGB(255, 236, 196),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = folder,
		})
		local pLight = Instance.new("PointLight")
		pLight.Color = Color3.fromRGB(255, 226, 178)
		pLight.Brightness = 1.4
		pLight.Range = 28
		pLight.Shadows = false
		pLight.Parent = lamp
	end

	-- 5. VIP Lounge (Front-Right, X = +3.5..+12.5, Z = +2.5..+13.5)
	local rugCF = origin + Vector3.new(7.4, floorTopY + 0.02, 7.6)
	BuildUtils.createPart({
		Name = "Floor2LoungeRug",
		Size = Vector3.new(7.8, 0.04, 9.2),
		Position = rugCF,
		Color = Color3.fromRGB(48, 62, 82),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		CastShadow = false,
		Parent = folder,
	})
	-- Sofa facing right-wall TV
	BuildUtils.createPart({
		Name = "Floor2SofaBase",
		Size = Vector3.new(2.8, 1.15, 7.2),
		Position = origin + Vector3.new(4.8, floorTopY + 0.58, 7.6),
		Color = Color3.fromRGB(52, 40, 34),
		Material = Enum.Material.Fabric,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "Floor2SofaBack",
		Size = Vector3.new(0.6, 1.55, 7.2),
		Position = origin + Vector3.new(3.7, floorTopY + 1.85, 7.6),
		Color = Color3.fromRGB(52, 40, 34),
		Material = Enum.Material.Fabric,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "Floor2SofaChaise",
		Size = Vector3.new(4.2, 1.15, 2.4),
		Position = origin + Vector3.new(5.5, floorTopY + 0.58, 12.2),
		Color = Color3.fromRGB(52, 40, 34),
		Material = Enum.Material.Fabric,
		Parent = folder,
	})
	for _, zP in { 5.4, 7.6, 9.8 } do
		BuildUtils.createPart({
			Name = "Floor2SofaPillow",
			Size = Vector3.new(0.45, 0.85, 1.15),
			CFrame = CFrame.new(origin + Vector3.new(4.15, floorTopY + 1.55, zP)) * CFrame.Angles(0, 0, math.rad(14)),
			Color = Color3.fromRGB(204, 154, 74),
			Material = Enum.Material.Fabric,
			CanCollide = false,
			CastShadow = false,
			Parent = folder,
		})
	end
	-- Coffee table + tea set
	BuildUtils.createPart({
		Name = "Floor2CoffeeTable",
		Size = Vector3.new(2.1, 1.1, 3.8),
		Position = origin + Vector3.new(8.2, floorTopY + 0.55, 7.6),
		Color = Color3.fromRGB(88, 62, 40),
		Material = Enum.Material.Wood,
		Parent = folder,
	})
	BuildUtils.createVerticalCylinder("Floor2Samovar", 0.36, 0.95, origin + Vector3.new(8.2, floorTopY + 1.58, 7.2), Color3.fromRGB(218, 178, 78), Enum.Material.Metal, folder, false, false)
	-- Wall TV stand & 65" TV against right wall
	BuildUtils.createPart({
		Name = "Floor2TVConsole",
		Size = Vector3.new(1.5, 1.6, 5.4),
		Position = origin + Vector3.new(13.0, floorTopY + 0.8, 7.6),
		Color = Color3.fromRGB(38, 40, 44),
		Material = Enum.Material.Wood,
		Parent = folder,
	})
	local tvBody = BuildUtils.createPart({
		Name = "Floor2WallTV",
		Size = Vector3.new(0.18, 2.8, 5.0),
		Position = origin + Vector3.new(13.78, floorTopY + 3.8, 7.6),
		Color = Color3.fromRGB(20, 22, 26),
		Material = Enum.Material.SmoothPlastic,
		Parent = folder,
	})
	BuildUtils.attachSignGui(
		tvBody,
		Enum.NormalId.Left,
		"VIP ГАРАЖ\nБИРЖА НОМЕРОВ РФ · LIVE",
		Color3.fromRGB(16, 30, 54),
		Color3.fromRGB(248, 212, 84),
		Color3.fromRGB(78, 168, 244),
		Vector2.new(440, 240)
	)

	-- 6. Russian Billiard Table (Back-Right, X = +6.5, Z = -8.5)
	local bilX = 6.8
	local bilZ = -8.5
	for _, dx in { -2.2, 2.2 } do
		for _, dz in { -3.8, 3.8 } do
			BuildUtils.createPart({
				Name = "BilliardLeg",
				Size = Vector3.new(0.42, 2.4, 0.42),
				Position = origin + Vector3.new(bilX + dx, floorTopY + 1.2, bilZ + dz),
				Color = Color3.fromRGB(78, 44, 28),
				Material = Enum.Material.Wood,
				Parent = folder,
			})
		end
	end
	BuildUtils.createPart({
		Name = "BilliardFrame",
		Size = Vector3.new(5.2, 0.45, 8.8),
		Position = origin + Vector3.new(bilX, floorTopY + 2.55, bilZ),
		Color = Color3.fromRGB(88, 48, 30),
		Material = Enum.Material.Wood,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "BilliardCloth",
		Size = Vector3.new(4.4, 0.14, 8.0),
		Position = origin + Vector3.new(bilX, floorTopY + 2.82, bilZ),
		Color = Color3.fromRGB(28, 114, 64),
		Material = Enum.Material.Fabric,
		Parent = folder,
	})
	local ballSpecs = {
		{ X = 0, Z = -1.6, Color = Color3.fromRGB(245, 245, 240) },
		{ X = 0, Z = 1.1, Color = Color3.fromRGB(242, 206, 52) },
		{ X = -0.25, Z = 1.5, Color = Color3.fromRGB(48, 108, 224) },
		{ X = 0.25, Z = 1.5, Color = Color3.fromRGB(218, 52, 48) },
		{ X = -0.5, Z = 1.9, Color = Color3.fromRGB(152, 62, 198) },
		{ X = 0, Z = 1.9, Color = Color3.fromRGB(32, 34, 38) },
		{ X = 0.5, Z = 1.9, Color = Color3.fromRGB(42, 174, 84) },
	}
	for idx, b in ballSpecs do
		BuildUtils.createBall({
			Name = string.format("BilliardBall_%d", idx),
			Size = Vector3.new(0.28, 0.28, 0.28),
			Position = origin + Vector3.new(bilX + b.X, floorTopY + 3.03, bilZ + b.Z),
			Color = b.Color,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CastShadow = false,
			Parent = folder,
		})
	end
	BuildUtils.createPart({
		Name = "BilliardCue",
		Size = Vector3.new(0.10, 0.10, 4.4),
		CFrame = CFrame.new(origin + Vector3.new(bilX + 1.8, floorTopY + 3.04, bilZ - 0.6)) * CFrame.Angles(0, math.rad(16), 0),
		Color = Color3.fromRGB(204, 168, 112),
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "BilliardLampShade",
		Size = Vector3.new(1.5, 0.45, 4.6),
		Position = origin + Vector3.new(bilX, floorTopY + 6.8, bilZ),
		Color = Color3.fromRGB(32, 98, 58),
		Material = Enum.Material.Metal,
		Parent = folder,
	})

	-- 7. Mini-Bar & Tea Counter (Front-Left, X = -12.6..-5.2, Z = +5.8..+13.4)
	BuildUtils.createPart({
		Name = "Floor2BarBody",
		Size = Vector3.new(5.4, 3.0, 1.8),
		Position = origin + Vector3.new(-8.6, floorTopY + 1.5, 8.2),
		Color = Color3.fromRGB(72, 48, 34),
		Material = Enum.Material.Wood,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "Floor2BarCountertop",
		Size = Vector3.new(5.8, 0.22, 2.2),
		Position = origin + Vector3.new(-8.6, floorTopY + 3.1, 8.2),
		Color = Color3.fromRGB(218, 214, 206),
		Material = Enum.Material.Marble,
		Parent = folder,
	})
	for sIdx, sx in { -10.4, -8.6, -6.8 } do
		BuildUtils.createVerticalCylinder(string.format("Floor2BarStoolStem_%d", sIdx), 0.12, 2.0, origin + Vector3.new(sx, floorTopY + 1.0, 6.2), DARK_STEEL_COLOR, Enum.Material.Metal, folder)
		BuildUtils.createVerticalCylinder(string.format("Floor2BarStoolSeat_%d", sIdx), 0.72, 0.24, origin + Vector3.new(sx, floorTopY + 2.1, 6.2), Color3.fromRGB(58, 46, 40), Enum.Material.Fabric, folder)
	end
	BuildUtils.createPart({
		Name = "Floor2CoffeeMachine",
		Size = Vector3.new(1.2, 1.1, 1.0),
		Position = origin + Vector3.new(-10.2, floorTopY + 3.75, 8.2),
		Color = Color3.fromRGB(36, 38, 44),
		Material = Enum.Material.Metal,
		Parent = folder,
	})
	local vipSign = BuildUtils.createPart({
		Name = "Floor2VipNeonSign",
		Size = Vector3.new(0.10, 1.4, 5.2),
		Position = origin + Vector3.new(-13.86, floorTopY + 6.2, 9.2),
		Color = Color3.fromRGB(28, 34, 48),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CastShadow = false,
		Parent = folder,
	})
	BuildUtils.attachSignGui(
		vipSign,
		Enum.NormalId.Right,
		"VIP ЛАУНЖ // 2 ЭТАЖ\nКЛУБ КОЛЛЕКЦИОНЕРОВ",
		Color3.fromRGB(24, 30, 46),
		Color3.fromRGB(248, 204, 72),
		Color3.fromRGB(224, 168, 56),
		Vector2.new(440, 120)
	)

	-- 8. Trophy Showcase Cabinet, Executive Armchair & Potted Plants
	BuildUtils.createPart({
		Name = "Floor2TrophyBase",
		Size = Vector3.new(3.4, 2.4, 1.4),
		Position = origin + Vector3.new(-5.8, floorTopY + 1.2, -5.8),
		Color = Color3.fromRGB(64, 46, 34),
		Material = Enum.Material.Wood,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "Floor2TrophyGlass",
		Size = Vector3.new(3.2, 3.0, 1.2),
		Position = origin + Vector3.new(-5.8, floorTopY + 3.9, -5.8),
		Color = Color3.fromRGB(196, 228, 248),
		Material = Enum.Material.Glass,
		Transparency = 0.65,
		Parent = folder,
	})
	BuildUtils.createVerticalCylinder("Floor2GoldTrophy", 0.34, 0.95, origin + Vector3.new(-5.8, floorTopY + 2.9, -5.8), Color3.fromRGB(248, 198, 52), Enum.Material.Metal, folder, false, false)

	for pIdx, pPos in {
		Vector3.new(12.6, floorTopY, -14.4),
		Vector3.new(12.6, floorTopY, 14.2),
		Vector3.new(-12.6, floorTopY, 14.2),
	} do
		BuildUtils.createVerticalCylinder(string.format("Floor2PlantPot_%d", pIdx), 0.72, 1.4, origin + pPos + Vector3.new(0, 0.7, 0), Color3.fromRGB(132, 74, 48), Enum.Material.Concrete, folder)
		BuildUtils.createBall({
			Name = string.format("Floor2PlantCrown_%d", pIdx),
			Size = Vector3.new(2.1, 2.4, 2.1),
			Position = origin + pPos + Vector3.new(0, 2.4, 0),
			Color = Color3.fromRGB(48, 118, 56),
			Material = Enum.Material.Grass,
			CanCollide = false,
			Parent = folder,
		})
	end
end

local function setContainerVisible(container: Instance, visible: boolean)
	local function applyToPart(part: BasePart)
		local origTrans = part:GetAttribute("OrigTransparency")
		if typeof(origTrans) ~= "number" then
			origTrans = part.Transparency
			part:SetAttribute("OrigTransparency", origTrans)
		end
		local origCollide = part:GetAttribute("OrigCanCollide")
		if typeof(origCollide) ~= "boolean" then
			origCollide = part.CanCollide
			part:SetAttribute("OrigCanCollide", origCollide)
		end

		if visible then
			part.Transparency = origTrans :: number
			part.CanCollide = origCollide :: boolean
		else
			part.Transparency = 1
			part.CanCollide = false
		end
	end

	if container:IsA("BasePart") then
		applyToPart(container)
	end

	for _, desc in container:GetDescendants() do
		if desc:IsA("BasePart") then
			applyToPart(desc)
		elseif
			desc:IsA("SurfaceGui")
			or desc:IsA("PointLight")
			or desc:IsA("ParticleEmitter")
			or desc:IsA("Sparkles")
			or desc:IsA("Beam")
			or desc:IsA("Trail")
		then
			desc.Enabled = visible
			if not visible and desc:IsA("ParticleEmitter") then
				desc:Clear()
			end
		end
	end
end

--- Applies unlocked progression visibility and prompt states to a garage model.
function RussianGarageBuilder.applyGarageUpgrades(model: Model, state: GarageUpgradeVisualState)
	local rackSections = math.clamp(math.floor(state.rackSections), 1, 5)
	local wallSlots = math.clamp(math.floor(state.wallSlots), 1, 6)
	local basementUnlocked = state.basementUnlocked == true
	local preservesUnlocked = basementUnlocked and (state.preservesUnlocked == true)
	local crateCount = if basementUnlocked then math.clamp(math.floor(state.crateCount), 0, 4) else 0

	local racksFolder = model:FindFirstChild("PlateStorageRacks")
	if racksFolder then
		for section = 1, 5 do
			local sectionFolder = racksFolder:FindFirstChild(string.format("RackSection_%d", section))
			if sectionFolder then
				setContainerVisible(sectionFolder, section <= rackSections)
			end
		end
	end

	local wallFolder = model:FindFirstChild("WallPlateMounts")
	if wallFolder then
		for slotIdx = 1, 6 do
			local mountFolder = wallFolder:FindFirstChild(string.format("WallMount_%d", slotIdx))
			if mountFolder then
				setContainerVisible(mountFolder, slotIdx <= wallSlots)
			end
		end
	end

	local secondFloorUnlocked = state.secondFloorUnlocked == true

	local roofGroup = model:FindFirstChild("RoofGroup")
	if roofGroup then
		setContainerVisible(roofGroup, not secondFloorUnlocked)
		local cap1 = roofGroup:FindFirstChild("StoveChimneyCap")
		if cap1 then
			local smoke1 = cap1:FindFirstChild("ChimneySmoke")
			if smoke1 and smoke1:IsA("ParticleEmitter") then
				smoke1.Enabled = state.isOwned and (not secondFloorUnlocked)
				if not smoke1.Enabled then
					smoke1:Clear()
				end
			end
		end
	end

	local secondFloorGroup = model:FindFirstChild("SecondFloorGroup")
	-- Do not replicate an invisible loft and staircase on every vacant plot.
	if secondFloorUnlocked and not secondFloorGroup then
		local loft = Instance.new("Model")
		buildSecondFloor(loft, Vector3.zero)
		loft.WorldPivot = CFrame.identity
		loft:PivotTo(model:GetPivot())
		secondFloorGroup = loft:FindFirstChild("SecondFloorGroup")
		if secondFloorGroup then secondFloorGroup.Parent = model end
		loft:Destroy()
	elseif secondFloorGroup and not secondFloorUnlocked then
		secondFloorGroup:Destroy()
		secondFloorGroup = nil
	end
	if secondFloorGroup then
		setContainerVisible(secondFloorGroup, secondFloorUnlocked)
		local cap2 = secondFloorGroup:FindFirstChild("Floor2ChimneyCap")
		if cap2 then
			local smoke2 = cap2:FindFirstChild("ChimneySmoke")
			if smoke2 and smoke2:IsA("ParticleEmitter") then
				smoke2.Enabled = state.isOwned and secondFloorUnlocked
				if not smoke2.Enabled then
					smoke2:Clear()
				end
			end
		end
	end

	local hatchCover = model:FindFirstChild("BasementHatchCover")
	if hatchCover then
		setContainerVisible(hatchCover, not basementUnlocked)
	end

	local railsFolder = model:FindFirstChild("BasementStairwellRails")
	if railsFolder then
		setContainerVisible(railsFolder, basementUnlocked)
	end

	local basementFolder = model:FindFirstChild("Basement")
	if basementUnlocked and not basementFolder then
		local shell = Instance.new("Model")
		buildBasement(shell, Vector3.zero)
		shell.WorldPivot = CFrame.identity
		shell:PivotTo(model:GetPivot())
		basementFolder = shell:FindFirstChild("Basement")
		if basementFolder then basementFolder.Parent = model end
		shell:Destroy()
	elseif basementFolder and not basementUnlocked then
		basementFolder:Destroy()
		basementFolder = nil
	end
	if basementFolder then
		for _, child in basementFolder:GetChildren() do
			if child.Name == "BasementCrateDisplays" then
				continue
			elseif child.Name == "CellarPreservesGroup" then
				setContainerVisible(child, preservesUnlocked)
				local preservesPrompt = child:FindFirstChild("CellarPreservesPrompt", true)
				if preservesPrompt and preservesPrompt:IsA("ProximityPrompt") then
					preservesPrompt.Enabled = state.isOwned and preservesUnlocked
				end
			else
				local crateStr = string.match(child.Name, "^CollectionCrate_(%d+)$")
				if crateStr then
					local crateIdx = tonumber(crateStr) or 0
					local showCrate = basementUnlocked and (crateIdx <= crateCount)
					setContainerVisible(child, showCrate)
					local cratePrompt = child:FindFirstChild("CratePrompt", true)
					if cratePrompt and cratePrompt:IsA("ProximityPrompt") then
						cratePrompt.Enabled = state.isOwned and showCrate
					end
				else
					setContainerVisible(child, basementUnlocked)
				end
			end
		end
	end
end

--- Shows or hides the decorative sample plates in `PlateStorageRacks` (hidden when owned).
function RussianGarageBuilder.setSamplePlatesVisible(model: Model, visible: boolean)
	local racks = model:FindFirstChild("PlateStorageRacks")
	if not racks then
		return
	end
	for _, child in racks:GetChildren() do
		if string.sub(child.Name, 1, 12) == "SamplePlate_" then
			if child:IsA("Model") then
				for _, desc in child:GetDescendants() do
					if desc:IsA("BasePart") then
						desc.CanCollide = false
						if desc:GetAttribute("PlateCanvas") ~= true then
							desc.Transparency = if visible then 0 else 1
						end
					elseif
						desc:IsA("SurfaceGui")
						or desc:IsA("PointLight")
						or desc:IsA("ParticleEmitter")
						or desc:IsA("Sparkles")
						or desc:IsA("Beam")
						or desc:IsA("Trail")
					then
						desc.Enabled = visible
						if not visible and desc:IsA("ParticleEmitter") then
							desc:Clear()
						end
					end
				end
			elseif child:IsA("BasePart") then
				child.Transparency = if visible then 0 else 1
				child.CanCollide = visible
				local gui = child:FindFirstChildOfClass("SurfaceGui")
				if gui then
					gui.Enabled = visible
				end
			end
		end
	end
end

--- Updates the garage's owner attributes, facade sign, portrait, and gate lock state.
function RussianGarageBuilder.setOwner(model: Model, player: Player?)
	if player then
		model:SetAttribute("OwnerUserId", player.UserId)
		model:SetAttribute("OwnerName", player.Name)
	else
		model:SetAttribute("OwnerUserId", 0)
		model:SetAttribute("OwnerName", "")
		RussianGarageBuilder.closeGates(model)
	end

	RussianGarageBuilder.setSamplePlatesVisible(model, player == nil)

	-- Enable/disable gate and computer ProximityPrompts based on ownership
	local gateTrigger = model:FindFirstChild("GateTrigger")
	if gateTrigger then
		local prompt = gateTrigger:FindFirstChild("GatePrompt") :: ProximityPrompt?
		if prompt then
			prompt.Enabled = (player ~= nil)
		end
	end

	local monitorScreen = model:FindFirstChild("MonitorScreen")
	if monitorScreen then
		local computerPrompt = monitorScreen:FindFirstChild("ComputerPrompt") :: ProximityPrompt?
		if computerPrompt then
			computerPrompt.Enabled = (player ~= nil)
		end
	end

	if player == nil then
		RussianGarageBuilder.applyGarageUpgrades(model, DEFAULT_STARTER_STATE)
	else
		RussianGarageBuilder.applyGarageUpgrades(model, {
			isOwned = true,
			rackSections = 1,
			wallSlots = 1,
			basementUnlocked = false,
			preservesUnlocked = false,
			crateCount = 0,
			secondFloorUnlocked = false,
		})
	end

	-- Keep the owner field independent of the workshop rank
	local numberPlate = model:FindFirstChild("NumberPlate")
	if numberPlate then
		local signGui = numberPlate:FindFirstChild("SignGui")
		local bg = if signGui then signGui:FindFirstChild("Background") else nil
		local ownerText = if bg then bg:FindFirstChild("OwnerText") :: TextLabel? else nil
		if ownerText then
			ownerText.Text = if player then player.DisplayName else "СВОБОДНО"
		end
	end

	local canvas = model:FindFirstChild("OwnerPortraitCanvas")
	if not canvas then
		return
	end
	local gui = canvas:FindFirstChild("PortraitGui") :: SurfaceGui?
	local root = if gui then gui:FindFirstChild("Root") else nil
	if not root then
		return
	end

	local avatar = root:FindFirstChild("AvatarImage") :: ImageLabel?
	local nameLabel = root:FindFirstChild("NicknameLabel") :: TextLabel?

	if not player then
		if nameLabel then
			nameLabel.Text = "СВОБОДНО"
		end
		if avatar then
			avatar.Image = ""
		end
		return
	end

	if nameLabel then
		nameLabel.Text = player.DisplayName ~= player.Name
			and string.format("%s (@%s)", player.DisplayName, player.Name)
			or ("@" .. player.Name)
	end

	if avatar then
		local targetUserId = player.UserId
		task.spawn(function()
			local ok, content = pcall(function()
				return Players:GetUserThumbnailAsync(
					targetUserId,
					Enum.ThumbnailType.HeadShot,
					Enum.ThumbnailSize.Size420x420
				)
			end)
			-- Ensure the same player still owns this garage after async fetch
			if ok and content and model:GetAttribute("OwnerUserId") == targetUserId then
				avatar.Image = content
			end
		end)
	end
end

local function buildComputerStation(model: Model, origin: Vector3, garageNumber: string)
	-- Placed on the left side right after entering the garage (-X, +Z)
	local deskX = -OUTER_WIDTH / 2 + WALL_THICKNESS + 1.15 -- -12.85
	local deskZ = 12.4
	local deskWidthZ = 4.6
	local deskDepthX = 2.1
	local deskTopY = SLAB_TOP_Y + 2.5

	-- Desk tabletop (ЛДСП)
	BuildUtils.createPart({
		Name = "ComputerDeskTop",
		Size = Vector3.new(deskDepthX, 0.16, deskWidthZ),
		Position = origin + Vector3.new(deskX, deskTopY, deskZ),
		Color = Kit.steel,
		Material = Enum.Material.Metal,
		Parent = model,
	})

	-- Desk side panels & back panel
	for _, zOff in { -deskWidthZ / 2 + 0.1, deskWidthZ / 2 - 0.1 } do
		BuildUtils.createPart({
			Name = "ComputerDeskLeg",
			Size = Vector3.new(deskDepthX - 0.15, 2.42, 0.14),
			Position = origin + Vector3.new(deskX, SLAB_TOP_Y + 1.21, deskZ + zOff),
			Color = Kit.steel,
			Material = Enum.Material.Wood,
			Parent = model,
		})
	end
	BuildUtils.createPart({
		Name = "ComputerDeskBack",
		Size = Vector3.new(0.1, 1.8, deskWidthZ - 0.2),
		Position = origin + Vector3.new(deskX - deskDepthX / 2 + 0.12, SLAB_TOP_Y + 1.5, deskZ),
		Color = Color3.fromRGB(98, 76, 56),
		Material = Enum.Material.Wood,
		Parent = model,
	})

	-- PC Tower (системный блок) tucked cleanly left of the monitor
	local towerPos = origin + Vector3.new(deskX - 0.15, deskTopY + 0.78, deskZ - 1.68)
	BuildUtils.createPart({
		Name = "PCTower",
		Size = Vector3.new(1.3, 1.4, 0.68),
		Position = towerPos,
		Color = Color3.fromRGB(36, 40, 46),
		Material = Enum.Material.Metal,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "PCPowerLED",
		Size = Vector3.new(0.06, 0.45, 0.08),
		Position = towerPos + Vector3.new(0.66, 0.35, 0.18),
		Color = Color3.fromRGB(70, 210, 140),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})

	-- 16:9 Modern Monitor + stand facing +X (into the garage)
	local monitorX = deskX - 0.45
	local monitorZ = deskZ + 0.25
	BuildUtils.createPart({
		Name = "MonitorBase",
		Size = Vector3.new(0.70, 0.06, 0.96),
		Position = origin + Vector3.new(monitorX, deskTopY + 0.11, monitorZ),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "MonitorNeck",
		Size = Vector3.new(0.12, 0.62, 0.18),
		Position = origin + Vector3.new(monitorX - 0.16, deskTopY + 0.42, monitorZ),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "MonitorBezel",
		Size = Vector3.new(0.08, 1.46, 2.52),
		Position = origin + Vector3.new(monitorX - 0.02, deskTopY + 1.06, monitorZ),
		Color = Color3.fromRGB(28, 32, 38),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local screenPart = BuildUtils.createPart({
		Name = "MonitorScreen",
		Size = Vector3.new(0.06, 1.35, 2.40),
		Position = origin + Vector3.new(monitorX + 0.01, deskTopY + 1.06, monitorZ),
		Color = Color3.fromRGB(20, 24, 30),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	-- Single interaction point attached to the existing garage computer screen
	if not screenPart:FindFirstChild("ComputerPrompt") then
		local computerPrompt = Instance.new("ProximityPrompt")
		computerPrompt.Name = "ComputerPrompt"
		computerPrompt.ActionText = "Открыть компьютер"
		computerPrompt.ObjectText = `ПК · Бокс № {garageNumber}`
		computerPrompt.KeyboardKeyCode = Enum.KeyCode.E
		computerPrompt.MaxActivationDistance = 10
		computerPrompt.HoldDuration = 0
		computerPrompt.RequiresLineOfSight = false
		computerPrompt.Enabled = false -- Enabled only when a player claims this garage
		computerPrompt.Parent = screenPart
	end

	local screenGui = Instance.new("SurfaceGui")
	screenGui.Name = "IdleMonitorGui"
	screenGui.Face = Enum.NormalId.Right
	screenGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	screenGui.PixelsPerStud = 80
	screenGui.LightInfluence = 0.25
	screenGui.Parent = screenPart

	local desktopBg = Instance.new("Frame")
	desktopBg.Size = UDim2.fromScale(1, 1)
	desktopBg.BackgroundColor3 = Color3.fromRGB(24, 28, 36)
	desktopBg.BorderSizePixel = 0
	desktopBg.Parent = screenGui

	local appWindow = Instance.new("Frame")
	appWindow.Size = UDim2.fromScale(0.76, 0.72)
	appWindow.Position = UDim2.fromScale(0.12, 0.14)
	appWindow.BackgroundColor3 = Color3.fromRGB(36, 42, 52)
	appWindow.BorderSizePixel = 0
	appWindow.Parent = desktopBg

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.fromScale(1, 0.28)
	titleLabel.BackgroundColor3 = Color3.fromRGB(14, 148, 212)
	titleLabel.BorderSizePixel = 0
	titleLabel.Text = "ГЕНЕРАТОР НОМЕРОВ"
	titleLabel.TextColor3 = Color3.fromRGB(248, 250, 255)
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextScaled = true
	titleLabel.Parent = appWindow

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.fromScale(0.9, 0.55)
	statusLabel.Position = UDim2.fromScale(0.05, 0.35)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Text = string.format("БОКС № %s\n[E] ОТКРЫТЬ", garageNumber)
	statusLabel.TextColor3 = Color3.fromRGB(160, 225, 185)
	statusLabel.Font = Enum.Font.GothamBold
	statusLabel.TextScaled = true
	statusLabel.Parent = appWindow

	-- Monitor ambient glow, coffee mug & desktop speakers
	local screenGlow = Instance.new("PointLight")
	screenGlow.Color = Color3.fromRGB(130, 185, 255)
	screenGlow.Brightness = 0.55
	screenGlow.Range = 6
	screenGlow.Shadows = false
	screenGlow.Parent = screenPart

	BuildUtils.createVerticalCylinder(
		"DeskCoffeeMug",
		0.13,
		0.26,
		origin + Vector3.new(deskX + 0.35, deskTopY + 0.21, deskZ + 1.75),
		Color3.fromRGB(214, 62, 54),
		Enum.Material.SmoothPlastic,
		model,
		false,
		false
	)
	for _, spkZ in { monitorZ - 1.38, monitorZ + 1.40 } do
		BuildUtils.createPart({
			Name = "DeskSpeaker",
			Size = Vector3.new(0.28, 0.42, 0.22),
			Position = origin + Vector3.new(monitorX - 0.05, deskTopY + 0.29, spkZ),
			Color = Color3.fromRGB(36, 38, 44),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CastShadow = false,
			Parent = model,
		})
	end

	-- Mousepad, keyboard, and mouse
	BuildUtils.createPart({
		Name = "Mousepad",
		Size = Vector3.new(0.85, 0.03, 1.9),
		Position = origin + Vector3.new(deskX + 0.32, deskTopY + 0.095, monitorZ + 0.25),
		Color = Color3.fromRGB(32, 34, 38),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "Keyboard",
		Size = Vector3.new(0.42, 0.05, 1.15),
		Position = origin + Vector3.new(deskX + 0.3, deskTopY + 0.13, monitorZ),
		Color = Color3.fromRGB(46, 50, 56),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "Mouse",
		Size = Vector3.new(0.28, 0.07, 0.18),
		Position = origin + Vector3.new(deskX + 0.3, deskTopY + 0.14, monitorZ + 0.85),
		Color = Color3.fromRGB(46, 50, 56),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})

	-- Office chair in front of desk
	local chairX = deskX + 1.75
	local chairZ = deskZ + 0.25
	local chairCFrame = CFrame.new(origin + Vector3.new(chairX, SLAB_TOP_Y, chairZ)) * CFrame.Angles(0, math.rad(-14), 0)

	BuildUtils.createPart({
		Name = "ChairBase",
		Size = Vector3.new(1.3, 0.14, 1.3),
		CFrame = chairCFrame * CFrame.new(0, 0.12, 0),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "ChairStem",
		Size = Vector3.new(0.2, 1.1, 0.2),
		CFrame = chairCFrame * CFrame.new(0, 0.68, 0),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "ChairSeat",
		Size = Vector3.new(1.35, 0.22, 1.35),
		CFrame = chairCFrame * CFrame.new(0, 1.32, 0),
		Color = Color3.fromRGB(44, 48, 54),
		Material = Enum.Material.Fabric,
		Parent = model,
	})
	BuildUtils.createPart({
		Name = "ChairBack",
		Size = Vector3.new(0.22, 1.5, 1.25),
		CFrame = chairCFrame * CFrame.new(0.62, 2.05, 0),
		Color = Color3.fromRGB(44, 48, 54),
		Material = Enum.Material.Fabric,
		Parent = model,
	})
end

--- Adds a roof stove chimney ("буржуйка") with toggleable winter smoke and a parking anchor for the owner's car.
local function buildRoofChimneyAndCarAnchor(model: Model, origin: Vector3)
	local roofGroup = BuildUtils.getOrCreateFolder(model, "RoofGroup")
	local pipeBaseY = SLAB_TOP_Y + BACK_HEIGHT + 0.32
	local pipePos = origin + Vector3.new(-10.2, pipeBaseY + 1.8, -11.4)

	BuildUtils.createVerticalCylinder(
		"StoveChimneyPipe",
		0.34,
		3.6,
		pipePos,
		Color3.fromRGB(54, 58, 64),
		Enum.Material.Metal,
		roofGroup
	)

	local cap = BuildUtils.createVerticalCylinder(
		"StoveChimneyCap",
		0.52,
		0.22,
		pipePos + Vector3.new(0, 1.89, 0),
		Color3.fromRGB(46, 50, 56),
		Enum.Material.Metal,
		roofGroup
	)

	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "ChimneySmoke"
	smoke.Enabled = false
	smoke.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(224, 230, 238)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 198, 210)),
	})
	smoke.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.5, 1.55),
		NumberSequenceKeypoint.new(1, 2.65),
	})
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.72),
		NumberSequenceKeypoint.new(0.35, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Lifetime = NumberRange.new(3.2, 4.8)
	smoke.Rate = 4.5
	smoke.Speed = NumberRange.new(1.6, 2.5)
	smoke.SpreadAngle = Vector2.new(16, 16)
	smoke.Acceleration = Vector3.new(0.7, 0.35, 0.25)
	smoke.Parent = cap

	-- Center the showcase above the pit. Lift travel is applied in LivingWorldService.
	BuildUtils.createPart({
		Name = "OwnerCarAnchor",
		Size = Vector3.new(1, 0.2, 1),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.63, 0)),
		Transparency = 1,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
end

--- Builds a complete Russian garage model and returns it.
function RussianGarageBuilder.build(options: GarageOptions?): Model
	local opts = options or {}
	local origin = opts.Origin or Vector3.new(0, 0, 0)
	local rotationY = opts.RotationY or 0
	local garageNumber = opts.GarageNumber or "47"
	local gateColor = opts.GateColor or Color3.fromRGB(58, 86, 104)
	local targetParent = opts.Parent or Workspace
	local modelName = opts.Name or ("Garage_" .. garageNumber)

	local existing = targetParent:FindFirstChild(modelName)
	if existing then
		existing:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = modelName

	local localOrigin = Vector3.zero
	local worldCFrame = CFrame.new(origin) * CFrame.Angles(0, rotationY, 0)

	buildSlabAndPit(model, localOrigin)
	buildWalls(model, localOrigin)
	buildRoof(model, localOrigin)
	buildRoofChimneyAndCarAnchor(model, localOrigin)
	Kit.base(model, garageNumber)
	buildSwingingGates(model, localOrigin, gateColor:Lerp(Kit.steel, 0.53), worldCFrame, Kit.accent(garageNumber))
	buildFacadeDetails(model, localOrigin, garageNumber)
	buildInteriorProps(model, localOrigin)
	buildComputerStation(model, localOrigin, garageNumber)
	buildPlateRacks(model, localOrigin)
	buildWallPlateMounts(model, localOrigin)
	buildOwnerPortrait(model, localOrigin)

	RussianGarageBuilder.applyGarageUpgrades(model, DEFAULT_STARTER_STATE)

	model.WorldPivot = CFrame.new(0, 0, 0)
	model:PivotTo(worldCFrame)
	model.Parent = targetParent
	return model
end

return RussianGarageBuilder
