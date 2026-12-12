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
return function(parent:Instance,id:number|string,x:number,y:number,w:number,h:number,z:number): ImageLabel?
 local extra=(drive.rects :: {[any]:{number}})[id]
 if (extra and not loaded) or (not extra and not ok) then return nil end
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
