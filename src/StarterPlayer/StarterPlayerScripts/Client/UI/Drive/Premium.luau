--!strict
local A=require(script.Parent.Kit)
local K,T,L,button=A.K,A.T,A.L,A.button
local Shop=require(A.config.DonationShop)
local Market=game:GetService("MarketplaceService")
local player=game:GetService("Players").LocalPlayer
local prices:{[string]:number}={}
local busy:{[string]:boolean}={}
local function price(item:Shop.Item,c:any)
 if item.id==0 or prices[item.key] or busy[item.key] then return end
 busy[item.key]=true
 task.spawn(function()
  local ok,data=pcall(function()
   return Market:GetProductInfoAsync(item.id,if item.kind=="Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product)
  end)
  busy[item.key]=nil
  prices[item.key]=if ok and data.IsForSale and type(data.PriceInRobux)=="number" then data.PriceInRobux else -1
  c.draw()
 end)
end
local function order(c:any,item:Shop.Item,amount:number)
 c.confirm(item.title.."   /   "..amount.." R$\nОткрыть покупку в Roblox?",function()
  if item.key=="boost" and player:GetAttribute("PaidLuckAllowed")~=true then c.toast(false,"Буст недоступен для этого аккаунта") return end
  local ok=pcall(function()
   if item.kind=="Pass" then Market:PromptGamePassPurchase(player,item.id)
   else Market:PromptProductPurchase(player,item.id) end
  end)
  if not ok then c.toast(false,"Не удалось открыть оплату. Проверь соединение и баланс Robux.") end
 end)
end
local function preview(c:any,item:Shop.Item)
 if item.key=="rally" or item.key=="paint" then
  if item.key=="rally" then
   for i,car in require(A.config.Vehicles).cars do if car.product==item.key then c.q.car=i break end end
   c.q.paint=nil
  else c.q.paint=Shop.specialPaint end
  c.nav("Garage")
 elseif item.key=="boost" then c.nav("Luck")
 elseif item.key=="plate" then c.nav("Inventory")
 elseif item.key=="tokens" then c.nav("Garage")
 elseif item.key=="parts" or item.key=="stars" or item.key=="pro" or item.key=="starter" or item.key=="bundle" then c.nav("Tree")
 else c.nav("Progress") end
end
return function(c:any):number
 local p,w,q=c.host,c.w,c.q
 local cols=if w>=850 then 8 elseif w>=380 then 4 else 3
 local step=math.floor((w+6)/cols)
 local heading=K.surface(p,0,0,w,66)
 A.art(heading,"crown",8,5,54,54,3)
 K.text(heading,68,4,w-80,29,"ДОНАТ   /   ГСК-ТЮНИНГ",K.gold,21)
 K.text(heading,68,33,w-78,24,"Жетоны  "..c.d.tokens.."    •    Детали  "..c.d.parts.."    •    Звёзды  "..c.d.stars,K.white,15)
 for i=0,#Shop.categories do
  button(p,i%cols*step,74+math.floor(i/cols)*52,step-6,L.Touch,Shop.categories[i] or "Витрина",if q.category==i then K.gold else K.raised,nil,function() q.category=i c.draw(true) end)
 end
 local y=74+math.ceil((#Shop.categories+1)/cols)*52
 if c.d.pendingPlates>0 then
  button(p,0,y,w,L.Touch,"Забрать оплаченные номера  •  "..c.d.pendingPlates,A.c.Success,"number",function() c.act("collect") end)
  y+=52
 end
 if q.category==0 then
  local across=math.clamp(math.floor((w+10)/169),if w>=300 then 2 else 1,4)
  local tile=math.floor((w+10)/across)
  for i,key in {"rally","pass","bundle","plate","starter","paint","tokens","boost","pro","parts","stars"} do
   local item=Shop.byKey[key]
   local owned=item.kind=="Pass" and c.d.passes[key]
   local card=K.surface(p,(i-1)%across*tile,y+math.floor((i-1)/across)*224,tile-10,214)
   local tw=tile-10
   local amount=prices[key]
   local accent=if item.kind=="Pass" then K.gold else K.ice
   K.text(card,6,6,tw-12,18,if owned then "КУПЛЕНО" elseif item.kind=="Pass" then "НАВСЕГДА" else "ТОВАР",accent,13,true)
   A.art(card,item.icon,(tw-84)/2,26,84,84,3)
   K.text(card,6,108,tw-12,25,item.title,K.white,17,true)
   local planned=(Shop.planned :: {[string]:number})[key]
   K.text(card,6,134,tw-12,21,if item.id==0 then "План  "..planned.." R$" elseif amount and amount>0 then amount.." R$" else "Цена в Roblox",K.mint,14,true)
   button(card,7,161,tw-14,L.Touch,"Подробнее",if item.kind=="Pass" then K.gold else A.c.Primary,nil,function()
    q.category=item.category q.feature=key c.draw(true)
   end)
  end
  y+=math.ceil(11/across)*224
 end
 local compact=w<620
 local products=0
 local sorted=table.clone(Shop.items)
 if q.feature then
  local index=table.find(sorted,Shop.byKey[q.feature])
  if index then table.insert(sorted,1,table.remove(sorted,index)) end
 end
 for _,item in sorted do
  if item.category~=q.category then continue end
  products+=1
  price(item,c)
  local owned=item.kind=="Pass" and c.d.passes[item.key]
  local amount=prices[item.key]
  local pic=if compact then 0 else math.floor(w*.36)
  local py=if compact then 116 else 0
  local height=248+py
  local panel=K.surface(p,0,y,w,height)
  local width=if compact then w else pic
  local center=if compact then 64 else 120
  for i=1,3 do
   local ring=K.box(panel,width/2-48-i*5,center-48-i*5,96+i*10,96+i*10,T.Club.Ink,48,K.ice)
   ring.BackgroundTransparency=1
   local line=ring:FindFirstChildOfClass("UIStroke")
   if line then line.Transparency=.65+i*.085 end
  end
  local a=if compact then 108 else 156
  A.art(panel,item.icon,(width-a)/2,center-a/2,a,a,3)
  local tw=w-pic-32
  local x=pic+16
  local subtitle=if owned then "ПРИОБРЕТЕНО" elseif item.kind=="Pass" then "ПОСТОЯННЫЙ ДОСТУП" else "РАЗОВАЯ ПОКУПКА"
  K.text(panel,x,py+10,tw,22,(if item.badge then item.badge.."  /  " else "")..subtitle,if owned then K.mint else K.gold,14)
  K.text(panel,x,py+34,tw,38,item.title,K.white,27)
  K.text(panel,x,py+76,tw,62,item.description,K.muted,17).TextWrapped=true
  local reason=if owned then "Покупка уже активна" elseif item.key=="tokens" and (c.d.paintOwned or c.d.passes.paint or c.d.tokens>=Shop.paintPrice) then "Покраска уже доступна в гараже" elseif item.id<=0 then "План  "..(Shop.planned :: {[string]:number})[item.key].." R$   /   Оплата пока закрыта" elseif item.key=="boost" and player:GetAttribute("PaidLuckAllowed")~=true then "Буст недоступен для этого аккаунта" elseif amount==-1 then "Не удалось получить цену в Roblox" else nil
  K.text(panel,x,py+141,tw,32,reason or "Оплата через Roblox",K.ice,14).TextWrapped=true
  local half=math.floor((tw-8)/2)
  if item.id>0 and not amount then
   local wrap=K.box(panel,x,py+180,half,56,K.base,L.Gap)
   A.loading(wrap,half,0,"Узнаём цену")
  elseif amount==-1 then
   button(panel,x,py+180,half,L.Tab,"Повторить",A.c.Primary,nil,function() prices[item.key]=nil c.draw() end)
  else
   local title=if owned then "Куплено" elseif item.id==0 then "Скоро" else "Купить  "..tostring(amount).." R$"
   button(panel,x,py+180,half,L.Tab,title,A.c.Success,"cart",function() order(c,item,amount) end,reason)
  end
  local target=({plate="Номера",pass="Награды",bundle="Тюнинг",pro="Тюнинг",starter="Тюнинг",parts="Тюнинг",stars="Тюнинг",boost="Удача",rally="Смотреть",paint="Примерить",tokens="Гараж"})[item.key]
  button(panel,x+half+8,py+180,tw-half-8,L.Tab,target or "Гараж",A.c.Primary,nil,function() preview(c,item) end)
  y+=height+12
  if item.key=="boost" then
   y=A.odds(p,y,w,c.s.luckInfo,true)
   K.text(p,0,y,w,42,"Буст увеличивает вес серий. Номера из круток с платным бустом нельзя передавать другим игрокам.",K.muted,14,true).TextWrapped=true
   y+=50
  end
 end
 if products==0 and q.category~=0 then K.text(p,0,y,w,64,"В этой категории пока нет товаров",K.muted,18,true) y+=76 end
 button(p,0,y,w,L.Tab,"Магазин за рубли  /  Чай и усиления",K.raised,"clover",function() c.nav("Tea") end)
 return y+56
end
