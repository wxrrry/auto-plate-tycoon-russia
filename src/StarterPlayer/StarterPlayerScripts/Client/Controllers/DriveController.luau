--!strict
local player=game:GetService("Players").LocalPlayer
local marketplace=game:GetService("MarketplaceService")
local ui=script.Parent.Parent.UI
local folder=ui.Drive
local A=require(folder.Kit)
local K,T,L,button=A.K,A.T,A.L,A.button
local V=require(A.config.Vehicles)
local Workshop=require(A.config.Workshop)
local Shop=require(A.config.DonationShop)
local api=require(script.Parent.LaptopApi)
local state=require(script.Parent.StateController)
local audio=require(script.Parent.AudioController)
local notices=require(ui.Views.NotificationsView)
local garage=require(folder.Showroom)
local progress=require(folder.Progress)
local views:{[string]:(any)->number}={Guide=require(folder.Guide),Sales=require(folder.Sales),Garage=garage,Workshop=require(folder.Workshop),Tree=garage,Store=require(folder.Premium),Progress=progress,Luck=progress}
local Guide=require(A.config.LaunchGuide)
local Drive={}
local welcomePending=false
local preview=game:GetService("RunService"):IsStudio()
local noProducts=not preview and not next(Shop.products) and not next(Shop.passes)
if noProducts then
 for i,t in A.tabs do
  if t[1]=="Store" then A.tabs[i]={"Guide","Альбом","passport"} end
 end
end
local gui:ScreenGui
local shade:Frame
local main:Frame
local scroll:ScrollingFrame
local balance:TextLabel
local confirmBox:Frame?=nil
local busy=false
local page=""
local queued=false
local initial=false
local reset=false
local changed=false
local q:any={car=1,branch=1,category=0,sort=1,filter=1,index=1}
local function toast(ok:boolean,msg:string)
 notices.showToast({tag="ГСК",title=if ok then "ГСК-Тюнинг" else "Внимание",message=msg,accentColor=if ok then K.mint else K.gold,iconKey="club"})
 audio.cue(if ok then "win" else "error")
end
local function dismiss()
 if confirmBox then confirmBox:Destroy() confirmBox=nil end
end
local function clearCells()
 if not q.cells then return end
 for _,rec in q.cells do rec.tile:Destroy() end
 q.cells=nil
end
function Drive.close()
 clearCells()
 dismiss()
 page=""
 gui.Enabled=false
 shade:ClearAllChildren()
end
local function confirm(title:string,fn:()->())
 if busy or confirmBox then return end
 local bg=K.box(shade,0,0,0,0,T.Club.Ink)
 confirmBox=bg
 bg.Active=true
 bg.Size=UDim2.fromScale(1,1)
 bg.ZIndex=24
 bg.BackgroundTransparency=.22
 local w=math.min(414,main.Size.X.Offset-12)
 local panel=K.surface(bg,0,0,w,190)
 panel.AnchorPoint=Vector2.new(.5,.5)
 T.enter(panel,UDim2.fromScale(.5,.5))
 A.head(panel,6,w,"ПОДТВЕРЖДЕНИЕ","key")
 K.text(panel,12,48,w-24,72,title,K.white,18,true).TextWrapped=true
 button(panel,10,130,w/2-14,L.Tab,"Отмена",K.raised,nil,dismiss)
 button(panel,w/2+4,130,w/2-14,L.Tab,"Подтвердить",A.c.Success,nil,function() dismiss() fn() end)
end
local function run(fn:()->any,msg:string)
 if busy then return end
 busy=true
 local cover=K.box(shade,0,0,0,0,T.Club.Ink)
 cover.Size=UDim2.fromScale(1,1)
 cover.BackgroundTransparency=.35
 cover.Active=true cover.ZIndex=21
 local wrap=K.box(cover,0,0,240,60,K.base,L.Radius)
 wrap.AnchorPoint=Vector2.new(.5,.5) wrap.Position=UDim2.fromScale(.5,.5)
 A.loading(wrap,240,0,"Сверяем с гаражом")
 local ok,result=pcall(fn)
 cover:Destroy()
 busy=false
 if ok and result and result.ok then toast(true,msg)
 elseif ok and result and result.error then
  if result.error:match("^[%w_]+$") then require(script.Parent.NotificationController).notifyErrorCode(result.error)
  else toast(false,result.error) end
 else toast(false,"Сервер не ответил. Проверь соединение.") end
end
local function act(op:string,id:string?,key:string?,n:number?)
 local msgs:{[string]:string}={skipGuide="Обучение доступно во вкладке «Сезон»",renovate="Бокс обновлён",buy="Машина куплена",select="Машина в гараже",upgrade="Деталь установлена",paint="Цвет изменён",collect="Номер добавлен",unmount="Номер снят"}
 run(function() return api.drive(op,id,key,n) end,msgs[op] or "Награда получена")
end
local function travel()
 run(function()
  local res=api.teleportToGarage()
  if res.ok then Drive.close() require(script.Parent.ProximityController).refresh() end
  return res
 end,"Ты в своём гараже")
end
local function ensureDesk(sales:boolean?):boolean
 local nearby=require(script.Parent.ProximityController)
 nearby.refresh()
 if nearby.isNearComputer() then return true end
 confirm(if sales then "Настройки сохраняются у компьютера. Перейти в гараж?" else "Номера снимают и вешают на стену у компьютера. Перейти в свой гараж?",function()
  run(function()
   local res=api.teleportToGarage()
   if res.ok then nearby.refresh() end
   return res
  end,if sales then "Нажми «Сохранить» у компьютера" else "Теперь выбери действие с номером")
 end)
 return false
end
local function nav(id:string,item:string?)
 if busy then return end
 audio.cue("tab")
 if id=="Store" and noProducts then toast(false,"Покупки за Robux пока недоступны") return end
 if views[id] then Drive.show(id) return end
 Drive.close()
 if id=="Roll" then require(script.Parent.LaptopController).openToPage("Roll")
 elseif id=="Tea" then require(script.Parent.ShopController).open()
 elseif id=="Equipment" then require(script.Parent.LaptopController).openToPage("Upgrade")
 elseif id=="Quests" then require(script.Parent.ClubController).show(id)
 elseif id=="Grid" or id=="Inventory" then
  if item then require(ui.Laptop.Pages.InventoryPage).focusPlate(item) end
  require(script.Parent.LaptopController).openToPage("Inventory")
 end
end
local function shell()
 clearCells()
 if main then main:Destroy() end
 local v=shade.AbsoluteSize
 local width=math.max(280,math.min(L.WideLimit,math.floor(v.X)-16))
 local height=math.max(200,math.min(688,math.floor(v.Y)-16))
 local cols=if width<620 then 4 else #A.tabs
 local step=math.floor((width-18)/cols)
 local y=L.Header+math.ceil(#A.tabs/cols)*L.Row
 main=K.surface(shade,0,0,width,height)
 main.AnchorPoint=Vector2.new(.5,.5)
 if initial then T.enter(main,UDim2.fromScale(.5,.5)) else main.Position=UDim2.fromScale(.5,.5) end
 initial=false
 local short=width<460
 local wallet=if short then 98 else 182
 local span=width-wallet-84
 K.text(main,12,5,math.min(192,span),44,"ГСК-Тюнинг",K.white,25)
 if span>320 then
  T.stripes(main,192,15,2)
  K.text(main,242,5,span-238,44,({Guide="КНИГА ГСК",Sales="АВТОПРОДАЖА",Garage="ГАРАЖ",Workshop="МОЙ БОКС",Tree="ТЮНИНГ",Inventory="ИНВЕНТАРЬ",Store="ДОНАТ",Progress="СЕЗОН",Luck="УДАЧА"})[page],K.gold,21)
 end
 local cash=K.box(main,width-wallet-62,6,wallet,44,T.Club.Ink,L.Gap)
 A.art(cash,"icon_coin_rub",4,8,28,28,2)
 balance=K.text(cash,34,0,wallet-40,44,"Баланс",K.white,17,true)
 button(main,width-52,6,44,L.Touch,"X",A.c.Danger,nil,Drive.close)
 for i,t in A.tabs do
  local active=t[1]==page
  local b=button(main,12+(i-1)%cols*step,L.Header+math.floor((i-1)/cols)*L.Row,step-6,L.Touch,t[2],if active then K.gold else K.raised,if step>=114 and t[1]~="Inventory" then t[3] else nil,function() nav(t[1]) end)
  if active then T.addStroke(b,T.Club.Highlight,1.4) end
 end
 scroll=Instance.new("ScrollingFrame")
 scroll.Position=UDim2.fromOffset(L.Margin,y)
 scroll.Size=UDim2.new(1,-L.Margin*2,1,-y-L.Gap)
 scroll.BorderSizePixel=0 scroll.BackgroundTransparency=1
 scroll.ScrollBarThickness=4 scroll.ScrollBarImageColor3=K.line
 scroll.ScrollingDirection=Enum.ScrollingDirection.Y
 scroll.Parent=main
end
local function draw(top:boolean?,rebuild:boolean?)
 reset=reset or top==true
 changed=changed or rebuild==true
 if queued or page=="" then return end
 queued=true
 task.defer(function()
  queued=false
  if page=="" then return end
  if changed then shell() changed=false end
  local pos=if reset then Vector2.zero else scroll.CanvasPosition
  reset=false
  local w=main.Size.X.Offset-32
  local s=state.getSnapshot()
  if q.cells then for _,rec in q.cells do rec.tile.Parent=nil end end
  scroll:ClearAllChildren()
  if not s then A.loading(scroll,w,12,"Загружаем профиль") return end
  balance.Text=A.cash(s.balance)
  local model={noProducts=noProducts,q=q,w=w,s=s,d=s.drive,host=scroll,page=page,nav=nav,act=act,draw=draw,travel=travel,ensureDesk=ensureDesk,confirm=confirm,api=api,run=run,toast=toast}
  local h=views[page](model)
  scroll.CanvasSize=UDim2.fromOffset(0,h+L.Gap)
  scroll.CanvasPosition=pos
 end)
end
function Drive.show(id:string)
 welcomePending=false
 if id=="Store" and noProducts then nav("Tea") return end
 if id=="Guide" then q.album=noProducts and page~="Progress" and page~="" end
 if id=="Inventory" then nav("Grid") return end
 if not views[id] then return end
 if id=="Sales" then q.sales=nil end
 if id=="Store" and page=="" then q.category=0 q.feature=nil end
 if id=="Workshop" then q.before=false end
 dismiss()
 if page=="" then
  initial=true q.car=1 q.tier=nil q.paint=nil
  local s=state.getSnapshot()
  if s then for i,v in V.cars do if v.id==s.drive.selected then q.car=i break end end end
 end
 page=id gui.Enabled=true
 draw(true,true)
end
function Drive.welcome()
 local s=state.getSnapshot()
 welcomePending=s==nil
 if s and s.stats.totalRolled<5 and Guide.active(s) and page=="" then Drive.show("Guide") end
end
local function connectBoard()
 local proximity=require(script.Parent.ProximityController)
 local current:Model?=nil
 local prompt:ProximityPrompt?=nil
 local streaming:RBXScriptConnection?=nil
 local function attach(board:Instance)
  if board.Name~="WorkshopBoard" or not board:IsA("BasePart") or (prompt and prompt.Parent) then return end
  local p=Instance.new("ProximityPrompt")
  p.Name="Renovate"
  p.KeyboardKeyCode=Enum.KeyCode.F
  p.ActionText="Улучшить бокс"
  p.ObjectText="Мастерская"
  p.RequiresLineOfSight=false
  p.MaxActivationDistance=7
  p.Triggered:Connect(function()
   if current and current:GetAttribute("OwnerUserId")==player.UserId then Drive.show("Workshop") end
  end)
  p.Parent=board
  prompt=p
 end
 local function refresh()
  local garage=proximity.getGarageModel()
  if current==garage then return end
  if streaming then streaming:Disconnect() streaming=nil end
  if prompt then prompt:Destroy() prompt=nil end
  current=garage
  if garage then
   streaming=garage.DescendantAdded:Connect(attach)
   local board=garage:FindFirstChild("WorkshopBoard",true)
   if board then attach(board) end
  end
  if page=="Workshop" then draw() end
 end
 proximity.onNearChanged(refresh)
 refresh()
end
function Drive.init()
 if gui then return end
 gui=Instance.new("ScreenGui")
 gui.Name="GSKDrive" gui.DisplayOrder=93 gui.ResetOnSpawn=false
 gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling gui.Enabled=false
 gui.Parent=player:WaitForChild("PlayerGui")
 shade=K.box(gui,0,0,0,0,T.Club.Ink)
 shade.BackgroundTransparency=.24 shade.Active=true shade.Size=UDim2.fromScale(1,1)
 shade:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() if page~="" then dismiss() draw(false,true) end end)
 local previous=""
 state.onStateChanged(function(s)
  if welcomePending then Drive.welcome() end
  if page=="" then return end
  if balance and balance.Parent then balance.Text=A.cash(s.balance) end
  if page=="Sales" then
   if q.salesInfo and q.salesInfo.Parent then
    q.salesInfo.Text="Продано  "..s.stats.autoSold.."    /    "..A.cash(s.stats.autoRevenue)
   end
   if q.sales and q.sales.level~=s.upgrades.autoSell then q.sales=nil draw() end
   return
  end
  local components:any={page=page,drive=s.drive}
  if page=="Guide" then components.achievements=s.achievements components.stats=s.stats end
  if page=="Progress" then
   components.items=s.shopInventory components.plates=s.plates components.rolls=s.stats.totalRolled
   components.crates=s.basementCrates
  end
  if page=="Luck" or page=="Store" or page=="Progress" then
   components.luck=table.clone(s.luckInfo)
   components.luck.time=math.floor((s.luckInfo.time+10800)/86400)
  elseif page=="Workshop" then
   components.level=s.level
   components.upgrades=s.upgrades
   components.wall=s.wallPlacements
   local zone=Workshop.zones[q.zone or 1]
   local price=zone.costs[s.drive.workshop[zone.id]+1]
   components.affordable=price and s.balance>=price
   components.income=Workshop.income(s)
  elseif page=="Tree" then
   local car=V.cars[q.car]
   local build=s.drive.cars[car.id]
   local branch=V.branches[q.branch]
   local tier=q.tier or math.min((if build then build.levels[branch.id] or 0 else 0)+1,#V.factors)
   local cost=V.cost(branch,tier)
   components.canAfford=s.balance>=cost
  end
  local key=game:GetService("HttpService"):JSONEncode(components)
  if previous~=key then previous=key draw() end
 end)
 connectBoard()
 player.CharacterRemoving:Connect(Drive.close)
 game:GetService("UserInputService").InputBegan:Connect(function(input,used)
  if not used and page~="" and input.KeyCode==Enum.KeyCode.Backspace then
   if confirmBox then dismiss() else Drive.close() end
  end
 end)
 local rs=game:GetService("ReplicatedStorage")
 local event=rs:WaitForChild("Remotes"):WaitForChild("Events"):WaitForChild("PurchaseNotice") :: RemoteEvent
 event.OnClientEvent:Connect(toast)
 local cancel="Покупка отменена. Если не хватает Robux, проверь баланс."
 marketplace.PromptProductPurchaseFinished:Connect(function(uid,id,paid)
  if uid==player.UserId and Shop.products[id] and not paid then toast(false,cancel) end
 end)
 marketplace.PromptGamePassPurchaseFinished:Connect(function(who,id,paid)
  if who==player and Shop.passes[id] and not paid then toast(false,cancel) end
 end)
end
return Drive
