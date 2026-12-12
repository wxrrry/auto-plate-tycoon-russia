--!strict
local Theme=require(script.Parent.Parent.Theme)
local art=require(script.Parent.Parent.ReferenceArt)
local K=require(script.Parent.Parent.Views.DashboardKit)
local L=Theme.Layout
local Store={}

function Store.banner(parent:ScrollingFrame,id:string,name:string)
	local banner=K.surface(parent,0,0,0,L.Header+L.Row)
	banner.Size=UDim2.new(1,0,0,L.Header+L.Row)
	banner.LayoutOrder=0
	local pic=art(banner,id,0,0,310,110,2)
	if pic then
		pic.AnchorPoint=Vector2.new(.5,.5)
		pic.Size=UDim2.new(.52,0,1,-L.Margin)
		pic.Position=UDim2.fromScale(.72,.5)
		pic.ScaleType=Enum.ScaleType.Fit
		local cap=Instance.new("UISizeConstraint",pic)
		cap.MaxSize=Vector2.new(310,110)
	end
	Theme.stripes(banner,L.Margin,L.Margin,2)
	local title=K.text(banner,L.Margin,L.Touch,0,0,name,K.gold,Theme.Type.Heading)
	title.Size=UDim2.new(.47,-L.Margin,0,L.Row)
	title.TextWrapped=true
end

export type Shell={
	win:CanvasGroup, header:Frame, tabs:Frame, right:Frame, balance:Frame,
	close:TextButton, subtitle:TextLabel, host:Frame, status:Frame,
	grids:{UIGridLayout}, cardHeight:number,
}
function Store.bind(s:Shell):()->()
	local function resize(v:Vector2)
		local short=Theme.isCompact(v)
		local split=v.X<L.WideLimit
		local top=L.Header+(if split then L.Row else 0)
		s.win.Size=if short then UDim2.new(1,-L.Margin,1,-L.Margin) else UDim2.fromScale(.91,.9)
		s.header.Size=UDim2.new(1,0,0,top)
		s.right.Position=UDim2.new(1,-L.Gap,0,L.Header/2)
		s.right.Size=UDim2.fromOffset(if v.X<500 then L.Touch else 240,L.Touch)
		s.balance.Visible=v.X>=500
		s.subtitle.Visible=v.X>=390
		s.close.Size=UDim2.fromOffset(L.Touch,L.Touch)
		s.tabs.Position=UDim2.new(.5,0,0,if split then L.Header+L.Touch/2 else L.Header/2)
		s.tabs.Size=if split then UDim2.new(1,-2*L.Gap,0,L.Touch) else UDim2.fromOffset(360,L.Touch)
		for _,node in s.tabs:GetChildren() do
			if node:IsA("TextButton") then node.Size=UDim2.new(.5,-L.Gap/2,1,0) end
		end
		s.host.Position=UDim2.fromOffset(0,top)
		s.host.Size=UDim2.new(1,0,1,-top)
		s.status.Position=UDim2.fromOffset(L.Margin,top+L.Gap)
		s.status.Size=UDim2.new(1,-2*L.Margin,0,L.Touch)
		s.status.ZIndex=10
		for _,grid in s.grids do
			grid.HorizontalAlignment=Enum.HorizontalAlignment.Center
			grid.CellSize=if v.X<760 then UDim2.new(1,-4,0,s.cardHeight) else UDim2.new(.5,-8,0,s.cardHeight)
		end
	end
	return Theme.bindViewportChanged(resize)
end
return Store
