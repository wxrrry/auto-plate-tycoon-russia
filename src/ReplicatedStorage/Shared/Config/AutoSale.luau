--!strict
local E = require(script.Parent.EconomyConfig)
local Rules = {}
function Rules.allowed(level:number, rarity:string):boolean
	local tier = E.AUTO_SELL_LEVELS[level]
	local spec = E.RARITIES[rarity]
	return tier ~= nil and spec ~= nil and spec.autoSellAllowed and tier.allowedRarities[rarity] == true
end
function Rules.apply(options:any, level:number, input:any):(boolean,string?)
	if input.autoSellEnabled == nil and input.autoSellRarities == nil and input.keepPatterns == nil
		and input.keepRegion == nil and input.autoSellLimit == nil then return true,nil end
	if level < 1 then return false,"AutoSellLocked" end
	local limit = input.autoSellLimit
	if limit ~= nil and (type(limit)~="number" or limit%1~=0 or limit<0 or limit>10000000) then
		return false,"Укажи целую сумму от 0 до 10 000 000"
	end
	local region = input.keepRegion
	if region ~= nil and (type(region)~="string" or (region~="" and not region:match("^%d%d%d?$"))) then
		return false,"Укажи две или три цифры региона"
	end
	if input.keepPatterns~=nil and type(input.keepPatterns)~="boolean" then return false,"InvalidSettings" end
	if input.autoSellEnabled~=nil and type(input.autoSellEnabled)~="boolean" then return false,"InvalidAutoSellEnabled" end
	local enabled = if input.autoSellEnabled==nil then options.autoSellEnabled else input.autoSellEnabled
	local map = input.autoSellRarities or options.autoSellRarities
	if input.autoSellRarities==false or type(map)~="table" then return false,"InvalidAutoSellRarities" end
	local selected:{[string]:boolean} = {}
	for id, flag in map do
		if type(id)~="string" or not E.RARITIES[id] or type(flag)~="boolean" then return false,"InvalidAutoSellRarities" end
		if flag then
			if not E.RARITIES[id].autoSellAllowed then return false,"RarityProtectedFromAutoSell" end
			if not Rules.allowed(level,id) then return false,"AutoSellLevelTooLowForRarity" end
			selected[id]=true
		end
	end
	if enabled and not next(selected) then return false,"Выбери хотя бы одну редкость" end
	options.autoSellRarities=selected
	options.autoSellEnabled=enabled
	if limit~=nil then options.autoSellLimit=limit end
	if region~=nil then options.keepRegion=region end
	if input.keepPatterns~=nil then options.keepPatterns=input.keepPatterns end
	return true,nil
end
function Rules.accept(options:any,level:number,plate:any,price:number):boolean
	if not options.autoSellEnabled or not options.autoSellRarities[plate.rarity] or not Rules.allowed(level,plate.rarity) then return false end
	if plate.paid or plate.locked or plate.placement or price<=0 then return false end
	if options.autoSellLimit>0 and price>options.autoSellLimit then return false end
	if options.keepRegion~="" and options.keepRegion==plate.region then return false end
	if options.keepPatterns then
		local digits=plate.digits
		if digits:sub(1,1)==digits:sub(3,3) or digits:sub(1,2)=="00" or digits:sub(2)=="00" then return false end
	end
	return true
end
return table.freeze(Rules)
