--!strict
local A=require(script.Parent.Kit)
local K,T,L,button=A.K,A.T,A.L,A.button
local Shop=require(A.config.ShopConfig)
local V=require(A.config.Vehicles)
local P=require(A.config.ClubProgression)
local E=require(A.config.EconomyConfig)
local filters={"Всё","Номера","Предметы","На авто","На стене"}
local sortNames={"Редкость","Название","Количество"}
type Row={id:string,title:string,icon:string,rarity:string,detail:string,amount:number,plate:any?,car:string?,wall:boolean?}
local function rows(s:any,filter:number,order:number):{Row}
 local list:{Row}={}
 if filter~=3 then
  local vehicles:{[string]:string}={}
  for car,id in s.drive.mounts do vehicles[id]=car end
  for _,v in s.plates do
   local car=vehicles[v.id]
   local wall=v.placement and v.placement.kind=="Wall"
   if filter==4 and not car or filter==5 and not wall then continue end
   local location=if car then V.byId[car].title elseif wall then "На стене" elseif v.placement then "Стеллаж" else "В инвентаре"
   local first=utf8.offset(v.letters,2) or 2
   table.insert(list,{title=v.letters:sub(1,first-1)..v.digits..v.letters:sub(first).."  "..v.region,id=v.id,
    amount=1,icon="number",rarity=v.rarity,detail=location.."   •   "..P.describe(v),plate=v,car=car,wall=wall})
  end
 end
 if filter==1 or filter==3 then
  for _,id in Shop.ITEM_ORDER do
   local item=Shop.getItem(id)
   local count=s.shopInventory[id] or 0
   if not item or count<=0 then continue end
   local icons:{[string]:string}={luck="clover",sell="money",rollDiscount="roll",autoRollSpeed="turbo"}
   local tier=item.targetRarity or (if item.tier>=3 then "Legendary" elseif item.tier==2 then "Rare" else "Common")
   table.insert(list,{title=item.title,id=id,amount=count,icon=icons[item.effectKind or ""] or "pass",rarity=tier,detail=item.description})
  end
 end
 table.sort(list,function(a,b)
  if order==1 and a.rarity~=b.rarity then return E.RARITY_RANK[a.rarity]>E.RARITY_RANK[b.rarity] end
  if order==3 and a.amount~=b.amount then return a.amount>b.amount end
  return if a.title==b.title then a.id<b.id else a.title<b.title
 end)
 return list
end
-- A slot keeps its own current id. Clicks after paging always address the new entry.
local function bindCell(c:any,r:Row,y:number,col:number,slot:number,selected:boolean)
 local w,q=c.w,c.q
 local cell=q.cells[slot]
 if not cell or cell.width~=w then
  if cell then cell.tile:Destroy() end
  local record:any={width=w}
  local tile=button(c.host,0,y,w,56,r.title,if slot%2==0 then K.raised else T.Club.Panel,nil,function()
   q.item=record.id c.draw(true)
  end)
  record.tile=tile
  record.title=tile:FindFirstChild("Label",true)
  record.title.Position=UDim2.fromOffset(56,4)
  record.title.Size=UDim2.fromOffset(col-60,26)
  record.title.TextXAlignment=Enum.TextXAlignment.Left
  record.rarity=K.text(tile,56,30,col-60,20,A.rarity(r.rarity),K.white,14)
  record.rarity.ZIndex=5
  if w>=460 then
   record.detail=K.text(tile,col,4,w-col-68,48,r.detail,K.muted,14)
   record.detail.TextWrapped=true record.detail.ZIndex=5
  end
  record.count=K.text(tile,w-66,0,62,56,"×"..r.amount,K.white,17,true)
  record.count.ZIndex=5
  record.hint=A.hint(tile,r.detail)
  record.accent=K.box(tile,0,6,4,44,K.gold,2)
  record.accent.ZIndex=6
  q.cells[slot]=record
  cell=record
 end
 cell.id=r.id
 cell.tile.Position=UDim2.fromOffset(0,y)
 cell.tile.Parent=c.host
 cell.tile.Name=r.title
 cell.tile.ZIndex=1
 cell.title.Text=r.title
 cell.title.TextColor3=if selected then K.gold else K.white
 cell.accent.Visible=selected
 cell.rarity.Text=A.rarity(r.rarity)
 cell.rarity.TextColor3=T.getReadableRarityTextColor(r.rarity,K.base)
 if cell.detail then cell.detail.Text=r.detail end
 cell.count.Text="×"..r.amount
 cell.hint.Text=r.detail
 cell.hint.Parent.Visible=false
 cell.tile:SetAttribute("Hint",r.detail)
 if cell.key~=r.icon then
  if cell.icon then cell.icon:Destroy() end
  cell.key=r.icon
  cell.icon=A.art(cell.tile,r.icon,6,6,44,44,6)
 end
end
local function inspect(c:any,row:Row,y:number):number
 local w=c.w
 local panel=K.surface(c.host,0,y,w,124)
 A.art(panel,row.icon,6,6,56,56,2)
 K.text(panel,66,2,w-78,28,row.title.."   /   "..A.rarity(row.rarity),T.getReadableRarityTextColor(row.rarity,K.base),18)
 K.text(panel,66,30,w-78,36,row.detail,K.muted,15).TextWrapped=true
 local id=row.id
 if row.plate then
  local step=math.floor((w-10)/3)
  button(panel,6,72,step-4,L.Touch,if row.car then "Снять" elseif c.d.selected=="" then "Гараж" else "На авто",A.c.Success,nil,function()
   if row.car then c.act("unmount",id)
   elseif c.d.selected=="" then c.nav("Garage")
   else c.run(function() return c.api.club("mount",id) end,"Номер установлен") end
  end,if row.wall then "Сначала сними со стены" else nil)
  button(panel,6+step,72,step-4,L.Touch,if row.wall then "Снять" else "На стену",A.c.Primary,nil,function()
   if c.ensureDesk and not c.ensureDesk() then return end
   c.run(function()
    if row.wall then return c.api.removePlateFromGarage(id) end
    if row.plate.placement then return c.api.movePlate(id,"Wall") end
    return c.api.placePlate(id,"Wall")
   end,"Размещение изменено")
  end,if row.car then "Сначала сними с машины" else nil)
  button(panel,6+step*2,72,step-4,L.Touch,"Детали",K.raised,nil,function() c.nav("Grid",id) end)
 else
  button(panel,8,72,w-16,L.Touch,"Использовать  ×1",A.c.Success,row.icon,function()
   c.run(function() return c.api.useShopItem(id) end,"Предмет использован")
  end)
 end
 return y+132
end
return function(c:any):number
 local w,p,q=c.w,c.host,c.q
 q.cells=q.cells or {}
 for _,rec in q.cells do rec.tile.Parent=nil end
 local half=math.floor((w-8)/2)
 button(p,0,0,half,L.Touch,"Тип  /  "..filters[q.filter],A.c.Primary,nil,function()
  q.filter=q.filter%#filters+1 q.index=1 q.item=nil c.draw(true)
 end)
 button(p,half+8,0,half,L.Touch,"По  "..sortNames[q.sort],K.raised,nil,function()
  q.sort=q.sort%#sortNames+1 q.index=1 q.item=nil c.draw(true)
 end)
 local list=rows(c.s,q.filter,q.sort)
 if #list==0 then
  A.art(p,"illus_empty_rack",w/2-54,68,108,108,2)
  K.text(p,0,188,w,52,if q.filter==1 then "Инвентарь пуст — загляни в магазин" else "Нет предметов этого типа",K.muted,18,true)
  button(p,0,250,w,L.Tab,if q.filter==1 then "В магазин" else "Показать всё",A.c.Success,"cart",function()
   if q.filter==1 then c.nav("Tea") else q.filter=1 c.draw(true) end
  end)
  return 312
 end
 -- Only materialize one page of cells, regardless of inventory size.
 local count=math.ceil(#list/L.PageSize)
 q.index=math.clamp(q.index,1,count)
 local start=1+(q.index-1)*L.PageSize
 local finish=math.min(start+L.PageSize-1,#list)
 local pick=list[start]
 for i=start,finish do if list[i].id==q.item then pick=list[i] break end end
 local y=inspect(c,pick,52)
 button(p,0,y,48,L.Touch,"<",K.raised,nil,function() q.index-=1 q.item=nil c.draw(true) end,if q.index==1 then "Начало" else nil)
 button(p,w-48,y,48,L.Touch,">",K.raised,nil,function() q.index+=1 q.item=nil c.draw(true) end,if q.index==count then "Конец" else nil)
 button(p,56,y,w-112,L.Touch,"Сетка номеров   •   "..q.index.."/"..count,K.raised,"number",function() c.nav("Grid") end)
 y+=52
 local narrow=w<460
 local col=if narrow then w-70 else math.floor(w*.4)
 K.text(p,8,y,col-10,28,"ПРЕДМЕТ   /   "..#list,K.gold,14)
 if not narrow then K.text(p,col,y,w-col-64,28,"ЭФФЕКТ ИЛИ МЕСТО",K.gold,14) end
 K.text(p,w-66,y,62,28,"КОЛ-ВО",K.gold,13,true)
 y+=32
 for i=start,finish do
  local r=list[i]
  bindCell(c,r,y,col,i-start+1,pick.id==r.id)
  y+=60
 end
 return y
end
