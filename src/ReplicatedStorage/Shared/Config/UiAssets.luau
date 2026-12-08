--!strict
--[[
	UiAssets: Central registry of local/uploaded ГСК-Тюнинг UI image assets.
	While assetId is "", UiIcons renders the matching AutoIcons vector fallback
	so no broken images appear before Roblox Asset Manager upload.
]]

export type UiAssetKey =
	"icon_roll_press"
	| "icon_garage_box"
	| "icon_upgrade_wrench"
	| "icon_stats_chart"
	| "icon_coin_rub"
	| "icon_auto_turbo"
	| "icon_autosell_tag"
	| "icon_lock"
	| "icon_question"
	| "icon_teleport"
	| "icon_passport"
	| "fx_sunburst"
	| "illus_empty_rack"

export type UiAssetEntry = {
	assetId: string,
	size: Vector2,
}

local ENTRIES: { [UiAssetKey]: UiAssetEntry } = table.freeze({
	icon_roll_press = table.freeze({
		assetId = "",
		size = Vector2.new(256, 256),
	}),
	icon_garage_box = table.freeze({
		assetId = "",
		size = Vector2.new(256, 256),
	}),
	icon_upgrade_wrench = table.freeze({
		assetId = "",
		size = Vector2.new(256, 256),
	}),
	icon_stats_chart = table.freeze({
		assetId = "",
		size = Vector2.new(256, 256),
	}),
	icon_coin_rub = table.freeze({
		assetId = "",
		size = Vector2.new(256, 256),
	}),
	icon_auto_turbo = table.freeze({
		assetId = "",
		size = Vector2.new(256, 256),
	}),
	icon_autosell_tag = table.freeze({
		assetId = "",
		size = Vector2.new(256, 256),
	}),
	icon_lock = table.freeze({
		assetId = "",
		size = Vector2.new(256, 256),
	}),
	icon_question = table.freeze({
		assetId = "",
		size = Vector2.new(256, 256),
	}),
	icon_teleport = table.freeze({
		assetId = "",
		size = Vector2.new(256, 256),
	}),
	icon_passport = table.freeze({
		assetId = "",
		size = Vector2.new(256, 256),
	}),
	fx_sunburst = table.freeze({
		assetId = "",
		size = Vector2.new(512, 512),
	}),
	illus_empty_rack = table.freeze({
		assetId = "",
		size = Vector2.new(512, 512),
	}),
})

local UiAssets = {}

UiAssets.ENTRIES = ENTRIES

--- Returns the configured Roblox asset ID string for `key` (or "" if not yet uploaded).
function UiAssets.getAssetId(key: UiAssetKey): string
	local entry = (ENTRIES :: { [string]: UiAssetEntry })[key]
	if entry then
		return entry.assetId
	end
	return ""
end

--- Returns true if `key` has a non-empty uploaded Roblox asset ID.
function UiAssets.hasAsset(key: UiAssetKey): boolean
	return UiAssets.getAssetId(key) ~= ""
end

--- Returns the metadata entry for `key`, if registered.
function UiAssets.getEntry(key: UiAssetKey): UiAssetEntry?
	return (ENTRIES :: { [string]: UiAssetEntry })[key]
end

return table.freeze(UiAssets)
