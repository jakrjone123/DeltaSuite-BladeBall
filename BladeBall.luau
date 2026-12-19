--!strict
--[[
    Delta Suite — Blade Ball (Precision Auto Parry + Clash Spam + Curve Aim + Visualizer + Player ESP)
    Compact Obsidian Tactical UI (472 x 396 px) | Closed-Form Quadratic TTI & CPA Trajectory Engine
]]

-- ============================================================================
-- 1. SERVICES, ENVIRONMENT & LIFECYCLE
-- ============================================================================
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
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
-- 2. CONFIGURATION
-- ============================================================================
export type BindValue = Enum.KeyCode | Enum.UserInputType

local Config = {
    Parry = {
        Enabled = true,
        Method = "Auto", -- Auto | Remote | Keypress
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
        TimingOffsetMs = 8, -- -60 .. +80 ms fine calibration
        TriggerWindowSec = 0.17, -- 0.08 .. 0.38 s base parry arrival window
        PingFactor = 1.00, -- 0.50 .. 1.40 x RTT compensation
        CurveSensitivity = 0.65, -- 0.20 .. 0.95 inward dot threshold
        SpamDistance = 24, -- 10 .. 45 studs dynamic clash threshold
        SpamRateHz = 42, -- 15 .. 60 Hz clash cadence
    },
    Curve = {
        Enabled = true,
        Style = "Smart Curve", -- Smart Curve | Straight | High Up | Down | Left | Right | Backwards | Random
        TargetSelect = "Closest", -- Closest | Crosshair | Lowest Dist | Farthest
        Mode = "Silent Remote", -- Silent Remote | Smooth Flick
        Strength = 1.00, -- 0.10 .. 2.00 x
        UpwardLift = 25, -- -30 .. 120 deg/stud lift bias
        TeamCheck = false,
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
        CurveLine = true,
        HideParryFX = false,

        EspEnabled = true,
        Box = "Corner", -- Corner | 2D | Off
        Highlights = false,
        NameTag = true,
        Distance = true,
        Tracers = false,
        Arrows = true,
        OnlyAlive = true,
        MaxDistance = 3000,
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
-- 3. REMOTE DISCOVERY, PASSIVE SPY & ACTION DISPATCH
-- ============================================================================
local SpyState = rawget(Env, "__DeltaBBSpyState")
if type(SpyState) ~= "table" then
    SpyState = {
        ParryRemote = nil :: Instance?,
        ParryMethod = "FireServer",
        ParryTemplateArgs = nil :: { any }?,
        ParryTemplateN = 0,
        AbilityRemote = nil :: Instance?,
        AbilityArgs = nil :: { any }?,
        AbilityN = 0,
        HookInstalled = false,
        ActiveToken = 0,
    }
    Env.__DeltaBBSpyState = SpyState
end

local MyToken = (tonumber(SpyState.ActiveToken) or 0) + 1
SpyState.ActiveToken = MyToken

local function isValidRemoteInstance(inst: Instance?): boolean
    return typeof(inst) == "Instance"
        and inst.Parent ~= nil
        and (inst:IsA("RemoteEvent") or inst:IsA("UnreliableRemoteEvent") or inst:IsA("RemoteFunction"))
end

local function looksLikeParryRemoteName(name: string): boolean
    local low = string.lower(name)
    if string.find(low, "parry", 1, true) ~= nil
        or string.find(low, "deflect", 1, true) ~= nil
        or string.find(low, "block", 1, true) ~= nil
    then
        if string.find(low, "effect", 1, true) == nil
            and string.find(low, "sound", 1, true) == nil
            and string.find(low, "vfx", 1, true) == nil
            and string.find(low, "ui", 1, true) == nil
            and string.find(low, "shop", 1, true) == nil
            and string.find(low, "skin", 1, true) == nil
            and string.find(low, "crate", 1, true) == nil
        then
            return true
        end
    end
    return false
end

local function scanRemotes()
    if not isValidRemoteInstance(SpyState.ParryRemote) then
        SpyState.ParryRemote = nil
        local bestScore = -1
        local bestRemote: Instance? = nil
        local roots: { Instance } = { ReplicatedStorage }
        pcall(function() table.insert(roots, game:GetService("SocialService")) end)
        pcall(function() table.insert(roots, game:GetService("AdService")) end)

        for _, root in ipairs(roots) do
            for _, d in ipairs(root:GetDescendants()) do
                if d:IsA("RemoteEvent") or d:IsA("UnreliableRemoteEvent") or d:IsA("RemoteFunction") then
                    local nm = d.Name
                    local low = string.lower(nm)
                    if nm == "ParryAttempt" then
                        bestRemote = d
                        bestScore = 100
                        break
                    elseif nm == "ParryButtonPress" then
                        if bestScore < 90 then
                            bestRemote = d
                            bestScore = 90
                        end
                    elseif looksLikeParryRemoteName(nm) then
                        local sc = 50
                        if string.find(low, "attempt", 1, true) then sc += 25 end
                        if string.find(low, "press", 1, true) then sc += 15 end
                        if d:IsA("RemoteEvent") then sc += 10 end
                        if sc > bestScore then
                            bestRemote = d
                            bestScore = sc
                        end
                    elseif not isValidRemoteInstance(SpyState.AbilityRemote) and (
                        string.find(low, "ability", 1, true) ~= nil
                        or string.find(low, "useability", 1, true) ~= nil
                    ) then
                        if string.find(low, "buy", 1, true) == nil
                            and string.find(low, "equip", 1, true) == nil
                            and string.find(low, "upgrade", 1, true) == nil
                            and string.find(low, "spin", 1, true) == nil
                        then
                            SpyState.AbilityRemote = d
                        end
                    end
                end
            end
            if bestScore >= 100 then break end
        end
        if bestRemote then
            SpyState.ParryRemote = bestRemote
            SpyState.ParryMethod = bestRemote:IsA("RemoteFunction") and "InvokeServer" or "FireServer"
        end
    end
end
scanRemotes()

-- Passive read-only remote learner (ZERO OP_NAMECALL inside __namecall; learns exact obfuscated Parry remotes on manual F/click)
if not SpyState.HookInstalled and type(hookmetamethod) == "function" and type(checkcaller) == "function" and type(getnamecallmethod) == "function" and type(newcclosure) == "function" then
    SpyState.HookInstalled = true
    pcall(function()
        local origNamecall
        origNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            if not checkcaller() and typeof(self) == "Instance" then
                local m = getnamecallmethod()
                if m == "FireServer" or m == "InvokeServer" then
                    local nm = self.Name
                    local low = string.lower(nm)
                    if string.find(low, "parry", 1, true) ~= nil or string.find(low, "deflect", 1, true) ~= nil then
                        if string.find(low, "effect", 1, true) == nil
                            and string.find(low, "sound", 1, true) == nil
                            and string.find(low, "vfx", 1, true) == nil
                        then
                            SpyState.ParryRemote = self
                            SpyState.ParryMethod = m
                            local pArgs = table.pack(...)
                            SpyState.ParryTemplateArgs = pArgs
                            SpyState.ParryTemplateN = pArgs.n
                        end
                    elseif string.find(low, "ability", 1, true) ~= nil and string.find(low, "use", 1, true) ~= nil then
                        SpyState.AbilityRemote = self
                        local aArgs = table.pack(...)
                        SpyState.AbilityArgs = aArgs
                        SpyState.AbilityN = aArgs.n
                    elseif ... ~= nil then
                        local firstArg = select(1, ...)
                        if type(firstArg) == "number" and select("#", ...) >= 4 then
                            local secondArg = select(2, ...)
                            local thirdArg = select(3, ...)
                            if typeof(secondArg) == "CFrame" and type(thirdArg) == "table" then
                                SpyState.ParryRemote = self
                                SpyState.ParryMethod = m
                                local pArgs = table.pack(...)
                                SpyState.ParryTemplateArgs = pArgs
                                SpyState.ParryTemplateN = pArgs.n
                            end
                        end
                    end
                end
            end
            return origNamecall(self, ...)
        end))
    end)
end

-- ============================================================================
-- 4. BLADE BALL MATCH, PLAYER & CURVE SOLVER
-- ============================================================================
local BB = {}

function BB.IsPlayerInAliveMatch(plr: Player): boolean
    local aliveFolder = Workspace:FindFirstChild("Alive")
    if aliveFolder then
        if aliveFolder:FindFirstChild(plr.Name) ~= nil then
            return true
        end
        if plr.Character and plr.Character:IsDescendantOf(aliveFolder) then
            return true
        end
        return false
    end
    local deadFolder = Workspace:FindFirstChild("Dead")
    if deadFolder and (deadFolder:FindFirstChild(plr.Name) ~= nil or (plr.Character and plr.Character:IsDescendantOf(deadFolder))) then
        return false
    end
    return true
end

function BB.IsAliveModel(plr: Player, model: Model?): (boolean, Humanoid?, BasePart?)
    if not plr or not plr.Parent or not model or not model.Parent or not model:IsDescendantOf(Workspace) then
        return false, nil, nil
    end
    local hum = model:FindFirstChildOfClass("Humanoid")
    local root = (model:FindFirstChild("HumanoidRootPart") :: BasePart?)
        or model.PrimaryPart
        or (model:FindFirstChild("UpperTorso") :: BasePart?)
        or (model:FindFirstChild("Torso") :: BasePart?)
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

function BB.HasBladeBallTargetHighlight(char: Model?): boolean
    if not char then return false end
    for _, child in ipairs(char:GetChildren()) do
        if child:IsA("Highlight") and child.Name ~= "DeltaBB_Chams" and child.Enabled then
            local fc = child.FillColor
            local oc = child.OutlineColor
            if child.Name == "Highlight"
                or (fc.R > 0.70 and fc.G < 0.28 and fc.B < 0.28)
                or (oc.R > 0.70 and oc.G < 0.28 and oc.B < 0.28)
            then
                return true
            end
        end
    end
    return false
end

local function isRealBallInstance(inst: Instance): BasePart?
    local part: BasePart? = nil
    if inst:IsA("BasePart") then
        part = inst
    elseif inst:IsA("Model") then
        part = inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
    end
    if not part then
        return nil
    end
    local rbAttr = inst:GetAttribute("realBall")
    if rbAttr == nil and part ~= inst then
        rbAttr = part:GetAttribute("realBall")
    end
    if rbAttr ~= nil then
        return rbAttr == true and part or nil
    end
    local fakeAttr = inst:GetAttribute("Fake") or inst:GetAttribute("fakeBall")
    if fakeAttr == true then
        return nil
    end
    local nmLow = string.lower(inst.Name)
    if string.find(nmLow, "fake", 1, true) ~= nil or string.find(nmLow, "trail", 1, true) ~= nil then
        return nil
    end
    return part
end

function BB.GetActiveBalls(): { { Inst: Instance, Part: BasePart, IsTraining: boolean } }
    local result: { { Inst: Instance, Part: BasePart, IsTraining: boolean } } = {}
    local ballsFolder = Workspace:FindFirstChild("Balls")
    if ballsFolder then
        for _, child in ipairs(ballsFolder:GetChildren()) do
            local pt = isRealBallInstance(child)
            if pt then
                table.insert(result, { Inst = child, Part = pt, IsTraining = false })
            end
        end
    end
    if Config.Parry.TrainingBalls then
        local trFolder = Workspace:FindFirstChild("TrainingBalls") or Workspace:FindFirstChild("Training")
        if trFolder then
            for _, child in ipairs(trFolder:GetChildren()) do
                local pt = isRealBallInstance(child)
                if pt then
                    table.insert(result, { Inst = child, Part = pt, IsTraining = true })
                end
            end
        end
    end
    return result
end

function BB.GetBallTargetName(inst: Instance, part: BasePart): string?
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
    if tName then
        if tName == plr.Name or tName == plr.DisplayName or tName == tostring(plr.UserId) then
            return true
        end
        return false
    end
    if char and BB.HasBladeBallTargetHighlight(char) then
        return true
    end
    return false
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

-- Build Curve Aim Enemy & Camera/Screen Payloads
local CurrentCurveTarget: Player? = nil
local lastFlickClock = 0

local function pickCurveTargetEnemy(cam: Camera, myRoot: BasePart): (Player?, BasePart?)
    local aliveOnly = Config.Visuals.OnlyAlive
    local sel = Config.Curve.TargetSelect
    local camPos = cam.CFrame.Position
    local vp = cam.ViewportSize
    local center = Vector2.new(vp.X * 0.5, vp.Y * 0.5)

    local bestP: Player? = nil
    local bestRoot: BasePart? = nil
    local bestScore = (sel == "Farthest") and -math.huge or math.huge

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LocalPlayer then continue end
        if Config.Curve.TeamCheck and BB.IsAlly(plr) then continue end
        if aliveOnly and not BB.IsPlayerInAliveMatch(plr) then continue end
        local ch = plr.Character
        local okA, _, rt = BB.IsAliveModel(plr, ch)
        if not okA or not rt then continue end

        local dist = (rt.Position - myRoot.Position).Magnitude
        local score: number
        if sel == "Crosshair" then
            local sp, onScr = cam:WorldToViewportPoint(rt.Position)
            score = (onScr and sp.Z > 0.2) and (Vector2.new(sp.X, sp.Y) - center).Magnitude or (4000 + dist)
        elseif sel == "Farthest" then
            score = dist
        else
            score = dist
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

local function computeCurveCFrameAndScreenMap(cam: Camera, myRoot: BasePart): (CFrame, { [string]: Vector2 }, Vector2)
    local vp = cam.ViewportSize
    local scrCenter = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    local targetMap: { [string]: Vector2 } = {}

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character then
            local rt = plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
            if rt then
                local sp, onScr = cam:WorldToViewportPoint(rt.Position)
                if sp.Z > 0.1 and onScr then
                    targetMap[plr.Name] = Vector2.new(sp.X, sp.Y)
                end
            end
        end
    end

    if not Config.Curve.Enabled then
        return cam.CFrame, targetMap, scrCenter
    end

    local ePlr, eRoot = pickCurveTargetEnemy(cam, myRoot)
    if not eRoot then
        return cam.CFrame, targetMap, scrCenter
    end

    local camPos = cam.CFrame.Position
    local toEnemy = (eRoot.Position - camPos)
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
    local style = Config.Curve.Style

    local aimVec = fwd * dist + Vector3.new(0, (lift / 60) * dist * 0.35, 0)
    if style == "Smart Curve" then
        -- Perpendicular outward curve + adaptive vertical elevation at close clashes
        local sign = ((myRoot.Position.X + eRoot.Position.Z) % 2 >= 1) and 1 or -1
        local closeFactor = (dist < 28) and 1.35 or 0.75
        aimVec = fwd * dist
            + right * (sign * dist * 0.48 * str * closeFactor)
            + Vector3.new(0, math.max(lift, 28) * 0.45 * str, 0)
    elseif style == "High Up" then
        aimVec = fwd * dist + Vector3.new(0, dist * 0.85 * str + lift, 0)
    elseif style == "Down" then
        aimVec = fwd * dist - Vector3.new(0, dist * 0.65 * str, 0)
    elseif style == "Left" then
        aimVec = fwd * dist - right * (dist * 0.75 * str) + Vector3.new(0, lift * 0.25, 0)
    elseif style == "Right" then
        aimVec = fwd * dist + right * (dist * 0.75 * str) + Vector3.new(0, lift * 0.25, 0)
    elseif style == "Backwards" then
        aimVec = -fwd * dist + Vector3.new(0, lift * 0.35, 0)
    elseif style == "Random" then
        local ang = math.rad(math.random(-65, 65))
        local side = right * math.sin(ang) + Vector3.new(0, math.random(5, 45) / 60, 0)
        aimVec = (fwd * math.cos(ang) + side * str) * dist
    end

    local aimPoint = camPos + aimVec
    local curveCF = CFrame.lookAt(camPos, aimPoint)

    local eSp = cam:WorldToViewportPoint(eRoot.Position)
    local outVec2 = (eSp.Z > 0.1) and Vector2.new(eSp.X, eSp.Y) or scrCenter
    if ePlr then
        targetMap[ePlr.Name] = outVec2
    end

    return curveCF, targetMap, outVec2
end

local function fireParryAction(cam: Camera, myRoot: BasePart)
    local m = Config.Parry.Method
    if not isValidRemoteInstance(SpyState.ParryRemote) then
        scanRemotes()
    end

    local curveCF, targetMap, aim2D = computeCurveCFrameAndScreenMap(cam, myRoot)

    -- Optional brief Smooth Flick on camera without overwriting later mouse look
    if Config.Curve.Enabled and Config.Curve.Mode == "Smooth Flick" and (os.clock() - lastFlickClock) > 0.10 then
        lastFlickClock = os.clock()
        cam.CFrame = curveCF
    end

    local useRemote = (m == "Remote" or (m == "Auto" and isValidRemoteInstance(SpyState.ParryRemote)))
    if useRemote and isValidRemoteInstance(SpyState.ParryRemote) then
        local rem: any = SpyState.ParryRemote
        local nm = rem.Name
        if nm == "ParryAttempt" or (SpyState.ParryTemplateArgs and SpyState.ParryTemplateN >= 4) then
            local p1: any = 0.5
            local p5: any = false
            if SpyState.ParryTemplateArgs and SpyState.ParryTemplateN >= 4 then
                if type(SpyState.ParryTemplateArgs[1]) == "number" then p1 = SpyState.ParryTemplateArgs[1] end
                if type(SpyState.ParryTemplateArgs[5]) == "boolean" then p5 = SpyState.ParryTemplateArgs[5] end
            end
            pcall(function()
                if rem:IsA("RemoteFunction") then
                    task.spawn(function() pcall(rem.InvokeServer, rem, p1, curveCF, targetMap, aim2D, p5) end)
                else
                    rem:FireServer(p1, curveCF, targetMap, aim2D, p5)
                end
            end)
            return
        elseif SpyState.ParryTemplateArgs and SpyState.ParryTemplateN > 0 then
            local cloneArgs = {}
            for i = 1, SpyState.ParryTemplateN do
                local v = SpyState.ParryTemplateArgs[i]
                if typeof(v) == "CFrame" then
                    cloneArgs[i] = curveCF
                elseif typeof(v) == "Vector2" then
                    cloneArgs[i] = aim2D
                elseif type(v) == "table" and i == 3 then
                    cloneArgs[i] = targetMap
                else
                    cloneArgs[i] = v
                end
            end
            pcall(function()
                if rem:IsA("RemoteFunction") then
                    task.spawn(function() pcall(rem.InvokeServer, rem, table.unpack(cloneArgs, 1, SpyState.ParryTemplateN)) end)
                else
                    rem:FireServer(table.unpack(cloneArgs, 1, SpyState.ParryTemplateN))
                end
            end)
            return
        else
            pcall(function()
                if rem:IsA("RemoteFunction") then
                    task.spawn(function() pcall(rem.InvokeServer, rem) end)
                else
                    rem:FireServer()
                end
            end)
            return
        end
    end

    -- Fallback: Real hardware keypress (F) via VirtualInputManager or keypress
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
end

local lastAbilityAt = 0
local function fireAbilityAction()
    local now = os.clock()
    if (now - lastAbilityAt) < math.max(Config.Ability.CooldownSec, 0.8) then
        return
    end
    lastAbilityAt = now

    if isValidRemoteInstance(SpyState.AbilityRemote) then
        local aRem: any = SpyState.AbilityRemote
        if SpyState.AbilityArgs and SpyState.AbilityN > 0 then
            pcall(function()
                aRem:FireServer(table.unpack(SpyState.AbilityArgs, 1, SpyState.AbilityN))
            end)
            return
        else
            pcall(function() aRem:FireServer() end)
            return
        end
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
-- 5. ULTRA-PRECISION BALL KINEMATIC TRACKER, QUADRATIC TTI & CLASH ENGINE
-- ============================================================================
type BallTrack = {
    LastPos: Vector3,
    Vel: Vector3,
    PrevVel: Vector3,
    Accel: Vector3,
    Speed: number,
    ApproachVel: number,
    LastTime: number,
    LastTargetName: string?,
    LastSourceName: string?,
    ParriedVolley: boolean,
    ParryFiredAt: number,
    DeflectHistory: { number },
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
    if (now - lastPingClk) >= 0.015 then
        lastPingClk = now
        local okP, rawMs = pcall(function()
            return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
        end)
        if okP and type(rawMs) == "number" and rawMs == rawMs then
            local c = math.clamp(rawMs, 8, 500)
            pingRingIdx = (pingRingIdx % 3) + 1
            pingRing[pingRingIdx] = c
            if pingRingCount < 3 then pingRingCount += 1 end
            local med = (pingRingCount >= 3) and median3(pingRing[1], pingRing[2], pingRing[3]) or c
            smoothedPingMs = smoothedPingMs + (med - smoothedPingMs) * 0.28
        end
    end
    return math.clamp((smoothedPingMs / 1000) * math.clamp(Config.Parry.PingFactor, 0.2, 1.8), 0.005, 0.42)
end

local function sampleBallKinematics(inst: Instance, part: BasePart, targetPos: Vector3, now: number): BallTrack
    local pos = part.Position
    local rawAsmVel = part.AssemblyLinearVelocity
    local zObj = inst:FindFirstChild("zoomies") or part:FindFirstChild("zoomies")
    if zObj then
        if zObj:IsA("BodyVelocity") then
            rawAsmVel = zObj.Velocity
        elseif zObj:IsA("LinearVelocity") then
            rawAsmVel = zObj.VectorVelocity
        elseif zObj:IsA("Vector3Value") then
            rawAsmVel = zObj.Value
        end
    end
    if rawAsmVel.X ~= rawAsmVel.X or rawAsmVel.Magnitude > 2500 then
        rawAsmVel = Vector3.zero
    end

    local curTarget = BB.GetBallTargetName(inst, part)
    local curSource = BB.GetBallSourceName(inst, part)

    local rec = BallTracks[inst]
    if not rec then
        local sp = rawAsmVel.Magnitude
        local toPlayer = targetPos - pos
        local d = math.max(toPlayer.Magnitude, 0.01)
        rec = {
            LastPos = pos,
            Vel = rawAsmVel,
            PrevVel = rawAsmVel,
            Accel = Vector3.zero,
            Speed = sp,
            ApproachVel = rawAsmVel:Dot(toPlayer / d),
            LastTime = now,
            LastTargetName = curTarget,
            LastSourceName = curSource,
            ParriedVolley = false,
            ParryFiredAt = -10,
            DeflectHistory = {},
            CurvedUntil = 0,
        }
        BallTracks[inst] = rec
        return rec
    end

    local dt = now - rec.LastTime
    if dt <= 0.0025 then
        local toPlayerFast = targetPos - pos
        local dFast = math.max(toPlayerFast.Magnitude, 0.01)
        rec.ApproachVel = rec.Vel:Dot(toPlayerFast / dFast)
        return rec
    end

    -- Detect target/source flip cleanly to reset volley lock & track clash rate
    if curTarget ~= rec.LastTargetName or curSource ~= rec.LastSourceName then
        table.insert(rec.DeflectHistory, now)
        while #rec.DeflectHistory > 0 and (now - rec.DeflectHistory[1]) > 0.85 do
            table.remove(rec.DeflectHistory, 1)
        end
        if curTarget ~= LocalPlayer.Name and curTarget ~= LocalPlayer.DisplayName then
            rec.ParriedVolley = false
        elseif curSource ~= rec.LastSourceName then
            -- Re-targeted directly back onto us from a new deflect!
            rec.ParriedVolley = false
        end
        -- Track fresh deflect/curve window right as ball leaves hitter
        local toUnit = (targetPos - pos)
        local dMag = toUnit.Magnitude
        if dMag > 0.5 and rawAsmVel.Magnitude > 8 then
            local dot = rawAsmVel.Unit:Dot(toUnit / dMag)
            if dot < 0.72 then
                rec.CurvedUntil = now + 0.14
            end
        end
        rec.LastTargetName = curTarget
        rec.LastSourceName = curSource
    end

    while #rec.DeflectHistory > 0 and (now - rec.DeflectHistory[1]) > 0.85 do
        table.remove(rec.DeflectHistory, 1)
    end

    local disp = pos - rec.LastPos
    if disp.Magnitude > 450 or dt > 0.25 then
        rec.LastPos = pos
        rec.Vel = rawAsmVel
        rec.PrevVel = rawAsmVel
        rec.Accel = Vector3.zero
        rec.Speed = rawAsmVel.Magnitude
        rec.LastTime = now
        return rec
    end

    local fdVel = disp / dt
    local measuredVel: Vector3
    if rawAsmVel.Magnitude > 2 and fdVel.Magnitude > 2 then
        measuredVel = rawAsmVel * 0.72 + fdVel * 0.28
    elseif rawAsmVel.Magnitude >= fdVel.Magnitude then
        measuredVel = rawAsmVel
    else
        measuredVel = fdVel
    end

    local dotPrev = (measuredVel.Magnitude > 3 and rec.Vel.Magnitude > 3)
        and measuredVel.Unit:Dot(rec.Vel.Unit)
        or 1
    local velAlpha = (dotPrev < 0.55) and 0.92 or math.clamp(dt * 34, 0.35, 0.94)
    local nextVel = rec.Vel:Lerp(measuredVel, velAlpha)

    local rawAccel = (nextVel - rec.PrevVel) / math.max(dt, 0.008)
    if rawAccel.Magnitude > 1400 then
        rawAccel = rawAccel.Unit * 1400
    end
    if dotPrev < 0.55 then
        rec.Accel = Vector3.zero
    else
        rec.Accel = rec.Accel:Lerp(rawAccel, math.clamp(dt * 12, 0.14, 0.45))
    end

    local toPlayer = targetPos - pos
    local d = math.max(toPlayer.Magnitude, 0.01)
    local toUnit = toPlayer / d

    rec.LastPos = pos
    rec.PrevVel = nextVel
    rec.Vel = nextVel
    rec.Speed = nextVel.Magnitude
    rec.ApproachVel = nextVel:Dot(toUnit)
    rec.LastTime = now
    return rec
end

-- Exact quadratic Time-to-Impact along radial approach (handles accelerating / speeding-up balls)
local function solveQuadraticTTI(distance: number, approachVel: number, approachAccel: number): number
    local d = math.max(distance, 0)
    if d <= 0.1 then
        return 0
    end
    if approachVel <= 1 and approachAccel <= 1 then
        return math.huge
    end
    local v = math.max(approachVel, 0)
    local a = Config.Parry.AccelCurve and math.clamp(approachAccel, -400, 950) or 0
    if math.abs(a) < 8 then
        if v <= 1 then return math.huge end
        return d / v
    end
    -- 0.5 * a * t^2 + v * t - d = 0
    local halfA = 0.5 * a
    local disc = v * v - 4 * halfA * (-d)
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

-- Nearest alive enemy player distance for Clash / Spam detection
local function getNearestAliveEnemyDistance(myRoot: BasePart): (number, Player?)
    local aliveOnly = Config.Parry.LobbyCheck
    local minDist = math.huge
    local minPlr: Player? = nil
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LocalPlayer then continue end
        if aliveOnly and not BB.IsPlayerInAliveMatch(plr) then continue end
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
-- 6. 3D PARRY VISUALIZER RING & BALL TRAJECTORY TELEMETRY
-- ============================================================================
local HasDrawing = (type(Drawing) == "table" and type(Drawing.new) == "function")
local DrawingOpaqueIsZero = false
if HasDrawing then
    pcall(function()
        local probe = Drawing.new("Line")
        if probe then
            DrawingOpaqueIsZero = (probe.Transparency < 0.5)
            probe:Remove()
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
    for k, v in pairs(props) do
        pcall(function() obj[k] = v end)
    end
    return obj
end

local RingPool: { any } = {}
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
            Transparency = drawTrans(0.85),
            Color = Color3.fromRGB(56, 189, 248),
            ZIndex = 2,
        })
        if ln then RingPool[i] = ln end
    end
end

local BallTrajLine = newDraw("Line", { Visible = false, Thickness = 2.0, Transparency = drawTrans(0.9), Color = Color3.fromRGB(56, 189, 248), ZIndex = 4 })
local BallImpDot = newDraw("Circle", { Visible = false, Radius = 4.5, Filled = true, Thickness = 1, Transparency = drawTrans(0.95), Color = Color3.fromRGB(250, 204, 21), ZIndex = 5 })
local BallInfoTxt = newDraw("Text", { Visible = false, Size = 13, Center = true, Outline = true, OutlineColor = Color3.fromRGB(0, 0, 0), Color = Color3.fromRGB(241, 245, 249), ZIndex = 6 })
local CurveLineDraw = newDraw("Line", { Visible = false, Thickness = 1.4, Transparency = drawTrans(0.8), Color = Color3.fromRGB(168, 85, 247), ZIndex = 3 })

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
    Success = Color3.fromRGB(52, 211, 153),
    Danger = Color3.fromRGB(239, 68, 68),
    Warn = Color3.fromRGB(250, 204, 21),
    SafeColor = Color3.fromRGB(56, 189, 248),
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
TitleLbl.Text = "DELTA · Blade Ball v1.0"
TitleLbl.Parent = Header

-- 3 Header Tab Pills (Parry | Curve | Visuals)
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

-- Smooth Dragging on Header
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

-- Mini Status Footer Bar (24px)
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

-- Create 3 Compact Pages: Parry | Curve | Visuals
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

-- Populate Tab 1: PARRY (Auto Parry Core + Precision Physics)
local parryLeft = makeColumnCard(ParryPage, 0, "Auto Parry & Clash")
addToggle(parryLeft, "Auto Parry", function() return Config.Parry.Enabled end, function(v) Config.Parry.Enabled = v end)
addCycle(parryLeft, "Method", { "Auto", "Remote", "Keypress" }, function() return Config.Parry.Method end, function(v) Config.Parry.Method = v end)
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
addSlider(parryRight, "Timing Offset", -60, 80, 2, "%+dms", function() return Config.Parry.TimingOffsetMs end, function(v) Config.Parry.TimingOffsetMs = v end)
addSlider(parryRight, "Trigger Window", 0.08, 0.38, 0.01, "%.2fs", function() return Config.Parry.TriggerWindowSec end, function(v) Config.Parry.TriggerWindowSec = v end)
addSlider(parryRight, "Ping Scale", 0.50, 1.40, 0.05, "%.2fx", function() return Config.Parry.PingFactor end, function(v) Config.Parry.PingFactor = v end)
addSlider(parryRight, "Curve Threshold", 0.20, 0.95, 0.05, "%.2f", function() return Config.Parry.CurveSensitivity end, function(v) Config.Parry.CurveSensitivity = v end)
addSlider(parryRight, "Clash Distance", 10, 45, 1, "%dm", function() return Config.Parry.SpamDistance end, function(v) Config.Parry.SpamDistance = v end)
addSlider(parryRight, "Spam Rate", 15, 60, 1, "%d Hz", function() return Config.Parry.SpamRateHz end, function(v) Config.Parry.SpamRateHz = v end)

-- Populate Tab 2: CURVE (Direction Aim + Ability & Movement)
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

-- Populate Tab 3: VISUALS (Visualizer Ring + Ball Trajectory + Player ESP)
local visLeft = makeColumnCard(VisualsPage, 0, "Visualizer & Ball")
addToggle(visLeft, "Parry Range Ring", function() return Config.Visuals.ParryVisualizer end, function(v) Config.Visuals.ParryVisualizer = v end)
addSlider(visLeft, "Ring Smoothness", 24, 72, 4, "%d seg", function() return Config.Visuals.RingSegments end, function(v) Config.Visuals.RingSegments = v end)
addToggle(visLeft, "Ball Trajectory", function() return Config.Visuals.BallTrajectory end, function(v) Config.Visuals.BallTrajectory = v end)
addToggle(visLeft, "Ball Speed / TTI", function() return Config.Visuals.BallTelemetry end, function(v) Config.Visuals.BallTelemetry = v end)
addToggle(visLeft, "Curve Target Line", function() return Config.Visuals.CurveLine end, function(v) Config.Visuals.CurveLine = v end)
addToggle(visLeft, "Hide Parry FX", function() return Config.Visuals.HideParryFX end, function(v) Config.Visuals.HideParryFX = v end)

local visRight = makeColumnCard(VisualsPage, 0.5, "Player ESP & Menu")
addToggle(visRight, "Player ESP", function() return Config.Visuals.EspEnabled end, function(v) Config.Visuals.EspEnabled = v end)
addCycle(visRight, "Box Style", { "Corner", "2D", "Off" }, function() return Config.Visuals.Box end, function(v) Config.Visuals.Box = v end)
addToggle(visRight, "Chams Highlights", function() return Config.Visuals.Highlights end, function(v) Config.Visuals.Highlights = v end)
addToggle(visRight, "Name & Target", function() return Config.Visuals.NameTag end, function(v) Config.Visuals.NameTag = v end)
addToggle(visRight, "Distance (m)", function() return Config.Visuals.Distance end, function(v) Config.Visuals.Distance = v end)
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

-- Menu Toggle
local MenuVisible = true
local function setMenuVisible(vis: boolean)
    MenuVisible = vis
    MainWin.Visible = vis
end
Session.Bind(MinBtn.MouseButton1Click, function() setMenuVisible(false) end)

-- ============================================================================
-- 8. PLAYER ESP DRAWING POOL
-- ============================================================================
type EspEntry = {
    Draw: { [string]: any },
    Highlight: Highlight?,
}
local PlayerEsp: { [Player]: EspEntry } = {}

local function ensurePlayerEsp(plr: Player)
    if plr == LocalPlayer or PlayerEsp[plr] then return end
    local d: { [string]: any } = {
        BoxOut = newDraw("Square", { Visible = false, Filled = false, Thickness = 3, Color = Color3.fromRGB(6, 8, 12), Transparency = drawTrans(0.85), ZIndex = 1 }),
        Box = newDraw("Square", { Visible = false, Filled = false, Thickness = 1.4, Transparency = drawTrans(0.95), ZIndex = 2 }),
        Name = newDraw("Text", { Visible = false, Size = 13, Center = true, Outline = true, OutlineColor = Color3.fromRGB(0, 0, 0), ZIndex = 3 }),
        Bottom = newDraw("Text", { Visible = false, Size = 12, Center = true, Outline = true, OutlineColor = Color3.fromRGB(0, 0, 0), ZIndex = 3 }),
        Tracer = newDraw("Line", { Visible = false, Thickness = 1.2, Transparency = drawTrans(0.75), ZIndex = 2 }),
        Arrow = newDraw("Triangle", { Visible = false, Filled = true, Thickness = 1, Transparency = drawTrans(0.92), ZIndex = 4 }),
    }
    for i = 1, 8 do
        d["C" .. i] = newDraw("Line", { Visible = false, Thickness = 1.8, Transparency = drawTrans(0.95), ZIndex = 2 })
    end
    PlayerEsp[plr] = { Draw = d, Highlight = nil }
end

local function hideEspEntry(e: EspEntry, keepChams: boolean)
    for _, obj in pairs(e.Draw) do
        if obj then pcall(function() obj.Visible = false end) end
    end
    if not keepChams and e.Highlight then
        e.Highlight.Enabled = false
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
-- 9. INPUT HANDLING, ANTI-AFK & REAL-TIME PARRY / RENDER LOOP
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
    if gp or UserInputService:GetFocusedTextBox() ~= nil then return end
    KeyHoldStates[code] = true

    if code == Config.Settings.MenuKey then
        setMenuVisible(not MenuVisible)
        return
    end
    if code ~= Enum.KeyCode.Unknown and code == Config.Parry.Key and Config.Parry.Mode == "Toggle" then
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

-- Anti-AFK idle guard
Session.Bind(LocalPlayer.Idled, function()
    if Config.Ability.AntiAFK then
        pcall(function()
            local vu = game:GetService("VirtualUser")
            vu:CaptureController()
            vu:ClickButton2(Vector2.new())
        end)
    end
end)

-- Suppress heavy parry VFX sparks when requested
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
local fpsAcc, fpsFrames = 0, 0
local activeBallTargetNames: { [string]: boolean } = {}
local FrameState = {
    PrimaryBall = nil :: Instance?,
    PrimaryPart = nil :: BasePart?,
    PrimaryTrack = nil :: BallTrack?,
    PrimaryDist = math.huge,
    PrimaryTTI = math.huge,
    PrimaryReqRadius = 14,
    PrimaryTargeted = false,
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

    -- Clean stale BallTracks
    for inst in pairs(BallTracks) do
        if not inst.Parent then
            BallTracks[inst] = nil
        end
    end

    local primaryBall: Instance? = nil
    local primaryPart: BasePart? = nil
    local primaryTrack: BallTrack? = nil
    local primaryDist = math.huge
    local primaryTTI = math.huge
    local primaryReqRadius = 14
    local primaryTargeted = false

    local nearestEnemyDist = math.huge
    if lpAlive and lpRoot then
        nearestEnemyDist = getNearestAliveEnemyDistance(lpRoot)
    end

    if lpAlive and lpRoot and inMatch then
        for _, entry in ipairs(balls) do
            local inst, part = entry.Inst, entry.Part
            local track = sampleBallKinematics(inst, part, lpRoot.Position, now)
            local tgtName = BB.GetBallTargetName(inst, part)
            if tgtName then
                activeBallTargetNames[tgtName] = true
            end

            local toBall = part.Position - lpRoot.Position
            local dist = toBall.Magnitude
            local dirToBall = (dist > 0.01) and (toBall / dist) or Vector3.new(0, 0, -1)
            local dotInward = (track.Speed > 2) and track.Vel.Unit:Dot(-dirToBall) or 0

            -- Reset parry lock instantaneously once deflected outward (works cleanly in Training & Multiball!)
            if track.ParriedVolley and dotInward < -0.22 and track.ApproachVel < -8 and (now - track.ParryFiredAt) > 0.06 then
                track.ParriedVolley = false
            end

            local isTargeted = BB.IsBallTargetingPlayer(inst, part, LocalPlayer, lpChar)
            local softApproach = (not Config.Parry.RequireTargetLock or entry.IsTraining) and (dotInward >= 0.85 and track.ApproachVel > 12)
            local relevant = isTargeted or softApproach

            -- Compute exact quadratic TTI accounting for velocity + acceleration along arrival chord
            local appAccel = track.Accel:Dot(-dirToBall)
            local hitBoxPad = 4.2 + part.Size.Magnitude * 0.35
            local effDist = math.max(dist - hitBoxPad, 0)
            local tti = solveQuadraticTTI(effDist, track.ApproachVel, appAccel)

            local offsetSec = Config.Parry.TimingOffsetMs / 1000
            local triggerLimit = math.clamp(Config.Parry.TriggerWindowSec + pingSec + offsetSec, 0.04, 0.65)
            local reqRadius = math.clamp(hitBoxPad + math.max(track.ApproachVel, track.Speed * 0.85) * triggerLimit, 11, 240)

            -- Evaluate Closest Point of Approach over lookahead to avoid whiffing sideways curves
            local cpaTime = (track.Speed > 2) and math.clamp(-(toBall:Dot(track.Vel)) / (track.Vel:Dot(track.Vel)), 0, math.min(triggerLimit, 0.35)) or 0
            local cpaDist = (toBall + track.Vel * cpaTime).Magnitude

            if relevant and tti < primaryTTI then
                primaryTTI = tti
                primaryBall = inst
                primaryPart = part
                primaryTrack = track
                primaryDist = dist
                primaryReqRadius = reqRadius
                primaryTargeted = isTargeted
            elseif not primaryBall and dist < primaryDist then
                primaryBall = inst
                primaryPart = part
                primaryTrack = track
                primaryDist = dist
                primaryReqRadius = reqRadius
                primaryTargeted = isTargeted
            end

            if parryActive and relevant then
                -- Anti-Curve Guard: wait until inward trajectory stabilizes unless ball enters lethal close distance
                local curveSafe = true
                if Config.Parry.AntiCurve and now < track.CurvedUntil then
                    local criticalDist = math.max(reqRadius * 0.62, 16)
                    if dist > criticalDist and dotInward < Config.Parry.CurveSensitivity then
                        curveSafe = false
                    end
                elseif Config.Parry.AntiCurve and cpaDist > math.max(reqRadius * 0.72, 19) and dotInward < (Config.Parry.CurveSensitivity * 0.85) then
                    curveSafe = false
                end

                -- Reset volley guard cleanly if cooldown elapsed and ball still dangerously close
                if track.ParriedVolley and Config.Parry.EmergencyFailsafe and (now - track.ParryFiredAt) > 0.38 and effDist <= math.max(13, reqRadius * 0.42) then
                    track.ParriedVolley = false
                end

                -- Clash / Spam Trigger Check
                local spamHold = isBindDown(Config.Parry.SpamKey) or ToggleStates.Spam
                local rapidDeflects = (#track.DeflectHistory >= 3 and (now - track.DeflectHistory[#track.DeflectHistory]) < 0.36)
                local clashDistCap = Config.Parry.SpamDistance + math.clamp(track.Speed * 0.04, 0, 22)
                local autoClash = Config.Parry.AutoSpam
                    and nearestEnemyDist <= clashDistCap
                    and (rapidDeflects or (dist <= clashDistCap and track.Speed >= 48))

                if spamHold or autoClash then
                    local spamPeriod = 1 / math.clamp(Config.Parry.SpamRateHz, 15, 60)
                    if (now - lastSpamTick) >= spamPeriod then
                        lastSpamTick = now
                        fireParryAction(cam, lpRoot)
                        track.ParryFiredAt = now
                        track.ParriedVolley = true
                    end
                elseif not track.ParriedVolley and curveSafe then
                    if tti <= triggerLimit or (effDist <= reqRadius and dotInward >= Config.Parry.CurveSensitivity) then
                        fireParryAction(cam, lpRoot)
                        track.ParryFiredAt = now
                        track.ParriedVolley = true
                    end
                elseif Config.Ability.AutoAbility and track.ParriedVolley and (now - track.ParryFiredAt) < 0.35 then
                    -- Emergency Ability Rescue if ball is < 0.12s away during parry cooldown
                    if Config.Ability.TriggerMode == "Emergency" and tti <= (0.12 + pingSec * 0.5) and dist < 18 then
                        fireAbilityAction()
                    end
                end

                if Config.Ability.AutoAbility and Config.Ability.TriggerMode == "Aggressive" and dist < math.max(28, reqRadius * 0.9) and isTargeted then
                    fireAbilityAction()
                end
            end

            -- Optional Follow Ball movement (yields to manual WASD input)
            if Config.Ability.FollowBall and lpHum and (now - lastFollowTick) >= 0.08 then
                lastFollowTick = now
                local manualMove = lpHum.MoveDirection.Magnitude > 0.15
                    or UserInputService:IsKeyDown(Enum.KeyCode.W)
                    or UserInputService:IsKeyDown(Enum.KeyCode.A)
                    or UserInputService:IsKeyDown(Enum.KeyCode.S)
                    or UserInputService:IsKeyDown(Enum.KeyCode.D)
                if not manualMove and primaryPart then
                    local delta = primaryPart.Position - lpRoot.Position
                    local flatDelta = Vector3.new(delta.X, 0, delta.Z)
                    local fDist = flatDelta.Magnitude
                    if fDist > Config.Ability.FollowDistance + 4 then
                        local dest = lpRoot.Position + flatDelta.Unit * (fDist - Config.Ability.FollowDistance)
                        lpHum:MoveTo(dest)
                    end
                end
            end
        end
    end

    FrameState.PrimaryBall = primaryBall
    FrameState.PrimaryPart = primaryPart
    FrameState.PrimaryTrack = primaryTrack
    FrameState.PrimaryDist = primaryDist
    FrameState.PrimaryTTI = primaryTTI
    FrameState.PrimaryReqRadius = primaryReqRadius
    FrameState.PrimaryTargeted = primaryTargeted
end

local function stepVisualsAndEsp(dt: number)
    if not Session.IsAlive() then return end
    local cam = Workspace.CurrentCamera
    if not cam then return end
    local now = os.clock()

    local lpChar = LocalPlayer.Character
    local lpAlive, _, lpRoot = BB.IsAliveModel(LocalPlayer, lpChar)
    local inMatch = FrameState.InMatch
    local parryActive = FrameState.ParryActive
    local primaryBall = FrameState.PrimaryBall
    local primaryPart = FrameState.PrimaryPart
    local primaryTrack = FrameState.PrimaryTrack
    local primaryTTI = FrameState.PrimaryTTI
    local primaryReqRadius = FrameState.PrimaryReqRadius
    local primaryTargeted = FrameState.PrimaryTargeted

    -- Update Parry Range 3D Ring Visualizer
    if Config.Visuals.ParryVisualizer and lpAlive and lpRoot and inMatch then
        local segs = math.clamp(math.floor(Config.Visuals.RingSegments / 4) * 4, 24, 72)
        ensureRingLines(segs)
        local rColor = primaryTargeted and THEME.Danger or (parryActive and THEME.Accent or THEME.TextMuted)
        local rad = math.clamp(primaryTrack and primaryReqRadius or 14, 10, 95)
        local baseY = lpRoot.Position.Y - 2.6
        local pts2D: { Vector2? } = table.create(segs + 1)
        for i = 0, segs do
            local ang = (i / segs) * (math.pi * 2)
            local wp = Vector3.new(lpRoot.Position.X + math.cos(ang) * rad, baseY, lpRoot.Position.Z + math.sin(ang) * rad)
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

    -- Ball Trajectory + Speed/TTI Readout + Curve Target Line
    if primaryPart and primaryPart.Parent and primaryTrack then
        local pPos = primaryPart.Position
        local bSp, bOn = cam:WorldToViewportPoint(pPos)
        if Config.Visuals.BallTrajectory and bSp.Z > 0.35 and primaryTrack.Speed > 2 then
            local horizon = math.clamp(math.min(primaryTTI, 0.35), 0.08, 0.35)
            local endPos = pPos + primaryTrack.Vel * horizon + primaryTrack.Accel * (0.5 * horizon * horizon)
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
                BallInfoTxt.Text = string.format("%.0f st/s · TTI %s", primaryTrack.Speed, ttiStr)
                BallInfoTxt.Color = primaryTargeted and THEME.Danger or THEME.TextPrimary
                BallInfoTxt.Position = Vector2.new(bSp.X, bSp.Y - 22)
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

    -- Player ESP Loop
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and not PlayerEsp[p] then
            ensurePlayerEsp(p)
        end
    end
    local vp = cam.ViewportSize
    local camPos = cam.CFrame.Position
    for plr, entry in pairs(PlayerEsp) do
        local ch = plr.Character
        local okA, _, rt = BB.IsAliveModel(plr, ch)
        local aliveInMatch = (not Config.Visuals.OnlyAlive) or BB.IsPlayerInAliveMatch(plr)
        if not Config.Visuals.EspEnabled or not okA or not ch or not rt or not aliveInMatch then
            hideEspEntry(entry, false)
            continue
        end
        local dist = (rt.Position - camPos).Magnitude
        if dist > Config.Visuals.MaxDistance then
            hideEspEntry(entry, false)
            continue
        end

        local isTarget = (activeBallTargetNames[plr.Name] == true) or BB.HasBladeBallTargetHighlight(ch)
        local isCurveTgt = (CurrentCurveTarget == plr and Config.Curve.Enabled)
        local col = isTarget and THEME.Danger or (isCurveTgt and THEME.Warn or (BB.IsAlly(plr) and THEME.Success or THEME.Accent))

        if Config.Visuals.Highlights then
            if not entry.Highlight or entry.Highlight.Parent ~= ch then
                if entry.Highlight then pcall(function() entry.Highlight:Destroy() end) end
                local hl = Instance.new("Highlight")
                hl.Name = "DeltaBB_Chams"
                hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                hl.FillTransparency = 0.72
                hl.OutlineTransparency = 0.15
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

        local sp, onScr = cam:WorldToViewportPoint(rt.Position)
        local d = entry.Draw
        if not onScr or sp.Z <= 0.35 then
            hideEspEntry(entry, Config.Visuals.Highlights)
            if Config.Visuals.Arrows and d.Arrow then
                local vCenter = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
                local dir2 = Vector2.new(sp.X - vCenter.X, sp.Y - vCenter.Y)
                if sp.Z < 0 then dir2 = -dir2 end
                if dir2.Magnitude > 1 then
                    dir2 = dir2.Unit
                    local tip = vCenter + dir2 * math.min(vp.X, vp.Y) * 0.38
                    local perp = Vector2.new(-dir2.Y, dir2.X)
                    d.Arrow.PointA = tip
                    d.Arrow.PointB = tip - dir2 * 12 + perp * 6
                    d.Arrow.PointC = tip - dir2 * 12 - perp * 6
                    d.Arrow.Color = col
                    d.Arrow.Visible = true
                end
            end
            continue
        end
        if d.Arrow then d.Arrow.Visible = false end

        local topSp = cam:WorldToViewportPoint(rt.Position + Vector3.new(0, 2.7, 0))
        local botSp = cam:WorldToViewportPoint(rt.Position - Vector3.new(0, 3.0, 0))
        local bh = math.clamp(math.abs(botSp.Y - topSp.Y), 10, 420)
        local bw = bh * 0.62
        local bx = sp.X - bw * 0.5
        local by = sp.Y - bh * 0.5

        if Config.Visuals.Box == "2D" and d.Box and d.BoxOut then
            d.BoxOut.Position = Vector2.new(bx, by)
            d.BoxOut.Size = Vector2.new(bw, bh)
            d.BoxOut.Visible = true
            d.Box.Position = Vector2.new(bx, by)
            d.Box.Size = Vector2.new(bw, bh)
            d.Box.Color = col
            d.Box.Visible = true
            for i = 1, 8 do if d["C" .. i] then d["C" .. i].Visible = false end end
        elseif Config.Visuals.Box == "Corner" then
            if d.Box then d.Box.Visible = false end
            if d.BoxOut then d.BoxOut.Visible = false end
            local cw = math.max(bw * 0.25, 4)
            local chLen = math.max(bh * 0.22, 4)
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
                local ln = d["C" .. i]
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
            for i = 1, 8 do if d["C" .. i] then d["C" .. i].Visible = false end end
        end

        if Config.Visuals.NameTag and d.Name then
            local prefix = isTarget and "[TARGET] " or (isCurveTgt and "★ " or "")
            d.Name.Text = prefix .. plr.DisplayName
            d.Name.Color = col
            d.Name.Position = Vector2.new(sp.X, by - 15)
            d.Name.Visible = true
        elseif d.Name then
            d.Name.Visible = false
        end

        if Config.Visuals.Distance and d.Bottom then
            d.Bottom.Text = string.format("%.0fm", dist)
            d.Bottom.Color = Color3.fromRGB(226, 232, 240)
            d.Bottom.Position = Vector2.new(sp.X, by + bh + 3)
            d.Bottom.Visible = true
        elseif d.Bottom then
            d.Bottom.Visible = false
        end

        if Config.Visuals.Tracers and d.Tracer then
            d.Tracer.From = Vector2.new(vp.X * 0.5, vp.Y)
            d.Tracer.To = Vector2.new(sp.X, by + bh)
            d.Tracer.Color = col
            d.Tracer.Visible = true
        elseif d.Tracer then
            d.Tracer.Visible = false
        end
    end

    -- Header & Footer Stats (~4 Hz) using true RenderStepped dt
    fpsAcc += dt
    fpsFrames += 1
    if (now - lastStatsTick) >= 0.25 then
        local fps = math.floor(fpsFrames / math.max(fpsAcc, 0.001) + 0.5)
        fpsAcc, fpsFrames, lastStatsTick = 0, 0, now
        StatusLbl.Text = string.format("%d FPS · %.0fms", fps, smoothedPingMs)

        local spamHold = isBindDown(Config.Parry.SpamKey) or ToggleStates.Spam
        if spamHold then
            BallStatusLbl.Text = "SPAM ACTIVE · Max Speed"
            BallStatusLbl.TextColor3 = THEME.Danger
        elseif not parryActive then
            BallStatusLbl.Text = "Parry: Standby"
            BallStatusLbl.TextColor3 = THEME.TextMuted
        elseif not inMatch then
            BallStatusLbl.Text = "Parry: ACTIVE (In Lobby)"
            BallStatusLbl.TextColor3 = THEME.Success
        elseif primaryBall and primaryTrack then
            local ttiTxt = (primaryTTI < 10) and string.format("%.2fs", primaryTTI) or "--"
            if primaryTargeted then
                BallStatusLbl.Text = string.format("INCOMING %.0f st/s · TTI %s", primaryTrack.Speed, ttiTxt)
                BallStatusLbl.TextColor3 = THEME.Warn
            else
                BallStatusLbl.Text = string.format("Track: %.0f st/s · %s", primaryTrack.Speed, isValidRemoteInstance(SpyState.ParryRemote) and "Remote" or "Keypress")
                BallStatusLbl.TextColor3 = THEME.Accent
            end
        else
            BallStatusLbl.Text = string.format("Parry: ACTIVE (%s)", isValidRemoteInstance(SpyState.ParryRemote) and "Remote Ready" or "Key F Ready")
            BallStatusLbl.TextColor3 = THEME.Success
        end
    end
end

-- Combat runs on Heartbeat (post-physics) AND RenderStepped (sub-frame catch), while Visuals/FPS run cleanly on RenderStep
Session.Bind(RunService.Heartbeat, stepParryCombat)
Session.Bind(RunService.RenderStepped, function(dt: number)
    stepParryCombat()
    stepVisualsAndEsp(dt)
end)

pcall(RunService.UnbindFromRenderStep, RunService, "DeltaBladeBallRender")

Session.OnStop(function()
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
