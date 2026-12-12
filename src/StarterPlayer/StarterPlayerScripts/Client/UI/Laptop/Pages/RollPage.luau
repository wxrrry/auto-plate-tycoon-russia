--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local Workshop = require(ConfigFolder:WaitForChild("Workshop") :: ModuleScript)
local BasementConfig = require(ConfigFolder:WaitForChild("BasementConfig") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local LevelConfig = require(ConfigFolder:WaitForChild("LevelConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)

local UIFolder = script.Parent.Parent.Parent
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = UIFolder:WaitForChild("Components")
local GostPlateWidget = require(ComponentsFolder:WaitForChild("GostPlateWidget") :: ModuleScript)
local K=require(UIFolder.Views.DashboardKit)
local art=require(UIFolder.ReferenceArt)
local audio=require(UIFolder.Parent.Controllers.AudioController)
local window=require(script.Parent.Parent.LaptopWindow)
local widgets=require(ComponentsFolder.UiWidgets)
type ProfileSnapshot = GameTypes.ProfileSnapshot
type PlateRecord = GameTypes.PlateRecord
type GostPlateHandle = GostPlateWidget.GostPlateHandle

export type RollCallbacks = {
	onRollRequested: (count: number) -> (),
	onSelectBatchCount: (count: number) -> (),
	onOpenUpgrades: () -> (),
	onToggleAutoRoll: (nextEnabled: boolean) -> (),
	onToggleAutoSell: ((nextEnabled: boolean) -> ())?,
	onUseShopItem: ((itemId: string) -> ())?,
}

local SAMPLE_PLATES: { { letters: string, digits: string, region: string, rarity: string } } = {
	{ letters = "ВРК", digits = "418", region = "77", rarity = "Common" },
	{ letters = "АВК", digits = "101", region = "77", rarity = "Uncommon" },
	{ letters = "МСУ", digits = "341", region = "199", rarity = "Common" },
	{ letters = "АКВ", digits = "586", region = "78", rarity = "Common" },
	{ letters = "ВКМ", digits = "120", region = "77", rarity = "Common" },
	{ letters = "ОЕК", digits = "342", region = "799", rarity = "Common" },
	{ letters = "АВК", digits = "300", region = "77", rarity = "Uncommon" },
	{ letters = "ААВ", digits = "112", region = "77", rarity = "Common" },
}

local RARITY_BANNER_INFO: { [string]: { label: string, tint: Color3 } } = {
	Common = { label = "ОБЫЧНЫЙ (COMMON)", tint = Color3.fromRGB(186, 198, 214) },
	Uncommon = { label = "НЕОБЫЧНЫЙ (UNCOMMON)", tint = Color3.fromRGB(134, 239, 172) },
	Rare = { label = "РЕДКИЙ (RARE)", tint = Color3.fromRGB(125, 211, 252) },
	Epic = { label = "ЭПИЧЕСКИЙ (EPIC)", tint = Color3.fromRGB(216, 180, 254) },
	Legendary = { label = "ЛЕГЕНДАРНЫЙ (БЛАТНОЙ)", tint = Color3.new(1, 1, 1) },
	Mythic = { label = "СПЕЦСЕРИЯ / ЕКХ (MYTHIC)", tint = Color3.fromRGB(165, 243, 252) },
}

local ROULETTE_CELL_W = 116
local ROULETTE_CELL_H = 42
local ROULETTE_CELL_GAP = 6
local ROULETTE_PITCH = ROULETTE_CELL_W + ROULETTE_CELL_GAP
local ROULETTE_VIEWPORT_W = 682
local RollPage={}
local hero:GostPlateHandle
local banner:TextLabel
local accent:Frame
local rouletteTape:Frame?=nil
local rouletteTween:Tween?=nil
local rouletteToken=0
local rouletteRng=Random.new()
local fastRollMode=false
local refresh:((ProfileSnapshot,boolean,boolean,boolean)->())?

local function updateHeroShowcase(letters:string,digits:string,region:string,rarity:string,pop:boolean)
	local color=if rarity=="Legendary" then K.gold else Theme.getRarityColor(rarity)
	hero.setPlate(letters,digits,region,rarity,"РОССИЙСКАЯ ФЕДЕРАЦИЯ",color)
	local info=RARITY_BANNER_INFO[rarity]
	banner.Text=if info then info.label else rarity
	banner.TextColor3=if info and rarity~="Legendary" then info.tint else color:Lerp(K.white,.25)
	accent.BackgroundColor3=color
	if pop then
		local shine=Instance.new("UIScale",hero.root)
		shine.Scale=.87
		local tw=TweenService:Create(shine,TweenInfo.new(.3,Enum.EasingStyle.Back),{Scale=1})
		tw.Completed:Once(function() shine:Destroy() end)
		tw:Play()
		if window.isOpen() and window.getActivePage()=="Roll" then
			audio.cue(if (EconomyConfig.RARITY_RANK[rarity] or 1)>=4 then "rare" else "win")
		end
	end
end

local function populateRouletteStrip(items: { { letters: string, digits: string, region: string, rarity: string } })
	if not rouletteTape then
		return
	end
	for _, ch in rouletteTape:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
	for idx, spec in items do
		local xPos = (idx - 1) * ROULETTE_PITCH
		local rColor = Theme.getRarityColor(spec.rarity)
		local card = GostPlateWidget.create({
			width = ROULETTE_CELL_W,
			height = ROULETTE_CELL_H,
			letters = spec.letters,
			digits = spec.digits,
			region = spec.region,
			rarity = spec.rarity,
			showFooter = true,
			footerText = "О Р И Г И Н А Л",
			showStarBadge = false,
			glowColor = rColor,
			zIndex = 8,
		})
		card.root.Position = UDim2.fromOffset(xPos, 6)
		card.root.Parent = rouletteTape
	end
	rouletteTape.Size = UDim2.fromOffset(#items * ROULETTE_PITCH, 54)
end

local function buildRandomSamplePlate(): { letters: string, digits: string, region: string, rarity: string }
	return SAMPLE_PLATES[rouletteRng:NextInteger(1, #SAMPLE_PLATES)]
end

local function spinHorizontalRouletteTo(plate: PlateRecord, instant: boolean)
	if not rouletteTape then
		updateHeroShowcase(plate.letters, plate.digits, plate.region, plate.rarity, true)
		return
	end

	rouletteToken += 1
	local myToken = rouletteToken
	if rouletteTween then
		rouletteTween:Cancel()
		rouletteTween = nil
	end

	local totalCells = 19
	local targetIdx = 15
	local items = table.create(totalCells)
	for i = 1, totalCells do
		if i == targetIdx then
			items[i] = {
				letters = plate.letters,
				digits = plate.digits,
				region = plate.region,
				rarity = plate.rarity,
			}
		else
			items[i] = buildRandomSamplePlate()
		end
	end
	populateRouletteStrip(items)

	local centerOffset = ROULETTE_VIEWPORT_W / 2 - ((targetIdx - 1) * ROULETTE_PITCH + ROULETTE_CELL_W / 2)
	local startOffset = ROULETTE_VIEWPORT_W / 2 - (3 * ROULETTE_PITCH + ROULETTE_CELL_W / 2)

	if instant then
		rouletteTape.Position = UDim2.fromOffset(centerOffset, 0)
		updateHeroShowcase(plate.letters, plate.digits, plate.region, plate.rarity, true)
		return
	end

	banner.Text="ПЕЧАТАЕМ НОМЕР..."
	rouletteTape.Position = UDim2.fromOffset(startOffset, 0)

	local spinDuration = if fastRollMode then 0.35 else 1.25
	local tw = TweenService:Create(
		rouletteTape,
		TweenInfo.new(spinDuration, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Position = UDim2.fromOffset(centerOffset, 0) }
	)
	rouletteTween = tw
	for i,part in {0,.07,.15,.25,.38,.55,.78} do
		if not fastRollMode or i%2==1 then
			task.delay(part*spinDuration,function()
				if myToken==rouletteToken and window.isOpen() and window.getActivePage()=="Roll" then audio.cue("tick") end
			end)
		end
	end
	tw:Play()

	tw.Completed:Once(function()
		if rouletteToken ~= myToken then
			return
		end
		rouletteTween = nil
		updateHeroShowcase(plate.letters, plate.digits, plate.region, plate.rarity, true)
	end)
end

local function computeEffectiveCostMultiplier(snapshot: ProfileSnapshot): number
	local now = os.time()
	local lvlBonuses = LevelConfig.getBonusesForLevel(snapshot.level or 1)
	local preserveCostMult = 1.0
	if snapshot.cellarBuffs and snapshot.cellarBuffs.activeId and (snapshot.cellarBuffs.expiresAt or 0) > now then
		local spec = BasementConfig.getPreserve(snapshot.cellarBuffs.activeId)
		if spec then
			preserveCostMult = spec.rollCostMultiplier
		end
	end
	local shopDiscount = 0
	if snapshot.activeShopBuffs then
		for _, b in snapshot.activeShopBuffs do
			if (b.expiresAt or 0) > now and b.effectKind == "rollDiscount" then
				shopDiscount = math.max(shopDiscount, b.value or 0)
			end
		end
	end
	return math.max(0.35, (1 - lvlBonuses.rollDiscount - shopDiscount - Workshop.discount(snapshot)) * preserveCostMult)
end

local function findNextRecommendedUpgrade(snapshot: ProfileSnapshot): (string, number?)
	local bestTitle,bestPrice="Все улучшения макс.",math.huge
	for _, upgradeId in UpgradeConfig.UPGRADE_ORDER do
		local info = UpgradeConfig.getStatusForProfile(snapshot :: any, upgradeId)
		if info and info.isUnlocked and not info.isMaxLevel and info.nextCost then
			if info.nextCost<bestPrice then bestTitle,bestPrice=info.title,info.nextCost end
		end
	end
	return bestTitle, if bestPrice<math.huge then bestPrice else nil
end

function RollPage.mount(parent:ScrollingFrame,cb:RollCallbacks)
	if refresh then return end
	local main=K.surface(parent,6,5,720,460)
	local side=K.surface(parent,738,5,332,460)
	local function action(host:Frame,x:number,y:number,w:number,h:number,fn:()->())
		local handle=widgets.createButton({name="Action",text="",textSize=16,size=UDim2.fromOffset(w,h),bgColor=K.raised})
		handle.button.Position=UDim2.fromOffset(x,y)
		handle.button.Parent=host
		handle.label.Visible=true
		handle.button.Activated:Connect(fn)
		return handle
	end
	art(main,"roll",16,3,44,40,2)
	K.text(main,70,6,350,34,"ВЫДАЧА НОМЕРОВ",K.white,19)
	local collection=K.text(main,445,6,256,34,"",K.ice,15,true)
	local stage=K.box(main,16,46,688,172,Color3.fromHex("102333"),10,K.line)
	local wash=Instance.new("UIGradient",stage)
	wash.Color=ColorSequence.new(Color3.fromHex("B2BEDD"),K.white)
	wash.Rotation=90
	accent=K.box(stage,205,0,278,3,K.gold,2)
	banner=K.text(stage,18,6,652,28,"ПРИМЕР НОМЕРА",K.gold,16,true)
	hero=GostPlateWidget.create({width=396,height=108,letters="ВРК",digits="418",region="77",rarity="Common",
		showStarBadge=false,showFooter=true,footerText="РОССИЙСКАЯ ФЕДЕРАЦИЯ",zIndex=5})
	hero.root.AnchorPoint=Vector2.new(.5,.5)
	hero.root.Position=UDim2.fromOffset(344,99)
	hero.root.Parent=stage
	for i=1,5 do
		local w=i*15
		for _,x in {120-w,568} do
			K.box(stage,x,58+13*i,w,4,Theme.Club.Gold,2).BackgroundTransparency=.92-i*.105
		end
	end
	local reel=K.box(main,19,230,ROULETTE_VIEWPORT_W,54,K.base,0,K.line)
	reel.ClipsDescendants=true
	local tape=K.box(reel,0,0,1,54,K.base)
	tape.BackgroundTransparency=1
	rouletteTape=tape
	populateRouletteStrip(SAMPLE_PLATES)
	tape.Position=UDim2.fromOffset(341-4*ROULETTE_PITCH-58,0)
	for _,y in {227,282} do K.box(main,304,y,112,4,K.gold,2).ZIndex=12 end
	local busy,near,auto,sell,unlocked,sellUnlocked=false,false,false,false,false,false
	local maximum,chosen=1,1
	local rolls:{widgets.ButtonHandle}={}
	for i=1,5 do
		rolls[i]=action(main,17+(i-1)*76,300,68,44,function()
			if busy then return end
			if i>maximum then cb.onOpenUpgrades() elseif i~=chosen then cb.onSelectBatchCount(i) end
		end)
	end
	local fast:widgets.ButtonHandle
	local function speed()
		fast.setStyle(if fastRollMode then "Быстрая анимация" else "Обычная анимация",K.raised,K.white,K.line,true)
	end
	fast=action(main,402,300,301,44,function() fastRollMode=not fastRollMode speed() audio.cue("tab") end)
	speed()
	local go=action(main,17,359,422,68,function()
		if busy then return end
		if not near then window.teleport() return end
		audio.cue("roll")
		cb.onRollRequested(chosen)
	end)
	local automate=action(main,451,359,252,68,function()
		if busy then return end
		if not unlocked then cb.onOpenUpgrades()
		elseif not near and not auto then window.teleport()
		else cb.onToggleAutoRoll(not auto) end
	end)
	local hint=K.text(main,18,430,684,25,"",K.muted,13,true)
	art(side,2,16,6,42,34,2)
	K.text(side,67,6,250,34,"МАСТЕРСКАЯ",K.white,19)
	local photo=K.box(side,14,47,304,109,K.base,9,K.line)
	art(photo,"bench",8,5,288,99,2)
	local nextName=K.text(side,12,164,308,27,"",K.gold,18,true)
	local nextCost=K.text(side,12,193,308,24,"",K.muted,15,true)
	K.button(side,15,227,302,48,"Улучшить оборудование",Theme.Colors.Primary,cb.onOpenUpgrades)
	local sales=action(side,15,285,302,48,function()
		if busy then return end
		require(script.Parent.Parent.Parent.Parent.Controllers.DriveController).show("Sales")
	end)
	local storage=K.box(side,15,347,302,96,K.base,9,K.line)
	art(storage,"clover",8,0,42,38,2)
	K.text(storage,52,4,94,30,"УДАЧА",K.mint,14,true)
	local odds=K.button(storage,8,40,142,44,"Все шансы",Theme.Colors.Primary,function()
		require(script.Parent.Parent.Parent.Parent.Controllers.DriveController).show("Luck")
	end)
	local used=K.text(storage,162,9,130,26,"",K.ice,15,true)
	K.button(storage,156,40,136,44,"Мои номера",K.raised,function() window.setActivePage("Inventory") end)
	-- The reel always uses its original pitch. Clip equally at both ends on phones.
	local reelClip=K.box(main,0,0,1,1,K.base)
	reelClip.ClipsDescendants=true
	reelClip.Visible=false
	local stageScale=Instance.new("UIScale",stage)
	local layout=Theme.Layout
	window.responsive("Roll",function(page,w,move)
		reelClip.Visible=w>0
		stageScale.Scale=if w==0 then 1 else w/688
		if w==0 then return end
		local y=math.round(172*stageScale.Scale)+layout.Gap
		move(stage,page,0,0,688,172)
		move(reelClip,page,0,y,w,54)
		move(reel,reelClip,math.round((w-ROULETTE_VIEWPORT_W)/2),0,ROULETTE_VIEWPORT_W,54)
		y+=54+layout.Gap
		move(go.button,page,2,y,w-4,layout.Row)
		y+=layout.Row+layout.Gap
		for i,btn in rolls do
			move(btn.button,page,math.floor((i-1)*w/5)+2,y,math.floor(w/5)-4,layout.Touch)
		end
		y+=layout.Row
		move(hint,page,0,y,w,32)
		y+=36
		for _,btn in {automate,sales,fast} do
			move(btn.button,page,2,y,w-4,layout.Touch)
			y+=layout.Row
		end
		move(odds,page,2,y,w-4,layout.Touch)
		y+=layout.Row
		move(collection,page,0,y,w,30)
		page.CanvasSize=UDim2.fromOffset(0,y+36)
	end)
	local initial=true
	refresh=function(snapshot:ProfileSnapshot,active:boolean,pending:boolean,atDesk:boolean)
		busy,near,auto=pending,atDesk,active
		local count=#snapshot.plates
		if initial and count>0 then
			local p=snapshot.plates[count]
			updateHeroShowcase(p.letters,p.digits,p.region,p.rarity,false)
		end
		initial=false
		maximum=math.clamp(snapshot.upgrades.multiRoll,1,5)
		chosen=math.clamp(snapshot.automation.selectedRollCount or 1,1,maximum)
		unlocked=snapshot.unlocks.autoRoll and snapshot.upgrades.autoRoll>=1
		sellUnlocked=snapshot.unlocks.autoSell and snapshot.upgrades.autoSell>=1
		sell=sellUnlocked and snapshot.automation.autoSellEnabled
		local space=ProfileConfig.MAX_COLLECTION_SIZE-count
		used.Text="Свободно  "..space
		collection.Text="КОЛЛЕКЦИЯ    "..count.." / "..ProfileConfig.MAX_COLLECTION_SIZE
		local cost=EconomyConfig.getRollCost(chosen,computeEffectiveCostMultiplier(snapshot)) or EconomyConfig.ROLL_COST*chosen
		local enough=snapshot.balance>=cost
		local ready=space>=chosen and enough
		for i,btn in rolls do
			btn.setStyle("x"..i,if i==chosen then K.gold else K.raised,if i==chosen then K.base elseif i>maximum then K.muted else K.white,if i==chosen then K.gold else K.line,not pending)
		end
		go.setStyle(if pending then "ВЫДАЧА НОМЕРОВ" elseif not near then "ПЕРЕЙТИ К КОМПЬЮТЕРУ" else "ВЫБИТЬ  x"..chosen.."     "..Theme.formatCurrency(cost),
			if near then Theme.Colors.Success else Theme.Colors.Primary,K.white,nil,not pending and (not near or ready))
		automate.setStyle(if active then "ОСТАНОВИТЬ АВТО" elseif unlocked then "АВТОКРУТКА" else "ОТКРЫТЬ АВТОКРУТКУ",
			if active then Theme.Colors.Danger else K.gold,if active then K.white else K.base,nil,not pending)
		sales.setStyle(if sell then "Автопродажа  /  Вкл.  •  Настроить" elseif sellUnlocked then "Автопродажа  /  Выкл.  •  Настроить" else "Открыть автопродажу",
			if sell then Theme.Colors.Success else K.raised,K.white,K.line,not pending)
		hint.Text=if not near then "Выдача доступна за компьютером в своём гараже" elseif space<chosen then "Освободите место в коллекции" elseif not enough then "Не хватает "..Theme.formatCurrency(cost-snapshot.balance) elseif maximum<5 then "Доступно до x"..maximum.." за раз. Улучшите пресс для большей партии." else "Пресс улучшен до максимума"
		local name,price=findNextRecommendedUpgrade(snapshot)
		nextName.Text=name
		nextCost.Text=if price then "Следующий уровень   "..Theme.formatCurrency(price) else "Все уровни открыты"
	end
end

function RollPage.showServerRollResult(result: { [string]: any })
	local allPlates = (result.plates or {}) :: { PlateRecord }
	if #allPlates == 0 then
		return
	end

	local bestPlate = allPlates[1]
	local bestRank = EconomyConfig.RARITY_RANK[bestPlate.rarity] or 1
	for i = 2, #allPlates do
		local cand = allPlates[i]
		local r = EconomyConfig.RARITY_RANK[cand.rarity] or 1
		if r > bestRank then
			bestRank = r
			bestPlate = cand
		end
	end

	spinHorizontalRouletteTo(bestPlate, false)
end

function RollPage.render(snapshot:ProfileSnapshot,active:boolean,busy:boolean,near:boolean?,_garage:string?)
	if refresh then refresh(snapshot,active,busy,near==true) end
end
return RollPage
