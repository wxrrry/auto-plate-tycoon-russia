--!strict
--[[
	RemotesSchema: Canonical names and folder paths for client-server
	RemoteEvents and RemoteFunctions in ReplicatedStorage/Remotes.
]]

local RemotesSchema = {}

RemotesSchema.ROOT_FOLDER_NAME = "Remotes"
RemotesSchema.EVENTS_FOLDER_NAME = "Events"
RemotesSchema.FUNCTIONS_FOLDER_NAME = "Functions"

RemotesSchema.Events = table.freeze({
	LuckChanged = "LuckChanged",
	PurchaseNotice = "PurchaseNotice",
	ClubUpdate = "ClubUpdate",
	StateUpdated = "StateUpdated",
	Notify = "Notify",
	AutoRollStateChanged = "AutoRollStateChanged",
	AutoRollTick = "AutoRollTick",
	ShopStateUpdated = "ShopStateUpdated",
})

RemotesSchema.Functions = table.freeze({
	DriveAction = "DriveAction",
	ClubAction = "ClubAction",
	GetInitialState = "GetInitialState",
	RollPlates = "RollPlates",
	GetSellEstimate = "GetSellEstimate",
	SellPlate = "SellPlate",
	PlacePlate = "PlacePlate",
	MovePlate = "MovePlate",
	RemovePlateFromGarage = "RemovePlateFromGarage",
	ReturnPlateFromCrateToRack = "ReturnPlateFromCrateToRack",
	SetPlateLocked = "SetPlateLocked",
	PurchaseUpgrade = "PurchaseUpgrade",
	UpdateAutomationSettings = "UpdateAutomationSettings",
	SetAutoRollEnabled = "SetAutoRollEnabled",
	ActivatePreserve = "ActivatePreserve",
	StorePlateInCrate = "StorePlateInCrate",
	StoreMatchingInCrate = "StoreMatchingInCrate",
	WithdrawPlateFromCrate = "WithdrawPlateFromCrate",
	GetShopState = "GetShopState",
	BuyShopItem = "BuyShopItem",
	UseShopItem = "UseShopItem",
	GetLeaderboard = "GetLeaderboard",
	TeleportToGarage = "TeleportToGarage",
})

export type TeleportToGarageResult = {
	ok: boolean,
	error: string?,
	garageNumber: string?,
}

export type RollPlatesResult = {
	ok: boolean,
	error: string?,
	requestId: string?,
	plates: { any }?,
	totalCost: number?,
	newBalance: number?,
}

return table.freeze(RemotesSchema)
