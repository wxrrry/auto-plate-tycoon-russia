--!strict
--[[
	LaptopApi: Client-side typed RPC bridge to the authoritative server Remotes.
	Generates unique requestIds, wraps RemoteFunction calls in pcall, and tracks
	an in-flight lock so users cannot double-submit actions while awaiting a response.
]]

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local NetFolder = Shared:WaitForChild("Net")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local RemotesSchema = require(NetFolder:WaitForChild("RemotesSchema") :: ModuleScript)
local StateController = require(script.Parent:WaitForChild("StateController") :: ModuleScript)

export type UpgradeKind = GameTypes.UpgradeKind
export type SlotKind = GameTypes.SlotKind
export type PlateRecord = GameTypes.PlateRecord

export type ApiResponse = {
	ok: boolean,
	error: string?,
	requestId: string?,
	[string]: any,
}

export type AutomationPatch = {
	selectedRollCount: number?,
	autoSellEnabled: boolean?,
	autoSellLimit: number?, keepPatterns: boolean?, keepRegion: string?,
	autoSellRarities: { [string]: boolean }?,
}

local LaptopApi = {}

local functionsFolder: Folder? = nil
local cachedFunctions: { [string]: RemoteFunction } = {}
local inFlightCount = 0

local function getRemoteFunction(name: string): RemoteFunction
	local existing = cachedFunctions[name]
	if existing then
		return existing
	end
	if not functionsFolder then
		local root = ReplicatedStorage:WaitForChild(RemotesSchema.ROOT_FOLDER_NAME)
		functionsFolder = root:WaitForChild(RemotesSchema.FUNCTIONS_FOLDER_NAME) :: Folder
	end
	local fn = (functionsFolder :: Folder):WaitForChild(name) :: RemoteFunction
	cachedFunctions[name] = fn
	return fn
end

local function nextRequestId(): string
	return HttpService:GenerateGUID(false)
end

local function invokeMutating(funcName: string, ...: any): ApiResponse
	inFlightCount += 1
	local fn = getRemoteFunction(funcName)
	local ok, result = pcall(fn.InvokeServer, fn, ...)
	inFlightCount = math.max(0, inFlightCount - 1)

	if not ok then
		warn(`[LaptopApi] RemoteFunction '{funcName}' failed: {result}`)
		return { ok = false, error = "NetworkError" }
	end
	if typeof(result) ~= "table" then
		return { ok = false, error = "InvalidServerResponse" }
	end
	return result :: ApiResponse
end

--- Returns true while any mutating request is waiting for the server.
function LaptopApi.isBusy(): boolean
	return inFlightCount > 0
end

--- Requests a server-authoritative manual plate roll batch.
function LaptopApi.rollPlates(count: number): ApiResponse
	local res = invokeMutating(RemotesSchema.Functions.RollPlates, count, nextRequestId())
	if res.ok then
		StateController.recordManualRoll(res)
	end
	return res
end

--- Queries authoritative sell price and sellability for `plateId`.
function LaptopApi.getSellEstimate(plateId: string): ApiResponse
	local fn = getRemoteFunction(RemotesSchema.Functions.GetSellEstimate)
	local ok, result = pcall(fn.InvokeServer, fn, plateId)
	if not ok or typeof(result) ~= "table" then
		return { ok = false, error = "NetworkError" }
	end
	return result :: ApiResponse
end

--- Sells an unplaced, unlocked plate on the server.
function LaptopApi.sellPlate(plateId: string): ApiResponse
	return invokeMutating(RemotesSchema.Functions.SellPlate, plateId, nextRequestId())
end

--- Places a plate into a garage Rack or Wall slot.
function LaptopApi.placePlate(plateId: string, slotKind: SlotKind, slotIndex: number?): ApiResponse
	return invokeMutating(RemotesSchema.Functions.PlacePlate, plateId, slotKind, slotIndex, nextRequestId())
end

--- Atomically moves a plate between Rack and Wall slots in the garage.
function LaptopApi.movePlate(plateId: string, targetKind: SlotKind, targetSlot: number?): ApiResponse
	return invokeMutating(RemotesSchema.Functions.MovePlate, plateId, targetKind, targetSlot, nextRequestId())
end

--- Removes a placed plate from its garage slot back into storage.
function LaptopApi.removePlateFromGarage(plateId: string): ApiResponse
	return invokeMutating(RemotesSchema.Functions.RemovePlateFromGarage, plateId, nextRequestId())
end

--- Locks or unlocks a plate against manual selling.
function LaptopApi.setPlateLocked(plateId: string, locked: boolean): ApiResponse
	return invokeMutating(RemotesSchema.Functions.SetPlateLocked, plateId, locked, nextRequestId())
end

--- Purchases the next level of `upgradeId`.
function LaptopApi.purchaseUpgrade(upgradeId: UpgradeKind): ApiResponse
	return invokeMutating(RemotesSchema.Functions.PurchaseUpgrade, upgradeId, nextRequestId())
end

--- Updates selectedRollCount, autoSellEnabled, and/or autoSellRarities on the server.
function LaptopApi.updateAutomationSettings(patch: AutomationPatch): ApiResponse
	return invokeMutating(RemotesSchema.Functions.UpdateAutomationSettings, patch, nextRequestId())
end

--- Enables or disables server auto-roll loop.
function LaptopApi.setAutoRollEnabled(enabled: boolean): ApiResponse
	return invokeMutating(RemotesSchema.Functions.SetAutoRollEnabled, enabled, nextRequestId())
end

--- Activates a Lucky Preserve ("Закатка удачи") buff from the basement shelf.
function LaptopApi.activatePreserve(preserveId: string): ApiResponse
	return invokeMutating(RemotesSchema.Functions.ActivatePreserve, preserveId, nextRequestId())
end

--- Moves an unplaced inventory plate into basement collection crate `crateIndex` (`1..4`).
function LaptopApi.storePlateInCrate(crateIndex: number, plateId: string, ruleKind: string?): ApiResponse
	return invokeMutating(RemotesSchema.Functions.StorePlateInCrate, crateIndex, plateId, ruleKind, nextRequestId())
end

--- Moves all matching unplaced plates from inventory into basement collection crate `crateIndex`.
function LaptopApi.storeMatchingInCrate(crateIndex: number): ApiResponse
	return invokeMutating(RemotesSchema.Functions.StoreMatchingInCrate, crateIndex, nextRequestId())
end

--- Withdraws `plateId` from basement crate `crateIndex` back to the upper collection inventory.
function LaptopApi.withdrawPlateFromCrate(crateIndex: number, plateId: string): ApiResponse
	return invokeMutating(RemotesSchema.Functions.WithdrawPlateFromCrate, crateIndex, plateId, nextRequestId())
end

--- Atomically moves a plate from a basement collection crate directly onto a free garage Rack slot.
function LaptopApi.returnPlateFromCrateToRack(crateIndex: number, plateId: string): ApiResponse
	return invokeMutating(RemotesSchema.Functions.ReturnPlateFromCrateToRack, crateIndex, plateId, nextRequestId())
end

--- Queries current server-shared Tea Shop stock & restock timer.
function LaptopApi.getShopState(): ApiResponse
	local fn = getRemoteFunction(RemotesSchema.Functions.GetShopState)
	local ok, result = pcall(fn.InvokeServer, fn)
	if not ok or typeof(result) ~= "table" then
		return { ok = false, error = "NetworkError" }
	end
	return result :: ApiResponse
end

--- Purchases 1 item from the Tea Shop into persistent player inventory (must stand near Tea Shop).
function LaptopApi.buyShopItem(itemId: string): ApiResponse
	return invokeMutating(RemotesSchema.Functions.BuyShopItem, itemId, nextRequestId())
end

--- Activates 1 buff or rare ticket from player's Tea Shop inventory (usable anywhere).
function LaptopApi.useShopItem(itemId: string): ApiResponse
	return invokeMutating(RemotesSchema.Functions.UseShopItem, itemId, nextRequestId())
end

--- Queries Global or Server leaderboard rankings for `category` ("Balance" | "Level" | "Collection").
function LaptopApi.getLeaderboard(scope: string, category: string): ApiResponse
	local fn = getRemoteFunction(RemotesSchema.Functions.GetLeaderboard)
	local ok, result = pcall(fn.InvokeServer, fn, scope, category)
	if not ok or typeof(result) ~= "table" then
		return { ok = false, error = "NetworkError", entries = {} }
	end
	return result :: ApiResponse
end

--- Teleports the player's character to their owned garage computer desk.
function LaptopApi.teleportToGarage(): ApiResponse
	return invokeMutating(RemotesSchema.Functions.TeleportToGarage)
end

function LaptopApi.club(op:string, arg:any?, revision:number?):ApiResponse
	return invokeMutating(RemotesSchema.Functions.ClubAction,op,arg,revision,nextRequestId())
end
function LaptopApi.drive(op:string,car:string?,key:string?,value:number?):ApiResponse
	return invokeMutating(RemotesSchema.Functions.DriveAction,op,car or "",key or "",value or 0,nextRequestId())
end
return LaptopApi
