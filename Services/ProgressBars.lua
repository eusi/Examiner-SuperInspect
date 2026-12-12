--------------------------------------------------------------------------------------------------------
--
-- Services/ProgressBars.lua
-- Creates consistent framed progress bars with centered value labels.
--
----------------------

local _, ns = ...
if ns.blocked then return end
local C, B = ns.Compat, {}
ns.ProgressBars = B
local fillRed, fillGreen, fillBlue = 51, 140, 217
B.colorCode = string.format("|cff%02x%02x%02x", fillRed, fillGreen, fillBlue)

--------------------------------------------------------------------------------------------------------
--                                          Shared Controls                                           --
--------------------------------------------------------------------------------------------------------

-- Create one blue progress bar with a dark background and a restrained native border.
function B.Create(parent, simpleBorder)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetHeight(16)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(fillRed / 255, fillGreen / 255, fillBlue / 255)
    bar:SetMinMaxValues(0, 100)
    local background = bar:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0, 0, 0, 0.9)
    local labelParent = bar
    if simpleBorder then
        local outline = bar:CreateTexture(nil, "BACKGROUND", nil, -1)
        outline:SetPoint("TOPLEFT", -1, 1)
        outline:SetPoint("BOTTOMRIGHT", 1, -1)
        outline:SetColorTexture(0.40, 0.40, 0.40, 1)
        bar.outline = outline
    else
        local border = CreateFrame("Frame", nil, bar, "BackdropTemplate")
        border:SetAllPoints()
        border:SetFrameLevel(bar:GetFrameLevel() + 1)
        border:EnableMouse(false)
        border:SetBackdrop({edgeFile="Interface\\Tooltips\\UI-Tooltip-Border", edgeSize=8})
        border:SetBackdropBorderColor(0.6, 0.55, 0.45, 1)
        labelParent = border
    end
    local label = ns.Fonts.Create(labelParent, nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("CENTER", bar, "CENTER")
    label:SetJustifyH("CENTER")
    label:SetTextColor(1, 1, 1)
    label:SetShadowColor(0, 0, 0, 1)
    label:SetShadowOffset(1, -1)
    bar.text = label
    return bar
end

-- Match PvP frame edges to the active style without changing progress colors.
function B.ApplyPvPStyle(bar)
    if not bar.outline then return end
    local style = ns.ex.cfg.style
    if style == "classic" or style == "forever" then
        bar.outline:SetColorTexture(0.55, 0.46, 0.33, 1)
    elseif style == "modern" then
        bar.outline:SetColorTexture(0.34, 0.34, 0.34, 1)
    else
        bar.outline:SetColorTexture(0.40, 0.40, 0.40, 1)
    end
end

-- Fill only from known finite values; preserve the actual counters in the label.
function B.Set(bar, value, maximum, label)
    local valid = C.IsNumber(value) and C.IsNumber(maximum)
        and value >= 0 and value < math.huge and maximum > 0 and maximum < math.huge
    bar:SetMinMaxValues(0, valid and maximum or 100)
    bar:SetValue(valid and math.min(value, maximum) or 0)
    bar.text:SetText(label or (valid and (C.FormatNumber(value) .. " / " .. C.FormatNumber(maximum)) or ""))
    return valid
end
