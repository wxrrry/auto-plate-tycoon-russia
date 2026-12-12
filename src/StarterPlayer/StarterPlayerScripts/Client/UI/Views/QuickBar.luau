--!strict
local ui=script.Parent.Parent
local art=require(ui.ReferenceArt)
local K=require(script.Parent.DashboardKit)
local Theme=require(ui.Theme)
local Plates=require(ui.Components.GostPlateWidget)
local me=game:GetService("Players").LocalPlayer
local input=game:GetService("UserInputService")
local audio=require(ui.Parent.Controllers.AudioController)
local dark=K.base
local edge=K.line
local green=Theme.Colors.Success
local blue=Theme.Colors.Primary
local white=K.white

return function(parent:ScreenGui,route:(string)->(),auto:()->())
	local bar=K.box(parent,0,0,1280,128,dark)
	bar.Name="Dashboard"
	bar.BackgroundTransparency=1
	bar.Position=UDim2.fromScale(.5,1)
	bar.AnchorPoint=Vector2.new(.5,1)
	local scale=Instance.new("UIScale",bar)
	local strip=K.box(bar,0,40,1280,88,dark)
	strip.BackgroundTransparency=.11
	local rule=K.box(strip,0,0,1280,2,edge)
	local function text(host:Instance,x:number,y:number,w:number,h:number,value:string,color:Color3,size:number)
		local t=K.text(host,x,y,w,h,value,color,size,true)
		t.TextStrokeTransparency=.24
		t.ZIndex=7
		return t
	end
	local function action(host:Instance,x:number,y:number,w:number,h:number,color:Color3,fn:()->())
		local button=K.button(host,x,y,w,h,"",color,fn)
		button.Name="HudAction"
		return button
	end
	local stats=K.box(bar,0,0,228,128,dark)
	stats.BackgroundTransparency=1
	local profile=action(stats,4,-10,156,47,dark,function() route("Luck") end)
	local face=profile:FindFirstChild("VisualBody")
	if face and face:IsA("Frame") then face.Visible=false end
	local luck=text(profile,28,2,122,20,"Удача",K.mint,14)
	local prestige=text(profile,28,23,122,20,"Престиж",K.gold,14)
	luck.TextXAlignment=Enum.TextXAlignment.Left
	prestige.TextXAlignment=Enum.TextXAlignment.Left
	art(profile,"clover",4,0,22,22,7)
	art(profile,"trophy",4,23,21,21,7)
	local account=K.button(stats,164,-9,54,44,"Я",K.raised,function() route("Profile") end)
	account.Name="Профиль"
	if art(account,"passport",8,3,38,38,7) then
		local label=account:FindFirstChild("Label",true)
		if label and label:IsA("TextLabel") then label.Visible=false end
	end
	local detail=K.surface(stats,6,-112,254,96)
	detail.Visible=false detail.ZIndex=12
	local sources=text(detail,8,6,238,84,"Удача",K.white,15)
	sources.TextWrapped=true
	profile.MouseEnter:Connect(function() detail.Visible=true end)
	profile.MouseLeave:Connect(function() detail.Visible=false end)
	local previous:number?=nil
	local function meter(y:number,id:number,color:Color3)
		art(stats,({"gift","bag","trophy"})[id-62],9,y-3,22,23,4)
		local track=K.box(stats,35,y,183,17,dark,5,edge)
		local fill=K.box(track,1,1,181,15,color,4)
		local gradient=Instance.new("UIGradient",fill)
		gradient.Rotation=90
		gradient.Color=ColorSequence.new(white,Color3.fromHex("A9AFBC"))
		return fill,text(track,1,0,181,17,"",white,12)
	end
	local hp,hpText=meter(52,63,Color3.fromHex("ED4445"))
	local space,spaceText=meter(76,64,Color3.fromHex("28B8F3"))
	local xpFill,xpText=meter(100,65,K.gold)
	local function set(fill:Frame,value:number,total:number)
		fill.Size=UDim2.fromOffset(math.round(181*math.clamp(value/math.max(1,total),0,1)),15)
	end
	local links:{RBXScriptConnection}={}
	local function bind(signal:RBXScriptSignal,fn:any)
		table.insert(links,signal:Connect(fn))
	end
	bar.Destroying:Connect(function()
		for _,link in links do link:Disconnect() end
	end)
	local function watch(character:Model)
		local h=character:WaitForChild("Humanoid",10) :: Humanoid?
		if not h or not bar.Parent or me.Character~=character then return end
		local function update()
			if not bar.Parent or me.Character~=character then return end
			set(hp,h.Health,h.MaxHealth)
			hpText.Text=if h.Health<h.MaxHealth then math.ceil(h.Health).." / "..math.ceil(h.MaxHealth) else ""
		end
		h.HealthChanged:Connect(update)
		h:GetPropertyChangedSignal("MaxHealth"):Connect(update)
		update()
	end
	bind(me.CharacterAdded,watch)
	if me.Character then task.spawn(watch,me.Character) end

	local current=K.box(bar,230,2,224,126,K.raised,9,edge)
	local selected:any=nil
	local installed=""
	local pinned:string?=nil
	local latest:any=nil
	local title=text(current,4,3,216,20,"ТЕКУЩИЙ НОМЕР",white,14)
	local hero=action(current,6,24,212,61,dark,function()
		route(if selected then "Plate:"..selected.id else "Collection")
	end)
	local empty=text(hero,7,0,198,61,"ВЫБРАТЬ НОМЕР",K.muted,14)


	local remove=action(current,8,90,75,29,K.raised,function()
		if installed~="" then route("Mount:") end
	end)
	local removeText=text(remove,1,0,73,29,"СНЯТЬ",white,12)
	local equip=action(current,89,90,128,29,green,function()
		if not selected then route("Collection")
		elseif selected.id~=installed then route("Mount:"..selected.id)
		else route("Plate:"..selected.id) end
	end)
	local equipText=text(equip,3,0,122,29,"НА АВТО",white,11)
	local tools=K.box(bar,465,40,168,88,dark)
	tools.BackgroundTransparency=1
	local roll=action(tools,0,0,168,42,green,function() route("Roll") end)
	art(roll,"dice",5,4,37,33,7)
	local rollText=text(roll,42,2,121,19,"ВЫБИТЬ НОМЕР",white,13)
	local cost=text(roll,42,20,121,19,"",Color3.fromHex("DBFFB5"),13)
	local tune=action(tools,0,47,168,33,blue,function() route("Upgrades") end)
	art(tune,"tune",4,3,29,26,7)
	text(tune,32,1,133,31,"УЛУЧШЕНИЯ",white,13)

	local shelf=K.box(bar,644,52,410,66,dark)
	shelf.BackgroundTransparency=1
	local slots:{TextButton}={}
	local values:{[number]:any}={}
	local function display(host:TextButton,p:any,w:number,h:number,y:number)
		local old=host:FindFirstChild("Preview")
		if old then old:Destroy() end
		if not p then return end
		local preview=Plates.create({width=w,height=h,letters=p.letters,digits=p.digits,region=p.region,
			rarity=p.rarity,plateType=p.plateType,showFooter=false,showStarBadge=false,zIndex=8})
		preview.root.Name="Preview"
		preview.root.Position=UDim2.new(.5,-math.floor(w/2),0,y)
		preview.root.Parent=host
	end
	local function choose(p:any)
		local changed=(selected and selected.id)~=(p and p.id)
		selected=p
		if changed then display(hero,p,160,43,9) end
		empty.Visible=not p
		local equipped=p and installed==p.id
		title.Text=if equipped then "НОМЕР НА АВТО" else "ТЕКУЩИЙ НОМЕР"
		equipText.Text=if not p then "КОЛЛЕКЦИЯ" elseif equipped then "ОТКРЫТЬ" else "УСТАНОВИТЬ НА АВТО"
		removeText.TextColor3=if installed=="" then edge else white
		remove.Interactable=installed~=""
		for i,slot in slots do
			local item=values[i]
			local active=p and item and item.id==p.id
			local outline=slot:FindFirstChild("SlotOutline") :: UIStroke
			outline.Color=if active then K.gold elseif item then Theme.getRarityColor(item.rarity) else edge
			outline.Thickness=if active then 2.6 else 1.4
			local mark=slot:FindFirstChild("Mounted") :: GuiObject
			mark.Visible=item~=nil and item.id==installed
		end
	end
	local function selectSlot(i:number)
		local item=values[i]
		if not item then route("Collection") return end
		audio.cue("tab")
		pinned=item.id
		choose(item)
	end
	for i=1,6 do
		local slot=action(shelf,(i-1)*70,0,60,65,dark,function() selectSlot(i) end)
		slots[i]=slot
		local stroke=Theme.addStroke(slot,edge,1.5,0)
		stroke.Name="SlotOutline"
		Theme.addCorner(slot,UDim.new(0,7))
		text(slot,3,1,13,16,tostring(i),white,13)
		local mark=text(slot,40,0,20,16,"V",K.mint,12)
		mark.Name="Mounted"
		mark.Visible=false
		text(slot,3,15,54,43,"+",K.muted,23).Name="Empty"
	end
	local keys={Enum.KeyCode.One,Enum.KeyCode.Two,Enum.KeyCode.Three,Enum.KeyCode.Four,Enum.KeyCode.Five,Enum.KeyCode.Six}
	bind(input.InputBegan,function(event,processed)
		if processed or not parent.Enabled or not bar.Visible or input:GetFocusedTextBox() then return end
		local idx=table.find(keys,event.KeyCode)
		if idx and values[idx] then selectSlot(idx) end
	end)
	local wallet=K.box(bar,1065,40,215,88,dark)
	wallet.BackgroundTransparency=1
	K.box(wallet,0,10,1,68,edge)
	local cashBox=K.box(wallet,9,10,196,31,Color3.fromHex("14161B"),6)
	art(cashBox,"money",4,2,30,26,5)
	local cash=text(cashBox,37,0,154,31,"",K.mint,19)
	cash.TextXAlignment=Enum.TextXAlignment.Left
	local garage=action(wallet,9,47,122,33,dark,function() route("Teleport") end)
	art(garage,"key",4,5,26,22,7)
	local garageText=text(garage,31,1,89,31,"В БОКС",K.gold,13)
	local settings=action(wallet,136,47,33,33,dark,function() route("Settings") end)
	if not art(settings,"settings",4,4,24,24,7) then text(settings,0,0,33,33,"Меню",white,14) end
	local automatic=action(wallet,174,47,32,33,dark,auto)
	local indicator=text(automatic,0,0,32,33,"A",K.muted,18)
	local buff=text(bar,0,0,485,26,"",K.gold,14)
	buff.AnchorPoint=Vector2.new(.5,1)
	buff.Position=UDim2.new(.5,0,0,-3)

	local compact=false
	local touch=Theme.Layout.Touch
	local pocket=K.surface(bar,0,0,0,0)
	pocket.Size=UDim2.fromScale(1,1)
	pocket.Name="CompactDashboard"
	local amount=text(pocket,0,0,0,26,"",K.mint,Theme.Type.Body)
	amount.Size=UDim2.new(.55,0,0,26)
	local level=text(pocket,0,0,0,26,"",K.gold,Theme.Type.Caption)
	level.Position=UDim2.fromScale(.55,0)
	level.Size=UDim2.new(.45,0,0,26)
	local function shortcut(n:number,icon:string,caption:string,fn:()->())
		local button=K.button(pocket,0,0,touch,touch,caption,K.raised,fn)
		button.Position=UDim2.new(if n<2 then 0 else 1,(if n<2 then n else n-4)*(touch+4)+4,0,26)
		if art(button,icon,6,6,touch-12,touch-12,7) then
			local visual=button:FindFirstChild("VisualBody")
			local face=visual and visual:FindFirstChild("Face")
			local label=face and face:FindFirstChild("Label")
			if label and label:IsA("TextLabel") then label.Visible=false end
		end
		return button
	end
	shortcut(0,"passport","Я",function() route("Profile") end)
	local charm=shortcut(1,"clover","Удача",function() route("Luck") end)
	charm.Name="Удача"
	local turbo=shortcut(2,"icon_auto_turbo","Авто",auto)
	local ring=Theme.addStroke(turbo,K.mint,2,1)
	shortcut(3,"settings","Меню",function() route("Settings") end)
	local spin=action(pocket,100,26,0,touch,green,function() route("Roll") end)
	spin.Size=UDim2.new(1,-200,0,touch)
	local caption=text(spin,3,0,0,touch,"",white,Theme.Type.Body)
	caption.Size=UDim2.new(1,-6,1,0)
	local function resize(v:Vector2)
		compact=Theme.isCompact(v)
		for _,part in {stats,shelf,strip,current,tools,wallet} do part.Visible=not compact end
		pocket.Visible=compact
		if compact then
			scale.Scale=1
			local margin=if v.X>v.Y then 200 else Theme.Layout.Margin
			local width=math.clamp(v.X-margin,math.min(284,v.X-12),Theme.Layout.CompactLimit)
			bar.Size=UDim2.fromOffset(width,touch+30)
			buff.Size=UDim2.fromOffset(width,24)
		else
			local k=math.min(v.X/1280,1.42)
			scale.Scale=k
			bar.Size=UDim2.fromOffset(1280,128)
			buff.Size=UDim2.fromOffset(485,26)
			local width=v.X/k
			strip.Size=UDim2.fromOffset(width,88)
			strip.Position=UDim2.fromOffset((1280-width)/2,40)
			rule.Size=UDim2.fromOffset(width,2)
		end
	end
	local function render(m:any)
		if latest and latest.carPlateId~=m.carPlateId and m.carPlateId and m.carPlateId~="" then pinned=m.carPlateId end
		latest=m
		installed=m.carPlateId or me:GetAttribute("DisplayedPlateId") or ""
		local pick,attached=nil,nil
		for _,p in m.plates do
			if p.id==pinned then pick=p end
			if p.id==installed then attached=p end
		end
		if not pick then pinned=nil end
		if not attached then installed="" end
		for i,slot in slots do
			local item=m.plates[#m.plates-i+1]
			if (values[i] and values[i].id)~=(item and item.id) then
				display(slot,item,54,16,25)
				values[i]=item
			end
			local plus=slot:FindFirstChild("Empty") :: TextLabel
			plus.Visible=not item
		end
		choose(pick or attached or values[1])
		cash.Text=Theme.formatCurrency(m.balance)
		garageText.Text=if m.garageNumber then "БОКС "..m.garageNumber else "В БОКС"
		cost.Text=Theme.formatCurrency(m.rollCost)
		amount.Text=cash.Text
		level.Text=string.format("Удача ×%.3f   /   Ур. %d",m.luck or 1,m.level or 1)
		caption.Text="ВЫБИТЬ\n"..cost.Text
		ring.Transparency=if m.autoRollActive then 0 else 1
		rollText.Text=if m.selectedRollCount>1 then "ВЫБИТЬ x"..m.selectedRollCount else "ВЫБИТЬ НОМЕР"
		local value=m.luck or 1
		luck.Text=string.format("Удача  ×%.3f",value)
		if m.luckInfo then
			local a=m.luckInfo
			sources.Text=string.format("База ×%g    •    Ночь ×%g\nСтена +%g%%    •    Авто +%g%%\nЧай +%g%%    •    Буст ×%g\nНажми для всех бонусов",a.base,a.night,a.wall*100,a.car*100,a.tea*100,a.boost)
		end
		if previous and math.abs(value-previous)>.00001 then
			local diff=value-previous
			local delta=text(bar,0,0,146,34,string.format("%+.3f",diff),if diff>0 then K.mint else K.gold,22)
			delta.ZIndex=15
			delta.Position=UDim2.new(if compact then .5 else 0,if compact then -73 else 0,0,-36)
			local fade=game:GetService("TweenService"):Create(delta,TweenInfo.new(Theme.Motion.Pulse,Theme.Motion.Ease,Theme.Motion.Direction),{
				Position=delta.Position-UDim2.fromOffset(0,42),TextTransparency=1,TextStrokeTransparency=1})
			fade.Completed:Once(function() delta:Destroy() end)
			fade:Play()
		end
		previous=value
		prestige.Text="Престиж   ".."LVL "..(m.level or 1)
		set(space,m.maxCollection-m.collectionCount,m.maxCollection)
		spaceText.Text="Свободно  "..(m.maxCollection-m.collectionCount).." / "..m.maxCollection
		set(xpFill,m.xp or 0,m.xpForNextLevel or 1)
		xpText.Text="XP  "..Theme.formatNumber(m.xp or 0).." / "..Theme.formatNumber(m.xpForNextLevel or 1)
		indicator.TextColor3=if m.autoRollActive then K.mint else K.muted
		buff.Text=if m.preserveBuffVisible then m.preserveBuffText elseif m.autoRollActive then "Автокрутка включена" else ""
	end
	bind(me:GetAttributeChangedSignal("DisplayedPlateId"),function() if latest then render(latest) end end)
	return {frame=bar,resize=resize,render=render}
end
