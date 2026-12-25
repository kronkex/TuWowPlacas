-- TuWoW Placas v0.22
-- Base visual + Menu de opciones en el juego + Icono de minimapa + SavedVariables

local MEDIA = "Interface\\AddOns\\TuWowPlacas\\media\\"
local BORDE_NORMAL = "Interface\\Tooltips\\Nameplate-Border"

local DEFAULTS = {
    ancho = 120,
    alto = 8,
    offsetY = 16,
    vidaModo = "cantidad", -- "porciento", "cantidad", "ambos", "nada"
    tamNombre = 12,
    tamNivel = 12,
    tamTipo = 11,
    tamDebuff = 42,
    tamTiempo = 12,
    alfaDebuff = 0.66,
    mostrarCombos = true,
    alfaCombos = 0.66,
    mostrarAlertas = true,
    tamCalavera = 36,
    mostrarCast = true,
    mostrarPoder = true,
    altoPoder = 6,
    anchoPoder = 120,
    minimapAngle = 225,
    mostrarMinimap = true,
    otrosObjetivos = true,
    bloquearOtrosObjetivos = false,
    otrosObjPos = nil,
}
local modoPruebaOtros = false

TuWowPlacasDB = TuWowPlacasDB or {}

local function CopiarDefaults()
    for k, v in pairs(DEFAULTS) do
        if TuWowPlacasDB[k] == nil then
            TuWowPlacasDB[k] = v
        end
    end
end
CopiarDefaults()

local DB = TuWowPlacasDB
local placasCreadas = {}

local function EsPlaca(marco)
    if marco:GetName() and not marco:GetName():find("^NamePlate") then return false end
    local _, borde = marco:GetRegions()
    return borde and borde:GetObjectType() == "Texture"
        and borde:GetTexture() == BORDE_NORMAL
end

-- Pastilla redondeada: media luna, centro liso y media luna
local function Pastilla(padre, capa, alto, imagen)
    local textura = MEDIA .. (imagen or "circulo")
    local function Parte(u1, u2)
        local t = padre:CreateTexture(nil, capa)
        t:SetTexture(textura)
        t:SetTexCoord(u1, u2, 0, 1)
        t:SetHeight(alto)
        t:SetWidth(alto / 2)
        return t
    end
    local izq, centro, der = Parte(0, 0.5), Parte(0.49, 0.51), Parte(0.5, 1)
    centro:SetPoint("LEFT", izq, "RIGHT", 0, 0)
    der:SetPoint("LEFT", centro, "RIGHT", 0, 0)
    local partes = { izq, centro, der }
    local p = {}
    function p.Poner(x, ancho)
        izq:ClearAllPoints()
        izq:SetPoint("LEFT", padre, "LEFT", x, 0)
        centro:SetWidth(math.max(ancho - alto, 0.01))
    end
    function p.Alto(nuevoAlto)
        for _, t in ipairs(partes) do
            t:SetHeight(nuevoAlto)
        end
        izq:SetWidth(nuevoAlto / 2)
        der:SetWidth(nuevoAlto / 2)
    end
    function p.Color(rojo, verde, azul, alfa)
        for _, t in ipairs(partes) do t:SetVertexColor(rojo, verde, azul, alfa or 1) end
    end
    function p.Ver(visible)
        for _, t in ipairs(partes) do
            if visible then t:Show() else t:Hide() end
        end
    end
    return p
end

local function FormatearNumero(n)
    if n >= 1000000 then
        return string.format("%.1fm", n / 1000000)
    elseif n >= 1000 then
        return string.format("%.1fk", n / 1000)
    else
        return tostring(math.floor(n + 0.5))
    end
end

local function FormatearTiempo(seg)
    if seg >= 60 then
        return string.format("%dm", math.ceil(seg / 60))
    elseif seg >= 10 then
        return string.format("%d", math.ceil(seg))
    else
        return string.format("%.1f", seg)
    end
end

-- El resplandor del juego indica amenaza: mostramos calaveras con su color
local function Amenaza(placa)
    local barra = placa.barra
    if not DB.mostrarAlertas or not placa.brillo:IsShown() then
        barra.alerta:Hide()
        return
    end
    barra.alerta:Show()
end

local COLOR_DEBUFF = {
    Magic   = { 0.20, 0.60, 1.00 },
    Curse   = { 0.60, 0.00, 1.00 },
    Disease = { 0.60, 0.40, 0.00 },
    Poison  = { 0.00, 0.70, 0.00 },
}

local function EsObjetivo(placa)
    if not UnitExists("target") or not placa.marco or not placa.marco:IsShown() then
        return false
    end
    if placa.nombre:GetText() ~= UnitName("target") then
        return false
    end
    -- En 3.3.5a, placa.marco (el frame raiz de la nameplate) tiene alpha == 1
    -- SOLO en el objetivo seleccionado cuando existe un target; las demas bajan a ~0.6.
    local a = placa.marco:GetAlpha()
    return a and a > 0.99
end

local function ActualizarCombosYDebuffs(placa)
    local barra = placa.barra
    local combos = barra.combos
    local debuffs = barra.debuffs
    if not combos or not debuffs then return end

    if not EsObjetivo(placa) then
        combos:Hide()
        debuffs:Hide()
        return
    end

    -- Puntos de combo (Rogue / Druida felino)
    local puntos = DB.mostrarCombos and (GetComboPoints("player", "target") or 0) or 0
    if puntos > 0 then
        combos:SetAlpha(DB.alfaCombos)
        combos:Show()
        for i = 1, 5 do
            local orb = combos.orbes[i]
            if i <= puntos then
                orb.relleno:SetVertexColor(1.0, 0.84, 0.08, 1)
                orb.borde:SetVertexColor(1.0, 0.92, 0.35, 1)
                orb.relleno:Show()
                if orb.brillo then orb.brillo:Show() end
            else
                orb.borde:SetVertexColor(0.35, 0.28, 0.10, 0.45)
                orb.relleno:Hide()
                if orb.brillo then orb.brillo:Hide() end
            end
        end
    else
        combos:Hide()
    end

    -- Debuffs propios en el objetivo (estilo PlateBuffs)
    local ahora = GetTime()
    local usados = 0
    local MAX_DEBUFFS = 6
    local tam = DB.tamDebuff
    local sep = tam + 4
    for i = 1, 40 do
        if usados >= MAX_DEBUFFS then break end
        local _, _, icono, cant, tipo, duracion, expira, lanzador = UnitDebuff("target", i)
        if not icono then break end
        if lanzador == "player" then
            usados = usados + 1
            local slot = debuffs.iconos[usados]
            slot.tex:SetTexture(icono)

            local c = tipo and COLOR_DEBUFF[tipo]
            if c then
                slot.borde:SetTexture(c[1], c[2], c[3], 0.85)
            else
                slot.borde:SetTexture(0.75, 0.12, 0.12, 0.80)
            end

            if cant and cant > 1 then
                slot.cant:SetText(cant)
            else
                slot.cant:SetText("")
            end

            if duracion and duracion > 0 and expira then
                local rest = expira - ahora
                if rest > 0 then
                    slot.tiempo:SetText(FormatearTiempo(rest))
                    if rest <= 3 then
                        slot.tiempo:SetTextColor(1, 0.25, 0.2)
                    elseif rest <= 6 then
                        slot.tiempo:SetTextColor(1, 0.85, 0.2)
                    else
                        slot.tiempo:SetTextColor(0.4, 1, 0.4)
                    end
                else
                    slot.tiempo:SetText("")
                end
            else
                slot.tiempo:SetText("")
            end
            slot:Show()
        end
    end

    for i = usados + 1, MAX_DEBUFFS do
        debuffs.iconos[i]:Hide()
    end

    if usados > 0 then
        local anchoTotal = usados * sep - 4
        debuffs:SetWidth(anchoTotal)
        debuffs:SetAlpha(DB.alfaDebuff)
        debuffs:ClearAllPoints()
        if combos:IsShown() then
            debuffs:SetPoint("BOTTOM", combos, "TOP", 0, DB.tamTiempo + 6)
        else
            debuffs:SetPoint("BOTTOM", barra.nombre, "TOP", 0, DB.tamTiempo + 4)
        end
        debuffs:Show()
    else
        debuffs:Hide()
    end
end

local COLOR_PODER = {
    [0] = { 0.15, 0.45, 1.00 }, -- Mana
    [1] = { 0.90, 0.15, 0.15 }, -- Ira
    [2] = { 0.20, 0.85, 0.25 }, -- Enfoque
    [3] = { 0.95, 0.85, 0.15 }, -- Energia
    [6] = { 0.00, 0.82, 1.00 }, -- Poder runico
}

local function ResolverUnidadConPoder(placa)
    local nombre = placa.nombre:GetText()
    if not nombre then return nil end
    if UnitExists("target") and UnitName("target") == nombre and placa.original:IsShown() then
        return "target"
    end
    if UnitExists("mouseover") and UnitName("mouseover") == nombre then
        return "mouseover"
    end
    return nil
end

local function ActualizarPoderYPosiciones(placa)
    local barra = placa.barra
    local poder = barra.poder
    local castBar = barra.cast
    if not poder or not castBar then return end

    local unidad = DB.mostrarPoder and ResolverUnidadConPoder(placa) or nil
    local mostrarPoder = false
    if unidad and UnitPowerMax then
        local maxP = UnitPowerMax(unidad)
        if maxP and maxP > 0 then
            local valP = UnitPower(unidad) or 0
            local tipoP = UnitPowerType(unidad) or 0
            local parte = math.max(0, math.min(1, valP / maxP))
            local altoP = DB.altoPoder or 6
            local anchoP = DB.anchoPoder or DB.ancho

            poder:SetHeight(altoP)
            poder:SetWidth(anchoP)
            poder.fondo.Alto(altoP)
            poder.fondo.Poner(0, anchoP)
            poder.relleno.Alto(altoP)
            poder.relleno.Ver(parte > 0)
            poder.relleno.Poner(0, math.max(anchoP * parte, altoP))

            local col = COLOR_PODER[tipoP] or COLOR_PODER[0]
            poder.relleno.Color(col[1], col[2], col[3], 0.95)
            poder:Show()
            mostrarPoder = true
        end
    end
    if not mostrarPoder then
        poder:Hide()
    end

    -- Mover nivel/tipo y barra de casteo sin que choquen
    barra.nivel:ClearAllPoints()
    if mostrarPoder then
        barra.nivel:SetPoint("TOPLEFT", poder, "BOTTOMLEFT", 2, -4)
    else
        barra.nivel:SetPoint("TOPLEFT", barra, "BOTTOMLEFT", 2, -5)
    end

    castBar:ClearAllPoints()
    if mostrarPoder then
        castBar:SetPoint("TOP", poder, "BOTTOM", 0, -21)
    else
        castBar:SetPoint("TOP", barra, "BOTTOM", 0, -20)
    end
end

local function Actualizar(placa)
    Amenaza(placa)
    local barra, original = placa.barra, placa.original
    local ancho, alto = DB.ancho, DB.alto
    local minimo, maximo = original:GetMinMaxValues()
    local actual = original:GetValue()
    local parte = 0
    if maximo > minimo then parte = (actual - minimo) / (maximo - minimo) end
    barra.vida.Ver(parte > 0)
    barra.vida.Poner(0, math.max(ancho * parte, alto))
    barra.vida.Color(1, 0.86, 0.12)

    -- la barra es siempre dorada: la reaccion se ve en el color del nombre
    local rojo, verde, azul = original:GetStatusBarColor()
    if verde > 0.9 and azul < 0.1 and rojo > 0.9 then
        barra.nombre:SetTextColor(1, 0.9, 0.2)
    elseif rojo > 0.9 and verde < 0.1 then
        barra.nombre:SetTextColor(1, 0.35, 0.3)
    else
        barra.nombre:SetTextColor(rojo, verde, azul)
    end

    -- Texto de vida: porcentaje / cantidad / ambos / nada
    local pct = math.floor(parte * 100 + 0.5)
    local modo = DB.vidaModo
    if modo == "porciento" then
        barra.porciento:SetText(pct .. "%")
    elseif modo == "cantidad" then
        barra.porciento:SetText(FormatearNumero(actual))
    elseif modo == "ambos" then
        barra.porciento:SetText(FormatearNumero(actual) .. " (" .. pct .. "%)")
    else
        barra.porciento:SetText("")
    end

    ActualizarCombosYDebuffs(placa)

    ActualizarPoderYPosiciones(placa)

    -- Barra de lanzamiento de hechizos (castbar)
    local castOrig = placa.castOrig
    local castBar = barra.cast
    if DB.mostrarCast and castOrig and castOrig:IsShown() then
        local cmin, cmax = castOrig:GetMinMaxValues()
        local cval = castOrig:GetValue()
        local cparte = 0
        if cmax > cmin then cparte = (cval - cmin) / (cmax - cmin) end
        cparte = math.max(0, math.min(1, cparte))

        castBar:Show()
        castBar.relleno.Ver(cparte > 0)
        castBar.relleno.Poner(0, math.max(ancho * cparte, 7))

        local noInt = placa.castNoInt and placa.castNoInt:IsShown()
        if noInt then
            castBar.relleno.Color(0.62, 0.62, 0.62)
        else
            castBar.relleno.Color(1, 0.62, 0.10)
        end

        if placa.castIcon and placa.castIcon:GetTexture() then
            castBar.icono:SetTexture(placa.castIcon:GetTexture())
            castBar.icono:Show()
            castBar.iconoBorde:Show()
        else
            castBar.icono:Hide()
            castBar.iconoBorde:Hide()
        end

        local textoSpell = ""
        if placa.castName and placa.castName:GetText() then
            textoSpell = placa.castName:GetText()
        end
        if textoSpell == "" and UnitCastingInfo("target") then
            local n = UnitCastingInfo("target")
            if n and placa.nombre:GetText() == UnitName("target") then
                textoSpell = n
            end
        end
        castBar.texto:SetText(textoSpell)

        castOrig:SetAlpha(0)
        if placa.castBorder then placa.castBorder:SetAlpha(0) end
        if placa.castNoInt then placa.castNoInt:SetAlpha(0) end
        if placa.castIcon then placa.castIcon:SetAlpha(0) end
    else
        castBar:Hide()
    end
end

local function AplicarEstilo(placa)
    local barra = placa.barra
    local ancho, alto = DB.ancho, DB.alto
    barra:SetWidth(ancho)
    barra:SetHeight(alto)
    barra:ClearAllPoints()
    barra:SetPoint("CENTER", placa.marco, "CENTER", 0, DB.offsetY)

    barra.sombra.Alto(alto + 14)
    barra.sombra.Poner(-7, ancho + 14)
    barra.contorno.Alto(alto + 6)
    barra.contorno.Poner(-3, ancho + 6)
    barra.aro.Alto(alto + 3)
    barra.aro.Poner(-1.5, ancho + 3)
    barra.fondo.Alto(alto)
    barra.fondo.Poner(0, ancho)
    barra.vida.Alto(alto)

    barra.nombre:SetFont(STANDARD_TEXT_FONT, DB.tamNombre, "OUTLINE")
    barra.nivel:SetFont(STANDARD_TEXT_FONT, DB.tamNivel, "THICKOUTLINE")
    barra.tipo:SetFont(STANDARD_TEXT_FONT, DB.tamTipo, "THICKOUTLINE")

    -- Debuffs
    local tam = DB.tamDebuff
    local sep = tam + 4
    barra.debuffs:SetHeight(tam)
    barra.debuffs:SetAlpha(DB.alfaDebuff)
    for i = 1, 6 do
        local slot = barra.debuffs.iconos[i]
        slot:SetWidth(tam)
        slot:SetHeight(tam)
        slot:ClearAllPoints()
        slot:SetPoint("LEFT", barra.debuffs, "LEFT", (i - 1) * sep, 0)
        slot.tex:SetWidth(tam - 4)
        slot.tex:SetHeight(tam - 4)
        slot.tiempo:SetFont(STANDARD_TEXT_FONT, DB.tamTiempo, "THICKOUTLINE")
    end

    -- Combos
    barra.combos:SetAlpha(DB.alfaCombos)

    -- Calaveras
    local tc = DB.tamCalavera
    barra.calIzq:SetWidth(tc)
    barra.calIzq:SetHeight(tc)
    barra.calDer:SetWidth(tc)
    barra.calDer:SetHeight(tc)

    -- Castbar ancho
    barra.cast:SetWidth(ancho)
    barra.cast.sombra.Poner(-4, ancho + 8)
    barra.cast.borde.Poner(-2, ancho + 4)
    barra.cast.fondo.Poner(0, ancho)

    Actualizar(placa)
end

local function AplicarATodas()
    for _, placa in ipairs(placasCreadas) do
        AplicarEstilo(placa)
    end
end

local function Vestir(placa)
    placa.borde:Hide()
    placa.brillo:SetTexCoord(0, 0, 0, 0)
    placa.resalte:SetTexCoord(0, 0, 0, 0)
    placa.nombre:Hide()
    placa.nivel:Hide()
    placa.original:SetAlpha(0)

    local barra = placa.barra
    barra.nombre:SetText(placa.nombre:GetText())

    if placa.jefe:IsShown() then
        barra.nivel:SetText("|cffff2020??|r")
        barra.tipo:SetText("|cffff2020PELIGRO|r")
        barra.tipo:Show()
        placa.jefe:Hide()
    else
        local r, g, b = placa.nivel:GetTextColor()
        local nivelTxt = string.format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255,
            placa.nivel:GetText() or "")
        barra.nivel:SetText(nivelTxt)

        if placa.elite:IsShown() then
            local tex = (placa.elite:GetTexture() or ""):lower()
            if tex:find("rare") then
                barra.tipo:SetText("|cff40d8ffRARO|r")
            else
                barra.tipo:SetText("|cffff9900ÉLITE|r")
            end
            barra.tipo:Show()
            placa.elite:Hide()
        else
            barra.tipo:SetText("")
            barra.tipo:Hide()
        end
    end
    Actualizar(placa)
end

local function Crear(marco)
    local brillo, borde, castBorder, castNoInt, castIcon, resalte, nombre, nivel, jefe, _, elite = marco:GetRegions()
    local original, castOrig = marco:GetChildren()
    local placa = { marco = marco, brillo = brillo, resalte = resalte, borde = borde, nombre = nombre,
        nivel = nivel, jefe = jefe, elite = elite, original = original,
        castOrig = castOrig, castBorder = castBorder, castNoInt = castNoInt, castIcon = castIcon }
    if castOrig then
        for _, r in ipairs({ castOrig:GetRegions() }) do
            if r:GetObjectType() == "FontString" then
                placa.castName = r
                break
            end
        end
    end

    local ANCHO, ALTO = DB.ancho, DB.alto
    local barra = CreateFrame("Frame", nil, marco)
    barra:SetWidth(ANCHO)
    barra:SetHeight(ALTO)
    barra:SetPoint("CENTER", marco, "CENTER", 0, DB.offsetY)

    barra.sombra = Pastilla(barra, "BACKGROUND", ALTO + 14, "sombra")
    barra.sombra.Poner(-7, ANCHO + 14)
    barra.sombra.Color(0, 0, 0, 0.9)
    barra.contorno = Pastilla(barra, "BORDER", ALTO + 6)
    barra.contorno.Poner(-3, ANCHO + 6)
    barra.contorno.Color(0.02, 0.02, 0.02)
    barra.aro = Pastilla(barra, "ARTWORK", ALTO + 3)
    barra.aro.Poner(-1.5, ANCHO + 3)
    barra.aro.Color(0.32, 0.28, 0.18)

    local hueco = CreateFrame("Frame", nil, barra)
    hueco:SetAllPoints(barra)
    hueco:SetFrameLevel(barra:GetFrameLevel() + 1)
    barra.fondo = Pastilla(hueco, "BACKGROUND", ALTO)
    barra.fondo.Poner(0, ANCHO)
    barra.fondo.Color(0.08, 0.07, 0.04)
    barra.vida = Pastilla(hueco, "ARTWORK", ALTO, "relleno")

    -- Barra secundaria de poder (mana / energia / ira) debajo de la vida
    local poder = CreateFrame("Frame", nil, barra)
    poder:SetWidth(ANCHO)
    poder:SetHeight(DB.altoPoder or 4)
    poder:SetPoint("TOP", barra, "BOTTOM", 0, -3)
    poder:SetFrameLevel(barra:GetFrameLevel() + 1)

    poder.fondo = Pastilla(poder, "BACKGROUND", DB.altoPoder or 4)
    poder.fondo.Poner(0, ANCHO)
    poder.fondo.Color(0.05, 0.06, 0.10, 0.85)
    poder.relleno = Pastilla(poder, "ARTWORK", DB.altoPoder or 4, "relleno")
    poder:Hide()
    barra.poder = poder

    local encima = CreateFrame("Frame", nil, barra)
    encima:SetAllPoints(barra)
    encima:SetFrameLevel(barra:GetFrameLevel() + 2)

    local function Texto(tamano, contornoEstilo)
        local t = encima:CreateFontString(nil, "OVERLAY")
        t:SetFont(STANDARD_TEXT_FONT, tamano, contornoEstilo or "OUTLINE")
        t:SetShadowColor(0, 0, 0, 1)
        t:SetShadowOffset(1, -1)
        return t
    end
    barra.nombre = Texto(DB.tamNombre)
    barra.nombre:SetPoint("BOTTOM", barra, "TOP", 0, 5)
    barra.porciento = Texto(9)
    barra.porciento:SetPoint("CENTER", barra, "CENTER", 0, 0)

    barra.nivel = Texto(DB.tamNivel, "THICKOUTLINE")
    barra.nivel:SetPoint("TOPLEFT", barra, "BOTTOMLEFT", 2, -5)
    barra.nivel:SetJustifyH("LEFT")

    barra.tipo = Texto(DB.tamTipo, "THICKOUTLINE")
    barra.tipo:SetShadowOffset(2, -2)
    barra.tipo:SetPoint("LEFT", barra.nivel, "RIGHT", 6, 0)
    barra.tipo:SetJustifyH("LEFT")
    barra.tipo:Hide()

    -- Barra de lanzamiento de hechizos
    local CAST_ALTO = 7
    local castBar = CreateFrame("Frame", nil, barra)
    castBar:SetWidth(ANCHO)
    castBar:SetHeight(CAST_ALTO)
    castBar:SetPoint("TOP", barra, "BOTTOM", 0, -20)
    castBar:SetFrameLevel(barra:GetFrameLevel() + 1)

    castBar.sombra = Pastilla(castBar, "BACKGROUND", CAST_ALTO + 8, "sombra")
    castBar.sombra.Poner(-4, ANCHO + 8)
    castBar.sombra.Color(0, 0, 0, 0.85)
    castBar.borde = Pastilla(castBar, "BORDER", CAST_ALTO + 4)
    castBar.borde.Poner(-2, ANCHO + 4)
    castBar.borde.Color(0.02, 0.02, 0.02)
    castBar.fondo = Pastilla(castBar, "ARTWORK", CAST_ALTO)
    castBar.fondo.Poner(0, ANCHO)
    castBar.fondo.Color(0.08, 0.07, 0.04)
    castBar.relleno = Pastilla(castBar, "OVERLAY", CAST_ALTO, "relleno")

    local iconoBorde = castBar:CreateTexture(nil, "BORDER")
    iconoBorde:SetWidth(16)
    iconoBorde:SetHeight(16)
    iconoBorde:SetPoint("RIGHT", castBar, "LEFT", -6, 0)
    iconoBorde:SetTexture(0, 0, 0, 0.9)
    castBar.iconoBorde = iconoBorde

    local icono = castBar:CreateTexture(nil, "OVERLAY")
    icono:SetWidth(14)
    icono:SetHeight(14)
    icono:SetPoint("CENTER", iconoBorde, "CENTER", 0, 0)
    icono:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    castBar.icono = icono

    local cEncima = CreateFrame("Frame", nil, castBar)
    cEncima:SetAllPoints(castBar)
    cEncima:SetFrameLevel(castBar:GetFrameLevel() + 2)
    castBar.texto = cEncima:CreateFontString(nil, "OVERLAY")
    castBar.texto:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    castBar.texto:SetShadowColor(0, 0, 0, 1)
    castBar.texto:SetShadowOffset(1, -1)
    castBar.texto:SetPoint("TOP", castBar, "BOTTOM", 0, -2)
    castBar:Hide()
    barra.cast = castBar

    -- Puntos de combo (bolitas doradas estilo referencia)
    local combos = CreateFrame("Frame", nil, barra)
    combos:SetWidth(5 * 14 - 3)
    combos:SetHeight(12)
    combos:SetPoint("BOTTOM", barra.nombre, "TOP", 0, 4)
    combos:SetFrameLevel(barra:GetFrameLevel() + 2)
    combos.orbes = {}
    for i = 1, 5 do
        local orb = CreateFrame("Frame", nil, combos)
        orb:SetWidth(11)
        orb:SetHeight(11)
        orb:SetPoint("LEFT", combos, "LEFT", (i - 1) * 14, 0)

        local sombra = orb:CreateTexture(nil, "BACKGROUND")
        sombra:SetWidth(15)
        sombra:SetHeight(15)
        sombra:SetPoint("CENTER", orb, "CENTER", 0, 0)
        sombra:SetTexture(MEDIA .. "circulo")
        sombra:SetVertexColor(0, 0, 0, 0.90)

        local borde = orb:CreateTexture(nil, "BORDER")
        borde:SetAllPoints(orb)
        borde:SetTexture(MEDIA .. "circulo")
        borde:SetVertexColor(0.55, 0.42, 0.10, 0.85)
        orb.borde = borde

        local fondo = orb:CreateTexture(nil, "ARTWORK")
        fondo:SetWidth(9)
        fondo:SetHeight(9)
        fondo:SetPoint("CENTER", orb, "CENTER", 0, 0)
        fondo:SetTexture(MEDIA .. "circulo")
        fondo:SetVertexColor(0.18, 0.12, 0.03, 0.65)

        local relleno = orb:CreateTexture(nil, "OVERLAY")
        relleno:SetWidth(9)
        relleno:SetHeight(9)
        relleno:SetPoint("CENTER", orb, "CENTER", 0, 0)
        relleno:SetTexture(MEDIA .. "circulo")
        relleno:SetVertexColor(1.0, 0.84, 0.10, 1)
        relleno:Hide()
        orb.relleno = relleno

        local brillo = orb:CreateTexture(nil, "OVERLAY")
        brillo:SetWidth(5)
        brillo:SetHeight(5)
        brillo:SetPoint("CENTER", orb, "CENTER", -1.5, 1.5)
        brillo:SetTexture(MEDIA .. "circulo")
        brillo:SetVertexColor(1.0, 0.98, 0.72, 0.90)
        brillo:Hide()
        orb.brillo = brillo

        combos.orbes[i] = orb
    end
    combos:SetAlpha(DB.alfaCombos)
    combos:Hide()
    barra.combos = combos

    -- Debuffs propios (estilo PlateBuffs)
    local debuffs = CreateFrame("Frame", nil, barra)
    debuffs:SetHeight(DB.tamDebuff)
    debuffs:SetWidth(6 * (DB.tamDebuff + 4) - 4)
    debuffs:SetPoint("BOTTOM", barra.nombre, "TOP", 0, 16)
    debuffs:SetFrameLevel(barra:GetFrameLevel() + 2)
    debuffs.iconos = {}
    for i = 1, 6 do
        local slot = CreateFrame("Frame", nil, debuffs)
        slot:SetWidth(DB.tamDebuff)
        slot:SetHeight(DB.tamDebuff)
        slot:SetPoint("LEFT", debuffs, "LEFT", (i - 1) * (DB.tamDebuff + 4), 0)

        local sombra = slot:CreateTexture(nil, "BACKGROUND")
        sombra:SetPoint("TOPLEFT", slot, "TOPLEFT", -2, 2)
        sombra:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 2, -2)
        sombra:SetTexture(0, 0, 0, 0.65)

        local borde = slot:CreateTexture(nil, "BORDER")
        borde:SetAllPoints(slot)
        borde:SetTexture(0.75, 0.12, 0.12, 0.80)
        slot.borde = borde

        local tex = slot:CreateTexture(nil, "ARTWORK")
        tex:SetWidth(DB.tamDebuff - 4)
        tex:SetHeight(DB.tamDebuff - 4)
        tex:SetPoint("CENTER", slot, "CENTER", 0, 0)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        slot.tex = tex

        local cant = slot:CreateFontString(nil, "OVERLAY")
        cant:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
        cant:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -2, 2)
        slot.cant = cant

        local tiempo = slot:CreateFontString(nil, "OVERLAY")
        tiempo:SetFont(STANDARD_TEXT_FONT, DB.tamTiempo, "THICKOUTLINE")
        tiempo:SetShadowColor(0, 0, 0, 1)
        tiempo:SetShadowOffset(1, -1)
        tiempo:SetPoint("TOP", slot, "BOTTOM", 0, -2)
        slot.tiempo = tiempo

        slot:Hide()
        debuffs.iconos[i] = slot
    end
    debuffs:SetAlpha(DB.alfaDebuff)
    debuffs:Hide()
    barra.debuffs = debuffs

    -- Alertas laterales (calaveras)
    barra.alerta = CreateFrame("Frame", nil, barra)
    barra.alerta:SetFrameLevel(barra:GetFrameLevel() + 3)
    local function Calavera(relativo, x, espejo)
        local t = barra.alerta:CreateTexture(nil, "OVERLAY")
        t:SetTexture(MEDIA .. "calavera")
        if espejo then t:SetTexCoord(1, 0, 0, 1) end
        t:SetWidth(DB.tamCalavera)
        t:SetHeight(DB.tamCalavera)
        t:SetPoint("CENTER", barra, relativo, x, 0)
        return t
    end
    barra.calIzq = Calavera("LEFT", -26)
    barra.calDer = Calavera("RIGHT", 24, true)
    placa.barra = barra

    local espera = 0
    barra:SetScript("OnUpdate", function(_, pasado)
        espera = espera + pasado
        if espera < 0.05 then return end
        espera = 0
        Actualizar(placa)
    end)

    marco:HookScript("OnShow", function() Vestir(placa) end)
    table.insert(placasCreadas, placa)
    Vestir(placa)
end

-- Mostrar la amenaza siempre, tambien jugando solo
SetCVar("threatWarning", 3)

local listas, cuantos, espera = {}, 0, 0
local buscador = CreateFrame("Frame")
buscador:SetScript("OnUpdate", function(_, pasado)
    espera = espera + pasado
    if espera < 0.1 then return end
    espera = 0
    local total = WorldFrame:GetNumChildren()
    if total == cuantos then return end
    cuantos = total
    for _, marco in ipairs({ WorldFrame:GetChildren() }) do
        if not listas[marco] and EsPlaca(marco) then
            listas[marco] = true
            Crear(marco)
        end
    end
end)

-- ============================================================
-- INTERFAZ DE CONFIGURACION EN EL JUEGO + ICONO DE MINIMAPA
-- ============================================================
local panel = CreateFrame("Frame", "TuWowPlacasConfig", UIParent)
panel:SetWidth(360)
panel:SetHeight(580)
panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
panel:SetFrameStrata("DIALOG")
panel:SetMovable(true)
panel:EnableMouse(true)
panel:RegisterForDrag("LeftButton")
panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
panel:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 24,
    insets = { left = 6, right = 6, top = 6, bottom = 6 }
})
panel:Hide()
tinsert(UISpecialFrames, "TuWowPlacasConfig")

local titulo = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
titulo:SetPoint("TOP", panel, "TOP", 0, -14)
titulo:SetText("|cffffd100TuWoW Placas|r v0.23")

local btnCerrar = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
btnCerrar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -4, -4)

local function CrearSlider(nombre, etiqueta, x, y, minV, maxV, paso, clave, esPorciento)
    local s = CreateFrame("Slider", "TWP_Slider_" .. nombre, panel, "OptionsSliderTemplate")
    s:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
    s:SetWidth(145)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(paso)
    getglobal(s:GetName() .. "Low"):SetText(esPorciento and (math.floor(minV * 100) .. "%") or tostring(minV))
    getglobal(s:GetName() .. "High"):SetText(esPorciento and (math.floor(maxV * 100) .. "%") or tostring(maxV))
    local txt = getglobal(s:GetName() .. "Text")
    local function RefrescarTexto(val)
        if esPorciento then
            txt:SetText(etiqueta .. ": " .. math.floor(val * 100 + 0.5) .. "%")
        else
            txt:SetText(etiqueta .. ": " .. math.floor(val + 0.5))
        end
    end
    s:SetValue(DB[clave])
    RefrescarTexto(DB[clave])
    s:SetScript("OnValueChanged", function(self, val)
        if paso < 1 then
            val = math.floor(val * 100 + 0.5) / 100
        else
            val = math.floor(val + 0.5)
        end
        DB[clave] = val
        RefrescarTexto(val)
        AplicarATodas()
    end)
    return s
end

local function CrearCheck(etiqueta, x, y, clave)
    local c = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    c:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
    c:SetWidth(24)
    c:SetHeight(24)
    local t = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("LEFT", c, "RIGHT", 2, 0)
    t:SetText(etiqueta)
    c:SetChecked(DB[clave])
    c:SetScript("OnClick", function(self)
        DB[clave] = self:GetChecked() and true or false
        AplicarATodas()
    end)
    return c
end

-- Seccion: Barra de vida
local sec1 = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
sec1:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -42)
sec1:SetText("|cffffd100Barra de vida|r")

local sAncho = CrearSlider("Ancho", "Ancho", 22, -72, 70, 220, 2, "ancho", false)
local sAlto  = CrearSlider("Alto", "Grosor", 190, -72, 4, 24, 1, "alto", false)
local sOffY  = CrearSlider("OffsetY", "Altura NPC", 22, -118, -20, 60, 1, "offsetY", false)
local sNom   = CrearSlider("Nom", "Letra Nombre", 190, -118, 8, 20, 1, "tamNombre", false)

-- Modo de texto de vida (Porcentaje / Cantidad / Ambos / Ocultar)
local lblVida = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
lblVida:SetPoint("TOPLEFT", panel, "TOPLEFT", 22, -158)
lblVida:SetText("Texto de vida:")

local modos = {
    { id = "porciento", txt = "%" },
    { id = "cantidad",  txt = "HP" },
    { id = "ambos",     txt = "Ambos" },
    { id = "nada",      txt = "Oculto" },
}
local btnsModo = {}
local function ActualizarBotonesModo()
    for _, b in ipairs(btnsModo) do
        if DB.vidaModo == b.modoId then
            b:LockHighlight()
        else
            b:UnlockHighlight()
        end
    end
end
for idx, m in ipairs(modos) do
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetWidth(74)
    b:SetHeight(22)
    b:SetPoint("TOPLEFT", panel, "TOPLEFT", 22 + (idx - 1) * 79, -174)
    b:SetText(m.txt)
    b.modoId = m.id
    b:SetScript("OnClick", function()
        DB.vidaModo = m.id
        ActualizarBotonesModo()
        AplicarATodas()
    end)
    table.insert(btnsModo, b)
end
ActualizarBotonesModo()

-- Seccion: Debuffs y Combos
local sec2 = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
sec2:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -212)
sec2:SetText("|cffffd100Debuffs y Puntos de Combo|r")

local sDebTam  = CrearSlider("DebTam", "Icono Debuff", 22, -242, 18, 56, 1, "tamDebuff", false)
local sDebTmp  = CrearSlider("DebTmp", "Letra Tiempo", 190, -242, 8, 20, 1, "tamTiempo", false)
local sDebAlfa = CrearSlider("DebAlfa", "Transp. Debuff", 22, -288, 0.2, 1.0, 0.05, "alfaDebuff", true)
local sCmbAlfa = CrearSlider("CmbAlfa", "Transp. Combos", 190, -288, 0.2, 1.0, 0.05, "alfaCombos", true)

-- Seccion: Nivel, Alertas y Casteo
local secMana = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
secMana:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -328)
secMana:SetText("|cffffd100Barra Mana / Energia|r")

local sPancho = CrearSlider("Pancho", "Ancho Mana", 22, -358, 70, 220, 2, "anchoPoder", false)
local sPalto  = CrearSlider("Palto", "Grosor Mana", 190, -358, 3, 16, 1, "altoPoder", false)

local sec3 = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
sec3:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -398)
sec3:SetText("|cffffd100Extras|r")

local sCal = CrearSlider("Cal", "Tam. Calavera", 22, -428, 20, 56, 2, "tamCalavera", false)
local sNiv = CrearSlider("Niv", "Letra Nivel", 190, -428, 8, 20, 1, "tamNivel", false)

local cCombos  = CrearCheck("Puntos de combo", 22, -464, "mostrarCombos")
local cAlertas = CrearCheck("Calaveras alerta", 180, -464, "mostrarAlertas")
local cCast    = CrearCheck("Barra de casteo", 22, -486, "mostrarCast")
local cPoder   = CrearCheck("Barra mana/energia", 180, -486, "mostrarPoder")
local cOtros   = CrearCheck("Ventana Otros Objetivos", 22, -508, "otrosObjetivos")
local cLockOt  = CrearCheck("Bloquear ventana", 180, -508, "bloquearOtrosObjetivos")

local btnMoverOtros = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
btnMoverOtros:SetWidth(145)
btnMoverOtros:SetHeight(24)
btnMoverOtros:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 20, 14)
btnMoverOtros:SetText("Probar / Mover Otros")
btnMoverOtros:SetScript("OnClick", function(self)
    modoPruebaOtros = not modoPruebaOtros
    if modoPruebaOtros then
        self:SetText("Ocultar prueba")
    else
        self:SetText("Probar / Mover Otros")
    end
end)

local btnReset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
btnReset:SetWidth(120)
btnReset:SetHeight(24)
btnReset:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -18, 14)
btnReset:SetText("Restaurar base")
btnReset:SetScript("OnClick", function()
    for k, v in pairs(DEFAULTS) do
        DB[k] = v
    end
    sAncho:SetValue(DB.ancho)
    sAlto:SetValue(DB.alto)
    sOffY:SetValue(DB.offsetY)
    sNom:SetValue(DB.tamNombre)
    sDebTam:SetValue(DB.tamDebuff)
    sDebTmp:SetValue(DB.tamTiempo)
    sDebAlfa:SetValue(DB.alfaDebuff)
    sCmbAlfa:SetValue(DB.alfaCombos)
    sPancho:SetValue(DB.anchoPoder)
    sPalto:SetValue(DB.altoPoder)
    sCal:SetValue(DB.tamCalavera)
    sNiv:SetValue(DB.tamNivel)
    cCombos:SetChecked(DB.mostrarCombos)
    cAlertas:SetChecked(DB.mostrarAlertas)
    cCast:SetChecked(DB.mostrarCast)
    cPoder:SetChecked(DB.mostrarPoder)
    cOtros:SetChecked(DB.otrosObjetivos)
    cLockOt:SetChecked(DB.bloquearOtrosObjetivos)
    DB.otrosObjPos = nil
    if TWP_RestaurarPosOtros then TWP_RestaurarPosOtros() end
    ActualizarBotonesModo()
    AplicarATodas()
end)

-- Icono en el minimapa (arrastrable alrededor del borde)
local miniBtn = CreateFrame("Button", "TuWowPlacasMinimapButton", Minimap)
miniBtn:SetWidth(31)
miniBtn:SetHeight(31)
miniBtn:SetFrameStrata("MEDIUM")
miniBtn:SetFrameLevel(8)
miniBtn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

local miniIcon = miniBtn:CreateTexture(nil, "BACKGROUND")
miniIcon:SetWidth(20)
miniIcon:SetHeight(20)
miniIcon:SetPoint("CENTER", miniBtn, "CENTER", 0, 1)
miniIcon:SetTexture(MEDIA .. "calavera")

local miniBorder = miniBtn:CreateTexture(nil, "OVERLAY")
miniBorder:SetWidth(52)
miniBorder:SetHeight(52)
miniBorder:SetPoint("TOPLEFT", miniBtn, "TOPLEFT", 0, 0)
miniBorder:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

local function PosicionarMinimapa()
    local rad = math.rad(DB.minimapAngle or 225)
    local x = math.cos(rad) * 80
    local y = math.sin(rad) * 80
    miniBtn:ClearAllPoints()
    miniBtn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

miniBtn:RegisterForDrag("LeftButton")
miniBtn:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        cx, cy = cx / scale, cy / scale
        DB.minimapAngle = math.deg(math.atan2(cy - my, cx - mx))
        PosicionarMinimapa()
    end)
end)
miniBtn:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
end)
miniBtn:SetScript("OnClick", function()
    if panel:IsShown() then
        panel:Hide()
    else
        panel:Show()
    end
end)
miniBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("|cffffd100TuWoW Placas|r v0.22")
    GameTooltip:AddLine("Clic: abrir/cerrar configuracion", 1, 1, 1)
    GameTooltip:AddLine("Arrastrar: mover icono", 0.8, 0.8, 0.8)
    GameTooltip:Show()
end)
miniBtn:SetScript("OnLeave", function()
    GameTooltip:Hide()
end)

-- Comando /twp o /tuwowplacas
SLASH_TUWOWPLACAS1 = "/twp"
SLASH_TUWOWPLACAS2 = "/tuwowplacas"
SlashCmdList["TUWOWPLACAS"] = function()
    if panel:IsShown() then
        panel:Hide()
    else
        panel:Show()
    end
end


-- Registrar tambien en Interfaz -> AddOns (Opciones de Blizzard)
local blizzPanel = CreateFrame("Frame", "TuWowPlacasBlizzPanel", UIParent)
blizzPanel.name = "TuWoW Placas"

local bpTitulo = blizzPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
bpTitulo:SetPoint("TOPLEFT", blizzPanel, "TOPLEFT", 16, -16)
bpTitulo:SetText("|cffffd100TuWoW Placas|r v0.22")

local bpSub = blizzPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
bpSub:SetPoint("TOPLEFT", bpTitulo, "BOTTOMLEFT", 0, -8)
bpSub:SetText("Placas de nombre propias de TuWoW (barra, casteo, debuffs y puntos de combo).")

local bpAbrir = CreateFrame("Button", nil, blizzPanel, "UIPanelButtonTemplate")
bpAbrir:SetWidth(200)
bpAbrir:SetHeight(26)
bpAbrir:SetPoint("TOPLEFT", bpSub, "BOTTOMLEFT", 0, -16)
bpAbrir:SetText("Abrir panel de configuracion")
bpAbrir:SetScript("OnClick", function()
    if InterfaceOptionsFrame then
        InterfaceOptionsFrame:Hide()
    end
    panel:Show()
end)

local bpMini = CreateFrame("CheckButton", nil, blizzPanel, "UICheckButtonTemplate")
bpMini:SetPoint("TOPLEFT", bpAbrir, "BOTTOMLEFT", 0, -14)
bpMini:SetWidth(24)
bpMini:SetHeight(24)
local bpMiniTxt = bpMini:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
bpMiniTxt:SetPoint("LEFT", bpMini, "RIGHT", 4, 0)
bpMiniTxt:SetText("Mostrar icono en el minimapa")
bpMini:SetScript("OnClick", function(self)
    DB.mostrarMinimap = self:GetChecked() and true or false
    if DB.mostrarMinimap then
        miniBtn:Show()
    else
        miniBtn:Hide()
    end
end)

blizzPanel:SetScript("OnShow", function()
    bpMini:SetChecked(DB.mostrarMinimap ~= false)
end)

if InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(blizzPanel)
end

-- Cargar SavedVariables al entrar
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(_, _, name)
    if name == "TuWowPlacas" then
        TuWowPlacasDB = TuWowPlacasDB or {}
        CopiarDefaults()
        DB = TuWowPlacasDB
        PosicionarMinimapa()
        if DB.mostrarMinimap == false then
            miniBtn:Hide()
        else
            miniBtn:Show()
        end
        AplicarATodas()
    end
end)


-- ============================================================
-- VENTANA FLOTANTE "OTROS OBJETIVOS" (auto-oculta y movible)
-- ============================================================
local otrosAuras = {} -- [guid .. "|" .. spellName] = { guid, name, icon, expires }
local otrosFrame = CreateFrame("Frame", "TuWowPlacasOtrosObjetivos", UIParent)
otrosFrame:SetWidth(210)
otrosFrame:SetHeight(64)
otrosFrame:SetFrameStrata("MEDIUM")
otrosFrame:SetMovable(true)
otrosFrame:EnableMouse(true)
otrosFrame:RegisterForDrag("LeftButton")
otrosFrame:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 }
})
otrosFrame:SetBackdropColor(0.05, 0.05, 0.08, 0.85)
otrosFrame:Hide()

local otrosTitulo = otrosFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
otrosTitulo:SetPoint("TOPLEFT", otrosFrame, "TOPLEFT", 8, -6)
otrosTitulo:SetText("|cffffd100Otros Objetivos|r")

local function TWP_RestaurarPosOtros()
    otrosFrame:ClearAllPoints()
    if DB.otrosObjPos then
        otrosFrame:SetPoint(
            DB.otrosObjPos.point or "LEFT",
            UIParent,
            DB.otrosObjPos.relPoint or "LEFT",
            DB.otrosObjPos.x or 40,
            DB.otrosObjPos.y or 0
        )
    else
        otrosFrame:SetPoint("LEFT", UIParent, "LEFT", 40, 0)
    end
end
TWP_RestaurarPosOtros()

otrosFrame:SetScript("OnDragStart", function(self)
    if not DB.bloquearOtrosObjetivos then
        self:StartMoving()
    end
end)
otrosFrame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    DB.otrosObjPos = { point = point, relPoint = relPoint, x = x, y = y }
end)

local otrosSlots = {}
for i = 1, 6 do
    local s = CreateFrame("Frame", nil, otrosFrame)
    s:SetWidth(28)
    s:SetHeight(28)
    s:SetPoint("TOPLEFT", otrosFrame, "TOPLEFT", 8 + (i - 1) * 33, -22)

    local tex = s:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints(s)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    s.tex = tex

    local cd = s:CreateFontString(nil, "OVERLAY")
    cd:SetFont(STANDARD_TEXT_FONT, 10, "THICKOUTLINE")
    cd:SetPoint("BOTTOM", s, "BOTTOM", 0, 1)
    cd:SetTextColor(1, 0.85, 0.2)
    s.cd = cd

    s:Hide()
    otrosSlots[i] = s
end

local function CapturarDebuffsTarget()
    if not UnitExists("target") then return end
    local tGUID = UnitGUID("target")
    if not tGUID then return end
    local ahora = GetTime()
    for i = 1, 40 do
        local name, _, icon, _, _, duration, expira, caster = UnitDebuff("target", i)
        if not name then break end
        if (caster == "player" or caster == "pet") and expira and expira > ahora then
            local key = tGUID .. "|" .. tostring(name)
            otrosAuras[key] = {
                guid = tGUID,
                name = name,
                icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
                expires = expira,
            }
        end
    end
end

local combatFrame = CreateFrame("Frame")
combatFrame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
combatFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
combatFrame:RegisterEvent("UNIT_AURA")
combatFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_AURA" then
        local unit = ...
        if unit == "target" then
            CapturarDebuffsTarget()
        end
        return
    elseif event == "PLAYER_TARGET_CHANGED" then
        CapturarDebuffsTarget()
        return
    end

    local _, subEvent, sourceGUID, _, _, destGUID, _, _, spellId, spellName, _, auraType = ...
    if subEvent == "UNIT_DIED" and destGUID then
        for k, v in pairs(otrosAuras) do
            if v.guid == destGUID then
                otrosAuras[k] = nil
            end
        end
        return
    end

    if sourceGUID ~= UnitGUID("player") and sourceGUID ~= UnitGUID("pet") then return end
    if not destGUID or destGUID == UnitGUID("player") then return end
    if auraType and auraType ~= "DEBUFF" then return end

    local key = destGUID .. "|" .. tostring(spellName)
    if subEvent == "SPELL_AURA_APPLIED" or subEvent == "SPELL_AURA_REFRESH" or subEvent == "SPELL_AURA_APPLIED_DOSE" then
        local _, _, icon = GetSpellInfo(spellId)
        local dur = 12
        if UnitGUID("target") == destGUID then
            for i = 1, 40 do
                local name, _, _, _, _, _, expira, caster = UnitDebuff("target", i)
                if not name then break end
                if name == spellName and (caster == "player" or caster == "pet") and expira and expira > GetTime() then
                    dur = math.max(0.5, expira - GetTime())
                    break
                end
            end
        end
        otrosAuras[key] = {
            guid = destGUID,
            name = spellName,
            icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
            expires = GetTime() + dur,
        }
    elseif subEvent == "SPELL_AURA_REMOVED" then
        otrosAuras[key] = nil
    end
end)

local otrosTimer = 0
local otrosUpdater = CreateFrame("Frame")
otrosUpdater:SetScript("OnUpdate", function(_, elapsed)
    otrosTimer = otrosTimer + elapsed
    if otrosTimer < 0.1 then return end
    otrosTimer = 0

    if not DB.otrosObjetivos and not modoPruebaOtros then
        otrosFrame:Hide()
        return
    end

    if modoPruebaOtros then
        otrosFrame:SetWidth(140)
        otrosFrame:Show()
        for i = 1, #otrosSlots do
            local slot = otrosSlots[i]
            if i <= 2 then
                slot.tex:SetTexture(i == 1 and "Interface\\Icons\\Ability_Rogue_KidneyShot" or "Interface\\Icons\\Ability_Poisons")
                slot.cd:SetText(i == 1 and "4.2" or "11.5")
                slot:Show()
            else
                slot:Hide()
            end
        end
        return
    end

    local ahora = GetTime()
    local targetGUID = UnitGUID("target")
    local lista = {}
    for key, entry in pairs(otrosAuras) do
        if entry.expires <= ahora then
            otrosAuras[key] = nil
        elseif not targetGUID or entry.guid ~= targetGUID then
            table.insert(lista, entry)
        end
    end

    if #lista == 0 then
        otrosFrame:Hide()
        return
    end

    table.sort(lista, function(a, b) return a.expires < b.expires end)
    local mostrados = math.min(#lista, #otrosSlots)
    otrosFrame:SetWidth(math.max(120, mostrados * 33 + 18))
    otrosFrame:Show()

    for i = 1, #otrosSlots do
        local slot = otrosSlots[i]
        if i <= mostrados then
            local e = lista[i]
            local rest = e.expires - ahora
            slot.tex:SetTexture(e.icon)
            slot.cd:SetText(FormatearTiempo(rest))
            slot:Show()
        else
            slot:Hide()
        end
    end
end)
