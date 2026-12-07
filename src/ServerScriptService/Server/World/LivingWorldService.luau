--!strict
--[[
	LivingWorldService: Brings the 3-cooperative Russian ГСК world to life:
	- Smooth animated highway traffic along the connecting road (OuterCityRoad)
	- Proximity-animated KPP barrier arms at all 3 cooperative entrances
	- Live 3D Server Leaderboard ("ТОП КОЛЛЕКЦИОНЕРОВ ГСК") with 3D top-plate showcase
	- Interactive MREO / GIBDD bonus kiosk along the connecting road
	- Classic Russian garage overpass ramp (эстакада) with car & community notice board
	- Owner's personal 3D showcase car parked at their garage with their best 3D plate
]]

local InsertService = game:GetService("InsertService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared", 10) :: Folder
local PlatesFolder = Shared:WaitForChild("Plates", 10) :: Folder
local TypesFolder = Shared:WaitForChild("Types", 10) :: Folder

local PlateModelBuilder = require(PlatesFolder:WaitForChild("PlateModelBuilder", 10) :: ModuleScript)
local GameTypes = require(TypesFolder:WaitForChild("GameTypes", 10) :: ModuleScript)

local BuildUtils = require(script.Parent.BuildUtils)
local ServicesFolder = script.Parent.Parent:WaitForChild("Services", 10) :: Folder
local EconomyService = require(ServicesFolder:WaitForChild("EconomyService", 10) :: ModuleScript)
local GarageOwnershipService = require(ServicesFolder:WaitForChild("GarageOwnershipService", 10) :: ModuleScript)
local PlayerDataService = require(ServicesFolder:WaitForChild("PlayerDataService", 10) :: ModuleScript)

type PlateRecord = GameTypes.PlateRecord

local MREO_COOLDOWN_SECONDS = 300
local MREO_BASE_REWARD = 6000
local MREO_RARE_REWARD = 12000
local OWNER_CAR_ASSET_ID = 109408061204264 -- 2024 BMW X3 M40i
local TARGET_CAR_LENGTH = 11.6

local RARITY_RANK: { [string]: number } = {
	Common = 1,
	Uncommon = 2,
	Rare = 3,
	Epic = 4,
	Legendary = 5,
	Mythic = 6,
}

local LivingWorldService = {}

local started = false
local heartbeatConn: RBXScriptConnection? = nil
local mreoLastClaim: { [number]: number } = {}
local ownerCarsByGarage: { [Model]: Model } = {}
local lastCarPlateKeyByGarage: { [Model]: string } = {}
local bmwTemplate: Model? = nil
local bmwLoadAttempted = false
local bmwLoadSucceeded = false

-- Leaderboard refs
local leaderboardListLabel: TextLabel? = nil
local leaderboardShowcaseAnchor: BasePart? = nil
local leaderboardShowcasePlate: Model? = nil
local lastLeaderboardTopPlateKey = ""

local function getBestPlate(plates: { PlateRecord }): PlateRecord?
	local best: PlateRecord? = nil
	local bestScore = -1
	for _, p in plates do
		local rank = RARITY_RANK[p.rarity] or 1
		local score = rank * 1000000 + (p.sellPrice or 0)
		if score > bestScore then
			bestScore = score
			best = p
		end
	end
	return best
end

local function formatRubles(n: number): string
	local rounded = math.floor(n)
	local str = tostring(math.abs(rounded))
	local formatted = string.reverse(str):gsub("(%d%d%d)", "%1 ")
	formatted = string.reverse(formatted):gsub("^%s+", "")
	return `{formatted} ₽`
end

--- Builds the 3D Server Leaderboard stand ("ТОП КОЛЛЕКЦИОНЕРОВ ГСК") on the clear north sidewalk at X = -32 (between boxes 45 and 46).
local function buildLeaderboardStand(parent: Instance)
	local folder = BuildUtils.getOrCreateFolder(parent, "ServerLeaderboardStand")
	local basePos = Vector3.new(-32, 0.15, -16.8)

	-- Steel support legs
	for _, xOff in { -4.4, 4.4 } do
		BuildUtils.createVerticalCylinder(
			"LeaderboardPost",
			0.24,
			9.0,
			basePos + Vector3.new(xOff, 4.5, 0),
			Color3.fromRGB(46, 52, 62),
			Enum.Material.Metal,
			folder
		)
	end

	-- Main dark metal board facing +Z toward the central street
	local board = BuildUtils.createPart({
		Name = "LeaderboardBoard",
		Size = Vector3.new(9.6, 5.8, 0.35),
		Position = basePos + Vector3.new(0, 5.8, 0),
		Color = Color3.fromRGB(22, 28, 38),
		Material = Enum.Material.Metal,
		Parent = folder,
	})

	-- Gold top showcase header beam for the server's best 3D plate
	BuildUtils.createPart({
		Name = "LeaderboardHeaderBeam",
		Size = Vector3.new(10.0, 0.45, 0.55),
		Position = basePos + Vector3.new(0, 8.9, 0),
		Color = Color3.fromRGB(224, 174, 46),
		Material = Enum.Material.Metal,
		Parent = folder,
	})

	leaderboardShowcaseAnchor = BuildUtils.createPart({
		Name = "TopPlateShowcaseAnchor",
		Size = Vector3.new(0.2, 0.2, 0.2),
		CFrame = CFrame.new(basePos + Vector3.new(0, 9.85, 0.25)) * CFrame.Angles(0, math.pi, 0),
		Transparency = 1,
		CanCollide = false,
		CastShadow = false,
		Parent = folder,
	})

	local gui = Instance.new("SurfaceGui")
	gui.Name = "LeaderboardGui"
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(640, 380)
	gui.LightInfluence = 0.2
	gui.Parent = board

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(18, 24, 34)
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -24, 0, 56)
	title.Position = UDim2.fromOffset(12, 10)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.Text = "ТОП КОЛЛЕКЦИОНЕРОВ ГСК"
	title.TextColor3 = Color3.fromRGB(245, 190, 48)
	title.TextSize = 30
	title.Parent = bg

	local body = Instance.new("TextLabel")
	body.Name = "Entries"
	body.Size = UDim2.new(1, -36, 1, -82)
	body.Position = UDim2.fromOffset(18, 72)
	body.BackgroundTransparency = 1
	body.Font = Enum.Font.GothamMedium
	body.TextColor3 = Color3.fromRGB(238, 244, 252)
	body.TextSize = 23
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.TextWrapped = true
	body.Text = "Загрузка рейтинга кооператива..."
	body.Parent = bg
	leaderboardListLabel = body
end

--- Builds the humorous Russian ГСК community notice board on the clear central south sidewalk.
local function buildCommunityNoticeBoard(parent: Instance)
	local folder = BuildUtils.getOrCreateFolder(parent, "CommunityNoticeBoard")
	local basePos = Vector3.new(0, 0.15, 16.8)

	for _, xOff in { -3.6, 3.6 } do
		BuildUtils.createVerticalCylinder(
			"NoticePost",
			0.18,
			6.8,
			basePos + Vector3.new(xOff, 3.4, 0),
			Color3.fromRGB(58, 62, 68),
			Enum.Material.Metal,
			folder
		)
	end

	local board = BuildUtils.createPart({
		Name = "NoticeBoardPanel",
		Size = Vector3.new(7.8, 4.2, 0.28),
		Position = basePos + Vector3.new(0, 4.6, 0),
		Color = Color3.fromRGB(118, 86, 54),
		Material = Enum.Material.Wood,
		Parent = folder,
	})

	-- Little snowy roof canopy over the notice board
	BuildUtils.createPart({
		Name = "NoticeRoof",
		Size = Vector3.new(8.4, 0.24, 1.3),
		CFrame = CFrame.new(basePos + Vector3.new(0, 6.95, 0)) * CFrame.Angles(math.rad(-10), 0, 0),
		Color = Color3.fromRGB(64, 72, 82),
		Material = Enum.Material.Metal,
		Parent = folder,
	})

	local gui = Instance.new("SurfaceGui")
	gui.Name = "NoticeGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(560, 310)
	gui.LightInfluence = 0.25
	gui.Parent = board

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(132, 98, 64)
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local header = Instance.new("TextLabel")
	header.Size = UDim2.new(1, 0, 0, 44)
	header.BackgroundColor3 = Color3.fromRGB(36, 58, 94)
	header.Font = Enum.Font.GothamBold
	header.Text = "ДОСКА ОБЪЯВЛЕНИЙ ГСК"
	header.TextColor3 = Color3.fromRGB(244, 247, 252)
	header.TextSize = 24
	header.BorderSizePixel = 0
	header.Parent = bg

	local notes = {
		{ Pos = UDim2.fromOffset(16, 58), Size = UDim2.fromOffset(252, 108), Col = Color3.fromRGB(252, 246, 208), Text = "КУПЛЮ А 777 АА 77\nДОРОГО! Звонить в бокс 47\nспросить Петровича." },
		{ Pos = UDim2.fromOffset(290, 58), Size = UDim2.fromOffset(252, 108), Col = Color3.fromRGB(236, 244, 252), Text = "ПРОДАМ ГАРАЖ В ГСК №2\nЯма сухая, буржуйка греет,\nполки на 125 номеров!" },
		{ Pos = UDim2.fromOffset(16, 182), Size = UDim2.fromOffset(252, 108), Col = Color3.fromRGB(240, 252, 232), Text = "МЕНЯЮ 3 БАНКИ ОГУРЦОВ\nиз подвала на красивую\nсерию АМР или ЕКХ." },
		{ Pos = UDim2.fromOffset(290, 182), Size = UDim2.fromOffset(252, 108), Col = Color3.fromRGB(254, 238, 236), Text = "ВНИМАНИЕ!\nОткрыта дорога в ГСК «КРАСНЫЙ\nМОТОР» и ГСК «ПОЛЯРНЫЙ»!" },
	}
	for idx, n in notes do
		local paper = Instance.new("TextLabel")
		paper.Name = `Note_{idx}`
		paper.Position = n.Pos
		paper.Size = n.Size
		paper.BackgroundColor3 = n.Col
		paper.BorderSizePixel = 0
		paper.Font = Enum.Font.GothamMedium
		paper.Text = n.Text
		paper.TextColor3 = Color3.fromRGB(26, 30, 38)
		paper.TextSize = 16
		paper.TextWrapped = true
		paper.Parent = bg
	end
end

--- Builds an interactive MREO / GIBDD registration kiosk along the connecting road between ГСК №1 and ГСК №2.
local function buildMreoKiosk(parent: Instance)
	local folder = BuildUtils.getOrCreateFolder(parent, "MreoStation")
	local pos = Vector3.new(-81.5, 0.15, -66)

	-- Blue-and-white Russian MREO pavilion facing the connecting road (-X)
	BuildUtils.createPart({
		Name = "MreoBody",
		Size = Vector3.new(8.5, 6.4, 11.0),
		Position = pos + Vector3.new(0, 3.2, 0),
		Color = Color3.fromRGB(232, 236, 242),
		Material = Enum.Material.Concrete,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "MreoBlueStripe",
		Size = Vector3.new(8.62, 1.35, 11.12),
		Position = pos + Vector3.new(0, 5.2, 0),
		Color = Color3.fromRGB(24, 72, 164),
		Material = Enum.Material.SmoothPlastic,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "MreoRoof",
		Size = Vector3.new(9.6, 0.45, 12.0),
		Position = pos + Vector3.new(-0.3, 6.62, 0),
		Color = Color3.fromRGB(48, 54, 64),
		Material = Enum.Material.Metal,
		Parent = folder,
	})

	local signBoard = BuildUtils.createPart({
		Name = "MreoSign",
		Size = Vector3.new(0.24, 1.45, 10.2),
		Position = pos + Vector3.new(-4.42, 5.4, 0),
		Color = Color3.fromRGB(20, 62, 148),
		Material = Enum.Material.Metal,
		Parent = folder,
	})
	BuildUtils.attachSignGui(
		signBoard,
		Enum.NormalId.Left,
		"МРЭО ГИБДД  ·  ПРЕМИЯ ЗА НОМЕРА",
		Color3.fromRGB(20, 62, 148),
		Color3.fromRGB(244, 247, 252),
		Color3.fromRGB(245, 190, 48),
		Vector2.new(540, 80)
	)

	-- Service window with ProximityPrompt
	local windowPart = BuildUtils.createPart({
		Name = "MreoServiceWindow",
		Size = Vector3.new(0.24, 2.2, 3.8),
		Position = pos + Vector3.new(-4.28, 3.1, 0),
		Color = Color3.fromRGB(168, 212, 248),
		Material = Enum.Material.Neon,
		CastShadow = false,
		Parent = folder,
	})

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MreoRewardPrompt"
	prompt.ActionText = "Получить премию МРЭО"
	prompt.ObjectText = "МРЭО ГИБДД (+6000–12000 ₽)"
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = windowPart

	prompt.Triggered:Connect(function(player: Player)
		local now = os.time()
		local last = mreoLastClaim[player.UserId] or 0
		local elapsed = now - last
		if elapsed < MREO_COOLDOWN_SECONDS then
			return
		end
		mreoLastClaim[player.UserId] = now

		local snap = PlayerDataService.getProfileSnapshot(player)
		local hasRare = false
		if snap and snap.plates then
			for _, p in snap.plates do
				if (RARITY_RANK[p.rarity] or 1) >= 3 then
					hasRare = true
					break
				end
			end
		end
		local reward = if hasRare then MREO_RARE_REWARD else MREO_BASE_REWARD
		EconomyService.addMoney(player, reward)
	end)
end

--- Builds a classic Russian metal garage inspection overpass (эстакада) with an old car on top.
local function buildGarageOverpass(parent: Instance, centerPos: Vector3, tag: string)
	local folder = BuildUtils.getOrCreateFolder(parent, "GarageOverpass_" .. tag)
	local steel = Color3.fromRGB(78, 86, 94)

	-- Two elevated parallel steel wheel tracks (Z-aligned) + sloped entry ramps
	for _, xOff in { -2.1, 2.1 } do
		BuildUtils.createPart({
			Name = "TrackTop",
			Size = Vector3.new(1.15, 0.24, 14.0),
			Position = centerPos + Vector3.new(xOff, 3.2, 0),
			Color = steel,
			Material = Enum.Material.Metal,
			Parent = folder,
		})
		BuildUtils.createPart({
			Name = "EntryRamp",
			Size = Vector3.new(1.15, 0.24, 9.2),
			CFrame = CFrame.new(centerPos + Vector3.new(xOff, 1.6, 11.2)) * CFrame.Angles(math.rad(-20.5), 0, 0),
			Color = steel,
			Material = Enum.Material.Metal,
			Parent = folder,
		})
		for _, zPost in { -6.2, 0, 6.2 } do
			BuildUtils.createPart({
				Name = "OverpassLeg",
				Size = Vector3.new(0.42, 3.2, 0.42),
				Position = centerPos + Vector3.new(xOff, 1.6, zPost),
				Color = Color3.fromRGB(56, 62, 68),
				Material = Enum.Material.Metal,
				Parent = folder,
			})
		end
	end

	-- Classic Soviet compact car parked on top of the overpass
	local carBase = centerPos + Vector3.new(0, 3.32, -0.5)
	local carCol = Color3.fromRGB(64, 118, 92)
	BuildUtils.createPart({
		Name = "OverpassCarBody",
		Size = Vector3.new(5.0, 1.85, 10.6),
		Position = carBase + Vector3.new(0, 1.35, 0),
		Color = carCol,
		Material = Enum.Material.SmoothPlastic,
		Parent = folder,
	})
	BuildUtils.createPart({
		Name = "OverpassCarCabin",
		Size = Vector3.new(4.4, 1.5, 5.4),
		Position = carBase + Vector3.new(0, 3.0, -0.3),
		Color = carCol,
		Material = Enum.Material.SmoothPlastic,
		Parent = folder,
	})
	for _, xW in { -2.2, 2.2 } do
		for _, zW in { -3.2, 3.2 } do
			BuildUtils.createCylinder({
				Name = "OverpassCarWheel",
				Size = Vector3.new(0.6, 1.75, 1.75),
				Position = carBase + Vector3.new(xW, 0.88, zW),
				Color = Color3.fromRGB(28, 30, 34),
				Material = Enum.Material.Rubber,
				Parent = folder,
			})
		end
	end
end

--- Builds roadside directional signs along the connecting highway (clear of lamp poles at Z = ±66 and ±36).
local function buildHighwayDirectionSigns(parent: Instance)
	local folder = BuildUtils.getOrCreateFolder(parent, "HighwayDirectionSigns")
	local specs = {
		{ Pos = Vector3.new(-86.4, 0.15, -52), Text = "ГСК «КРАСНЫЙ МОТОР» (53–60)  |  ГСК «АВТОЛЮБИТЕЛЬ» (45–52)" },
		{ Pos = Vector3.new(-86.4, 0.15, 52), Text = "ГСК «АВТОЛЮБИТЕЛЬ» (45–52)  |  ГСК «ПОЛЯРНЫЙ» (61–68)" },
	}
	for idx, spec in specs do
		-- Support post behind the board (X = -86.4, radius = 0.20 -> [-86.60 .. -86.20])
		BuildUtils.createVerticalCylinder(
			`HighwaySignPost_{idx}`,
			0.20,
			7.4,
			spec.Pos + Vector3.new(0, 3.7, 0),
			Color3.fromRGB(54, 58, 64),
			Enum.Material.Metal,
			folder
		)
		-- Horizontal bracket connecting post to the back of the signboard
		BuildUtils.createPart({
			Name = `HighwaySignBracket_{idx}`,
			Size = Vector3.new(0.75, 0.22, 0.22),
			Position = spec.Pos + Vector3.new(-0.45, 6.2, 0),
			Color = Color3.fromRGB(54, 58, 64),
			Material = Enum.Material.Metal,
			Parent = folder,
		})
		-- Signboard mounted cleanly in front of the post (X = -87.30, thickness = 0.24 -> [-87.42 .. -87.18])
		local board = BuildUtils.createPart({
			Name = `HighwaySignBoard_{idx}`,
			Size = Vector3.new(0.24, 1.7, 9.6),
			Position = spec.Pos + Vector3.new(-0.90, 6.2, 0),
			Color = Color3.fromRGB(24, 72, 148),
			Material = Enum.Material.Metal,
			Parent = folder,
		})
		BuildUtils.attachSignGui(
			board,
			Enum.NormalId.Left,
			spec.Text,
			Color3.fromRGB(22, 66, 138),
			Color3.fromRGB(244, 247, 252),
			Color3.fromRGB(235, 240, 248),
			Vector2.new(640, 96)
		)
	end
end

--- Sanitizes and normalizes a Creator Store car model so it is 100% static, script-free, and correctly scaled.
local function sanitizeCarTemplate(rawModel: Model): Model
	rawModel.Name = "BMW_X3_M40i_Template"

	-- Strip all scripts, sounds, physics constraints, and seats so third-party chassis code cannot run or break physics
	for _, desc in rawModel:GetDescendants() do
		if
			desc:IsA("LuaSourceContainer")
			or desc:IsA("Sound")
			or desc:IsA("ForceField")
			or desc:IsA("Constraint")
			or desc:IsA("BodyMover")
			or desc:IsA("VehicleSeat")
		then
			desc:Destroy()
		elseif desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanTouch = false
		end
	end

	-- Normalize overall car length to TARGET_CAR_LENGTH so it fits cleanly beside every garage
	local _, size = rawModel:GetBoundingBox()
	local maxHoriz = math.max(size.X, size.Z)
	if maxHoriz > 1 then
		local scaleFactor = math.clamp(TARGET_CAR_LENGTH / maxHoriz, 0.25, 3.0)
		if math.abs(scaleFactor - 1.0) > 0.05 then
			pcall(function()
				rawModel:ScaleTo(scaleFactor)
			end)
		end
	end

	return rawModel
end

--- Loads and caches the 2024 BMW X3 M40i (assetId 109408061204264) once from local Assets or InsertService.
local function ensureBmwTemplate(): Model?
	if bmwTemplate then
		return bmwTemplate
	end
	if bmwLoadAttempted then
		return nil
	end
	bmwLoadAttempted = true

	-- 1. Check local ServerStorage / ReplicatedStorage Assets first
	local idStr = tostring(OWNER_CAR_ASSET_ID)
	for _, container in { ServerStorage, ReplicatedStorage } do
		local assets = container:FindFirstChild("Assets")
		local root = assets or container
		local found = root:FindFirstChild("BMW_X3_M40i") or root:FindFirstChild(idStr)
		if found and found:IsA("Model") then
			bmwTemplate = sanitizeCarTemplate(found:Clone())
			bmwLoadSucceeded = true
			return bmwTemplate
		end
	end

	-- 2. Load from Creator Store via InsertService
	local ok, container = pcall(function()
		return InsertService:LoadAsset(OWNER_CAR_ASSET_ID)
	end)
	if not ok or not container then
		warn(string.format("[LivingWorldService] Failed to load BMW X3 M40i (%d), using stylized fallback: %s", OWNER_CAR_ASSET_ID, tostring(container)))
		return nil
	end

	local targetModel: Model
	local children = container:GetChildren()
	if #children == 1 and children[1]:IsA("Model") then
		targetModel = children[1] :: Model
	else
		targetModel = Instance.new("Model")
		for _, child in children do
			child.Parent = targetModel
		end
	end
	targetModel.Parent = nil
	container:Destroy()

	bmwTemplate = sanitizeCarTemplate(targetModel)
	bmwLoadSucceeded = true
	return bmwTemplate
end

--- Builds the stylized fallback car if the Creator Store BMW asset cannot be loaded.
local function buildFallbackShowcaseCar(baseCF: CFrame, rarity: string): Model
	local carColor = if rarity == "Legendary"
		then Color3.fromRGB(28, 30, 36)
		elseif rarity == "Epic" then Color3.fromRGB(74, 42, 124)
		elseif rarity == "Rare" then Color3.fromRGB(34, 86, 168)
		elseif rarity == "Uncommon" then Color3.fromRGB(44, 114, 76)
		else Color3.fromRGB(168, 52, 48)

	local carModel = Instance.new("Model")
	carModel.Name = "OwnerShowcaseCar"

	local body = BuildUtils.createPart({
		Name = "Body",
		Size = Vector3.new(4.8, 1.75, 10.2),
		CFrame = baseCF * CFrame.new(0, 1.32, 0),
		Color = carColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = carModel,
	})
	carModel.PrimaryPart = body

	BuildUtils.createPart({
		Name = "Cabin",
		Size = Vector3.new(4.2, 1.4, 5.2),
		CFrame = baseCF * CFrame.new(0, 2.85, -0.4),
		Color = carColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = carModel,
	})
	BuildUtils.createPart({
		Name = "Windshield",
		Size = Vector3.new(3.9, 1.15, 0.14),
		CFrame = baseCF * CFrame.new(0, 2.8, 2.22) * CFrame.Angles(math.rad(-22), 0, 0),
		Color = Color3.fromRGB(142, 184, 218),
		Material = Enum.Material.Glass,
		Transparency = 0.25,
		CastShadow = false,
		Parent = carModel,
	})

	for _, xW in { -2.2, 2.2 } do
		for _, zW in { -3.1, 3.1 } do
			BuildUtils.createPart({
				Name = "Wheel",
				Size = Vector3.new(0.65, 1.65, 1.65),
				CFrame = baseCF * CFrame.new(xW, 0.85, zW) * CFrame.Angles(0, 0, math.pi / 2),
				Color = Color3.fromRGB(26, 28, 32),
				Material = Enum.Material.Rubber,
				Shape = Enum.PartType.Cylinder,
				Parent = carModel,
			})
		end
		BuildUtils.createPart({
			Name = "Headlight",
			Size = Vector3.new(0.8, 0.4, 0.14),
			CFrame = baseCF * CFrame.new(xW * 0.72, 1.42, 5.12),
			Color = Color3.fromRGB(255, 244, 210),
			Material = Enum.Material.Neon,
			CastShadow = false,
			Parent = carModel,
		})
	end

	return carModel
end

--- Spawns or updates the owner's personal 3D BMW X3 M40i at their garage with their best 3D license plate.
local function updateOwnerGarageCar(player: Player, garage: Model)
	local anchor = garage:FindFirstChild("OwnerCarAnchor")
	if not (anchor and anchor:IsA("BasePart")) then
		return
	end

	local snap = PlayerDataService.getProfileSnapshot(player)
	local bestPlate: PlateRecord? = if snap and snap.plates then getBestPlate(snap.plates) else nil
	local templateTag = if bmwLoadSucceeded then "BMW" else "FALLBACK"
	local plateKey = if bestPlate then `{templateTag}:{bestPlate.id}:{bestPlate.rarity}` else `{templateTag}:DEFAULT`

	if ownerCarsByGarage[garage] and lastCarPlateKeyByGarage[garage] == plateKey then
		return
	end

	if ownerCarsByGarage[garage] then
		ownerCarsByGarage[garage]:Destroy()
		ownerCarsByGarage[garage] = nil
	end
	lastCarPlateKeyByGarage[garage] = plateKey

	local rarity = if bestPlate then bestPlate.rarity else "Common"
	local baseCF = anchor.CFrame
	local carModel: Model
	local plateFrontCF: CFrame
	local plateRearCF: CFrame? = nil

	if bmwTemplate then
		carModel = bmwTemplate:Clone()
		carModel.Name = "OwnerShowcaseCar"
		carModel.Parent = garage

		-- Orient model so its longer axis aligns with anchor.CFrame.LookVector and rest wheels flush on floor
		local rawCF, rawSize = carModel:GetBoundingBox()
		local needs90 = rawSize.X > rawSize.Z
		local targetOrient = if needs90 then baseCF * CFrame.Angles(0, math.pi / 2, 0) else baseCF
		carModel:PivotTo(targetOrient)

		local boxCF, boxSize = carModel:GetBoundingBox()
		local currentBottomY = boxCF.Position.Y - boxSize.Y / 2
		local deltaY = anchor.Position.Y - currentBottomY
		carModel:PivotTo(carModel:GetPivot() + Vector3.new(0, deltaY, 0))

		local finalCF, finalSize = carModel:GetBoundingBox()
		local halfLen = (if needs90 then finalSize.X else finalSize.Z) / 2
		local bumperY = anchor.Position.Y + finalSize.Y * 0.28
		local flatForward = Vector3.new(baseCF.LookVector.X, 0, baseCF.LookVector.Z).Unit
		local centerXZ = Vector3.new(finalCF.Position.X, bumperY, finalCF.Position.Z)

		-- Mount plates cleanly on both front and rear bumpers facing outward
		plateFrontCF = CFrame.lookAt(centerXZ + flatForward * (halfLen + 0.08), centerXZ + flatForward * (halfLen + 2.0))
		plateRearCF = CFrame.lookAt(centerXZ - flatForward * (halfLen + 0.08), centerXZ - flatForward * (halfLen + 2.0))
	else
		carModel = buildFallbackShowcaseCar(baseCF, rarity)
		carModel.Parent = garage
		plateFrontCF = baseCF * CFrame.new(0, 1.02, 5.18) * CFrame.Angles(0, math.pi, 0)
	end

	-- Mount the owner's best 3D GOST license plate on the front (and rear) bumper!
	local plateLetters = if bestPlate then bestPlate.letters else "ААА"
	local plateDigits = if bestPlate then bestPlate.digits else "001"
	local plateRegion = if bestPlate then bestPlate.region else "77"
	local plateType = if bestPlate then bestPlate.plateType else nil

	PlateModelBuilder.build({
		name = "OwnerCarFrontPlate",
		letters = plateLetters,
		digits = plateDigits,
		region = plateRegion,
		rarity = rarity,
		plateType = plateType,
		width = 1.65,
		thickness = 0.045,
		cframe = plateFrontCF,
		includeBolts = true,
		highDetail = false,
		emitPointLight = (rarity == "Legendary" or rarity == "Epic"),
		parent = carModel,
	})

	if plateRearCF then
		PlateModelBuilder.build({
			name = "OwnerCarRearPlate",
			letters = plateLetters,
			digits = plateDigits,
			region = plateRegion,
			rarity = rarity,
			plateType = plateType,
			width = 1.65,
			thickness = 0.045,
			cframe = plateRearCF,
			includeBolts = true,
			highDetail = false,
			emitPointLight = false,
			parent = carModel,
		})
	end

	ownerCarsByGarage[garage] = carModel
end

local function clearOwnerGarageCar(garage: Model)
	if ownerCarsByGarage[garage] then
		ownerCarsByGarage[garage]:Destroy()
		ownerCarsByGarage[garage] = nil
	end
	lastCarPlateKeyByGarage[garage] = nil
end

--- Refreshes the 3D Server Leaderboard text and top 3D showcase plate.
local function refreshLeaderboard()
	if not leaderboardListLabel then
		return
	end

	type Entry = {
		name: string,
		balance: number,
		plateCount: number,
		legendaryCount: number,
	}
	local entries: { Entry } = {}
	local serverBestPlate: PlateRecord? = nil
	local serverBestScore = -1

	for _, player in Players:GetPlayers() do
		local snap = PlayerDataService.getProfileSnapshot(player)
		if snap then
			local legCount = 0
			for _, p in snap.plates do
				if p.rarity == "Legendary" then
					legCount += 1
				end
				local score = (RARITY_RANK[p.rarity] or 1) * 1000000 + (p.sellPrice or 0)
				if score > serverBestScore then
					serverBestScore = score
					serverBestPlate = p
				end
			end
			table.insert(entries, {
				name = player.DisplayName,
				balance = snap.balance,
				plateCount = #snap.plates,
				legendaryCount = legCount,
			})
		end
	end

	table.sort(entries, function(a, b)
		if a.legendaryCount ~= b.legendaryCount then
			return a.legendaryCount > b.legendaryCount
		end
		return a.balance > b.balance
	end)

	if #entries == 0 then
		leaderboardListLabel.Text = "Ожидание игроков кооператива..."
	else
		local lines: { string } = {}
		for i = 1, math.min(5, #entries) do
			local e = entries[i]
			table.insert(
				lines,
				string.format("%d. %s  —  %s  |  Номеров: %d  |  Лег.: %d", i, e.name, formatRubles(e.balance), e.plateCount, e.legendaryCount)
			)
		end
		leaderboardListLabel.Text = table.concat(lines, "\n")
	end

	if leaderboardShowcaseAnchor then
		local key = if serverBestPlate then `{serverBestPlate.id}:{serverBestPlate.rarity}` else "DEFAULT"
		if key ~= lastLeaderboardTopPlateKey then
			lastLeaderboardTopPlateKey = key
			if leaderboardShowcasePlate then
				leaderboardShowcasePlate:Destroy()
				leaderboardShowcasePlate = nil
			end
			leaderboardShowcasePlate = PlateModelBuilder.build({
				name = "ServerTopPlate3D",
				letters = if serverBestPlate then serverBestPlate.letters else "ААА",
				digits = if serverBestPlate then serverBestPlate.digits else "777",
				region = if serverBestPlate then serverBestPlate.region else "77",
				rarity = if serverBestPlate then serverBestPlate.rarity else "Legendary",
				plateType = if serverBestPlate then serverBestPlate.plateType else nil,
				width = 3.2,
				thickness = 0.06,
				cframe = leaderboardShowcaseAnchor.CFrame,
				includeBolts = true,
				highDetail = false,
				emitPointLight = true,
				parent = leaderboardShowcaseAnchor.Parent,
			})
		end
	end
end

--- Starts all living world props, traffic animation, KPP barrier animation, leaderboard, and owner showcase cars.
function LivingWorldService.start()
	if started then
		return
	end
	started = true

	local coopFolder = Workspace:FindFirstChild("GarageCooperative")
	if not coopFolder then
		return
	end

	local livingFolder = BuildUtils.getOrCreateFolder(coopFolder, "LivingWorldProps")
	buildLeaderboardStand(livingFolder)
	buildCommunityNoticeBoard(livingFolder)
	buildMreoKiosk(livingFolder)
	buildHighwayDirectionSigns(livingFolder)
	buildGarageOverpass(livingFolder, Vector3.new(66, 0.15, -132), "Coop2")
	buildGarageOverpass(livingFolder, Vector3.new(66, 0.15, 132), "Coop3")

	-- Collect animated traffic cars
	type TrafficCar = {
		model: Model,
		dirZ: number,
		speed: number,
		laneX: number,
		baseY: number,
		minZ: number,
		maxZ: number,
		curZ: number,
	}
	local trafficCars: { TrafficCar } = {}
	local bgBuildings = coopFolder:FindFirstChild("BackgroundBuildings")
	local trafficFolder = if bgBuildings then bgBuildings:FindFirstChild("AnimatedHighwayTraffic") else nil
	if trafficFolder then
		for _, child in trafficFolder:GetChildren() do
			if child:IsA("Model") and child.PrimaryPart then
				local p = child.PrimaryPart.Position
				table.insert(trafficCars, {
					model = child,
					dirZ = (child:GetAttribute("DirZ") :: number?) or 1,
					speed = (child:GetAttribute("Speed") :: number?) or 24,
					laneX = (child:GetAttribute("LaneX") :: number?) or p.X,
					baseY = (child:GetAttribute("BaseY") :: number?) or 0.13,
					minZ = (child:GetAttribute("MinZ") :: number?) or -235,
					maxZ = (child:GetAttribute("MaxZ") :: number?) or 235,
					curZ = p.Z,
				})
			end
		end
	end

	-- Collect animated KPP barriers
	type BarrierState = {
		model: Model,
		baseCF: CFrame,
		triggerPos: Vector3,
		openAlpha: number,
	}
	local barriers: { BarrierState } = {}
	local barriersFolder = coopFolder:FindFirstChild("AnimatedKppBarriers")
	if barriersFolder then
		for _, child in barriersFolder:GetChildren() do
			if child:IsA("Model") and child.PrimaryPart then
				local tx = (child:GetAttribute("TriggerX") :: number?) or -75
				local tz = (child:GetAttribute("TriggerZ") :: number?) or 0
				table.insert(barriers, {
					model = child,
					baseCF = child:GetPivot(),
					triggerPos = Vector3.new(tx, 3.0, tz),
					openAlpha = 0,
				})
			end
		end
	end

	-- Preload 2024 BMW X3 M40i template asynchronously, then upgrade any already-spawned owner cars
	task.spawn(function()
		if ensureBmwTemplate() then
			for _, player in Players:GetPlayers() do
				local garage = GarageOwnershipService.getPlayerGarage(player)
				if garage then
					updateOwnerGarageCar(player, garage)
				end
			end
		end
	end)

	-- Wire owner showcase cars with their best 3D plate
	GarageOwnershipService.onGarageAssigned(function(player: Player, garage: Model)
		updateOwnerGarageCar(player, garage)
	end)
	GarageOwnershipService.onGarageReleased(function(_player: Player, garage: Model)
		clearOwnerGarageCar(garage)
	end)
	PlayerDataService.onProfileLoaded(function(player: Player)
		local garage = GarageOwnershipService.getPlayerGarage(player)
		if garage then
			updateOwnerGarageCar(player, garage)
		end
		refreshLeaderboard()
	end)
	PlayerDataService.onProfileChanged(function(player: Player)
		local garage = GarageOwnershipService.getPlayerGarage(player)
		if garage then
			updateOwnerGarageCar(player, garage)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		mreoLastClaim[player.UserId] = nil
	end)

	-- Periodic leaderboard refresh (every 5s)
	task.spawn(function()
		while started do
			refreshLeaderboard()
			task.wait(5)
		end
	end)

	-- Single lightweight Heartbeat loop for animated highway traffic + proximity KPP barriers
	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		local step = math.min(dt, 0.1)

		for _, car in trafficCars do
			if car.model.Parent then
				car.curZ += car.dirZ * car.speed * step
				if car.dirZ > 0 and car.curZ > car.maxZ then
					car.curZ = car.minZ
				elseif car.dirZ < 0 and car.curZ < car.minZ then
					car.curZ = car.maxZ
				end
				car.model:PivotTo(CFrame.new(car.laneX, car.baseY + 1.4, car.curZ))
			end
		end

		if #barriers > 0 then
			local playerPositions: { Vector3 } = {}
			for _, player in Players:GetPlayers() do
				local char = player.Character
				local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
				if hrp and hrp:IsA("BasePart") then
					table.insert(playerPositions, hrp.Position)
				end
			end

			for _, b in barriers do
				if b.model.Parent then
					local someoneNear = false
					for _, pPos in playerPositions do
						if (pPos - b.triggerPos).Magnitude <= 20 then
							someoneNear = true
							break
						end
					end
					local target = if someoneNear then 1 else 0
					local prev = b.openAlpha
					b.openAlpha += (target - b.openAlpha) * math.min(1, step * 5.0)
					if math.abs(b.openAlpha - prev) > 0.001 then
						b.model:PivotTo(b.baseCF * CFrame.Angles(math.rad(-76 * b.openAlpha), 0, 0))
					end
				end
			end
		end
	end)
end

return LivingWorldService
