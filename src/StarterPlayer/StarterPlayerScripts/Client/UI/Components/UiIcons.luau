--!strict
--[[
	UiIcons: Resolves ГСК-Тюнинг UI icon/illustration keys from UiAssets.
	Renders ImageLabel when an uploaded assetId is present, or seamlessly
	falls back to AutoIcons native vector icons/illustrations while assetId == "".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local UiAssets = require(ConfigFolder:WaitForChild("UiAssets") :: ModuleScript)

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local AutoIcons = require(script.Parent:WaitForChild("AutoIcons") :: ModuleScript)

export type UiAssetKey = UiAssets.UiAssetKey

local ASSET_TO_FALLBACK: { [string]: AutoIcons.IconKind } = table.freeze({
	icon_roll_press = "Gauge",
	icon_garage_box = "Garage",
	icon_upgrade_wrench = "Wrench",
	icon_stats_chart = "Stats",
	icon_coin_rub = "Coin",
	icon_auto_turbo = "Turbo",
	icon_autosell_tag = "Sell",
	icon_lock = "Key",
	icon_question = "Question",
	icon_teleport = "Teleport",
	icon_passport = "Passport",
})

local BASE_VECTOR_PX = 64

local UiIcons = {}
local art=require(script.Parent.Parent.ReferenceArt)
local embedded:{[string]:string}={icon_roll_press="roll",icon_garage_box="garage",icon_upgrade_wrench="tune",icon_passport="passport",icon_lock="icon_lock",icon_stats_chart="trophy",icon_coin_rub="icon_coin_rub",icon_auto_turbo="icon_auto_turbo",icon_autosell_tag="icon_autosell_tag",icon_teleport="icon_teleport",illus_empty_rack="illus_empty_rack"}

local function createVectorGraphic(key: UiAssetKey | string, px: number, color: Color3?): Frame
	if key == "fx_sunburst" then
		return AutoIcons.createSunburst(px, color)
	elseif key == "illus_empty_rack" then
		return AutoIcons.createEmptyRack(px)
	end
	local kind: AutoIcons.IconKind = ASSET_TO_FALLBACK[key] or "Plate"
	return AutoIcons.create(kind, px, color or Theme.Colors.TextPrimary)
end

local function estimateInitialPx(udimSize: UDim2): number?
	if udimSize.X.Scale == 0 and udimSize.Y.Scale == 0 then
		return math.min(udimSize.X.Offset, udimSize.Y.Offset)
	elseif udimSize.X.Scale == 0 and udimSize.X.Offset > 0 then
		return udimSize.X.Offset
	elseif udimSize.Y.Scale == 0 and udimSize.Y.Offset > 0 then
		return udimSize.Y.Offset
	end
	return nil
end

--- Creates an icon or illustration GuiObject for `key` at `size`.
--- Note: `color` is only passed as `ImageColor3` when provided (`color or Color3.new(1, 1, 1)`),
--- so full-color `icon_*` and `illus_*` PNGs render un-tinted by default while `fx_sunburst`
--- can be tinted by rarity color.
function UiIcons.create(key: UiAssetKey | string, size: number | UDim2, color: Color3?): GuiObject
	local resolvedSize = if typeof(size) == "number"
		then UDim2.fromOffset(math.max(1, math.floor(size)), math.max(1, math.floor(size)))
		else size :: UDim2
	local assetId = UiAssets.getAssetId(key :: UiAssetKey)

	if assetId ~= "" then
		local img = Instance.new("ImageLabel")
		img.Name = `UiIcon_{key}`
		img.BackgroundTransparency = 1
		img.BorderSizePixel = 0
		img.Size = resolvedSize
		img.Image = assetId
		img.ScaleType = Enum.ScaleType.Fit
		img.ImageColor3 = color or Color3.new(1, 1, 1)
		return img
	end

	local container = Instance.new("Frame")
	container.Name = `UiIcon_{key}`
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Size = resolvedSize

	if typeof(size) == "number" then
		local px = math.max(1, math.floor(size))
		local source=embedded[key]
		if source and art(container,source,0,0,px,px,2) then return container end
		local vectorChild = createVectorGraphic(key, px, color)
		vectorChild.AnchorPoint = Vector2.new(0.5, 0.5)
		vectorChild.Position = UDim2.fromScale(0.5, 0.5)
		vectorChild.Parent = container
		return container
	end

	local udimSize = size :: UDim2
	local vectorRoot = Instance.new("Frame")
	vectorRoot.Name = "VectorRoot"
	vectorRoot.AnchorPoint = Vector2.new(0.5, 0.5)
	vectorRoot.Position = UDim2.fromScale(0.5, 0.5)
	vectorRoot.Size = UDim2.fromScale(1, 1)
	vectorRoot.BackgroundTransparency = 1
	vectorRoot.BorderSizePixel = 0
	vectorRoot.Parent = container

	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.AspectType = Enum.AspectType.FitWithinMaxSize
	aspect.Parent = vectorRoot

	local vectorChild = createVectorGraphic(key, BASE_VECTOR_PX, color)
	vectorChild.AnchorPoint = Vector2.new(0.5, 0.5)
	vectorChild.Position = UDim2.fromScale(0.5, 0.5)
	vectorChild.Parent = vectorRoot

	local uiScale = Instance.new("UIScale")
	local initialPx = estimateInitialPx(udimSize)
	uiScale.Scale = if initialPx and initialPx > 0 then math.max(0.05, initialPx / BASE_VECTOR_PX) else 1
	uiScale.Parent = vectorChild

	local function updateScale()
		local absSize = container.AbsoluteSize
		local minAxis = math.min(absSize.X, absSize.Y)
		if minAxis > 0 then
			uiScale.Scale = math.max(0.05, minAxis / BASE_VECTOR_PX)
		end
	end

	container:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
	updateScale()

	return container
end

return table.freeze(UiIcons)
