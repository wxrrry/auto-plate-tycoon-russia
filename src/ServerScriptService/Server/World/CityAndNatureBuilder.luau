--!strict
--[[
	CityAndNatureBuilder: Builds the outer Russian city skyline, detailed multi-story
	panel apartments with balconies and ground-floor shops, outer highway with bus stop
	and billboard, industrial skyline landmarks, realistic birches, spruces, and bushes.
]]

local BuildUtils = require(script.Parent.BuildUtils)

local CityAndNatureBuilder = {}

local DARK_STEEL_COLOR = Color3.fromRGB(46, 50, 54)

--- Builds a realistic Russian Birch tree (Берёза) with cylindrical trunk, dark bark markings, and organic canopy.
local function buildBirchTree(parent: Instance, pos: Vector3, idx: number)
	local trunkHeight = 14 + (idx % 3) * 2.5
	local trunkRadius = 0.52 + (idx % 2) * 0.1

	BuildUtils.createVerticalCylinder(
		string.format("BirchTrunk_%d", idx),
		trunkRadius,
		trunkHeight,
		pos + Vector3.new(0, trunkHeight / 2, 0),
		Color3.fromRGB(234, 232, 226),
		Enum.Material.Wood,
		parent
	)

	-- Classic dark charcoal bark patches on birch trunk
	for b = 1, 5 do
		local barkY = 2.0 + b * (trunkHeight * 0.14)
		local angle = (idx * 1.7 + b * 2.1)
		local bx = math.cos(angle) * (trunkRadius + 0.02)
		local bz = math.sin(angle) * (trunkRadius + 0.02)
		BuildUtils.createPart({
			Name = "BirchBark",
			Size = Vector3.new(0.45, 0.32 + (b % 2) * 0.2, 0.45),
			CFrame = CFrame.new(pos + Vector3.new(bx, barkY, bz)) * CFrame.Angles(0, angle, 0),
			Color = Color3.fromRGB(42, 40, 38),
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = parent,
		})
	end

	-- Winter frosted birch crown clusters
	local foliageOffsets = {
		{ Off = Vector3.new(0, trunkHeight + 1.5, 0), R = 6.2, Col = Color3.fromRGB(224, 234, 246) },
		{ Off = Vector3.new(-2.4, trunkHeight - 0.8, 1.8), R = 4.6, Col = Color3.fromRGB(234, 242, 252) },
		{ Off = Vector3.new(2.5, trunkHeight - 0.5, -1.6), R = 4.8, Col = Color3.fromRGB(216, 228, 242) },
		{ Off = Vector3.new(1.2, trunkHeight + 2.8, 1.4), R = 4.2, Col = Color3.fromRGB(240, 246, 254) },
	}
	for cIdx, f in foliageOffsets do
		local crown = BuildUtils.createPart({
			Name = string.format("BirchLeaf_%d_%d", idx, cIdx),
			Size = Vector3.new(f.R, f.R * 0.85, f.R),
			Position = pos + f.Off,
			Color = f.Col,
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = parent,
		})
		local cm = Instance.new("SpecialMesh")
		cm.MeshType = Enum.MeshType.Sphere
		cm.Parent = crown
	end
end

--- Builds a realistic snowy Spruce/Pine tree (Ель) with cylindrical brown trunk and snow-laden tiers.
local function buildSpruceTree(parent: Instance, pos: Vector3, idx: number)
	local trunkHeight = 16 + (idx % 3) * 3
	BuildUtils.createVerticalCylinder(
		string.format("SpruceTrunk_%d", idx),
		0.65,
		trunkHeight,
		pos + Vector3.new(0, trunkHeight / 2, 0),
		Color3.fromRGB(78, 52, 36),
		Enum.Material.Wood,
		parent
	)

	-- 5 overlapping rotated 8-point tiers of dark evergreen foliage topped with snow
	for tier = 1, 5 do
		local tierSize = 10.6 - (tier - 1) * 1.75
		local tierY = trunkHeight * 0.36 + (tier - 1) * 2.8
		local rotY = (tier * 0.35) + idx * 0.3
		for _, subRot in { 0, math.pi / 4 } do
			BuildUtils.createPart({
				Name = string.format("SpruceTier_%d_%d", idx, tier),
				Size = Vector3.new(tierSize, 1.9, tierSize),
				CFrame = CFrame.new(pos + Vector3.new(0, tierY, 0)) * CFrame.Angles(0, rotY + subRot, 0),
				Color = Color3.fromRGB(28 + tier * 3, 68 + tier * 4, 42),
				Material = Enum.Material.LeafyGrass,
				CanCollide = false,
				Parent = parent,
			})
			BuildUtils.createPart({
				Name = string.format("SpruceSnowCap_%d_%d", idx, tier),
				Size = Vector3.new(tierSize * 0.92, 0.38, tierSize * 0.92),
				CFrame = CFrame.new(pos + Vector3.new(0, tierY + 1.08, 0)) * CFrame.Angles(0, rotY + subRot, 0),
				Color = Color3.fromRGB(208, 218, 232),
				Material = Enum.Material.Snow,
				CanCollide = false,
				Parent = parent,
			})
		end
	end
	local topPart = BuildUtils.createPart({
		Name = string.format("SpruceTop_%d", idx),
		Size = Vector3.new(2.8, 3.8, 2.8),
		Position = pos + Vector3.new(0, trunkHeight + 1.4, 0),
		Color = Color3.fromRGB(208, 218, 232),
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = parent,
	})
	local topMesh = Instance.new("SpecialMesh")
	topMesh.MeshType = Enum.MeshType.Sphere
	topMesh.Parent = topPart
end

--- Builds natural trees and low shrubs around the cooperative perimeter.
function CityAndNatureBuilder.buildNature(parent: Instance)
	local natureFolder = BuildUtils.getOrCreateFolder(parent, "Nature")

	local treeSpecs = {
		{ Pos = Vector3.new(-88, 0, -45), Type = "Spruce" },
		{ Pos = Vector3.new(-88, 0, -19), Type = "Birch" },
		{ Pos = Vector3.new(-88, 0, 21), Type = "Birch" },
		{ Pos = Vector3.new(-88, 0, 48), Type = "Spruce" },
		{ Pos = Vector3.new(-58, 0, -70), Type = "Birch" },
		{ Pos = Vector3.new(-22, 0, -72), Type = "Spruce" },
		{ Pos = Vector3.new(14, 0, -70), Type = "Birch" },
		{ Pos = Vector3.new(56, 0, -68), Type = "Spruce" },
		{ Pos = Vector3.new(-46, 0, 70), Type = "Spruce" },
		{ Pos = Vector3.new(-4, 0, 72), Type = "Birch" },
		{ Pos = Vector3.new(38, 0, 70), Type = "Birch" },
		{ Pos = Vector3.new(72, 0, 72), Type = "Spruce" },
		{ Pos = Vector3.new(90, 0, -36), Type = "Birch" },
		{ Pos = Vector3.new(92, 0, 0), Type = "Spruce" },
		{ Pos = Vector3.new(90, 0, 36), Type = "Birch" },
		{ Pos = Vector3.new(-122, 0, -72), Type = "Spruce" },
		{ Pos = Vector3.new(-122, 0, 74), Type = "Birch" },
	}

	for idx, spec in treeSpecs do
		if spec.Type == "Birch" then
			buildBirchTree(natureFolder, spec.Pos, idx)
		else
			buildSpruceTree(natureFolder, spec.Pos, idx)
		end
	end

	-- Low shrubs & bushes along the outer fence and road edges
	local bushCoords = {
		Vector3.new(-82, 0, -52),
		Vector3.new(-82, 0, -34),
		Vector3.new(-82, 0, 34),
		Vector3.new(-82, 0, 52),
		Vector3.new(-32, 0, -63),
		Vector3.new(24, 0, -63),
		Vector3.new(-28, 0, 63),
		Vector3.new(26, 0, 63),
		Vector3.new(83, 0, -24),
		Vector3.new(83, 0, 24),
	}
	for idx, pos in bushCoords do
		for b = 1, 3 do
			local r = 2.8 + (b % 2) * 1.1
			local bush = BuildUtils.createPart({
				Name = string.format("Bush_%d_%d", idx, b),
				Size = Vector3.new(r * 1.25, r * 0.72, r * 1.15),
				Position = pos + Vector3.new((b - 2) * 1.4, r * 0.25, ((idx + b) % 2 - 0.5) * 1.1),
				Color = Color3.fromRGB(204, 214, 228),
				Material = Enum.Material.Snow,
				CanCollide = false,
				Parent = natureFolder,
			})
			local bm = Instance.new("SpecialMesh")
			bm.MeshType = Enum.MeshType.Sphere
			bm.Parent = bush
		end
	end
end

--- Builds the outer city highway, curbs, bus stop, billboard, detailed panel apartments, and industrial landmark.
function CityAndNatureBuilder.buildCitySkyline(parent: Instance)
	local bgFolder = BuildUtils.getOrCreateFolder(parent, "BackgroundBuildings")

	-- Outer asphalt highway running past the West KPP gate
	BuildUtils.createPart({
		Name = "OuterCityRoad",
		Size = Vector3.new(26, 0.18, 360),
		Position = Vector3.new(-102, 0.04, 0),
		Color = Color3.fromRGB(50, 52, 56),
		Material = Enum.Material.Asphalt,
		Parent = bgFolder,
	})

	-- Dashed highway lane divider
	for zPos = -165, 165, 14 do
		BuildUtils.createPart({
			Name = "OuterRoadDash",
			Size = Vector3.new(0.45, 0.02, 6.5),
			Position = Vector3.new(-102, 0.14, zPos),
			Color = Color3.fromRGB(224, 224, 218),
			Material = Enum.Material.Concrete,
			CanCollide = false,
			CastShadow = false,
			Parent = bgFolder,
		})
	end

	-- Highway concrete curbs & outer sidewalks
	for _, xPos in { -115.2, -88.8 } do
		BuildUtils.createPart({
			Name = "OuterRoadCurb",
			Size = Vector3.new(0.55, 0.32, 360),
			Position = Vector3.new(xPos, 0.16, 0),
			Color = Color3.fromRGB(148, 146, 140),
			Material = Enum.Material.Concrete,
			Parent = bgFolder,
		})
	end

	-- Outer highway street lamps
	for zPos = -105, 105, 42 do
		BuildUtils.createVerticalCylinder(
			"OuterLampPole",
			0.26,
			18,
			Vector3.new(-116.5, 9, zPos),
			DARK_STEEL_COLOR,
			Enum.Material.Metal,
			bgFolder
		)
		BuildUtils.createPart({
			Name = "OuterLampArm",
			Size = Vector3.new(4.2, 0.28, 0.28),
			Position = Vector3.new(-114.6, 17.8, zPos),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			Parent = bgFolder,
		})
		BuildUtils.createPart({
			Name = "OuterLampHead",
			Size = Vector3.new(1.5, 0.25, 0.8),
			Position = Vector3.new(-112.8, 17.6, zPos),
			Color = Color3.fromRGB(255, 224, 170),
			Material = Enum.Material.Neon,
			Parent = bgFolder,
		})
	end

	-- Russian Bus Stop Pavilion ("ОСТАНОВКА: ГСК АВТОЛЮБИТЕЛЬ") outside KPP
	local busPos = Vector3.new(-87.2, 0, -28)
	local busFolder = BuildUtils.getOrCreateFolder(bgFolder, "BusStopPavilion")
	BuildUtils.createPart({
		Name = "BusPad",
		Size = Vector3.new(4.8, 0.24, 11.2),
		Position = busPos + Vector3.new(0, 0.12, 0),
		Color = Color3.fromRGB(134, 132, 128),
		Material = Enum.Material.Pavement,
		Parent = busFolder,
	})
	BuildUtils.createPart({
		Name = "BusBackGlass",
		Size = Vector3.new(0.16, 6.2, 9.6),
		Position = busPos + Vector3.new(1.8, 3.3, 0),
		Color = Color3.fromRGB(158, 196, 220),
		Material = Enum.Material.Glass,
		Transparency = 0.55,
		Parent = busFolder,
	})
	BuildUtils.createPart({
		Name = "BusRoof",
		Size = Vector3.new(4.6, 0.35, 10.6),
		Position = busPos + Vector3.new(0.2, 6.6, 0),
		Color = Color3.fromRGB(42, 74, 128),
		Material = Enum.Material.Metal,
		Parent = busFolder,
	})
	BuildUtils.createPart({
		Name = "BusRoofSnow",
		Size = Vector3.new(4.4, 0.45, 10.4),
		Position = busPos + Vector3.new(0.2, 6.95, 0),
		Color = Color3.fromRGB(208, 218, 232),
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = busFolder,
	})
	for _, zOff in { -4.6, 4.6 } do
		BuildUtils.createVerticalCylinder(
			"BusPost",
			0.16,
			6.4,
			busPos + Vector3.new(1.8, 3.2, zOff),
			DARK_STEEL_COLOR,
			Enum.Material.Metal,
			busFolder
		)
	end
	BuildUtils.createPart({
		Name = "BusBench",
		Size = Vector3.new(1.2, 0.2, 6.5),
		Position = busPos + Vector3.new(0.9, 1.4, 0),
		Color = Color3.fromRGB(128, 92, 58),
		Material = Enum.Material.WoodPlanks,
		Parent = busFolder,
	})
	local busSign = BuildUtils.createPart({
		Name = "BusStopSign",
		Size = Vector3.new(0.2, 1.3, 8.8),
		Position = busPos + Vector3.new(-2.0, 6.6, 0),
		Color = Color3.fromRGB(28, 62, 118),
		Material = Enum.Material.SmoothPlastic,
		Parent = busFolder,
	})
	BuildUtils.attachSignGui(
		busSign,
		Enum.NormalId.Left,
		"АВТОБУС · ГСК «АВТОЛЮБИТЕЛЬ»",
		Color3.fromRGB(28, 62, 118),
		Color3.fromRGB(245, 248, 255),
		Color3.fromRGB(242, 188, 42),
		Vector2.new(520, 80)
	)

	-- Roadside Billboard across the highway
	local bbPos = Vector3.new(-118, 0, 22)
	BuildUtils.createVerticalCylinder(
		"BillboardPillar",
		0.75,
		14.0,
		bbPos + Vector3.new(0, 7.0, 0),
		DARK_STEEL_COLOR,
		Enum.Material.Metal,
		bgFolder
	)
	local bbPanel = BuildUtils.createPart({
		Name = "BillboardFace",
		Size = Vector3.new(0.6, 8.5, 20.0),
		CFrame = CFrame.new(bbPos + Vector3.new(0, 15.5, 0)) * CFrame.Angles(0, math.rad(-16), 0),
		Color = Color3.fromRGB(28, 36, 52),
		Material = Enum.Material.Metal,
		Parent = bgFolder,
	})
	BuildUtils.attachSignGui(
		bbPanel,
		Enum.NormalId.Right,
		"АВТОНОМЕРА РФ\nА777АА 77 · ИСПЫТАЙ УДАЧУ!",
		Color3.fromRGB(24, 48, 96),
		Color3.fromRGB(245, 206, 62),
		Color3.fromRGB(242, 244, 248),
		Vector2.new(640, 260)
	)

	-- Detailed Russian multi-story panel apartment blocks with cozy glowing night windows
	local litColors = {
		Color3.fromRGB(255, 218, 128), -- Warm apartment yellow
		Color3.fromRGB(255, 192, 104), -- Cozy amber lamp
		Color3.fromRGB(252, 242, 218), -- Warm white kitchen
		Color3.fromRGB(168, 218, 252), -- TV screen glow
		Color3.fromRGB(255, 168, 196), -- Holiday tree/garland window
		Color3.fromRGB(154, 244, 198), -- Festive green-cyan garland
	}

	local function addPanelHouse(
		name: string,
		center: Vector3,
		rotationY: number,
		width: number,
		floors: number,
		wallColor: Color3,
		hasShops: boolean?
	)
		local depth = 26
		local floorHeight = 7.2
		local totalHeight = floors * floorHeight
		local baseCF = CFrame.new(center) * CFrame.Angles(0, rotationY, 0)

		-- Main structural concrete mass
		BuildUtils.createPart({
			Name = name .. "_Body",
			Size = Vector3.new(width, totalHeight, depth),
			CFrame = baseCF * CFrame.new(0, totalHeight / 2, 0),
			Color = wallColor,
			Material = Enum.Material.Concrete,
			Parent = bgFolder,
		})

		-- Darker concrete foundation plinth (цоколь)
		BuildUtils.createPart({
			Name = name .. "_Plinth",
			Size = Vector3.new(width + 0.6, 3.2, depth + 0.6),
			CFrame = baseCF * CFrame.new(0, 1.6, 0),
			Color = Color3.fromRGB(98, 100, 104),
			Material = Enum.Material.Concrete,
			Parent = bgFolder,
		})

		-- Horizontal inter-floor panel seam accents every 3 floors
		for seamFloor = 3, floors - 1, 3 do
			BuildUtils.createPart({
				Name = name .. "_Seam",
				Size = Vector3.new(width + 0.25, 0.28, depth + 0.25),
				CFrame = baseCF * CFrame.new(0, seamFloor * floorHeight, 0),
				Color = wallColor:Lerp(Color3.new(0, 0, 0), 0.14),
				Material = Enum.Material.Concrete,
				Parent = bgFolder,
			})
		end

		-- Roof parapet, snow blanket, elevator machine room, and rooftop antennas
		BuildUtils.createPart({
			Name = name .. "_RoofTrim",
			Size = Vector3.new(width + 1.0, 1.4, depth + 1.0),
			CFrame = baseCF * CFrame.new(0, totalHeight + 0.7, 0),
			Color = Color3.fromRGB(86, 90, 96),
			Material = Enum.Material.Concrete,
			Parent = bgFolder,
		})
		BuildUtils.createPart({
			Name = name .. "_RoofSnow",
			Size = Vector3.new(width, 0.65, depth),
			CFrame = baseCF * CFrame.new(0, totalHeight + 1.45, 0),
			Color = Color3.fromRGB(204, 214, 228),
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = bgFolder,
		})
		BuildUtils.createPart({
			Name = name .. "_RoofBox",
			Size = Vector3.new(10, 5.5, 9),
			CFrame = baseCF * CFrame.new(-width * 0.15, totalHeight + 3.8, 0),
			Color = Color3.fromRGB(128, 130, 134),
			Material = Enum.Material.Concrete,
			Parent = bgFolder,
		})
		-- TV / Cellular mast on roof
		BuildUtils.createPart({
			Name = name .. "_AntennaMast",
			Size = Vector3.new(0.35, 11.0, 0.35),
			CFrame = baseCF * CFrame.new(width * 0.28, totalHeight + 6.5, 0),
			Color = Color3.fromRGB(186, 62, 56),
			Material = Enum.Material.Metal,
			Parent = bgFolder,
		})
		BuildUtils.createPart({
			Name = name .. "_AntennaBeacon",
			Size = Vector3.new(0.55, 0.55, 0.55),
			CFrame = baseCF * CFrame.new(width * 0.28, totalHeight + 12.2, 0),
			Color = Color3.fromRGB(255, 65, 55),
			Material = Enum.Material.Neon,
			Parent = bgFolder,
		})

		-- Ground floor entrance canopies & shop signs
		if hasShops then
			local canopy = BuildUtils.createPart({
				Name = name .. "_ShopCanopy",
				Size = Vector3.new(width * 0.48, 1.6, 2.2),
				CFrame = baseCF * CFrame.new(0, 6.2, depth / 2 + 1.1),
				Color = Color3.fromRGB(36, 78, 138),
				Material = Enum.Material.Metal,
				Parent = bgFolder,
			})
			BuildUtils.attachSignGui(
				canopy,
				Enum.NormalId.Back,
				"ПРОДУКТЫ 24 · АПТЕКА · АВТОЗАПЧАСТИ",
				Color3.fromRGB(32, 72, 132),
				Color3.fromRGB(246, 248, 252),
				Color3.fromRGB(240, 192, 48),
				Vector2.new(640, 90)
			)
		end

		-- Dense window grid (~74% warmly lit for winter night atmosphere) + balconies
		local cols = math.floor(width / 6.5)
		for _, zSign in { -1, 1 } do
			for floorIdx = 1, floors do
				for colIdx = 1, cols do
					local xOff = -width / 2 + 3.5 + (colIdx - 1) * ((width - 7) / math.max(1, cols - 1))
					local yPos = (floorIdx - 0.5) * floorHeight
					local seed = (floorIdx * 7 + colIdx * 13 + (if zSign > 0 then 3 else 11))
					local isLit = (seed % 7 ~= 0) and (seed % 5 ~= 0)
					local winColor = if isLit
						then litColors[(seed % #litColors) + 1]
						else Color3.fromRGB(28, 36, 48)

					BuildUtils.createPart({
						Name = "Win",
						Size = Vector3.new(3.4, 3.6, 0.25),
						CFrame = baseCF * CFrame.new(xOff, yPos, zSign * (depth / 2 + 0.05)),
						Color = winColor,
						Material = if isLit then Enum.Material.Neon else Enum.Material.Glass,
						CastShadow = false,
						Parent = bgFolder,
					})

					-- Protruding balconies on upper floors (every 3rd column)
					if floorIdx >= 2 and (colIdx % 3 == 2) then
						BuildUtils.createPart({
							Name = "Balcony",
							Size = Vector3.new(4.6, 2.2, 1.8),
							CFrame = baseCF * CFrame.new(xOff, yPos - 1.2, zSign * (depth / 2 + 0.9)),
							Color = wallColor:Lerp(Color3.fromRGB(210, 214, 218), 0.25),
							Material = Enum.Material.Concrete,
							CastShadow = false,
							Parent = bgFolder,
						})
					end
				end
			end
		end
	end

	-- Surrounding 8-12 story Russian apartment skyline
	addPanelHouse("PanelNorth_1", Vector3.new(-74, 0, -116), 0, 72, 9, Color3.fromRGB(168, 170, 174), true)
	addPanelHouse("PanelNorth_2", Vector3.new(8, 0, -122), 0, 82, 12, Color3.fromRGB(180, 176, 168), false)
	addPanelHouse("PanelNorth_3", Vector3.new(96, 0, -110), math.rad(-12), 68, 8, Color3.fromRGB(162, 166, 172), false)

	addPanelHouse("PanelSouth_1", Vector3.new(-68, 0, 116), 0, 74, 10, Color3.fromRGB(164, 168, 174), true)
	addPanelHouse("PanelSouth_2", Vector3.new(18, 0, 120), 0, 84, 9, Color3.fromRGB(178, 174, 166), false)
	addPanelHouse("PanelSouth_3", Vector3.new(102, 0, 108), math.rad(14), 64, 8, Color3.fromRGB(168, 172, 176), false)

	addPanelHouse("PanelWest_1", Vector3.new(-146, 0, -48), math.pi / 2, 76, 10, Color3.fromRGB(172, 170, 166), true)
	addPanelHouse("PanelWest_2", Vector3.new(-146, 0, 46), math.pi / 2, 78, 9, Color3.fromRGB(164, 168, 172), false)

	addPanelHouse("PanelEast_1", Vector3.new(132, 0, -42), math.pi / 2, 72, 10, Color3.fromRGB(174, 172, 168), false)
	addPanelHouse("PanelEast_2", Vector3.new(132, 0, 44), math.pi / 2, 74, 8, Color3.fromRGB(168, 170, 174), false)

	-- Distant industrial boiler chimney (ТЭЦ / труба котельной) with rising winter steam
	local chimneyPos = Vector3.new(165, 0, -108)
	local topPart: Part? = nil
	for seg = 1, 5 do
		local isRed = (seg % 2 == 0)
		local segH = 22
		local r = 5.2 - (seg - 1) * 0.55
		topPart = BuildUtils.createVerticalCylinder(
			string.format("BoilerChimney_%d", seg),
			r,
			segH,
			chimneyPos + Vector3.new(0, (seg - 0.5) * segH, 0),
			if isRed then Color3.fromRGB(196, 56, 48) else Color3.fromRGB(228, 228, 224),
			Enum.Material.Concrete,
			bgFolder
		)
	end
	if topPart then
		local steamEmitter = BuildUtils.createPart({
			Name = "ChimneySteamOrigin",
			Size = Vector3.new(4, 1, 4),
			Position = chimneyPos + Vector3.new(0, 110.5, 0),
			Transparency = 1,
			CanCollide = false,
			CastShadow = false,
			Parent = bgFolder,
		})
		local steam = Instance.new("ParticleEmitter")
		steam.Name = "WinterSteam"
		steam.EmissionDirection = Enum.NormalId.Top
		steam.Rate = 6
		steam.Lifetime = NumberRange.new(7, 10)
		steam.Speed = NumberRange.new(4, 7)
		steam.SpreadAngle = Vector2.new(10, 10)
		steam.Acceleration = Vector3.new(1.8, 0.5, 0.8)
		steam.Color = ColorSequence.new(Color3.fromRGB(228, 234, 246))
		steam.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 4.5),
			NumberSequenceKeypoint.new(1, 14.0),
		})
		steam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.7),
			NumberSequenceKeypoint.new(0.25, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		})
		steam.Parent = steamEmitter
	end
end

return CityAndNatureBuilder
