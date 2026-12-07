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
			CastShadow = false,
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
			CastShadow = false,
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
				CastShadow = false,
				Parent = parent,
			})
			BuildUtils.createPart({
				Name = string.format("SpruceSnowCap_%d_%d", idx, tier),
				Size = Vector3.new(tierSize * 0.92, 0.38, tierSize * 0.92),
				CFrame = CFrame.new(pos + Vector3.new(0, tierY + 1.08, 0)) * CFrame.Angles(0, rotY + subRot, 0),
				Color = Color3.fromRGB(208, 218, 232),
				Material = Enum.Material.Snow,
				CanCollide = false,
				CastShadow = false,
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
		CastShadow = false,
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
		-- West edge flanking KPP entrances along the connecting road
		{ Pos = Vector3.new(-83.5, 0, -48), Type = "Spruce" },
		{ Pos = Vector3.new(-83.5, 0, -22), Type = "Birch" },
		{ Pos = Vector3.new(-83.5, 0, 22), Type = "Birch" },
		{ Pos = Vector3.new(-83.5, 0, 48), Type = "Spruce" },
		{ Pos = Vector3.new(-83.5, 0, -178), Type = "Spruce" },
		{ Pos = Vector3.new(-83.5, 0, -156), Type = "Birch" },
		{ Pos = Vector3.new(-83.5, 0, -108), Type = "Birch" },
		{ Pos = Vector3.new(-83.5, 0, 108), Type = "Birch" },
		{ Pos = Vector3.new(-83.5, 0, 156), Type = "Birch" },
		{ Pos = Vector3.new(-83.5, 0, 178), Type = "Spruce" },
		-- Green divider alleys between the 3 cooperatives (Z = -66 and Z = +66)
		{ Pos = Vector3.new(-58, 0, -66), Type = "Birch" },
		{ Pos = Vector3.new(-18, 0, -66), Type = "Spruce" },
		{ Pos = Vector3.new(22, 0, -66), Type = "Birch" },
		{ Pos = Vector3.new(58, 0, -66), Type = "Spruce" },
		{ Pos = Vector3.new(-54, 0, 66), Type = "Spruce" },
		{ Pos = Vector3.new(-12, 0, 66), Type = "Birch" },
		{ Pos = Vector3.new(28, 0, 66), Type = "Birch" },
		{ Pos = Vector3.new(62, 0, 66), Type = "Spruce" },
		-- East side forest flanking all 3 cooperatives
		{ Pos = Vector3.new(90, 0, -158), Type = "Spruce" },
		{ Pos = Vector3.new(92, 0, -110), Type = "Birch" },
		{ Pos = Vector3.new(90, 0, -36), Type = "Birch" },
		{ Pos = Vector3.new(92, 0, 0), Type = "Spruce" },
		{ Pos = Vector3.new(90, 0, 36), Type = "Birch" },
		{ Pos = Vector3.new(92, 0, 110), Type = "Birch" },
		{ Pos = Vector3.new(90, 0, 158), Type = "Spruce" },
		-- West side across the connecting highway
		{ Pos = Vector3.new(-124, 0, -150), Type = "Spruce" },
		{ Pos = Vector3.new(-124, 0, -72), Type = "Spruce" },
		{ Pos = Vector3.new(-124, 0, 74), Type = "Birch" },
		{ Pos = Vector3.new(-124, 0, 150), Type = "Spruce" },
		{ Pos = Vector3.new(-126, 0, -8), Type = "Birch" },
		{ Pos = Vector3.new(-126, 0, 44), Type = "Spruce" },
		-- Outer north & south tree line beyond ГСК №2 and ГСК №3
		{ Pos = Vector3.new(-52, 0, -206), Type = "Spruce" },
		{ Pos = Vector3.new(12, 0, -208), Type = "Birch" },
		{ Pos = Vector3.new(64, 0, -206), Type = "Spruce" },
		{ Pos = Vector3.new(-48, 0, 206), Type = "Birch" },
		{ Pos = Vector3.new(18, 0, 208), Type = "Spruce" },
		{ Pos = Vector3.new(68, 0, 206), Type = "Birch" },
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
				CastShadow = false,
				Parent = natureFolder,
			})
			local bm = Instance.new("SpecialMesh")
			bm.MeshType = Enum.MeshType.Sphere
			bm.Parent = bush
		end
	end
end

--- Builds the vibrant west roadside boulevard across from all 3 cooperatives:
--- 1) Bright "АЗС ГАРАЖ-НЕФТЬ 24" gas station + glowing price pylon opposite ГСК «КРАСНЫЙ МОТОР»
--- 2) Festive "ЗИМНИЙ ДВОРИК" winter fair with ice rink, pancake/tea kiosks & New Year arch
--- 3) Sleek glass "АВТО-ПРЕМИУМ" detailing showroom with illuminated showcase car opposite ГСК «ПОЛЯРНЫЙ»
--- 4) Overhead festive light garlands & extra crosswalks across the connecting avenue itself.
local function buildWestRoadsideBoulevard(bgFolder: Folder)
	local blvd = BuildUtils.getOrCreateFolder(bgFolder, "WestRoadsideBoulevard")

	-- Paved illuminated west promenade sidewalk running along the road (X = -119.5)
	BuildUtils.createPart({
		Name = "WestPromenadeWalk",
		Size = Vector3.new(7.0, 0.14, 430),
		Position = Vector3.new(-119.2, 0.08, 0),
		Color = Color3.fromRGB(122, 128, 138),
		Material = Enum.Material.Concrete,
		Parent = blvd,
	})

	-- Festive overhead light garlands strung across the connecting highway between lamp pairs
	local garlandPalette = {
		Color3.fromRGB(255, 214, 96),
		Color3.fromRGB(96, 206, 255),
		Color3.fromRGB(255, 92, 82),
		Color3.fromRGB(118, 242, 174),
	}
	for gIdx, zGarland in { -168, -96, -36, 36, 96, 168 } do
		local bulbCount = 9
		for b = 1, bulbCount do
			local frac = b / (bulbCount + 1)
			local xBulb = -115.5 + frac * 27.0
			local sag = math.sin(frac * math.pi) * 1.45
			BuildUtils.createBall({
				Name = string.format("HighwayGarlandBulb_%d_%d", gIdx, b),
				Size = Vector3.new(0.46, 0.46, 0.46),
				Position = Vector3.new(xBulb, 16.4 - sag, zGarland),
				Color = garlandPalette[((b + gIdx) % #garlandPalette) + 1],
				Material = Enum.Material.Neon,
				CanCollide = false,
				CastShadow = false,
				Parent = blvd,
			})
		end
	end

	-- Extra pedestrian crosswalks near ГСК №2 (Z=-152) and ГСК №3 (Z=+152)
	for _, zCross in { -152, 152 } do
		for xStripe = -112, -92, 4 do
			BuildUtils.createPart({
				Name = "HighwayCrosswalkStripe",
				Size = Vector3.new(2.2, 0.02, 5.2),
				Position = Vector3.new(xStripe, 0.14, zCross),
				Color = Color3.fromRGB(228, 232, 238),
				Material = Enum.Material.Concrete,
				CanCollide = false,
				CastShadow = false,
				Parent = blvd,
			})
		end
	end

	-- 1. Bright Russian Gas Station: АЗС «ГАРАЖ-НЕФТЬ 24» (opposite ГСК №2 «КРАСНЫЙ МОТОР», Z = -126)
	local azsPos = Vector3.new(-142, 0.12, -126)
	BuildUtils.createPart({
		Name = "AzsAsphaltPad",
		Size = Vector3.new(26, 0.16, 34),
		Position = azsPos,
		Color = Color3.fromRGB(58, 62, 68),
		Material = Enum.Material.Asphalt,
		Parent = blvd,
	})
	-- Overhead glowing red-and-white canopy
	local canopy = BuildUtils.createPart({
		Name = "AzsCanopy",
		Size = Vector3.new(16, 1.4, 24),
		Position = azsPos + Vector3.new(2.5, 9.2, 0),
		Color = Color3.fromRGB(238, 242, 248),
		Material = Enum.Material.SmoothPlastic,
		Parent = blvd,
	})
	BuildUtils.createPart({
		Name = "AzsCanopyNeonTrim",
		Size = Vector3.new(16.3, 0.48, 24.3),
		Position = azsPos + Vector3.new(2.5, 9.45, 0),
		Color = Color3.fromRGB(224, 48, 44),
		Material = Enum.Material.Neon,
		CastShadow = false,
		Parent = blvd,
	})
	local azsLight = Instance.new("PointLight")
	azsLight.Color = Color3.fromRGB(255, 242, 218)
	azsLight.Brightness = 2.6
	azsLight.Range = 46
	azsLight.Shadows = false
	azsLight.Parent = canopy

	for _, xCol in { -2.5, 7.5 } do
		for _, zCol in { -7.5, 7.5 } do
			BuildUtils.createPart({
				Name = "AzsPillar",
				Size = Vector3.new(1.1, 8.6, 1.1),
				Position = azsPos + Vector3.new(xCol, 4.3, zCol),
				Color = Color3.fromRGB(218, 222, 228),
				Material = Enum.Material.Metal,
				Parent = blvd,
			})
		end
	end
	-- 2 fuel pump islands
	for _, zPump in { -5.0, 5.0 } do
		BuildUtils.createPart({
			Name = "AzsPumpBody",
			Size = Vector3.new(1.6, 3.4, 2.2),
			Position = azsPos + Vector3.new(2.5, 1.8, zPump),
			Color = Color3.fromRGB(212, 46, 42),
			Material = Enum.Material.Metal,
			Parent = blvd,
		})
		BuildUtils.createPart({
			Name = "AzsPumpScreen",
			Size = Vector3.new(1.7, 0.8, 1.4),
			Position = azsPos + Vector3.new(2.5, 2.5, zPump),
			Color = Color3.fromRGB(168, 232, 255),
			Material = Enum.Material.Neon,
			CastShadow = false,
			Parent = blvd,
		})
	end
	-- Operator shop building behind the pumps
	BuildUtils.createPart({
		Name = "AzsShopBody",
		Size = Vector3.new(7.5, 6.2, 18),
		Position = azsPos + Vector3.new(-8.5, 3.1, 0),
		Color = Color3.fromRGB(228, 232, 238),
		Material = Enum.Material.Concrete,
		Parent = blvd,
	})
	BuildUtils.createPart({
		Name = "AzsShopWindow",
		Size = Vector3.new(0.2, 2.6, 11.5),
		Position = azsPos + Vector3.new(-4.72, 2.8, 0),
		Color = Color3.fromRGB(255, 228, 168),
		Material = Enum.Material.Neon,
		CastShadow = false,
		Parent = blvd,
	})
	local azsSign = BuildUtils.createPart({
		Name = "AzsCanopySign",
		Size = Vector3.new(0.25, 1.35, 18.0),
		Position = azsPos + Vector3.new(10.65, 9.2, 0),
		Color = Color3.fromRGB(186, 34, 34),
		Material = Enum.Material.Metal,
		Parent = blvd,
	})
	BuildUtils.attachSignGui(
		azsSign,
		Enum.NormalId.Right,
		"АЗС «ГАРАЖ-НЕФТЬ 24»  ·  КОФЕ И МАСЛА",
		Color3.fromRGB(186, 34, 34),
		Color3.fromRGB(255, 248, 236),
		Color3.fromRGB(245, 190, 48),
		Vector2.new(640, 80)
	)
	-- Glowing roadside price pylon right beside the highway
	local pylonPos = Vector3.new(-121.5, 0.15, -104)
	local pylon = BuildUtils.createPart({
		Name = "AzsPricePylon",
		Size = Vector3.new(1.2, 11.5, 4.2),
		Position = pylonPos + Vector3.new(0, 5.75, 0),
		Color = Color3.fromRGB(24, 32, 46),
		Material = Enum.Material.Metal,
		Parent = blvd,
	})
	BuildUtils.attachSignGui(
		pylon,
		Enum.NormalId.Right,
		"ГАРАЖ-НЕФТЬ\nАИ-95:  58.90 ₽\nАИ-98:  69.50 ₽\nДТ:     64.20 ₽",
		Color3.fromRGB(20, 28, 42),
		Color3.fromRGB(255, 212, 74),
		Color3.fromRGB(224, 48, 44),
		Vector2.new(260, 460)
	)

	-- 2. Festive Winter Fair & Ice Rink: «ЗИМНИЙ ДВОРИК» (opposite Z = +54)
	local fairPos = Vector3.new(-142, 0.12, 54)
	-- Illuminated Ice Rink with wooden perimeter boards
	BuildUtils.createPart({
		Name = "WinterIceRink",
		Size = Vector3.new(18, 0.18, 26),
		Position = fairPos + Vector3.new(3.0, 0.06, 0),
		Color = Color3.fromRGB(178, 224, 248),
		Material = Enum.Material.Ice,
		Reflectance = 0.25,
		Parent = blvd,
	})
	for _, zBoard in { -13.2, 13.2 } do
		BuildUtils.createPart({
			Name = "RinkBoardNS",
			Size = Vector3.new(18.6, 1.3, 0.45),
			Position = fairPos + Vector3.new(3.0, 0.75, zBoard),
			Color = Color3.fromRGB(142, 92, 54),
			Material = Enum.Material.Wood,
			Parent = blvd,
		})
	end
	for _, xBoard in { -6.2, 12.2 } do
		BuildUtils.createPart({
			Name = "RinkBoardEW",
			Size = Vector3.new(0.45, 1.3, 26.4),
			Position = fairPos + Vector3.new(xBoard, 0.75, 0),
			Color = Color3.fromRGB(142, 92, 54),
			Material = Enum.Material.Wood,
			Parent = blvd,
		})
	end
	-- Two cozy illuminated wooden winter fair kiosks behind the rink
	local fairKiosks = {
		{ Z = -6.5, Title = "БЛИНЫ  ·  ГЛИНТВЕЙН", Accent = Color3.fromRGB(196, 54, 46) },
		{ Z = 6.5, Title = "ШАУРМА  ·  ЧАЙ 24", Accent = Color3.fromRGB(42, 118, 76) },
	}
	for idx, k in fairKiosks do
		local kPos = fairPos + Vector3.new(-10.5, 0, k.Z)
		BuildUtils.createPart({
			Name = `FairKioskBody_{idx}`,
			Size = Vector3.new(6.2, 5.0, 8.8),
			Position = kPos + Vector3.new(0, 2.5, 0),
			Color = Color3.fromRGB(122, 82, 52),
			Material = Enum.Material.Wood,
			Parent = blvd,
		})
		BuildUtils.createPart({
			Name = `FairKioskRoof_{idx}`,
			Size = Vector3.new(7.4, 0.55, 9.8),
			Position = kPos + Vector3.new(0, 5.25, 0),
			Color = Color3.fromRGB(218, 228, 242),
			Material = Enum.Material.Snow,
			Parent = blvd,
		})
		local win = BuildUtils.createPart({
			Name = `FairKioskWindow_{idx}`,
			Size = Vector3.new(0.2, 2.2, 5.2),
			Position = kPos + Vector3.new(3.12, 2.7, 0),
			Color = Color3.fromRGB(255, 224, 148),
			Material = Enum.Material.Neon,
			CastShadow = false,
			Parent = blvd,
		})
		if idx == 1 then
			local fairLight = Instance.new("PointLight")
			fairLight.Color = Color3.fromRGB(255, 218, 152)
			fairLight.Brightness = 2.2
			fairLight.Range = 42
			fairLight.Shadows = false
			fairLight.Parent = win
		end
		local sign = BuildUtils.createPart({
			Name = `FairKioskSign_{idx}`,
			Size = Vector3.new(0.24, 1.05, 7.6),
			Position = kPos + Vector3.new(3.18, 4.55, 0),
			Color = k.Accent,
			Material = Enum.Material.Metal,
			Parent = blvd,
		})
		BuildUtils.attachSignGui(
			sign,
			Enum.NormalId.Right,
			k.Title,
			k.Accent,
			Color3.fromRGB(255, 248, 236),
			Color3.fromRGB(245, 190, 48),
			Vector2.new(420, 68)
		)
	end
	-- Festive glowing "С НОВЫМ ГОДОМ!" arch at the roadside entrance of the winter fair
	for _, zA in { -5.5, 5.5 } do
		BuildUtils.createVerticalCylinder(
			"FairArchPole",
			0.32,
			8.4,
			fairPos + Vector3.new(16.5, 4.2, zA),
			Color3.fromRGB(214, 162, 42),
			Enum.Material.Metal,
			blvd
		)
	end
	local archSign = BuildUtils.createPart({
		Name = "FairArchSign",
		Size = Vector3.new(0.4, 1.8, 12.2),
		Position = fairPos + Vector3.new(16.5, 8.2, 0),
		Color = Color3.fromRGB(32, 68, 128),
		Material = Enum.Material.Neon,
		CastShadow = false,
		Parent = blvd,
	})
	BuildUtils.attachSignGui(
		archSign,
		Enum.NormalId.Right,
		"ЗИМНИЙ ДВОРИК  ·  КАТОК И ЯРМАРКА",
		Color3.fromRGB(24, 58, 114),
		Color3.fromRGB(255, 224, 102),
		Color3.fromRGB(255, 224, 102),
		Vector2.new(540, 84)
	)

	-- 3. Sleek Glass Detailing & Auto Showroom: «АВТО-ПРЕМИУМ» (opposite ГСК №3 «ПОЛЯРНЫЙ», Z = +128)
	local showPos = Vector3.new(-144, 0.12, 128)
	BuildUtils.createPart({
		Name = "ShowroomFloor",
		Size = Vector3.new(22, 0.25, 30),
		Position = showPos,
		Color = Color3.fromRGB(46, 52, 62),
		Material = Enum.Material.SmoothPlastic,
		Parent = blvd,
	})
	BuildUtils.createPart({
		Name = "ShowroomBackWall",
		Size = Vector3.new(12, 8.6, 26),
		Position = showPos + Vector3.new(-4.5, 4.3, 0),
		Color = Color3.fromRGB(30, 38, 52),
		Material = Enum.Material.Metal,
		Parent = blvd,
	})
	-- Panoramic glowing glass facade facing the road (+X)
	local glassWall = BuildUtils.createPart({
		Name = "ShowroomGlassFacade",
		Size = Vector3.new(0.3, 7.6, 24),
		Position = showPos + Vector3.new(5.5, 3.9, 0),
		Color = Color3.fromRGB(142, 212, 252),
		Material = Enum.Material.Glass,
		Transparency = 0.35,
		CastShadow = false,
		Parent = blvd,
	})
	BuildUtils.createPart({
		Name = "ShowroomRoof",
		Size = Vector3.new(22.4, 1.1, 28.4),
		Position = showPos + Vector3.new(0.5, 8.8, 0),
		Color = Color3.fromRGB(24, 32, 46),
		Material = Enum.Material.Metal,
		Parent = blvd,
	})
	local roofNeon = BuildUtils.createPart({
		Name = "ShowroomNeonBand",
		Size = Vector3.new(22.8, 0.36, 28.8),
		Position = showPos + Vector3.new(0.5, 9.15, 0),
		Color = Color3.fromRGB(68, 196, 255),
		Material = Enum.Material.Neon,
		CastShadow = false,
		Parent = blvd,
	})
	local showLight = Instance.new("PointLight")
	showLight.Color = Color3.fromRGB(186, 230, 255)
	showLight.Brightness = 2.3
	showLight.Range = 46
	showLight.Shadows = false
	showLight.Parent = glassWall

	local showSign = BuildUtils.createPart({
		Name = "ShowroomSign",
		Size = Vector3.new(0.28, 1.75, 22.0),
		Position = showPos + Vector3.new(11.8, 8.85, 0),
		Color = Color3.fromRGB(20, 44, 78),
		Material = Enum.Material.Metal,
		Parent = blvd,
	})
	BuildUtils.attachSignGui(
		showSign,
		Enum.NormalId.Right,
		"АВТО-ПРЕМИУМ  ·  ДЕТЕЙЛИНГ & ТЮНИНГ",
		Color3.fromRGB(18, 42, 76),
		Color3.fromRGB(240, 248, 255),
		Color3.fromRGB(68, 196, 255),
		Vector2.new(660, 88)
	)
	-- Outdoor illuminated car showcase podium right in front of the glass showroom
	local podPos = showPos + Vector3.new(13.5, 0.35, 0)
	BuildUtils.createVerticalCylinder(
		"ShowroomPodium",
		6.2,
		0.65,
		podPos,
		Color3.fromRGB(36, 44, 58),
		Enum.Material.Metal,
		blvd
	)
	BuildUtils.createVerticalCylinder(
		"ShowroomPodiumGlow",
		6.4,
		0.14,
		podPos + Vector3.new(0, 0.32, 0),
		Color3.fromRGB(68, 196, 255),
		Enum.Material.Neon,
		blvd,
		false,
		false
	)
	-- Stylized obsidian-gold prestige car on the podium
	local carP = podPos + Vector3.new(0, 0.4, 0)
	local carCF = CFrame.new(carP) * CFrame.Angles(0, math.rad(28), 0)
	BuildUtils.createPart({
		Name = "ShowroomCarBody",
		Size = Vector3.new(4.8, 1.65, 10.0),
		CFrame = carCF * CFrame.new(0, 1.25, 0),
		Color = Color3.fromRGB(22, 26, 34),
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.25,
		Parent = blvd,
	})
	BuildUtils.createPart({
		Name = "ShowroomCarCabin",
		Size = Vector3.new(4.1, 1.3, 5.0),
		CFrame = carCF * CFrame.new(0, 2.7, -0.3),
		Color = Color3.fromRGB(22, 26, 34),
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.25,
		Parent = blvd,
	})
	BuildUtils.createPart({
		Name = "ShowroomCarStripe",
		Size = Vector3.new(4.92, 0.22, 10.1),
		CFrame = carCF * CFrame.new(0, 1.1, 0),
		Color = Color3.fromRGB(245, 190, 48),
		Material = Enum.Material.Neon,
		CastShadow = false,
		Parent = blvd,
	})
	local _ = roofNeon
end

--- Builds the outer city highway, curbs, bus stop, billboard, detailed panel apartments, and industrial landmark.
function CityAndNatureBuilder.buildCitySkyline(parent: Instance)
	local bgFolder = BuildUtils.getOrCreateFolder(parent, "BackgroundBuildings")
	buildWestRoadsideBoulevard(bgFolder)

	-- Outer asphalt connecting road running past all 3 ГСК entrances (Z = -245..+245)
	BuildUtils.createPart({
		Name = "OuterCityRoad",
		Size = Vector3.new(26, 0.18, 490),
		Position = Vector3.new(-102, 0.04, 0),
		Color = Color3.fromRGB(50, 52, 56),
		Material = Enum.Material.Asphalt,
		Parent = bgFolder,
	})

	-- Dashed highway lane divider along the full connecting road
	for zPos = -232, 232, 14 do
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

	-- Highway concrete curbs (East curb opens cleanly at all 3 ГСК driveways: Z = -132, 0, +132)
	BuildUtils.createPart({
		Name = "OuterRoadCurb_West",
		Size = Vector3.new(0.55, 0.32, 490),
		Position = Vector3.new(-115.2, 0.16, 0),
		Color = Color3.fromRGB(148, 146, 140),
		Material = Enum.Material.Concrete,
		Parent = bgFolder,
	})
	for _, span in {
		{ -245, -150.2 },
		{ -113.8, -18.2 },
		{ 18.2, 113.8 },
		{ 150.2, 245 },
	} do
		local len = span[2] - span[1]
		BuildUtils.createPart({
			Name = "OuterRoadCurb_East",
			Size = Vector3.new(0.55, 0.32, len),
			Position = Vector3.new(-88.8, 0.16, (span[1] + span[2]) / 2),
			Color = Color3.fromRGB(148, 146, 140),
			Material = Enum.Material.Concrete,
			Parent = bgFolder,
		})
	end

	-- Outer highway street lamps along the entire connecting corridor (both sides with real PointLights!)
	for zPos = -210, 210, 28 do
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
		local head = BuildUtils.createPart({
			Name = "OuterLampHead",
			Size = Vector3.new(1.5, 0.25, 0.8),
			Position = Vector3.new(-112.8, 17.6, zPos),
			Color = Color3.fromRGB(255, 228, 174),
			Material = Enum.Material.Neon,
			CastShadow = false,
			Parent = bgFolder,
		})
		local lampLight = Instance.new("PointLight")
		lampLight.Name = "HighwayLampLight"
		lampLight.Color = Color3.fromRGB(255, 224, 168)
		lampLight.Brightness = 2.4
		lampLight.Range = 48
		lampLight.Shadows = false
		lampLight.Parent = head
	end

	-- East-side connecting road lamps (placed cleanly between all 3 ГСК driveway openings)
	for _, zPos in { -196, -168, -96, -66, -36, 36, 66, 96, 168, 196 } do
		BuildUtils.createVerticalCylinder(
			"OuterLampPole_East",
			0.24,
			16.5,
			Vector3.new(-87.6, 8.25, zPos),
			DARK_STEEL_COLOR,
			Enum.Material.Metal,
			bgFolder
		)
		BuildUtils.createPart({
			Name = "OuterLampArm_East",
			Size = Vector3.new(3.8, 0.26, 0.26),
			Position = Vector3.new(-89.3, 16.3, zPos),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			Parent = bgFolder,
		})
		local headEast = BuildUtils.createPart({
			Name = "OuterLampHead_East",
			Size = Vector3.new(1.4, 0.24, 0.75),
			Position = Vector3.new(-91.0, 16.1, zPos),
			Color = Color3.fromRGB(255, 232, 184),
			Material = Enum.Material.Neon,
			CastShadow = false,
			Parent = bgFolder,
		})
		local eastLight = Instance.new("PointLight")
		eastLight.Name = "HighwayEastLampLight"
		eastLight.Color = Color3.fromRGB(255, 226, 174)
		eastLight.Brightness = 2.2
		eastLight.Range = 46
		eastLight.Shadows = false
		eastLight.Parent = headEast
	end

	-- Crosswalk at the outer Bus Stop (Z = -28)
	for xStripe = -112, -92, 4 do
		BuildUtils.createPart({
			Name = "OuterCrosswalkStripe",
			Size = Vector3.new(2.2, 0.02, 5.2),
			Position = Vector3.new(xStripe, 0.14, -28),
			Color = Color3.fromRGB(228, 232, 238),
			Material = Enum.Material.Concrete,
			CanCollide = false,
			CastShadow = false,
			Parent = bgFolder,
		})
	end

	-- 6 Animated Winter Traffic Cars on the Connecting Highway (driven smoothly by LivingWorldService)
	local trafficFolder = BuildUtils.getOrCreateFolder(bgFolder, "AnimatedHighwayTraffic")
	local highwayCars = {
		{ Pos = Vector3.new(-107.5, 0.13, -190), DirZ = 1, Speed = 24, Color = Color3.fromRGB(168, 52, 48) },
		{ Pos = Vector3.new(-107.5, 0.13, -30), DirZ = 1, Speed = 22, Color = Color3.fromRGB(214, 218, 224) },
		{ Pos = Vector3.new(-107.5, 0.13, 130), DirZ = 1, Speed = 26, Color = Color3.fromRGB(58, 92, 68) },
		{ Pos = Vector3.new(-96.5, 0.13, -140), DirZ = -1, Speed = 25, Color = Color3.fromRGB(54, 96, 146) },
		{ Pos = Vector3.new(-96.5, 0.13, 25), DirZ = -1, Speed = 21, Color = Color3.fromRGB(42, 46, 54) },
		{ Pos = Vector3.new(-96.5, 0.13, 185), DirZ = -1, Speed = 23, Color = Color3.fromRGB(196, 152, 54) },
	}
	for idx, car in highwayCars do
		local cPos = car.Pos
		local dz = car.DirZ
		local carModel = Instance.new("Model")
		carModel.Name = string.format("TrafficCar_%d", idx)
		carModel:SetAttribute("DirZ", dz)
		carModel:SetAttribute("Speed", car.Speed)
		carModel:SetAttribute("LaneX", cPos.X)
		carModel:SetAttribute("BaseY", cPos.Y)
		carModel:SetAttribute("MinZ", -235)
		carModel:SetAttribute("MaxZ", 235)

		local body = BuildUtils.createPart({
			Name = "Body",
			Size = Vector3.new(5.2, 2.0, 11.4),
			Position = cPos + Vector3.new(0, 1.4, 0),
			Color = car.Color,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = carModel,
		})
		carModel.PrimaryPart = body

		BuildUtils.createPart({
			Name = "Cabin",
			Size = Vector3.new(4.6, 1.6, 6.2),
			Position = cPos + Vector3.new(0, 3.2, -dz * 0.6),
			Color = car.Color,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = carModel,
		})
		BuildUtils.createPart({
			Name = "RoofSnow",
			Size = Vector3.new(4.3, 0.22, 5.8),
			Position = cPos + Vector3.new(0, 4.11, -dz * 0.6),
			Color = Color3.fromRGB(208, 218, 232),
			Material = Enum.Material.Snow,
			CanCollide = false,
			CastShadow = false,
			Parent = carModel,
		})
		for _, xWheel in { -2.4, 2.4 } do
			for _, zWheel in { -3.5, 3.5 } do
				BuildUtils.createCylinder({
					Name = "Wheel",
					Size = Vector3.new(0.65, 1.9, 1.9),
					Position = cPos + Vector3.new(xWheel, 0.95, zWheel),
					Color = Color3.fromRGB(26, 28, 32),
					Material = Enum.Material.Rubber,
					CanCollide = false,
					Parent = carModel,
				})
			end
			-- Headlights (front = +dz) and Taillights (rear = -dz)
			BuildUtils.createPart({
				Name = "Headlight",
				Size = Vector3.new(0.85, 0.45, 0.14),
				Position = cPos + Vector3.new(xWheel * 0.72, 1.55, dz * 5.75),
				Color = Color3.fromRGB(255, 244, 210),
				Material = Enum.Material.Neon,
				CanCollide = false,
				CastShadow = false,
				Parent = carModel,
			})
			BuildUtils.createPart({
				Name = "Taillight",
				Size = Vector3.new(0.85, 0.45, 0.14),
				Position = cPos + Vector3.new(xWheel * 0.72, 1.55, -dz * 5.75),
				Color = Color3.fromRGB(255, 48, 42),
				Material = Enum.Material.Neon,
				CanCollide = false,
				CastShadow = false,
				Parent = carModel,
			})
		end

		carModel.Parent = trafficFolder
	end

	-- Roadside Tire Shop Pavilion ("ШИНОМОНТАЖ 24") across the highway
	local tireShopPos = Vector3.new(-126, 0, -34)
	BuildUtils.createPart({
		Name = "TireShopBody",
		Size = Vector3.new(12, 8.2, 16),
		Position = tireShopPos + Vector3.new(0, 4.1, 0),
		Color = Color3.fromRGB(58, 72, 92),
		Material = Enum.Material.Metal,
		Parent = bgFolder,
	})
	BuildUtils.createPart({
		Name = "TireShopRoof",
		Size = Vector3.new(13.2, 0.6, 17.2),
		Position = tireShopPos + Vector3.new(0, 8.5, 0),
		Color = Color3.fromRGB(42, 46, 52),
		Material = Enum.Material.Metal,
		Parent = bgFolder,
	})
	BuildUtils.createPart({
		Name = "TireShopRoofSnow",
		Size = Vector3.new(12.8, 0.45, 16.8),
		Position = tireShopPos + Vector3.new(0, 9.025, 0),
		Color = Color3.fromRGB(208, 218, 232),
		Material = Enum.Material.Snow,
		CanCollide = false,
		CastShadow = false,
		Parent = bgFolder,
	})
	local tireSign = BuildUtils.createPart({
		Name = "TireShopSign",
		Size = Vector3.new(0.24, 2.0, 12.6),
		Position = tireShopPos + Vector3.new(6.18, 6.8, 0),
		Color = Color3.fromRGB(242, 188, 42),
		Material = Enum.Material.SmoothPlastic,
		Parent = bgFolder,
	})
	BuildUtils.attachSignGui(
		tireSign,
		Enum.NormalId.Right,
		"ШИНОМОНТАЖ 24 · БАЛАНСИРОВКА",
		Color3.fromRGB(242, 188, 42),
		Color3.fromRGB(22, 26, 36),
		Color3.fromRGB(28, 62, 118),
		Vector2.new(560, 96)
	)

	-- Russian Bus Stop Pavilion ("ОСТАНОВКА: ГСК АВТОЛЮБИТЕЛЬ") outside KPP
	local busPos = Vector3.new(-86.0, 0, -28)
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
		CastShadow = false,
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

	-- Diverse Russian winter skyline: 5-story brick Khrushchevkas, 9-12 story panel houses, and 15-17 story towers
	local litColors = {
		Color3.fromRGB(255, 218, 128), -- Warm apartment yellow
		Color3.fromRGB(255, 192, 104), -- Cozy amber lamp
		Color3.fromRGB(252, 242, 218), -- Warm white kitchen
		Color3.fromRGB(168, 218, 252), -- TV screen glow
		Color3.fromRGB(255, 174, 202), -- Holiday tree/garland window
		Color3.fromRGB(154, 244, 198), -- Festive green-cyan garland
	}

	type BuildingSpec = {
		Name: string,
		Kind: "khrushchevka" | "panel" | "tower",
		Center: Vector3,
		RotationY: number,
		Width: number,
		Depth: number,
		Floors: number,
		WallColor: Color3,
		AccentColor: Color3,
		ShopText: string?,
		Seed: number,
	}

	local function buildArchitecturalHouse(spec: BuildingSpec)
		local name = spec.Name
		local baseCF = CFrame.new(spec.Center) * CFrame.Angles(0, spec.RotationY, 0)
		local floorHeight = if spec.Kind == "khrushchevka" then 6.4 elseif spec.Kind == "tower" then 6.8 else 7.0
		local totalHeight = spec.Floors * floorHeight
		local isBrick = (spec.Kind == "khrushchevka")
		local wallMat = if isBrick then Enum.Material.Brick else Enum.Material.Concrete

		-- Main structural mass
		BuildUtils.createPart({
			Name = name .. "_Body",
			Size = Vector3.new(spec.Width, totalHeight, spec.Depth),
			CFrame = baseCF * CFrame.new(0, totalHeight / 2, 0),
			Color = spec.WallColor,
			Material = wallMat,
			Parent = bgFolder,
		})

		-- Foundation plinth protruding cleanly around base
		BuildUtils.createPart({
			Name = name .. "_Plinth",
			Size = Vector3.new(spec.Width + 0.9, 3.0, spec.Depth + 0.9),
			CFrame = baseCF * CFrame.new(0, 1.5, 0),
			Color = Color3.fromRGB(84, 86, 92),
			Material = Enum.Material.Concrete,
			Parent = bgFolder,
		})

		-- Kind-specific vertical / horizontal facade trim & roof silhouettes
		if spec.Kind == "khrushchevka" then
			-- Brick cornice band & pitched snowy gable roof with brick chimneys
			BuildUtils.createPart({
				Name = name .. "_Cornice",
				Size = Vector3.new(spec.Width + 0.8, 0.7, spec.Depth + 0.8),
				CFrame = baseCF * CFrame.new(0, totalHeight + 0.35, 0),
				Color = spec.AccentColor,
				Material = Enum.Material.Concrete,
				Parent = bgFolder,
			})

			local pitchAngle = math.rad(22)
			local halfSpan = spec.Depth / 2 + 1.1
			local slopeWidth = halfSpan / math.cos(pitchAngle) + 0.6
			local ridgeRise = math.tan(pitchAngle) * halfSpan
			local roofBaseY = totalHeight + 0.7

			-- Solid triangular/stepped gable attic fill under eaves
			for stepIdx = 1, 3 do
				local frac = stepIdx / 3
				local stepW = spec.Depth * (1 - (stepIdx - 0.5) * 0.28)
				local stepY = roofBaseY + (frac - 0.5) * (ridgeRise * 0.78)
				BuildUtils.createPart({
					Name = name .. "_AtticStep",
					Size = Vector3.new(spec.Width - 0.4, ridgeRise * 0.3, math.max(2, stepW)),
					CFrame = baseCF * CFrame.new(0, stepY, 0),
					Color = spec.WallColor:Lerp(Color3.new(0, 0, 0), 0.12),
					Material = Enum.Material.Brick,
					Parent = bgFolder,
				})
			end

			for _, zSign in { -1, 1 } do
				local midZ = zSign * (halfSpan * 0.5)
				local midY = roofBaseY + ridgeRise * 0.5
				local roofTilt = CFrame.Angles(-zSign * pitchAngle, 0, 0)
				BuildUtils.createPart({
					Name = name .. "_PitchedRoof",
					Size = Vector3.new(spec.Width + 2.0, 0.45, slopeWidth),
					CFrame = baseCF * CFrame.new(0, midY, midZ) * roofTilt,
					Color = Color3.fromRGB(58, 62, 70),
					Material = Enum.Material.Slate,
					Parent = bgFolder,
				})
				BuildUtils.createPart({
					Name = name .. "_PitchedSnow",
					Size = Vector3.new(spec.Width + 1.6, 0.42, slopeWidth - 0.3),
					CFrame = baseCF * CFrame.new(0, midY, midZ) * roofTilt * CFrame.new(0, 0.44, 0),
					Color = Color3.fromRGB(204, 214, 228),
					Material = Enum.Material.Snow,
					CanCollide = false,
					CastShadow = false,
					Parent = bgFolder,
				})
			end

			-- Twin brick chimneys with snow caps
			for _, xSign in { -1, 1 } do
				local cx = xSign * (spec.Width * 0.26)
				local cy = roofBaseY + ridgeRise + 1.4
				BuildUtils.createPart({
					Name = name .. "_Chimney",
					Size = Vector3.new(2.2, 4.2, 2.2),
					CFrame = baseCF * CFrame.new(cx, cy, 0),
					Color = Color3.fromRGB(116, 68, 58),
					Material = Enum.Material.Brick,
					Parent = bgFolder,
				})
				BuildUtils.createPart({
					Name = name .. "_ChimneySnow",
					Size = Vector3.new(2.3, 0.4, 2.3),
					CFrame = baseCF * CFrame.new(cx, cy + 2.3, 0),
					Color = Color3.fromRGB(204, 214, 228),
					Material = Enum.Material.Snow,
					CanCollide = false,
					CastShadow = false,
					Parent = bgFolder,
				})
			end
		elseif spec.Kind == "panel" then
			-- Horizontal inter-floor relief stripes every 3 floors
			for seamFloor = 3, spec.Floors - 1, 3 do
				BuildUtils.createPart({
					Name = name .. "_Seam",
					Size = Vector3.new(spec.Width + 0.3, 0.32, spec.Depth + 0.3),
					CFrame = baseCF * CFrame.new(0, seamFloor * floorHeight, 0),
					Color = spec.AccentColor,
					Material = Enum.Material.Concrete,
					Parent = bgFolder,
				})
			end

			-- Vertical frosted staircase tower glass strips (characteristic Soviet подъезд bay)
			for _, xFrac in { -0.26, 0.26 } do
				local stairX = spec.Width * xFrac
				for _, zSign in { -1, 1 } do
					BuildUtils.createPart({
						Name = name .. "_StairBayFrame",
						Size = Vector3.new(2.6, totalHeight - 5.0, 0.18),
						CFrame = baseCF * CFrame.new(stairX, totalHeight / 2 + 1.5, zSign * (spec.Depth / 2 + 0.25)),
						Color = spec.AccentColor:Lerp(Color3.fromRGB(52, 58, 66), 0.45),
						Material = Enum.Material.Metal,
						CastShadow = false,
						Parent = bgFolder,
					})
					BuildUtils.createPart({
						Name = name .. "_StairBayGlass",
						Size = Vector3.new(1.5, totalHeight - 6.0, 0.1),
						CFrame = baseCF * CFrame.new(stairX, totalHeight / 2 + 1.5, zSign * (spec.Depth / 2 + 0.39)),
						Color = Color3.fromRGB(214, 226, 240),
						Material = Enum.Material.Neon,
						CastShadow = false,
						Parent = bgFolder,
					})
				end
			end

			-- Flat roof parapet + snow layer cleanly stacked with zero overlap
			BuildUtils.createPart({
				Name = name .. "_RoofTrim",
				Size = Vector3.new(spec.Width + 1.0, 1.4, spec.Depth + 1.0),
				CFrame = baseCF * CFrame.new(0, totalHeight + 0.7, 0),
				Color = spec.AccentColor,
				Material = Enum.Material.Concrete,
				Parent = bgFolder,
			})
			BuildUtils.createPart({
				Name = name .. "_RoofSnow",
				Size = Vector3.new(spec.Width + 0.4, 0.65, spec.Depth + 0.4),
				CFrame = baseCF * CFrame.new(0, totalHeight + 1.725, 0),
				Color = Color3.fromRGB(204, 214, 228),
				Material = Enum.Material.Snow,
				CanCollide = false,
				CastShadow = false,
				Parent = bgFolder,
			})
			BuildUtils.createPart({
				Name = name .. "_RoofMachineBox",
				Size = Vector3.new(9.5, 5.2, 8.5),
				CFrame = baseCF * CFrame.new(-spec.Width * 0.16, totalHeight + 4.65, 0),
				Color = Color3.fromRGB(128, 132, 138),
				Material = Enum.Material.Concrete,
				Parent = bgFolder,
			})
			BuildUtils.createPart({
				Name = name .. "_AntennaMast",
				Size = Vector3.new(0.35, 11.5, 0.35),
				CFrame = baseCF * CFrame.new(spec.Width * 0.28, totalHeight + 7.8, 0),
				Color = Color3.fromRGB(186, 62, 56),
				Material = Enum.Material.Metal,
				Parent = bgFolder,
			})
			BuildUtils.createPart({
				Name = name .. "_AntennaBeacon",
				Size = Vector3.new(0.6, 0.6, 0.6),
				CFrame = baseCF * CFrame.new(spec.Width * 0.28, totalHeight + 13.85, 0),
				Color = Color3.fromRGB(255, 65, 55),
				Material = Enum.Material.Neon,
				CastShadow = false,
				Parent = bgFolder,
			})
		else
			-- "tower": bold architectural 4-corner pilasters, center spine, stepped crown + LED ring + beacons
			for _, xSign in { -1, 1 } do
				for _, zSign in { -1, 1 } do
					BuildUtils.createPart({
						Name = name .. "_CornerPilaster",
						Size = Vector3.new(3.2, totalHeight - 3.0, 4.6),
						CFrame = baseCF * CFrame.new(
							xSign * (spec.Width / 2 - 1.2),
							totalHeight / 2 + 1.5,
							zSign * (spec.Depth / 2 - 1.9)
						),
						Color = spec.AccentColor,
						Material = Enum.Material.Concrete,
						Parent = bgFolder,
					})
				end
			end
			BuildUtils.createPart({
				Name = name .. "_CenterSpine",
				Size = Vector3.new(6.8, totalHeight - 3.0, spec.Depth + 0.6),
				CFrame = baseCF * CFrame.new(0, totalHeight / 2 + 1.5, 0),
				Color = spec.AccentColor:Lerp(Color3.fromRGB(240, 244, 248), 0.22),
				Material = Enum.Material.Concrete,
				Parent = bgFolder,
			})

			-- Stepped high-rise crown with subtle warm contour LED ring
			BuildUtils.createPart({
				Name = name .. "_CrownLower",
				Size = Vector3.new(spec.Width + 1.2, 2.2, spec.Depth + 1.2),
				CFrame = baseCF * CFrame.new(0, totalHeight + 1.1, 0),
				Color = spec.AccentColor,
				Material = Enum.Material.Concrete,
				Parent = bgFolder,
			})
			BuildUtils.createPart({
				Name = name .. "_CrownLED",
				Size = Vector3.new(spec.Width + 1.35, 0.42, spec.Depth + 1.35),
				CFrame = baseCF * CFrame.new(0, totalHeight + 2.41, 0),
				Color = Color3.fromRGB(255, 214, 148),
				Material = Enum.Material.Neon,
				CastShadow = false,
				Parent = bgFolder,
			})
			BuildUtils.createPart({
				Name = name .. "_CrownUpper",
				Size = Vector3.new(spec.Width * 0.74, 4.4, spec.Depth * 0.74),
				CFrame = baseCF * CFrame.new(0, totalHeight + 4.82, 0),
				Color = spec.WallColor:Lerp(spec.AccentColor, 0.4),
				Material = Enum.Material.Concrete,
				Parent = bgFolder,
			})
			BuildUtils.createPart({
				Name = name .. "_CrownSnow",
				Size = Vector3.new(spec.Width * 0.72, 0.55, spec.Depth * 0.72),
				CFrame = baseCF * CFrame.new(0, totalHeight + 7.295, 0),
				Color = Color3.fromRGB(204, 214, 228),
				Material = Enum.Material.Snow,
				CanCollide = false,
				CastShadow = false,
				Parent = bgFolder,
			})
			for _, xSign in { -1, 1 } do
				BuildUtils.createPart({
					Name = name .. "_Spire",
					Size = Vector3.new(0.4, 9.0, 0.4),
					CFrame = baseCF * CFrame.new(xSign * (spec.Width * 0.25), totalHeight + 11.7, 0),
					Color = Color3.fromRGB(186, 62, 56),
					Material = Enum.Material.Metal,
					Parent = bgFolder,
				})
				BuildUtils.createPart({
					Name = name .. "_Beacon",
					Size = Vector3.new(0.7, 0.7, 0.7),
					CFrame = baseCF * CFrame.new(xSign * (spec.Width * 0.25), totalHeight + 16.55, 0),
					Color = Color3.fromRGB(255, 58, 52),
					Material = Enum.Material.Neon,
					CastShadow = false,
					Parent = bgFolder,
				})
			end
		end

		-- Ground floor entrance porch lights or neighborhood commercial shop signs
		if spec.ShopText then
			local canopy = BuildUtils.createPart({
				Name = name .. "_ShopCanopy",
				Size = Vector3.new(math.min(34, spec.Width * 0.54), 1.15, 2.0),
				CFrame = baseCF * CFrame.new(0, 5.95, spec.Depth / 2 + 1.45),
				Color = spec.AccentColor:Lerp(Color3.fromRGB(28, 56, 108), 0.65),
				Material = Enum.Material.Metal,
				Parent = bgFolder,
			})
			BuildUtils.attachSignGui(
				canopy,
				Enum.NormalId.Back,
				spec.ShopText,
				Color3.fromRGB(28, 58, 114),
				Color3.fromRGB(246, 248, 252),
				Color3.fromRGB(240, 192, 52),
				Vector2.new(640, 96)
			)
		else
			-- Cozy lit Soviet entrance porch canopy (подъезд)
			BuildUtils.createPart({
				Name = name .. "_PorchCanopy",
				Size = Vector3.new(5.6, 0.4, 2.0),
				CFrame = baseCF * CFrame.new(0, 5.4, spec.Depth / 2 + 1.45),
				Color = Color3.fromRGB(64, 68, 76),
				Material = Enum.Material.Metal,
				CastShadow = false,
				Parent = bgFolder,
			})
			BuildUtils.createPart({
				Name = name .. "_PorchBulb",
				Size = Vector3.new(1.4, 0.35, 0.6),
				CFrame = baseCF * CFrame.new(0, 5.02, spec.Depth / 2 + 1.55),
				Color = Color3.fromRGB(255, 224, 152),
				Material = Enum.Material.Neon,
				CastShadow = false,
				Parent = bgFolder,
			})
		end

		-- Diverse front & back window grids with unique per-building lighting, frames, loggias, and balconies
		local spacing = if spec.Kind == "khrushchevka" then 5.6 elseif spec.Kind == "tower" then 6.2 else 6.6
		local cols = math.max(3, math.floor((spec.Width - 6) / spacing))
		local xStart = -spec.Width / 2 + 4.4
		local xStep = (spec.Width - 8.8) / math.max(1, cols - 1)

		for _, zSign in { -1, 1 } do
			for floorIdx = 1, spec.Floors do
				for colIdx = 1, cols do
					local xOff = xStart + (colIdx - 1) * xStep
					-- Skip windows covered by the panel staircase glass towers or tower center spine
					local blockedByStair = (spec.Kind == "panel")
						and (math.abs(math.abs(xOff) - spec.Width * 0.26) < 2.1)
					local blockedBySpine = (spec.Kind == "tower")
						and (math.abs(xOff) < 4.4 or math.abs(xOff) > (spec.Width / 2 - 4.8))
					if blockedByStair or blockedBySpine then
						continue
					end

					local yPos = (floorIdx - 0.5) * floorHeight + 0.45
					local cellHash = spec.Seed * 37
						+ floorIdx * 17
						+ colIdx * 29
						+ (if zSign > 0 then 5 else 19)

					-- Vary lighting density & mood uniquely per building and floor
					local litChance = (cellHash % 10)
					local isLit = (litChance ~= 0) and (litChance ~= 3) and (litChance ~= 7)
					local winColor = if isLit
						then litColors[(cellHash % #litColors) + 1]
						else Color3.fromRGB(28, 36, 48)

					local winW = if (spec.Kind ~= "khrushchevka" and colIdx % 2 == 0) then 3.6 else 2.5
					local winH = if spec.Kind == "tower" then 3.6 else 3.2
					local faceZ = zSign * (spec.Depth / 2)

					-- Frame proudly recessed behind glazing (zero Z-fighting!)
					BuildUtils.createPart({
						Name = "WinFrame",
						Size = Vector3.new(winW + 0.45, winH + 0.45, 0.12),
						CFrame = baseCF * CFrame.new(xOff, yPos, faceZ + zSign * 0.06),
						Color = Color3.fromRGB(224, 228, 234),
						Material = Enum.Material.SmoothPlastic,
						CastShadow = false,
						Parent = bgFolder,
					})
					BuildUtils.createPart({
						Name = "Win",
						Size = Vector3.new(winW, winH, 0.1),
						CFrame = baseCF * CFrame.new(xOff, yPos, faceZ + zSign * 0.17),
						Color = winColor,
						Material = if isLit then Enum.Material.Neon else Enum.Material.Glass,
						CastShadow = false,
						Parent = bgFolder,
					})

					-- Glazed loggias or open steel-railed balconies cleanly BELOW window sills
					local hasBalcony = floorIdx >= 2
						and ((spec.Kind == "panel" and (colIdx + spec.Seed) % 3 == 1)
							or (spec.Kind == "khrushchevka" and (colIdx + floorIdx) % 4 == 2)
							or (spec.Kind == "tower" and (colIdx % 2 == 1) and (floorIdx % 2 == 0)))
					if hasBalcony then
						BuildUtils.createPart({
							Name = "Balcony",
							Size = Vector3.new(winW + 1.0, 1.55, 1.5),
							CFrame = baseCF * CFrame.new(xOff, yPos - winH / 2 - 0.92, faceZ + zSign * 0.78),
							Color = spec.AccentColor:Lerp(Color3.fromRGB(218, 222, 228), 0.35),
							Material = Enum.Material.Concrete,
							CastShadow = false,
							Parent = bgFolder,
						})
					end
				end
			end
		end

		-- End-wall windows (-X and +X gables/sides) so no building shows blank dead slabs
		local endCols = math.max(2, math.floor((spec.Depth - 4) / 7.5))
		for _, xSign in { -1, 1 } do
			for floorIdx = 2, spec.Floors do
				for endCol = 1, endCols do
					local zOff = -spec.Depth / 2 + 4.5 + (endCol - 1) * ((spec.Depth - 9) / math.max(1, endCols - 1))
					if spec.Kind == "tower" and math.abs(zOff) > (spec.Depth / 2 - 5.6) then
						continue
					end
					local yPos = (floorIdx - 0.5) * floorHeight + 0.45
					local endHash = spec.Seed * 43 + floorIdx * 19 + endCol * 23 + (if xSign > 0 then 7 else 13)
					local isLit = (endHash % 5 ~= 0) and (endHash % 8 ~= 0)
					local winColor = if isLit
						then litColors[(endHash % #litColors) + 1]
						else Color3.fromRGB(28, 36, 48)
					local faceX = xSign * (spec.Width / 2)

					BuildUtils.createPart({
						Name = "EndWinFrame",
						Size = Vector3.new(0.12, 3.0, 2.3),
						CFrame = baseCF * CFrame.new(faceX + xSign * 0.06, yPos, zOff),
						Color = Color3.fromRGB(220, 224, 230),
						Material = Enum.Material.SmoothPlastic,
						CastShadow = false,
						Parent = bgFolder,
					})
					BuildUtils.createPart({
						Name = "EndWin",
						Size = Vector3.new(0.1, 2.6, 1.9),
						CFrame = baseCF * CFrame.new(faceX + xSign * 0.17, yPos, zOff),
						Color = winColor,
						Material = if isLit then Enum.Material.Neon else Enum.Material.Glass,
						CastShadow = false,
						Parent = bgFolder,
					})
				end
			end
		end
	end

	-- Diverse surrounding Russian neighborhood skyline placed WELL OUTSIDE all 3 cooperatives
	-- (Safe exclusion zone: X in [-135 .. +110], Z in [-215 .. +215] is 100% clear of background buildings!)
	local buildings: { BuildingSpec } = {
		-- Far North horizon (behind ГСК №2 «КРАСНЫЙ МОТОР», Z <= -265)
		{
			Name = "BrickNorth_West",
			Kind = "khrushchevka",
			Center = Vector3.new(-128, 0, -278),
			RotationY = math.rad(8),
			Width = 58,
			Depth = 20,
			Floors = 5,
			WallColor = Color3.fromRGB(142, 78, 66),
			AccentColor = Color3.fromRGB(204, 194, 178),
			ShopText = "ПЕКАРНЯ · ПРОДУКТЫ 24",
			Seed = 11,
		},
		{
			Name = "PanelNorth_MidWest",
			Kind = "panel",
			Center = Vector3.new(-52, 0, -288),
			RotationY = math.rad(2),
			Width = 72,
			Depth = 24,
			Floors = 12,
			WallColor = Color3.fromRGB(168, 184, 198),
			AccentColor = Color3.fromRGB(124, 146, 168),
			ShopText = "АВТОЗАПЧАСТИ · ШИНЫ 24",
			Seed = 17,
		},
		{
			Name = "TowerNorth_Center",
			Kind = "tower",
			Center = Vector3.new(26, 0, -296),
			RotationY = math.rad(-3),
			Width = 44,
			Depth = 36,
			Floors = 18,
			WallColor = Color3.fromRGB(190, 186, 178),
			AccentColor = Color3.fromRGB(58, 86, 122),
			ShopText = "БАНК · КОФЕ С СОБОЙ",
			Seed = 23,
		},
		{
			Name = "PanelNorth_East",
			Kind = "panel",
			Center = Vector3.new(106, 0, -282),
			RotationY = math.rad(-10),
			Width = 68,
			Depth = 24,
			Floors = 10,
			WallColor = Color3.fromRGB(186, 174, 154),
			AccentColor = Color3.fromRGB(148, 134, 114),
			ShopText = "МЕБЕЛЬ · ХОЗТОВАРЫ",
			Seed = 37,
		},
		{
			Name = "BrickNorth_FarEast",
			Kind = "khrushchevka",
			Center = Vector3.new(178, 0, -264),
			RotationY = math.rad(-22),
			Width = 54,
			Depth = 20,
			Floors = 5,
			WallColor = Color3.fromRGB(174, 150, 118),
			AccentColor = Color3.fromRGB(122, 108, 92),
			ShopText = nil,
			Seed = 41,
		},

		-- Far South horizon (behind ГСК №3 «ПОЛЯРНЫЙ», Z >= +265, facing inward)
		{
			Name = "PanelSouth_West",
			Kind = "panel",
			Center = Vector3.new(-124, 0, 278),
			RotationY = math.pi - math.rad(8),
			Width = 66,
			Depth = 24,
			Floors = 10,
			WallColor = Color3.fromRGB(162, 178, 170),
			AccentColor = Color3.fromRGB(122, 146, 136),
			ShopText = "АПТЕКА 24 · ОПТИКА",
			Seed = 53,
		},
		{
			Name = "BrickSouth_MidWest",
			Kind = "khrushchevka",
			Center = Vector3.new(-44, 0, 272),
			RotationY = math.pi + math.rad(3),
			Width = 60,
			Depth = 20,
			Floors = 5,
			WallColor = Color3.fromRGB(132, 74, 62),
			AccentColor = Color3.fromRGB(196, 188, 172),
			ShopText = "ПЕЛЬМЕННАЯ · КАФЕ",
			Seed = 67,
		},
		{
			Name = "TowerSouth_Center",
			Kind = "tower",
			Center = Vector3.new(36, 0, 294),
			RotationY = math.pi - math.rad(5),
			Width = 42,
			Depth = 34,
			Floors = 16,
			WallColor = Color3.fromRGB(182, 184, 190),
			AccentColor = Color3.fromRGB(124, 72, 62),
			ShopText = "СПОРТТОВАРЫ · ЛЫЖИ",
			Seed = 79,
		},
		{
			Name = "PanelSouth_East",
			Kind = "panel",
			Center = Vector3.new(114, 0, 282),
			RotationY = math.pi + math.rad(12),
			Width = 64,
			Depth = 24,
			Floors = 11,
			WallColor = Color3.fromRGB(178, 182, 194),
			AccentColor = Color3.fromRGB(132, 142, 162),
			ShopText = nil,
			Seed = 83,
		},
		{
			Name = "BrickSouth_FarEast",
			Kind = "khrushchevka",
			Center = Vector3.new(182, 0, 260),
			RotationY = math.pi + math.rad(22),
			Width = 54,
			Depth = 20,
			Floors = 5,
			WallColor = Color3.fromRGB(168, 144, 112),
			AccentColor = Color3.fromRGB(198, 190, 176),
			ShopText = nil,
			Seed = 89,
		},

		-- Far West horizon (well beyond the connecting highway X <= -185, facing East)
		{
			Name = "TowerWest_FarNorth",
			Kind = "tower",
			Center = Vector3.new(-202, 0, -186),
			RotationY = math.pi / 2 + math.rad(5),
			Width = 42,
			Depth = 34,
			Floors = 17,
			WallColor = Color3.fromRGB(176, 180, 188),
			AccentColor = Color3.fromRGB(116, 52, 56),
			ShopText = nil,
			Seed = 97,
		},
		{
			Name = "BrickWest_North",
			Kind = "khrushchevka",
			Center = Vector3.new(-192, 0, -104),
			RotationY = math.pi / 2 - math.rad(4),
			Width = 58,
			Depth = 20,
			Floors = 5,
			WallColor = Color3.fromRGB(152, 86, 70),
			AccentColor = Color3.fromRGB(204, 196, 182),
			ShopText = "АВТОМОЙКА · ДЕТЕЙЛИНГ",
			Seed = 103,
		},
		{
			Name = "PanelWest_Center",
			Kind = "panel",
			Center = Vector3.new(-196, 0, -16),
			RotationY = math.pi / 2,
			Width = 72,
			Depth = 24,
			Floors = 11,
			WallColor = Color3.fromRGB(168, 176, 186),
			AccentColor = Color3.fromRGB(128, 142, 162),
			ShopText = "ШИНОМОНТАЖ · МАСЛА",
			Seed = 109,
		},
		{
			Name = "TowerWest_South",
			Kind = "tower",
			Center = Vector3.new(-204, 0, 82),
			RotationY = math.pi / 2 - math.rad(6),
			Width = 40,
			Depth = 32,
			Floors = 15,
			WallColor = Color3.fromRGB(186, 182, 172),
			AccentColor = Color3.fromRGB(54, 96, 118),
			ShopText = nil,
			Seed = 119,
		},
		{
			Name = "PanelWest_FarSouth",
			Kind = "panel",
			Center = Vector3.new(-194, 0, 176),
			RotationY = math.pi / 2 + math.rad(8),
			Width = 66,
			Depth = 24,
			Floors = 9,
			WallColor = Color3.fromRGB(172, 162, 148),
			AccentColor = Color3.fromRGB(142, 132, 118),
			ShopText = "ПРОДУКТЫ · ЧАЙ И КОФЕ",
			Seed = 127,
		},

		-- Far East horizon (well behind all 3 cooperatives X >= +168, facing West)
		{
			Name = "PanelEast_FarNorth",
			Kind = "panel",
			Center = Vector3.new(178, 0, -168),
			RotationY = -math.pi / 2 - math.rad(6),
			Width = 68,
			Depth = 24,
			Floors = 12,
			WallColor = Color3.fromRGB(174, 186, 194),
			AccentColor = Color3.fromRGB(130, 148, 162),
			ShopText = nil,
			Seed = 131,
		},
		{
			Name = "BrickEast_North",
			Kind = "khrushchevka",
			Center = Vector3.new(172, 0, -78),
			RotationY = -math.pi / 2 - math.rad(4),
			Width = 58,
			Depth = 20,
			Floors = 5,
			WallColor = Color3.fromRGB(146, 82, 68),
			AccentColor = Color3.fromRGB(202, 194, 180),
			ShopText = nil,
			Seed = 139,
		},
		{
			Name = "TowerEast_Mid",
			Kind = "tower",
			Center = Vector3.new(186, 0, 8),
			RotationY = -math.pi / 2,
			Width = 44,
			Depth = 34,
			Floors = 18,
			WallColor = Color3.fromRGB(186, 190, 194),
			AccentColor = Color3.fromRGB(52, 98, 108),
			ShopText = nil,
			Seed = 151,
		},
		{
			Name = "PanelEast_South",
			Kind = "panel",
			Center = Vector3.new(176, 0, 96),
			RotationY = -math.pi / 2 + math.rad(6),
			Width = 66,
			Depth = 24,
			Floors = 10,
			WallColor = Color3.fromRGB(184, 178, 166),
			AccentColor = Color3.fromRGB(148, 140, 128),
			ShopText = nil,
			Seed = 163,
		},
		{
			Name = "TowerEast_FarSouth",
			Kind = "tower",
			Center = Vector3.new(188, 0, 182),
			RotationY = -math.pi / 2 + math.rad(10),
			Width = 40,
			Depth = 32,
			Floors = 14,
			WallColor = Color3.fromRGB(172, 180, 188),
			AccentColor = Color3.fromRGB(88, 66, 118),
			ShopText = nil,
			Seed = 173,
		},
	}

	for _, spec in buildings do
		buildArchitecturalHouse(spec)
	end

	-- Boiler plant hall (здание котельной) beside the tall striped ТЭЦ chimney (far NE)
	local boilerPos = Vector3.new(236, 0, -238)
	BuildUtils.createPart({
		Name = "BoilerPlant_Hall",
		Size = Vector3.new(28, 15, 18),
		Position = boilerPos + Vector3.new(0, 7.5, 0),
		Color = Color3.fromRGB(108, 72, 64),
		Material = Enum.Material.Brick,
		Parent = bgFolder,
	})
	BuildUtils.createPart({
		Name = "BoilerPlant_RoofSnow",
		Size = Vector3.new(28.6, 0.7, 18.6),
		Position = boilerPos + Vector3.new(0, 15.35, 0),
		Color = Color3.fromRGB(204, 214, 228),
		Material = Enum.Material.Snow,
		CanCollide = false,
		CastShadow = false,
		Parent = bgFolder,
	})
	for w = -9, 9, 6 do
		BuildUtils.createPart({
			Name = "BoilerPlant_Window",
			Size = Vector3.new(3.6, 5.2, 0.2),
			Position = boilerPos + Vector3.new(w, 8.2, 9.1),
			Color = Color3.fromRGB(255, 204, 118),
			Material = Enum.Material.Neon,
			CastShadow = false,
			Parent = bgFolder,
		})
	end

	-- Distant industrial boiler chimney (ТЭЦ / труба котельной) with rising winter steam
	local chimneyPos = boilerPos + Vector3.new(18, 0, 0)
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

	-- Distant landmark TV / Radio tower on far SE horizon with glowing red aviation beacons
	local tvPos = Vector3.new(252, 0, 265)
	for tier = 1, 4 do
		local tierH = 34
		local tierR = 4.4 - (tier - 1) * 0.85
		BuildUtils.createVerticalCylinder(
			string.format("TvTowerSeg_%d", tier),
			tierR,
			tierH,
			tvPos + Vector3.new(0, (tier - 0.5) * tierH, 0),
			if tier % 2 == 1 then Color3.fromRGB(218, 222, 228) else Color3.fromRGB(194, 52, 46),
			Enum.Material.Metal,
			bgFolder
		)
	end
	BuildUtils.createPart({
		Name = "TvTowerDeck",
		Size = Vector3.new(14, 4.5, 14),
		Position = tvPos + Vector3.new(0, 96, 0),
		Color = Color3.fromRGB(58, 72, 94),
		Material = Enum.Material.Metal,
		Parent = bgFolder,
	})
	BuildUtils.createPart({
		Name = "TvTowerBeacon",
		Size = Vector3.new(2.2, 2.2, 2.2),
		Position = tvPos + Vector3.new(0, 138, 0),
		Color = Color3.fromRGB(255, 42, 42),
		Material = Enum.Material.Neon,
		CastShadow = false,
		Parent = bgFolder,
	})
end

return CityAndNatureBuilder
