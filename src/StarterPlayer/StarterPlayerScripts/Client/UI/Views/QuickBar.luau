--!strict
local ui=script.Parent.Parent
local art=require(ui.ReferenceArt)
local K=require(script.Parent.DashboardKit)
local Theme=require(ui.Theme)
local Plates=require(ui.Components.GostPlateWidget)
local Widgets=require(ui.Components.UiWidgets)
local me=game:GetService("Players").LocalPlayer

return function(parent:ScreenGui,route:(string)->(),auto:()->())
	local bar=K.box(parent,0,0,1080,110,K.base)
	bar.Name="Dashboard"
	bar.BackgroundTransparency=1
	bar.Position=UDim2.new(.5,0,1,-12)
	bar.AnchorPoint=Vector2.new(.5,1)
	local scale=Instance.new("UIScale",bar)
	local driver=K.surface(bar,0,0,236,110)
	K.avatar(driver,me.UserId,12,12,48)
	local level=K.text(driver,70,10,154,21,"",K.gold,16)
	local hpText=K.text(driver,70,33,154,16,"",K.white,12)
	local function meter(x:number,y:number,w:number,color:Color3)
		local track=K.box(driver,x,y,w,8,K.base,4)
		return K.box(track,0,0,w,8,color,4)
	end
	local hp=meter(70,52,154,Color3.fromHex("FF6865"))
	local xp=K.text(driver,14,66,208,19,"",K.muted,13)
	local progress=meter(14,88,208,K.ice)
	local function watch(character:Model)
		local h=character:WaitForChild("Humanoid",10) :: Humanoid?
		if not h or me.Character~=character then return end
		local function update()
			hp.Size=UDim2.fromScale(math.clamp(h.Health/math.max(1,h.MaxHealth),0,1),1)
			hpText.Text="Здоровье   "..math.ceil(h.Health).." / "..math.ceil(h.MaxHealth)
		end
		h.HealthChanged:Connect(update)
		h:GetPropertyChangedSignal("MaxHealth"):Connect(update)
		update()
	end
	me.CharacterAdded:Connect(watch)
	if me.Character then task.spawn(watch,me.Character) end

	local shelf=K.surface(bar,246,0,340,110)
	K.text(shelf,14,6,205,23,"ПОСЛЕДНИЕ НОМЕРА",K.white,14)
	local count=K.text(shelf,222,6,105,23,"",K.ice,14,true)
	local slots:{TextButton}={}
	local ids:{[number]:string?}={}
	for i=1,3 do
		local slot=K.button(shelf,10+(i-1)*108,34,103,64,"+",K.raised,function()
			route(if ids[i] then "Plate:"..ids[i] else "Collection")
		end)
		slots[i]=slot
	end
	local controls=K.surface(bar,596,0,222,110)
	local roll=K.button(controls,9,9,204,44,"",K.gold,function() route("Roll") end)
	art(roll,50,5,8,31,28,8)
	local price=K.text(roll,38,0,159,44,"",K.base,16,true)
	price.ZIndex=7
	local toggle=K.button(controls,9,59,99,42,"",K.raised, function() auto() end)
	local status=K.text(toggle,3,0,93,42,"",K.white,13,true)
	status.ZIndex=7
	K.button(controls,114,59,99,42,"Тюнинг",Theme.Colors.Primary,function() route("Upgrades") end)

	local wallet=K.surface(bar,828,0,252,110)
	art(wallet,51,13,5,34,30,3)
	local cash=K.text(wallet,51,4,188,32,"",K.mint,24,true)
	local info=K.text(wallet,10,35,232,18,"",K.muted,12,true)
	K.button(wallet,10,59,107,42,"Профиль",K.raised,function() route("Profile") end)
	K.button(wallet,124,59,118,42,"Настройки",K.raised,function() route("Settings") end)
	local buff=K.box(bar,0,-36,330,28,K.base,9,K.gold)
	buff.AnchorPoint=Vector2.new(.5,0)
	buff.Position=UDim2.new(.5,0,0,-36)
	buff.Visible=false
	local buffLabel=K.text(buff,8,2,314,24,"",K.gold,14,true)
	local function resize(v:Vector2)
		local compact=v.X<880 or v.Y<490
		driver.Visible=not compact
		shelf.Visible=not compact
		controls.Position=UDim2.fromOffset(if compact then 0 else 596,0)
		wallet.Position=UDim2.fromOffset(if compact then 232 else 828,0)
		local width=if compact then 484 else 1080
		bar.Size=UDim2.fromOffset(width,110)
		local available=if compact and v.X>v.Y then v.X-224 else v.X-24
		scale.Scale=math.clamp(math.min(available/width,v.Y/495),.42,if compact then .92 else 1.18)
	end
	local function render(m:any)
		level.Text="УР. "..(m.level or 1).."    БОКС "..(m.garageNumber or "-")
		xp.Text="ОПЫТ     "..Theme.formatNumber(m.xp or 0).." / "..Theme.formatNumber(m.xpForNextLevel or 1)
		progress.Size=UDim2.fromScale(math.clamp((m.xp or 0)/math.max(1,m.xpForNextLevel or 1),0,1),1)
		cash.Text=Theme.formatCurrency(m.balance)
		count.Text=m.collectionCount.." / "..m.maxCollection
		info.Text="Номера  "..count.Text.."   |   Автоскуп "..(if m.autoSellActive then "вкл" else "выкл")
		price.Text="ВЫБИТЬ x"..m.selectedRollCount.."   "..Theme.formatCurrency(m.rollCost)
		status.Text=if m.autoRollActive then "АВТО  ВКЛ" elseif m.autoRollUnlocked then "АВТО  ВЫКЛ" else "АВТО"
		status.TextColor3=if m.autoRollActive then K.mint else K.white
		buff.Visible=m.preserveBuffVisible
		buffLabel.Text=m.preserveBuffText
		buffLabel.TextColor3=m.preserveBuffColor or K.gold
		for i,slot in slots do
			local p=m.plates[#m.plates-i+1]
			if ids[i]~=(if p then p.id else nil) then
				ids[i]=if p then p.id else nil
				local old=slot:FindFirstChild("Preview")
				if old then old:Destroy() end
				if p then
					local preview=K.box(slot,2,2,99,60,K.base,8,Theme.getRarityColor(p.rarity))
					preview.Name="Preview"
					preview.ZIndex=6
					local plate=Plates.create({width=93,height=26,letters=p.letters,digits=p.digits,region=p.region,
						rarity=p.rarity,showFooter=false,showStarBadge=false,zIndex=7})
					plate.root.Position=UDim2.fromOffset(3,17)
					plate.root.Parent=preview
				end
			end
		end
	end
	return {frame=bar,resize=resize,render=render}
end
