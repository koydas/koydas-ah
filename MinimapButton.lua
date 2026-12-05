-- Koydas - AH: round button on the minimap edge, same look as the
-- Koydas one. Click: open / close the panel (tab used last). Right-click: the
-- Tradeskills tab. Drag: slide it around the minimap. /kah minimap: hide it.
local _, ns = ...

local GOLD = { r = 0.88, g = 0.72, b = 0.38 }
local SIZE = 30
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local ICON = "Interface\\Icons\\INV_Misc_Coin_01"
local DEFAULT_ANGLE = 190 -- Koydas' own button sits at 225

local b = CreateFrame("Button", "KoydasAHMinimapButton", Minimap)
b:SetSize(SIZE, SIZE)
b:SetFrameStrata("MEDIUM")
b:SetFrameLevel(Minimap:GetFrameLevel() + 20)
b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
b:RegisterForDrag("LeftButton")
b:Hide()

local function Circle(layer, inset, r, g, bl, a, texture)
	local t = b:CreateTexture(nil, layer)
	if texture then t:SetTexture(texture) else t:SetColorTexture(r, g, bl, a) end
	t:SetPoint("TOPLEFT", inset, -inset)
	t:SetPoint("BOTTOMRIGHT", -inset, inset)
	local m = b:CreateMaskTexture()
	m:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	m:SetAllPoints(t)
	t:AddMaskTexture(m)
	return t
end
Circle("BACKGROUND", 0, GOLD.r, GOLD.g, GOLD.b, 1)  -- gold ring
Circle("BORDER", 2, 0, 0, 0, 1)                     -- dark inside
Circle("ARTWORK", 4, nil, nil, nil, nil, ICON)      -- coin icon
Circle("HIGHLIGHT", 4, 1, 1, 1, 0.2)

local function Place()
	local radius = Minimap:GetWidth() / 2 + 4
	local a = math.rad(ns.db.minimapAngle or DEFAULT_ANGLE)
	b:ClearAllPoints()
	b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * radius, math.sin(a) * radius)
end

local function DragUpdate()
	local mx, my = Minimap:GetCenter()
	local px, py = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	local angle = math.deg(math.atan2(py / scale - my, px / scale - mx)) % 360
	ns.db.minimapAngle = math.floor(angle / 5 + 0.5) * 5 % 360
	Place()
end

b:SetScript("OnClick", ns.ui.Deferred(function(_, button)
	local panel = ns.ui.panel
	if button == "RightButton" then
		ns.ShowTab("trade")
	elseif panel:IsShown() then
		panel:Hide()
	else
		ns.ShowTab()
	end
end))
b:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", DragUpdate) end)
b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
b.tipText = table.concat({
	"|cffffd100Koydas - AH|r",
	"Click: open / close (last tab)",
	"Right-click: Tradeskills",
	"Drag: move this button",
}, "\n")
b:SetScript("OnEnter", ns.ui.Deferred(ns.ui.ShowTip))
b:SetScript("OnLeave", ns.ui.Deferred(ns.ui.HideTip))

function ns.RefreshMinimapButton()
	if not ns.db then return end
	Place()
	b:SetShown(not ns.db.minimapHidden)
end

-- Follow the minimap's size (Edit Mode) through our own frame covering it,
-- rather than a hook on the minimap.
local sizeWatch = CreateFrame("Frame", nil, UIParent)
sizeWatch:SetAllPoints(Minimap)
sizeWatch:SetScript("OnSizeChanged", function()
	C_Timer.After(0, ns.RefreshMinimapButton)
end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() ns.RefreshMinimapButton() end)
