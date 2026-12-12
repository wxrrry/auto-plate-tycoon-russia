--!strict
local A = require(script.Parent.Kit)
local K, T, L, button = A.K, A.T, A.L, A.button
local Widgets = require(script.Parent.Parent.Components.UiWidgets)
local Config = require(A.config.Workshop)
local preview = require(script.Parent.WorkshopPreview)

local hints: {[string]: string} = {
	front = "Фасад приносит доход, пока ты в игре.",
	floor = "Скидка действует на каждую крутку.",
	light = "Бонус учитывается в шансах на редкие номера.",
	bench = "Мастерская повышает цену продажи номеров.",
	gallery = "Размести номера на стене через компьютер.",
	lift = "Выбери авто. Со второго уровня работает пульт у стойки.",
}

local function summary(c: any, levels: Config.LevelsMap): number
	local w = c.w
	local rank = Config.rank(levels)
	local total = Config.total(levels)
	local income, _, wall = Config.income(c.s)
	local count = #Config.zones * #Config.thresholds
	local narrow = w < 470
	local h = if narrow then 106 else 68
	local panel = K.surface(c.host,0,0,w,h)
	local split = if narrow then w else math.floor(w*.53)
	A.art(panel,"garage",8,8,44,44,2)
	K.text(panel,58,4,split-127,27,"УР. "..rank.."   "..Config.ranks[rank],K.white,19)
	K.text(panel,split-69,4,58,27,total.." / "..count,K.gold,16,true)
	A.bar(panel,58,37,split-72,total/count,K.gold)
	local x = if narrow then 10 else split+10
	local y = if narrow then 53 else 6
	K.text(panel,x,y,w-x-10,23,string.format("+%g ₽/с   •   стена %g ₽/с",income,wall),K.mint,18,true)
	K.text(panel,x,y+23,w-x-10,21,"Выплата каждые "..Config.interval.." секунд",K.muted,14,true)
	return h + L.Gap
end

local function areas(c: any, y: number, levels: Config.LevelsMap): number
	local w, q = c.w, c.q
	local cols = if w >= 750 then 6 elseif w >= 300 then 3 else 2
	local width = math.floor((w - (cols-1)*L.Gap)/cols)
	local compact = cols < 6
	local h = if compact then 69 else 98
	for i, zone in Config.zones do
		local active = i == q.zone
		local current = levels[zone.id]
		local x = ((i-1)%cols)*(width+L.Gap)
		local top = y+math.floor((i-1)/cols)*(h+L.Gap)
		local handle = Widgets.createButton({
			name = zone.id, text = zone.title, size = UDim2.fromOffset(width,h),
			bgColor = if active then K.raised else T.Club.Panel,
			borderColor = if active then K.gold else K.line,
			textColor = if active then K.gold else K.white, textSize = 16,
		})
		local tap = handle.button
		tap.Position = UDim2.fromOffset(x,top)
		tap.Parent = c.host
		local panel = handle.label.Parent :: Instance
		handle.label.Position = UDim2.fromOffset(4,h-36)
		handle.label.Size = UDim2.fromOffset(width-8,20)
		local icon = if compact then 27 else 48
		A.art(panel,zone.icon,(width-icon)/2,4,icon,icon,2)
		local barW = math.floor((width-24)/3)
		for j = 1,3 do
			local color = if j <= current then K.mint elseif j == current+1 and active then K.gold else K.line
			K.box(panel,8+(j-1)*(barW+4),h-12,barW,5,color,3)
		end
		tap.Activated:Connect(function()
			q.zone = i
			q.before = false
			c.draw()
		end)
	end
	return y+math.ceil(#Config.zones/cols)*(h+L.Gap)
end

return function(c: any): number
	local w, q, d = c.w, c.q, c.d
	q.zone = q.zone or 1
	local zone = Config.zones[q.zone]
	local levels = d.workshop
	local level = levels[zone.id]
	local complete = level == #zone.tiers
	local tier = if complete then level else level+1
	local prior = tier-1
	local showBefore = q.before == true
	local y = areas(c,summary(c,levels),levels)
	local stacked = w < 706
	local side = if stacked then w else math.clamp(math.floor(w*.36),304,382)
	local width = if stacked then w else w-side-L.Gap
	local height = if stacked then math.clamp(math.floor(width*.57),166,300) else 304
	local frame = K.box(c.host,0,y,width,height,K.base,L.Radius,K.line)
	preview(frame,width,height,zone,d,if showBefore then prior else tier)
	local tag = K.box(frame,8,8,118,26,T.Club.Ink,L.Gap)
	K.text(tag,4,0,110,26,if showBefore then (if complete then "ДО" else "СЕЙЧАС") else (if complete then "СЕЙЧАС" else "ПОСЛЕ"),K.gold,15,true)
	local right = K.surface(c.host,w-side,if stacked then y+height+L.Gap else y,side,304)
	K.text(right,14,9,side-96,24,zone.title,K.ice,17)
	K.text(right,side-78,9,64,24,level.." / "..#zone.tiers,K.gold,17,true)
	K.text(right,14,36,side-28,32,zone.tiers[tier],K.white,24)
	local example = K.box(right,12,74,side-24,60,T.Club.Ink,L.Gap)
	local current = if prior == 0 then "Базовая комплектация" else Config.effect(zone,prior)
	K.text(example,10,3,side-44,22,current,K.muted,15)
	K.text(example,10,26,side-44,29,Config.effect(zone,tier),K.mint,19)
	K.text(right,14,139,side-28,40,hints[zone.id],K.white,15).TextWrapped = true
	local half = (side-32)/2
	button(right,12,183,half,L.Touch,if complete then "Было" else "Сейчас",if showBefore then K.gold else K.raised,nil,function()
		q.before = true
		c.draw()
	end)
	button(right,20+half,183,half,L.Touch,if complete then "Сейчас" else "После",if showBefore then K.raised else K.gold,nil,function()
		q.before = false
		c.draw()
	end)
	local price = zone.costs[tier]
	local reason = if complete then "Максимальный уровень" else Config.reason(d,zone.id,tier)
	if not reason and c.s.balance < price then reason = "Нужно "..A.cash(price) end
	button(right,12,238,side-24,52,reason or "Улучшить за "..A.cash(price),A.c.Success,nil,function()
		c.confirm(zone.tiers[tier].." за "..A.cash(price).."?\n"..Config.effect(zone,tier),function()
			q.before = false
			c.act("renovate","",zone.id,tier)
		end)
	end,reason)
	local footer = y+304+L.Gap+(if stacked then height+L.Gap else 0)
	local short = w < 520
	local back = if short then (w-L.Gap)/2 else 116
	local rest = if short then back else (w-back-2*L.Gap)/2
	button(c.host,0,footer,back,L.Touch,"< Назад",K.raised,nil,function() c.nav("Garage") end)
	button(c.host,back+L.Gap,footer,rest,L.Touch,"В свой гараж",K.raised,if short then nil else "icon_teleport",c.travel)
	local bottom = if short then footer+L.Row else footer
	button(c.host,if short then 0 else w-rest,bottom,if short then w else rest,L.Touch,"Стеллажи и этажи",K.raised,"bench",function() c.nav("Equipment") end)
	return bottom+L.Touch
end
