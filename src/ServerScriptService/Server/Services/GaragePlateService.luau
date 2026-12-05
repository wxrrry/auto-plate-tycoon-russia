--!strict
--[[
	GaragePlateService: Synchronizes a player's saved Rack (PlateStorageSlots) and
	Wall (WallPlateMounts) placements with physical 3D Russian license plates inside
	their assigned garage, and cleanly resets the garage when released.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local PlateConfig = require(ConfigFolder:WaitForChild("PlateConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

local ServerFolder = script.Parent.Parent
local ServicesFolder = ServerFolder:WaitForChild("Services")

local PlayerDataService = require(ServicesFolder:WaitForChild("PlayerDataService") :: ModuleScript)
local GarageOwnershipService = require(ServicesFolder:WaitForChild("GarageOwnershipService") :: ModuleScript)
local PlateInventoryService = require(ServicesFolder:WaitForChild("PlateInventoryService") :: ModuleScript)
local PlateRollService = require(ServicesFolder:WaitForChild("PlateRollService") :: ModuleScript)

type PlateRecord = GameTypes.PlateRecord
type SlotKind = GameTypes.SlotKind

local MOUNTED_FOLDER_NAME = "MountedGaragePlates"

local GaragePlateService = {}

local started = false

local function getOrCreateMountedFolder(garage: Model): Folder
	local existing = garage:FindFirstChild(MOUNTED_FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = MOUNTED_FOLDER_NAME
	folder.Parent = garage
	return folder
end

local function createPlateSurfaceGui(
	part: BasePart,
	face: Enum.NormalId,
	plateText: string,
	rarityColor: Color3,
	isWallMount: boolean
)
	local gui = Instance.new("SurfaceGui")
	gui.Adornee = part
	gui.Face = face
	if isWallMount then
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(440, 110)
		gui.LightInfluence = 0.1
	else
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 90
	end
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(242, 244, 248)
	label.BorderSizePixel = if isWallMount then 4 else 2
	label.BorderColor3 = rarityColor
	label.Text = plateText
	label.TextColor3 = Color3.fromRGB(18, 20, 24)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = gui
end

local function setWallPlaceholderVisible(garage: Model, slotIndex: number, visible: boolean)
	local wallMounts = garage:FindFirstChild("WallPlateMounts")
	if not wallMounts then
		return
	end
	local wallSlot = wallMounts:FindFirstChild(string.format("WallSlot_%d", slotIndex))
	if not wallSlot then
		return
	end
	local placeholderGui = wallSlot:FindFirstChildOfClass("SurfaceGui")
	if placeholderGui then
		placeholderGui.Enabled = visible
	end
end

local function getMountedName(slotKind: SlotKind, slotIndex: number): string
	if slotKind == "Rack" then
		return string.format("RackPlate_%03d", slotIndex)
	end
	return string.format("WallPlate_%d", slotIndex)
end

local function clearSingleSlot(garage: Model, slotKind: SlotKind, slotIndex: number)
	local mountedFolder = garage:FindFirstChild(MOUNTED_FOLDER_NAME)
	if mountedFolder then
		local existing = mountedFolder:FindFirstChild(getMountedName(slotKind, slotIndex))
		if existing then
			existing:Destroy()
		end
	end
	if slotKind == "Wall" then
		setWallPlaceholderVisible(garage, slotIndex, true)
	end
end

local function renderSingleSlot(garage: Model, slotKind: SlotKind, slotIndex: number, plate: PlateRecord)
	clearSingleSlot(garage, slotKind, slotIndex)

	local mountedFolder = getOrCreateMountedFolder(garage)
	local rarityColor = PlateConfig.RARITY_COLORS[plate.rarity] or Color3.fromRGB(24, 24, 28)
	local formatted = PlateFormatter.formatFull(plate.letters, plate.digits, plate.region)

	if slotKind == "Rack" then
		local slotsFolder = garage:FindFirstChild("PlateStorageSlots")
		local slotPart = if slotsFolder then slotsFolder:FindFirstChild(string.format("Slot_%03d", slotIndex)) else nil
		if not (slotPart and slotPart:IsA("BasePart")) then
			return
		end

		local platePart = Instance.new("Part")
		platePart.Name = getMountedName("Rack", slotIndex)
		platePart.Size = Vector3.new(1.35, 0.36, 0.07)
		platePart.CFrame = slotPart.CFrame
		platePart.Color = Color3.fromRGB(242, 244, 248)
		platePart.Material = Enum.Material.SmoothPlastic
		platePart.Anchored = true
		platePart.CanCollide = false
		platePart.CastShadow = false
		platePart:SetAttribute("PlateId", plate.id)

		createPlateSurfaceGui(platePart, Enum.NormalId.Front, formatted, rarityColor, false)
		createPlateSurfaceGui(platePart, Enum.NormalId.Back, formatted, rarityColor, false)
		platePart.Parent = mountedFolder
	else
		local wallMounts = garage:FindFirstChild("WallPlateMounts")
		local wallSlot = if wallMounts then wallMounts:FindFirstChild(string.format("WallSlot_%d", slotIndex)) else nil
		if not (wallSlot and wallSlot:IsA("BasePart")) then
			return
		end

		setWallPlaceholderVisible(garage, slotIndex, false)

		local platePart = Instance.new("Part")
		platePart.Name = getMountedName("Wall", slotIndex)
		platePart.Size = Vector3.new(0.07, 1.02, 4.1)
		platePart.CFrame = wallSlot.CFrame * CFrame.new(0.06, 0, 0)
		platePart.Color = Color3.fromRGB(242, 244, 248)
		platePart.Material = Enum.Material.SmoothPlastic
		platePart.Anchored = true
		platePart.CanCollide = false
		platePart.CastShadow = false
		platePart:SetAttribute("PlateId", plate.id)

		createPlateSurfaceGui(platePart, Enum.NormalId.Right, formatted, rarityColor, true)
		platePart.Parent = mountedFolder
	end
end

--- Destroys all rendered player plates in `garage` and restores wall slot placeholders.
function GaragePlateService.clearGarageDisplay(garage: Model)
	local mountedFolder = garage:FindFirstChild(MOUNTED_FOLDER_NAME)
	if mountedFolder then
		mountedFolder:Destroy()
	end
	for i = 1, ProfileConfig.MAX_WALL_SLOTS do
		setWallPlaceholderVisible(garage, i, true)
	end
end

--- Full O(N) synchronization of a player's saved Rack and Wall placements onto their garage.
function GaragePlateService.syncPlayerGarage(player: Player)
	local garage = GarageOwnershipService.getPlayerGarage(player)
	if not garage then
		return
	end

	local snapshot = PlayerDataService.getProfileSnapshot(player)
	if not snapshot then
		return
	end

	GaragePlateService.clearGarageDisplay(garage)

	local plateById: { [string]: PlateRecord } = {}
	for _, plate in snapshot.plates do
		plateById[plate.id] = plate
	end

	for slotKey, plateId in snapshot.garageRackPlacements do
		local slotNum = tonumber(slotKey)
		local plate = plateById[plateId]
		if slotNum and plate then
			renderSingleSlot(garage, "Rack", slotNum, plate)
		end
	end

	for slotKey, plateId in snapshot.wallPlacements do
		local slotNum = tonumber(slotKey)
		local plate = plateById[plateId]
		if slotNum and plate then
			renderSingleSlot(garage, "Wall", slotNum, plate)
		end
	end
end

--- Starts lifecycle listeners synchronizing physical garage plates with ownership and profile data.
function GaragePlateService.start()
	if started then
		return
	end
	started = true

	PlayerDataService.onProfileLoaded(function(player: Player)
		if GarageOwnershipService.getPlayerGarage(player) then
			GaragePlateService.syncPlayerGarage(player)
		end
	end)

	GarageOwnershipService.onGarageAssigned(function(player: Player, _garage: Model)
		if PlayerDataService.isProfileReady(player) then
			GaragePlateService.syncPlayerGarage(player)
		end
	end)

	GarageOwnershipService.onGarageReleased(function(_player: Player, garage: Model)
		GaragePlateService.clearGarageDisplay(garage)
	end)

	PlayerDataService.onProfileUnloading(function(player: Player)
		local garage = GarageOwnershipService.getPlayerGarage(player)
		if garage then
			GaragePlateService.clearGarageDisplay(garage)
		end
	end)

	PlateInventoryService.onPlacementChanged(function(player: Player, slotKind: SlotKind, slotIndex: number, plate: PlateRecord?)
		local garage = GarageOwnershipService.getPlayerGarage(player)
		if not garage then
			return
		end
		if plate then
			renderSingleSlot(garage, slotKind, slotIndex, plate)
		else
			clearSingleSlot(garage, slotKind, slotIndex)
		end
	end)

	PlateRollService.onPlatesPlacedOnRack(function(player: Player, slotIndex: number, plate: PlateRecord)
		local garage = GarageOwnershipService.getPlayerGarage(player)
		if garage then
			renderSingleSlot(garage, "Rack", slotIndex, plate)
		end
	end)

	for _, player in Players:GetPlayers() do
		if PlayerDataService.isProfileReady(player) and GarageOwnershipService.getPlayerGarage(player) then
			GaragePlateService.syncPlayerGarage(player)
		end
	end
end

return GaragePlateService
