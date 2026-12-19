--!strict
--[[
    Delta Suite — Blade Ball v1.1
    Native SwordsController Parry Pipeline + Sub-Packet Dead-Reckoning Quadratic TTI + Stabilized Clean ESP
    Compact Obsidian Tactical UI (472 x 396 px)
]]

-- ============================================================================
-- 1. SERVICES, ENVIRONMENT & LIFECYCLE
-- ============================================================================
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")
local Stats = game:GetService("Stats")
local VirtualInputManager: any = nil
pcall(function()
    VirtualInputManager = game:GetService("VirtualInputManager")
end)

local function getEnv(): { [string]: any }
    local ok, env = pcall(getgenv)
    if ok and type(env) == "table" then
        return env
    end
    return _G :: any
end

local Env = getEnv()

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.05)
    LocalPlayer = Players.LocalPlayer
end

if type(rawget(Env, "__DeltaBladeBallStop")) == "function" then
    pcall(Env.__DeltaBladeBallStop)
end

local RUN_REF: any = rawget(_G, "RUN")

local Session = {
    Alive = true,
    Connections = {} :: { RBXScriptConnection },
    TrackedInstances = {} :: { Instance },
    StopCallbacks = {} :: { () -> () },
}

function Session.IsAlive(): boolean
    if not Session.Alive then
        return false
    end
    if RUN_REF and RUN_REF.alive == false then
        return false
    end
    return true
end

function Session.Bind(signal: RBXScriptSignal, fn: (...any) -> ()): RBXScriptConnection
    local wrapped = function(...)
        if not Session.IsAlive() then
            return
        end
        fn(...)
    end
    local conn: RBXScriptConnection
    if RUN_REF and type(RUN_REF.connect) == "function" then
        conn = RUN_REF.connect(signal, wrapped)
    else
        conn = signal:Connect(wrapped)
        table.insert(Session.Connections, conn)
    end
    return conn
end

function Session.Track(inst: Instance): Instance
    if RUN_REF and type(RUN_REF.track) == "function" then
        pcall(RUN_REF.track, inst)
    else
        table.insert(Session.TrackedInstances, inst)
    end
    return inst
end

function Session.OnStop(fn: () -> ())
    if RUN_REF and type(RUN_REF.onStop) == "function" then
        pcall(RUN_REF.onStop, fn)
    end
    table.insert(Session.StopCallbacks, fn)
end

function Session.Stop()
    if not Session.Alive then
        return
    end
    Session.Alive = false
    for i = #Session.StopCallbacks, 1, -1 do
        pcall(Session.StopCallbacks[i])
    end
    table.clear(Session.StopCallbacks)
    for _, conn in ipairs(Session.Connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(Session.Connections)
    for _, inst in ipairs(Session.TrackedInstances) do
        pcall(function() inst:Destroy() end)
    end
    table.clear(Session.TrackedInstances)
    Env.__DeltaBladeBallStop = nil
    if RUN_REF and type(RUN_REF.stop) == "function" then
        pcall(RUN_REF.stop)
    end
end

Env.__DeltaBladeBallStop = Session.Stop

local function getUiParent(): Instance
    if type(gethui) == "function" then
        local ok, root = pcall(gethui)
        if ok and typeof(root) == "Instance" then
            return root
        end
    end
    local okCore = pcall(function() return CoreGui.Name end)
    if okCore then
        return CoreGui
    end
    return LocalPlayer:WaitForChild("PlayerGui")
end

-- ============================================================================
-- 2. CONFIGURATION (CALIBRATED FOR MAXIMUM PRECISION & CLEAN STABLE ESP)
-- ============================================================================
export type BindValue = Enum.KeyCode | Enum.UserInputType

local Config = {
    Parry = {
        Enabled = true,
        Method = "Auto", -- Auto (Native BlockSignal -> Keypress -> Remote) | Native | Keypress
        Mode = "Always", -- Always | Hold | Toggle
        Key = Enum.KeyCode.Unknown :: BindValue,
        AutoSpam = true,
        SpamKey = Enum.KeyCode.X :: BindValue,
        RequireTargetLock = true,
        TrainingBalls = true,
        LobbyCheck = true,
        AntiCurve = true,
        EmergencyFailsafe = true,

        PingComp = true,
        AccelCurve = true,
        TimingOffsetMs = 0, -- -60 .. +80 ms fine calibration (0ms optimal with sub-packet dead-reckoning)
        TriggerWindowSec = 0.14, -- 0.06 .. 0.36 s calibrated lead window before sword hitbox contact
        PingFactor = 1.00, -- 0.50 .. 1.40 x full server-client-server RTT compensation
        CurveSensitivity = 0.58, -- 0.20 .. 0.95 inward trajectory dot threshold
        SpamDistance = 23, -- 10 .. 45 studs base clash threshold
        SpamRateHz = 45, -- 15 .. 60 Hz clash cadence
    },
    Curve = {
        Enabled = true,
        Style = "Smart Curve", -- Smart Curve | Straight | High Up | Down | Left | Right | Backwards | Random
        TargetSelect = "Closest", -- Closest | Crosshair | Farthest
        Mode = "Silent Remote", -- Silent Remote | Smooth Flick
        Strength = 1.00, -- 0.10 .. 2.00 x
        UpwardLift = 24, -- -30 .. 120 deg/stud lift bias
        TeamCheck = true,
    },
    Ability = {
        AutoAbility = true,
        TriggerMode = "Emergency", -- Emergency | Aggressive
        CooldownSec = 3.0,
        FollowBall = false,
        FollowDistance = 26,
        AntiAFK = true,
    },
    Visuals = {
        ParryVisualizer = true,
        RingSegments = 48,
        BallTrajectory = true,
        BallTelemetry = true,
        CurveLine = false, -- Off by default for a cleaner center screen
        HideParryFX = false,

        EspEnabled = true,
        Box = "Corner", -- Corner | 2D | Off
        Highlights = false,
        NameTag = true,
        Distance = true,
        AbilityTag = true, -- Cleanly displays enemy's equipped ability & parry cooldown state
        Tracers = false,
        Arrows = false, -- Off by default to keep screen uncluttered
        OnlyAlive = true,
        MaxDistance = 2500,
    },
    Settings = {
        MenuKey = Enum.KeyCode.RightControl :: BindValue,
        FontSize = 13,
        MenuTransparency = 0.06,
    },
}

local ToggleStates: { [string]: boolean } = {
    Parry = true,
    Spam = false,
}
local KeyHoldStates: { [any]: boolean } = {}

local function isBindDown(bind: BindValue): boolean
    if typeof(bind) ~= "EnumItem" or bind == Enum.KeyCode.Unknown then
        return false
    end
    if bind.EnumType == Enum.UserInputType then
        return UserInputService:IsMouseButtonPressed(bind :: Enum.UserInputType) or KeyHoldStates[bind] == true
    end
    return UserInputService:IsKeyDown(bind :: Enum.KeyCode) or KeyHoldStates[bind] == true
end

local function isParryModeActive(): boolean
    if not Config.Parry.Enabled then
        return false
    end
    local m = Config.Parry.Mode
    if m == "Always" then
        return true
    elseif m == "Toggle" then
        local k = Config.Parry.Key
        if typeof(k) ~= "EnumItem" or k == Enum.KeyCode.Unknown then
            return true
        end
        return ToggleStates.Parry ~= false
    end
    return isBindDown(Config.Parry.Key)
end

-- ============================================================================
-- 3. NATIVE SWORDSCONTROLLER DISCOVERY & AUTHENTIC PARRY DISPATCH
-- ============================================================================
local NativeDispatch = {
    BlockBtn = nil :: GuiButton?,
    AbilityBtn = nil :: GuiButton?,
    SwordsCtrl = nil :: any,
    SwordsBlockFn = nil :: ((...any) -> (...any))?,
    LastResolveAt = 0,
    LastNativeFireAt = 0,
    ServerParryConfirmedAt = 0,
    GlobalDeflectTimes = {} :: { number },
}

local hasFiresignal = (type(firesignal) == "function")
local hasGetConns = (type(getconnections) == "function")
local hasGetUpvals = (type(debug) == "table" and type((debug :: any).getupvalues) == "function")
    or (type(getupvalues) == "function")
local getUpvaluesFn: ((any) -> { [any]: any })? = (type(debug) == "table" and (debug :: any).getupvalues)
    or (type(getupvalues) == "function" and getupvalues or nil)
local getIdentityFn: (() -> number)? = (type(getthreadidentity) == "function" and getthreadidentity)
    or (type(syn) == "table" and type((syn :: any).get_thread_identity) == "function" and (syn :: any).get_thread_identity)
    or nil
local setIdentityFn: ((number) -> ())? = (type(setthreadidentity) == "function" and setthreadidentity)
    or (type(syn) == "table" and type((syn :: any).set_thread_identity) == "function" and (syn :: any).set_thread_identity)
    or nil

local function runAtGameIdentity(fn: () -> ())
    local prevId: number? = nil
    if getIdentityFn and setIdentityFn then
        local okId, cur = pcall(getIdentityFn)
        if okId and type(cur) == "number" and cur ~= 2 then
            prevId = cur
            pcall(setIdentityFn, 2)
        end
    end
    pcall(fn)
    if prevId ~= nil and setIdentityFn then
        pcall(setIdentityFn, prevId)
    end
end

local function resolveNativeHandlers(now: number)
    if (now - NativeDispatch.LastResolveAt) < 1.0 then
        if NativeDispatch.BlockBtn and NativeDispatch.BlockBtn.Parent then
            return
        end
    end
    NativeDispatch.LastResolveAt = now

    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    local hotbar = pg and pg:FindFirstChild("Hotbar")
    if hotbar then
        local blk = hotbar:FindFirstChild("Block")
        if blk and blk:IsA("GuiButton") then
            NativeDispatch.BlockBtn = blk
        end
        local ab = hotbar:FindFirstChild("Ability")
        if ab and ab:IsA("GuiButton") then
            NativeDispatch.AbilityBtn = ab
        end
    end

    if not NativeDispatch.BlockBtn or not NativeDispatch.BlockBtn.Parent then
        for _, tagged in ipairs(CollectionService:GetTagged("BlockButton")) do
            if tagged.Name == "Block" and tagged:IsA("GuiButton") then
                NativeDispatch.BlockBtn = tagged
                break
            end
        end
    end

    -- Resolve direct SwordsController function & controller table for zero-overhead Clash unlocks
    if hasGetConns then
        if NativeDispatch.BlockBtn and not NativeDispatch.SwordsBlockFn then
            local okC, conns = pcall(getconnections, NativeDispatch.BlockBtn.Activated)
            if okC and type(conns) == "table" then
                for _, c in ipairs(conns) do
                    local fn = c.Function
                    if type(fn) == "function" and type(debug) == "table" and type(debug.info) == "function" then
                        local src = tostring(debug.info(fn, "s") or "")
                        if string.find(src, "SwordsController", 1, true) ~= nil then
                            NativeDispatch.SwordsBlockFn = fn
                            break
                        end
                    end
                end
            end
        end

        if not NativeDispatch.SwordsCtrl and getUpvaluesFn then
            local remFolder = ReplicatedStorage:FindFirstChild("Remotes")
            local psRem = remFolder and remFolder:FindFirstChild("ParrySuccess")
            if psRem and psRem:IsA("RemoteEvent") then
                local okC, conns = pcall(getconnections, psRem.OnClientEvent)
                if okC and type(conns) == "table" then
                    for _, c in ipairs(conns) do
                        local fn = c.Function
                        if type(fn) == "function" then
                            local okU, ups = pcall(getUpvaluesFn, fn)
                            if okU and type(ups) == "table" then
                                for _, uv in pairs(ups) do
                                    if type(uv) == "table" and type(rawget(uv, "OnParrySuccess")) == "function" then
                                        NativeDispatch.SwordsCtrl = uv
                                        break
                                    end
                                end
                            end
                        end
                        if NativeDispatch.SwordsCtrl then break end
                    end
                end
            end
        end
    end
end
resolveNativeHandlers(os.clock())

-- Listen to server ParrySuccess & ParrySuccessAll events for instant 0ms volley unlock & arena clash tracking
;(function()
    local remFolder = ReplicatedStorage:FindFirstChild("Remotes")
    if not remFolder then return end

    local ps = remFolder:FindFirstChild("ParrySuccess")
    if ps and ps:IsA("RemoteEvent") then
        Session.Bind(ps.OnClientEvent, function()
            NativeDispatch.ServerParryConfirmedAt = os.clock()
        end)
    end

    local psa = remFolder:FindFirstChild("ParrySuccessAll")
    if psa and psa:IsA("RemoteEvent") then
        Session.Bind(psa.OnClientEvent, function()
            local t = os.clock()
            table.insert(NativeDispatch.GlobalDeflectTimes, t)
            while #NativeDispatch.GlobalDeflectTimes > 0 and (t - NativeDispatch.GlobalDeflectTimes[1]) > 0.75 do
                table.remove(NativeDispatch.GlobalDeflectTimes, 1)
            end
        end)
    end

    local noob = remFolder:FindFirstChild("NoobParryHappened")
    if noob and noob:IsA("RemoteEvent") then
        Session.Bind(noob.OnClientEvent, function()
            NativeDispatch.ServerParryConfirmedAt = os.clock()
        end)
    end
end)()

-- ============================================================================
-- 4. BLADE BALL MATCH, TARGETING & CURVE SOLVER
-- ============================================================================
local BB = {}
local UseBall2Cached: boolean? = nil

local function isBallV2Enabled(): boolean
    if UseBall2Cached ~= nil then
        return UseBall2Cached
    end
    local sh = ReplicatedStorage:FindFirstChild("Shared")
    local ub2 = sh and sh:FindFirstChild("UseBall2")
    if ub2 and ub2:IsA("ModuleScript") then
        local ok, fn = pcall(require, ub2)
        if ok and type(fn) == "function" then
            local ok2, res = pcall(fn)
            if ok2 and type(res) == "boolean" then
                UseBall2Cached = res
                return res
            end
        end
    end
    UseBall2Cached = false
    return false
end

function BB.IsCharacterInAliveFolder(char: Model?): boolean
    if not char or not char.Parent then
        return false
    end
    local aliveFolder = Workspace:FindFirstChild("Alive")
    if aliveFolder then
        return rawequal(char.Parent, aliveFolder) or char:IsDescendantOf(aliveFolder)
    end
    local deadFolder = Workspace:FindFirstChild("Dead")
    if deadFolder and (rawequal(char.Parent, deadFolder) or char:IsDescendantOf(deadFolder)) then
        return false
    end
    return true
end

function BB.IsPlayerInAliveMatch(plr: Player): boolean
    local ch = plr.Character
    if ch then
        if LocalPlayer == plr and plr:GetAttribute("LobbyTraining") == true then
            return true
        end
        return BB.IsCharacterInAliveFolder(ch)
    end
    local aliveFolder = Workspace:FindFirstChild("Alive")
    if aliveFolder then
        return aliveFolder:FindFirstChild(plr.Name) ~= nil
    end
    return false
end

function BB.IsAliveModel(plr: Player, model: Model?): (boolean, Humanoid?, BasePart?)
    if not plr or not plr.Parent or not model or not model.Parent or not model:IsDescendantOf(Workspace) then
        return false, nil, nil
    end
    if model:GetAttribute("IsDoppelganger") == true then
        return false, nil, nil
    end
    local hum = model:FindFirstChildOfClass("Humanoid")
    local root = (model:FindFirstChild("HumanoidRootPart") :: BasePart?)
        or model.PrimaryPart
        or (model:FindFirstChild("Torso") :: BasePart?)
        or (model:FindFirstChild("UpperTorso") :: BasePart?)
    if not hum or not root or hum.Health <= 0 then
        return false, nil, nil
    end
    local okSt, hState = pcall(function() return hum:GetState() end)
    if okSt and hState == Enum.HumanoidStateType.Dead then
        return false, nil, nil
    end
    local p = root.Position
    if p.X ~= p.X or p.Y ~= p.Y or p.Z ~= p.Z then
        return false, nil, nil
    end
    return true, hum, root
end

function BB.IsAlly(plr: Player): boolean
    if plr == LocalPlayer then return true end
    if LocalPlayer.Team and plr.Team and LocalPlayer.Team == plr.Team then
        return true
    end
    local myT = LocalPlayer:GetAttribute("Team")
    local otT = plr:GetAttribute("Team")
    if myT ~= nil and otT ~= nil and myT == otT then
        return true
    end
    return false
end

-- Strictly distinguishes true incoming Target "Highlight" from "ParryHighlight" (parry on cooldown!)
function BB.HasTrueTargetHighlight(char: Model?): boolean
    if not char then return false end
    local hl = char:FindFirstChild("Highlight")
    if hl and hl:IsA("Highlight") and hl.Enabled then
        return true
    end
    return false
end

function BB.IsOnParryCooldown(char: Model?): boolean
    if not char then return false end
    local ph = char:FindFirstChild("ParryHighlight")
    return ph ~= nil and ph:IsA("Highlight") and ph.Enabled
end

type ActiveBallEntry = {
    Inst: Instance,
    Part: BasePart,
    VisualPart: BasePart?,
    IsTraining: boolean,
}

local function extractBallPart(inst: Instance): BasePart?
    if inst:IsA("BasePart") then
        return inst
    elseif inst:IsA("Model") then
        return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
    end
    return nil
end

function BB.GetActiveBalls(): { ActiveBallEntry }
    local result: { ActiveBallEntry } = {}
    local useV2 = isBallV2Enabled()
    local ballsFolder = Workspace:FindFirstChild("Balls")
    if ballsFolder then
        local kids = ballsFolder:GetChildren()
        local visualByName: { [string]: BasePart } = {}
        if not useV2 then
            for _, child in ipairs(kids) do
                if child:GetAttribute("realBall") == false then
                    local vp = extractBallPart(child)
                    if vp then
                        visualByName[child.Name] = vp
                    end
                end
            end
        end
        for _, child in ipairs(kids) do
            local pt = extractBallPart(child)
            if pt then
                if useV2 then
                    table.insert(result, { Inst = child, Part = pt, VisualPart = pt, IsTraining = false })
                else
                    local rb = child:GetAttribute("realBall")
                    if rb == nil and pt ~= child then
                        rb = pt:GetAttribute("realBall")
                    end
                    if rb == true then
                        table.insert(result, {
                            Inst = child,
                            Part = pt,
                            VisualPart = visualByName[child.Name],
                            IsTraining = false,
                        })
                    end
                end
            end
        end
    end

    if Config.Parry.TrainingBalls then
        local trFolder = Workspace:FindFirstChild("TrainingBalls")
        if trFolder then
            for _, child in ipairs(trFolder:GetChildren()) do
                local pt = extractBallPart(child)
                if pt and child:GetAttribute("realBall") ~= false then
                    table.insert(result, { Inst = child, Part = pt, VisualPart = pt, IsTraining = true })
                end
            end
        end
    end
    return result
end

function BB.GetBallTargetName(inst: Instance, part: BasePart): string?
    if isBallV2Enabled() then
        local cw = inst:FindFirstChild("CollisionWhitelist")
        if cw and cw:IsA("ObjectValue") and cw.Value then
            return cw.Value.Name
        end
    end
    local tAttr = inst:GetAttribute("target") or inst:GetAttribute("Target")
    if tAttr == nil and part ~= inst then
        tAttr = part:GetAttribute("target") or part:GetAttribute("Target")
    end
    if type(tAttr) == "string" and tAttr ~= "" then
        return tAttr
    elseif type(tAttr) == "number" then
        local p = Players:GetPlayerByUserId(tAttr)
        if p then return p.Name end
    end
    local obj = inst:FindFirstChild("target") or inst:FindFirstChild("Target")
    if obj then
        if obj:IsA("StringValue") and obj.Value ~= "" then
            return obj.Value
        elseif obj:IsA("ObjectValue") and obj.Value then
            return obj.Value.Name
        end
    end
    return nil
end

function BB.IsBallTargetingPlayer(inst: Instance, part: BasePart, plr: Player, char: Model?): boolean
    local tName = BB.GetBallTargetName(inst, part)
    if tName ~= nil then
        return tName == plr.Name or tName == plr.DisplayName or tName == tostring(plr.UserId)
    end
    return BB.HasTrueTargetHighlight(char)
end

function BB.GetBallSourceName(inst: Instance, part: BasePart): string?
    local fAttr = inst:GetAttribute("from") or inst:GetAttribute("From") or inst:GetAttribute("lastHit")
    if fAttr == nil and part ~= inst then
        fAttr = part:GetAttribute("from") or part:GetAttribute("From") or part:GetAttribute("lastHit")
    end
    if type(fAttr) == "string" and fAttr ~= "" then
        return fAttr
    end
    return nil
end

-- Curve Aim Target & Synchronous CFrame Builder
local CurrentCurveTarget: Player? = nil
local LastCurveCFrame: CFrame? = nil

local function pickCurveTargetEnemy(cam: Camera, myRoot: BasePart): (Player?, BasePart?)
    local sel = Config.Curve.TargetSelect
    local vp = cam.ViewportSize
    local center = Vector2.new(vp.X * 0.5, vp.Y * 0.5)

    local bestP: Player? = nil
    local bestRoot: BasePart? = nil
    local bestScore = (sel == "Farthest") and -math.huge or math.huge

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LocalPlayer then continue end
        if Config.Curve.TeamCheck and BB.IsAlly(plr) then continue end
        if not BB.IsPlayerInAliveMatch(plr) then continue end
        local ch = plr.Character
        local okA, _, rt = BB.IsAliveModel(plr, ch)
        if not okA or not rt then continue end

        local dist = (rt.Position - myRoot.Position).Magnitude
        local score = dist
        if sel == "Crosshair" then
            local sp, onScr = cam:WorldToViewportPoint(rt.Position)
            score = (onScr and sp.Z > 0.2) and (Vector2.new(sp.X, sp.Y) - center).Magnitude or (4000 + dist)
        end

        -- Slight priority bonus against enemies currently on Parry Cooldown (vulnerable!)
        if sel == "Closest" and BB.IsOnParryCooldown(ch) then
            score = score * 0.72
        end

        if sel == "Farthest" then
            if score > bestScore then
                bestScore = score
                bestP = plr
                bestRoot = rt
            end
        else
            if score < bestScore then
                bestScore = score
                bestP = plr
                bestRoot = rt
            end
        end
    end

    CurrentCurveTarget = bestP
    return bestP, bestRoot
end

local function computeCurveCFrame(cam: Camera, myRoot: BasePart): CFrame
    if not Config.Curve.Enabled then
        return cam.CFrame
    end
    local _, eRoot = pickCurveTargetEnemy(cam, myRoot)
    if not eRoot then
        return cam.CFrame
    end

    local camPos = cam.CFrame.Position
    -- Mild target velocity lead so outgoing curves stay sharp against moving/strafing opponents
    local eVel = eRoot.AssemblyLinearVelocity
    if eVel.X ~= eVel.X or eVel.Magnitude > 180 then
        eVel = Vector3.zero
    end
    local rawDist = math.max((eRoot.Position - camPos).Magnitude, 1)
    local leadSec = math.clamp(rawDist / 380, 0.02, 0.16)
    local aimTargetPos = eRoot.Position + Vector3.new(eVel.X, eVel.Y * 0.35, eVel.Z) * leadSec

    local toEnemy = aimTargetPos - camPos
    local dist = math.max(toEnemy.Magnitude, 1)
    local fwd = toEnemy / dist
    local right = fwd:Cross(Vector3.new(0, 1, 0))
    if right.Magnitude < 0.05 then
        right = cam.CFrame.RightVector
    else
        right = right.Unit
    end

    local str = math.clamp(Config.Curve.Strength, 0.05, 2.5)
    local lift = math.clamp(Config.Curve.UpwardLift, -40, 130)
    local liftRatio = lift / 60
    local style = Config.Curve.Style

    local aimVec = fwd * dist + Vector3.new(0, dist * liftRatio * 0.35, 0)
    if style == "Smart Curve" then
        -- Side selection bends opposite to opponent strafe velocity so curves catch them crossing back
        local latSpeed = eVel:Dot(right)
        local sign: number
        if math.abs(latSpeed) > 6 then
            sign = (latSpeed > 0) and -1 or 1
        else
            sign = ((math.floor(os.clock() * 2.5) + math.floor(eRoot.Position.X)) % 2 == 0) and 1 or -1
        end
        local closeAlpha = math.clamp(1 - (dist - 14) / 48, 0, 1)
        local sideFactor = (0.48 + 0.36 * closeAlpha) * str
        local upFactor = math.max(liftRatio, 0.28 + 0.34 * closeAlpha) * str
        aimVec = fwd * dist + right * (sign * dist * sideFactor) + Vector3.new(0, dist * upFactor, 0)
    elseif style == "High Up" then
        aimVec = fwd * dist + Vector3.new(0, dist * (0.78 * str + math.max(liftRatio, 0.15)), 0)
    elseif style == "Down" then
        -- Clamp downward dip near ground level so close-range balls deflect hard instead of stalling into floor
        local groundClear = math.clamp((myRoot.Position.Y - 3) / math.max(dist, 4), 0.12, 0.68)
        aimVec = fwd * dist - Vector3.new(0, dist * math.min(0.62 * str, groundClear + 0.18), 0)
    elseif style == "Left" then
        aimVec = fwd * dist - right * (dist * 0.78 * str) + Vector3.new(0, dist * liftRatio * 0.28, 0)
    elseif style == "Right" then
        aimVec = fwd * dist + right * (dist * 0.78 * str) + Vector3.new(0, dist * liftRatio * 0.28, 0)
    elseif style == "Backwards" then
        aimVec = -fwd * dist + Vector3.new(0, dist * math.max(liftRatio * 0.35, 0.12), 0)
    elseif style == "Random" then
        local ang = math.rad(math.random(-68, 68))
        local side = right * math.sin(ang) + Vector3.new(0, math.random(8, 52) / 100, 0)
        aimVec = (fwd * math.cos(ang) + side * str) * dist
    end

    local aimPoint = camPos + aimVec
    if (aimPoint - camPos).Magnitude < 0.5 then
        return cam.CFrame
    end
    local cf = CFrame.lookAt(camPos, aimPoint)
    LastCurveCFrame = cf
    return cf
end

local function fireParryAction(cam: Camera, myRoot: BasePart, isClashSpam: boolean)
    local now = os.clock()
    resolveNativeHandlers(now)

    -- Respect character Stunned / DoNotParry / Finisher states just like SwordsController
    local lpChar = LocalPlayer.Character
    if Workspace:GetAttribute("PlayingFinisher") == true then
        return
    end
    if lpChar and (lpChar:GetAttribute("Stunned") == true or lpChar:GetAttribute("DoNotParry") == true) then
        return
    end

    local curveOn = Config.Curve.Enabled
    local curveCF = curveOn and computeCurveCFrame(cam, myRoot) or cam.CFrame
    local method = Config.Parry.Method

    if method ~= "Keypress" and (NativeDispatch.BlockBtn or NativeDispatch.SwordsBlockFn) then
        local savedCF = cam.CFrame
        runAtGameIdentity(function()
            -- In Clash Spam, supersonic rallies, or multi-hit Fury slashes, clear local v5/v7 gate so Blade Ball never silently drops a parry
            if isClashSpam and NativeDispatch.SwordsCtrl and (now - NativeDispatch.LastNativeFireAt) < 0.52 then
                pcall(NativeDispatch.SwordsCtrl.OnParrySuccess, NativeDispatch.SwordsCtrl, true)
            end
            if curveOn then
                cam.CFrame = curveCF
            end
            if hasFiresignal and NativeDispatch.BlockBtn then
                (firesignal :: any)(NativeDispatch.BlockBtn.Activated)
            elseif NativeDispatch.SwordsBlockFn then
                (NativeDispatch.SwordsBlockFn :: any)()
            end
            if curveOn and Config.Curve.Mode == "Silent Remote" then
                cam.CFrame = savedCF
            end
        end)
        NativeDispatch.LastNativeFireAt = now
        return
    end

    -- Hardware Keypress fallback (F)
    if curveOn and Config.Curve.Mode == "Smooth Flick" then
        cam.CFrame = curveCF
    end
    if VirtualInputManager then
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.F, false, game)
            task.defer(function()
                pcall(function()
                    VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.F, false, game)
                end)
            end)
        end)
    elseif type(keypress) == "function" then
        pcall(function()
            keypress(0x46)
            if type(keyrelease) == "function" then
                task.defer(keyrelease, 0x46)
            end
        end)
    end
    NativeDispatch.LastNativeFireAt = now
end

local lastAbilityAt = 0
local function fireAbilityAction()
    local now = os.clock()
    if (now - lastAbilityAt) < math.max(Config.Ability.CooldownSec, 0.8) then
        return
    end
    local lpChar = LocalPlayer.Character
    if not lpChar or lpChar:GetAttribute("PULSED") == true then
        return
    end
    lastAbilityAt = now
    resolveNativeHandlers(now)

    if NativeDispatch.AbilityBtn and hasFiresignal then
        runAtGameIdentity(function()
            (firesignal :: any)(NativeDispatch.AbilityBtn.Activated)
        end)
        return
    end

    local remFolder = ReplicatedStorage:FindFirstChild("Remotes")
    local abp = remFolder and remFolder:FindFirstChild("AbilityButtonPress")
    if abp and abp:IsA("BindableEvent") then
        runAtGameIdentity(function()
            abp:Fire()
        end)
        return
    end

    if VirtualInputManager then
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Q, false, game)
            task.defer(function()
                pcall(function()
                    VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Q, false, game)
                end)
            end)
        end)
    end
end

-- ============================================================================
-- 5. SUB-PACKET DEAD-RECKONING, 3D ANGULAR CURVE TRACKER & QUADRATIC TTI ENGINE
-- ============================================================================
type BallTrack = {
    PacketPos: Vector3,
    PacketTime: number,
    LivePos: Vector3,
    Vel: Vector3,
    PrevVelUnit: Vector3?,
    AngVel: Vector3,
    TurnRate: number,
    PrevDotToMe: number,
    DotRate: number,
    LastAngTime: number,
    LastAccelVel: Vector3,
    LastAccelTime: number,
    Accel: Vector3,
    Speed: number,
    ApproachVel: number,
    LastTargetName: string?,
    LastSourceName: string?,
    ParriedVolley: boolean,
    ParryFiredAt: number,
    ConfirmedResetStamp: number,
    DeflectHistory: { number },
    InvolvedDeflects: { number },
    ClashUntil: number,
    CurvedUntil: number,
}

local BallTracks: { [Instance]: BallTrack } = {}
local pingRing = { 55, 55, 55 }
local pingRingIdx = 0
local pingRingCount = 0
local smoothedPingMs = 55
local lastPingClk = 0

local function median3(a: number, b: number, c: number): number
    if a > b then a, b = b, a end
    if b > c then b, c = c, b end
    if a > b then a, b = b, a end
    return b
end

local function readSmoothedPingSec(): number
    if not Config.Parry.PingComp then
        return 0
    end
    local now = os.clock()
    if (now - lastPingClk) >= 0.016 then
        lastPingClk = now
        local okP, rawMs = pcall(function()
            return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
        end)
        if okP and type(rawMs) == "number" and rawMs == rawMs then
            local c = math.clamp(rawMs, 6, 500)
            pingRingIdx = (pingRingIdx % 3) + 1
            pingRing[pingRingIdx] = c
            if pingRingCount < 3 then pingRingCount += 1 end
            local med = (pingRingCount >= 3) and median3(pingRing[1], pingRing[2], pingRing[3]) or c
            smoothedPingMs = smoothedPingMs + (med - smoothedPingMs) * 0.30
        end
    end
    return math.clamp((smoothedPingMs / 1000) * math.clamp(Config.Parry.PingFactor, 0.2, 1.8), 0.004, 0.42)
end

local function readAuthoritativeWorldVelocity(inst: Instance, part: BasePart): Vector3
    if inst:GetAttribute("IsInTimeHoleAOE") == true or inst:GetAttribute("Frozen") == true then
        return Vector3.zero
    end
    local asmVel = part.AssemblyLinearVelocity
    if asmVel.X ~= asmVel.X or asmVel.Magnitude > 5000 then
        asmVel = Vector3.zero
    end

    local zObj = inst:FindFirstChild("zoomies") or part:FindFirstChild("zoomies")
    local zWorld: Vector3? = nil
    if zObj then
        if zObj:IsA("LinearVelocity") and zObj.Enabled then
            local vv = zObj.VectorVelocity
            if zObj.RelativeTo == Enum.ActuatorRelativeTo.Attachment0 and zObj.Attachment0 then
                zWorld = zObj.Attachment0.WorldCFrame:VectorToWorldSpace(vv)
            else
                zWorld = vv
            end
        elseif zObj:IsA("BodyVelocity") then
            zWorld = zObj.Velocity
        elseif zObj:IsA("Vector3Value") then
            zWorld = zObj.Value
        end
    end

    if zWorld and (zWorld.X ~= zWorld.X or zWorld.Magnitude > 5000) then
        zWorld = nil
    end

    if zWorld and zWorld.Magnitude > 1.5 then
        local zMag = zWorld.Magnitude
        -- At supersonic speeds (>= 250 st/s), trust zoomies directly to avoid 1-frame AssemblyLinearVelocity lag
        if zMag >= 250 then
            return zWorld
        end
        if asmVel.Magnitude > 1.5 and zWorld:Dot(asmVel) > 0 then
            local dir = (zWorld * 0.84 + asmVel * 0.16)
            if dir.Magnitude > 0.01 then
                return dir.Unit * zMag
            end
        end
        return zWorld
    end
    return asmVel
end

local function sampleBallKinematics(inst: Instance, part: BasePart, myPos: Vector3, now: number): BallTrack
    local rawPos = part.Position
    local trueVel = readAuthoritativeWorldVelocity(inst, part)
    local curTarget = BB.GetBallTargetName(inst, part)
    local curSource = BB.GetBallSourceName(inst, part)

    local rec = BallTracks[inst]
    if not rec then
        local toMe = myPos - rawPos
        local d = math.max(toMe.Magnitude, 0.01)
        local dirMe = toMe / d
        local vUnit = (trueVel.Magnitude > 3) and trueVel.Unit or nil
        rec = {
            PacketPos = rawPos,
            PacketTime = now,
            LivePos = rawPos,
            Vel = trueVel,
            PrevVelUnit = vUnit,
            AngVel = Vector3.zero,
            TurnRate = 0,
            PrevDotToMe = vUnit and vUnit:Dot(dirMe) or 0,
            DotRate = 0,
            LastAngTime = now,
            LastAccelVel = trueVel,
            LastAccelTime = now,
            Accel = Vector3.zero,
            Speed = trueVel.Magnitude,
            ApproachVel = trueVel:Dot(dirMe),
            LastTargetName = curTarget,
            LastSourceName = curSource,
            ParriedVolley = false,
            ParryFiredAt = -10,
            ConfirmedResetStamp = NativeDispatch.ServerParryConfirmedAt,
            DeflectHistory = {},
            InvolvedDeflects = {},
            ClashUntil = 0,
            CurvedUntil = 0,
        }
        BallTracks[inst] = rec
        return rec
    end

    -- Detect target / source deflect change
    if curTarget ~= rec.LastTargetName or curSource ~= rec.LastSourceName then
        table.insert(rec.DeflectHistory, now)
        while #rec.DeflectHistory > 0 and (now - rec.DeflectHistory[1]) > 0.85 do
            table.remove(rec.DeflectHistory, 1)
        end

        local meName = LocalPlayer.Name
        local meDisp = LocalPlayer.DisplayName
        local involvesMe = (curTarget == meName or curTarget == meDisp or curSource == meName or curSource == meDisp)
        if involvesMe then
            table.insert(rec.InvolvedDeflects, now)
            while #rec.InvolvedDeflects > 0 and (now - rec.InvolvedDeflects[1]) > 0.85 do
                table.remove(rec.InvolvedDeflects, 1)
            end
        end

        if curTarget ~= meName and curTarget ~= meDisp then
            rec.ParriedVolley = false
        elseif curSource ~= rec.LastSourceName then
            rec.ParriedVolley = false
        end

        rec.Accel = Vector3.zero
        rec.AngVel = Vector3.zero
        rec.TurnRate = 0
        rec.DotRate = 0
        rec.LastAccelVel = trueVel
        rec.LastAccelTime = now
        rec.LastAngTime = now
        rec.PrevVelUnit = (trueVel.Magnitude > 3) and trueVel.Unit or nil

        local toMe = myPos - rawPos
        if toMe.Magnitude > 0.5 and trueVel.Magnitude > 8 then
            local dot = trueVel.Unit:Dot(toMe.Unit)
            rec.PrevDotToMe = dot
            if dot < 0.78 then
                rec.CurvedUntil = now + 0.22
            end
        end
        rec.LastTargetName = curTarget
        rec.LastSourceName = curSource
    end

    while #rec.DeflectHistory > 0 and (now - rec.DeflectHistory[1]) > 0.85 do
        table.remove(rec.DeflectHistory, 1)
    end
    while #rec.InvolvedDeflects > 0 and (now - rec.InvolvedDeflects[1]) > 0.85 do
        table.remove(rec.InvolvedDeflects, 1)
    end

    -- Track exact replication packet arrivals so inter-packet frames extrapolate smoothly at 240Hz
    if (rawPos - rec.PacketPos).Magnitude > 0.025 then
        rec.PacketPos = rawPos
        rec.PacketTime = now
    end

    local prevMag = rec.Vel.Magnitude
    local trueMag = trueVel.Magnitude
    local dotPrev = (trueMag > 3 and prevMag > 3)
        and trueVel.Unit:Dot(rec.Vel.Unit)
        or 1
    -- Instant snap on sudden ability speed spikes (Raging Deflection, Force, Pull, unfreeze, Singularity!)
    local speedBurst = (trueMag > math.max(prevMag * 1.25, prevMag + 45)) or (prevMag < 8 and trueMag > 25)
    if speedBurst and rec.ParriedVolley and (now - rec.ParryFiredAt) > 0.08 then
        rec.ParriedVolley = false
    end
    local nextVel = (dotPrev < 0.65 or speedBurst or trueMag >= 280) and trueVel or rec.Vel:Lerp(trueVel, 0.84)
    local nextSpeed = nextVel.Magnitude

    -- 3D angular turn vector (captures horizontal Left/Right curves AND vertical High-Up/Downward dive arcs!)
    local angDt = now - rec.LastAngTime
    if angDt >= 0.020 then
        local toMeRaw = myPos - rawPos
        local curDot = (nextSpeed > 4 and toMeRaw.Magnitude > 0.5) and (nextVel / nextSpeed):Dot(toMeRaw.Unit) or rec.PrevDotToMe
        local rawDotRate = math.clamp((curDot - rec.PrevDotToMe) / angDt, -8, 8)
        rec.DotRate = rec.DotRate + (rawDotRate - rec.DotRate) * 0.45
        rec.PrevDotToMe = curDot

        if nextSpeed > 6 and rec.PrevVelUnit ~= nil then
            local curUnit = nextVel / nextSpeed
            local cosA = math.clamp(rec.PrevVelUnit:Dot(curUnit), -1, 1)
            local angle = math.acos(cosA)
            if angle > 0.004 and angle < 1.35 then
                local axis = rec.PrevVelUnit:Cross(curUnit)
                if axis.Magnitude > 1e-4 then
                    local rawOmega = axis.Unit * math.clamp(angle / angDt, 0, 2.8)
                    rec.AngVel = rec.AngVel:Lerp(rawOmega, 0.42)
                end
            elseif angle >= 1.35 then
                rec.AngVel = Vector3.zero
            else
                rec.AngVel = rec.AngVel * 0.72
            end
            rec.PrevVelUnit = curUnit
        else
            rec.AngVel = rec.AngVel * 0.5
            rec.PrevVelUnit = (nextSpeed > 6) and (nextVel / nextSpeed) or nil
        end
        rec.TurnRate = rec.AngVel.Magnitude
        rec.LastAngTime = now
        if rec.TurnRate > 0.55 then
            rec.CurvedUntil = math.max(rec.CurvedUntil, now + 0.14)
        end
    end

    -- Compute linear acceleration strictly from authoritative velocity history (immune to packet position steps!)
    local accDt = now - rec.LastAccelTime
    if accDt >= 0.022 then
        if dotPrev < 0.60 then
            rec.Accel = Vector3.zero
        else
            local rawAcc = (nextVel - rec.LastAccelVel) / accDt
            if rawAcc.Magnitude > 2400 then
                rawAcc = rawAcc.Unit * 2400
            end
            rec.Accel = rec.Accel:Lerp(rawAcc, (nextSpeed >= 250) and 0.55 or 0.35)
        end
        rec.LastAccelVel = nextVel
        rec.LastAccelTime = now
    end

    -- Curved sub-packet dead-reckoning bridges the 50-65ms server replication gap (expanded slightly for supersonic balls)
    local staleCap = (nextSpeed >= 450) and 0.082 or 0.068
    local staleDt = math.clamp(now - rec.PacketTime, 0, staleCap)
    local liveVel = nextVel
    if rec.TurnRate > 0.25 and staleDt > 0.003 then
        local halfOmega = rec.AngVel * (staleDt * 0.5)
        liveVel = nextVel + halfOmega:Cross(nextVel)
    end
    local livePos = rawPos + liveVel * staleDt

    local toPlayer = myPos - livePos
    local d = math.max(toPlayer.Magnitude, 0.01)

    rec.LivePos = livePos
    rec.Vel = nextVel
    rec.Speed = nextSpeed
    rec.ApproachVel = nextVel:Dot(toPlayer / d)
    return rec
end

-- Anti-tunneling segment-swept curved 3D ball trajectory simulator (impossible for supersonic balls to skip through hitbox!)
local function simulateCurvedIntercept(
    toBall: Vector3,
    ballVel: Vector3,
    myVel: Vector3,
    angVel: Vector3,
    linAccel: Vector3,
    contactRadius: number,
    horizon: number
): (number, number)
    local speed = ballVel.Magnitude
    local steps = (speed >= 260) and 10 or 6
    local dt = math.clamp(horizon, 0.04, 0.45) / steps
    local pPrev = toBall
    local vBall = ballVel
    local minDist = pPrev.Magnitude
    local hitTime = math.huge
    local angDamp = math.min(angVel.Magnitude, 2.8)
    local effOmega = (angVel.Magnitude > 0.05) and (angVel.Unit * angDamp) or Vector3.zero

    for i = 1, steps do
        if effOmega ~= Vector3.zero then
            local vMid = vBall + effOmega:Cross(vBall) * (dt * 0.5)
            vBall = vMid + effOmega:Cross(vMid) * (dt * 0.5)
        end
        vBall = vBall + linAccel * (dt * 0.45)
        local vRel = vBall - myVel
        local pCur = pPrev + vRel * dt

        -- Exact closest point on swept segment pPrev -> pCur to player origin (0,0,0) prevents supersonic tunneling!
        local seg = pCur - pPrev
        local segLenSq = seg:Dot(seg)
        local alpha = (segLenSq > 1e-4) and math.clamp(-(pPrev:Dot(seg)) / segLenSq, 0, 1) or 1
        local closestPt = pPrev + seg * alpha
        local segDist = closestPt.Magnitude
        if segDist < minDist then
            minDist = segDist
        end
        if hitTime == math.huge and segDist <= contactRadius then
            hitTime = (i - 1 + alpha) * dt
            if pCur.Magnitude > contactRadius and segLenSq > 1e-4 then
                -- Refine entry point earlier along the swept segment
                local dPrev = pPrev.Magnitude
                if dPrev > contactRadius and (dPrev - segDist) > 0.01 then
                    local entryFrac = alpha * math.clamp((dPrev - contactRadius) / (dPrev - segDist), 0, 1)
                    hitTime = (i - 1 + entryFrac) * dt
                end
            end
        end
        pPrev = pCur
    end
    return hitTime, minDist
end

local function solveQuadraticTTI(distance: number, approachVel: number, approachAccel: number): number
    local d = math.max(distance, 0)
    if d <= 0.08 then
        return 0
    end
    if approachVel <= 1 and approachAccel <= 1 then
        return math.huge
    end
    local v = math.max(approachVel, 0)
    local a = Config.Parry.AccelCurve and math.clamp(approachAccel, -400, 2400) or 0
    if math.abs(a) < 8 then
        return (v > 1) and (d / v) or math.huge
    end
    local halfA = 0.5 * a
    local disc = v * v + 4 * halfA * d
    if disc < 0 then
        return (v > 1) and (d / v) or math.huge
    end
    local sq = math.sqrt(disc)
    local t1 = (-v + sq) / (2 * halfA)
    local t2 = (-v - sq) / (2 * halfA)
    if t1 > 0 and t2 > 0 then
        return math.min(t1, t2)
    elseif t1 > 0 then
        return t1
    elseif t2 > 0 then
        return t2
    end
    return (v > 1) and (d / v) or math.huge
end

local function getNearestAliveEnemyDistance(myRoot: BasePart): (number, Player?)
    local minDist = math.huge
    local minPlr: Player? = nil
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LocalPlayer then continue end
        if Config.Curve.TeamCheck and BB.IsAlly(plr) then continue end
        if Config.Parry.LobbyCheck and not BB.IsPlayerInAliveMatch(plr) then continue end
        local ch = plr.Character
        local okA, _, rt = BB.IsAliveModel(plr, ch)
        if okA and rt then
            local d = (rt.Position - myRoot.Position).Magnitude
            if d < minDist then
                minDist = d
                minPlr = plr
            end
        end
    end
    return minDist, minPlr
end

-- ============================================================================
-- 6. DRAWING PRIMITIVES, SMOOTH RING VISUALIZER & TELEMETRY
-- ============================================================================
local HasDrawing = (type(Drawing) == "table" and type(Drawing.new) == "function")
local DrawingOpaqueIsZero = false
local CleanFont: any = nil
if HasDrawing then
    pcall(function()
        local probe = Drawing.new("Line")
        if probe then
            DrawingOpaqueIsZero = (probe.Transparency < 0.5)
            probe:Remove()
        end
    end)
    pcall(function()
        if type(Drawing.Fonts) == "table" then
            CleanFont = Drawing.Fonts.Plex or Drawing.Fonts.UI or Drawing.Fonts.System
        end
    end)
end

local function drawTrans(op: number): number
    local c = math.clamp(op, 0, 1)
    if DrawingOpaqueIsZero then
        return 1 - c
    end
    return c
end

local function newDraw(kind: string, props: { [string]: any }): any
    if not HasDrawing then return nil end
    local ok, obj = pcall(Drawing.new, kind)
    if not ok or not obj then return nil end
    if kind == "Text" and CleanFont ~= nil then
        pcall(function() obj.Font = CleanFont end)
    end
    for k, v in pairs(props) do
        pcall(function() obj[k] = v end)
    end
    return obj
end

local RingPool: { any } = {}
local displayRingRadius = 14.5

local function ensureRingLines(count: number)
    if #RingPool == count then return end
    for _, ln in ipairs(RingPool) do
        pcall(function() ln:Remove() end)
    end
    table.clear(RingPool)
    for i = 1, count do
        local ln = newDraw("Line", {
            Visible = false,
            Thickness = 1.6,
            Transparency = drawTrans(0.82),
            Color = Color3.fromRGB(56, 189, 248),
            ZIndex = 2,
        })
        if ln then RingPool[i] = ln end
    end
end

local BallTrajLine = newDraw("Line", { Visible = false, Thickness = 1.8, Transparency = drawTrans(0.88), Color = Color3.fromRGB(56, 189, 248), ZIndex = 4 })
local BallImpDot = newDraw("Circle", { Visible = false, Radius = 4.0, Filled = true, Thickness = 1, Transparency = drawTrans(0.92), Color = Color3.fromRGB(250, 204, 21), ZIndex = 5 })
local BallInfoTxt = newDraw("Text", { Visible = false, Size = 12, Center = true, Outline = true, OutlineColor = Color3.fromRGB(6, 8, 12), Color = Color3.fromRGB(241, 245, 249), ZIndex = 6 })
local CurveLineDraw = newDraw("Line", { Visible = false, Thickness = 1.3, Transparency = drawTrans(0.72), Color = Color3.fromRGB(168, 85, 247), ZIndex = 3 })

-- ============================================================================
-- 7. COMPACT OBSIDIAN TACTICAL UI (472 x 396 px)
-- ============================================================================
local THEME = {
    BgMain = Color3.fromRGB(11, 14, 20),
    BgHeader = Color3.fromRGB(15, 19, 27),
    BgCard = Color3.fromRGB(17, 22, 31),
    BgControl = Color3.fromRGB(24, 30, 42),
    Border = Color3.fromRGB(40, 48, 64),
    Accent = Color3.fromRGB(56, 189, 248),
    AccentGlow = Color3.fromRGB(34, 211, 238),
    TextPrimary = Color3.fromRGB(241, 245, 249),
    TextMuted = Color3.fromRGB(148, 163, 184),
    EspNeutral = Color3.fromRGB(214, 226, 240),
    EspSubText = Color3.fromRGB(168, 182, 200),
    Success = Color3.fromRGB(52, 211, 153),
    Danger = Color3.fromRGB(248, 113, 113),
    Warn = Color3.fromRGB(251, 191, 36),
    OutlineDark = Color3.fromRGB(6, 8, 12),
}

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "DeltaBB_UI"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.AutoLocalize = false
ScreenGui.DisplayOrder = 120
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = getUiParent()
Session.Track(ScreenGui)

local function addCorner(p: GuiObject, r: number)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r)
    c.Parent = p
end

local function addStroke(p: GuiObject, col: Color3, thick: number, trans: number)
    local s = Instance.new("UIStroke")
    s.Color = col
    s.Thickness = thick
    s.Transparency = trans
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Parent = p
    return s
end

local function formatBind(b: BindValue): string
    if typeof(b) ~= "EnumItem" or b == Enum.KeyCode.Unknown then return "None" end
    if b == Enum.UserInputType.MouseButton1 then return "M1" end
    if b == Enum.UserInputType.MouseButton2 then return "M2" end
    if b == Enum.KeyCode.RightControl then return "RCtrl" end
    if b == Enum.KeyCode.RightAlt then return "RAlt" end
    return b.Name
end

local MainWin = Instance.new("Frame")
MainWin.Name = "MainWindow"
MainWin.Size = UDim2.fromOffset(472, 396)
MainWin.Position = UDim2.new(0, 22, 0.5, -198)
MainWin.BackgroundColor3 = THEME.BgMain
MainWin.BackgroundTransparency = Config.Settings.MenuTransparency
MainWin.ClipsDescendants = true
MainWin.Parent = ScreenGui
addCorner(MainWin, 10)
addStroke(MainWin, THEME.Border, 1.1, 0.15)

-- Header Bar (38px)
local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 38)
Header.BackgroundColor3 = THEME.BgHeader
Header.BackgroundTransparency = 0.08
Header.BorderSizePixel = 0
Header.Parent = MainWin
addCorner(Header, 10)

local HeaderFix = Instance.new("Frame")
HeaderFix.Size = UDim2.new(1, 0, 0, 10)
HeaderFix.Position = UDim2.new(0, 0, 1, -10)
HeaderFix.BackgroundColor3 = THEME.BgHeader
HeaderFix.BackgroundTransparency = 0.08
HeaderFix.BorderSizePixel = 0
HeaderFix.Parent = Header

local TitleDot = Instance.new("Frame")
TitleDot.Size = UDim2.fromOffset(7, 7)
TitleDot.Position = UDim2.fromOffset(12, 16)
TitleDot.BackgroundColor3 = THEME.Accent
TitleDot.BorderSizePixel = 0
TitleDot.Parent = Header
addCorner(TitleDot, 4)

local TitleLbl = Instance.new("TextLabel")
TitleLbl.BackgroundTransparency = 1
TitleLbl.Position = UDim2.fromOffset(25, 0)
TitleLbl.Size = UDim2.fromOffset(152, 38)
TitleLbl.Font = Enum.Font.GothamBold
TitleLbl.TextSize = 12
TitleLbl.TextColor3 = THEME.TextPrimary
TitleLbl.TextXAlignment = Enum.TextXAlignment.Left
TitleLbl.Text = "DELTA · Blade Ball v1.7"
TitleLbl.Parent = Header

local TabHolder = Instance.new("Frame")
TabHolder.Position = UDim2.fromOffset(180, 6)
TabHolder.Size = UDim2.fromOffset(168, 26)
TabHolder.BackgroundColor3 = THEME.BgControl
TabHolder.BorderSizePixel = 0
TabHolder.Parent = Header
addCorner(TabHolder, 6)
addStroke(TabHolder, THEME.Border, 1, 0.45)

local StatusLbl = Instance.new("TextLabel")
StatusLbl.BackgroundTransparency = 1
StatusLbl.Position = UDim2.new(1, -120, 0, 0)
StatusLbl.Size = UDim2.fromOffset(82, 38)
StatusLbl.Font = Enum.Font.GothamMedium
StatusLbl.TextSize = 10
StatusLbl.TextColor3 = THEME.TextMuted
StatusLbl.TextXAlignment = Enum.TextXAlignment.Right
StatusLbl.Text = "--ms"
StatusLbl.Parent = Header

local MinBtn = Instance.new("TextButton")
MinBtn.Position = UDim2.new(1, -30, 0, 8)
MinBtn.Size = UDim2.fromOffset(22, 22)
MinBtn.BackgroundColor3 = THEME.BgControl
MinBtn.Text = "—"
MinBtn.Font = Enum.Font.GothamBold
MinBtn.TextSize = 11
MinBtn.TextColor3 = THEME.TextMuted
MinBtn.AutoButtonColor = false
MinBtn.Parent = Header
addCorner(MinBtn, 5)

;(function()
    local dragging, dragStart, winStart = false, Vector2.zero, MainWin.Position
    Session.Bind(Header.InputBegan, function(inp: InputObject)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            dragStart = Vector2.new(inp.Position.X, inp.Position.Y)
            winStart = MainWin.Position
        end
    end)
    Session.Bind(UserInputService.InputChanged, function(inp: InputObject)
        if dragging and inp.UserInputType == Enum.UserInputType.MouseMovement then
            local delta = Vector2.new(inp.Position.X, inp.Position.Y) - dragStart
            MainWin.Position = UDim2.new(winStart.X.Scale, winStart.X.Offset + delta.X, winStart.Y.Scale, winStart.Y.Offset + delta.Y)
        end
    end)
    Session.Bind(UserInputService.InputEnded, function(inp: InputObject)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = false
        end
    end)
end)()

local FooterBar = Instance.new("Frame")
FooterBar.Position = UDim2.new(0, 0, 1, -24)
FooterBar.Size = UDim2.new(1, 0, 0, 24)
FooterBar.BackgroundColor3 = THEME.BgHeader
FooterBar.BackgroundTransparency = 0.08
FooterBar.BorderSizePixel = 0
FooterBar.Parent = MainWin

local FooterBorder = Instance.new("Frame")
FooterBorder.Size = UDim2.new(1, 0, 0, 1)
FooterBorder.BackgroundColor3 = THEME.Border
FooterBorder.BackgroundTransparency = 0.35
FooterBorder.BorderSizePixel = 0
FooterBorder.Parent = FooterBar

local BallStatusLbl = Instance.new("TextLabel")
BallStatusLbl.BackgroundTransparency = 1
BallStatusLbl.Position = UDim2.fromOffset(10, 0)
BallStatusLbl.Size = UDim2.new(1, -110, 1, 0)
BallStatusLbl.Font = Enum.Font.GothamMedium
BallStatusLbl.TextSize = 10
BallStatusLbl.TextColor3 = THEME.TextMuted
BallStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
BallStatusLbl.Text = "Parry: ACTIVE  |  Standby"
BallStatusLbl.Parent = FooterBar

local MenuKeyLbl = Instance.new("TextLabel")
MenuKeyLbl.BackgroundTransparency = 1
MenuKeyLbl.Position = UDim2.new(1, -104, 0, 0)
MenuKeyLbl.Size = UDim2.fromOffset(94, 24)
MenuKeyLbl.Font = Enum.Font.Gotham
MenuKeyLbl.TextSize = 10
MenuKeyLbl.TextColor3 = THEME.TextMuted
MenuKeyLbl.TextXAlignment = Enum.TextXAlignment.Right
MenuKeyLbl.Text = "RCtrl: Hide"
MenuKeyLbl.Parent = FooterBar

local PagesHost = Instance.new("Frame")
PagesHost.BackgroundTransparency = 1
PagesHost.Position = UDim2.fromOffset(8, 44)
PagesHost.Size = UDim2.new(1, -16, 1, -72)
PagesHost.Parent = MainWin

local RefreshCallbacks: { () -> () } = {}
local ListeningPicker: { Set: (BindValue) -> (), Refresh: () -> () }? = nil

local function makeColumnCard(parent: Instance, xScale: number, title: string): ScrollingFrame
    local card = Instance.new("Frame")
    card.Position = UDim2.new(xScale, xScale > 0 and 4 or 0, 0, 0)
    card.Size = UDim2.new(0.5, -4, 1, 0)
    card.BackgroundColor3 = THEME.BgCard
    card.BackgroundTransparency = 0.25
    card.Parent = parent
    addCorner(card, 8)
    addStroke(card, THEME.Border, 1, 0.35)

    local hdr = Instance.new("TextLabel")
    hdr.BackgroundTransparency = 1
    hdr.Position = UDim2.fromOffset(10, 6)
    hdr.Size = UDim2.new(1, -20, 0, 16)
    hdr.Font = Enum.Font.GothamBold
    hdr.TextSize = 10
    hdr.TextColor3 = THEME.Accent
    hdr.TextXAlignment = Enum.TextXAlignment.Left
    hdr.Text = title:upper()
    hdr.Parent = card

    local scroll = Instance.new("ScrollingFrame")
    scroll.BackgroundTransparency = 1
    scroll.Position = UDim2.fromOffset(4, 24)
    scroll.Size = UDim2.new(1, -8, 1, -28)
    scroll.CanvasSize = UDim2.fromOffset(0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.ScrollBarThickness = 2
    scroll.ScrollBarImageColor3 = THEME.Border
    scroll.BorderSizePixel = 0
    scroll.Parent = card

    local lay = Instance.new("UIListLayout")
    lay.Padding = UDim.new(0, 4)
    lay.SortOrder = Enum.SortOrder.LayoutOrder
    lay.Parent = scroll

    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 4)
    pad.PaddingRight = UDim.new(0, 4)
    pad.PaddingBottom = UDim.new(0, 6)
    pad.Parent = scroll

    return scroll
end

local function addToggle(parent: Instance, label: string, getFn: () -> boolean, setFn: (boolean) -> ())
    local row = Instance.new("TextButton")
    row.Size = UDim2.new(1, 0, 0, 22)
    row.BackgroundTransparency = 1
    row.Text = ""
    row.AutoButtonColor = false
    row.Parent = parent

    local txt = Instance.new("TextLabel")
    txt.BackgroundTransparency = 1
    txt.Position = UDim2.fromOffset(2, 0)
    txt.Size = UDim2.new(1, -34, 1, 0)
    txt.Font = Enum.Font.Gotham
    txt.TextSize = 11
    txt.TextColor3 = THEME.TextPrimary
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.Text = label
    txt.Parent = row

    local sw = Instance.new("Frame")
    sw.Position = UDim2.new(1, -30, 0.5, -7)
    sw.Size = UDim2.fromOffset(28, 14)
    sw.BackgroundColor3 = THEME.BgControl
    sw.Parent = row
    addCorner(sw, 7)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.fromOffset(10, 10)
    knob.Position = UDim2.fromOffset(2, 2)
    knob.BackgroundColor3 = THEME.TextPrimary
    knob.BorderSizePixel = 0
    knob.Parent = sw
    addCorner(knob, 5)

    local function sync(anim: boolean?)
        local on = getFn()
        local col = on and THEME.Accent or THEME.BgControl
        local pos = on and UDim2.fromOffset(16, 2) or UDim2.fromOffset(2, 2)
        txt.TextColor3 = on and THEME.TextPrimary or THEME.TextMuted
        if anim then
            TweenService:Create(sw, TweenInfo.new(0.12), { BackgroundColor3 = col }):Play()
            TweenService:Create(knob, TweenInfo.new(0.12), { Position = pos }):Play()
        else
            sw.BackgroundColor3 = col
            knob.Position = pos
        end
    end
    sync(false)
    table.insert(RefreshCallbacks, function() sync(false) end)

    Session.Bind(row.MouseButton1Click, function()
        setFn(not getFn())
        sync(true)
    end)
end

local function addSlider(parent: Instance, label: string, minV: number, maxV: number, stepV: number, fmt: string, getFn: () -> number, setFn: (number) -> ())
    local wrap = Instance.new("Frame")
    wrap.Size = UDim2.new(1, 0, 0, 30)
    wrap.BackgroundTransparency = 1
    wrap.Parent = parent

    local txt = Instance.new("TextLabel")
    txt.BackgroundTransparency = 1
    txt.Position = UDim2.fromOffset(2, 0)
    txt.Size = UDim2.new(1, -48, 0, 14)
    txt.Font = Enum.Font.Gotham
    txt.TextSize = 10
    txt.TextColor3 = THEME.TextMuted
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.Text = label
    txt.Parent = wrap

    local valLbl = Instance.new("TextLabel")
    valLbl.BackgroundTransparency = 1
    valLbl.Position = UDim2.new(1, -48, 0, 0)
    valLbl.Size = UDim2.fromOffset(46, 14)
    valLbl.Font = Enum.Font.GothamMedium
    valLbl.TextSize = 10
    valLbl.TextColor3 = THEME.Accent
    valLbl.TextXAlignment = Enum.TextXAlignment.Right
    valLbl.Parent = wrap

    local hitbox = Instance.new("TextButton")
    hitbox.Position = UDim2.fromOffset(0, 13)
    hitbox.Size = UDim2.new(1, 0, 0, 16)
    hitbox.BackgroundTransparency = 1
    hitbox.Text = ""
    hitbox.AutoButtonColor = false
    hitbox.Parent = wrap

    local track = Instance.new("Frame")
    track.Position = UDim2.fromOffset(2, 18)
    track.Size = UDim2.new(1, -4, 0, 6)
    track.BackgroundColor3 = THEME.BgControl
    track.Parent = wrap
    addCorner(track, 3)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.fromScale(0, 1)
    fill.BackgroundColor3 = THEME.Accent
    fill.BorderSizePixel = 0
    fill.Parent = track
    addCorner(fill, 3)

    local function sync()
        local v = math.clamp(getFn(), minV, maxV)
        local alpha = (v - minV) / math.max(maxV - minV, 1e-6)
        fill.Size = UDim2.fromScale(alpha, 1)
        valLbl.Text = string.format(fmt, v)
    end
    sync()
    table.insert(RefreshCallbacks, sync)

    local dragging = false
    local function applyX(px: number)
        local absX = track.AbsolutePosition.X
        local absW = math.max(track.AbsoluteSize.X, 1)
        local a = math.clamp((px - absX) / absW, 0, 1)
        local raw = minV + a * (maxV - minV)
        local snapped = math.floor(raw / stepV + 0.5) * stepV
        snapped = math.clamp(snapped, minV, maxV)
        setFn(snapped)
        sync()
    end

    Session.Bind(hitbox.InputBegan, function(inp: InputObject)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            applyX(inp.Position.X)
        end
    end)
    Session.Bind(UserInputService.InputChanged, function(inp: InputObject)
        if dragging and inp.UserInputType == Enum.UserInputType.MouseMovement then
            applyX(inp.Position.X)
        end
    end)
    Session.Bind(UserInputService.InputEnded, function(inp: InputObject)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = false
        end
    end)
end

local function addCycle(parent: Instance, label: string, options: { string }, getFn: () -> string, setFn: (string) -> ())
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 22)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local txt = Instance.new("TextLabel")
    txt.BackgroundTransparency = 1
    txt.Position = UDim2.fromOffset(2, 0)
    txt.Size = UDim2.new(0.48, 0, 1, 0)
    txt.Font = Enum.Font.Gotham
    txt.TextSize = 11
    txt.TextColor3 = THEME.TextMuted
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.Text = label
    txt.Parent = row

    local btn = Instance.new("TextButton")
    btn.Position = UDim2.new(0.48, 2, 0.5, -9)
    btn.Size = UDim2.new(0.52, -4, 0, 18)
    btn.BackgroundColor3 = THEME.BgControl
    btn.Font = Enum.Font.GothamMedium
    btn.TextSize = 10
    btn.TextColor3 = THEME.TextPrimary
    btn.TextTruncate = Enum.TextTruncate.AtEnd
    btn.AutoButtonColor = false
    btn.Parent = row
    addCorner(btn, 4)
    addStroke(btn, THEME.Border, 1, 0.45)

    local function sync()
        btn.Text = getFn()
    end
    sync()
    table.insert(RefreshCallbacks, sync)

    Session.Bind(btn.MouseButton1Click, function()
        local cur = getFn()
        local idx = 1
        for i, opt in ipairs(options) do
            if opt == cur then
                idx = (i % #options) + 1
                break
            end
        end
        setFn(options[idx])
        sync()
    end)
end

local function addKeybind(parent: Instance, label: string, getFn: () -> BindValue, setFn: (BindValue) -> ())
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 22)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local txt = Instance.new("TextLabel")
    txt.BackgroundTransparency = 1
    txt.Position = UDim2.fromOffset(2, 0)
    txt.Size = UDim2.new(0.56, 0, 1, 0)
    txt.Font = Enum.Font.Gotham
    txt.TextSize = 11
    txt.TextColor3 = THEME.TextMuted
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.Text = label
    txt.Parent = row

    local btn = Instance.new("TextButton")
    btn.Position = UDim2.new(0.56, 2, 0.5, -9)
    btn.Size = UDim2.new(0.44, -4, 0, 18)
    btn.BackgroundColor3 = THEME.BgControl
    btn.Font = Enum.Font.GothamMedium
    btn.TextSize = 10
    btn.TextColor3 = THEME.Accent
    btn.AutoButtonColor = false
    btn.Parent = row
    addCorner(btn, 4)
    addStroke(btn, THEME.Border, 1, 0.45)

    local function sync()
        btn.Text = formatBind(getFn())
    end
    sync()
    table.insert(RefreshCallbacks, sync)

    Session.Bind(btn.MouseButton1Click, function()
        btn.Text = "..."
        ListeningPicker = {
            Set = setFn,
            Refresh = sync,
        }
    end)
end

local ParryPage = Instance.new("Frame")
ParryPage.BackgroundTransparency = 1
ParryPage.Size = UDim2.fromScale(1, 1)
ParryPage.Visible = true
ParryPage.Parent = PagesHost

local CurvePage = Instance.new("Frame")
CurvePage.BackgroundTransparency = 1
CurvePage.Size = UDim2.fromScale(1, 1)
CurvePage.Visible = false
CurvePage.Parent = PagesHost

local VisualsPage = Instance.new("Frame")
VisualsPage.BackgroundTransparency = 1
VisualsPage.Size = UDim2.fromScale(1, 1)
VisualsPage.Visible = false
VisualsPage.Parent = PagesHost

local function makeTabButton(text: string, xOffset: number, active: boolean)
    local b = Instance.new("TextButton")
    b.Position = UDim2.fromOffset(xOffset, 2)
    b.Size = UDim2.fromOffset(53, 22)
    b.BackgroundColor3 = active and THEME.Accent or THEME.BgControl
    b.BackgroundTransparency = active and 0.12 or 1
    b.Font = Enum.Font.GothamBold
    b.TextSize = 10
    b.TextColor3 = active and THEME.BgMain or THEME.TextMuted
    b.Text = text
    b.AutoButtonColor = false
    b.Parent = TabHolder
    addCorner(b, 5)
    return b
end

local TabParryBtn = makeTabButton("Parry", 2, true)
local TabCurveBtn = makeTabButton("Curve", 57, false)
local TabVisBtn = makeTabButton("Visuals", 112, false)

local function selectTab(which: string)
    local tabs = {
        { Name = "Parry", Page = ParryPage, Btn = TabParryBtn },
        { Name = "Curve", Page = CurvePage, Btn = TabCurveBtn },
        { Name = "Visuals", Page = VisualsPage, Btn = TabVisBtn },
    }
    for _, t in ipairs(tabs) do
        local on = (t.Name == which)
        t.Page.Visible = on
        t.Btn.BackgroundColor3 = on and THEME.Accent or THEME.BgControl
        t.Btn.BackgroundTransparency = on and 0.12 or 1
        t.Btn.TextColor3 = on and THEME.BgMain or THEME.TextMuted
    end
end

Session.Bind(TabParryBtn.MouseButton1Click, function() selectTab("Parry") end)
Session.Bind(TabCurveBtn.MouseButton1Click, function() selectTab("Curve") end)
Session.Bind(TabVisBtn.MouseButton1Click, function() selectTab("Visuals") end)

-- Populate Tab 1: PARRY
local parryLeft = makeColumnCard(ParryPage, 0, "Auto Parry & Clash")
addToggle(parryLeft, "Auto Parry", function() return Config.Parry.Enabled end, function(v) Config.Parry.Enabled = v end)
addCycle(parryLeft, "Method", { "Auto", "Native", "Keypress" }, function() return Config.Parry.Method end, function(v) Config.Parry.Method = v end)
addCycle(parryLeft, "Mode", { "Always", "Hold", "Toggle" }, function() return Config.Parry.Mode end, function(v) Config.Parry.Mode = v end)
addKeybind(parryLeft, "Parry Key", function() return Config.Parry.Key end, function(k) Config.Parry.Key = k end)
addToggle(parryLeft, "Auto Spam / Clash", function() return Config.Parry.AutoSpam end, function(v) Config.Parry.AutoSpam = v end)
addKeybind(parryLeft, "Manual Spam Key", function() return Config.Parry.SpamKey end, function(k) Config.Parry.SpamKey = k end)
addToggle(parryLeft, "Require Target", function() return Config.Parry.RequireTargetLock end, function(v) Config.Parry.RequireTargetLock = v end)
addToggle(parryLeft, "Training Mode", function() return Config.Parry.TrainingBalls end, function(v) Config.Parry.TrainingBalls = v end)
addToggle(parryLeft, "Lobby / Dead Guard", function() return Config.Parry.LobbyCheck end, function(v) Config.Parry.LobbyCheck = v end)
addToggle(parryLeft, "Anti-Curve Filter", function() return Config.Parry.AntiCurve end, function(v) Config.Parry.AntiCurve = v end)
addToggle(parryLeft, "Close Failsafe", function() return Config.Parry.EmergencyFailsafe end, function(v) Config.Parry.EmergencyFailsafe = v end)

local parryRight = makeColumnCard(ParryPage, 0.5, "Precision Timing")
addToggle(parryRight, "Ping Compensation", function() return Config.Parry.PingComp end, function(v) Config.Parry.PingComp = v end)
addToggle(parryRight, "Accel + Curve Math", function() return Config.Parry.AccelCurve end, function(v) Config.Parry.AccelCurve = v end)
addSlider(parryRight, "Timing Offset", -60, 80, 1, "%+dms", function() return Config.Parry.TimingOffsetMs end, function(v) Config.Parry.TimingOffsetMs = v end)
addSlider(parryRight, "Trigger Window", 0.06, 0.36, 0.01, "%.2fs", function() return Config.Parry.TriggerWindowSec end, function(v) Config.Parry.TriggerWindowSec = v end)
addSlider(parryRight, "Ping Scale", 0.50, 1.40, 0.05, "%.2fx", function() return Config.Parry.PingFactor end, function(v) Config.Parry.PingFactor = v end)
addSlider(parryRight, "Curve Threshold", 0.20, 0.95, 0.02, "%.2f", function() return Config.Parry.CurveSensitivity end, function(v) Config.Parry.CurveSensitivity = v end)
addSlider(parryRight, "Clash Distance", 10, 45, 1, "%dm", function() return Config.Parry.SpamDistance end, function(v) Config.Parry.SpamDistance = v end)
addSlider(parryRight, "Spam Rate", 15, 60, 1, "%d Hz", function() return Config.Parry.SpamRateHz end, function(v) Config.Parry.SpamRateHz = v end)

-- Populate Tab 2: CURVE
local curveLeft = makeColumnCard(CurvePage, 0, "Aim & Curve Control")
addToggle(curveLeft, "Auto Curve / Aim", function() return Config.Curve.Enabled end, function(v) Config.Curve.Enabled = v end)
addCycle(curveLeft, "Curve Style", { "Smart Curve", "Straight", "High Up", "Down", "Left", "Right", "Backwards", "Random" }, function() return Config.Curve.Style end, function(v) Config.Curve.Style = v end)
addCycle(curveLeft, "Target", { "Closest", "Crosshair", "Farthest" }, function() return Config.Curve.TargetSelect end, function(v) Config.Curve.TargetSelect = v end)
addCycle(curveLeft, "Curve Method", { "Silent Remote", "Smooth Flick" }, function() return Config.Curve.Mode end, function(v) Config.Curve.Mode = v end)
addSlider(curveLeft, "Curve Strength", 0.10, 2.00, 0.05, "%.2fx", function() return Config.Curve.Strength end, function(v) Config.Curve.Strength = v end)
addSlider(curveLeft, "Upward Lift", -30, 120, 5, "%+d", function() return Config.Curve.UpwardLift end, function(v) Config.Curve.UpwardLift = v end)
addToggle(curveLeft, "Team / Ally Check", function() return Config.Curve.TeamCheck end, function(v) Config.Curve.TeamCheck = v end)

local curveRight = makeColumnCard(CurvePage, 0.5, "Ability & Follow")
addToggle(curveRight, "Auto Ability", function() return Config.Ability.AutoAbility end, function(v) Config.Ability.AutoAbility = v end)
addCycle(curveRight, "Trigger", { "Emergency", "Aggressive" }, function() return Config.Ability.TriggerMode end, function(v) Config.Ability.TriggerMode = v end)
addSlider(curveRight, "Cooldown Guard", 1.0, 15.0, 0.5, "%.1fs", function() return Config.Ability.CooldownSec end, function(v) Config.Ability.CooldownSec = v end)
addToggle(curveRight, "Follow Ball", function() return Config.Ability.FollowBall end, function(v) Config.Ability.FollowBall = v end)
addSlider(curveRight, "Follow Spacing", 12, 55, 1, "%dm", function() return Config.Ability.FollowDistance end, function(v) Config.Ability.FollowDistance = v end)
addToggle(curveRight, "Anti-AFK", function() return Config.Ability.AntiAFK end, function(v) Config.Ability.AntiAFK = v end)

-- Populate Tab 3: VISUALS
local visLeft = makeColumnCard(VisualsPage, 0, "Visualizer & Ball")
addToggle(visLeft, "Parry Range Ring", function() return Config.Visuals.ParryVisualizer end, function(v) Config.Visuals.ParryVisualizer = v end)
addSlider(visLeft, "Ring Smoothness", 24, 72, 4, "%d seg", function() return Config.Visuals.RingSegments end, function(v) Config.Visuals.RingSegments = v end)
addToggle(visLeft, "Ball Trajectory", function() return Config.Visuals.BallTrajectory end, function(v) Config.Visuals.BallTrajectory = v end)
addToggle(visLeft, "Ball Speed / TTI", function() return Config.Visuals.BallTelemetry end, function(v) Config.Visuals.BallTelemetry = v end)
addToggle(visLeft, "Curve Target Line", function() return Config.Visuals.CurveLine end, function(v) Config.Visuals.CurveLine = v end)
addToggle(visLeft, "Hide Parry FX", function() return Config.Visuals.HideParryFX end, function(v) Config.Visuals.HideParryFX = v end)

local visRight = makeColumnCard(VisualsPage, 0.5, "Clean Player ESP")
addToggle(visRight, "Player ESP", function() return Config.Visuals.EspEnabled end, function(v) Config.Visuals.EspEnabled = v end)
addCycle(visRight, "Box Style", { "Corner", "2D", "Off" }, function() return Config.Visuals.Box end, function(v) Config.Visuals.Box = v end)
addToggle(visRight, "Chams Highlights", function() return Config.Visuals.Highlights end, function(v) Config.Visuals.Highlights = v end)
addToggle(visRight, "Name & Target", function() return Config.Visuals.NameTag end, function(v) Config.Visuals.NameTag = v end)
addToggle(visRight, "Distance (m)", function() return Config.Visuals.Distance end, function(v) Config.Visuals.Distance = v end)
addToggle(visRight, "Ability & CD Tag", function() return Config.Visuals.AbilityTag end, function(v) Config.Visuals.AbilityTag = v end)
addToggle(visRight, "Tracers", function() return Config.Visuals.Tracers end, function(v) Config.Visuals.Tracers = v end)
addToggle(visRight, "Offscreen Arrows", function() return Config.Visuals.Arrows end, function(v) Config.Visuals.Arrows = v end)
addToggle(visRight, "Only Alive Players", function() return Config.Visuals.OnlyAlive end, function(v) Config.Visuals.OnlyAlive = v end)
addKeybind(visRight, "Menu Key", function() return Config.Settings.MenuKey end, function(k) Config.Settings.MenuKey = k; MenuKeyLbl.Text = formatBind(k) .. ": Hide" end)

local UnloadBtn = Instance.new("TextButton")
UnloadBtn.Size = UDim2.new(1, 0, 0, 22)
UnloadBtn.BackgroundColor3 = Color3.fromRGB(68, 24, 30)
UnloadBtn.Font = Enum.Font.GothamBold
UnloadBtn.TextSize = 10
UnloadBtn.TextColor3 = Color3.fromRGB(254, 202, 202)
UnloadBtn.Text = "Unload Script"
UnloadBtn.AutoButtonColor = false
UnloadBtn.Parent = visRight
addCorner(UnloadBtn, 5)
addStroke(UnloadBtn, Color3.fromRGB(153, 27, 27), 1, 0.2)
Session.Bind(UnloadBtn.MouseButton1Click, function() Session.Stop() end)

local MenuVisible = true
local function setMenuVisible(vis: boolean)
    MenuVisible = vis
    MainWin.Visible = vis
end
Session.Bind(MinBtn.MouseButton1Click, function() setMenuVisible(false) end)

-- ============================================================================
-- 8. STABILIZED, PIXEL-SNAPPED CLEAN PLAYER ESP POOL
-- ============================================================================
type EspEntry = {
    Draw: { [string]: any },
    Highlight: Highlight?,
    SmX: number?,
    SmY: number?,
    SmW: number?,
    SmH: number?,
}
local PlayerEsp: { [Player]: EspEntry } = {}

local function ensurePlayerEsp(plr: Player)
    if plr == LocalPlayer or PlayerEsp[plr] then return end
    local d: { [string]: any } = {
        BoxOut = newDraw("Square", { Visible = false, Filled = false, Thickness = 2.6, Color = THEME.OutlineDark, Transparency = drawTrans(0.75), ZIndex = 1 }),
        Box = newDraw("Square", { Visible = false, Filled = false, Thickness = 1.2, Transparency = drawTrans(0.92), ZIndex = 2 }),
        Name = newDraw("Text", { Visible = false, Size = 13, Center = true, Outline = true, OutlineColor = THEME.OutlineDark, Transparency = drawTrans(0.96), ZIndex = 3 }),
        Bottom = newDraw("Text", { Visible = false, Size = 11, Center = true, Outline = true, OutlineColor = THEME.OutlineDark, Transparency = drawTrans(0.90), ZIndex = 3 }),
        Tracer = newDraw("Line", { Visible = false, Thickness = 1.1, Transparency = drawTrans(0.65), ZIndex = 2 }),
        Arrow = newDraw("Triangle", { Visible = false, Filled = true, Thickness = 1, Transparency = drawTrans(0.80), ZIndex = 4 }),
    }
    for i = 1, 8 do
        d["CO" .. i] = newDraw("Line", { Visible = false, Thickness = 3.0, Color = THEME.OutlineDark, Transparency = drawTrans(0.72), ZIndex = 1 })
        d["C" .. i] = newDraw("Line", { Visible = false, Thickness = 1.4, Transparency = drawTrans(0.94), ZIndex = 2 })
    end
    PlayerEsp[plr] = {
        Draw = d,
        Highlight = nil,
        SmX = nil,
        SmY = nil,
        SmW = nil,
        SmH = nil,
    }
end

local function hideEspEntry(e: EspEntry, keepChams: boolean)
    for _, obj in pairs(e.Draw) do
        if obj then pcall(function() obj.Visible = false end) end
    end
    if not keepChams then
        e.SmX, e.SmY, e.SmW, e.SmH = nil, nil, nil, nil
        if e.Highlight then
            e.Highlight.Enabled = false
        end
    end
end

Session.Bind(Players.PlayerRemoving, function(plr: Player)
    local e = PlayerEsp[plr]
    if e then
        for _, obj in pairs(e.Draw) do
            if obj then pcall(function() obj:Remove() end) end
        end
        if e.Highlight then pcall(function() e.Highlight:Destroy() end) end
        PlayerEsp[plr] = nil
    end
    if CurrentCurveTarget == plr then
        CurrentCurveTarget = nil
    end
end)

-- ============================================================================
-- 9. INPUT HANDLING, SUB-FRAME PARRY LOOP & POST-CAMERA STABLE ESP
-- ============================================================================
Session.Bind(UserInputService.InputBegan, function(inp: InputObject, gp: boolean)
    local code: BindValue = (inp.KeyCode ~= Enum.KeyCode.Unknown) and inp.KeyCode or inp.UserInputType
    if ListeningPicker then
        if inp.UserInputType == Enum.UserInputType.MouseMovement then return end
        local p = ListeningPicker
        ListeningPicker = nil
        if code == Enum.KeyCode.Escape or code == Enum.KeyCode.Backspace then
            p.Set(Enum.KeyCode.Unknown)
        else
            p.Set(code)
        end
        p.Refresh()
        return
    end
    if UserInputService:GetFocusedTextBox() ~= nil then return end
    KeyHoldStates[code] = true

    if not gp and code == Config.Settings.MenuKey then
        setMenuVisible(not MenuVisible)
        return
    end
    if not gp and code ~= Enum.KeyCode.Unknown and code == Config.Parry.Key and Config.Parry.Mode == "Toggle" then
        ToggleStates.Parry = not (ToggleStates.Parry ~= false)
    end
    if code ~= Enum.KeyCode.Unknown and code == Config.Parry.SpamKey then
        ToggleStates.Spam = true
    end
end)

Session.Bind(UserInputService.InputEnded, function(inp: InputObject)
    local code: BindValue = (inp.KeyCode ~= Enum.KeyCode.Unknown) and inp.KeyCode or inp.UserInputType
    KeyHoldStates[code] = false
    if code ~= Enum.KeyCode.Unknown and code == Config.Parry.SpamKey then
        ToggleStates.Spam = false
    end
end)

Session.Bind(LocalPlayer.Idled, function()
    if Config.Ability.AntiAFK then
        pcall(function()
            local vu = game:GetService("VirtualUser")
            vu:CaptureController()
            vu:ClickButton2(Vector2.new())
        end)
    end
end)

Session.Bind(Workspace.DescendantAdded, function(d: Instance)
    if Config.Visuals.HideParryFX and (d:IsA("ParticleEmitter") or d:IsA("Trail")) then
        local nmLow = string.lower(d.Name)
        if string.find(nmLow, "parry", 1, true) or string.find(nmLow, "slash", 1, true) then
            pcall(function() (d :: any).Enabled = false end)
        end
    end
end)

local lastSpamTick = 0
local lastFollowTick = 0
local lastStatsTick = 0
local smoothedMyVel = Vector3.zero
local fpsAcc, fpsFrames = 0, 0
local activeBallTargetNames: { [string]: boolean } = {}
local FrameState = {
    PrimaryBall = nil :: Instance?,
    PrimaryPart = nil :: BasePart?,
    PrimaryVisualPart = nil :: BasePart?,
    PrimaryTrack = nil :: BallTrack?,
    PrimaryDist = math.huge,
    PrimaryTTI = math.huge,
    PrimaryReqRadius = 14.5,
    PrimaryTargeted = false,
    AutoClashActive = false,
    AutoClashHz = 0,
    AutoClashEnemyDist = math.huge,
    ParryActive = false,
    InMatch = true,
}

local function stepParryCombat()
    if not Session.IsAlive() then return end
    local cam = Workspace.CurrentCamera
    if not cam then return end
    local now = os.clock()

    local lpChar = LocalPlayer.Character
    local lpAlive, lpHum, lpRoot = BB.IsAliveModel(LocalPlayer, lpChar)
    local inMatch = (not Config.Parry.LobbyCheck) or BB.IsPlayerInAliveMatch(LocalPlayer)
    local parryActive = isParryModeActive()
    local pingSec = readSmoothedPingSec()

    FrameState.ParryActive = parryActive
    FrameState.InMatch = inMatch

    local balls = BB.GetActiveBalls()
    table.clear(activeBallTargetNames)

    for inst in pairs(BallTracks) do
        if not inst.Parent then
            BallTracks[inst] = nil
        end
    end

    local primaryBall: Instance? = nil
    local primaryPart: BasePart? = nil
    local primaryVisPart: BasePart? = nil
    local primaryTrack: BallTrack? = nil
    local primaryDist = math.huge
    local primaryTTI = math.huge
    local primaryReqRadius = 14.5
    local primaryTargeted = false
    local anyAutoClash = false
    local activeClashHz = 0

    local nearestEnemyDist = math.huge
    local nearestEnemyPlr: Player? = nil
    if lpAlive and lpRoot then
        nearestEnemyDist, nearestEnemyPlr = getNearestAliveEnemyDistance(lpRoot)
    end
    local spamHoldGlobal = isBindDown(Config.Parry.SpamKey) or ToggleStates.Spam
    if lpAlive and lpRoot and inMatch and spamHoldGlobal then
        local manualPeriod = 1 / math.clamp(Config.Parry.SpamRateHz, 15, 60)
        if (now - lastSpamTick) >= manualPeriod then
            lastSpamTick = now
            fireParryAction(cam, lpRoot, true)
        end
    end

    while #NativeDispatch.GlobalDeflectTimes > 0 and (now - NativeDispatch.GlobalDeflectTimes[1]) > 0.75 do
        table.remove(NativeDispatch.GlobalDeflectTimes, 1)
    end

    if lpAlive and lpRoot and inMatch then
        local myPos = lpRoot.Position
        local rawMyVel = lpRoot.AssemblyLinearVelocity
        if rawMyVel.X ~= rawMyVel.X or rawMyVel.Magnitude > 220 then
            rawMyVel = Vector3.zero
        end
        if smoothedMyVel.Magnitude > 2 and rawMyVel.Magnitude > 2 and rawMyVel.Unit:Dot(smoothedMyVel.Unit) < 0.5 then
            smoothedMyVel = rawMyVel
        else
            smoothedMyVel = smoothedMyVel:Lerp(rawMyVel, 0.72)
        end
        local myVel = smoothedMyVel

        for _, entry in ipairs(balls) do
            local inst, part = entry.Inst, entry.Part
            local track = sampleBallKinematics(inst, part, myPos, now)
            local tgtName = BB.GetBallTargetName(inst, part)
            if tgtName then
                activeBallTargetNames[tgtName] = true
            end

            -- Server ParrySuccess confirmation immediately re-arms volley if ball deflects back to us
            if NativeDispatch.ServerParryConfirmedAt > track.ConfirmedResetStamp then
                track.ConfirmedResetStamp = NativeDispatch.ServerParryConfirmedAt
                if tgtName ~= LocalPlayer.Name and tgtName ~= LocalPlayer.DisplayName then
                    track.ParriedVolley = false
                end
            end

            local toBall = track.LivePos - myPos
            local dist = toBall.Magnitude
            local dirToBall = (dist > 0.01) and (toBall / dist) or Vector3.new(0, 0, -1)
            local dotInward = (track.Speed > 2) and track.Vel.Unit:Dot(-dirToBall) or 0

            -- Relative kinematics: accurately handles walking toward, away from, jumping, or strafing past the ball
            local relVel = track.Vel - myVel
            local relSpeed = relVel.Magnitude
            local relApproachVel = relVel:Dot(-dirToBall)
            local relDotInward = (relSpeed > 1.5) and relVel.Unit:Dot(-dirToBall) or dotInward
            local recedingSpeed = math.max(0, -myVel:Dot(dirToBall))
            -- While running away/backpedaling, trust the ball's own inward vector so relDotInward flipping negative never blocks a real parry!
            local alignDot = (recedingSpeed > 4 and dotInward > relDotInward) and dotInward or relDotInward

            -- Reset volley lock as soon as ball itself deflects outward (never falsely triggered by backpedaling!)
            if track.ParriedVolley and dotInward < -0.18 and track.ApproachVel < -6 and (now - track.ParryFiredAt) > 0.05 then
                track.ParriedVolley = false
            end

            local isTargeted = BB.IsBallTargetingPlayer(inst, part, LocalPlayer, lpChar)
            local softApproach = (not Config.Parry.RequireTargetLock or entry.IsTraining) and (alignDot >= 0.85 and (relApproachVel > 12 or track.ApproachVel > 16))
            local relevant = isTargeted or softApproach

            -- Distance-adaptive contact envelope + server hurtbox lag compensation while walking backwards
            local appAccel = track.Accel:Dot(-dirToBall)
            local ballRadius = math.max(part.Size.X, part.Size.Y, part.Size.Z) * 0.5
            local rangeBonus = (LocalPlayer:GetAttribute("IncreasedParryRangeEnabled") == true) and 1.25 or 0
            local contactRadius = 5.4 + rangeBonus + ballRadius
            local backpedalLagPad = recedingSpeed * math.clamp(pingSec * 0.55, 0.015, 0.075)
            local effDist = math.max(dist - contactRadius - backpedalLagPad, 0)

            -- Detect multi-hit / supersonic ability states (e.g. Slashes of Fury ComboCounter, Raging Deflection, Force, Singularity)
            local isFuryMultiHit = (inst:FindFirstChild("ComboCounter") ~= nil)
                or (lpChar ~= nil and lpChar:FindFirstChild("FuryHighlight") ~= nil)
            local isSupersonic = (track.Speed >= 240 or relSpeed >= 240)
            local isExtremeSpeed = (track.Speed >= 420 or relSpeed >= 420)

            -- Continuous near (<=18m) -> far (>=70m) interpolation + extra safety margin at supersonic speed
            local farAlpha = math.clamp((dist - 18) / 52, 0, 1)
            local accelWeight = math.clamp(1 - (dist - 32) / 140, 0.32, 1.0)
            local speedLeadBoost = isExtremeSpeed and 0.042 or (isSupersonic and 0.024 or 0)
            local effectivePing = pingSec * (isSupersonic and (0.76 + 0.24 * farAlpha) or (0.58 + 0.42 * farAlpha))
            local baseWindow = Config.Parry.TriggerWindowSec * (0.86 + 0.14 * farAlpha) + speedLeadBoost
            local offsetSec = Config.Parry.TimingOffsetMs / 1000
            local triggerLimit = math.clamp(baseWindow + effectivePing + offsetSec, 0.04, 0.68)

            -- Floor closing speed during backpedaling so a homing ball closing onto your lagged server hitbox never triggers late
            local closingFloor = (recedingSpeed > 4) and (track.ApproachVel * 0.78) or (track.ApproachVel * 0.35)
            local effectiveClosingVel = math.max(relApproachVel, closingFloor)
            local dampedAccel = appAccel * accelWeight
            local linearTti = solveQuadraticTTI(effDist, effectiveClosingVel, dampedAccel)

            -- Relative straight CPA + Anti-Tunneling 3D Curved-Arc Intercept
            local relVelSq = relVel:Dot(relVel)
            local cpaTime = (relSpeed > 2 and relVelSq > 1)
                and math.clamp(-(toBall:Dot(relVel)) / relVelSq, 0, math.min(triggerLimit + 0.06, 0.42))
                or 0
            local cpaDist = (toBall + relVel * cpaTime).Magnitude

            local isCurvingNow = (track.TurnRate > 0.38) or (now < track.CurvedUntil) or (alignDot < 0.80)
            local curvedTti, curvedMinDist = math.huge, cpaDist
            if isCurvingNow or isSupersonic then
                curvedTti, curvedMinDist = simulateCurvedIntercept(
                    toBall,
                    track.Vel,
                    (recedingSpeed > 4) and (myVel * 0.35) or myVel,
                    track.AngVel,
                    track.Accel * accelWeight,
                    contactRadius + backpedalLagPad,
                    math.min(triggerLimit + 0.16, 0.44)
                )
            end
            local tti = (curvedTti < linearTti) and curvedTti or linearTti
            local effCpaDist = (isCurvingNow or isSupersonic) and math.min(cpaDist, curvedMinDist) or cpaDist

            -- Exact 3D distance at which the ball crosses into the sword strike window (expanded ceiling for 1000+ st/s balls!)
            local forwardClosing = math.max(effectiveClosingVel, 0)
            local accelTerm = 0.5 * math.max(dampedAccel, 0) * triggerLimit * triggerLimit
            local reqRadius = math.clamp(contactRadius + backpedalLagPad + forwardClosing * triggerLimit + accelTerm, 14.0, 650)
            local ringRadius = math.clamp(contactRadius + backpedalLagPad + math.max(effectiveClosingVel, track.Speed * 0.78) * triggerLimit + accelTerm * 0.5, 14.0, 650)

            if relevant and tti < primaryTTI then
                primaryTTI = tti
                primaryBall = inst
                primaryPart = part
                primaryVisPart = entry.VisualPart or part
                primaryTrack = track
                primaryDist = dist
                primaryReqRadius = reqRadius
                primaryTargeted = isTargeted
            elseif not primaryBall and dist < primaryDist then
                primaryBall = inst
                primaryPart = part
                primaryVisPart = entry.VisualPart or part
                primaryTrack = track
                primaryDist = dist
                primaryReqRadius = ringRadius
                primaryTargeted = isTargeted
            end

            -- Verified Auto-Clash / Spam Engine (runs EVEN on alternating frames when target briefly says opponent!)
            local meName = LocalPlayer.Name
            local meDisp = LocalPlayer.DisplayName
            local srcName = BB.GetBallSourceName(inst, part)
            local involvesMe = isTargeted or (srcName == meName or srcName == meDisp)
            local enemyInPair = (nearestEnemyPlr ~= nil) and (tgtName == nearestEnemyPlr.Name or srcName == nearestEnemyPlr.Name)
            local involCount = #track.InvolvedDeflects
            local lastGap = (involCount >= 2) and (track.InvolvedDeflects[involCount] - track.InvolvedDeflects[involCount - 1]) or math.huge
            local pairSpan3 = (involCount >= 3) and (track.InvolvedDeflects[involCount] - track.InvolvedDeflects[involCount - 2]) or math.huge
            local rapidTrueDuel = ((lastGap <= 0.34) and (now - track.InvolvedDeflects[involCount]) <= 0.42)
                or ((pairSpan3 <= 0.62) and (now - track.InvolvedDeflects[involCount]) <= 0.45)

            local clashSpeedRef = math.max(track.Speed, relSpeed)
            local clashDistCap = Config.Parry.SpamDistance + math.clamp(clashSpeedRef * 0.045, 0, 22)
            local ballInDuelZone = dist <= (clashDistCap + 8)
            local enemyCloseNow = (nearestEnemyDist <= clashDistCap)
            local ultraCloseRapid = (clashSpeedRef >= 52) and (
                (enemyInPair and nearestEnemyDist <= 18.5)
                or (involvesMe and nearestEnemyDist <= 13.0)
            )

            -- Clear clash latch instantly if enemy backs away, dies, or ball leaves to a 3rd player far away
            local thirdPartyBreak = (not involvesMe) and (not enemyInPair) and (dist > clashDistCap + 10)
            if thirdPartyBreak or nearestEnemyDist > (clashDistCap + 7) then
                track.ClashUntil = 0
            elseif Config.Parry.AutoSpam and parryActive and enemyCloseNow and ballInDuelZone and (rapidTrueDuel or ultraCloseRapid) then
                -- Smooth hysteresis latch prevents rapid ON/OFF chatter during borderline clashes
                track.ClashUntil = now + 0.24
            end

            local autoClashNow = Config.Parry.AutoSpam
                and parryActive
                and (not spamHoldGlobal)
                and (now < track.ClashUntil)
                and (not thirdPartyBreak)
                and (nearestEnemyDist <= clashDistCap + 7)

            if autoClashNow then
                local maxHz = math.clamp(Config.Parry.SpamRateHz, 15, 60)
                local contactEst = math.max(nearestEnemyDist, 6) / math.max(clashSpeedRef, 42)
                local dynHz = math.clamp(math.floor(1 / math.clamp(contactEst * 0.40, 1 / maxHz, 1 / 24)), 24, maxHz)
                local dynPeriod = 1 / dynHz
                anyAutoClash = true
                if dynHz > activeClashHz then activeClashHz = dynHz end
                if (now - lastSpamTick) >= dynPeriod then
                    lastSpamTick = now
                    fireParryAction(cam, lpRoot, true)
                    track.ParryFiredAt = now
                    track.ParriedVolley = true
                end
            elseif parryActive and (not spamHoldGlobal) and relevant and (track.Speed > 1.5 or relSpeed > 4.0) then
                -- High-speed & Fury aware Anti-Curve guard: never stall supersonic shots waiting for DotRate!
                local criticalTime = isExtremeSpeed and (effectivePing + 0.145)
                    or (isSupersonic and (effectivePing + 0.115) or math.max(effectivePing + 0.068, 0.088))
                local curveSafe = true
                if Config.Parry.AntiCurve and not isExtremeSpeed and not isFuryMultiHit and tti > criticalTime then
                    local cpaAllowance = math.max(contactRadius + backpedalLagPad + 7.5 + farAlpha * 4.5, reqRadius * 0.48)
                    local bendingAway = (track.DotRate <= 0.08)
                    if isCurvingNow and bendingAway and effCpaDist > cpaAllowance and alignDot < Config.Parry.CurveSensitivity then
                        curveSafe = false
                    elseif now < track.CurvedUntil and bendingAway and alignDot < Config.Parry.CurveSensitivity then
                        curveSafe = false
                    elseif effCpaDist > (cpaAllowance + 2.0) and alignDot < (Config.Parry.CurveSensitivity * (0.82 + 0.12 * farAlpha)) then
                        curveSafe = false
                    end
                end

                -- Faster re-arm failsafe for supersonic rallies & Slashes of Fury multi-hit combos
                local rearmDelay = isFuryMultiHit and 0.11 or (isSupersonic and 0.16 or 0.34)
                if track.ParriedVolley and Config.Parry.EmergencyFailsafe and (now - track.ParryFiredAt) > rearmDelay and (tti <= criticalTime or effDist <= (isSupersonic and 20.0 or 12.5)) then
                    track.ParriedVolley = false
                end

                if not track.ParriedVolley and curveSafe then
                    local straightAlign = (not isCurvingNow) and (alignDot >= (0.58 + 0.12 * farAlpha))
                    local inStrikeDist = (dist <= reqRadius) and (isExtremeSpeed or straightAlign or (curvedTti <= triggerLimit))
                    local closeGuarantee = (effDist <= (isSupersonic and 7.5 or 5.2) and (isTargeted or dotInward > 0.30) and (dotInward > 0.25 or track.ApproachVel > 2 or relApproachVel > 1 or curvedMinDist <= contactRadius + backpedalLagPad + 2.5))
                    if tti <= triggerLimit or inStrikeDist or closeGuarantee then
                        -- Force-unlock local SwordsController cooldown gate on supersonic rallies & Fury slashes
                        fireParryAction(cam, lpRoot, isSupersonic or isFuryMultiHit)
                        track.ParryFiredAt = now
                        track.ParriedVolley = true
                    end
                elseif Config.Ability.AutoAbility and track.ParriedVolley and (now - track.ParryFiredAt) < 0.36 then
                    if Config.Ability.TriggerMode == "Emergency" and tti <= (0.11 + effectivePing * 0.5) and dist < (isSupersonic and 36 or 19) then
                        fireAbilityAction()
                    end
                end

                if Config.Ability.AutoAbility and Config.Ability.TriggerMode == "Aggressive" and dist < math.max(26, reqRadius * 0.88) and isTargeted then
                    fireAbilityAction()
                end
            end

            if Config.Ability.FollowBall and lpHum and (now - lastFollowTick) >= 0.08 then
                lastFollowTick = now
                local manualMove = lpHum.MoveDirection.Magnitude > 0.15
                    or UserInputService:IsKeyDown(Enum.KeyCode.W)
                    or UserInputService:IsKeyDown(Enum.KeyCode.A)
                    or UserInputService:IsKeyDown(Enum.KeyCode.S)
                    or UserInputService:IsKeyDown(Enum.KeyCode.D)
                if not manualMove and primaryPart then
                    local delta = track.LivePos - myPos
                    local flatDelta = Vector3.new(delta.X, 0, delta.Z)
                    local fDist = flatDelta.Magnitude
                    if fDist > Config.Ability.FollowDistance + 4 then
                        local dest = myPos + flatDelta.Unit * (fDist - Config.Ability.FollowDistance)
                        lpHum:MoveTo(dest)
                    end
                end
            end
        end
    end

    FrameState.PrimaryBall = primaryBall
    FrameState.PrimaryPart = primaryPart
    FrameState.PrimaryVisualPart = primaryVisPart
    FrameState.PrimaryTrack = primaryTrack
    FrameState.PrimaryDist = primaryDist
    FrameState.PrimaryTTI = primaryTTI
    FrameState.PrimaryReqRadius = primaryReqRadius
    FrameState.PrimaryTargeted = primaryTargeted
    FrameState.AutoClashActive = anyAutoClash
    FrameState.AutoClashHz = activeClashHz
    FrameState.AutoClashEnemyDist = nearestEnemyDist
end

local function stepVisualsAndEsp(dt: number)
    if not Session.IsAlive() then return end
    local cam = Workspace.CurrentCamera
    if not cam then return end
    local vp = cam.ViewportSize
    if vp.X <= 1 or vp.Y <= 1 then return end
    local now = os.clock()

    local lpChar = LocalPlayer.Character
    local lpAlive, _, lpRoot = BB.IsAliveModel(LocalPlayer, lpChar)
    local inMatch = FrameState.InMatch
    local parryActive = FrameState.ParryActive
    local primaryBall = FrameState.PrimaryBall
    local primaryVisPart = FrameState.PrimaryVisualPart
    local primaryTrack = FrameState.PrimaryTrack
    local primaryTTI = FrameState.PrimaryTTI
    local primaryReqRadius = FrameState.PrimaryReqRadius
    local primaryTargeted = FrameState.PrimaryTargeted

    -- 1. Smoothly Interpolated 3D Parry Range Ring
    if Config.Visuals.ParryVisualizer and lpAlive and lpRoot and inMatch then
        local segs = math.clamp(math.floor(Config.Visuals.RingSegments / 4) * 4, 24, 72)
        ensureRingLines(segs)
        local targetRad = math.clamp(primaryTrack and primaryReqRadius or 14.5, 11, 95)
        displayRingRadius = displayRingRadius + (targetRad - displayRingRadius) * math.clamp(dt * 18, 0.12, 1.0)

        local rColor: Color3
        if primaryTargeted then
            rColor = (FrameState.PrimaryDist <= (primaryReqRadius * 1.18)) and THEME.Danger or THEME.Warn
        else
            rColor = parryActive and THEME.Accent or THEME.TextMuted
        end
        local baseY = lpRoot.Position.Y - 2.7
        local pts2D: { Vector2? } = table.create(segs + 1)
        for i = 0, segs do
            local ang = (i / segs) * (math.pi * 2)
            local wp = Vector3.new(
                lpRoot.Position.X + math.cos(ang) * displayRingRadius,
                baseY,
                lpRoot.Position.Z + math.sin(ang) * displayRingRadius
            )
            local sp = cam:WorldToViewportPoint(wp)
            if sp.Z > 0.35 then
                pts2D[i + 1] = Vector2.new(sp.X, sp.Y)
            else
                pts2D[i + 1] = nil
            end
        end
        for i = 1, segs do
            local ln = RingPool[i]
            local a = pts2D[i]
            local b = pts2D[i + 1]
            if ln then
                if a and b then
                    ln.From = a
                    ln.To = b
                    ln.Color = rColor
                    ln.Visible = true
                else
                    ln.Visible = false
                end
            end
        end
    else
        for _, ln in ipairs(RingPool) do
            if ln then ln.Visible = false end
        end
    end

    -- 2. Smooth Ball Trajectory & Telemetry (uses interpolated visual ball or dead-reckoned LivePos, zero 20Hz stutter!)
    if primaryTrack and primaryBall and primaryBall.Parent then
        local renderBallPos = (primaryVisPart and primaryVisPart.Parent) and primaryVisPart.Position or primaryTrack.LivePos
        local bSp, bOn = cam:WorldToViewportPoint(renderBallPos)
        if Config.Visuals.BallTrajectory and bSp.Z > 0.35 and primaryTrack.Speed > 3 then
            local horizon = math.clamp(math.min(primaryTTI, 0.34), 0.08, 0.34)
            local endPos = primaryTrack.LivePos
            local simVel = primaryTrack.Vel
            local simOmega = (primaryTrack.TurnRate > 0.20)
                and (primaryTrack.AngVel.Unit * math.min(primaryTrack.TurnRate, 2.6))
                or Vector3.zero
            local subDt = horizon / 4
            for _ = 1, 4 do
                if simOmega ~= Vector3.zero then
                    local vMid = simVel + simOmega:Cross(simVel) * (subDt * 0.5)
                    simVel = vMid + simOmega:Cross(vMid) * (subDt * 0.5)
                end
                simVel = simVel + primaryTrack.Accel * (subDt * 0.45)
                endPos = endPos + simVel * subDt
            end
            local eSp = cam:WorldToViewportPoint(endPos)
            if eSp.Z > 0.35 then
                if BallTrajLine then
                    BallTrajLine.From = Vector2.new(bSp.X, bSp.Y)
                    BallTrajLine.To = Vector2.new(eSp.X, eSp.Y)
                    BallTrajLine.Color = primaryTargeted and THEME.Danger or THEME.AccentGlow
                    BallTrajLine.Visible = true
                end
                if BallImpDot then
                    BallImpDot.Position = Vector2.new(eSp.X, eSp.Y)
                    BallImpDot.Color = primaryTargeted and THEME.Danger or THEME.Warn
                    BallImpDot.Visible = true
                end
            else
                if BallTrajLine then BallTrajLine.Visible = false end
                if BallImpDot then BallImpDot.Visible = false end
            end
        else
            if BallTrajLine then BallTrajLine.Visible = false end
            if BallImpDot then BallImpDot.Visible = false end
        end

        if BallInfoTxt then
            if Config.Visuals.BallTelemetry and bOn and bSp.Z > 0.35 then
                local ttiStr = (primaryTTI < 10) and string.format("%.2fs", primaryTTI) or "--"
                local distStr = (FrameState.PrimaryDist < 500) and string.format("%.0f/%.0fm", FrameState.PrimaryDist, primaryReqRadius) or "--"
                local curveTag = (primaryTrack.TurnRate > 0.45) and " [CRV]" or ""
                BallInfoTxt.Text = string.format("%s · %.0f st/s · %s%s", distStr, primaryTrack.Speed, ttiStr, curveTag)
                BallInfoTxt.Color = primaryTargeted and ((FrameState.PrimaryDist <= primaryReqRadius * 1.18) and THEME.Danger or THEME.Warn) or THEME.TextPrimary
                BallInfoTxt.Position = Vector2.new(math.floor(bSp.X + 0.5), math.floor(bSp.Y - 22 + 0.5))
                BallInfoTxt.Visible = true
            else
                BallInfoTxt.Visible = false
            end
        end
    else
        if BallTrajLine then BallTrajLine.Visible = false end
        if BallImpDot then BallImpDot.Visible = false end
        if BallInfoTxt then BallInfoTxt.Visible = false end
    end

    if CurveLineDraw then
        if Config.Visuals.CurveLine and Config.Curve.Enabled and lpAlive and lpRoot and inMatch then
            local ePlr, eRoot = pickCurveTargetEnemy(cam, lpRoot)
            if ePlr and eRoot then
                local pA = cam:WorldToViewportPoint(lpRoot.Position)
                local pB = cam:WorldToViewportPoint(eRoot.Position)
                if pA.Z > 0.35 and pB.Z > 0.35 then
                    CurveLineDraw.From = Vector2.new(pA.X, pA.Y)
                    CurveLineDraw.To = Vector2.new(pB.X, pB.Y)
                    CurveLineDraw.Visible = true
                else
                    CurveLineDraw.Visible = false
                end
            else
                CurveLineDraw.Visible = false
            end
        else
            CurveLineDraw.Visible = false
        end
    end

    -- 3. Clean, Perspective-True, Pixel-Stabilized Player ESP
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and not PlayerEsp[p] then
            ensurePlayerEsp(p)
        end
    end

    local camPos = cam.CFrame.Position
    local boxAlpha = math.clamp(dt * 38, 0.38, 1.0)

    for plr, entry in pairs(PlayerEsp) do
        local ch = plr.Character
        local okA, _, rt = BB.IsAliveModel(plr, ch)
        local aliveInMatch = (not Config.Visuals.OnlyAlive) or BB.IsCharacterInAliveFolder(ch)
        if not Config.Visuals.EspEnabled or not okA or not ch or not rt or not aliveInMatch then
            hideEspEntry(entry, false)
            continue
        end
        local dist = (rt.Position - camPos).Magnitude
        if dist > Config.Visuals.MaxDistance then
            hideEspEntry(entry, false)
            continue
        end

        -- Strict target detection (never confuses ParryHighlight cooldown with incoming ball target!)
        local isTarget = (activeBallTargetNames[plr.Name] == true) or BB.HasTrueTargetHighlight(ch)
        local onParryCD = (not isTarget) and BB.IsOnParryCooldown(ch)
        local isAlly = BB.IsAlly(plr)

        local col: Color3
        if isTarget then
            col = THEME.Danger
        elseif isAlly then
            col = THEME.Success
        elseif onParryCD then
            col = THEME.Warn
        else
            col = THEME.EspNeutral
        end

        if Config.Visuals.Highlights then
            if not entry.Highlight or entry.Highlight.Parent ~= ch then
                if entry.Highlight then pcall(function() entry.Highlight:Destroy() end) end
                local hl = Instance.new("Highlight")
                hl.Name = "DeltaBB_Chams"
                hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                hl.FillTransparency = 0.78
                hl.OutlineTransparency = 0.22
                hl.Adornee = ch
                hl.Parent = ch
                entry.Highlight = hl
            end
            entry.Highlight.FillColor = col
            entry.Highlight.OutlineColor = col
            entry.Highlight.Enabled = true
        elseif entry.Highlight then
            entry.Highlight.Enabled = false
        end

        local rootPos = rt.Position
        local sp, onScr = cam:WorldToViewportPoint(rootPos)
        local d = entry.Draw
        if not onScr or sp.Z <= 0.35 then
            hideEspEntry(entry, Config.Visuals.Highlights)
            if Config.Visuals.Arrows and d.Arrow and (isTarget or dist <= 110) then
                local vCenter = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
                local dir2 = Vector2.new(sp.X - vCenter.X, sp.Y - vCenter.Y)
                if sp.Z < 0 then dir2 = -dir2 end
                if dir2.Magnitude > 1 then
                    dir2 = dir2.Unit
                    local tip = vCenter + dir2 * math.min(vp.X, vp.Y) * 0.41
                    local perp = Vector2.new(-dir2.Y, dir2.X)
                    d.Arrow.PointA = tip
                    d.Arrow.PointB = tip - dir2 * 10 + perp * 5
                    d.Arrow.PointC = tip - dir2 * 10 - perp * 5
                    d.Arrow.Color = col
                    d.Arrow.Visible = true
                end
            end
            continue
        end
        if d.Arrow then d.Arrow.Visible = false end

        -- Perspective-accurate world vertical bounds anchored purely to HumanoidRootPart (immune to R6 Twirl/flip wobble)
        local topSp = cam:WorldToViewportPoint(rootPos + Vector3.new(0, 2.55, 0))
        local botSp = cam:WorldToViewportPoint(rootPos - Vector3.new(0, 2.95, 0))
        local rawTopY = math.min(topSp.Y, botSp.Y)
        local rawBotY = math.max(topSp.Y, botSp.Y)
        local rawH = math.clamp(rawBotY - rawTopY, 12, 420)
        local rawW = rawH * 0.58
        local rawX = (topSp.X + botSp.X) * 0.5 - rawW * 0.5
        local rawY = rawTopY

        -- Smooth sub-pixel transitions & snap to integer pixel coordinates for crisp flicker-free lines
        if not entry.SmX or math.abs(rawX - (entry.SmX :: number)) > 48 or math.abs(rawY - (entry.SmY :: number)) > 48 then
            entry.SmX, entry.SmY, entry.SmW, entry.SmH = rawX, rawY, rawW, rawH
        else
            entry.SmX = (entry.SmX :: number) + (rawX - (entry.SmX :: number)) * boxAlpha
            entry.SmY = (entry.SmY :: number) + (rawY - (entry.SmY :: number)) * boxAlpha
            entry.SmW = (entry.SmW :: number) + (rawW - (entry.SmW :: number)) * boxAlpha
            entry.SmH = (entry.SmH :: number) + (rawH - (entry.SmH :: number)) * boxAlpha
        end

        local bx = math.floor((entry.SmX :: number) + 0.5)
        local by = math.floor((entry.SmY :: number) + 0.5)
        local bw = math.max(math.floor((entry.SmW :: number) + 0.5), 8)
        local bh = math.max(math.floor((entry.SmH :: number) + 0.5), 12)
        local cx = math.floor(bx + bw * 0.5 + 0.5)

        if Config.Visuals.Box == "2D" and d.Box and d.BoxOut then
            d.BoxOut.Position = Vector2.new(bx, by)
            d.BoxOut.Size = Vector2.new(bw, bh)
            d.BoxOut.Visible = true
            d.Box.Position = Vector2.new(bx, by)
            d.Box.Size = Vector2.new(bw, bh)
            d.Box.Color = col
            d.Box.Visible = true
            for i = 1, 8 do
                if d["C" .. i] then d["C" .. i].Visible = false end
                if d["CO" .. i] then d["CO" .. i].Visible = false end
            end
        elseif Config.Visuals.Box == "Corner" then
            if d.Box then d.Box.Visible = false end
            if d.BoxOut then d.BoxOut.Visible = false end
            local cw = math.max(math.floor(bw * 0.24 + 0.5), 4)
            local chLen = math.max(math.floor(bh * 0.20 + 0.5), 4)
            local segs = {
                { Vector2.new(bx, by), Vector2.new(bx + cw, by) },
                { Vector2.new(bx, by), Vector2.new(bx, by + chLen) },
                { Vector2.new(bx + bw, by), Vector2.new(bx + bw - cw, by) },
                { Vector2.new(bx + bw, by), Vector2.new(bx + bw, by + chLen) },
                { Vector2.new(bx, by + bh), Vector2.new(bx + cw, by + bh) },
                { Vector2.new(bx, by + bh), Vector2.new(bx, by + bh - chLen) },
                { Vector2.new(bx + bw, by + bh), Vector2.new(bx + bw - cw, by + bh) },
                { Vector2.new(bx + bw, by + bh), Vector2.new(bx + bw, by + bh - chLen) },
            }
            for i, s in ipairs(segs) do
                local lo = d["CO" .. i]
                local ln = d["C" .. i]
                if lo then
                    lo.From = s[1]
                    lo.To = s[2]
                    lo.Visible = true
                end
                if ln then
                    ln.From = s[1]
                    ln.To = s[2]
                    ln.Color = col
                    ln.Visible = true
                end
            end
        else
            if d.Box then d.Box.Visible = false end
            if d.BoxOut then d.BoxOut.Visible = false end
            for i = 1, 8 do
                if d["C" .. i] then d["C" .. i].Visible = false end
                if d["CO" .. i] then d["CO" .. i].Visible = false end
            end
        end

        if Config.Visuals.NameTag and d.Name then
            local prefix = isTarget and "● " or ""
            d.Name.Text = prefix .. plr.DisplayName
            d.Name.Color = isTarget and THEME.Danger or (isAlly and THEME.Success or THEME.TextPrimary)
            d.Name.Position = Vector2.new(cx, by - 16)
            d.Name.Visible = true
        elseif d.Name then
            d.Name.Visible = false
        end

        if d.Bottom then
            local parts: { string } = {}
            if Config.Visuals.Distance then
                table.insert(parts, string.format("%dm", math.floor(dist + 0.5)))
            end
            if Config.Visuals.AbilityTag then
                if onParryCD then
                    table.insert(parts, "CD")
                end
                local ab = plr:GetAttribute("CurrentlyEquippedAbility")
                if type(ab) == "string" and ab ~= "" then
                    table.insert(parts, ab)
                end
            end
            if #parts > 0 then
                d.Bottom.Text = table.concat(parts, " · ")
                d.Bottom.Color = onParryCD and THEME.Warn or THEME.EspSubText
                d.Bottom.Position = Vector2.new(cx, by + bh + 3)
                d.Bottom.Visible = true
            else
                d.Bottom.Visible = false
            end
        end

        if Config.Visuals.Tracers and d.Tracer then
            d.Tracer.From = Vector2.new(math.floor(vp.X * 0.5 + 0.5), vp.Y)
            d.Tracer.To = Vector2.new(cx, by + bh)
            d.Tracer.Color = col
            d.Tracer.Visible = true
        elseif d.Tracer then
            d.Tracer.Visible = false
        end
    end

    -- 4. Header & Footer Telemetry (~4 Hz)
    fpsAcc += dt
    fpsFrames += 1
    if (now - lastStatsTick) >= 0.25 then
        local fps = math.floor(fpsFrames / math.max(fpsAcc, 0.001) + 0.5)
        fpsAcc, fpsFrames, lastStatsTick = 0, 0, now
        StatusLbl.Text = string.format("%d FPS · %.0fms", fps, smoothedPingMs)

        local nativeReady = (NativeDispatch.BlockBtn ~= nil or NativeDispatch.SwordsBlockFn ~= nil)
        local modeTag = nativeReady and "Native PRY" or "Key F"
        local spamHold = isBindDown(Config.Parry.SpamKey) or ToggleStates.Spam
        if spamHold then
            BallStatusLbl.Text = string.format("MANUAL SPAM · %d Hz", math.clamp(Config.Parry.SpamRateHz, 15, 60))
            BallStatusLbl.TextColor3 = THEME.Danger
        elseif FrameState.AutoClashActive then
            BallStatusLbl.Text = string.format("AUTO CLASH · %d Hz (%.0fm)", FrameState.AutoClashHz, FrameState.AutoClashEnemyDist)
            BallStatusLbl.TextColor3 = THEME.Danger
        elseif not parryActive then
            BallStatusLbl.Text = "Parry: Standby"
            BallStatusLbl.TextColor3 = THEME.TextMuted
        elseif not inMatch then
            BallStatusLbl.Text = string.format("Parry: READY (%s · Spectating)", modeTag)
            BallStatusLbl.TextColor3 = THEME.Success
        elseif primaryBall and primaryTrack then
            local ttiTxt = (primaryTTI < 10) and string.format("%.2fs", primaryTTI) or "--"
            if primaryTargeted then
                BallStatusLbl.Text = string.format("INCOMING %.0f st/s · TTI %s", primaryTrack.Speed, ttiTxt)
                BallStatusLbl.TextColor3 = THEME.Danger
            else
                BallStatusLbl.Text = string.format("Track: %.0f st/s · %s", primaryTrack.Speed, modeTag)
                BallStatusLbl.TextColor3 = THEME.Accent
            end
        else
            BallStatusLbl.Text = string.format("Parry: ACTIVE (%s)", modeTag)
            BallStatusLbl.TextColor3 = THEME.Success
        end
    end
end

-- Post-physics Heartbeat + Post-camera BindToRenderStep (zero camera lag / zero ESP jitter!)
Session.Bind(RunService.Heartbeat, stepParryCombat)

pcall(RunService.UnbindFromRenderStep, RunService, "DeltaBladeBallRender")
RunService:BindToRenderStep("DeltaBladeBallRender", Enum.RenderPriority.Last.Value, function(dt: number)
    if not Session.IsAlive() then return end
    stepParryCombat()
    stepVisualsAndEsp(dt)
end)

Session.OnStop(function()
    pcall(RunService.UnbindFromRenderStep, RunService, "DeltaBladeBallRender")
    for _, e in pairs(PlayerEsp) do
        for _, obj in pairs(e.Draw) do
            if obj then pcall(function() obj:Remove() end) end
        end
        if e.Highlight then pcall(function() e.Highlight:Destroy() end) end
    end
    table.clear(PlayerEsp)
    for _, ln in ipairs(RingPool) do
        if ln then pcall(function() ln:Remove() end) end
    end
    table.clear(RingPool)
    for _, obj in ipairs({ BallTrajLine, BallImpDot, BallInfoTxt, CurveLineDraw }) do
        if obj then pcall(function() obj:Remove() end) end
    end
end)
