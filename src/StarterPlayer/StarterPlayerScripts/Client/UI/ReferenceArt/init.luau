--!strict
local map = require(script:WaitForChild("Map") :: ModuleScript)
local drive=require(script:WaitForChild("DriveMap") :: ModuleScript)
local function loadAtlas(map:any,prefix:string): Content
 local parts: {string} = {}
 for i=0,map.count-1 do
  parts[i+1]=require(script:WaitForChild(prefix..i) :: ModuleScript)
 end
 local raw=game:GetService("EncodingService"):Base64Decode(buffer.fromstring(table.concat(parts)))
 local size=Vector2.new(map.width,map.height)
 assert(buffer.len(raw)==map.width*map.height*4,"Invalid HUD atlas")
 local image=assert(game:GetService("AssetService"):CreateEditableImage({Size=size}))
 image:WritePixelsBuffer(Vector2.zero,size,raw)
 return Content.fromObject(image)
end
local ok,source=pcall(loadAtlas,map,"Data")
local loaded,garage=pcall(loadAtlas,drive,"Drive")
if not loaded then warn("DriveArt unavailable",garage) end
if not ok then warn("ReferenceArt unavailable",source) end
-- Keep labels readable on devices without editable image memory.
local symbols:{[any]:string}={
 "🎰","🛠️","🏠","🎒","🏆","🛒","🎁","🔔","🍀","🎒","💵","📦",
 "🛠️","🎰","🚗","📦","🛠️","🎰","🚗","🏠","🛠️","📦",
 roll="🎰",tune="🛠️",garage="🏠",bag="🎒",trophy="🏆",cart="🛒",gift="🎁",
 settings="⚙️",money="💵",swap="🔁",passport="📘",crate="📦",clover="🍀",
 dice="🎲",key="🔑",bell="🔔",sedan="🚗",bench="🛠️",rewards="🎁",cellar="📦",
 icon_lock="🔒",icon_auto_turbo="⚡",icon_teleport="📍",icon_coin_rub="₽",
 icon_stats_chart="📊",icon_roll_press="🎰",icon_autosell_tag="🏷️",illus_empty_rack="📦",
 engine="⚙️",turbo="💨",grip="🛞",nitro="⚡",suspension="🔧",transmission="⚙️",
 aero="🏁",electronics="🔋",special="⭐",parts="🔩",crown="👑",pass="🎟️",
 spray="🎨",number="777",hatch="🚗",suv="🚙",
}
return function(parent:Instance,id:number|string,x:number,y:number,w:number,h:number,z:number): ImageLabel?
 local extra=(drive.rects :: {[any]:{number}})[id]
 if (extra and not loaded) or (not extra and not ok) then
  local glyph=symbols[id]
  if not glyph then return nil end
  local holder=Instance.new("ImageLabel")
  holder.Name="Fallback"..tostring(id)
  holder.BackgroundTransparency=1
  holder.Size=UDim2.fromOffset(w,h)
  holder.Position=UDim2.fromOffset(x,y)
  holder.ZIndex=z
  local text=Instance.new("TextLabel")
  text.BackgroundTransparency=1
  text.Size=UDim2.fromScale(1,1)
  text.Text=glyph
  text.TextColor3=Color3.fromRGB(255,215,93)
  text.TextScaled=true
  text.ZIndex=z
  text.Parent=holder
  holder.Parent=parent
  return holder
 end
 local rect=extra or (map.rects :: {[any]:{number}})[id]
 if not rect then return nil end
 local pic=Instance.new("ImageLabel")
 pic.Name="Illustration"..tostring(id)
 pic.BackgroundTransparency=1
 pic.ImageContent=if extra then garage else source
 pic.ImageRectOffset=Vector2.new(rect[1],rect[2])
 pic.ImageRectSize=Vector2.new(rect[3],rect[4])
 -- Preserve the source aspect ratio and avoid enlarging low-resolution sprites.
 local ratio=math.min(1,w/rect[3],h/rect[4])
 local rw,rh=math.round(rect[3]*ratio),math.round(rect[4]*ratio)
 pic.Position=UDim2.fromOffset(x+math.floor((w-rw)/2),y+math.floor((h-rh)/2))
 pic.Size=UDim2.fromOffset(rw,rh)
 pic.ZIndex=z
 pic.Parent=parent
 return pic
end
