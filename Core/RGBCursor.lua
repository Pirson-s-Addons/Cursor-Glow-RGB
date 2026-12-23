--========================================================
-- RGBCursor.lua
--========================================================

local _, addon = ...
addon = addon or RGBCursor -- clientes < 3.0 no pasan argumentos

--------------------------------------------------
-- DEFAULT SETTINGS
--------------------------------------------------
local defaults = {
    size = 28,

    color = {
        r = 1,
        g = 1,
        b = 1,
        a = 0.8
    },

    customColor = {
        r = 1,
        g = 1,
        b = 1,
        a = 0.8
    },

    offsetX = 12,
    offsetY = -12,

    style = "Blue",
    shape = "Glow",

    glowEnabled = true,
    hideOnLeftClick = false,
    hideOnRightClick = true,
    trail = false,
}
addon.defaults = defaults

--------------------------------------------------
-- SHAPES (aura texture, independent from the color style)
-- Cada nombre mapea a img/cursor_<nombre en minusculas>.tga; las texturas
-- se generan con _project/tools/gen_cursor_shapes.py
--------------------------------------------------
addon.shapes = {}
for _, name in ipairs({ "Glow", "Circle", "Ring", "Dot", "Crosshair", "Reticle", "Corners", "Diamond" }) do
    addon.shapes[name] = "Interface\\AddOns\\RGBCursor\\img\\cursor_" .. name:lower()
end

--------------------------------------------------
-- RESPLANDOR ADAPTATIVO
-- La textura Glow lleva la mano pintada: cuando el juego cambia el cursor
-- (espada, bocadillo, buzon...) se veia la mano debajo. No hay API que diga
-- que cursor pinta el juego, asi que se deduce de lo que hay bajo el raton:
-- silueta del cursor real solo cuando es seguro; si no, un halo redondo, que
-- no choca con ninguno. nil = la mano de siempre.
--------------------------------------------------
local CURSOR = "Interface\\Cursor\\"
local HALO = "Interface\\AddOns\\RGBCursor\\img\\cursor_halo"

function addon.GlowTexture()
    if GetCursorInfo and GetCursorInfo() then return HALO end -- objeto o hechizo en la mano
    if SpellIsTargeting and SpellIsTargeting() then return CURSOR .. "Cast" end

    local focus = addon.GetMouseFocus()
    if focus and focus ~= WorldFrame then return nil end -- sobre la interfaz

    if UnitExists("mouseover") then
        if UnitCanAttack("player", "mouseover") and not UnitIsDead("mouseover") then
            return CURSOR .. "Attack"
        end
        if UnitIsPlayer("mouseover") then return nil end
        return HALO -- PNJ (hablar, comprar, posadero...) o cadaver que saquear
    end

    -- objeto del mundo (buzon, hierba, veta...): solo se nota por su tooltip
    if GameTooltip:IsShown() and GameTooltip:GetOwner() == UIParent then return HALO end
    return nil
end

--------------------------------------------------
-- STYLES (color / animacion)
--------------------------------------------------
addon.styles = {

    ["Blue"] = {
        mode = "static",
        color = { r = 0, g = 0.6, b = 1 }
    },

    ["Cyan"] = {
        mode = "static",
        color = { r = 0, g = 1, b = 1 }
    },

    ["Green"] = {
        mode = "static",
        color = { r = 0, g = 1, b = 0 }
    },

    ["Lime"] = {
        mode = "static",
        color = { r = 0.5, g = 1, b = 0 }
    },

    ["Yellow"] = {
        mode = "static",
        color = { r = 1, g = 1, b = 0 }
    },

    ["Orange"] = {
        mode = "static",
        color = { r = 1, g = 0.5, b = 0 }
    },

    ["Red"] = {
        mode = "static",
        color = { r = 1, g = 0, b = 0 }
    },

    ["Pink"] = {
        mode = "static",
        color = { r = 1, g = 0.4, b = 0.7 }
    },

    ["Purple"] = {
        mode = "static",
        color = { r = 0.6, g = 0, b = 1 }
    },

    ["Magenta"] = {
        mode = "static",
        color = { r = 1, g = 0, b = 1 }
    },

    ["White"] = {
        mode = "static",
        color = { r = 1, g = 1, b = 1 }
    },

    --------------------------------------------------
    -- RGB ANIMATION
    --------------------------------------------------
    ["RGB"] = {
        mode = "rgb"
    },

    --------------------------------------------------
    -- CUSTOM COLOR
    --------------------------------------------------
    ["Custom"] = {
        mode = "custom"
    },
}

local db
local frame
local texture

-- Por si algun cliente antiguo no lo trae: sin el, "ocultar al pulsar" no hace
-- nada en vez de lanzar un error en cada frame.
local IsMouseButtonDown = IsMouseButtonDown or function() return false end

-- Interfaz de mando activa (Retail y Forever); en clientes sin ella, nunca
local function GamepadUI()
    local T = Enum and Enum.InputDeviceInterfaceType
    local style = C_InputInterfaceStyle and C_InputInterfaceStyle.GetCurrentStyle
    return T and T.Gamepad and style and style() == T.Gamepad or false
end

--------------------------------------------------
-- INIT
--------------------------------------------------
function addon:Initialize()
    RGBCursorDB = RGBCursorDB or {}
    db = RGBCursorDB

    for k, v in pairs(defaults) do
        if db[k] == nil then
            if type(v) == "table" then
                db[k] = {}

                for tk, tv in pairs(v) do
                    db[k][tk] = tv
                end
            else
                db[k] = v
            end
        end
    end

    if not addon.styles[db.style] then
        db.style = "Blue"
    end

    if not addon.shapes[db.shape] then
        db.shape = "Glow"
    end

    self.db = db
    self:CreateUI()
end

--------------------------------------------------
-- CREATE UI
--------------------------------------------------
function addon:CreateUI()
    if frame then
        return
    end

    frame = CreateFrame("Frame", "RGBCursorGlowFrame", UIParent)

    addon.SetSize(frame, db.size, db.size)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetFrameLevel(9999)

    texture = frame:CreateTexture(nil, "BACKGROUND")
    texture:SetAllPoints(frame)

    texture:SetBlendMode("ADD")

    self:Update()

    frame:Show()

    -- La posicion va en cada fotograma; el color y la forma, 30 veces por segundo
    local sinceStyle, hidden, lastX, lastY = 0, false, nil, nil
    frame:SetScript("OnUpdate", function(_, elapsed)
        -- Con la interfaz de mando no hay raton: el brillo se quedaria clavado donde estuvo
        local shouldHide = GamepadUI() or (addon.db.hideOnLeftClick and IsMouseButtonDown("LeftButton")) or (addon.db.hideOnRightClick and IsMouseButtonDown("RightButton")) or false
        if shouldHide ~= hidden then
            hidden = shouldHide
            if hidden then texture:Hide() else texture:Show() end
        end
        if not hidden then
            local x, y = GetCursorPosition()
            local scale = UIParent:GetEffectiveScale()
            x, y = x / scale + db.offsetX, y / scale + db.offsetY
            if x ~= lastX or y ~= lastY then
                lastX, lastY = x, y
                frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
                if db.trail and db.glowEnabled then addon.DropTrail(x, y) end
            end
        end
        addon.FadeTrail()

        sinceStyle = sinceStyle + elapsed
        if sinceStyle >= 1 / 30 then
            sinceStyle = 0
            addon:Update()
        end
    end)
end

--------------------------------------------------
-- ESTELA
-- Halos que se quedan por donde pasa el raton, encogen y se apagan, con el color
-- del estilo. Se reutilizan siempre los mismos.
--------------------------------------------------
local TRAIL_LENGTH, TRAIL_TIME, TRAIL_GAP = 16, 0.35, 5
local trail, trailNext, trailAlive = {}, 1, 0
local trailX, trailY = 0, 0
local colorR, colorG, colorB, colorA = 1, 1, 1, 1

function addon.DropTrail(x, y)
    if (x - trailX) ^ 2 + (y - trailY) ^ 2 < TRAIL_GAP ^ 2 then return end
    trailX, trailY = x, y
    local dot = trail[trailNext]
    if not dot then
        dot = frame:CreateTexture(nil, "BACKGROUND")
        dot:SetTexture(HALO)
        dot:SetBlendMode("ADD")
        trail[trailNext] = dot
    end
    trailNext = trailNext % TRAIL_LENGTH + 1
    if not dot.born then trailAlive = trailAlive + 1 end
    dot.born = GetTime()
    dot:SetVertexColor(colorR, colorG, colorB)
    dot:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    dot:Show()
end

function addon.FadeTrail()
    if trailAlive == 0 then return end
    local now = GetTime()
    for _, dot in pairs(trail) do
        if dot.born then
            local left = 1 - (now - dot.born) / TRAIL_TIME
            if left <= 0 then
                dot.born = nil
                trailAlive = trailAlive - 1
                dot:Hide()
            else
                addon.SetSize(dot, db.size * left, db.size * left)
                dot:SetAlpha(left * colorA)
            end
        end
    end
end

--------------------------------------------------
-- UPDATE
--------------------------------------------------
function addon:Update()
    if not frame then
        return
    end

    addon.SetSize(frame, db.size, db.size)

    local styleData = addon.styles[db.style]
        or addon.styles["Blue"]

    local adaptive = (db.shape == "Glow" or not addon.shapes[db.shape]) and addon.GlowTexture()
    texture:SetTexture(adaptive or addon.shapes[db.shape] or addon.shapes["Glow"])
    -- la silueta del cursor del juego viene en color: en gris, la tine el estilo
    if texture.SetDesaturated then texture:SetDesaturated(adaptive and true or false) end

    --------------------------------------------------
    -- GLOW DISABLED
    --------------------------------------------------
    if not db.glowEnabled then
        texture:SetVertexColor(1, 1, 1, 0)
        return
    end

    local mode = styleData.mode or "static"
    local r, g, b, a = 1, 1, 1, db.color.a
    if mode == "static" then
        local c = styleData.color
        r, g, b = c.r, c.g, c.b
    elseif mode == "rgb" then
        local t = GetTime() * 2.5
        r = math.sin(t) * 0.5 + 0.5
        g = math.sin(t + 2) * 0.5 + 0.5
        b = math.sin(t + 4) * 0.5 + 0.5
    elseif mode == "custom" then
        local c = db.customColor or defaults.customColor
        r, g, b, a = c.r, c.g, c.b, c.a
    end
    texture:SetVertexColor(r, g, b, a)
    colorR, colorG, colorB, colorA = r, g, b, a
end

--------------------------------------------------
-- EVENTS
--------------------------------------------------
local eventFrame = CreateFrame("Frame")

eventFrame:RegisterEvent("ADDON_LOADED")

eventFrame:SetScript("OnEvent", function(_, _, arg1)
    if arg1 == addon.NAME then
        addon:Initialize()
    end
end)

--------------------------------------------------
-- SLASH COMMANDS
--------------------------------------------------
SLASH_RGBC1 = "/rgbc"
SLASH_RGBC2 = "/rgbcursor"

SlashCmdList["RGBC"] = function()
    addon.OpenConfig()
end

-- Menu de addons del minimapa (## AddonCompartmentFunc del .toc): lo mismo que el comando
function RGBCursor_OnAddonCompartmentClick()
    local open = SlashCmdList and SlashCmdList.RGBC
    if open then open("") end
end
