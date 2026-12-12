local Art={}
local assets=game:GetService("AssetService")
local enc=game:GetService("EncodingService")
local textures={}
local function texture(name)
 if textures[name]==nil then
  local ok,result=pcall(function()
   local info=require(script.Parent:WaitForChild(name))
   local size=Vector2.new(info[1],info[2])
   local image=assets:CreateEditableImage({Size=size})
   assert(image,"No texture memory")
   local bytes=enc:Base64Decode(buffer.fromstring(table.concat(info[3])))
   image:WritePixelsBuffer(Vector2.zero,size,bytes)
   return Content.fromObject(image)
  end)
  textures[name]=ok and result or false
  if not ok then warn(name,result) end
 end
 return textures[name]
end
local function draw(parent,c,x,y,w,h,ox,oy,sw,sh,r)
 local pic=Instance.new("ImageLabel")
 pic.BackgroundTransparency=1
 pic.Position=UDim2.fromOffset(x,y)
 pic.Size=UDim2.fromOffset(w,h)
 pic.ImageContent=c
 if ox then
  pic.ImageRectOffset=Vector2.new(ox,oy)
  pic.ImageRectSize=Vector2.new(sw,sh)
 end
 if r then
  local corner=Instance.new("UICorner")
  corner.CornerRadius=UDim.new(0,r) corner.Parent=pic
 end
 pic.Parent=parent
 return pic
end
function Art.icon(f,i,x,y,w)
 local c=texture("Icons")
 if c then return draw(f,c,x,y,w,w,(i-1)%4*128+1,math.floor((i-1)/4)*128+1,126,126,7) end
end
function Art.hero(f,x,y,w,h,fade)
 local c=texture("GarageArt")
 if c then
  local img=draw(f,c,x,y,w,h,nil,nil,nil,nil,9)
  img.ScaleType=Enum.ScaleType.Crop img.ImageTransparency=fade or 0
  return img
 end
end
function Art.plate(f,x,y,w,v)
 local c=texture("Stamp")
 if not c then return false end
 local k=w/520
 local region=tostring(v.reg)
 local triple=#region==3
 local a=draw(f,c,x,y,w,112*k,0,triple and 112 or 0,520,112)
 local function letter(ch,left,top,width,height)
  local i=string.find("0123456789ABEKMHOPCTXY",ch,1,true)
  if not i then return end
  i-=1
  local glyph=draw(a,c,0,0,0,0,i%10*52,224+math.floor(i/10)*80,52,80)
  glyph.Position=UDim2.fromScale(left/520,top/112)
  glyph.Size=UDim2.fromScale(width/520,height/112)
 end
 local text=v.num:gsub("%s","")
 local positions=if triple then {28,87,139,191,250,305} else {34,97,151,205,269,325}
 for i,left in positions do
  local small=i==1 or i>4
  letter(text:sub(i,i),left,small and 34 or 16,small and 48 or 50,small and 61 or 80)
 end
 for i=1,#region do
  letter(region:sub(i,i),(triple and 382 or 406)+(i-1)*(triple and 42 or 45),12,36,61)
 end
 return true
end
function Art.world()
 local function apply(o)
  if not o:IsA("TextLabel") or o.Name~="Registration" then return end
  local num,reg=o.Text:match("^(.+) | (%d+)$")
  if num and Art.plate(o,0,0,520,{num=num,reg=reg}) then o.TextTransparency=1 o.BackgroundTransparency=1 end
 end
 workspace.DescendantAdded:Connect(apply)
 for _,o in workspace:GetDescendants() do apply(o) end
end
return Art
