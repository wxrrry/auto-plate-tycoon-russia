--!strict
local ui=script.Parent.Parent
local theme=require(ui.Theme)
local widget=require(ui.Components.GostPlateWidget)
local widgets=require(ui.Components.UiWidgets)
local c=theme.Colors
local gold=Color3.fromRGB(255,209,94)
local green=Color3.fromRGB(131,232,140)
local function mount(parent:ScreenGui,route:(string)->(),auto:()->())
 local bar=Instance.new("Frame")
 bar.Name="CollectionQuickBar"
 bar.Size=UDim2.fromOffset(1280,88)
 bar.Position=UDim2.fromScale(.5,1) bar.AnchorPoint=Vector2.new(.5,1)
 bar.BackgroundColor3=c.Background bar.BackgroundTransparency=.11 bar.BorderSizePixel=0
 bar.Parent=parent
 theme.addStroke(bar,c.BorderLight,1,.25)
 local scale=Instance.new("UIScale") scale.Parent=bar
 local function label(x:number,y:number,w:number,h:number,text:string,color:Color3,size:number)
  local t=Instance.new("TextLabel")
  t.Position=UDim2.fromOffset(x,y) t.Size=UDim2.fromOffset(w,h)
  t.Text=text t.TextColor3=color t.TextScaled=true t.BackgroundTransparency=1 t.Font=theme.Fonts.Bold
  local m=Instance.new("UITextSizeConstraint") m.MaxTextSize=size m.Parent=t
  t.Parent=bar return t
 end
 local function button(x:number,y:number,w:number,h:number,text:string,color:Color3,click:()->())
  local b=widgets.createButton({name="QuickAction",text=text,size=UDim2.fromOffset(w,h),bgColor=color,textSize=13})
  b.button.Position=UDim2.fromOffset(x,y) b.button.Parent=bar
  b.button.Activated:Connect(click)
  return b
 end
 local level=label(12,5,205,20,"",gold,15)
 local track,hp=widgets.createProgressBar("Health",12,Color3.fromRGB(223,67,62))
 track.Position=UDim2.fromOffset(17,30) track.Size=UDim2.fromOffset(195,12) track.Parent=bar
 local function watch(character:Model)
  local human=character:WaitForChild("Humanoid",10) :: Humanoid?
  if human then
   local function update() hp(math.clamp(human.Health/math.max(1,human.MaxHealth),0,1)) end
   human.HealthChanged:Connect(update) update()
  end
 end
 local me=game:GetService("Players").LocalPlayer
 me.CharacterAdded:Connect(watch)
 if me.Character then task.spawn(watch,me.Character) end
 local xp=label(10,46,209,17,"",c.TextPrimary,13)
 local xpBar,progress=widgets.createProgressBar("Progress",9,gold)
 xpBar.Position=UDim2.fromOffset(17,68) xpBar.Size=UDim2.fromOffset(195,9) xpBar.Parent=bar
 local selected:string?=nil
 local current=button(230,-31,221,111,"",c.Surface,function() route(if selected then "Plate:"..selected else "Collection") end)
 local currentLabel=label(235,-26,211,22,"ТЕКУЩИЙ НОМЕР",gold,14)
 currentLabel.ZIndex=4
 local caption=label(237,55,207,18,"ОТКРЫТЬ КОЛЛЕКЦИЮ",c.TextSecondary,12)
 caption.ZIndex=4
 button(460,1,175,42,"ВЫБИТЬ НОМЕР",c.Success,function() route("Roll") end)
 button(460,45,175,42,"ТЮНИНГ",c.Primary,function() route("Upgrades") end)
 local cash=label(1062,3,202,36,"",green,23)
 local slots:{TextButton}={}
 local keys:{string}={}
 local values:{any}={}
 local function display(host:TextButton,p:any,w:number,h:number,y:number)
  local old=host:FindFirstChild("Preview")
  if old then old:Destroy() end
  if not p then return end
  local a=widget.create({width=w,height=h,letters=p.letters,digits=p.digits,region=p.region,rarity=p.rarity,showFooter=false,showStarBadge=false,zIndex=5})
  a.root.Name="Preview" a.root.Position=UDim2.new(.5,-w/2,0,y) a.root.Parent=host
 end
 local function selectPlate(p:any)
  selected=if p then p.id else nil
  display(current.button,p,186,49,32)
  currentLabel.Text=if p then "ТЕКУЩИЙ НОМЕР" else "КОЛЛЕКЦИЯ ПУСТА"
  for i,b in slots do
   local border=b:FindFirstChildOfClass("UIStroke")
   if border then border.Thickness=if values[i] and values[i].id==selected then 3 else 1 end
  end
 end
 for i=1,6 do
  local x=646+(i-1)*69
  local b=button(x,9,62,69,"",c.Surface,function()
   if values[i] then selectPlate(values[i]) else route("Collection") end
  end).button
  slots[i]=b
  theme.addStroke(b,c.BorderLight,1,0)
  label(x+3,11,16,16,tostring(i),c.TextSecondary,12).ZIndex=5
 end
 local toggle=button(1065,42,55,42,"АВТО",c.SurfaceElevated,auto)
 local buff=label(545,-32,470,25,"",green,15)
 local function render(model:any)
  cash.Text=theme.formatCurrency(model.balance)
  level.Text="УРОВЕНЬ "..(model.level or 1).."   /   "..model.collectionCount.." из "..model.maxCollection
  xp.Text="XP   "..theme.formatNumber(model.xp or 0).." / "..theme.formatNumber(model.xpForNextLevel or 1)
  progress(math.clamp((model.xp or 0)/math.max(1,model.xpForNextLevel or 1),0,1))
  buff.Text=if model.preserveBuffVisible then model.preserveBuffText elseif model.autoRollActive then "Автокрутка включена" else ""
  toggle.button.Visible=model.autoRollUnlocked
  local found=false
  for i,b in slots do
   local p=model.plates[#model.plates-i+1]
   values[i]=p
   if p and p.id==selected then found=true end
   local key=if p then p.id else ""
   if keys[i]~=key then
    keys[i]=key display(b,p,56,17,28)
    local border=b:FindFirstChildOfClass("UIStroke")
    if border then border.Color=if p then theme.getRarityColor(p.rarity) else c.BorderLight end
   end
  end
  if not found and (selected or values[1]) then selectPlate(values[1]) end
 end
 return {frame=bar,scale=scale,render=render}
end
return mount
