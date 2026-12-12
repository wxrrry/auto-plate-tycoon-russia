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
 else c.nav("Progress") end
end
return function(c:any):number
 local p,w,q=c.host,c.w,c.q
 local cols=math.clamp(math.floor(w/105),3,#Shop.categories)
 local step=math.floor((w+6)/cols)
 for i,label in Shop.categories do
  button(p,(i-1)%cols*step,math.floor((i-1)/cols)*52,step-6,L.Touch,label,if q.category==i then K.gold else K.raised,nil,function() q.category=i c.draw(true) end)
 end
 local y=math.ceil(#Shop.categories/cols)*52
 if c.d.pendingPlates>0 then
  button(p,0,y,w,L.Touch,"Забрать оплаченные номера  •  "..c.d.pendingPlates,A.c.Success,"number",function() c.act("collect") end)
  y+=52
 end
 local compact=w<620
 local products=0
 for _,item in Shop.items do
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
  local reason=if owned then "Покупка уже активна" elseif item.id<=0 then "Покупки откроются после подключения товара" elseif item.key=="boost" and player:GetAttribute("PaidLuckAllowed")~=true then "Буст недоступен для этого аккаунта" elseif amount==-1 then "Не удалось получить цену в Roblox" else nil
  K.text(panel,x,py+141,tw,32,reason or "Оплата через Roblox",K.ice,14).TextWrapped=true
  local half=math.floor((tw-8)/2)
  if item.id>0 and not amount then
   local wrap=K.box(panel,x,py+180,half,56,K.base,L.Gap)
   A.loading(wrap,half,0,"Узнаём цену")
  elseif amount==-1 then
   button(panel,x,py+180,half,L.Tab,"Повторить",A.c.Primary,nil,function() prices[item.key]=nil c.draw() end)
  else
   local title=if owned then "Куплено" elseif item.id==0 then "Недоступно" else "Купить  "..tostring(amount).." R$"
   button(panel,x,py+180,half,L.Tab,title,A.c.Success,"cart",function() order(c,item,amount) end,reason)
  end
  local target=({plate="Номера",pass="Награды",bundle="Сезон",boost="Удача",rally="Смотреть",paint="Примерить",tokens="Гараж"})[item.key]
  button(panel,x+half+8,py+180,tw-half-8,L.Tab,target or "Гараж",A.c.Primary,nil,function() preview(c,item) end)
  y+=height+12
  if item.key=="boost" then
   y=A.odds(p,y,w,c.s.luckInfo,true)
   K.text(p,0,y,w,42,"Буст увеличивает вес серий. Номера из круток с платным бустом нельзя передавать другим игрокам.",K.muted,14,true).TextWrapped=true
   y+=50
  end
 end
 if products==0 then K.text(p,0,y,w,64,"В этой категории пока нет товаров",K.muted,18,true) y+=76 end
 button(p,0,y,w,L.Tab,"Магазин за рубли  /  Чай и усиления",K.raised,"clover",function() c.nav("Tea") end)
 return y+56
end
