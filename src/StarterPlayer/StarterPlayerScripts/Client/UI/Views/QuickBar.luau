--!strict
local ui=script.Parent.Parent
local art=require(ui.ReferenceArt)
local K=require(script.Parent.DashboardKit)
local Theme=require(ui.Theme)
local Plates=require(ui.Components.GostPlateWidget)
local me=game:GetService("Players").LocalPlayer
local input=game:GetService("UserInputService")
local audio=require(ui.Parent.Controllers.AudioController)
local dark=Color3.fromHex("1D1F24")
local edge=Color3.fromHex("666A72")
local green=Color3.fromHex("379E49")
local blue=Color3.fromHex("2874B2")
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
	local profile=action(stats,4,-10,214,47,dark,function() route("Profile") end)
	local face=profile:FindFirstChild("VisualBody")
	if face and face:IsA("Frame") then face.Visible=false end
	local luck=text(profile,28,2,176,20,"",K.mint,14)
	local prestige=text(profile,28,23,176,20,"",K.gold,14)
	luck.TextXAlignment=Enum.TextXAlignment.Left
	prestige.TextXAlignment=Enum.TextXAlignment.Left
	art(profile,61,4,0,22,22,7)
	art(profile,62,4,23,21,21,7)
	local function meter(y:number,id:number,color:Color3)
		art(stats,id,9,y-3,22,23,4)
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
	local function watch(character:Model)
		local h=character:WaitForChild("Humanoid",10) :: Humanoid?
		if not h or me.Character~=character then return end
		local function update()
			if me.Character~=character then return end
			set(hp,h.Health,h.MaxHealth)
			hpText.Text=if h.Health<h.MaxHealth then math.ceil(h.Health).." / "..math.ceil(h.MaxHealth) else ""
		end
		h.HealthChanged:Connect(update)
		h:GetPropertyChangedSignal("MaxHealth"):Connect(update)
		update()
	end
	me.CharacterAdded:Connect(watch)
	if me.Character then task.spawn(watch,me.Character) end

	local current=K.box(bar,230,2,224,126,Color3.fromHex("292A2E"),9,edge)
	local selected:any=nil
	local installed=""
	local pinned:string?=nil
	local latest:any=nil
	local title=text(current,4,3,216,20,"ТЕКУЩИЙ НОМЕР",white,14)
	local hero=action(current,6,24,212,61,dark,function()
		route(if selected then "Plate:"..selected.id else "Collection")
	end)
	local empty=text(hero,7,0,198,61,"ВЫБРАТЬ НОМЕР",K.muted,14)
	art(hero,72,5,4,18,53,6)
	art(hero,73,189,4,18,54,6)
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
	art(roll,50,5,4,37,33,7)
	local rollText=text(roll,42,2,121,19,"ВЫБИТЬ НОМЕР",white,13)
	local cost=text(roll,42,20,121,19,"",Color3.fromHex("DBFFB5"),13)
	local tune=action(tools,0,47,168,33,blue,function() route("Upgrades") end)
	art(tune,66,4,3,29,26,7)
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
		local mark=art(slot,70,44,-4,15,20,10) or text(slot,40,0,20,16,"V",K.mint,12)
		mark.Name="Mounted"
		mark.Visible=false
		text(slot,3,15,54,43,"+",K.muted,23).Name="Empty"
	end
	local keys={Enum.KeyCode.One,Enum.KeyCode.Two,Enum.KeyCode.Three,Enum.KeyCode.Four,Enum.KeyCode.Five,Enum.KeyCode.Six}
	input.InputBegan:Connect(function(event,processed)
		if processed or not parent.Enabled or not bar.Visible or input:GetFocusedTextBox() then return end
		local idx=table.find(keys,event.KeyCode)
		if idx and values[idx] then selectSlot(idx) end
	end)
	local wallet=K.box(bar,1065,40,215,88,dark)
	wallet.BackgroundTransparency=1
	K.box(wallet,0,10,1,68,edge)
	local cashBox=K.box(wallet,9,10,196,31,Color3.fromHex("14161B"),6)
	art(cashBox,76,4,2,30,26,5)
	local cash=text(cashBox,37,0,154,31,"",K.mint,19)
	cash.TextXAlignment=Enum.TextXAlignment.Left
	local garage=action(wallet,9,47,122,33,dark,function() route("Teleport") end)
	art(garage,53,4,5,26,22,7)
	local garageText=text(garage,31,1,89,31,"В БОКС",K.gold,13)
	local settings=action(wallet,136,47,33,33,dark,function() route("Settings") end)
	if not art(settings,68,4,4,24,24,7) then text(settings,0,0,33,33,"...",white,14) end
	local automatic=action(wallet,174,47,32,33,dark,auto)
	local indicator=text(automatic,0,0,32,33,"A",K.muted,18)
	local buff=text(bar,0,0,485,26,"",K.gold,14)
	buff.AnchorPoint=Vector2.new(.5,1)
	buff.Position=UDim2.new(.5,0,0,-3)

	local compact=false
	local function resize(v:Vector2)
		compact=v.X<945 or v.Y<470
		local portrait=v.Y>v.X
		stats.Visible=not compact
		shelf.Visible=not compact
		local width=if compact then 630 else 1280
		local k=if compact then math.clamp((v.X-(if portrait then 14 else 198))/width,.46,1) else math.min(v.X/width,1.42)
		bar.Size=UDim2.fromOffset(width,128)
		scale.Scale=k
		if latest then prestige.Text=(if compact then "Профиль   /   " else "Престиж   ").."LVL "..(latest.level or 1) end
		local stripWidth=if compact then width else v.X/k
		strip.Size=UDim2.fromOffset(stripWidth,88)
		strip.Position=UDim2.fromOffset((width-stripWidth)/2,40)
		rule.Size=UDim2.fromOffset(stripWidth,2)
		current.Position=UDim2.fromOffset(if compact then 4 else 230,2)
		tools.Position=UDim2.fromOffset(if compact then 238 else 465,40)
		wallet.Position=UDim2.fromOffset(if compact then 414 else 1065,40)
		if compact then
			profile.Parent=wallet
			profile.Position=UDim2.fromOffset(4,-35)
			profile.Size=UDim2.fromOffset(210,44)
			luck.Visible=false
			prestige.Position=UDim2.fromOffset(25,1)
			for _,child in profile:GetChildren() do
				if child:IsA("ImageLabel") then child.Visible=false end
			end
		else
			profile.Parent=stats
			profile.Position=UDim2.fromOffset(4,-10)
			profile.Size=UDim2.fromOffset(214,47)
			luck.Visible=true
			prestige.Position=UDim2.fromOffset(28,23)
			for _,child in profile:GetChildren() do
				if child:IsA("ImageLabel") then child.Visible=true end
			end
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
		rollText.Text=if m.selectedRollCount>1 then "ВЫБИТЬ x"..m.selectedRollCount else "ВЫБИТЬ НОМЕР"
		luck.Text=string.format("Удача  x%.2f",m.luck or 1)
		prestige.Text=(if compact then "Профиль   /   " else "Престиж   ").."LVL "..(m.level or 1)
		set(space,m.maxCollection-m.collectionCount,m.maxCollection)
		spaceText.Text="Свободно  "..(m.maxCollection-m.collectionCount).." / "..m.maxCollection
		set(xpFill,m.xp or 0,m.xpForNextLevel or 1)
		xpText.Text="XP  "..Theme.formatNumber(m.xp or 0).." / "..Theme.formatNumber(m.xpForNextLevel or 1)
		indicator.TextColor3=if m.autoRollActive then K.mint else K.muted
		buff.Text=if m.preserveBuffVisible then m.preserveBuffText elseif m.autoRollActive then "Автокрутка включена" else ""
	end
	me:GetAttributeChangedSignal("DisplayedPlateId"):Connect(function() if latest then render(latest) end end)
	return {frame=bar,resize=resize,render=render}
end
