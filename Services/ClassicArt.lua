--------------------------------------------------------------------------------------------------------
--
-- Services/ClassicArt.lua
-- Uses Classic-native windows, portraits and spellbook navigation tabs.
--
----------------------

local _, ns = ...
if ns.blocked or not (ns.Compat.isEra or ns.Compat.isTBC or ns.Compat.isMists) then return end
local ex, A, Art, S = ns.ex, ns.Appearance, ns.FrameArt, {}
ns.ClassicArt = S

--------------------------------------------------------------------------------------------------------
--                                         Native Icon Frames                                         --
--------------------------------------------------------------------------------------------------------

local originalSideTab = Art.SideTab
function Art.SideTab(button, active, hover)
    originalSideTab(button, active, hover)
    local tab = button.sideTabArt
    if not tab then return end
    -- Keep native Classic tab art while leaving Modern buttons alone.
    local enabled = button.navigationIconMode and ex.cfg.style ~= "modern"
    if not enabled then
        if tab.classicBorder then tab.classicBorder:Hide(); tab.classicFill:Hide() end
        if tab.spellbook then tab.spellbook:Hide() end
        return
    end
    if not button.actionDock then
        if not tab.spellbook then tab.spellbook=button:CreateTexture(nil,"BACKGROUND",nil,2) end
        -- Preserve Blizzard's complete 64px sheet and its attachment to the window.
        -- The 32px native icon is centered 13px left and 5px above the sheet center.
        local size=button.navigationIcon:GetWidth()/32
        local bottom=button.navigationIconPosition=="bottom"
        tab.spellbook:ClearAllPoints()
        tab.spellbook:SetPoint("CENTER",button.navigationIcon,"CENTER",(bottom and -5 or 13)*size,(bottom and -13 or -5)*size)
        tab.spellbook:SetSize(64*size,64*size)
        tab.spellbook:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
        tab.spellbook:SetTexCoord(0,1,0,1)
        tab.spellbook:SetRotation(bottom and -math.pi/2 or 0)
        tab.spellbook:SetDesaturated(ex.cfg.style=="dark")
        if ex.cfg.style=="forever" then tab.spellbook:SetVertexColor(1,0.82,0.5,1)
        elseif ex.cfg.style=="dark" then tab.spellbook:SetVertexColor(0.7,0.7,0.7,1)
        else tab.spellbook:SetVertexColor(1,1,1,1) end
        tab.spellbook:Show(); tab.background:Hide(); tab.native=false
        if tab.maskApplied then button.navigationIcon:RemoveMaskTexture(tab.mask); tab.maskApplied=nil end
        for _,texture in ipairs({tab.selected,tab.hover}) do
            texture:ClearAllPoints(); texture:SetAllPoints(button.navigationIcon)
            texture:SetRotation(0); texture:SetBlendMode("ADD")
            texture:SetDesaturated(ex.cfg.style=="dark")
            texture:SetVertexColor(1,1,1,1)
        end
        if bottom then
            tab.selected:ClearAllPoints()
            tab.selected:SetPoint("CENTER",button.navigationIcon,"CENTER",0,-1)
            tab.selected:SetSize(button.navigationIcon:GetWidth(),button.navigationIcon:GetHeight())
        end
        tab.selected:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        tab.selected:SetAlpha(1); tab.selected:SetShown(not not active)
        tab.hover:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
        tab.hover:SetAlpha(0.35); tab.hover:SetShown(not not hover)
        return
    end
    if not tab.classicBorder then
        tab.classicFill = button:CreateTexture(nil, "BACKGROUND", nil, 2)
        tab.classicFill:SetAllPoints(button)
        tab.classicFill:SetColorTexture(0.025, 0.025, 0.025, 1)
        -- Guild crest layers are child frames; keep the border above their artwork too.
        tab.classicBorderHost = CreateFrame("Frame", nil, button)
        tab.classicBorderHost:SetAllPoints(button)
        tab.classicBorderHost:SetFrameLevel(button:GetFrameLevel() + 4)
        tab.classicBorderHost:EnableMouse(false)
        tab.classicBorder = tab.classicBorderHost:CreateTexture(nil, "OVERLAY", nil, 3)
        tab.classicBorder:SetAllPoints(button)
        tab.classicBorder:SetTexture("Interface\\Buttons\\UI-Quickslot2")
        -- Native Classic ActionButtonTemplate crops the transparent slot margins.
        tab.classicBorder:SetTexCoord(0.1875, 0.796875, 0.1875, 0.796875)
    end
    tab.background:Hide()
    tab.native = false
    if tab.maskApplied then
        button.navigationIcon:RemoveMaskTexture(tab.mask)
        tab.maskApplied = nil
    end
    local dark = ex.cfg.style == "dark"
    tab.classicBorder:SetDesaturated(ex.cfg.style ~= "forever")
    local shade = dark and 0.55 or 1
    tab.classicBorder:SetVertexColor(shade, shade, shade, 1)
    tab.classicFill:Show(); tab.classicBorder:Show()
    for _, texture in ipairs({tab.selected, tab.hover}) do
        texture:ClearAllPoints(); texture:SetAllPoints(button)
        texture:SetRotation(0)
        texture:SetBlendMode("ADD")
    end
    tab.selected:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    tab.selected:SetAlpha(0.6); tab.selected:SetShown(not not active)
    tab.hover:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    tab.hover:SetAlpha(0.35); tab.hover:SetShown(not not hover)
end

--------------------------------------------------------------------------------------------------------
--                                      Native Window And Portrait                                    --
--------------------------------------------------------------------------------------------------------

-- The Classic template owns the rock tiling, title band and circular border geometry.
local function Window()
    if S.window then return S.window end
    local frame = CreateFrame("Frame", nil, ex, "PortraitFrameTemplateNoCloseButton")
    frame:EnableMouse(false)
    frame:SetFrameLevel(math.max(0, ex:GetFrameLevel() - 1))
    frame:SetPoint("TOPLEFT", ex, "TOPLEFT", 12, -12)
    frame:SetPoint("BOTTOMRIGHT", ex, "BOTTOMRIGHT", -35, 2)
    if frame.TitleText then frame.TitleText:Hide() end
    if frame.TitleContainer then frame.TitleContainer:Hide() end
    if frame.PortraitContainer then frame.PortraitContainer:Hide() end
    if frame.portrait then frame.portrait:Hide() end
    if frame.NineSlice then frame.NineSlice:Hide() end
    S.window = frame
    return frame
end

local originalPortrait = A.UpdatePortrait
function A.UpdatePortrait()
    originalPortrait()
    if not ex.cfg then return end
    local textured = A.TexturedStyle()
    if textured and ex.portraitMask then
        -- Use the same wrapping and clipping as the native Classic PortraitFrame.
        ex.portraitMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask",
            "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        ex.portraitMask:ClearAllPoints()
        ex.portraitMask:SetPoint("TOPLEFT", ex.portrait, "TOPLEFT", 2, -2)
        ex.portraitMask:SetPoint("BOTTOMRIGHT", ex.portrait, "BOTTOMRIGHT", -5, 4)
        if not S.portraitFill then
            local fill = ex:CreateTexture(nil, "ARTWORK", nil, 0)
            fill:SetAllPoints(ex.portrait); fill:SetColorTexture(0, 0, 0, 1)
            fill:AddMaskTexture(ex.portraitMask)
            S.portraitFill = fill
        end
    end
    if S.portraitFill then S.portraitFill:SetShown(textured) end
end

local originalApply = A.Apply
function A.Apply()
    originalApply()
    if not ex.cfg then return end
    local textured = A.TexturedStyle()
    if not S.closeTextures then
        S.closeTextures = {}
        for _,method in ipairs({"GetNormalTexture","GetPushedTexture","GetDisabledTexture","GetHighlightTexture"}) do
            local texture = ex.close[method] and ex.close[method](ex.close)
            if texture then S.closeTextures[#S.closeTextures+1] = texture end
        end
    end
    local nativeClose=ex.cfg.style=="classic" or textured
    for _,texture in ipairs(S.closeTextures) do
        -- Classic's 32px sheet contains only a 19x18px button at (6,7).
        if nativeClose then texture:SetTexCoord(6/32,25/32,7/32,25/32)
        else texture:SetTexCoord(0,1,0,1) end
    end
    if ex.cfg.style=="classic" then ex.close:SetSize(22,22) end
    if not textured then
        if S.window then S.window:Hide() end
        return
    end
    local frame, skin = Window(), ex.styleSkin
    -- Align visible chrome to the drawn corner instead of the padded frame bounds.
    ex.close:ClearAllPoints()
    ex.close:SetSize(22,22)
    ex.close:SetPoint("TOPRIGHT", frame.TopRightCorner, "TOPRIGHT", 0, 1)
    skin.fill:Hide(); skin.headerFill:Hide(); skin.band:Hide()
    Art.Show(skin.edges, false)
    Art.Show(skin.metal.native, false); Art.Show(skin.metal.fallback, false)
    local dark = ex.cfg.style == "dark"
    for _, region in ipairs({frame:GetRegions()}) do
        if region.SetDesaturated then
            region:SetDesaturated(dark)
            local shade = dark and 0.45 or 1
            region:SetVertexColor(shade, shade, shade, 1)
        end
    end
    frame:Show()
end
