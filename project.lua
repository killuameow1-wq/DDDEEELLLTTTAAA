-- ╔══════════════════════════════════════════════════════════════════╗
-- ║        OLLIE HUB v18  ·  Project Delta  ·  7336302630          ║
-- ║        Delta Executor / Mobile  ·  Rayfield GUI  ·  Luau        ║
-- ║                                                                  ║
-- ║  Changelog vs v17:                                               ║
-- ║  • OpenProximity = 1 stud (было 6)                              ║
-- ║  • Скрытие ESP ящика/трупа: только когда ТЫ рядом при открытии  ║
-- ║    — пустота инвентаря больше не условие                        ║
-- ║    — CanSpawnLoot=false + proximity ≤ 1 stud → гасим немедленно ║
-- ║    — Humanoid.Died + proximity ≤ 1 stud → труп гасим немедленно ║
-- ║    — чужой открытый/мёртвый объект вдали → ESP остаётся        ║
-- ║  • Векторные иконки контейнеров через Drawing Lines:            ║
-- ║    Военный ящик — прямоугольник со стяжками (3 линии)           ║
-- ║    Медицинский  — крест (4 линии)                               ║
-- ║    Сейф         — квадрат с ручкой (5 линий)                    ║
-- ║    Supply       — треугольник/парашют (3 линии)                 ║
-- ║    Hidden       — ромб (4 линии)   ВСЕГДА КРАСНЫЙ               ║
-- ║    Default      — шестиугольник (6 линий)                       ║
-- ║  • Hidden-контейнеры: всегда Color3(255,36,0) независимо от val ║
-- ║  • DescendantAdded на Workspace.Containers → мгновенное         ║
-- ║    обнаружение новых контейнеров без ожидания 0.5-сек цикла     ║
-- ║  • NaN-guard на getScreenBox (нет артефактов при edge-случаях)  ║
-- ║  • Баг: killLootDraw теперь также чистит icoLines               ║
-- ║  • Баг: CorpseConns чистятся в StopHub                          ║
-- ║  • Удалено: Chams, Hitsound, LookLine — ноль следов             ║
-- ╚══════════════════════════════════════════════════════════════════╝

-- Language: Luau  |  Platform: Roblox (Delta Executor, Mobile)
-- Target: Project Delta (PlaceId 7336302630)  |  Build: v18

local Players    = game:GetService("Players")
local Workspace  = game:GetService("Workspace")
local Lighting   = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local UIS        = game:GetService("UserInputService")
local RS         = game:GetService("ReplicatedStorage")
local LP         = Players.LocalPlayer

local D = Drawing
if not D then warn("[OLLIE HUB v18] Drawing API недоступен"); return end

local FONT = Drawing.Fonts
    and (Drawing.Fonts.Plex or Drawing.Fonts.Monospace or Drawing.Fonts.UI)
    or 2

local CIRCLE_OK = pcall(function()
    local c = D.new("Circle"); c.Filled = true; c:Destroy()
end)

-- ══════════════════════════════════════════════════════════
-- Тиры контейнеров
-- ══════════════════════════════════════════════════════════
local CONTAINER_TIERS = {
    {min = 20000, col = Color3.fromRGB(255,  36,   0), tag = "★★★"},
    {min = 10000, col = Color3.fromRGB(255, 140,  50), tag = "★★ "},
    {min =  5000, col = Color3.fromRGB(190,  80, 255), tag = "★  "},
    {min =  1000, col = Color3.fromRGB( 80, 210,  60), tag = "◆  "},
    {min =     0, col = Color3.fromRGB(165, 165, 165), tag = "·  "},
}

-- Определение типа контейнера
local function containerType(name)
    if not name then return "default" end
    local n = name:lower()
    if n:find("hidden") or n:find("скрыт") then return "hidden" end
    if n:find("med")    or n:find("мед")   then return "medical" end
    if n:find("mil")    or n:find("crate") or n:find("военн") or n:find("ящик") then return "military" end
    if n:find("safe")   or n:find("сейф")  then return "safe" end
    if n:find("supply") or n:find("drop")  or n:find("airdrop") then return "supply" end
    return "default"
end

local HIDDEN_COL = Color3.fromRGB(255, 36, 0)  -- Hidden всегда красный

local function containerTierColor(val, ctype)
    if ctype == "hidden" then return HIDDEN_COL, "⬥  " end
    for _, tier in ipairs(CONTAINER_TIERS) do
        if val >= tier.min then return tier.col, tier.tag end
    end
    return Color3.fromRGB(165, 165, 165), "·  "
end

-- ══════════════════════════════════════════════════════════
-- Config
-- ══════════════════════════════════════════════════════════
local CFG = {
    MaxDist         = 500,
    LootMaxDist     = 300,
    MaxLootVisible  = 40,
    LootFadeStart   = 0.45,
    LootTextNear    = 16,
    LootTextFar     = 11,
    MinValue        = 0,

    ColPlayer       = Color3.fromRGB(100, 220, 255),
    ColNPC          = Color3.fromRGB(255, 155,  40),
    ColCorpse       = Color3.fromRGB(255,  70,  70),
    ColDrop         = Color3.fromRGB( 80, 220, 255),
    ColExit         = Color3.fromRGB( 60, 255, 120),
    ColQuest        = Color3.fromRGB(190, 100, 255),
    ColSkeleton     = nil,
    ColFOV          = Color3.fromRGB(255, 255, 255),
    ColRadar        = Color3.fromRGB(  0, 220, 170),
    ColDistText     = Color3.fromRGB(160, 160, 160),
    ColWeaponText   = Color3.fromRGB(220, 210, 150),
    ColHitmarker    = Color3.fromRGB(255,  60,  60),

    ShowPlayers      = true,
    ShowNPCs         = true,
    ShowContainers   = true,
    ShowCorpses      = true,
    ShowDrops        = true,
    ShowExits        = true,
    ShowQuests       = true,

    ShowBoxes        = true,
    ShowBoxShadow    = true,
    ShowHP           = true,
    ShowWeapon       = true,
    ShowSkeleton     = true,
    ShowLines        = true,
    ShowLinesNPC     = false,
    ShowLootLines    = false,
    ShowFOVCircle    = true,
    ShowDistance     = true,
    ShowName         = true,
    ShowContainerTimer = true,
    CornerBox        = true,
    ShowLootBg       = true,
    ShowContainerIcon = true,  -- векторные иконки

    RemoveWhenOpened = true,
    -- Proximity в studs: только если игрок ≤ этого значения в момент открытия
    OpenProximity    = 1,

    ShowHitmarker    = true,
    HitmarkerSize    = 10,
    HitmarkerTime    = 0.25,

    NoGrass          = false,
    NightMode        = false,
    Fullbright       = false,
    NoFog            = false,

    TextSize         = 13,
    BoxThick         = 1.5,
    HPBarW           = 4,
    CornerLen        = 0.28,

    RadarOn          = true,
    RadarSize        = 160,
    RadarRange       = 350,
    RadarPos         = "TopRight",

    AimOn            = false,
    AimFOV           = 120,
    AimSpeed         = 5,
    AimSmoothing     = 8,
    AimPlayers       = true,
    AimNPCs          = false,
    AimPart          = "Head",
    AimPrediction    = true,
    AimPredictMult   = 0.08,
    AimLockDuration  = 0.5,
    AimJitter        = 0.6,
    AimMaxTurnDeg    = 3.5,
}

-- ── Price / Weapon maps ────────────────────────────────────
local PriceMap  = {}
local WeaponSet = {}

local function buildPriceMap()
    PriceMap = {}
    local list = RS:FindFirstChild("ItemsList")
    if not list then return end
    for _, item in ipairs(list:GetChildren()) do
        local props = item:FindFirstChild("ItemProperties")
        if props then
            local p = props:GetAttribute("Price")
            if p then PriceMap[item.Name] = p end
        end
    end
end

local function buildWeaponSet()
    WeaponSet = {}
    local rw = RS:FindFirstChild("RangedWeapons")
    if rw then
        for _, w in ipairs(rw:GetChildren()) do WeaponSet[w.Name] = true end
    end
end

local function price(n)
    if not n or n == "" then return 0 end
    return PriceMap[n] or 0
end

local function invValue(inv)
    if not inv then return 0 end
    local t = 0
    for _, i in ipairs(inv:GetChildren()) do t = t + price(i.Name) end
    return t
end

-- ── Camera ────────────────────────────────────────────────
local Cam
local function refreshCam() Cam = Workspace.CurrentCamera end

-- ── World-to-screen ───────────────────────────────────────
local function w2s(world)
    if not Cam then return Vector2.new(), false end
    local sp, on = Cam:WorldToViewportPoint(world)
    return Vector2.new(sp.X, sp.Y), on and sp.Z > 0
end

local function inFront(world)
    if not Cam then return false end
    return Cam:WorldToViewportPoint(world).Z > 0
end

-- ── Helpers ───────────────────────────────────────────────
local function distM(pos)
    local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return 9999 end
    return math.round((hrp.Position - pos).Magnitude * 0.28)
end

local function distStuds(pos)
    local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return 9999 end
    return (hrp.Position - pos).Magnitude
end

local function getHRP()
    local c = LP.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end

local function getScreenBottom()
    if not Cam then return Vector2.new() end
    local vp = Cam.ViewportSize
    return Vector2.new(vp.X * 0.5, vp.Y - 4)
end

local function getPos(o)
    if not o or not o.Parent then return nil end
    if o:IsA("Model") then
        local ok, p = pcall(function() return o:GetPivot().Position end)
        if ok and p then return p end
        local b = o:FindFirstChildWhichIsA("BasePart", true)
        return b and b.Position
    elseif o:IsA("BasePart") then
        return o.Position
    end
end

local function safeStr(v)
    if v == nil then return "" end
    return tostring(v)
end

local function cleanName(displayAttr, fallback)
    local s = displayAttr and tostring(displayAttr) or ""
    if s == "" or s == "?" or s:match("^%s*$") then s = fallback or "Unknown" end
    if #s > 10 and s:match("^%d+$") then s = fallback or "Unknown" end
    return s
end

local function smoothStep(t)
    t = math.clamp(t, 0, 1)
    return t * t * (3 - 2 * t)
end

local function isNaN(v)
    return v ~= v
end

-- ── NaN-safe Screen box ───────────────────────────────────
local function getScreenBox(char)
    local head = char:FindFirstChild("Head")
    local hrp  = char:FindFirstChild("HumanoidRootPart")
    if not head or not hrp then return nil end

    local headTop = head.Position + Vector3.new(0, head.Size.Y * 0.5 + 0.15, 0)
    local hrpBot  = hrp.Position  - Vector3.new(0, 2.65, 0)

    if not inFront(headTop) or not inFront(hrpBot) then return nil end

    local topSp, topOn = w2s(headTop)
    local botSp, botOn = w2s(hrpBot)
    if not topOn or not botOn then return nil end

    local h = botSp.Y - topSp.Y
    -- NaN-guard
    if isNaN(h) or h < 10 then return nil end

    local w  = h * 0.48
    local cx = (topSp.X + botSp.X) * 0.5
    if isNaN(cx) or isNaN(w) then return nil end

    return {
        x   = cx - w * 0.5,
        y   = topSp.Y,
        w   = w,
        h   = h,
        top = Vector2.new(cx, topSp.Y),
        bot = Vector2.new(cx, botSp.Y),
    }
end

-- ══════════════════════════════════════════════════════════
-- Drawing helpers
-- ══════════════════════════════════════════════════════════
local function mkText(txt, col, pos, sz, alpha)
    local d = D.new("Text")
    d.Text         = safeStr(txt)
    d.Color        = col
    d.Size         = sz or CFG.TextSize
    d.Center       = true
    d.Outline      = true
    d.OutlineColor = Color3.new(0, 0, 0)
    d.Position     = pos
    d.Font         = FONT
    d.Transparency = alpha or 1
    d.Visible      = true
    return {obj = d}
end

local function mkSquare(col, filled, thick, trans)
    local s = D.new("Square")
    s.Color        = col
    s.Filled       = filled or false
    s.Visible      = true
    s.Thickness    = thick or 1
    s.Transparency = trans or 1
    return {obj = s}
end

local function mkLine(col, thick, trans)
    local l = D.new("Line")
    l.Color        = col
    l.Thickness    = thick or 1
    l.Transparency = trans or 0.65
    l.Visible      = true
    return {obj = l}
end

local function hide(e)  if e and e.obj then e.obj.Visible = false end end
local function kill(e)  if e and e.obj then pcall(function() e.obj:Destroy() end) end end

local function setT(e, txt, col, pos, sz, trans)
    if not e or not e.obj then return end
    e.obj.Text     = safeStr(txt)
    e.obj.Color    = col
    e.obj.Position = pos
    if sz    then e.obj.Size         = sz    end
    if trans then e.obj.Transparency = trans end
    e.obj.Visible  = true
end

local function setBox(e, x, y, w, h, col, trans)
    if not e or not e.obj then return end
    e.obj.Position = Vector2.new(x, y)
    e.obj.Size     = Vector2.new(w, h)
    e.obj.Color    = col
    if trans then e.obj.Transparency = trans end
    e.obj.Visible  = true
end

local function setLine(e, fr, to, col, trans)
    if not e or not e.obj then return end
    e.obj.From  = fr
    e.obj.To    = to
    e.obj.Color = col
    if trans then e.obj.Transparency = trans end
    e.obj.Visible = true
end

-- ── Corner-box ────────────────────────────────────────────
local function mkCornerLines(col)
    local t = {}
    for i = 1, 8 do
        local l = D.new("Line")
        l.Color        = col
        l.Thickness    = CFG.BoxThick + 0.5
        l.Transparency = 1
        l.Visible      = true
        t[i] = {obj = l}
    end
    return t
end

local function updateCorners(lines, x, y, w, h, col)
    local cl = math.floor(math.min(w, h) * CFG.CornerLen)
    local th = CFG.BoxThick + 0.5
    local segs = {
        {Vector2.new(x,   y),   Vector2.new(x+cl, y)},
        {Vector2.new(x,   y),   Vector2.new(x,    y+cl)},
        {Vector2.new(x+w, y),   Vector2.new(x+w-cl, y)},
        {Vector2.new(x+w, y),   Vector2.new(x+w,  y+cl)},
        {Vector2.new(x,   y+h), Vector2.new(x+cl, y+h)},
        {Vector2.new(x,   y+h), Vector2.new(x,    y+h-cl)},
        {Vector2.new(x+w, y+h), Vector2.new(x+w-cl, y+h)},
        {Vector2.new(x+w, y+h), Vector2.new(x+w,  y+h-cl)},
    }
    for i, seg in ipairs(segs) do
        local l = lines[i]
        if l and l.obj then
            l.obj.Thickness = th
            setLine(l, seg[1], seg[2], col, 1)
        end
    end
end

local function hideCorners(lines)
    for _, l in ipairs(lines) do hide(l) end
end

local function killCorners(lines)
    for _, l in ipairs(lines) do kill(l) end
end

-- ══════════════════════════════════════════════════════════
-- Векторные иконки контейнеров
-- Все иконки рисуются в screen-space как набор Drawing.Line
-- Центр иконки задаётся параметром (cx, cy), размер — sz
-- ══════════════════════════════════════════════════════════
-- Создаём пул линий для иконки
local function mkIconLines(n, col)
    local t = {}
    for i = 1, n do
        local l = D.new("Line")
        l.Color        = col
        l.Thickness    = 1.5
        l.Transparency = 1
        l.Visible      = false
        t[i] = l
    end
    return t
end

local function killIconLines(lines)
    if not lines then return end
    for _, l in ipairs(lines) do
        pcall(function() l:Destroy() end)
    end
end

local function hideIconLines(lines)
    if not lines then return end
    for _, l in ipairs(lines) do l.Visible = false end
end

-- Рисуем иконку по типу. Возвращает кол-во линий которое нужно.
-- segments: { {from=V2, to=V2}, ... }
local function applyIconSegments(lines, segs, col, alpha)
    for i, seg in ipairs(segs) do
        local l = lines[i]
        if not l then continue end
        l.Color        = col
        l.From         = seg.from
        l.To           = seg.to
        l.Transparency = alpha
        l.Visible      = true
    end
    -- гасим лишние (если у этого типа меньше линий чем в пуле)
    for i = #segs + 1, #lines do
        lines[i].Visible = false
    end
end

-- Максимальное кол-во линий на иконку (для safe mkIconLines)
-- military=5, medical=4, safe=5, supply=3, hidden=4, default=6
local ICON_MAX_LINES = 6

local function buildIconSegments(ctype, cx, cy, sz)
    -- sz = полуразмер иконки в пикселях
    local s = sz
    local segs = {}

    if ctype == "military" then
        -- Прямоугольник со двумя горизонтальными стяжками (ящик)
        -- Контур: 4 стороны + 2 внутренние полосы
        local x0, y0 = cx - s, cy - s*0.65
        local x1, y1 = cx + s, cy + s*0.65
        local t1 = cy - s*0.15   -- верхняя стяжка
        local t2 = cy + s*0.15   -- нижняя стяжка
        segs = {
            {from=Vector2.new(x0,y0), to=Vector2.new(x1,y0)},  -- верх
            {from=Vector2.new(x1,y0), to=Vector2.new(x1,y1)},  -- право
            {from=Vector2.new(x1,y1), to=Vector2.new(x0,y1)},  -- низ
            {from=Vector2.new(x0,y1), to=Vector2.new(x0,y0)},  -- лево
            {from=Vector2.new(x0,t1), to=Vector2.new(x1,t1)},  -- стяжка 1
            -- нет 6й, default пустой
        }
        -- 5-я линия заполняет 5 слотов
        segs[5] = {from=Vector2.new(x0,t1), to=Vector2.new(x1,t1)}
        segs[6] = nil  -- явно не используем

    elseif ctype == "medical" then
        -- Крест (+)
        segs = {
            {from=Vector2.new(cx,   cy-s), to=Vector2.new(cx,   cy+s)},  -- вертикаль
            {from=Vector2.new(cx-s, cy),   to=Vector2.new(cx+s, cy)},    -- горизонталь
            -- толстые плечи
            {from=Vector2.new(cx-s*0.4, cy-s), to=Vector2.new(cx+s*0.4, cy-s)},
            {from=Vector2.new(cx-s*0.4, cy+s), to=Vector2.new(cx+s*0.4, cy+s)},
        }

    elseif ctype == "safe" then
        -- Квадрат с ручкой (круглая ручка через горизонталь)
        local x0, y0 = cx - s, cy - s
        local x1, y1 = cx + s, cy + s
        segs = {
            {from=Vector2.new(x0,y0), to=Vector2.new(x1,y0)},
            {from=Vector2.new(x1,y0), to=Vector2.new(x1,y1)},
            {from=Vector2.new(x1,y1), to=Vector2.new(x0,y1)},
            {from=Vector2.new(x0,y1), to=Vector2.new(x0,y0)},
            -- ручка: горизонтальная перекладина посередине
            {from=Vector2.new(cx-s*0.4, cy), to=Vector2.new(cx+s*0.4, cy)},
        }

    elseif ctype == "supply" then
        -- Треугольник вершиной вверх (парашютный груз)
        segs = {
            {from=Vector2.new(cx,      cy-s),   to=Vector2.new(cx+s, cy+s)},
            {from=Vector2.new(cx+s,    cy+s),   to=Vector2.new(cx-s, cy+s)},
            {from=Vector2.new(cx-s,    cy+s),   to=Vector2.new(cx,   cy-s)},
        }

    elseif ctype == "hidden" then
        -- Ромб (повёрнутый квадрат)
        segs = {
            {from=Vector2.new(cx,   cy-s), to=Vector2.new(cx+s, cy)},
            {from=Vector2.new(cx+s, cy),   to=Vector2.new(cx,   cy+s)},
            {from=Vector2.new(cx,   cy+s), to=Vector2.new(cx-s, cy)},
            {from=Vector2.new(cx-s, cy),   to=Vector2.new(cx,   cy-s)},
        }

    else
        -- Default: шестиугольник (6 вершин)
        local pts = {}
        for i = 0, 5 do
            local ang = (i / 6) * math.pi * 2 - math.pi * 0.5
            pts[i+1] = Vector2.new(cx + math.cos(ang)*s, cy + math.sin(ang)*s)
        end
        for i = 1, 6 do
            local nxt = i % 6 + 1
            segs[i] = {from=pts[i], to=pts[nxt]}
        end
    end

    return segs
end

-- ── Skeleton ──────────────────────────────────────────────
local SK15 = {
    {"Head","UpperTorso"},{"UpperTorso","LowerTorso"},
    {"UpperTorso","LeftUpperArm"},{"LeftUpperArm","LeftLowerArm"},
    {"UpperTorso","RightUpperArm"},{"RightUpperArm","RightLowerArm"},
    {"LowerTorso","LeftUpperLeg"},{"LeftUpperLeg","LeftLowerLeg"},
    {"LowerTorso","RightUpperLeg"},{"RightUpperLeg","RightLowerLeg"},
}
local SK6 = {
    {"Head","Torso"},
    {"Torso","Left Arm"},{"Left Arm","Left Leg"},
    {"Torso","Right Arm"},{"Right Arm","Right Leg"},
}

local function skelType(char)
    if char:FindFirstChild("UpperTorso") then return "R15", SK15 end
    if char:FindFirstChild("Torso")      then return "R6",  SK6  end
    return nil, nil
end

local function clearSkel(t)
    if t.skel then
        for _, l in ipairs(t.skel) do kill(l) end
        t.skel = nil; t.skelT = nil
    end
end

local function updateSkel(t, char, col)
    local stype, pairs_ = skelType(char)
    if not stype then clearSkel(t); return end
    if t.skelT ~= stype then clearSkel(t) end
    if not t.skel then
        t.skel = {}; t.skelT = stype
        for i = 1, #pairs_ do t.skel[i] = mkLine(col, 1, 0.75) end
    end
    for i, pair in ipairs(pairs_) do
        local a = char:FindFirstChild(pair[1])
        local b = char:FindFirstChild(pair[2])
        if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
            local sa, oa = w2s(a.Position)
            local sb2, ob = w2s(b.Position)
            if oa and ob then
                setLine(t.skel[i], sa, sb2, col, 0.75)
            else
                hide(t.skel[i])
            end
        else
            hide(t.skel[i])
        end
    end
end

-- ── Weapon lookup ─────────────────────────────────────────
local WCache          = {}
local W_TTL           = 1.2
local wCacheLastClean = 0
local W_CLEAN_INT     = 30

local function cleanWCache()
    local now = tick()
    if now - wCacheLastClean < W_CLEAN_INT then return end
    wCacheLastClean = now
    local dead = {}
    for name, entry in pairs(WCache) do
        if now - entry.t > W_TTL * 10 then dead[#dead+1] = name end
    end
    for _, name in ipairs(dead) do WCache[name] = nil end
end

local function getWeapon(player)
    if not player or not player.Parent then return nil end
    local now = tick()
    local c   = WCache[player.Name]
    if c and now - c.t < W_TTL then return c.w end
    local w  = nil
    local pf = RS:FindFirstChild("Players")
    local pp = pf and pf:FindFirstChild(player.Name)
    if pp then
        local gv = pp:FindFirstChild("GameplayVariables")
        local hb = gv and gv:FindFirstChild("Hotbar")
        if hb then
            for _, v in pairs(hb:GetAttributes()) do
                if type(v) == "string" and v ~= "" then
                    if WeaponSet[v] then w = v; break end
                    if not w then w = v end
                end
            end
        end
        if not w then
            local inv = pp:FindFirstChild("Inventory")
            if inv then
                for _, item in ipairs(inv:GetChildren()) do
                    if WeaponSet[item.Name] then w = item.Name; break end
                end
            end
        end
    end
    WCache[player.Name] = {w = w, t = now}
    return w
end

-- ══════════════════════════════════════════════════════════
-- NPC cache  (2×/сек)
-- ══════════════════════════════════════════════════════════
local NPCCache = {}

local function updateNPCCache()
    local newCache = {}
    local az = Workspace:FindFirstChild("AiZones")
    if not az then NPCCache = newCache; return end
    for _, zone in ipairs(az:GetChildren()) do
        for _, m in ipairs(zone:GetChildren()) do
            if not m:IsA("Model") then continue end
            local hum  = m:FindFirstChildOfClass("Humanoid")
            local root = m:FindFirstChild("HumanoidRootPart")
            if not hum or not root or hum.Health <= 0 then continue end
            local d = distM(root.Position)
            newCache[m] = { hrp = root, hum = hum, dist = d }
        end
    end
    NPCCache = newCache
end

-- ══════════════════════════════════════════════════════════
-- Loot cache + proximity-triggered hide
-- ══════════════════════════════════════════════════════════
local LootCache         = {}
local WatchedContainers = {}  -- obj → true
local AttrConns         = {}  -- массив connections на CanSpawnLoot
local CorpseConns       = {}  -- obj → Humanoid.Died connection
local ContainerAddedConn = nil -- DescendantAdded на Workspace.Containers
local lastWatchClean    = 0
local WATCH_CLEAN_INT   = 10

-- Единый proximity-check: игрок был рядом в момент события?
local function nearbyCheck(pos)
    if not pos then return false end
    return distStuds(pos) <= CFG.OpenProximity
end

-- Мгновенное гашение из кеша (только если игрок рядом)
local function tryHideOnOpen(obj, pos)
    if not CFG.RemoveWhenOpened then return end
    if nearbyCheck(pos or getPos(obj)) then
        LootCache[obj] = nil
    end
end

-- Подписка на CanSpawnLoot для одного контейнера
local function watchContainer(c)
    if WatchedContainers[c] then return end
    WatchedContainers[c] = true
    local pos = getPos(c)
    local conn = c:GetAttributeChangedSignal("CanSpawnLoot"):Connect(function()
        if c:GetAttribute("CanSpawnLoot") == false then
            tryHideOnOpen(c, pos or getPos(c))
        end
    end)
    table.insert(AttrConns, conn)
end

-- Подписка на смерть для трупа/NPC
local function watchCorpse(obj)
    if CorpseConns[obj] then return end
    local hum = obj:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    local conn = hum.Died:Connect(function()
        -- Небольшая задержка: дать игре время зарегистрировать открытие
        task.delay(0.05, function()
            tryHideOnOpen(obj, getPos(obj))
        end)
    end)
    CorpseConns[obj] = conn
end

-- DescendantAdded на Workspace.Containers — мгновенно подхватываем новый ящик
local function setupContainerAddedWatcher()
    local root = Workspace:FindFirstChild("Containers")
    if not root then return end
    if ContainerAddedConn then
        pcall(function() ContainerAddedConn:Disconnect() end)
    end
    ContainerAddedConn = root.ChildAdded:Connect(function(c)
        pcall(watchContainer, c)
    end)
end

local function cleanWatched()
    local now = tick()
    if now - lastWatchClean < WATCH_CLEAN_INT then return end
    lastWatchClean = now
    -- ContainerConns
    local dead = {}
    for c in pairs(WatchedContainers) do
        if not c or not c.Parent then dead[#dead+1] = c end
    end
    for _, c in ipairs(dead) do WatchedContainers[c] = nil end
    -- CorpseConns
    local deadC = {}
    for obj, conn in pairs(CorpseConns) do
        if not obj or not obj.Parent then
            pcall(function() conn:Disconnect() end)
            deadC[#deadC+1] = obj
        end
    end
    for _, obj in ipairs(deadC) do CorpseConns[obj] = nil end
end

local function updateLootCache()
    local newCache = {}
    local maxD = CFG.LootMaxDist

    -- Containers
    local root = Workspace:FindFirstChild("Containers")
    if root and CFG.ShowContainers then
        for _, c in ipairs(root:GetChildren()) do
            pcall(watchContainer, c)
            -- Скрываем только если CanSpawnLoot=false (открыт кем-то/нами)
            if CFG.RemoveWhenOpened then
                if c:GetAttribute("CanSpawnLoot") == false then
                    -- Если мы были рядом — уже убрали через connection.
                    -- Если нет — показываем (чужой).
                    -- Но если флаг уже стоит — смотрим: объект ещё в LootCache?
                    -- Нет — значит был убран нами. Не добавляем.
                    if not LootCache[c] and c:GetAttribute("CanSpawnLoot") == false then
                        -- Уже был скрыт proximity-триггером — не добавляем.
                        -- Если LootCache[c] есть — оставляем как есть (будет обновлён).
                        -- Если игрок только что подошёл к уже-открытому чужому ящику:
                        local pos0 = getPos(c)
                        if pos0 and distStuds(pos0) <= CFG.OpenProximity then
                            continue  -- сейчас рядом с открытым → скрываем
                        end
                        -- Вдали от открытого — не показываем (уже opened)
                        continue
                    end
                end
            end
            local pos = getPos(c)
            if not pos then continue end
            local d = distM(pos)
            if d > maxD then continue end
            local inv  = c:FindFirstChild("Inventory")
            local cnt  = inv and #inv:GetChildren() or 0
            local val  = invValue(inv)
            if CFG.MinValue > 0 and val < CFG.MinValue then continue end
            local cname = cleanName(c:GetAttribute("DisplayName"), c.Name)
            local ctype = containerType(cname)
            local col, tierTag = containerTierColor(val, ctype)
            local timerStr = ""
            if CFG.ShowContainerTimer then
                local ns = c:GetAttribute("NextSpawn")
                if ns and type(ns) == "number" then
                    local remaining = math.round(ns - os.time())
                    if remaining > 0 then
                        timerStr = string.format("[%ds] ", remaining)
                    end
                end
            end
            local l1 = string.format("%s%s  %dm", timerStr, cname, d)
            local l2 = string.format("%s %d шт  %d P", tierTag, cnt, val)
            newCache[c] = {
                pos   = pos, l1 = l1, l2 = l2,
                col   = col, ltype = "container",
                val   = val, dist  = d, ctype = ctype,
            }
        end
    end

    -- DroppedItems
    local droots = Workspace:FindFirstChild("DroppedItems")
    if droots then
        for _, obj in ipairs(droots:GetChildren()) do
            local pos  = getPos(obj)
            if not pos then continue end
            local dm   = distM(pos)
            if dm > maxD then continue end
            local name = cleanName(obj:GetAttribute("DisplayName"), obj.Name)
            local isCorpse = obj:FindFirstChildOfClass("Humanoid") ~= nil
            local inv  = obj:FindFirstChild("Inventory")
            local cnt  = inv and #inv:GetChildren() or 0
            local val  = invValue(inv)
            if isCorpse then
                if not CFG.ShowCorpses then continue end
                -- Proximity-скрытие трупа: если мы уже его убрали → не добавляем
                if CFG.RemoveWhenOpened and not LootCache[obj] then
                    if distStuds(pos) <= CFG.OpenProximity then continue end
                end
                if CFG.MinValue > 0 and val < CFG.MinValue then continue end
                pcall(watchCorpse, obj)
                local l1 = string.format("✖ %s  %dm", name, dm)
                local l2 = string.format("%d шт  %d P", cnt, val)
                newCache[obj] = {
                    pos = pos, l1 = l1, l2 = l2,
                    col = CFG.ColCorpse, ltype = "corpse",
                    val = val, dist = dm, ctype = "corpse",
                }
            else
                if not CFG.ShowDrops then continue end
                local v = price(name)
                if CFG.MinValue > 0 and v < CFG.MinValue then continue end
                local l1 = string.format("▸ %s  %dm", name, dm)
                local l2 = string.format("%d P", v)
                newCache[obj] = {
                    pos = pos, l1 = l1, l2 = l2,
                    col = CFG.ColDrop, ltype = "drop",
                    val = v, dist = dm, ctype = "drop",
                }
            end
        end
    end

    -- ExitLocations
    local no = Workspace:FindFirstChild("NoCollision")
    local ex = no and no:FindFirstChild("ExitLocations")
    if ex and CFG.ShowExits then
        for _, e in ipairs(ex:GetChildren()) do
            local pos = getPos(e)
            if not pos then continue end
            local dm = distM(pos)
            if dm > maxD then continue end
            local l1 = string.format("⬒ ВЫХОД  %dm", dm)
            newCache[e] = {
                pos = pos, l1 = l1, l2 = "",
                col = CFG.ColExit, ltype = "exit",
                val = 0, dist = dm, ctype = "exit",
            }
        end
    end

    -- QuestItems
    local qroot = Workspace:FindFirstChild("QuestItems")
    if qroot and CFG.ShowQuests then
        for _, q in ipairs(qroot:GetChildren()) do
            if q:GetAttribute("Hidden") == true then continue end
            local pos = getPos(q)
            if not pos then continue end
            local dm = distM(pos)
            if dm > maxD then continue end
            local qname = cleanName(q:GetAttribute("DisplayName"), q.Name)
            local l1 = string.format("◈ %s  %dm", qname, dm)
            newCache[q] = {
                pos = pos, l1 = l1, l2 = "",
                col = CFG.ColQuest, ltype = "quest",
                val = 0, dist = dm, ctype = "quest",
            }
        end
    end

    LootCache = newCache
    cleanWatched()
end

-- ══════════════════════════════════════════════════════════
-- Loot drawing
-- ══════════════════════════════════════════════════════════
local LootDraw = {}

local function killLootDraw(obj)
    local d = LootDraw[obj]
    if not d then return end
    if d.lbl1     then kill(d.lbl1) end
    if d.lbl2     then kill(d.lbl2) end
    if d.bg       then kill(d.bg)   end
    if d.line     then kill(d.line) end
    -- векторные иконки
    if d.icoLines then killIconLines(d.icoLines) end
    LootDraw[obj] = nil
end

local _sortBuf = {}
local _sortN   = 0

-- Cubic fade
local function lootFade(dist, maxDist)
    local t  = math.clamp(dist / math.max(maxDist, 1), 0, 1)
    local fs = math.clamp(CFG.LootFadeStart, 0, 0.99)
    local denom   = math.max(1 - fs, 0.01)
    local fadeT   = math.clamp((t - fs) / denom, 0, 1)
    local alpha   = 1 - fadeT * fadeT * fadeT
    local bgAlpha = (1 - fadeT * 0.80) * 0.38
    local sz = math.floor(CFG.LootTextNear + (CFG.LootTextFar - CFG.LootTextNear) * t + 0.5)
    return alpha, bgAlpha, sz
end

local function drawLootLayer()
    if not Cam then return end
    local sb = getScreenBottom()

    -- Убираем объекты вышедшие из кеша
    for obj in pairs(LootDraw) do
        if not LootCache[obj] then killLootDraw(obj) end
    end

    _sortN = 0
    for obj, data in pairs(LootCache) do
        _sortN = _sortN + 1
        _sortBuf[_sortN] = { obj = obj, data = data }
    end
    for i = _sortN + 1, #_sortBuf do _sortBuf[i] = nil end

    if _sortN > 1 then
        table.sort(_sortBuf, function(a, b)
            return (a.data.dist or 0) > (b.data.dist or 0)
        end)
    end

    local maxV     = CFG.MaxLootVisible
    local startIdx = _sortN > maxV and (_sortN - maxV + 1) or 1
    local maxD     = CFG.LootMaxDist

    for idx = 1, _sortN do
        local entry = _sortBuf[idx]
        local obj   = entry.obj
        local data  = entry.data

        if idx < startIdx then
            local dd = LootDraw[obj]
            if dd then
                hide(dd.lbl1); hide(dd.lbl2); hide(dd.bg); hide(dd.line)
                if dd.icoLines then hideIconLines(dd.icoLines) end
            end
            continue
        end

        local sp, on = w2s(data.pos + Vector3.new(0, 2.2, 0))

        if not on then
            local dd = LootDraw[obj]
            if dd then
                hide(dd.lbl1); hide(dd.lbl2); hide(dd.bg); hide(dd.line)
                if dd.icoLines then hideIconLines(dd.icoLines) end
            end
            continue
        end

        local dist = data.dist or 0
        local textAlpha, bgAlpha, textSz = lootFade(dist, maxD)
        local col = data.col

        if not LootDraw[obj] then
            LootDraw[obj] = {
                lbl1     = mkText("", col, sp, textSz, textAlpha),
                lbl2     = mkText("", col, sp, math.max(textSz - 2, 9), textAlpha),
                bg       = mkSquare(Color3.new(0,0,0), true, 1, bgAlpha),
                line     = mkLine(col, 1, 0.5),
                icoLines = CFG.ShowContainerIcon
                    and mkIconLines(ICON_MAX_LINES, col)
                    or  nil,
                lastCtype = nil,  -- для инвалидации при смене типа
            }
        end
        local dd = LootDraw[obj]

        -- l1 позиция: если есть иконка — смещаем правее
        local icoSz   = 7  -- полуразмер иконки в пикселях
        local icoOffX = CFG.ShowContainerIcon and (icoSz * 2 + 4) or 0
        local l1X     = sp.X + icoOffX * 0.5
        local l1pos   = Vector2.new(l1X, sp.Y - 8)
        local l2pos   = Vector2.new(l1X, sp.Y + 8)

        setT(dd.lbl1, data.l1, col, l1pos, textSz, textAlpha)

        if data.l2 ~= "" then
            setT(dd.lbl2, data.l2, Color3.fromRGB(230, 205, 115),
                 l2pos, math.max(textSz - 2, 9), textAlpha * 0.85)
        else
            hide(dd.lbl2)
        end

        -- Pill-background
        if CFG.ShowLootBg and bgAlpha > 0.02 then
            local bgW = 155
            local bgH = data.l2 ~= "" and 32 or 18
            setBox(dd.bg,
                sp.X - bgW * 0.5, sp.Y - bgH * 0.5,
                bgW, bgH, Color3.new(0,0,0), bgAlpha
            )
        else
            hide(dd.bg)
        end

        -- Векторная иконка слева от текста
        if CFG.ShowContainerIcon and dd.icoLines
        and (data.ltype == "container" or data.ltype == "corpse"
             or data.ltype == "exit"   or data.ltype == "quest") then
            local icoCx = sp.X - icoOffX
            local icoCy = sp.Y
            local ctype = data.ctype or "default"
            local segs  = buildIconSegments(ctype, icoCx, icoCy, icoSz)
            -- Обновляем цвет если тип изменился (не бывает, но на всякий)
            if dd.lastCtype ~= ctype then
                for _, l in ipairs(dd.icoLines) do l.Color = col end
                dd.lastCtype = ctype
            end
            applyIconSegments(dd.icoLines, segs, col, textAlpha)
        elseif dd.icoLines then
            hideIconLines(dd.icoLines)
        end

        -- Линия к дорогому луту
        if CFG.ShowLootLines and data.val >= math.max(CFG.MinValue, 1000) then
            local lt = math.clamp(0.25 + (1 - textAlpha) * 0.45, 0.25, 0.7)
            setLine(dd.line, sb, sp, col, lt)
        else
            hide(dd.line)
        end
    end
end

-- ══════════════════════════════════════════════════════════
-- Hitmarker
-- ══════════════════════════════════════════════════════════
local HM_LINES = {}
local HM_POOL  = {}

local function getHMLines()
    if #HM_POOL > 0 then
        local slot = HM_POOL[#HM_POOL]; HM_POOL[#HM_POOL] = nil; return slot
    end
    local lines = {}
    for i = 1, 4 do
        local l = D.new("Line")
        l.Color = CFG.ColHitmarker; l.Thickness = 2; l.Visible = false
        lines[i] = l
    end
    return lines
end

local function spawnHitmarker()
    if not Cam then return end
    local vp  = Cam.ViewportSize
    local cx, cy = vp.X * 0.5, vp.Y * 0.5
    local s, gap = CFG.HitmarkerSize, 3
    local lines = getHMLines()
    local offsets = {
        {Vector2.new(cx, cy-gap), Vector2.new(cx, cy-s)},
        {Vector2.new(cx, cy+gap), Vector2.new(cx, cy+s)},
        {Vector2.new(cx-gap, cy), Vector2.new(cx-s, cy)},
        {Vector2.new(cx+gap, cy), Vector2.new(cx+s, cy)},
    }
    for i, l in ipairs(lines) do
        l.Color = CFG.ColHitmarker; l.From = offsets[i][1]
        l.To = offsets[i][2]; l.Transparency = 1; l.Visible = true
    end
    table.insert(HM_LINES, {lines = lines, expireAt = tick() + CFG.HitmarkerTime})
end

local function updateHitmarkers()
    local now = tick(); local i = 1
    while i <= #HM_LINES do
        local entry     = HM_LINES[i]
        local remaining = entry.expireAt - now
        if remaining <= 0 then
            for _, l in ipairs(entry.lines) do l.Visible = false end
            HM_POOL[#HM_POOL+1] = entry.lines; table.remove(HM_LINES, i)
        else
            local alpha = math.clamp(remaining / CFG.HitmarkerTime, 0, 1)
            for _, l in ipairs(entry.lines) do l.Transparency = alpha end
            i = i + 1
        end
    end
end

-- ══════════════════════════════════════════════════════════
-- Char tracking
-- ══════════════════════════════════════════════════════════
local Tracked = {}
local Running = false

local function killEntry(o)
    local d = Tracked[o]; if not d then return end
    kill(d.lbl); kill(d.lbl2); kill(d.lbl3)
    kill(d.box); kill(d.shadow); kill(d.line)
    kill(d.hpBg); kill(d.hpFill); kill(d.hpOut)
    if d.corners then killCorners(d.corners) end
    clearSkel(d)
    Tracked[o] = nil
end

local function hideChar(key)
    local t = Tracked[key]; if not t then return end
    hide(t.lbl); hide(t.lbl2); hide(t.lbl3)
    hide(t.box); hide(t.shadow); hide(t.line)
    hide(t.hpBg); hide(t.hpFill); hide(t.hpOut)
    if t.corners then hideCorners(t.corners) end
    if t.skel then for _, l in ipairs(t.skel) do hide(l) end end
end

-- ══════════════════════════════════════════════════════════
-- Char ESP
-- ══════════════════════════════════════════════════════════
local function updateCharESP(key, char, hum, dist, isPlayer, sb)
    local box = getScreenBox(char)
    if not box then hideChar(key); return end

    local col     = isPlayer and CFG.ColPlayer or CFG.ColNPC
    local rawName = isPlayer and key.Name or char.Name
    local name    = cleanName(nil, rawName)
    local weaponStr = ""
    if isPlayer and CFG.ShowWeapon then
        local w = getWeapon(key)
        if w and w ~= "" then weaponStr = w end
    end
    local distStr = dist .. "m"
    local cx      = box.x + box.w * 0.5
    local lblPos  = Vector2.new(cx, box.y - 16)
    local wpnPos  = Vector2.new(cx, box.y - 2)
    local distPos = Vector2.new(cx, box.y + box.h + 4)

    if not Tracked[key] then
        Tracked[key] = {
            lbl  = mkText(name,      col,              lblPos),
            lbl2 = mkText(weaponStr, CFG.ColWeaponText, wpnPos),
            lbl3 = mkText(distStr,   CFG.ColDistText,  distPos),
            type = isPlayer and "player" or "npc",
            char = char,
        }
    end
    local t = Tracked[key]; t.char = char

    if CFG.ShowName     then setT(t.lbl,  name,      col,              lblPos)  else hide(t.lbl)  end
    if weaponStr ~= ""  then setT(t.lbl2, weaponStr, CFG.ColWeaponText, wpnPos) else hide(t.lbl2) end
    if CFG.ShowDistance then setT(t.lbl3, distStr,   CFG.ColDistText,  distPos) else hide(t.lbl3) end

    -- Бокс
    if CFG.ShowBoxes then
        local pad = 1
        if CFG.ShowBoxShadow then
            if not t.shadow then t.shadow = mkSquare(Color3.new(0,0,0), false, CFG.BoxThick+2, 0.5) end
            setBox(t.shadow, box.x-pad-2, box.y-pad-2, box.w+(pad+2)*2, box.h+(pad+2)*2, Color3.new(0,0,0))
        elseif t.shadow then kill(t.shadow); t.shadow = nil end

        if CFG.CornerBox then
            if not t.corners then t.corners = mkCornerLines(col) end
            updateCorners(t.corners, box.x-pad, box.y-pad, box.w+pad*2, box.h+pad*2, col)
            if t.box then kill(t.box); t.box = nil end
        else
            if t.corners then killCorners(t.corners); t.corners = nil end
            if not t.box then t.box = mkSquare(col, false, CFG.BoxThick) end
            setBox(t.box, box.x-pad, box.y-pad, box.w+pad*2, box.h+pad*2, col)
        end
    else
        kill(t.box); t.box=nil; kill(t.shadow); t.shadow=nil
        if t.corners then killCorners(t.corners); t.corners=nil end
    end

    -- Линия
    local doLine = (isPlayer and CFG.ShowLines) or (not isPlayer and CFG.ShowLinesNPC)
    if doLine then
        local fadeFactor = math.clamp(dist / CFG.MaxDist, 0, 1)
        local lineTrans  = 0.3 + fadeFactor * 0.5
        if not t.line then t.line = mkLine(col, 1, lineTrans) end
        setLine(t.line, sb, box.bot, col, lineTrans)
    elseif t.line then kill(t.line); t.line = nil end

    -- HP бар
    if CFG.ShowHP and hum then
        local maxHP = math.max(hum.MaxHealth, 1)
        local ratio = math.clamp(hum.Health / maxHP, 0, 1)
        local bx    = box.x - CFG.HPBarW - 3
        local bw    = CFG.HPBarW
        if not t.hpOut  then t.hpOut  = mkSquare(Color3.new(0,0,0), true, 1) end
        setBox(t.hpOut, bx-1, box.y-1, bw+2, box.h+2, Color3.new(0,0,0))
        if not t.hpBg   then t.hpBg   = mkSquare(Color3.fromRGB(25,25,25), true, 1, 0.65) end
        setBox(t.hpBg, bx, box.y, bw, box.h, Color3.fromRGB(25,25,25))
        if ratio > 0.01 then
            local fh = box.h * ratio
            local fy = box.y + box.h - fh
            local r_ = ratio > 0.5 and math.floor(255*(1-ratio)*2) or 255
            local g_ = ratio > 0.5 and 210 or math.floor(210*ratio*2)
            local fc = Color3.fromRGB(r_, g_, 20)
            if not t.hpFill then t.hpFill = mkSquare(fc, true) end
            setBox(t.hpFill, bx, fy, bw, fh, fc)
        elseif t.hpFill then hide(t.hpFill) end
    else
        kill(t.hpOut); t.hpOut=nil; kill(t.hpBg); t.hpBg=nil; kill(t.hpFill); t.hpFill=nil
    end

    if CFG.ShowSkeleton then
        updateSkel(t, char, CFG.ColSkeleton or col)
    else clearSkel(t) end
end

-- ══════════════════════════════════════════════════════════
-- Scanners
-- ══════════════════════════════════════════════════════════
local function scanPlayers(sb)
    if not CFG.ShowPlayers then
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP then killEntry(p) end
        end
        return
    end
    for _, p in ipairs(Players:GetPlayers()) do
        if p == LP then continue end
        local char = p.Character
        local hrp  = char and char:FindFirstChild("HumanoidRootPart")
        local hum  = char and char:FindFirstChildOfClass("Humanoid")
        if not hrp or not hum or hum.Health <= 0 then killEntry(p); continue end
        local d = distM(hrp.Position)
        if d > CFG.MaxDist then hideChar(p); continue end
        updateCharESP(p, char, hum, d, true, sb)
    end
    for o, t in pairs(Tracked) do
        if t.type == "player" then
            if not o.Parent or not o.Character
            or not o.Character:FindFirstChild("HumanoidRootPart") then
                killEntry(o)
            end
        end
    end
end

local function scanNPCs(sb)
    if not CFG.ShowNPCs then
        for o, t in pairs(Tracked) do
            if t.type == "npc" then killEntry(o) end
        end
        return
    end
    local seen = {}
    for m, data in pairs(NPCCache) do
        seen[m] = true
        if data.dist > CFG.MaxDist then hideChar(m); continue end
        updateCharESP(m, m, data.hum, data.dist, false, sb)
    end
    for o, t in pairs(Tracked) do
        if t.type == "npc" and not seen[o] then killEntry(o) end
    end
end

-- ══════════════════════════════════════════════════════════
-- Radar
-- ══════════════════════════════════════════════════════════
local RadObjs = {}
local Blips   = {}
local BlipN   = 0

local function getBlip()
    for i = 1, BlipN do
        if not Blips[i].used then
            Blips[i].used = true; return Blips[i].obj
        end
    end
    local dot
    if CIRCLE_OK then
        dot = D.new("Circle"); dot.Filled = true; dot.NumSides = 8
    else
        dot = D.new("Square"); dot.Filled = true
    end
    dot.Transparency = 0.75; dot.Visible = false
    BlipN = BlipN + 1; Blips[BlipN] = {obj=dot, used=true}; return dot
end

local function resetBlips()
    for i = 1, BlipN do Blips[i].obj.Visible=false; Blips[i].used=false end
end

local function ensureRadarObjs(center, r)
    if not RadObjs.bg then
        RadObjs.bg = D.new("Circle"); RadObjs.bg.Filled=true; RadObjs.bg.NumSides=64
        RadObjs.bg.Color=Color3.new(0,0,0); RadObjs.bg.Transparency=0.35; RadObjs.bg.Visible=true
    end
    RadObjs.bg.Position=center; RadObjs.bg.Radius=r

    if not RadObjs.ring then
        RadObjs.ring=D.new("Circle"); RadObjs.ring.Filled=false; RadObjs.ring.NumSides=64
        RadObjs.ring.Thickness=1.5; RadObjs.ring.Transparency=0.3; RadObjs.ring.Visible=true
    end
    RadObjs.ring.Color=CFG.ColRadar; RadObjs.ring.Position=center; RadObjs.ring.Radius=r

    if not RadObjs.ring2 then
        RadObjs.ring2=D.new("Circle"); RadObjs.ring2.Filled=false; RadObjs.ring2.NumSides=64
        RadObjs.ring2.Thickness=1; RadObjs.ring2.Transparency=0.6; RadObjs.ring2.Visible=true
    end
    RadObjs.ring2.Color=CFG.ColRadar; RadObjs.ring2.Position=center; RadObjs.ring2.Radius=r*0.5

    if not RadObjs.cross1 then
        RadObjs.cross1=D.new("Line"); RadObjs.cross1.Thickness=1; RadObjs.cross1.Transparency=0.5; RadObjs.cross1.Visible=true
        RadObjs.cross2=D.new("Line"); RadObjs.cross2.Thickness=1; RadObjs.cross2.Transparency=0.5; RadObjs.cross2.Visible=true
    end
    local cs=5
    RadObjs.cross1.Color=CFG.ColRadar; RadObjs.cross1.From=center-Vector2.new(cs,0); RadObjs.cross1.To=center+Vector2.new(cs,0)
    RadObjs.cross2.Color=CFG.ColRadar; RadObjs.cross2.From=center-Vector2.new(0,cs); RadObjs.cross2.To=center+Vector2.new(0,cs)

    if not RadObjs.north then
        RadObjs.north=D.new("Text"); RadObjs.north.Text="N"; RadObjs.north.Color=CFG.ColRadar
        RadObjs.north.Size=11; RadObjs.north.Center=true; RadObjs.north.Outline=true
        RadObjs.north.Transparency=1; RadObjs.north.Visible=true; RadObjs.north.Font=FONT
    end
    RadObjs.north.Position=Vector2.new(center.X, center.Y-r+11)
end

local function destroyRadarObjs()
    for k, v in pairs(RadObjs) do
        if v and v.Destroy then pcall(function() v:Destroy() end) end
        RadObjs[k] = nil
    end
end

local function drawRadar()
    if not CFG.RadarOn then destroyRadarObjs(); resetBlips(); return end
    if not Cam then return end
    local vp = Cam.ViewportSize
    local r  = CFG.RadarSize * 0.5
    local cx, cy
    if     CFG.RadarPos == "TopLeft"     then cx, cy = r+14, r+14
    elseif CFG.RadarPos == "BottomRight" then cx, cy = vp.X-r-14, vp.Y-r-14
    else                                      cx, cy = vp.X-r-14, r+14 end
    local center = Vector2.new(cx, cy)
    ensureRadarObjs(center, r); resetBlips()

    local hrp = getHRP(); if not hrp then return end
    local origin = hrp.Position
    local scale  = r / (CFG.RadarRange / 0.28)

    local function plot(wpos, col, dotR, fade)
        local delta = wpos - origin
        if delta.Magnitude * 0.28 > CFG.RadarRange then return end
        local dp  = center + Vector2.new(delta.X * scale, -delta.Z * scale)
        local off = (dp - center).Magnitude
        if off > r then return end
        local edgeFade = fade and (1 - math.clamp(off/r, 0.6, 1)) / 0.4 or 1
        local dot = getBlip()
        dot.Color = col
        dot.Transparency = math.clamp(0.6 + (1-edgeFade)*0.3, 0.6, 0.9)
        dot.Position = dp
        if CIRCLE_OK then dot.Radius=(dotR or 3) else dot.Size=Vector2.new((dotR or 3)*2,(dotR or 3)*2) end
        dot.Visible = true
    end

    if CFG.ShowPlayers then
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP then
                local c2 = p.Character
                local rr = c2 and c2:FindFirstChild("HumanoidRootPart")
                if rr then plot(rr.Position, CFG.ColPlayer, 4, true) end
            end
        end
    end
    if CFG.ShowNPCs then
        for _, data in pairs(NPCCache) do plot(data.hrp.Position, CFG.ColNPC, 3, true) end
    end
    if CFG.ShowContainers then
        for _, data in pairs(LootCache) do
            if data.ltype == "container" then
                local sz = data.val>=20000 and 5 or data.val>=10000 and 4 or data.val>=5000 and 3 or 2
                plot(data.pos, data.col, sz, true)
            end
        end
    end
    if CFG.ShowExits then
        for _, data in pairs(LootCache) do
            if data.ltype == "exit" then plot(data.pos, CFG.ColExit, 5, false) end
        end
    end
end

-- ══════════════════════════════════════════════════════════
-- Lighting / No Grass
-- ══════════════════════════════════════════════════════════
local origL = {
    Brightness = Lighting.Brightness,
    FogEnd     = Lighting.FogEnd,
    FogStart   = Lighting.FogStart,
    ClockTime  = Lighting.ClockTime,
    Ambient    = Lighting.Ambient,
}

local function applyLighting()
    if CFG.Fullbright then
        Lighting.Brightness = 3; Lighting.ClockTime = 12
        Lighting.Ambient = Color3.fromRGB(180,180,180)
    elseif CFG.NightMode then
        Lighting.Brightness = 0; Lighting.ClockTime = 0
        Lighting.Ambient = Color3.fromRGB(15,15,30)
    else
        Lighting.Brightness = origL.Brightness
        Lighting.ClockTime  = origL.ClockTime
        Lighting.Ambient    = origL.Ambient
    end
    Lighting.FogEnd   = CFG.NoFog and 1e6 or origL.FogEnd
    Lighting.FogStart = CFG.NoFog and 1e6 or origL.FogStart
end

local origGrassOn = nil
local function applyNoGrass()
    local terrain = Workspace:FindFirstChildOfClass("Terrain")
    if not terrain then return end
    if origGrassOn == nil then origGrassOn = terrain.Decoration end
    terrain.Decoration = not CFG.NoGrass
end

-- ══════════════════════════════════════════════════════════
-- Inventory Viewer
-- ══════════════════════════════════════════════════════════
local InvGui = nil

local function showInventory(player)
    if InvGui and InvGui.Parent then InvGui:Destroy(); InvGui = nil end
    if not player then return end
    local pf  = RS:FindFirstChild("Players")
    local pp  = pf and pf:FindFirstChild(player.Name)
    local inv = pp and pp:FindFirstChild("Inventory")

    local sg = Instance.new("ScreenGui")
    sg.Name="OllieInvViewer"; sg.ResetOnSpawn=false
    sg.IgnoreGuiInset=true; sg.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
    sg.Parent=LP.PlayerGui

    local frame = Instance.new("Frame")
    frame.Size=UDim2.new(0,300,0,400); frame.Position=UDim2.new(0.5,-150,0.5,-200)
    frame.BackgroundColor3=Color3.fromRGB(20,20,25); frame.BorderSizePixel=0; frame.Parent=sg

    local title = Instance.new("TextLabel")
    title.Size=UDim2.new(1,0,0,36); title.Text="📦  "..player.Name
    title.TextColor3=Color3.fromRGB(100,220,255); title.BackgroundColor3=Color3.fromRGB(12,12,16)
    title.BorderSizePixel=0; title.Font=Enum.Font.GothamBold; title.TextSize=15; title.Parent=frame

    local closeBtn = Instance.new("TextButton")
    closeBtn.Size=UDim2.new(0,30,0,30); closeBtn.Position=UDim2.new(1,-33,0,3)
    closeBtn.Text="✕"; closeBtn.TextColor3=Color3.fromRGB(255,80,80)
    closeBtn.BackgroundColor3=Color3.fromRGB(12,12,16); closeBtn.BorderSizePixel=0
    closeBtn.Font=Enum.Font.GothamBold; closeBtn.TextSize=16; closeBtn.Parent=frame
    closeBtn.MouseButton1Click:Connect(function() sg:Destroy(); InvGui=nil end)

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size=UDim2.new(1,-8,1,-44); scroll.Position=UDim2.new(0,4,0,40)
    scroll.BackgroundTransparency=1; scroll.BorderSizePixel=0
    scroll.ScrollBarThickness=4; scroll.Parent=frame

    local layout = Instance.new("UIListLayout")
    layout.SortOrder=Enum.SortOrder.LayoutOrder; layout.Padding=UDim.new(0,2); layout.Parent=scroll

    local items = {}
    if inv then
        for _, item in ipairs(inv:GetChildren()) do
            items[#items+1] = {name=item.Name, price=price(item.Name)}
        end
        table.sort(items, function(a,b) return a.price > b.price end)
    end

    if #items == 0 then
        local empty = Instance.new("TextLabel")
        empty.Size=UDim2.new(1,0,0,30); empty.Text="Инвентарь пуст"
        empty.TextColor3=Color3.fromRGB(120,120,120); empty.BackgroundTransparency=1
        empty.Font=Enum.Font.Gotham; empty.TextSize=13; empty.Parent=scroll
    else
        for i, item in ipairs(items) do
            local row = Instance.new("Frame")
            row.Size=UDim2.new(1,0,0,26)
            row.BackgroundColor3 = i%2==0 and Color3.fromRGB(18,18,24) or Color3.fromRGB(24,24,32)
            row.BorderSizePixel=0; row.LayoutOrder=i; row.Parent=scroll
            local nm = Instance.new("TextLabel")
            nm.Size=UDim2.new(0.65,0,1,0); nm.Text="  "..item.name
            nm.TextColor3=Color3.fromRGB(220,215,200); nm.BackgroundTransparency=1
            nm.Font=Enum.Font.Gotham; nm.TextSize=12
            nm.TextXAlignment=Enum.TextXAlignment.Left; nm.Parent=row
            local pr = Instance.new("TextLabel")
            pr.Size=UDim2.new(0.35,-4,1,0); pr.Position=UDim2.new(0.65,0,0,0)
            pr.Text = item.price>0 and (tostring(item.price).." P") or "—"
            pr.TextColor3 = item.price>0 and Color3.fromRGB(255,210,60) or Color3.fromRGB(100,100,100)
            pr.BackgroundTransparency=1; pr.Font=Enum.Font.GothamBold; pr.TextSize=12
            pr.TextXAlignment=Enum.TextXAlignment.Right; pr.Parent=row
        end
    end
    scroll.CanvasSize=UDim2.new(0,0,0,math.max(#items*28,10))
    InvGui = sg
end

-- ══════════════════════════════════════════════════════════
-- Aimbot
-- ══════════════════════════════════════════════════════════
local aimTarget    = nil
local aimLockUntil = 0
local prevTargetHP = nil
local fovObj       = nil
local _jitterTimer = 0
local _jitterVec   = Vector3.new(0,0,0)
local _driftPhase  = math.random() * math.pi * 2

local function updateFOV()
    if not (CFG.ShowFOVCircle and CFG.AimOn) then
        if fovObj then fovObj:Destroy(); fovObj=nil end; return
    end
    if not Cam then return end
    if not fovObj then
        fovObj=D.new("Circle"); fovObj.Filled=false; fovObj.NumSides=64
        fovObj.Color=CFG.ColFOV; fovObj.Thickness=1; fovObj.Transparency=0.6; fovObj.Visible=true
    end
    local vp=Cam.ViewportSize
    fovObj.Position=Vector2.new(vp.X*.5,vp.Y*.5); fovObj.Radius=CFG.AimFOV
end

local function getAimPart(char)
    return char:FindFirstChild(CFG.AimPart) or char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
end

local function getPredictedPos(part)
    if not CFG.AimPrediction then return part.Position end
    local ok, vel = pcall(function() return part.AssemblyLinearVelocity end)
    if ok and vel then return part.Position + vel * CFG.AimPredictMult end
    return part.Position
end

local function findTarget()
    if not Cam then return nil end
    local vp = Cam.ViewportSize
    local sc = Vector2.new(vp.X*.5, vp.Y*.5)
    local best, bd = nil, math.huge
    local function check(char, hum)
        if not hum or hum.Health <= 0 then return end
        local part = getAimPart(char); if not part then return end
        local sp, on = w2s(getPredictedPos(part)); if not on then return end
        local d = (sp - sc).Magnitude
        if d < CFG.AimFOV and d < bd then best, bd = part, d end
    end
    if CFG.AimPlayers then
        for _, p in ipairs(Players:GetPlayers()) do
            if p == LP then continue end
            local char = p.Character
            if char then check(char, char:FindFirstChildOfClass("Humanoid")) end
        end
    end
    if CFG.AimNPCs then
        for m, data in pairs(NPCCache) do check(m, data.hum) end
    end
    return best
end

local function updateAim(dt)
    updateFOV()
    if not CFG.AimOn or not Cam then aimTarget=nil; prevTargetHP=nil; return end
    local now     = tick()
    local pressed = UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)

    if pressed then
        if not aimTarget or not aimTarget.Parent then
            aimTarget    = findTarget()
            aimLockUntil = aimTarget and (now + CFG.AimLockDuration) or 0
            prevTargetHP = nil
        end
        if aimTarget and aimTarget.Parent then
            local char = aimTarget.Parent
            local hum  = char and char:FindFirstChildOfClass("Humanoid")
            if not hum or hum.Health <= 0 then aimTarget=nil; prevTargetHP=nil; return end
            local hp = hum.Health
            if prevTargetHP and hp < prevTargetHP and CFG.ShowHitmarker then spawnHitmarker() end
            prevTargetHP = hp

            _jitterTimer = _jitterTimer + 1
            if _jitterTimer >= 8 then
                _jitterTimer = 0
                local j     = CFG.AimJitter * (math.pi/180)
                local theta = math.random() * math.pi * 2
                local phi   = (math.random()*2-1) * j
                _jitterVec  = Vector3.new(math.sin(phi)*math.cos(theta), math.sin(phi)*math.sin(theta), 0)
            end
            _driftPhase = _driftPhase + dt * 0.8
            local driftMag = CFG.AimJitter * 0.4 * (math.pi/180)
            local driftVec = Vector3.new(
                math.sin(_driftPhase*1.3)*driftMag,
                math.cos(_driftPhase*0.9)*driftMag*0.5, 0
            )
            local targetPos    = getPredictedPos(aimTarget)
            local rawDir       = (targetPos - Cam.CFrame.Position).Unit
            local humanizedDir = (rawDir + _jitterVec*0.08 + driftVec*0.08).Unit
            local rawT         = (CFG.AimSpeed/10) / math.max(CFG.AimSmoothing*0.12, 0.05)
            local lerpT        = math.clamp(smoothStep(rawT)*dt*60, 0, 0.5)
            local curLook      = Cam.CFrame.LookVector
            local newLook      = curLook:Lerp(humanizedDir, lerpT)
            local maxAngle     = CFG.AimMaxTurnDeg * (math.pi/180)
            local angle        = math.acos(math.clamp(curLook:Dot(newLook), -1, 1))
            if angle > maxAngle then
                local limitT = maxAngle / math.max(angle, 0.0001)
                newLook = curLook:Lerp(newLook, limitT).Unit
            end
            Cam.CFrame    = CFrame.lookAt(Cam.CFrame.Position, Cam.CFrame.Position + newLook)
            aimLockUntil  = now + CFG.AimLockDuration
        end
    else
        if now > aimLockUntil then aimTarget=nil; prevTargetHP=nil end
    end
end

-- ══════════════════════════════════════════════════════════
-- Render loop
-- ══════════════════════════════════════════════════════════
local lastLoot = 0
local LOOT_INT = 0.5
local conn     = nil

local function renderFrame(dt)
    refreshCam(); if not Cam then return end
    local sb  = getScreenBottom()
    local now = tick()
    pcall(function() scanPlayers(sb) end)
    pcall(function() scanNPCs(sb)    end)
    if now - lastLoot >= LOOT_INT then
        lastLoot = now
        pcall(updateLootCache)
        pcall(updateNPCCache)
        pcall(cleanWCache)
    end
    pcall(drawLootLayer)
    pcall(drawRadar)
    pcall(function() updateAim(dt) end)
    pcall(updateHitmarkers)
end

-- ══════════════════════════════════════════════════════════
-- Start / Stop
-- ══════════════════════════════════════════════════════════
function StartHub()
    if Running then return end
    Running = true
    buildPriceMap(); buildWeaponSet()
    applyLighting(); applyNoGrass()
    setupContainerAddedWatcher()
    local ok = pcall(function()
        conn = RunService.RenderStepped:Connect(renderFrame)
    end)
    if not ok then
        conn = RunService.Heartbeat:Connect(function(dt) renderFrame(dt) end)
    end
end

function StopHub()
    Running = false
    if conn then conn:Disconnect(); conn = nil end
    if ContainerAddedConn then
        pcall(function() ContainerAddedConn:Disconnect() end)
        ContainerAddedConn = nil
    end
    for o in pairs(Tracked)   do killEntry(o)      end; Tracked   = {}
    for obj in pairs(LootDraw) do killLootDraw(obj) end; LootDraw  = {}; LootCache = {}
    for _, c in ipairs(AttrConns)   do pcall(function() c:Disconnect() end) end; AttrConns = {}
    for _, c in pairs(CorpseConns)  do pcall(function() c:Disconnect() end) end; CorpseConns = {}
    table.clear(WatchedContainers)
    for _, entry in ipairs(HM_LINES) do
        for _, l in ipairs(entry.lines) do l.Visible = false end
    end
    HM_LINES = {}; HM_POOL = {}
    destroyRadarObjs()
    for i = 1, BlipN do pcall(function() Blips[i].obj:Destroy() end) end
    Blips = {}; BlipN = 0
    if fovObj then fovObj:Destroy(); fovObj = nil end
    if InvGui and InvGui.Parent then InvGui:Destroy(); InvGui = nil end
    if origGrassOn ~= nil then
        local terrain = Workspace:FindFirstChildOfClass("Terrain")
        if terrain then terrain.Decoration = origGrassOn end
        origGrassOn = nil
    end
    NPCCache = {}; aimTarget = nil; prevTargetHP = nil
    applyLighting()
end

-- ══════════════════════════════════════════════════════════
-- GUI (Rayfield)
-- ══════════════════════════════════════════════════════════
local RF
do
    local ok, lib = pcall(function()
        return loadstring(game:HttpGet("https://sirius.menu/rayfield"))()
    end)
    if ok and lib then RF = lib
    else
        warn("[OLLIE HUB v18] Rayfield недоступен — ESP активен без GUI")
        StartHub(); return
    end
end

local Win = RF:CreateWindow({
    Name = "OLLIE HUB  v18", LoadingTitle = "OLLIE HUB",
    LoadingSubtitle = "Project Delta  v18", Theme = "Default",
    ToggleUIKeybind = "K",
    ConfigurationSaving = {Enabled = false},
    Discord = {Enabled = false}, KeySystem = false,
})

local T1 = Win:CreateTab("ESP", "eye")
T1:CreateSection("Лут")
T1:CreateToggle({Name="Контейнеры",          CurrentValue=CFG.ShowContainers,     Flag="ShowContainers",     Callback=function(v) CFG.ShowContainers    =v end})
T1:CreateToggle({Name="Таймер контейнеров",  CurrentValue=CFG.ShowContainerTimer, Flag="ShowContainerTimer", Callback=function(v) CFG.ShowContainerTimer =v end})
T1:CreateToggle({Name="Иконки контейнеров",  CurrentValue=CFG.ShowContainerIcon,  Flag="ShowContainerIcon",  Callback=function(v) CFG.ShowContainerIcon  =v end})
T1:CreateToggle({Name="Трупы",               CurrentValue=CFG.ShowCorpses,        Flag="ShowCorpses",        Callback=function(v) CFG.ShowCorpses        =v end})
T1:CreateToggle({Name="Дроп",                CurrentValue=CFG.ShowDrops,          Flag="ShowDrops",          Callback=function(v) CFG.ShowDrops          =v end})
T1:CreateToggle({Name="Выходы",              CurrentValue=CFG.ShowExits,          Flag="ShowExits",          Callback=function(v) CFG.ShowExits          =v end})
T1:CreateToggle({Name="Квесты",              CurrentValue=CFG.ShowQuests,         Flag="ShowQuests",         Callback=function(v) CFG.ShowQuests         =v end})
T1:CreateToggle({Name="Скрывать при открытии",CurrentValue=CFG.RemoveWhenOpened,  Flag="RemoveWhenOpened",   Callback=function(v) CFG.RemoveWhenOpened   =v end})
T1:CreateToggle({Name="Фон лута",            CurrentValue=CFG.ShowLootBg,         Flag="ShowLootBg",         Callback=function(v) CFG.ShowLootBg         =v end})
T1:CreateToggle({Name="Линии к ценному луту",CurrentValue=CFG.ShowLootLines,      Flag="ShowLootLines",      Callback=function(v) CFG.ShowLootLines      =v end})
T1:CreateSlider({Name="Мин. цена лута",     Range={0,50000}, Increment=500,  Suffix="P", CurrentValue=CFG.MinValue,       Flag="MinValue",       Callback=function(v) CFG.MinValue       =v end})
T1:CreateSlider({Name="Дальность лута",     Range={50,600},  Increment=25,   Suffix="m", CurrentValue=CFG.LootMaxDist,    Flag="LootMaxDist",    Callback=function(v) CFG.LootMaxDist    =v end})
T1:CreateSlider({Name="Макс. меток",        Range={10,100},  Increment=5,                CurrentValue=CFG.MaxLootVisible, Flag="MaxLootVisible", Callback=function(v) CFG.MaxLootVisible =v end})
T1:CreateSlider({Name="Fade начало %",      Range={10,90},   Increment=5,
    CurrentValue=math.floor(CFG.LootFadeStart*100), Flag="LootFadeStart",
    Callback=function(v) CFG.LootFadeStart=v/100 end})
T1:CreateSlider({Name="Proximity скрытия (studs)", Range={1,10}, Increment=1,
    CurrentValue=CFG.OpenProximity, Flag="OpenProximity",
    Callback=function(v) CFG.OpenProximity=v end})

T1:CreateSection("Игроки / NPC")
T1:CreateToggle({Name="Игроки",         CurrentValue=CFG.ShowPlayers,  Flag="ShowPlayers",  Callback=function(v) CFG.ShowPlayers  =v end})
T1:CreateToggle({Name="NPC",            CurrentValue=CFG.ShowNPCs,     Flag="ShowNPCs",     Callback=function(v) CFG.ShowNPCs     =v end})
T1:CreateToggle({Name="Никнейм",        CurrentValue=CFG.ShowName,     Flag="ShowName",     Callback=function(v) CFG.ShowName     =v end})
T1:CreateToggle({Name="Дистанция",      CurrentValue=CFG.ShowDistance, Flag="ShowDistance", Callback=function(v) CFG.ShowDistance =v end})
T1:CreateToggle({Name="Оружие",         CurrentValue=CFG.ShowWeapon,   Flag="ShowWeapon",   Callback=function(v) CFG.ShowWeapon   =v end})
T1:CreateToggle({Name="HP бар",         CurrentValue=CFG.ShowHP,       Flag="ShowHP",       Callback=function(v) CFG.ShowHP       =v end})
T1:CreateToggle({Name="Скелет",         CurrentValue=CFG.ShowSkeleton, Flag="ShowSkeleton", Callback=function(v) CFG.ShowSkeleton =v end})
T1:CreateToggle({Name="Линии (игроки)", CurrentValue=CFG.ShowLines,    Flag="ShowLines",    Callback=function(v) CFG.ShowLines    =v end})
T1:CreateToggle({Name="Линии (NPC)",    CurrentValue=CFG.ShowLinesNPC, Flag="ShowLinesNPC", Callback=function(v) CFG.ShowLinesNPC =v end})

T1:CreateSection("Стиль бокса")
T1:CreateToggle({Name="Corner-Box",     CurrentValue=CFG.CornerBox,     Flag="CornerBox",     Callback=function(v) CFG.CornerBox     =v end})
T1:CreateToggle({Name="Тень бокса",     CurrentValue=CFG.ShowBoxShadow, Flag="ShowBoxShadow", Callback=function(v) CFG.ShowBoxShadow =v end})
T1:CreateSlider({Name="Размер текста",  Range={9,20},  Increment=1, CurrentValue=CFG.TextSize, Flag="TextSize", Callback=function(v) CFG.TextSize=v end})
T1:CreateSlider({Name="Толщина бокса",  Range={1,4},   Increment=1, CurrentValue=CFG.BoxThick, Flag="BoxThick", Callback=function(v) CFG.BoxThick=v end})
T1:CreateSlider({Name="Ширина HP бара", Range={2,8},   Increment=1, CurrentValue=CFG.HPBarW,   Flag="HPBarW",   Callback=function(v) CFG.HPBarW  =v end})
T1:CreateSlider({Name="Угол засечки %", Range={10,45}, Increment=5,
    CurrentValue=math.floor(CFG.CornerLen*100), Flag="CornerLen",
    Callback=function(v) CFG.CornerLen=v/100 end})
T1:CreateSlider({Name="Дистанция ESP",  Range={100,800}, Increment=25, Suffix="m",
    CurrentValue=CFG.MaxDist, Flag="MaxDist",
    Callback=function(v) CFG.MaxDist=v end})

local T6 = Win:CreateTab("Combat", "sword")
T6:CreateSection("Hitmarker")
T6:CreateToggle({Name="Хитмаркер", CurrentValue=CFG.ShowHitmarker, Flag="ShowHitmarker", Callback=function(v) CFG.ShowHitmarker=v end})
T6:CreateSlider({Name="Размер",    Range={5,30},  Increment=1, CurrentValue=CFG.HitmarkerSize,
    Flag="HitmarkerSize", Callback=function(v) CFG.HitmarkerSize=v end})
T6:CreateSlider({Name="Время (×0.1 с)", Range={1,20}, Increment=1,
    CurrentValue=math.floor(CFG.HitmarkerTime*10), Flag="HitmarkerTime",
    Callback=function(v) CFG.HitmarkerTime=v/10 end})

local T2 = Win:CreateTab("Radar", "radar")
T2:CreateToggle({Name="Радар",     CurrentValue=CFG.RadarOn,    Flag="RadarOn",    Callback=function(v) CFG.RadarOn=v end})
T2:CreateSlider({Name="Размер",    Range={100,280}, Increment=10, CurrentValue=CFG.RadarSize,  Flag="RadarSize",  Callback=function(v) CFG.RadarSize=v  end})
T2:CreateSlider({Name="Дальность", Range={100,700}, Increment=25, Suffix="m",
    CurrentValue=CFG.RadarRange, Flag="RadarRange", Callback=function(v) CFG.RadarRange=v end})
T2:CreateDropdown({Name="Позиция", Options={"TopRight","TopLeft","BottomRight"},
    CurrentOption={CFG.RadarPos}, Flag="RadarPos", Callback=function(v) CFG.RadarPos=v[1] end})

local T3 = Win:CreateTab("Visual", "sun")
T3:CreateToggle({Name="Fullbright", CurrentValue=CFG.Fullbright, Flag="Fullbright",
    Callback=function(v) CFG.Fullbright=v; if v then CFG.NightMode=false end; applyLighting() end})
T3:CreateToggle({Name="Night Mode", CurrentValue=CFG.NightMode,  Flag="NightMode",
    Callback=function(v) CFG.NightMode=v; if v then CFG.Fullbright=false end; applyLighting() end})
T3:CreateToggle({Name="No Fog",     CurrentValue=CFG.NoFog,   Flag="NoFog",   Callback=function(v) CFG.NoFog=v;   applyLighting() end})
T3:CreateToggle({Name="No Grass",   CurrentValue=CFG.NoGrass, Flag="NoGrass", Callback=function(v) CFG.NoGrass=v; applyNoGrass()  end})

local T4 = Win:CreateTab("Aimbot", "crosshair")
T4:CreateSection("Основное")
T4:CreateToggle({Name="Aimbot (ПКМ)",   CurrentValue=CFG.AimOn,         Flag="AimOn",         Callback=function(v) CFG.AimOn         =v end})
T4:CreateToggle({Name="FOV окружность", CurrentValue=CFG.ShowFOVCircle, Flag="ShowFOVCircle", Callback=function(v) CFG.ShowFOVCircle =v end})
T4:CreateToggle({Name="Игроки",         CurrentValue=CFG.AimPlayers,    Flag="AimPlayers",    Callback=function(v) CFG.AimPlayers    =v end})
T4:CreateToggle({Name="NPC",            CurrentValue=CFG.AimNPCs,       Flag="AimNPCs",       Callback=function(v) CFG.AimNPCs       =v end})
T4:CreateToggle({Name="Упреждение",     CurrentValue=CFG.AimPrediction, Flag="AimPrediction", Callback=function(v) CFG.AimPrediction =v end})
T4:CreateSection("Настройка")
T4:CreateSlider({Name="Скорость (1–10)",       Range={1,10},  Increment=1, CurrentValue=CFG.AimSpeed,     Flag="AimSpeed",        Callback=function(v) CFG.AimSpeed       =v end})
T4:CreateSlider({Name="Плавность (1–20)",      Range={1,20},  Increment=1, CurrentValue=CFG.AimSmoothing, Flag="AimSmoothing",    Callback=function(v) CFG.AimSmoothing   =v end})
T4:CreateSlider({Name="FOV",                   Range={30,350},Increment=5, CurrentValue=CFG.AimFOV,       Flag="AimFOV",          Callback=function(v) CFG.AimFOV         =v end})
T4:CreateSlider({Name="Lock (сек ×0.1)",       Range={1,20},  Increment=1,
    CurrentValue=math.floor(CFG.AimLockDuration*10), Flag="AimLockDuration",
    Callback=function(v) CFG.AimLockDuration=v/10 end})
T4:CreateSection("Гуманизация")
T4:CreateSlider({Name="Jitter (×0.1°, 0=откл)", Range={0,30}, Increment=1,
    CurrentValue=math.floor(CFG.AimJitter*10), Flag="AimJitter",
    Callback=function(v) CFG.AimJitter=v/10 end})
T4:CreateSlider({Name="Макс. поворот/кадр (°)", Range={1,15}, Increment=1,
    CurrentValue=math.floor(CFG.AimMaxTurnDeg), Flag="AimMaxTurnDeg",
    Callback=function(v) CFG.AimMaxTurnDeg=v end})
T4:CreateDropdown({Name="Часть тела", Options={"Head","UpperTorso","Torso","HumanoidRootPart"},
    CurrentOption={CFG.AimPart}, Flag="AimPart",
    Callback=function(v) CFG.AimPart=v[1]; aimTarget=nil end})

local T5 = Win:CreateTab("Main", "home")
T5:CreateSection("Управление")
T5:CreateButton({Name="Start",           Callback=function() StartHub() end})
T5:CreateButton({Name="Stop",            Callback=function() StopHub()  end})
T5:CreateButton({Name="Обновить данные", Callback=function() buildPriceMap(); buildWeaponSet() end})

T5:CreateSection("Инвентарь игрока")
local invPlayerOptions = {"— выбрать —"}
for _, p in ipairs(Players:GetPlayers()) do
    if p ~= LP then invPlayerOptions[#invPlayerOptions+1] = p.Name end
end
local selectedInvPlayer = nil
T5:CreateDropdown({Name="Игрок", Options=invPlayerOptions,
    CurrentOption={"— выбрать —"}, Flag="InvPlayer",
    Callback=function(v) selectedInvPlayer = Players:FindFirstChild(v[1]) end})
T5:CreateButton({Name="Показать инвентарь", Callback=function() showInventory(selectedInvPlayer) end})

T5:CreateSection("Тиры контейнеров")
T5:CreateLabel("·   Серый    < 1000 P")
T5:CreateLabel("◆   Зелёный  1000–5000 P")
T5:CreateLabel("★   Фиолет   5000–10000 P")
T5:CreateLabel("★★  Оранж    10000–20000 P")
T5:CreateLabel("★★★ Красный  20000 P+")
T5:CreateLabel("⬥   Красный  Hidden (всегда)")

T5:CreateSection("Иконки")
T5:CreateLabel("Военный ящик — прямоугольник со стяжкой")
T5:CreateLabel("Мед ящик    — крест (+)")
T5:CreateLabel("Сейф        — квадрат с перекладиной")
T5:CreateLabel("Supply Drop  — треугольник (парашют)")
T5:CreateLabel("Hidden       — ромб (красный)")
T5:CreateLabel("Прочие       — шестиугольник")

T5:CreateSection("Инфо")
T5:CreateLabel("OLLIE HUB v18  ·  Project Delta")
T5:CreateLabel("Toggle UI: K     Aimbot: ПКМ")
T5:CreateLabel("Proximity: 1 stud — скрыт при открытии тобой")
T5:CreateLabel("Hidden — всегда красный, исчезает при открытии")

StartHub()
