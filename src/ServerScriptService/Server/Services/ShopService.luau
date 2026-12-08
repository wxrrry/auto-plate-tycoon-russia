--!strict
--[[
	ShopService: Server-authoritative manager for the Tea Shop ("Чайная лавка")
	located near the KPP entrance barrier:
	- Generates shared server-lobby stock refreshed every 2h 13m (7980s).
	- Enforces proximity to the Tea Shop building for purchases.
	- Broadcasts live stock/restock updates to all connected clients.
	- Saves purchased buffs & rare tickets in player's persistent `shopInventory`.
	- Allows activating buffs/tickets from anywhere; same-category buffs extend/upgrade
	  without double-stacking power, and tickets verify free Rack space before consumption.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local NetFolder = Shared:WaitForChild("Net")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local LevelConfig = require(ConfigFolder:WaitForChild("LevelConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local ShopConfig = require(ConfigFolder:WaitForChild("ShopConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)
local RemotesSchema = require(NetFolder:WaitForChild("RemotesSchema") :: ModuleScript)

local ServerFolder = script.Parent.Parent
local NetServerFolder = ServerFolder:WaitForChild("Net")
local ServicesFolder = ServerFolder:WaitForChild("Services")

local RemoteRegistry = require(NetServerFolder:WaitForChild("RemoteRegistry") :: ModuleScript)
local RateLimiter = require(NetServerFolder:WaitForChild("RateLimiter") :: ModuleScript)
local InputValidator = require(NetServerFolder:WaitForChild("InputValidator") :: ModuleScript)

local PlayerDataService = require(ServicesFolder:WaitForChild("PlayerDataService") :: ModuleScript)
local PlateGenerator = require(ServicesFolder:WaitForChild("PlateGenerator") :: ModuleScript)

type PlayerProfile = GameTypes.PlayerProfile
type PlateRecord = GameTypes.PlateRecord
type ActiveShopBuff = GameTypes.ActiveShopBuff
type ShopOffer = GameTypes.ShopOffer
type ShopStateSnapshot = GameTypes.ShopStateSnapshot

export type ShopActionResult = {
	ok: boolean,
	error: string?,
	requestId: string?,
	itemId: string?,
	kind: string?,
	newBalance: number?,
	shopState: ShopStateSnapshot?,
	plate: PlateRecord?,
	slotIndex: number?,
	xpGained: number?,
	leveledUp: boolean?,
	newLevel: number?,
	unlockedMilestones: { LevelConfig.LevelMilestone }?,
}

type TicketPlacedListener = (player: Player, slotIndex: number, plate: PlateRecord) -> ()

local MAX_TEA_SHOP_DISTANCE_STUDS = 18

local ShopService = {}

local rng = Random.new()
local actionLimiter = RateLimiter.new(8, 2.0)
local activePlayerOps: { [Player]: boolean } = {}
local requestDedup = InputValidator.createRequestDeduplicator(48)
local ticketPlacedListeners: { TicketPlacedListener } = {}

local currentRestockId = 0
local nextRestockAt = 0
local currentOffers: { ShopOffer } = {}
local offerById: { [string]: ShopOffer } = {}
local started = false

local function cloneOffers(list: { ShopOffer }): { ShopOffer }
	local out: { ShopOffer } = {}
	for _, offer in list do
		table.insert(out, {
			itemId = offer.itemId,
			stock = offer.stock,
			maxStock = offer.maxStock,
			price = offer.price,
		})
	end
	return out
end

local function emitTicketPlaced(player: Player, slotIndex: number, plate: PlateRecord)
	for _, listener in table.clone(ticketPlacedListeners) do
		task.spawn(function()
			local ok, err = pcall(listener, player, slotIndex, plate)
			if not ok then
				warn(`[ShopService] onTicketPlatePlaced listener error: {err}`)
			end
		end)
	end
end

local function broadcastShopState()
	local event = RemoteRegistry.getEvent(RemotesSchema.Events.ShopStateUpdated)
	local snapshot = ShopService.getShopStateSnapshot()
	for _, player in Players:GetPlayers() do
		if player.Parent == Players then
			event:FireClient(player, snapshot)
		end
	end
end

local function rollNewRestock(now: number)
	currentRestockId += 1
	nextRestockAt = now + ShopConfig.RESTOCK_INTERVAL_SECONDS
	currentOffers = ShopConfig.generateRestockOffers(rng)
	offerById = {}
	for _, offer in currentOffers do
		offerById[offer.itemId] = offer
	end
end

local function ensureRestockCurrent(nowOverride: number?)
	local now = nowOverride or os.time()
	if currentRestockId == 0 or now >= nextRestockAt then
		rollNewRestock(now)
	end
end

local function isNearTeaShop(player: Player): boolean
	local character = player.Character
	if not character then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not rootPart or not rootPart:IsA("BasePart") then
		return false
	end

	local coopFolder = Workspace:FindFirstChild("GarageCooperative")
	if not coopFolder then
		return false
	end

	for _, desc in coopFolder:GetDescendants() do
		if
			desc:IsA("BasePart")
			and (desc.Name == "KioskPromptAnchor" or desc.Name == "TeaPavilionWindow" or desc.Name == "TeaPavilionBody")
		then
			if (rootPart.Position - desc.Position).Magnitude <= MAX_TEA_SHOP_DISTANCE_STUDS then
				return true
			end
		end
	end
	return false
end

local function findFreeRackSlot(garageRackPlacements: { [string]: string }, maxRackSlots: number): number?
	for slot = 1, maxRackSlots do
		if garageRackPlacements[tostring(slot)] == nil then
			return slot
		end
	end
	return nil
end

--- Applies or updates `spec` in `buffsList`, returning `(ok, updatedList, errorCode)`.
--- Same `effectKind` never double-stacks in strength: stronger buff upgrades weaker,
--- equal tier extends remaining duration (capped at `MAX_BUFF_EXTENSION_SECONDS`),
--- and weaker tier is rejected without consuming the item.
function ShopService.applyBuffToList(
	buffsList: { ActiveShopBuff },
	spec: ShopConfig.ShopItemSpec,
	now: number
): (boolean, { ActiveShopBuff }, string?)
	if spec.kind ~= "Buff" or not spec.effectKind or typeof(spec.value) ~= "number" or not spec.durationSeconds then
		return false, buffsList, "InvalidBuffItem"
	end

	local targetKind = spec.effectKind
	local targetValue = spec.value :: number
	local duration = spec.durationSeconds :: number

	local cleaned: { ActiveShopBuff } = {}
	local existingSame: ActiveShopBuff? = nil

	for _, buff in buffsList do
		if (buff.expiresAt or 0) > now then
			local copy: ActiveShopBuff = {
				itemId = buff.itemId,
				effectKind = buff.effectKind,
				value = buff.value,
				expiresAt = buff.expiresAt,
			}
			if copy.effectKind == targetKind then
				if not existingSame or copy.value > existingSame.value then
					existingSame = copy
				end
			else
				table.insert(cleaned, copy)
			end
		end
	end

	if existingSame then
		if existingSame.value > targetValue then
			return false, buffsList, "StrongerBuffActive"
		end
		local baseEnd = math.max(existingSame.expiresAt, now)
		local newExpiresAt = math.min(now + ShopConfig.MAX_BUFF_EXTENSION_SECONDS, baseEnd + duration)
		table.insert(cleaned, {
			itemId = spec.id,
			effectKind = targetKind,
			value = targetValue,
			expiresAt = newExpiresAt,
		})
	else
		table.insert(cleaned, {
			itemId = spec.id,
			effectKind = targetKind,
			value = targetValue,
			expiresAt = now + duration,
		})
	end

	return true, cleaned, nil
end

--- Returns a read-only snapshot of the current server-shared Tea Shop stock & restock timer.
function ShopService.getShopStateSnapshot(): ShopStateSnapshot
	ensureRestockCurrent()
	return {
		restockId = currentRestockId,
		nextRestockAt = nextRestockAt,
		serverNow = os.time(),
		offers = cloneOffers(currentOffers),
	}
end

--- Forces an immediate restock (exposed for automated verification and admin tests).
function ShopService.forceRestockForTest(nowOverride: number?): ShopStateSnapshot
	rollNewRestock(nowOverride or os.time())
	return ShopService.getShopStateSnapshot()
end

--- Purchases 1 unit of `itemId` from the server-shared Tea Shop stock into the player's inventory.
function ShopService.buyItem(player: Player, itemId: string, skipProximityCheck: boolean?): ShopActionResult
	ensureRestockCurrent()
	if typeof(itemId) ~= "string" then
		return { ok = false, error = "InvalidShopItem" }
	end
	local spec = ShopConfig.getItem(itemId)
	if not spec then
		return { ok = false, error = "UnknownShopItem" }
	end

	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end
	if activePlayerOps[player] then
		return { ok = false, error = "OperationInProgress" }
	end
	if not skipProximityCheck and not isNearTeaShop(player) then
		return { ok = false, error = "NotAtTeaShop" }
	end

	local offer = offerById[itemId]
	if not offer or offer.stock <= 0 then
		return { ok = false, error = "OutOfStock", shopState = ShopService.getShopStateSnapshot() }
	end

	activePlayerOps[player] = true
	-- Reserve stock before synchronous atomic profile mutation and restore on rejection
	offer.stock -= 1

	local resultBalance: number? = nil
	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		local ownedCount = profile.shopInventory[itemId] or 0
		if ownedCount >= ShopConfig.MAX_STACK_PER_ITEM then
			return false, "ShopInventoryFull"
		end
		if profile.balance < offer.price then
			return false, "InsufficientFunds"
		end

		profile.balance -= offer.price
		profile.stats.totalSpent += offer.price
		profile.shopInventory[itemId] = ownedCount + 1
		resultBalance = profile.balance
		return true, nil
	end)

	activePlayerOps[player] = nil

	if not ok then
		offer.stock += 1
		return {
			ok = false,
			error = reason or "PurchaseFailed",
			shopState = ShopService.getShopStateSnapshot(),
		}
	end

	local snapshot = ShopService.getShopStateSnapshot()
	broadcastShopState()
	PlayerDataService.forceSave(player)

	return {
		ok = true,
		itemId = itemId,
		kind = spec.kind,
		newBalance = resultBalance,
		shopState = snapshot,
	}
end

--- Activates 1 unit of `itemId` from the player's saved `shopInventory`.
--- Usable anywhere; tickets check Rack availability BEFORE deducting from inventory.
function ShopService.useItem(player: Player, itemId: string): ShopActionResult
	if typeof(itemId) ~= "string" then
		return { ok = false, error = "InvalidShopItem" }
	end
	local spec = ShopConfig.getItem(itemId)
	if not spec then
		return { ok = false, error = "UnknownShopItem" }
	end
	if not PlayerDataService.isProfileReady(player) then
		return { ok = false, error = "ProfileNotReady" }
	end
	if activePlayerOps[player] then
		return { ok = false, error = "OperationInProgress" }
	end

	activePlayerOps[player] = true

	local mintedPlate: PlateRecord? = nil
	local placedSlot: number? = nil
	local xpGained = 0
	local leveledUp = false
	local resultLevel = 1
	local unlockedMilestones: { LevelConfig.LevelMilestone } = {}

	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		local ownedCount = profile.shopInventory[itemId] or 0
		if ownedCount < 1 then
			return false, "ItemNotOwned"
		end

		local now = os.time()
		if spec.kind == "Buff" then
			local appliedOk, nextBuffs, buffErr = ShopService.applyBuffToList(profile.activeShopBuffs, spec, now)
			if not appliedOk then
				return false, buffErr or "BuffApplyFailed"
			end
			profile.activeShopBuffs = nextBuffs
			local remaining = ownedCount - 1
			profile.shopInventory[itemId] = if remaining > 0 then remaining else nil
			return true, nil
		elseif spec.kind == "Ticket" and spec.targetRarity then
			if #profile.plates >= ProfileConfig.MAX_COLLECTION_SIZE then
				return false, "CollectionFull"
			end
			local freeSlot = findFreeRackSlot(profile.garageRackPlacements, UpgradeConfig.getUnlockedRackSlots(profile))
			if not freeSlot then
				return false, "NoFreeRackSlot"
			end

			local remaining = ownedCount - 1
			profile.shopInventory[itemId] = if remaining > 0 then remaining else nil

			local plateId = `p_{profile.nextPlateSeq}`
			profile.nextPlateSeq += 1
			profile.stats.totalRolled += 1

			local plate = PlateGenerator.generateForRarity(plateId, now, spec.targetRarity)
			profile.garageRackPlacements[tostring(freeSlot)] = plate.id
			plate.placement = {
				kind = "Rack",
				slot = freeSlot,
			}
			table.insert(profile.plates, plate)

			local gain = LevelConfig.getTicketXpGain(plate.rarity)
			local prevLevel = profile.level or 1
			local nextLevel, nextXp, unlocked = LevelConfig.applyXp(prevLevel, profile.xp or 0, gain)
			profile.level = nextLevel
			profile.xp = nextXp

			mintedPlate = plate
			placedSlot = freeSlot
			xpGained = gain
			leveledUp = nextLevel > prevLevel
			resultLevel = nextLevel
			unlockedMilestones = unlocked
			return true, nil
		end

		return false, "UnknownShopItem"
	end)

	activePlayerOps[player] = nil

	if not ok then
		return {
			ok = false,
			error = reason or "UseItemFailed",
		}
	end

	if mintedPlate and placedSlot then
		emitTicketPlaced(player, placedSlot, mintedPlate)
	end
	PlayerDataService.forceSave(player)

	return {
		ok = true,
		itemId = itemId,
		kind = spec.kind,
		plate = mintedPlate,
		slotIndex = placedSlot,
		xpGained = xpGained,
		leveledUp = leveledUp,
		newLevel = resultLevel,
		unlockedMilestones = unlockedMilestones,
	}
end

--- Subscribes to guaranteed plates placed onto Rack slots from ticket activation.
function ShopService.onTicketPlatePlaced(listener: TicketPlacedListener): () -> ()
	table.insert(ticketPlacedListeners, listener)
	return function()
		local idx = table.find(ticketPlacedListeners, listener)
		if idx then
			table.remove(ticketPlacedListeners, idx)
		end
	end
end

local function validateShopRemote(player: Player, requestIdRaw: unknown): (boolean, string?, string?)
	local requestId = InputValidator.sanitizeRequestId(requestIdRaw, 64)
	if not requestId then
		return false, nil, "InvalidRequestId"
	end
	if requestDedup:isDuplicate(player, requestId) then
		return false, requestId, "DuplicateRequest"
	end
	if not actionLimiter:allow(player) then
		return false, requestId, "RateLimited"
	end
	return true, requestId, nil
end

--- Initializes shared lobby stock, restock scheduler, and Tea Shop RemoteFunctions.
function ShopService.start()
	if started then
		return
	end
	started = true

	RemoteRegistry.init()
	ensureRestockCurrent()

	local getShopStateFn = RemoteRegistry.getFunction(RemotesSchema.Functions.GetShopState)
	getShopStateFn.OnServerInvoke = function(_player: Player): ShopStateSnapshot
		return ShopService.getShopStateSnapshot()
	end

	local buyItemFn = RemoteRegistry.getFunction(RemotesSchema.Functions.BuyShopItem)
	buyItemFn.OnServerInvoke = function(player: Player, itemIdRaw: unknown, requestIdRaw: unknown): ShopActionResult
		local gateOk, reqId, gateErr = validateShopRemote(player, requestIdRaw)
		if not gateOk then
			return { ok = false, error = gateErr, requestId = reqId }
		end
		if typeof(itemIdRaw) ~= "string" then
			return { ok = false, error = "InvalidShopItem", requestId = reqId }
		end
		local res = ShopService.buyItem(player, itemIdRaw, false)
		res.requestId = reqId
		return res
	end

	local useItemFn = RemoteRegistry.getFunction(RemotesSchema.Functions.UseShopItem)
	useItemFn.OnServerInvoke = function(player: Player, itemIdRaw: unknown, requestIdRaw: unknown): ShopActionResult
		local gateOk, reqId, gateErr = validateShopRemote(player, requestIdRaw)
		if not gateOk then
			return { ok = false, error = gateErr, requestId = reqId }
		end
		if typeof(itemIdRaw) ~= "string" then
			return { ok = false, error = "InvalidShopItem", requestId = reqId }
		end
		local res = ShopService.useItem(player, itemIdRaw)
		res.requestId = reqId
		return res
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		actionLimiter:clearPlayer(player)
		activePlayerOps[player] = nil
		requestDedup:clearPlayer(player)
	end)

	-- Background 2h 13m shared-lobby restock loop
	task.spawn(function()
		while started do
			local now = os.time()
			if now >= nextRestockAt then
				rollNewRestock(now)
				broadcastShopState()
			end
			task.wait(1)
		end
	end)
end

return ShopService
