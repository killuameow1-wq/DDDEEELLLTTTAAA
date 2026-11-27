-- ╔══════════════════════════════════════════════════════════════════╗
-- ║        OLLIE HUB v24  ·  Project Delta  ·  7336302630          ║
-- ║        Delta Executor / Mobile  ·  Rayfield GUI  ·  Luau        ║
-- ║                                                                  ║
-- ║  Changelog vs v22:                                               ║
-- ║  ИСПРАВЛЕНО:                                                     ║
-- ║  • ESP НЕ МИГАЕТ: убран весь механизм fade/_offFrames/          ║
-- ║    HIDE_FRAME_THRESH. getScreenBox теперь проверяет только      ║
-- ║    Z>0 (перед камерой), без on-screen проверки — box            ║
-- ║    показывается пока цель в дистанции, точка.                   ║
-- ║  • Дистанция в STUDS (не метры): distStu = Magnitude без        ║
-- ║    множителя 0.28. MaxDistPlayer=600, MaxDistNPC=500 studs.     ║
-- ║    Слайдеры GUI обновлены: суффикс "st" вместо "m".            ║
-- ║  • Новые контейнеры (v22) получают те же хуки watchContainer    ║
-- ║    → исчезают при открытии точно как старые.                    ║
-- ╚══════════════════════════════════════════════════════════════════╝

-- Language: Luau | Platform: Roblox (Delta Executor, Mobile)
-- Target: Project Delta (Place 7336302630) | Build: v24

local Players    = game:GetService("Players")
local Workspace  = game:GetService("Workspace")
local Lighting   = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local UIS        = game:GetService("UserInputService")
local RS         = game:GetService("ReplicatedStorage")
local LP         = Players.LocalPlayer

-- ── Drawing availability ──────────────────────────────────
local D = Drawing
if not D then warn("[OLLIE HUB v22] Drawing API недоступен"); return end

local FONT = Drawing.Fonts
    and (Drawing.Fonts.Plex or Drawing.Fonts.Monospace or Drawing.Fonts.UI)
    or 2

local CIRCLE_OK = pcall(function()
    local c = D.new("Circle"); c.Filled = true; c:Destroy()
end)
    local CAM_Z_SIGN = -1
-- ══════════════════════════════════════════════════════════
-- Категории контейнеров v18
-- ══════════════════════════════════════════════════════════
-- Возвращает: "military" | "medical" | "hidden" | "other"
-- Расширенные ключи на основе всех контейнеров Project Delta (wiki)
local MILITARY_KEYS = {
    "Military","Weapon","Ammo","Gun","Rifle","Pistol","Army","Soldier","Tactical","Crate",
    "ABPOPA","Grenade","Satchel","Toolbox","KGB","Modification","Bench","Station",
    "Shipping","Safe","Filing","Cabinet","Locker","Arsenal","Armory","Box",
}
local MEDICAL_KEYS  = {
    "Med","Food","Water","Eat","Heal","Health","Pharmacy","Aid","Drink","Kitchen","Grocery",
    "Fridge","Bag","Sports","Medkit","Drug","Consumable",
}
local CIVILIAN_KEYS = {
    "Cash","Register","Till","Shelf","Rack","Store","Shop","Market",
}

local function containerCategory(name)
    if not name then return "other" end
    local lo = name:lower()
    if lo:find("hidden") or lo:find("cache") then return "hidden" end
    -- Медицина / еда — проверяем первой (Med Bag и т.д.)
    for _, k in ipairs(MEDICAL_KEYS) do
        if lo:find(k:lower()) then return "medical" end
    end
    -- Военное
    for _, k in ipairs(MILITARY_KEYS) do
        if lo:find(k:lower()) then return "military" end
    end
    -- Гражданское (касса, стеллаж) — показываем как "other" серым
    return "other"
end

-- Цвет по категории
local CAT_COLOR = {
    military = Color3.fromRGB(255, 220,  40),   -- жёлтый
    medical  = Color3.fromRGB( 60, 220,  80),   -- зелёный
    hidden   = Color3.fromRGB(255,  50,  50),   -- красный
    other    = Color3.fromRGB(160, 160, 160),   -- серый
}

-- ══════════════════════════════════════════════════════════
-- Config
-- ══════════════════════════════════════════════════════════
local CFG = {
    -- Дистанции
    MaxDistPlayer   = 600,
    MaxDistNPC      = 500,
    LootMaxDist     = 300,
    MaxLootVisible  = 60,
    LootFadeStart   = 0.50,
    LootTextNear    = 13,
    LootTextFar     = 9,
    MinValue        = 0,

    -- Радиус кружка лута (px на экране, не studs)
    LootDotRadius   = 5,

    -- Цвета ESP персонажей
    ColPlayer       = Color3.fromRGB(100, 220, 255),
    ColNPC          = Color3.fromRGB(255, 155,  40),
    ColCorpse       = Color3.fromRGB(255,  70,  70),
    ColDrop         = Color3.fromRGB( 80, 220, 255),
    ColExit         = Color3.fromRGB( 60, 255, 120),
    ColQuest        = Color3.fromRGB(190, 100, 255),
    ColFOV          = Color3.fromRGB(255, 255, 255),
    ColRadar        = Color3.fromRGB(  0, 220, 170),
    ColDistText     = Color3.fromRGB(160, 160, 160),
    ColWeaponText   = Color3.fromRGB(220, 210, 150),
    ColLookLine     = Color3.fromRGB(255, 255,  80),
    ColHitmarker    = Color3.fromRGB(255,  60,  60),
    ColSkeleton     = nil,

    -- Переключатели ESP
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
    ShowContainerTimer = false,  -- таймер скрыт (не нужен при кружке)
    CornerBox        = true,
    ShowLootBg       = false,    -- фон убран (не нужен при кружке)
    RemoveWhenOpened = true,

    -- Категории видимости
    ShowMilitary     = true,
    ShowMedical      = true,
    ShowHidden       = true,
    ShowOther        = true,

    ShowLookLine     = false,
    LookLineLen      = 8,
    ShowChams        = false,
    ChamsPlayerCol   = Color3.fromRGB( 50, 160, 255),
    ChamsNPCCol      = Color3.fromRGB(255, 130,  30),
    ChamsOutlineCol  = Color3.fromRGB(  0,   0,   0),
    ChamsDepthMode   = "AlwaysOnTop",

    ShowHitmarker    = true,
    HitmarkerSize    = 10,
    HitmarkerTime    = 0.25,
    ShowHitsound     = true,
    HitsoundVol      = 0.6,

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
    AimSpeed         = 0.14,
    AimSmoothing     = 6,
    AimPlayers       = true,
    AimNPCs          = false,
    AimPart          = "Head",
    AimPrediction    = true,
    AimPredictMult   = 0.08,
    AimLockDuration  = 0.5,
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
    -- Z < 0 = перед камерой в Roblox
return Vector2.new(sp.X, sp.Y), on and (sp.Z * CAM_Z_SIGN) < 0
end

local function inFront(world)
    if not Cam then return false end
    return Cam:WorldToViewportPoint(world).Z < 0
end

-- ── Helpers ───────────────────────────────────────────────
-- v23: дистанция в STUDS (без ×0.28). MaxDistPlayer/NPC тоже в studs.
local function distStu(pos)
    local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return 99999 end
    return math.round((hrp.Position - pos).Magnitude)
end
-- Псевдоним для обратной совместимости внутри файла
local distM = distStu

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

-- ── Screen-space AABB box ─────────────────────────────────
local function getScreenBox(char)
    local head = char:FindFirstChild("Head")
    local hrp  = char:FindFirstChild("HumanoidRootPart")
    if not head or not hrp then return nil end

    -- v23: проверяем только Z>0 (перед камерой), НЕ on-screen.
    -- Это означает: если персонаж спереди камеры — box рисуем всегда,
    -- даже если он частично за краем экрана. Мигания нет.
    if not Cam then return nil end
    local headTop = head.Position + Vector3.new(0, head.Size.Y * 0.5 + 0.15, 0)
    local hrpBot  = hrp.Position  - Vector3.new(0, 1.1, 0)

    local spTop = Cam:WorldToViewportPoint(headTop)
    local spBot = Cam:WorldToViewportPoint(hrpBot)
    -- В Roblox WorldToViewportPoint: Z < 0 = перед камерой, Z > 0 = за спиной.
    -- Показываем box только когда персонаж ПЕРЕД камерой.
    if spTop.Z * CAM_Z_SIGN >= 0 or spBot.Z * CAM_Z_SIGN >= 0 then return nil end

    local topSp = Vector2.new(spTop.X, math.min(spTop.Y, spBot.Y))
    local botSp = Vector2.new(spBot.X, math.max(spTop.Y, spBot.Y))
    local h = math.abs(botSp.Y - topSp.Y)
    if h < 4 then return nil end  -- минимум 4px — иначе точно за горизонтом
    local w  = h * 0.48
    local cx = (topSp.X + botSp.X) * 0.5
    return {
        x=cx-w*0.5, y=topSp.Y, w=w, h=h,
        top=Vector2.new(cx,topSp.Y), bot=Vector2.new(cx,botSp.Y),
    }
end

-- ══════════════════════════════════════════════════════════
-- Drawing helpers
-- ══════════════════════════════════════════════════════════
local function mkText(txt, col, pos, sz, alpha)
    local d = D.new("Text")
    d.Text=safeStr(txt); d.Color=col; d.Size=sz or CFG.TextSize
    d.Center=true; d.Outline=true; d.OutlineColor=Color3.new(0,0,0)
    d.Position=pos; d.Font=FONT; d.Transparency=alpha or 1; d.Visible=true
    return {obj=d}
end

local function mkSquare(col, filled, thick, trans)
    local s=D.new("Square"); s.Color=col; s.Filled=filled or false
    s.Visible=true; s.Thickness=thick or 1; s.Transparency=trans or 1
    return {obj=s}
end

local function mkLine(col, thick, trans)
    local l=D.new("Line"); l.Color=col; l.Thickness=thick or 1
    l.Transparency=trans or 0.65; l.Visible=true; return {obj=l}
end

-- v18: Drawing Circle для лута
local function mkCircle(col, radius, filled, trans)
    if not CIRCLE_OK then
        -- fallback: Square
        local s = D.new("Square"); s.Color=col; s.Filled=true
        s.Transparency=trans or 0.85; s.Visible=true
        return {obj=s, isSq=true}
    end
    local c = D.new("Circle")
    c.Color=col; c.Filled=filled ~= false; c.NumSides=16
    c.Radius=radius or 5; c.Transparency=trans or 0.85; c.Visible=true
    return {obj=c, isSq=false}
end

local function setCircle(e, pos, col, radius, trans)
    if not e or not e.obj then return end
    e.obj.Color=col; e.obj.Transparency=trans or 0.85; e.obj.Visible=true
    if e.isSq then
        local r = radius or 5
        e.obj.Position=Vector2.new(pos.X-r, pos.Y-r); e.obj.Size=Vector2.new(r*2,r*2)
    else
        e.obj.Position=pos; e.obj.Radius=radius or 5
    end
end

local function hide(e)  if e and e.obj then e.obj.Visible=false end end
local function kill(e)  if e and e.obj then pcall(function() e.obj:Destroy() end) end end

local function setT(e, txt, col, pos, sz, trans)
    if not e or not e.obj then return end
    e.obj.Text=safeStr(txt); e.obj.Color=col; e.obj.Position=pos
    if sz    then e.obj.Size=sz         end
    if trans then e.obj.Transparency=trans end
    e.obj.Visible=true
end

local function setBox(e, x, y, w, h, col, trans)
    if not e or not e.obj then return end
    e.obj.Position=Vector2.new(x,y); e.obj.Size=Vector2.new(w,h); e.obj.Color=col
    if trans then e.obj.Transparency=trans end; e.obj.Visible=true
end

local function setLine(e, fr, to, col, trans)
    if not e or not e.obj then return end
    e.obj.From=fr; e.obj.To=to; e.obj.Color=col
    if trans then e.obj.Transparency=trans end; e.obj.Visible=true
end

-- ── Corner-box ────────────────────────────────────────────
local function mkCornerLines(col)
    local t={}
    for i=1,8 do
        local l=D.new("Line"); l.Color=col; l.Thickness=CFG.BoxThick+0.5
        l.Transparency=1; l.Visible=true; t[i]={obj=l}
    end
    return t
end

local function updateCorners(lines, x, y, w, h, col)
    local cl=math.floor(math.min(w,h)*CFG.CornerLen)
    local th=CFG.BoxThick+0.5
    local segs={
        {Vector2.new(x,y),  Vector2.new(x+cl,y)},{Vector2.new(x,y),  Vector2.new(x,y+cl)},
        {Vector2.new(x+w,y),Vector2.new(x+w-cl,y)},{Vector2.new(x+w,y),Vector2.new(x+w,y+cl)},
        {Vector2.new(x,y+h),Vector2.new(x+cl,y+h)},{Vector2.new(x,y+h),Vector2.new(x,y+h-cl)},
        {Vector2.new(x+w,y+h),Vector2.new(x+w-cl,y+h)},{Vector2.new(x+w,y+h),Vector2.new(x+w,y+h-cl)},
    }
    for i,seg in ipairs(segs) do
        local l=lines[i]
        if l and l.obj then l.obj.Thickness=th; setLine(l,seg[1],seg[2],col,1) end
    end
end

local function hideCorners(lines) for _,l in ipairs(lines) do hide(l) end end
local function killCorners(lines) for _,l in ipairs(lines) do kill(l) end end

-- ── Skeleton ──────────────────────────────────────────────
local SK15={
    {"Head","UpperTorso"},{"UpperTorso","LowerTorso"},
    {"UpperTorso","LeftUpperArm"},{"LeftUpperArm","LeftLowerArm"},
    {"UpperTorso","RightUpperArm"},{"RightUpperArm","RightLowerArm"},
    {"LowerTorso","LeftUpperLeg"},{"LeftUpperLeg","LeftLowerLeg"},
    {"LowerTorso","RightUpperLeg"},{"RightUpperLeg","RightLowerLeg"},
}
local SK6={
    {"Head","Torso"},
    {"Torso","Left Arm"},{"Left Arm","Left Leg"},
    {"Torso","Right Arm"},{"Right Arm","Right Leg"},
}

local function skelType(char)
    if char:FindFirstChild("UpperTorso") then return "R15",SK15 end
    if char:FindFirstChild("Torso")      then return "R6",SK6   end
    return nil,nil
end

local function clearSkel(t)
    if t.skel then
        for _,l in ipairs(t.skel) do kill(l) end
        t.skel=nil; t.skelT=nil
    end
end

local function updateSkel(t, char, col)
    local stype,pairs_=skelType(char)
    if not stype then clearSkel(t); return end
    if t.skelT~=stype then clearSkel(t) end
    if not t.skel then
        t.skel={}; t.skelT=stype
        for i=1,#pairs_ do t.skel[i]=mkLine(col,1,0.75) end
    end
    for i,pair in ipairs(pairs_) do
        local a=char:FindFirstChild(pair[1]); local b=char:FindFirstChild(pair[2])
        if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
            local sa,oa=w2s(a.Position); local sb2,ob=w2s(b.Position)
            if oa and ob then setLine(t.skel[i],sa,sb2,col,0.75) else hide(t.skel[i]) end
        else hide(t.skel[i]) end
    end
end

-- ── Weapon lookup ─────────────────────────────────────────
local WCache={}; local W_TTL=1.2
local wCacheLastClean=0; local W_CLEAN_INT=30

local function cleanWCache()
    local now=tick()
    if now-wCacheLastClean<W_CLEAN_INT then return end
    wCacheLastClean=now
    local dead={}
    for name,entry in pairs(WCache) do
        if now-entry.t>W_TTL*10 then dead[#dead+1]=name end
    end
    for _,name in ipairs(dead) do WCache[name]=nil end
end

local function getWeapon(player)
    if not player or not player.Parent then return nil end
    local now=tick(); local c=WCache[player.Name]
    if c and now-c.t<W_TTL then return c.w end
    local w=nil
    local pf=RS:FindFirstChild("Players"); local pp=pf and pf:FindFirstChild(player.Name)
    if pp then
        local gv=pp:FindFirstChild("GameplayVariables")
        local hb=gv and gv:FindFirstChild("Hotbar")
        if hb then
            for _,v in pairs(hb:GetAttributes()) do
                if type(v)=="string" and v~="" then
                    if WeaponSet[v] then w=v; break end
                    if not w then w=v end
                end
            end
        end
        if not w then
            local inv=pp:FindFirstChild("Inventory")
            if inv then
                for _,item in ipairs(inv:GetChildren()) do
                    if WeaponSet[item.Name] then w=item.Name; break end
                end
            end
        end
    end
    WCache[player.Name]={w=w,t=now}; return w
end

-- ══════════════════════════════════════════════════════════
-- NPC cache (2×/сек)
-- ══════════════════════════════════════════════════════════
local NPCCache={}

local function updateNPCCache()
    local newCache={}
    local az=Workspace:FindFirstChild("AiZones")
    if not az then NPCCache=newCache; return end
    for _,zone in ipairs(az:GetChildren()) do
        for _,m in ipairs(zone:GetChildren()) do
            if not m:IsA("Model") then continue end
            local hum=m:FindFirstChildOfClass("Humanoid")
            local root=m:FindFirstChild("HumanoidRootPart")
            if not hum or not root or hum.Health<=0 then continue end
            newCache[m]={hrp=root,hum=hum,dist=distM(root.Position)}
        end
    end
    NPCCache=newCache
end

-- ══════════════════════════════════════════════════════════
-- Loot cache + watch
-- ══════════════════════════════════════════════════════════
local LootCache={}
local LootDraw={}            -- объявлен ДО watchContainer
local WatchedContainers={}
local AttrConns={}
local PromptConns={}
local lastWatchClean=0
local WATCH_CLEAN_INT=10

-- Weak-таблицы: GC сам уберёт мёртвые ключи
local OpenedContainers = setmetatable({}, {__mode = "k"})
local PlayerOpened     = setmetatable({}, {__mode = "k"})

-- ── killLootDraw: объявлен ПЕРВЫМ ─────────────────────────
-- v18 FIX: собираем dead-лист отдельно, не модифицируем при итерации
local function killLootDraw(obj)
    local d=LootDraw[obj]
    if not d then return end
    if d.circle then kill(d.circle) end
    if d.lbl    then kill(d.lbl)    end
    if d.line   then kill(d.line)   end
    LootDraw[obj]=nil
end

local function killLootDrawDead()
    local dead={}
    for obj in pairs(LootDraw) do
        if not LootCache[obj] then dead[#dead+1]=obj end
    end
    for _,obj in ipairs(dead) do killLootDraw(obj) end
end

-- ── purgeContainer ────────────────────────────────────────
local function purgeContainer(obj, markOpened)
    if not obj then return end
    if markOpened then OpenedContainers[obj] = true end
    PlayerOpened[obj] = nil
    LootCache[obj]    = nil
    killLootDraw(obj)
end

-- ── hookPrompt: ProximityPrompt / ClickDetector хук ──────
local function hookPrompt(c)
    if PromptConns[c] and #PromptConns[c] > 0 then return true end

    local connected = false

    local prompt = c:FindFirstChildWhichIsA("ProximityPrompt", true)
    if prompt then
        -- PromptTriggered: игрок завершил взаимодействие
        pcall(function()
            if not PromptConns[c] then PromptConns[c] = {} end
            local conn = prompt.PromptTriggered:Connect(function(_player)
                PlayerOpened[c] = true
                purgeContainer(c, true)
            end)
            table.insert(PromptConns[c], conn)
            connected = true
        end)
        -- PromptButtonHoldBegan: момент начала удержания = намерение открыть
        pcall(function()
            local conn = prompt.PromptButtonHoldBegan:Connect(function(_player)
                PlayerOpened[c] = true
                purgeContainer(c, true)
            end)
            table.insert(PromptConns[c], conn)
        end)
    end

    local cd = c:FindFirstChildWhichIsA("ClickDetector", true)
    if cd then
        pcall(function()
            if not PromptConns[c] then PromptConns[c] = {} end
            local conn = cd.MouseClick:Connect(function(_player)
                PlayerOpened[c] = true
                purgeContainer(c, true)
            end)
            table.insert(PromptConns[c], conn)
            connected = true
        end)
    end

    return connected
end

-- ── hookContainerAttrs: атрибуты + Inventory ─────────────
local function hookContainerAttrs(c)
    if WatchedContainers[c] then return end
    WatchedContainers[c] = true
    -- Метка времени: игнорируем ChildRemoved первые 2 секунды после хука
    -- (сервер чистит инвентарь при инициализации в этом окне)
    local hookedAt = tick()

    -- CanSpawnLoot: подписываемся всегда через AttributeChanged — атрибут
    -- может появиться позже при инициализации контейнера сервером
    pcall(function()
        local conn = c:GetAttributeChangedSignal("CanSpawnLoot"):Connect(function()
            if c:GetAttribute("CanSpawnLoot") == false then
                purgeContainer(c, true)
            end
        end)
        table.insert(AttrConns, conn)
    end)

    -- IsOpened: подписываемся параллельно — не взаимоисключающе
    pcall(function()
        local conn = c:GetAttributeChangedSignal("IsOpened"):Connect(function()
            if c:GetAttribute("IsOpened") == true then
                purgeContainer(c, true)
            end
        end)
        table.insert(AttrConns, conn)
    end)

    -- Inventory.ChildAdded: сервер загружает лут в инвентарь при открытии —
    -- первый ChildAdded после окна инициализации = контейнер открыт игроком.
    -- ChildRemoved: игрок взял предмет = тоже открыт.
    -- Оба срабатывают при любом взаимодействии, в том числе "просто посмотрел".
    local inv = c:FindFirstChild("Inventory")
    if inv then
        local function onInvChanged()
            if tick() - hookedAt < 2 then return end
            purgeContainer(c, true)
        end
        local connAdd = inv.ChildAdded:Connect(onInvChanged)
        local connRem = inv.ChildRemoved:Connect(onInvChanged)
        table.insert(AttrConns, connAdd)
        table.insert(AttrConns, connRem)
    end
end

-- ── watchContainer: единая точка входа ───────────────────
local function watchContainer(c)
    hookContainerAttrs(c)
    hookPrompt(c)
end

-- FIX v20: мгновенное исчезновение ESP трупа при разборе инвентаря
-- Вызывается только для трупов из DroppedItems, отдельно от hookContainerAttrs
local WatchedCorpses = {}
local function watchCorpseInv(corpse)
    if WatchedCorpses[corpse] then return end
    WatchedCorpses[corpse] = true
    local inv = corpse:FindFirstChild("Inventory")
    if not inv then return end
    local conn = inv.ChildRemoved:Connect(function()
        if not CFG.RemoveWhenOpened then return end
        -- Если инвентарь стал пустым — убираем ESP немедленно
        if #inv:GetChildren() == 0 then
            purgeContainer(corpse, true)
        end
    end)
    table.insert(AttrConns, conn)
end

local function cleanWatchedContainers()
    local now=tick()
    if now-lastWatchClean<WATCH_CLEAN_INT then return end
    lastWatchClean=now
    local dead={}
    for c in pairs(WatchedContainers) do
        if not c or not c.Parent then dead[#dead+1]=c end
    end
    for _,c in ipairs(dead) do
        WatchedContainers[c]  = nil
        OpenedContainers[c]   = nil
        PlayerOpened[c]       = nil
        LootCache[c]          = nil
        killLootDraw(c)
        if PromptConns[c] then
            for _, conn in ipairs(PromptConns[c]) do
                pcall(function() conn:Disconnect() end)
            end
            PromptConns[c] = nil
        end
    end
end

-- ── updateLootCache ───────────────────────────────────────
-- FIX v22: добавлены дополнительные папки Workspace для поиска контейнеров.
-- По вики Project Delta контейнеры могут лежать в:
--   Workspace.Containers  (основная папка)
--   Workspace.Map / Workspace.World / Workspace.Level (вложенные в карту)
-- Также сканируем Workspace рекурсивно по атрибуту CanSpawnLoot.

local CONTAINER_SCAN_ROOTS = {
    "Containers", "Map", "World", "Level", "Props", "Loot", "Objects", "Interactables",
}

-- Быстрая проверка: является ли объект лутабельным контейнером игры
local function isLootContainer(obj)
    if not obj:IsA("Model") and not obj:IsA("BasePart") then return false end
    -- Прямой атрибут от сервера
    local csl = obj:GetAttribute("CanSpawnLoot")
    if csl ~= nil then return true end
    -- Имя совпадает с известными контейнерами Project Delta
    local lo = obj.Name:lower()
    local KNOWN = {
        "military box","military crate","med bag","medical bag","satchel bag","kgb satchel",
        "sports bag","shipping crate","abpopa box","abpopa crate","grenade crate",
        "filing cabinet","cash register","fridge","safe","toolbox",
        "modification station","modification bench","hidden cache",
    }
    for _,k in ipairs(KNOWN) do
        if lo:find(k,1,true) then return true end
    end
    -- Fallback: есть Inventory — значит лутабельный
    if obj:FindFirstChild("Inventory") then return true end
    return false
end

local function scanContainerFolder(folder, newCache, maxD)
    if not folder then return end
    for _,c in ipairs(folder:GetChildren()) do
        if OpenedContainers[c] then continue end
        if not isLootContainer(c) then
            -- Проверяем вложенные папки на один уровень
            if c:IsA("Folder") or c:IsA("Model") then
                scanContainerFolder(c, newCache, maxD)
            end
            continue
        end

        pcall(watchContainer, c)

        if CFG.RemoveWhenOpened then
            local csl = c:GetAttribute("CanSpawnLoot")
            local iop = c:GetAttribute("IsOpened")
            if csl == false then
                OpenedContainers[c] = true; killLootDraw(c); continue
            end
            if iop == true then
                OpenedContainers[c] = true; killLootDraw(c); continue
            end
        end

        local pos=getPos(c); if not pos then continue end
        local d=distM(pos); if d>maxD then continue end
        local cname=cleanName(c:GetAttribute("DisplayName"), c.Name)
        local cat=containerCategory(cname)

        if cat=="military" and not CFG.ShowMilitary then continue end
        if cat=="medical"  and not CFG.ShowMedical  then continue end
        if cat=="hidden"   and not CFG.ShowHidden   then continue end
        if cat=="other"    and not CFG.ShowOther    then continue end

        local col=CAT_COLOR[cat]
        newCache[c]={pos=pos, col=col, ltype="container", cat=cat, dist=d, distStr=d.."st"}
    end
end

local function updateLootCache()
    local newCache={}
    local maxD=CFG.LootMaxDist

    if CFG.ShowContainers then
        -- Сканируем все известные корневые папки
        for _,rootName in ipairs(CONTAINER_SCAN_ROOTS) do
            local folder = Workspace:FindFirstChild(rootName)
            scanContainerFolder(folder, newCache, maxD)
        end
        -- Также прямая папка Containers (главная)
        local mainRoot = Workspace:FindFirstChild("Containers")
        if mainRoot then
            scanContainerFolder(mainRoot, newCache, maxD)
        end
    end

    -- DroppedItems (трупы и дропы)
    local droots=Workspace:FindFirstChild("DroppedItems")
    if droots then
        for _,dr in ipairs(droots:GetChildren()) do
            if OpenedContainers[dr] then continue end

            local pos=getPos(dr); if not pos then continue end
            local dm=distM(pos); if dm>maxD then continue end
            local name=cleanName(dr:GetAttribute("DisplayName"),dr.Name)
            local isCorpse=dr:FindFirstChildOfClass("Humanoid")~=nil
            local inv=dr:FindFirstChild("Inventory")
            local cnt=inv and #inv:GetChildren() or 0

            if isCorpse then
                if not CFG.ShowCorpses then continue end
                -- watchContainer на труп — хукаем prompt и атрибуты
                pcall(watchContainer, dr)
                -- FIX v20: мгновенное исчезновение при пустом инвентаре
                pcall(watchCorpseInv, dr)
                if CFG.RemoveWhenOpened
                   and dr:GetAttribute("CanSpawnLoot") == false then
                    OpenedContainers[dr] = true
                    killLootDraw(dr)
                    continue
                end
                newCache[dr]={pos=pos,col=CFG.ColCorpse,ltype="corpse",dist=dm,distStr=dm.."st",
                              label=name.." "..cnt.."шт"}
            else
                if not CFG.ShowDrops then continue end
                local v=price(name)
                if CFG.MinValue>0 and v<CFG.MinValue then continue end
                newCache[dr]={pos=pos,col=CFG.ColDrop,ltype="drop",dist=dm,distStr=dm.."st",
                              label=name}
            end
        end
    end

    -- ExitLocations
    local no=Workspace:FindFirstChild("NoCollision")
    local ex=no and no:FindFirstChild("ExitLocations")
    if ex and CFG.ShowExits then
        for _,e in ipairs(ex:GetChildren()) do
            local pos=getPos(e); if not pos then continue end
            local dm=distM(pos); if dm>maxD then continue end
            newCache[e]={pos=pos,col=CFG.ColExit,ltype="exit",dist=dm,distStr=dm.."st",label="EXIT"}
        end
    end

    -- QuestItems
    local qroot=Workspace:FindFirstChild("QuestItems")
    if qroot and CFG.ShowQuests then
        for _,q in ipairs(qroot:GetChildren()) do
            if q:GetAttribute("Hidden")==true then continue end
            local pos=getPos(q); if not pos then continue end
            local dm=distM(pos); if dm>maxD then continue end
            local qname=cleanName(q:GetAttribute("DisplayName"),q.Name)
            newCache[q]={pos=pos,col=CFG.ColQuest,ltype="quest",dist=dm,distStr=dm.."st",label=qname}
        end
    end

    LootCache=newCache
    cleanWatchedContainers()
end

-- ══════════════════════════════════════════════════════════
-- Loot drawing v18
-- Контейнеры: только круг (outline) + дистанция того же цвета
-- Прочее: круг filled + короткий label
-- ══════════════════════════════════════════════════════════
local _sortBuf={}
local _sortN=0

local function lootAlpha(dist, maxDist)
    local t=math.clamp(dist/math.max(maxDist,1),0,1)
    local fs=math.clamp(CFG.LootFadeStart,0,0.99)
    local denom=math.max(1-fs,0.01)
    local fadeT=math.clamp((t-fs)/denom,0,1)
    local alpha=1-fadeT*fadeT
    local sz=math.floor(CFG.LootTextNear+(CFG.LootTextFar-CFG.LootTextNear)*t+0.5)
    return alpha, sz
end

local function drawLootLayer()
    if not Cam then return end

    -- v18 FIX: dead-лист отдельно, не модифицируем LootDraw при итерации
    killLootDrawDead()

    -- Собираем буфер
    _sortN=0
    for obj,data in pairs(LootCache) do
        _sortN=_sortN+1
        _sortBuf[_sortN]={obj=obj,data=data}
    end
    for i=_sortN+1,#_sortBuf do _sortBuf[i]=nil end

    if _sortN>1 then
        local sl=table.move(_sortBuf,1,_sortN,1,{})
        table.sort(sl,function(a,b) return (a.data.dist or 0)>(b.data.dist or 0) end)
        table.move(sl,1,_sortN,1,_sortBuf)
    end

    local maxV=CFG.MaxLootVisible
    local startIdx=_sortN>maxV and (_sortN-maxV+1) or 1
    local maxD=CFG.LootMaxDist

    for idx=1,_sortN do
        local entry=_sortBuf[idx]; if not entry then continue end
        local obj=entry.obj; local data=entry.data

        if idx<startIdx then
            local dd=LootDraw[obj]
            if dd then hide(dd.circle); hide(dd.lbl); if dd.line then hide(dd.line) end end
            continue
        end

        local sp,on=w2s(data.pos+Vector3.new(0,1.4,0))
        if not on then
            local dd=LootDraw[obj]
            if dd then hide(dd.circle); hide(dd.lbl); if dd.line then hide(dd.line) end end
            continue
        end

        local dist=data.dist or 0
        local alpha,textSz=lootAlpha(dist,maxD)
        local col=data.col
        local isContainer=data.ltype=="container"

        if not LootDraw[obj] then
            -- Контейнер: outline-круг (не filled)
            -- Прочее: filled-круг
            local circ=mkCircle(col, CFG.LootDotRadius, not isContainer, 1-alpha*0.15)
            LootDraw[obj]={
                circle=circ,
                lbl=mkText("",col,sp,textSz,alpha),
                line=nil,
            }
        end
        local dd=LootDraw[obj]

        -- Радиус кружка: чуть больше для контейнеров
        local rad = isContainer and (CFG.LootDotRadius+1) or CFG.LootDotRadius
        setCircle(dd.circle, sp, col, rad, 1-(alpha*0.1))

        -- Дистанция под кружком, того же цвета
        local distLabel = data.distStr or (dist.."m")
        setT(dd.lbl, distLabel, col, Vector2.new(sp.X, sp.Y+rad+3), textSz, alpha)

        -- Линия к ценному луту (только если включена и не контейнер)
        if CFG.ShowLootLines and not isContainer then
            if not dd.line then dd.line=mkLine(col,1,0.4) end
            local sb=getScreenBottom()
            setLine(dd.line, sb, sp, col, math.clamp(0.25+(1-alpha)*0.35,0.25,0.6))
        elseif dd.line then
            hide(dd.line)
        end
    end
end

-- ══════════════════════════════════════════════════════════
-- Chams
-- ══════════════════════════════════════════════════════════
local ChamObjs={}

local function ensureChams(char,col,outCol)
    if not char or not char.Parent then return end
    if ChamObjs[char] then
        ChamObjs[char].FillColor=col; ChamObjs[char].OutlineColor=outCol; return
    end
    local h=Instance.new("Highlight")
    h.FillColor=col; h.OutlineColor=outCol
    h.FillTransparency=0.5; h.OutlineTransparency=0
    h.DepthMode=Enum.HighlightDepthMode[CFG.ChamsDepthMode] or Enum.HighlightDepthMode.AlwaysOnTop
    h.Adornee=char; h.Parent=char; ChamObjs[char]=h
end

local function removeChams(char)
    if ChamObjs[char] then pcall(function() ChamObjs[char]:Destroy() end); ChamObjs[char]=nil end
end

local function cleanChams()
    for char,h in pairs(ChamObjs) do
        if not char.Parent or not h.Parent then
            pcall(function() h:Destroy() end); ChamObjs[char]=nil
        end
    end
end

-- ══════════════════════════════════════════════════════════
-- Hitmarker
-- ══════════════════════════════════════════════════════════
local HM_LINES={}; local HM_POOL={}

local function getHMLines()
    if #HM_POOL>0 then
        local sl=HM_POOL[#HM_POOL]; HM_POOL[#HM_POOL]=nil; return sl
    end
    local lines={}
    for i=1,4 do
        local l=D.new("Line"); l.Color=CFG.ColHitmarker; l.Thickness=2; l.Visible=false; lines[i]=l
    end
    return lines
end

local function spawnHitmarker()
    if not Cam then return end
    local vp=Cam.ViewportSize; local cx=vp.X*0.5; local cy=vp.Y*0.5; local s=CFG.HitmarkerSize
    local lines=getHMLines(); local gap=3
    local offsets={
        {Vector2.new(cx,cy-gap),Vector2.new(cx,cy-s)},
        {Vector2.new(cx,cy+gap),Vector2.new(cx,cy+s)},
        {Vector2.new(cx-gap,cy),Vector2.new(cx-s,cy)},
        {Vector2.new(cx+gap,cy),Vector2.new(cx+s,cy)},
    }
    for i,l in ipairs(lines) do
        l.Color=CFG.ColHitmarker; l.From=offsets[i][1]; l.To=offsets[i][2]
        l.Transparency=1; l.Visible=true
    end
    table.insert(HM_LINES,{lines=lines,expireAt=tick()+CFG.HitmarkerTime})
end

local function updateHitmarkers()
    local now=tick(); local i=1
    while i<=#HM_LINES do
        local entry=HM_LINES[i]; local rem=entry.expireAt-now
        if rem<=0 then
            for _,l in ipairs(entry.lines) do l.Visible=false end
            HM_POOL[#HM_POOL+1]=entry.lines; table.remove(HM_LINES,i)
        else
            local alpha=math.clamp(rem/CFG.HitmarkerTime,0,1)
            for _,l in ipairs(entry.lines) do l.Transparency=alpha end
            i=i+1
        end
    end
end

local HitSound=nil

local function ensureHitsound()
    if HitSound and HitSound.Parent then return end
    pcall(function()
        local s=Instance.new("Sound"); s.SoundId="rbxassetid://264486467"
        s.Volume=CFG.HitsoundVol; s.RollOffMaxDistance=0; s.Parent=LP.PlayerGui; HitSound=s
    end)
end

local function playHitsound()
    if not CFG.ShowHitsound then return end
    ensureHitsound()
    if HitSound then HitSound.Volume=CFG.HitsoundVol; pcall(function() HitSound:Play() end) end
end

local hitConn=nil

local function connectHitEvent()
    if hitConn then return end
    local function tryConnect()
        local remotes=RS:FindFirstChild("Events") or RS:FindFirstChild("Remotes") or RS
        for _,name in ipairs({"HitEvent","DamageEvent","Hit","OnHit","HitConfirm"}) do
            local ev=remotes:FindFirstChild(name)
            if ev and ev:IsA("RemoteEvent") then
                hitConn=ev.OnClientEvent:Connect(function()
                    if CFG.ShowHitmarker then spawnHitmarker() end; playHitsound()
                end)
                return true
            end
        end
        return false
    end
    if not tryConnect() then hitConn=RunService.Heartbeat:Connect(function() end) end
end

-- ══════════════════════════════════════════════════════════
-- Look Line
-- ══════════════════════════════════════════════════════════
local LookLines={}

local function updateLookLine(char)
    if not CFG.ShowLookLine then
        if LookLines[char] then kill(LookLines[char]); LookLines[char]=nil end; return
    end
    local head=char:FindFirstChild("Head"); if not head then return end
    local startPos=head.Position
    local endPos=startPos+head.CFrame.LookVector*CFG.LookLineLen
    local sp,on=w2s(startPos); local ep,on2=w2s(endPos)
    if not on or not on2 then if LookLines[char] then hide(LookLines[char]) end; return end
    if not LookLines[char] then LookLines[char]=mkLine(CFG.ColLookLine,2,0.6) end
    setLine(LookLines[char],sp,ep,CFG.ColLookLine,0.6)
end

local function cleanLookLines()
    for char,l in pairs(LookLines) do
        if not char.Parent then kill(l); LookLines[char]=nil end
    end
end

-- ══════════════════════════════════════════════════════════
-- Char tracking
-- ══════════════════════════════════════════════════════════
local Tracked={}; local Running=false

local function killEntry(o)
    local d=Tracked[o]; if not d then return end
    kill(d.lbl); kill(d.lbl2); kill(d.lbl3)
    kill(d.box); kill(d.shadow); kill(d.line)
    kill(d.hpBg); kill(d.hpFill); kill(d.hpOut)
    if d.corners then killCorners(d.corners) end
    clearSkel(d)
    if d.char then
        if LookLines[d.char] then kill(LookLines[d.char]); LookLines[d.char]=nil end
        removeChams(d.char)
    end
    Tracked[o]=nil
end

local function hideChar(key)
    local t=Tracked[key]; if not t then return end
    hide(t.lbl); hide(t.lbl2); hide(t.lbl3)
    hide(t.box); hide(t.shadow); hide(t.line)
    hide(t.hpBg); hide(t.hpFill); hide(t.hpOut)
    if t.corners then hideCorners(t.corners) end
    if t.skel then for _,l in ipairs(t.skel) do hide(l) end end
end

-- v23: NO anti-flicker fade. Персонаж спереди камеры и в дистанции → box виден.
-- Сзади камеры → hideChar. Никаких _offFrames, никакого мигания.
local function updateCharESP(key, char, hum, dist, isPlayer, sb)
    local box=getScreenBox(char)

    if not box then
        -- Персонаж сзади камеры или HRP/Head недоступны — скрываем немедленно
        hideChar(key)
        return
    end

    local col=isPlayer and CFG.ColPlayer or CFG.ColNPC
    local name=cleanName(nil, isPlayer and key.Name or char.Name)
    local weaponStr=""
    if isPlayer and CFG.ShowWeapon then
        local w=getWeapon(key); if w and w~="" then weaponStr=w end
    end
    local distStr=dist.."st"  -- v23: studs
    local cx=box.x+box.w*0.5
    local lblPos=Vector2.new(cx,box.y-16)
    local wpnPos=Vector2.new(cx,box.y-2)
    local distPos=Vector2.new(cx,box.y+box.h+4)

    if not Tracked[key] then
        Tracked[key]={
            lbl=mkText(name,col,lblPos),
            lbl2=mkText(weaponStr,CFG.ColWeaponText,wpnPos),
            lbl3=mkText(distStr,CFG.ColDistText,distPos),
            type=isPlayer and "player" or "npc", char=char,
        }
    end
    local t=Tracked[key]; t.char=char

    if CFG.ShowName     then setT(t.lbl,name,col,lblPos)         else hide(t.lbl)  end
    if weaponStr~=""    then setT(t.lbl2,weaponStr,CFG.ColWeaponText,wpnPos) else hide(t.lbl2) end
    if CFG.ShowDistance then setT(t.lbl3,distStr,CFG.ColDistText,distPos)   else hide(t.lbl3) end

    if CFG.ShowBoxes then
        local pad=1
        if CFG.ShowBoxShadow then
            if not t.shadow then t.shadow=mkSquare(Color3.new(0,0,0),false,CFG.BoxThick+2,0.5) end
            setBox(t.shadow,box.x-pad-2,box.y-pad-2,box.w+(pad+2)*2,box.h+(pad+2)*2,Color3.new(0,0,0))
        elseif t.shadow then kill(t.shadow); t.shadow=nil end
        if CFG.CornerBox then
            if not t.corners then t.corners=mkCornerLines(col) end
            updateCorners(t.corners,box.x-pad,box.y-pad,box.w+pad*2,box.h+pad*2,col)
            if t.box then kill(t.box); t.box=nil end
        else
            if t.corners then killCorners(t.corners); t.corners=nil end
            if not t.box then t.box=mkSquare(col,false,CFG.BoxThick) end
            setBox(t.box,box.x-pad,box.y-pad,box.w+pad*2,box.h+pad*2,col)
        end
    else
        kill(t.box); t.box=nil; kill(t.shadow); t.shadow=nil
        if t.corners then killCorners(t.corners); t.corners=nil end
    end

    local doLine=(isPlayer and CFG.ShowLines) or (not isPlayer and CFG.ShowLinesNPC)
    if doLine then
        local maxD=isPlayer and CFG.MaxDistPlayer or CFG.MaxDistNPC
        local lt=0.3+math.clamp(dist/maxD,0,1)*0.5
        if not t.line then t.line=mkLine(col,1,lt) end
        setLine(t.line,sb,box.bot,col,lt)
    elseif t.line then kill(t.line); t.line=nil end

    if CFG.ShowHP and hum then
        local maxHP=math.max(hum.MaxHealth,1)
        local ratio=math.clamp(hum.Health/maxHP,0,1)
        local bx=box.x-CFG.HPBarW-3; local bw=CFG.HPBarW
        if not t.hpOut  then t.hpOut =mkSquare(Color3.new(0,0,0),true,1) end
        setBox(t.hpOut,bx-1,box.y-1,bw+2,box.h+2,Color3.new(0,0,0))
        if not t.hpBg   then t.hpBg  =mkSquare(Color3.fromRGB(25,25,25),true,1,0.65) end
        setBox(t.hpBg,bx,box.y,bw,box.h,Color3.fromRGB(25,25,25))
        if ratio>0.01 then
            local fh=box.h*ratio; local fy=box.y+box.h-fh
            local r_=ratio>0.5 and math.floor(255*(1-ratio)*2) or 255
            local g_=ratio>0.5 and 210 or math.floor(210*ratio*2)
            local fc=Color3.fromRGB(r_,g_,20)
            if not t.hpFill then t.hpFill=mkSquare(fc,true) end
            setBox(t.hpFill,bx,fy,bw,fh,fc)
        elseif t.hpFill then hide(t.hpFill) end
    else
        kill(t.hpOut); t.hpOut=nil; kill(t.hpBg); t.hpBg=nil; kill(t.hpFill); t.hpFill=nil
    end

    if CFG.ShowSkeleton then updateSkel(t,char,CFG.ColSkeleton or col) else clearSkel(t) end
    updateLookLine(char)
    if CFG.ShowChams then
        ensureChams(char, isPlayer and CFG.ChamsPlayerCol or CFG.ChamsNPCCol, CFG.ChamsOutlineCol)
    else removeChams(char) end
end

-- ══════════════════════════════════════════════════════════
-- Scanners
-- ══════════════════════════════════════════════════════════
local function scanPlayers(sb)
    if not CFG.ShowPlayers then
        for _,p in ipairs(Players:GetPlayers()) do
            if p~=LP then killEntry(p); local c=p.Character; if c then removeChams(c) end end
        end
        return
    end
    for _,p in ipairs(Players:GetPlayers()) do
        if p==LP then continue end
        local char=p.Character
        local hrp=char and char:FindFirstChild("HumanoidRootPart")
        local hum=char and char:FindFirstChildOfClass("Humanoid")
        if not hrp or not hum or hum.Health<=0 then killEntry(p); continue end
        local d=distM(hrp.Position)
        -- FIX v22: killEntry вместо hideChar — иначе бокс оставался на экране
        -- как "призрак" при выходе игрока за пределы дальности
        if d>CFG.MaxDistPlayer then killEntry(p); continue end
        updateCharESP(p,char,hum,d,true,sb)
    end
    for o,t in pairs(Tracked) do
        if t.type=="player" then
            if not o.Parent or not o.Character or not o.Character:FindFirstChild("HumanoidRootPart") then
                killEntry(o)
            end
        end
    end
end

local function scanNPCs(sb)
    if not CFG.ShowNPCs then
        for o,t in pairs(Tracked) do
            if t.type=="npc" then if t.char then removeChams(t.char) end; killEntry(o) end
        end
        return
    end
    local seen={}
    for m,data in pairs(NPCCache) do
        seen[m]=true
        -- FIX v22: killEntry вместо hideChar — убираем "призрачные" боксы NPC
        if data.dist>CFG.MaxDistNPC then killEntry(m); continue end
        updateCharESP(m,m,data.hum,data.dist,false,sb)
    end
    for o,t in pairs(Tracked) do
        if t.type=="npc" and not seen[o] then killEntry(o) end
    end
end

-- ══════════════════════════════════════════════════════════
-- Radar
-- ══════════════════════════════════════════════════════════
local RadObjs={}; local Blips={}; local BlipN=0

local function getBlip()
    for i=1,BlipN do if not Blips[i].used then Blips[i].used=true; return Blips[i].obj end end
    local dot
    if CIRCLE_OK then dot=D.new("Circle"); dot.Filled=true; dot.NumSides=8
    else dot=D.new("Square"); dot.Filled=true end
    dot.Transparency=0.75; dot.Visible=false
    BlipN=BlipN+1; Blips[BlipN]={obj=dot,used=true}; return dot
end

local function resetBlips()
    for i=1,BlipN do Blips[i].obj.Visible=false; Blips[i].used=false end
end

local function ensureRadarObjs(center,r)
    if not RadObjs.bg then
        RadObjs.bg=D.new("Circle"); RadObjs.bg.Filled=true; RadObjs.bg.NumSides=64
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
    RadObjs.north.Position=Vector2.new(center.X,center.Y-r+11)
end

local function destroyRadarObjs()
    for k,v in pairs(RadObjs) do
        if v and v.Destroy then pcall(function() v:Destroy() end) end; RadObjs[k]=nil
    end
end

local function drawRadar()
    if not CFG.RadarOn then destroyRadarObjs(); resetBlips(); return end
    if not Cam then return end
    local vp=Cam.ViewportSize; local r=CFG.RadarSize*0.5
    local cx,cy
    if     CFG.RadarPos=="TopLeft"     then cx,cy=r+14,r+14
    elseif CFG.RadarPos=="BottomRight" then cx,cy=vp.X-r-14,vp.Y-r-14
    else                                    cx,cy=vp.X-r-14,r+14 end
    local center=Vector2.new(cx,cy)
    ensureRadarObjs(center,r); resetBlips()
    local hrp=getHRP(); if not hrp then return end
    -- v23: RadarRange в studs (нет деления на 0.28)
    local origin=hrp.Position; local scale=r/CFG.RadarRange

    local function plot(wpos,col,dotR,fade)
        local delta=wpos-origin
        if delta.Magnitude>CFG.RadarRange then return end
        local dp=center+Vector2.new(delta.X*scale,-delta.Z*scale)
        local off=(dp-center).Magnitude; if off>r then return end
        local edgeFade=fade and (1-math.clamp(off/r,0.6,1))/0.4 or 1
        local dot=getBlip()
        dot.Color=col; dot.Transparency=math.clamp(0.6+(1-edgeFade)*0.3,0.6,0.9)
        dot.Position=dp
        if CIRCLE_OK then dot.Radius=(dotR or 3) else dot.Size=Vector2.new((dotR or 3)*2,(dotR or 3)*2) end
        dot.Visible=true
    end

    if CFG.ShowPlayers then
        for _,p in ipairs(Players:GetPlayers()) do
            if p~=LP then
                local c2=p.Character; local rr=c2 and c2:FindFirstChild("HumanoidRootPart")
                if rr then plot(rr.Position,CFG.ColPlayer,4,true) end
            end
        end
    end
    if CFG.ShowNPCs then
        for _,data in pairs(NPCCache) do plot(data.hrp.Position,CFG.ColNPC,3,true) end
    end
    if CFG.ShowContainers then
        for _,data in pairs(LootCache) do
            if data.ltype=="container" then plot(data.pos,data.col,4,true) end
        end
    end
    if CFG.ShowExits then
        for _,data in pairs(LootCache) do
            if data.ltype=="exit" then plot(data.pos,CFG.ColExit,5,false) end
        end
    end
end

-- ══════════════════════════════════════════════════════════
-- Lighting / No Grass
-- ══════════════════════════════════════════════════════════
local origL={
    Brightness=Lighting.Brightness, FogEnd=Lighting.FogEnd,
    FogStart=Lighting.FogStart, ClockTime=Lighting.ClockTime, Ambient=Lighting.Ambient,
}

local function applyLighting()
    if CFG.Fullbright then
        Lighting.Brightness=3; Lighting.ClockTime=12; Lighting.Ambient=Color3.fromRGB(180,180,180)
    elseif CFG.NightMode then
        Lighting.Brightness=0; Lighting.ClockTime=0; Lighting.Ambient=Color3.fromRGB(15,15,30)
    else
        Lighting.Brightness=origL.Brightness; Lighting.ClockTime=origL.ClockTime; Lighting.Ambient=origL.Ambient
    end
    Lighting.FogEnd=CFG.NoFog and 1e6 or origL.FogEnd
    Lighting.FogStart=CFG.NoFog and 1e6 or origL.FogStart
end

local origGrassOn=nil

local function applyNoGrass()
    local terrain=Workspace:FindFirstChildOfClass("Terrain"); if not terrain then return end
    if origGrassOn==nil then origGrassOn=terrain.Decoration end
    terrain.Decoration=not CFG.NoGrass
end

-- ══════════════════════════════════════════════════════════
-- Inventory Viewer
-- ══════════════════════════════════════════════════════════
local InvGui=nil

local function showInventory(player)
    if InvGui and InvGui.Parent then InvGui:Destroy(); InvGui=nil end
    if not player then return end
    local pf=RS:FindFirstChild("Players"); local pp=pf and pf:FindFirstChild(player.Name)
    local inv=pp and pp:FindFirstChild("Inventory")
    local sg=Instance.new("ScreenGui"); sg.Name="OllieInvViewer"
    sg.ResetOnSpawn=false; sg.IgnoreGuiInset=true
    sg.ZIndexBehavior=Enum.ZIndexBehavior.Sibling; sg.Parent=LP.PlayerGui
    local frame=Instance.new("Frame"); frame.Size=UDim2.new(0,300,0,400)
    frame.Position=UDim2.new(0.5,-150,0.5,-200); frame.BackgroundColor3=Color3.fromRGB(20,20,25)
    frame.BorderSizePixel=0; frame.Parent=sg
    local title=Instance.new("TextLabel"); title.Size=UDim2.new(1,0,0,36)
    title.Text="  "..player.Name; title.TextColor3=Color3.fromRGB(100,220,255)
    title.BackgroundColor3=Color3.fromRGB(12,12,16); title.BorderSizePixel=0
    title.Font=Enum.Font.GothamBold; title.TextSize=15; title.Parent=frame
    local closeBtn=Instance.new("TextButton"); closeBtn.Size=UDim2.new(0,30,0,30)
    closeBtn.Position=UDim2.new(1,-33,0,3); closeBtn.Text="✕"
    closeBtn.TextColor3=Color3.fromRGB(255,80,80); closeBtn.BackgroundColor3=Color3.fromRGB(12,12,16)
    closeBtn.BorderSizePixel=0; closeBtn.Font=Enum.Font.GothamBold; closeBtn.TextSize=16
    closeBtn.Parent=frame
    closeBtn.MouseButton1Click:Connect(function() sg:Destroy(); InvGui=nil end)
    local scroll=Instance.new("ScrollingFrame"); scroll.Size=UDim2.new(1,-8,1,-44)
    scroll.Position=UDim2.new(0,4,0,40); scroll.BackgroundTransparency=1
    scroll.BorderSizePixel=0; scroll.ScrollBarThickness=4; scroll.Parent=frame
    local layout=Instance.new("UIListLayout"); layout.SortOrder=Enum.SortOrder.LayoutOrder
    layout.Padding=UDim.new(0,2); layout.Parent=scroll
    local items={}
    if inv then
        for _,item in ipairs(inv:GetChildren()) do
            items[#items+1]={name=item.Name,price=price(item.Name)}
        end
        table.sort(items,function(a,b) return a.price>b.price end)
    end
    if #items==0 then
        local empty=Instance.new("TextLabel"); empty.Size=UDim2.new(1,0,0,30)
        empty.Text="Инвентарь пуст"; empty.TextColor3=Color3.fromRGB(120,120,120)
        empty.BackgroundTransparency=1; empty.Font=Enum.Font.Gotham
        empty.TextSize=13; empty.Parent=scroll
    else
        for i,item in ipairs(items) do
            local row=Instance.new("Frame"); row.Size=UDim2.new(1,0,0,26)
            row.BackgroundColor3=i%2==0 and Color3.fromRGB(18,18,24) or Color3.fromRGB(24,24,32)
            row.BorderSizePixel=0; row.LayoutOrder=i; row.Parent=scroll
            local nm=Instance.new("TextLabel"); nm.Size=UDim2.new(0.65,0,1,0)
            nm.Text="  "..item.name; nm.TextColor3=Color3.fromRGB(220,215,200)
            nm.BackgroundTransparency=1; nm.Font=Enum.Font.Gotham; nm.TextSize=12
            nm.TextXAlignment=Enum.TextXAlignment.Left; nm.Parent=row
            local pr=Instance.new("TextLabel"); pr.Size=UDim2.new(0.35,-4,1,0)
            pr.Position=UDim2.new(0.65,0,0,0)
            pr.Text=item.price>0 and (tostring(item.price).." P") or "—"
            pr.TextColor3=item.price>0 and Color3.fromRGB(255,210,60) or Color3.fromRGB(100,100,100)
            pr.BackgroundTransparency=1; pr.Font=Enum.Font.GothamBold; pr.TextSize=12
            pr.TextXAlignment=Enum.TextXAlignment.Right; pr.Parent=row
        end
    end
    scroll.CanvasSize=UDim2.new(0,0,0,math.max(#items*28,10)); InvGui=sg
end

-- ══════════════════════════════════════════════════════════
-- Aimbot
-- ══════════════════════════════════════════════════════════
local aimTarget=nil; local aimLockUntil=0; local fovObj=nil; local prevTargetHP=nil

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
    local ok,vel=pcall(function() return part.AssemblyLinearVelocity end)
    if ok and vel then return part.Position+vel*CFG.AimPredictMult end
    return part.Position
end

local function findTarget()
    if not Cam then return nil end
    local vp=Cam.ViewportSize; local sc=Vector2.new(vp.X*.5,vp.Y*.5)
    local best,bd=nil,math.huge
    local function check(char,hum)
        if not hum or hum.Health<=0 then return end
        local part=getAimPart(char); if not part then return end
        local sp,on=w2s(getPredictedPos(part)); if not on then return end
        local d=(sp-sc).Magnitude
        if d<CFG.AimFOV and d<bd then best,bd=part,d end
    end
    if CFG.AimPlayers then
        for _,p in ipairs(Players:GetPlayers()) do
            if p==LP then continue end
            local char=p.Character
            if char then check(char,char:FindFirstChildOfClass("Humanoid")) end
        end
    end
    if CFG.AimNPCs then
        for m,data in pairs(NPCCache) do check(m,data.hum) end
    end
    return best
end

local function updateAim()
    updateFOV()
    if not CFG.AimOn or not Cam then aimTarget=nil; prevTargetHP=nil; return end
    local now=tick()
    local pressed=UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
    if pressed then
        if not aimTarget or not aimTarget.Parent then
            aimTarget=findTarget(); aimLockUntil=aimTarget and (now+CFG.AimLockDuration) or 0; prevTargetHP=nil
        end
        if aimTarget then
            local hum=aimTarget.Parent and aimTarget.Parent:FindFirstChildOfClass("Humanoid")
            if hum then
                local hp=hum.Health
                if prevTargetHP and hp<prevTargetHP then
                    if CFG.ShowHitmarker then spawnHitmarker() end; playHitsound()
                end
                prevTargetHP=hp
            end
            local targetPos=getPredictedPos(aimTarget)
            local dir=(targetPos-Cam.CFrame.Position).Unit
            local rawSpeed=CFG.AimSpeed/math.max(CFG.AimSmoothing*0.1,0.01)
            local t_=smoothStep(rawSpeed)
            local nl=Cam.CFrame.LookVector:Lerp(dir,t_)
            Cam.CFrame=CFrame.lookAt(Cam.CFrame.Position,Cam.CFrame.Position+nl)
            aimLockUntil=now+CFG.AimLockDuration
        end
    else
        if now>aimLockUntil then aimTarget=nil; prevTargetHP=nil end
    end
end

-- ══════════════════════════════════════════════════════════
-- Render loop
-- ══════════════════════════════════════════════════════════
local lastLoot=0; local LOOT_INT=0.5; local conn=nil

local function renderFrame()
    refreshCam(); if not Cam then return end
    local sb=getScreenBottom(); local now=tick()
    pcall(function() scanPlayers(sb) end)
    pcall(function() scanNPCs(sb)    end)
    if now-lastLoot>=LOOT_INT then
        lastLoot=now
        pcall(updateLootCache); pcall(updateNPCCache)
        pcall(cleanWCache); pcall(cleanLookLines); pcall(cleanChams)
    end
    pcall(drawLootLayer); pcall(drawRadar); pcall(updateAim); pcall(updateHitmarkers)
end

-- ══════════════════════════════════════════════════════════
-- Start / Stop
-- ══════════════════════════════════════════════════════════
function StartHub()
    if Running then return end; Running=true
    buildPriceMap(); buildWeaponSet()
    connectHitEvent(); ensureHitsound(); applyLighting(); applyNoGrass()
    local ok=pcall(function() conn=RunService.RenderStepped:Connect(renderFrame) end)
    if not ok then conn=RunService.Heartbeat:Connect(renderFrame) end
end

function StopHub()
    Running=false
    if conn then conn:Disconnect(); conn=nil end
    if hitConn then pcall(function() hitConn:Disconnect() end); hitConn=nil end
    for o in pairs(Tracked) do killEntry(o) end; Tracked={}
    for obj in pairs(LootDraw) do killLootDraw(obj) end; LootDraw={}; LootCache={}
    for _,c in ipairs(AttrConns) do pcall(function() c:Disconnect() end) end
    table.clear(AttrConns); table.clear(WatchedContainers); table.clear(WatchedCorpses)
    table.clear(OpenedContainers); table.clear(PlayerOpened)
    for _, conns in pairs(PromptConns) do
        for _, conn in ipairs(conns) do pcall(function() conn:Disconnect() end) end
    end
    PromptConns={}
    for _,l in pairs(LookLines) do kill(l) end; LookLines={}
    for char in pairs(ChamObjs) do removeChams(char) end; ChamObjs={}
    for _,entry in ipairs(HM_LINES) do for _,l in ipairs(entry.lines) do l.Visible=false end end
    HM_LINES={}; HM_POOL={}
    destroyRadarObjs()
    for i=1,BlipN do pcall(function() Blips[i].obj:Destroy() end) end
    Blips={}; BlipN=0
    if fovObj then fovObj:Destroy(); fovObj=nil end
    if InvGui and InvGui.Parent then InvGui:Destroy(); InvGui=nil end
    if origGrassOn~=nil then
        local terrain=Workspace:FindFirstChildOfClass("Terrain")
        if terrain then terrain.Decoration=origGrassOn end; origGrassOn=nil
    end
    NPCCache={}; applyLighting()
end

-- ══════════════════════════════════════════════════════════
-- GUI (Rayfield)
-- ══════════════════════════════════════════════════════════
local RF
do
    local ok,lib=pcall(function()
        return loadstring(game:HttpGet("https://sirius.menu/rayfield"))()
    end)
    if ok and lib then RF=lib
    else warn("[OLLIE HUB v19] Rayfield недоступен"); StartHub(); return end
end

local Win=RF:CreateWindow({
    Name="OLLIE HUB  v20", LoadingTitle="OLLIE HUB",
    LoadingSubtitle="Project Delta  v20", Theme="Default",
    ToggleUIKeybind="K", ConfigurationSaving={Enabled=false},
    Discord={Enabled=false}, KeySystem=false,
})

-- ════ Tab: ESP ════
local T1=Win:CreateTab("ESP","eye")

T1:CreateSection("Контейнеры")
T1:CreateToggle({Name="ESP контейнеров",   CurrentValue=CFG.ShowContainers, Flag="ShowContainers",
    Callback=function(v) CFG.ShowContainers=v end})
T1:CreateToggle({Name="Военные (жёлтые)",  CurrentValue=CFG.ShowMilitary,   Flag="ShowMilitary",
    Callback=function(v) CFG.ShowMilitary=v end})
T1:CreateToggle({Name="Мед/Еда (зелёные)", CurrentValue=CFG.ShowMedical,    Flag="ShowMedical",
    Callback=function(v) CFG.ShowMedical=v end})
T1:CreateToggle({Name="Скрытые (красные)", CurrentValue=CFG.ShowHidden,     Flag="ShowHidden",
    Callback=function(v) CFG.ShowHidden=v end})
T1:CreateToggle({Name="Прочие (серые)",    CurrentValue=CFG.ShowOther,      Flag="ShowOther",
    Callback=function(v) CFG.ShowOther=v end})
T1:CreateToggle({Name="Скрывать открытые", CurrentValue=CFG.RemoveWhenOpened,Flag="RemoveWhenOpened",
    Callback=function(v) CFG.RemoveWhenOpened=v end})
T1:CreateSlider({Name="Размер кружка",  Range={3,14}, Increment=1, CurrentValue=CFG.LootDotRadius,
    Flag="LootDotRadius", Callback=function(v) CFG.LootDotRadius=v end})
T1:CreateSlider({Name="Дальность лута", Range={50,600}, Increment=25, Suffix="st",
    CurrentValue=CFG.LootMaxDist, Flag="LootMaxDist", Callback=function(v) CFG.LootMaxDist=v end})
T1:CreateSlider({Name="Макс. меток",    Range={10,120}, Increment=5,
    CurrentValue=CFG.MaxLootVisible, Flag="MaxLootVisible", Callback=function(v) CFG.MaxLootVisible=v end})

T1:CreateSection("Прочий лут")
T1:CreateToggle({Name="Трупы",    CurrentValue=CFG.ShowCorpses, Flag="ShowCorpses", Callback=function(v) CFG.ShowCorpses=v end})
T1:CreateToggle({Name="Дроп",     CurrentValue=CFG.ShowDrops,   Flag="ShowDrops",   Callback=function(v) CFG.ShowDrops=v   end})
T1:CreateToggle({Name="Выходы",   CurrentValue=CFG.ShowExits,   Flag="ShowExits",   Callback=function(v) CFG.ShowExits=v   end})
T1:CreateToggle({Name="Квесты",   CurrentValue=CFG.ShowQuests,  Flag="ShowQuests",  Callback=function(v) CFG.ShowQuests=v  end})
T1:CreateToggle({Name="Линии к луту", CurrentValue=CFG.ShowLootLines, Flag="ShowLootLines",
    Callback=function(v) CFG.ShowLootLines=v end})
T1:CreateSlider({Name="Мин. цена", Range={0,50000}, Increment=500, Suffix="P",
    CurrentValue=CFG.MinValue, Flag="MinValue", Callback=function(v) CFG.MinValue=v end})

T1:CreateSection("Игроки / NPC")
T1:CreateToggle({Name="Игроки",          CurrentValue=CFG.ShowPlayers,  Flag="ShowPlayers",  Callback=function(v) CFG.ShowPlayers=v  end})
T1:CreateToggle({Name="NPC",             CurrentValue=CFG.ShowNPCs,     Flag="ShowNPCs",     Callback=function(v) CFG.ShowNPCs=v     end})
T1:CreateToggle({Name="Никнейм",         CurrentValue=CFG.ShowName,     Flag="ShowName",     Callback=function(v) CFG.ShowName=v     end})
T1:CreateToggle({Name="Дистанция",       CurrentValue=CFG.ShowDistance, Flag="ShowDistance", Callback=function(v) CFG.ShowDistance=v end})
T1:CreateToggle({Name="Оружие",          CurrentValue=CFG.ShowWeapon,   Flag="ShowWeapon",   Callback=function(v) CFG.ShowWeapon=v   end})
T1:CreateToggle({Name="HP бар",          CurrentValue=CFG.ShowHP,       Flag="ShowHP",       Callback=function(v) CFG.ShowHP=v       end})
T1:CreateToggle({Name="Скелет",          CurrentValue=CFG.ShowSkeleton, Flag="ShowSkeleton", Callback=function(v) CFG.ShowSkeleton=v end})
T1:CreateToggle({Name="Линии (игроки)",  CurrentValue=CFG.ShowLines,    Flag="ShowLines",    Callback=function(v) CFG.ShowLines=v    end})
T1:CreateToggle({Name="Линии (NPC)",     CurrentValue=CFG.ShowLinesNPC, Flag="ShowLinesNPC", Callback=function(v) CFG.ShowLinesNPC=v end})
T1:CreateToggle({Name="Chams",           CurrentValue=CFG.ShowChams,    Flag="ShowChams",
    Callback=function(v) CFG.ShowChams=v
    if not v then for char in pairs(ChamObjs) do removeChams(char) end end
end})
T1:CreateToggle({Name="Look Line",       CurrentValue=CFG.ShowLookLine, Flag="ShowLookLine",
    Callback=function(v) CFG.ShowLookLine=v
    if not v then for char,l in pairs(LookLines) do kill(l); LookLines[char]=nil end end
end})
T1:CreateSlider({Name="Дистанция (игроки)", Range={100,800}, Increment=25, Suffix="st",
    CurrentValue=CFG.MaxDistPlayer, Flag="MaxDistPlayer", Callback=function(v) CFG.MaxDistPlayer=v end})
T1:CreateSlider({Name="Дистанция (NPC)",    Range={100,800}, Increment=25, Suffix="st",
    CurrentValue=CFG.MaxDistNPC,    Flag="MaxDistNPC",    Callback=function(v) CFG.MaxDistNPC=v    end})

T1:CreateSection("Стиль бокса")
T1:CreateToggle({Name="Corner-Box",    CurrentValue=CFG.CornerBox,     Flag="CornerBox",
    Callback=function(v) CFG.CornerBox=v     end})
T1:CreateToggle({Name="Тень бокса",    CurrentValue=CFG.ShowBoxShadow, Flag="ShowBoxShadow",
    Callback=function(v) CFG.ShowBoxShadow=v end})
T1:CreateSlider({Name="Размер текста", Range={9,20}, Increment=1, CurrentValue=CFG.TextSize,
    Flag="TextSize", Callback=function(v) CFG.TextSize=v end})
T1:CreateSlider({Name="Толщина бокса", Range={1,4},  Increment=1, CurrentValue=CFG.BoxThick,
    Flag="BoxThick", Callback=function(v) CFG.BoxThick=v end})
T1:CreateSlider({Name="Ширина HP бара",Range={2,8},  Increment=1, CurrentValue=CFG.HPBarW,
    Flag="HPBarW",   Callback=function(v) CFG.HPBarW=v   end})

-- ════ Tab: Combat ════
local T6=Win:CreateTab("Combat","sword")
T6:CreateSection("Hitmarker")
T6:CreateToggle({Name="Хитмаркер",   CurrentValue=CFG.ShowHitmarker, Flag="ShowHitmarker", Callback=function(v) CFG.ShowHitmarker=v end})
T6:CreateToggle({Name="Хитсаунд",    CurrentValue=CFG.ShowHitsound,  Flag="ShowHitsound",  Callback=function(v) CFG.ShowHitsound=v  end})
T6:CreateSlider({Name="Размер",       Range={5,30}, Increment=1, CurrentValue=CFG.HitmarkerSize,
    Flag="HitmarkerSize", Callback=function(v) CFG.HitmarkerSize=v end})
T6:CreateSlider({Name="Время ×0.1с", Range={1,20}, Increment=1,
    CurrentValue=math.floor(CFG.HitmarkerTime*10), Flag="HitmarkerTime",
    Callback=function(v) CFG.HitmarkerTime=v/10 end})
T6:CreateSlider({Name="Громкость",    Range={0,10}, Increment=1,
    CurrentValue=math.floor(CFG.HitsoundVol*10), Flag="HitsoundVol",
    Callback=function(v) CFG.HitsoundVol=v/10 end})

-- ════ Tab: Radar ════
local T2=Win:CreateTab("Radar","radar")
T2:CreateToggle({Name="Радар", CurrentValue=CFG.RadarOn, Flag="RadarOn", Callback=function(v) CFG.RadarOn=v end})
T2:CreateSlider({Name="Размер",    Range={100,280}, Increment=10, CurrentValue=CFG.RadarSize,
    Flag="RadarSize",  Callback=function(v) CFG.RadarSize=v  end})
T2:CreateSlider({Name="Дальность", Range={100,700}, Increment=25, Suffix="st",
    CurrentValue=CFG.RadarRange, Flag="RadarRange", Callback=function(v) CFG.RadarRange=v end})
T2:CreateDropdown({Name="Позиция", Options={"TopRight","TopLeft","BottomRight"},
    CurrentOption={CFG.RadarPos}, Flag="RadarPos", Callback=function(v) CFG.RadarPos=v[1] end})

-- ════ Tab: Visual ════
local T3=Win:CreateTab("Visual","sun")
T3:CreateToggle({Name="Fullbright", CurrentValue=CFG.Fullbright, Flag="Fullbright",
    Callback=function(v) CFG.Fullbright=v; if v then CFG.NightMode=false end; applyLighting() end})
T3:CreateToggle({Name="Night Mode", CurrentValue=CFG.NightMode,  Flag="NightMode",
    Callback=function(v) CFG.NightMode=v; if v then CFG.Fullbright=false end; applyLighting() end})
T3:CreateToggle({Name="No Fog",     CurrentValue=CFG.NoFog,   Flag="NoFog",   Callback=function(v) CFG.NoFog=v;   applyLighting() end})
T3:CreateToggle({Name="No Grass",   CurrentValue=CFG.NoGrass, Flag="NoGrass", Callback=function(v) CFG.NoGrass=v; applyNoGrass()  end})

-- ════ Tab: Aimbot ════
local T4=Win:CreateTab("Aimbot","crosshair")
T4:CreateToggle({Name="Aimbot (ПКМ)",   CurrentValue=CFG.AimOn,         Flag="AimOn",         Callback=function(v) CFG.AimOn=v         end})
T4:CreateToggle({Name="FOV окружность", CurrentValue=CFG.ShowFOVCircle, Flag="ShowFOVCircle", Callback=function(v) CFG.ShowFOVCircle=v end})
T4:CreateToggle({Name="Игроки",         CurrentValue=CFG.AimPlayers,    Flag="AimPlayers",    Callback=function(v) CFG.AimPlayers=v    end})
T4:CreateToggle({Name="NPC",            CurrentValue=CFG.AimNPCs,       Flag="AimNPCs",       Callback=function(v) CFG.AimNPCs=v       end})
T4:CreateToggle({Name="Упреждение",     CurrentValue=CFG.AimPrediction, Flag="AimPrediction", Callback=function(v) CFG.AimPrediction=v end})
T4:CreateSlider({Name="Скорость",  Range={1,10},  Increment=1,
    CurrentValue=math.max(1,math.floor(CFG.AimSpeed*20)), Flag="AimSpeed",
    Callback=function(v) CFG.AimSpeed=v/20 end})
T4:CreateSlider({Name="Плавность", Range={1,20},  Increment=1, CurrentValue=CFG.AimSmoothing,
    Flag="AimSmoothing", Callback=function(v) CFG.AimSmoothing=v end})
T4:CreateSlider({Name="FOV",       Range={30,350},Increment=5,  CurrentValue=CFG.AimFOV,
    Flag="AimFOV",       Callback=function(v) CFG.AimFOV=v       end})
T4:CreateSlider({Name="Lock сек",  Range={1,20},  Increment=1,
    CurrentValue=math.floor(CFG.AimLockDuration*10), Flag="AimLockDuration",
    Callback=function(v) CFG.AimLockDuration=v/10 end})
T4:CreateDropdown({Name="Часть тела", Options={"Head","UpperTorso","Torso","HumanoidRootPart"},
    CurrentOption={CFG.AimPart}, Flag="AimPart",
    Callback=function(v) CFG.AimPart=v[1]; aimTarget=nil end})

-- ════ Tab: Main ════
local T5=Win:CreateTab("Main","home")
T5:CreateSection("Управление")
T5:CreateButton({Name="Start",           Callback=function() StartHub()                        end})
T5:CreateButton({Name="Stop",            Callback=function() StopHub()                         end})
T5:CreateButton({Name="Обновить данные", Callback=function() buildPriceMap(); buildWeaponSet() end})

T5:CreateSection("Инвентарь игрока")
local invPlayerOptions={"— выбрать —"}
for _,p in ipairs(Players:GetPlayers()) do
    if p~=LP then invPlayerOptions[#invPlayerOptions+1]=p.Name end
end
local selectedInvPlayer=nil
T5:CreateDropdown({Name="Игрок", Options=invPlayerOptions, CurrentOption={"— выбрать —"},
    Flag="InvPlayer", Callback=function(v) selectedInvPlayer=Players:FindFirstChild(v[1]) end})
T5:CreateButton({Name="Показать инвентарь", Callback=function() showInventory(selectedInvPlayer) end})

T5:CreateSection("Цвета ESP ящиков")
T5:CreateLabel("Военные / оружие → жёлтый кружок")
T5:CreateLabel("Медицина / еда   → зелёный кружок")
T5:CreateLabel("Hidden / скрытые → красный кружок")
T5:CreateLabel("Прочие           → серый кружок")
T5:CreateLabel("Формат: кружок + дистанция того же цвета")

T5:CreateSection("Инфо")
T5:CreateLabel("OLLIE HUB v24  |  Project Delta")
T5:CreateLabel("Toggle UI: K     Aimbot: ПКМ")
T5:CreateLabel("ESP: без мигания | дистанция в STUDS (st)")
T5:CreateLabel("Игроки 600st / NPC 500st / лут 300st по умолчанию")
T5:CreateLabel("Лут: все типы ящиков | исчезают при открытии")

StartHub()
