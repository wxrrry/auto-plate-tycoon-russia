--!strict
local ui=script.Parent.Parent
local K=require(ui.Views.DashboardKit)
local T=require(ui.Theme)
local W=require(ui.Components.UiWidgets)
local art=require(ui.ReferenceArt)
local Config=game:GetService("ReplicatedStorage").Shared.Config
local E=require(Config.EconomyConfig)
local L=T.Layout
local A={K=K,T=T,L=L,art=art,c=T.Colors,config=Config,cash=T.formatCurrency}
A.tabs={{"Garage","Гараж","sedan"},{"Workshop","Бокс","garage"},{"Tree","Тюнинг","engine"},{"Inventory","Инвентарь","bag"},{"Sales","Сбыт","money"},{"Store","Донат","cart"},{"Progress","Сезон","pass"},{"Luck","Удача","clover"}}
function A.rarity(id:string):string return E.RARITIES[id].displayName end
function A.bar(parent:Instance,x:number,y:number,w:number,r:number,color:Color3)
 local bg=K.box(parent,x,y,w,L.Gap,T.Club.Ink,L.Gap)
 if r>0 then K.box(bg,0,0,math.max(L.Gap,math.round(w*math.min(1,r))),L.Gap,color,L.Gap) end
end
function A.hint(b:GuiObject,text:string):TextLabel
 b:SetAttribute("Hint",text)
 local hint=K.box(b,0,-L.Tab,b.Size.X.Offset,L.Touch,T.Club.Ink,L.Gap,K.line)
 hint.ZIndex=10
 hint.Visible=false
 local msg=K.text(hint,4,2,b.Size.X.Offset-8,L.Touch-4,text,K.white,T.Type.Body,true)
 msg.TextWrapped=true
 local z=b.ZIndex
 b.MouseEnter:Connect(function()
  hint.Position=UDim2.fromOffset(0,if b.AbsolutePosition.Y<160 then b.Size.Y.Offset else -L.Tab)
  b.ZIndex=9
  hint.Visible=true
 end)
 b.MouseLeave:Connect(function() b.ZIndex=z hint.Visible=false end)
 return msg
end
function A.button(parent:Instance,x:number,y:number,w:number,h:number,label:string,bg:Color3,icon:string?,fn:()->(),reason:string?):TextButton
 local color=if reason then T.Club.Panel else bg
 local handle=W.createButton({name=label,size=UDim2.fromOffset(w,h),text=label,textSize=T.Type.Body,
   bgColor=color,borderColor=if reason then K.line else color:Lerp(K.white,.33),textColor=if reason then K.muted elseif bg==K.gold then K.base else K.white})
 local b=handle.button
 b.Position=UDim2.fromOffset(x,y)
 b.Parent=parent
 if icon and w>=88 then
  local size=math.min(h-L.Gap,math.floor(w*.3),L.Art)
  if art(handle.label.Parent :: Instance,icon,6,(h-size)/2,size,size,4) then
   handle.label.Position=UDim2.fromOffset(size+10,0)
   handle.label.Size=UDim2.new(1,-size-16,1,0)
  end
 end
 if reason then
  handle.setEnabled(false)
  A.hint(b,reason)
 else b.Activated:Connect(fn) end
 return b
end
function A.head(p:Instance,y:number,w:number,label:string,icon:string)
 art(p,icon,0,y,36,36,2)
 K.text(p,44,y,w-48,36,label,K.gold,T.Type.Action)
end
local function percent(n:number):string
 local str=string.format("%.7f",n):gsub("0+$",""):gsub("%.$",""):gsub("%.",",")
 return str.."%"
end
function A.odds(parent:Instance,y:number,w:number,info:any,both:boolean):number
 local f=K.surface(parent,0,y,w,40+#E.RARITY_ORDER*24)
 K.text(f,12,4,w-24,28,if both then "СЕРИЯ                      СЕЙЧАС         С БУСТОМ" else "ШАНС ВЫПАДЕНИЯ СЕРИИ",K.gold,14)
 for i,id in E.RARITY_ORDER do
  K.text(f,12,10+i*24,w*.38,22,A.rarity(id),T.getReadableRarityTextColor(id,K.base),15)
  K.text(f,w*.39,10+i*24,w*.29,22,percent(info.odds[id]),K.white,15,true)
  if not both then K.text(f,w*.68,10+i*24,w*.31,22,if info.odds[id]>=10 or info.odds[id]<=0 then "" else "≈ 1 из "..math.round(100/info.odds[id]),K.gold,13,true) end
  if both then K.text(f,w*.7,10+i*24,w*.28,22,percent(info.boostedOdds[id]),K.mint,15,true) end
 end
 return y+f.Size.Y.Offset+L.Gap
end
function A.loading(p:Instance,w:number,y:number,label:string)
 local glow=K.surface(p,0,y,w,L.Header)
 K.text(glow,L.Margin,0,w-L.Margin*2,L.Header,label,K.white,T.Type.Body,true)
 game:GetService("TweenService"):Create(glow,TweenInfo.new(T.Motion.Standard*3,T.Motion.Ease,T.Motion.Direction,-1,true),{BackgroundTransparency=.62}):Play()
end
return A
