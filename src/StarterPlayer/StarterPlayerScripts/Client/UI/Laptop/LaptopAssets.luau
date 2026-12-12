--!strict
--[[
	LaptopAssets: Registry of uploaded RGBA PNG graphics and 9-slice parameters
	for the stylized Garage Computer UI ("МЕНЮ НОМЕРОВ • ВЫБИВАНИЕ И УЛУЧШЕНИЕ РФ").
]]

export type SliceAssetSpec = {
	id: string,
	sliceCenter: Rect,
	defaultSliceScale: number,
}

local LaptopAssets = {}
local Theme=require(script.Parent.Parent.Theme)

LaptopAssets.IMAGES = table.freeze({
	header_ribbon = "rbxassetid://99802658684919",
	btn_close_red = "rbxassetid://84681392400274",
	roulette_pointer = "rbxassetid://95032585105712",
	arrow_right = "rbxassetid://138482240445765",
	icon_star = "rbxassetid://122048034928772",
	showcase_bg = "rbxassetid://134814191235777",
	showcase_bg_neutral = "rbxassetid://89466522933726",

	icon_slot777 = "rbxassetid://105409403679998",
	icon_wrench = "rbxassetid://138023017659179",
	icon_backpack = "rbxassetid://113695127557737",
	icon_cash = "rbxassetid://99824865317337",
	icon_gold_coin = "rbxassetid://92820502289450",
	icon_upgrade_arrow = "rbxassetid://81396212405467",

	plate_gost_v2 = "rbxassetid://128915276008213",
	plate_star_badge = "rbxassetid://118518938497077",
})

local SLICES: { [string]: SliceAssetSpec } = {
	window_shell_9s = table.freeze({
		id = "rbxassetid://111470904870679",
		sliceCenter = Rect.new(40, 40, 216, 216),
		defaultSliceScale = 1,
	}),
	panel_card_9s = table.freeze({
		id = "rbxassetid://87831651464651",
		sliceCenter = Rect.new(28, 28, 164, 164),
		defaultSliceScale = 1,
	}),
	panel_header_9s = table.freeze({
		id = "rbxassetid://74002753141962",
		sliceCenter = Rect.new(24, 16, 168, 48),
		defaultSliceScale = 1,
	}),
	status_pill_9s = table.freeze({
		id = "rbxassetid://82042806405123",
		sliceCenter = Rect.new(24, 20, 168, 44),
		defaultSliceScale = 0.75,
	}),
	tab_active_9s = table.freeze({
		id = "rbxassetid://97981114581503",
		sliceCenter = Rect.new(28, 24, 228, 72),
		defaultSliceScale = 0.85,
	}),
	tab_inactive_9s = table.freeze({
		id = "rbxassetid://94286645357010",
		sliceCenter = Rect.new(28, 24, 228, 72),
		defaultSliceScale = 0.85,
	}),
	btn_green_9s = table.freeze({
		id = "rbxassetid://83429347845645",
		sliceCenter = Rect.new(28, 24, 228, 72),
		defaultSliceScale = 0.9,
	}),
	btn_blue_9s = table.freeze({
		id = "rbxassetid://98130336078119",
		sliceCenter = Rect.new(28, 24, 228, 72),
		defaultSliceScale = 0.9,
	}),
	btn_gold_9s = table.freeze({
		id = "rbxassetid://136783514658327",
		sliceCenter = Rect.new(28, 24, 228, 72),
		defaultSliceScale = 0.82,
	}),
	btn_upgrade_9s = table.freeze({
		id = "rbxassetid://115387472522214",
		sliceCenter = Rect.new(28, 24, 228, 72),
		defaultSliceScale = 0.85,
	}),
	rarity_ribbon_9s = table.freeze({
		id = "rbxassetid://107499440635717",
		sliceCenter = Rect.new(34, 20, 286, 44),
		defaultSliceScale = 0.82,
	}),
	rarity_ribbon_neutral_9s = table.freeze({
		id = "rbxassetid://74693971019054",
		sliceCenter = Rect.new(34, 20, 286, 44),
		defaultSliceScale = 0.82,
	}),
	roulette_track_9s = table.freeze({
		id = "rbxassetid://72956107715694",
		sliceCenter = Rect.new(24, 20, 232, 76),
		defaultSliceScale = 0.9,
	}),
	plate_frame_9s = table.freeze({
		id = "rbxassetid://94098692734149",
		sliceCenter = Rect.new(28, 22, 228, 74),
		defaultSliceScale = 1,
	}),
}
LaptopAssets.SLICES = table.freeze(SLICES)

--- Configures `img` (`ImageLabel` or `ImageButton`) as a 9-sliced image using `sliceKey`.
-- Panels and controls are drawn at display resolution, including in offline Studio sessions.
local C=Theme.Colors
local fills:{[string]:Color3}={
	panel_card_9s=C.Surface,panel_header_9s=C.SurfaceElevated,status_pill_9s=Theme.Club.Panel,
	tab_active_9s=C.Primary,tab_inactive_9s=C.SurfaceElevated,btn_green_9s=C.Success,
	btn_blue_9s=C.Primary,btn_gold_9s=C.WarningBg,btn_upgrade_9s=C.Primary,
}
function LaptopAssets.applySlice(img: ImageLabel | ImageButton, sliceKey: string, sliceScaleOverride: number?)
	local fill=fills[sliceKey]
	if fill then
		img.Image=""
		img.BackgroundTransparency=img.ImageTransparency
		img.BackgroundColor3=fill
		img.BorderSizePixel=0
		if not img:FindFirstChildOfClass("UICorner") and not string.match(img.Name,"^UpgradeRow_") and not string.match(img.Name,"^PlateCard_") then
			local corner=Instance.new("UICorner")
			corner.CornerRadius=Theme.Radii.Medium
			corner.Parent=img
		end
		if not img:FindFirstChildOfClass("UIGradient") then
			local light=Instance.new("UIGradient")
			light.Color=ColorSequence.new(Color3.new(1,1,1),Color3.fromHex("D2DDEB"))
			light.Rotation=90
			light.Parent=img
		end
		return
	end
	local spec = SLICES[sliceKey]
	if not spec then
		warn(`[LaptopAssets] Unknown slice key: {sliceKey}`)
		return
	end
	img.BackgroundTransparency = 1
	img.Image = spec.id
	img.ScaleType = Enum.ScaleType.Slice
	img.SliceCenter = spec.sliceCenter
	img.SliceScale = sliceScaleOverride or spec.defaultSliceScale
end

--- Helper to create a `TextLabel` with a clean offset dark drop-shadow label inside `parent`.
function LaptopAssets.createShadowedText(
	parent: Instance,
	name: string,
	props: {
		pos: UDim2?,
		size: UDim2?,
		anchor: Vector2?,
		font: Enum.Font?,
		text: string,
		color: Color3?,
		textSize: number?,
		xAlign: Enum.TextXAlignment?,
		yAlign: Enum.TextYAlignment?,
		zIndex: number?,
		truncate: Enum.TextTruncate?,
		textScaled: boolean?,
		wrapped: boolean?,
	}
): (TextLabel, TextLabel)
	local z = props.zIndex or 5
	local pos = props.pos or UDim2.fromScale(0, 0)
	local size = props.size or UDim2.fromScale(1, 1)
	local anchor = props.anchor or Vector2.new(0, 0)
	local font = props.font or Enum.Font.GothamBlack
	local textSize = props.textSize or 16
	local xAlign = props.xAlign or Enum.TextXAlignment.Center
	local yAlign = props.yAlign or Enum.TextYAlignment.Center

	local shadow = Instance.new("TextLabel")
	shadow.Name = `{name}_Shadow`
	shadow.BackgroundTransparency = 1
	shadow.AnchorPoint = anchor
	shadow.Position = UDim2.new(pos.X.Scale, pos.X.Offset + 1, pos.Y.Scale, pos.Y.Offset + 2)
	shadow.Size = size
	shadow.Font = font
	shadow.Text = props.text
	shadow.TextColor3 = Color3.fromRGB(6, 10, 18)
	shadow.TextTransparency = 0.58
	shadow.TextSize = textSize
	shadow.TextXAlignment = xAlign
	shadow.TextYAlignment = yAlign
	shadow.TextScaled = props.textScaled == true
	shadow.TextWrapped = props.wrapped == true
	if props.truncate then
		shadow.TextTruncate = props.truncate
	end
	shadow.ZIndex = z
	shadow.Parent = parent

	local main = Instance.new("TextLabel")
	main.Name = name
	main.BackgroundTransparency = 1
	main.AnchorPoint = anchor
	main.Position = pos
	main.Size = size
	main.Font = font
	main.Text = props.text
	main.TextColor3 = props.color or Color3.fromRGB(255, 255, 255)
	main.TextSize = textSize
	main.TextXAlignment = xAlign
	main.TextYAlignment = yAlign
	main.TextScaled = props.textScaled == true
	main.TextWrapped = props.wrapped == true
	if props.truncate then
		main.TextTruncate = props.truncate
	end
	main.ZIndex = z + 1
	main.Parent = parent

	return main, shadow
end

--- Updates both a primary `TextLabel` and its paired drop-shadow label synchronously.
function LaptopAssets.setShadowedText(main: TextLabel?, shadow: TextLabel?, text: string, color: Color3?)
	if main then
		main.Text = text
		if color then
			main.TextColor3 = color
		end
	end
	if shadow then
		shadow.Text = text
	end
end

return table.freeze(LaptopAssets)
