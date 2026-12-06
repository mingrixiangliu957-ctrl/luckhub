-- ========================================
-- Luck Hub (WindUI Edition - 完全版 / 回転中Line Lag常時ON)
-- ========================================
if not game:IsLoaded() then game.Loaded:Wait() end
task.wait(0.3)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local LocalPlayer = Players.LocalPlayer

-- ========================================
-- 1. 共通変数
-- ========================================
local isSpamming = false
local spamThread = nil
local crazyCFrame = CFrame.new(-2.3e+09, 0, -2.3e+09)

local ALL_CIRCLE_RADIUS = 25
local CIRCLE_HEIGHT_BLOB = 15
local DRIFT_MAX_DISTANCE = 200

-- ★ 回転ループ負荷調整
local SET_NW_INTERVAL   = 50
local ROTATION_KEEP_LAG = true   -- ★ 回転中はLine Lag常時ON
local ROOT_REFRESH_SEC      = 0.3
local PLAYERS_PER_FRAME     = 2

local KICK_ALL_RADIUS = 15
local KICK_ALL_HEIGHT = 50
local KICK_ALL_ORBIT_EXTRA = 5
local KICK_ALL_ORBIT_SEC = 1.5
local KICK_ALL_LAG_SEND = 5

local LAG_SEND_COUNT = 25
local LAG_AFTER_SEND_COUNT = 25
local LAG_AFTER_DURATION = 10
local LAG_AFTER_DELAY = 2.0

local LOOP_INTERVAL = 0.10
local TP_TO_RELEASE_DELAY = 0.15

local lagAutoOffThread = nil
local isCombing = false
local isSingleKicking = false
local isKickAllLag = false
local isStopping = false
local SelectedTargetName = nil
local protectFriends = false

local DataEvents = ReplicatedStorage:FindFirstChild("DataEvents")
local updateTexturesChoice = DataEvents and DataEvents:FindFirstChild("UpdateTexturesChoice")
local dataRemoteEvent = DataEvents and DataEvents:FindFirstChild("DataRemoteEvent")
local clashPayload = string.rep("A", 5000000)
local clashRunning = false
local isCooldown = false

local speedValue = 16
local jumpValue = 50
local noclipEnabled = false
local infJumpEnabled = false
local noclipOriginals = {}
local espEnabled = false
local espObjects = {}
local tpTarget = nil

local directMoveEnabled = true
local directMoveSpeed = 16

local currentFPS = 0
local frameCount = 0
local lastFpsTime = tick()

-- ========================================
-- 2. Remotes & ヘルパー関数
-- ========================================
local GrabEvents = ReplicatedStorage:FindFirstChild("GrabEvents")
local CreateGrabLine = GrabEvents and GrabEvents:FindFirstChild("CreateGrabLine")
local DestroyGrabLine = GrabEvents and GrabEvents:FindFirstChild("DestroyGrabLine")
local EndGrabEarly = GrabEvents and GrabEvents:FindFirstChild("EndGrabEarly")
local SetNetworkOwnerRE = GrabEvents and GrabEvents:FindFirstChild("SetNetworkOwner")
local GCE = ReplicatedStorage:FindFirstChild("GameCorrectionEvents")
local TeleportToGround = GCE and GCE:FindFirstChild("TeleportToGround")
local StopAllVelocity = GCE and GCE:FindFirstChild("StopAllVelocity")
local SpawnLocation = Workspace:FindFirstChild("SpawnLocation")

local function getRoot() local c = LocalPlayer.Character; return c and (c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("Torso")) end
local function getHum() local c = LocalPlayer.Character; return c and c:FindFirstChildOfClass("Humanoid") end
local function SetNetworkOwner(part) local root = getRoot(); if not root then return end if SetNetworkOwnerRE then pcall(function() SetNetworkOwnerRE:FireServer(part, root.CFrame) end) end end
local function ungrab(part) if DestroyGrabLine then pcall(function() DestroyGrabLine:FireServer(part) end) end end
local function endGrabEarly() if EndGrabEarly then pcall(function() EndGrabEarly:FireServer() end) end end

local function getGroundY()
    local myRoot = getRoot()
    if not myRoot then return 0 end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {LocalPlayer.Character}
    local result = Workspace:Raycast(myRoot.Position + Vector3.new(0, 10, 0), Vector3.new(0, -1000, 0), params)
    if result then return result.Position.Y end
    return 0
end

local function teleportToTarget(targetRoot)
    local myChar = LocalPlayer.Character
    if not myChar or not targetRoot then return end
    local myHRP = myChar:FindFirstChild("HumanoidRootPart")
    if myHRP then
        pcall(function()
            myHRP.Anchored = false
            myChar:PivotTo(CFrame.new(targetRoot.Position + Vector3.new(0, 5, 5)))
        end)
        task.wait(0.1)
    end
end

local function returnToOrigin(originPos)
    local myChar = LocalPlayer.Character
    if not myChar then return end
    local myHRP = myChar:FindFirstChild("HumanoidRootPart")
    if myHRP then pcall(function() myChar:PivotTo(CFrame.new(originPos)) end) task.wait(0.1) end
end

local function getBlobman()
    local inv = Workspace:FindFirstChild(LocalPlayer.Name .. "SpawnedInToys")
    if inv then local v = inv:FindFirstChild("CreatureBlobman"); if v and v:FindFirstChild("VehicleSeat") then return v end end
    local plotItems = Workspace:FindFirstChild("PlotItems")
    if plotItems then for _, p in ipairs(plotItems:GetChildren()) do local m = p:FindFirstChild("CreatureBlobman"); if m and m:FindFirstChild("PlayerValue") and m.PlayerValue.Value == LocalPlayer.Name then return m end end end
    return nil
end

local function spawnBlobman()
    local existing = getBlobman()
    if existing then return existing end
    local r = getRoot(); if not r then return nil end
    local mt = ReplicatedStorage:FindFirstChild("MenuToys")
    if mt and mt:FindFirstChild("SpawnToyRemoteFunction") then pcall(function() mt.SpawnToyRemoteFunction:InvokeServer("CreatureBlobman", r.CFrame, Vector3.zero) end) end
    for _ = 1, 20 do task.wait(0.2); local b = getBlobman(); if b and b:FindFirstChild("VehicleSeat") then return b end end
    return getBlobman()
end

local function ensureSit()
    for _ = 1, 10 do
        local b = getBlobman()
        if b and b:FindFirstChild("VehicleSeat") then
            local h = getHum()
            if h and not h.Sit then pcall(function() b.VehicleSeat:Sit(h) end) task.wait(0.3) end
            if h and h.Sit and h.SeatPart == b.VehicleSeat then return true end
        end
        task.wait(0.2)
    end
    return false
end

local function teleportBlobToTarget(blob, targetP)
    local tRoot = targetP.Character and targetP.Character:FindFirstChild("HumanoidRootPart")
    if not blob or not tRoot then return false end
    pcall(function()
        for _, p in ipairs(blob:GetDescendants()) do
            if p:IsA("BasePart") then p.Anchored = false; p.AssemblyLinearVelocity = Vector3.zero; p.AssemblyAngularVelocity = Vector3.zero end
        end
        blob:PivotTo(CFrame.new(tRoot.Position))
    end)
    task.wait(0.15)
    return true
end

local function isFriend(player)
    if not protectFriends then return false end
    local ok, res = pcall(function() return player:IsFriendsWith(LocalPlayer.UserId) end)
    return ok and res
end

local function collectTargets()
    local myRoot = getRoot(); if not myRoot then return {} end
    local myPos = myRoot.Position
    local targets = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character then
            local tRoot = p.Character:FindFirstChild("HumanoidRootPart")
            if tRoot and (tRoot.Position - myPos).Magnitude <= DRIFT_MAX_DISTANCE then
                if not isFriend(p) then table.insert(targets, p) end
            end
        end
    end
    return targets
end

local function getClosestPlayer()
    local myRoot = getRoot(); if not myRoot then return nil end
    local myPos = myRoot.Position
    local closest, minDist = nil, math.huge
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character then
            local tRoot = p.Character:FindFirstChild("HumanoidRootPart")
            if tRoot then
                local dist = (tRoot.Position - myPos).Magnitude
                if dist <= DRIFT_MAX_DISTANCE and dist < minDist and not isFriend(p) then
                    minDist, closest = dist, p
                end
            end
        end
    end
    return closest
end

-- ========================================
-- 3. FTAP 関数群
-- ========================================
local lagDummyPart = nil
local function getLagPart()
    if SpawnLocation and SpawnLocation.Parent then return SpawnLocation end
    local myRoot = getRoot(); if myRoot then return myRoot end
    if not lagDummyPart or not lagDummyPart.Parent then
        lagDummyPart = Instance.new("Part")
        lagDummyPart.Name = "LagDummy"
        lagDummyPart.Anchored = true
        lagDummyPart.CanCollide = false
        lagDummyPart.Transparency = 1
        lagDummyPart.Size = Vector3.new(1, 1, 1)
        lagDummyPart.Parent = Workspace
    end
    return lagDummyPart
end

local function startLineLag(count)
    if isSpamming then return end
    if not CreateGrabLine then warn("[LineLag] CreateGrabLine なし"); return end
    local lagPart = getLagPart()
    if not lagPart then warn("[LineLag] 送信パーツなし"); return end
    local sendCount = count or LAG_SEND_COUNT
    isSpamming = true
    spamThread = task.spawn(function()
        while isSpamming do
            for i = 1, sendCount do
                pcall(function() CreateGrabLine:FireServer(lagPart, crazyCFrame) end)
                if i % 5 == 0 then task.wait() end
            end
            task.wait()
        end
    end)
end

local function stopLineLag()
    if not isSpamming then return end
    isSpamming = false
    if spamThread then pcall(function() task.cancel(spamThread) end); spamThread = nil end
end

local function scheduleLagAfterKick(sendCount)
    if isSpamming and not lagAutoOffThread then return end
    if lagAutoOffThread then pcall(function() task.cancel(lagAutoOffThread) end); lagAutoOffThread = nil end
    lagAutoOffThread = task.delay(LAG_AFTER_DELAY, function()
        if isSpamming then return end
        startLineLag(sendCount or LAG_AFTER_SEND_COUNT)
        task.wait(LAG_AFTER_DURATION)
        if lagAutoOffThread and not isSpamming then return end
        stopLineLag()
        lagAutoOffThread = nil
    end)
end

-- ========================================
-- Blob Kick All (無限回転 / Blob毎F / BulkMoveTo / Line Lag常時ON)
-- ========================================
local function executeBlobKickAll(onStatus)
    task.spawn(function()
        local success = pcall(function()
            local myRoot = getRoot(); if not myRoot then return end
            local targets = collectTargets(); if #targets == 0 then onStatus("対象なし") return end
            local groundY = getGroundY()
            local centerPos = Vector3.new(myRoot.Position.X, groundY + KICK_ALL_HEIGHT, myRoot.Position.Z)
            local circleRadius = KICK_ALL_RADIUS
            local orbitRadius = circleRadius + KICK_ALL_ORBIT_EXTRA
            local orbitRadPerSec = (math.pi * 2) / KICK_ALL_ORBIT_SEC

            onStatus("Blobman準備中...")
            local blob = getBlobman() or spawnBlobman()
            if not blob then onStatus("Blobmanなし") return end
            if not ensureSit() then onStatus("騎乗失敗") return end
            task.wait(0.2)
            if isStopping then return end

            onStatus("Grab & Place...")
            local grabbed = {}
            for i, p in ipairs(targets) do
                if isStopping then break end
                local tRoot = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                if tRoot then
                    teleportBlobToTarget(blob, p)
                    SetNetworkOwner(tRoot)
                    task.wait(0.1)
                    if isStopping then break end
                    local angle = ((i - 1) / #targets) * math.pi * 2
                    local targetPos = centerPos + Vector3.new(math.cos(angle) * circleRadius, 0, math.sin(angle) * circleRadius)
                    tRoot.Anchored = false
                    pcall(function() tRoot.AssemblyLinearVelocity = Vector3.zero; tRoot.AssemblyAngularVelocity = Vector3.zero; tRoot.CFrame = CFrame.new(targetPos) end)
                    task.wait(0.02)
                    tRoot.Anchored = true
                    table.insert(grabbed, p)
                end
            end
            if #grabbed == 0 then onStatus("全Grab失敗") return end
            pcall(function() blob:PivotTo(CFrame.new(centerPos)) end)
            task.wait(0.2)

            if not isStopping then
                onStatus("Mass Release...")
                for _, p in ipairs(grabbed) do
                    local tRoot = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                    if tRoot then tRoot.Anchored = false end
                end
                for _, p in ipairs(grabbed) do
                    local tRoot = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                    if tRoot then ungrab(tRoot) end
                end
                for _ = 1, 5 do
                    if isStopping then break end
                    task.wait(0.1)
                end
            end

            if not isStopping then
                onStatus("回転中... (停止ボタンで終了)")
                -- ★ 回転中はLine Lag常時ON
                if ROTATION_KEEP_LAG and not isSpamming then startLineLag(KICK_ALL_LAG_SEND) end

                local initialIndex = {}
                for j, gp in ipairs(grabbed) do initialIndex[gp] = j end
                local initialCount = #grabbed
                local fixedPos = {}
                for _, p in ipairs(grabbed) do
                    local idx = initialIndex[p] or 1
                    local baseAngle = ((idx - 1) / initialCount) * math.pi * 2
                    fixedPos[p] = CFrame.new(centerPos + Vector3.new(math.cos(baseAngle) * circleRadius, 0, math.sin(baseAngle) * circleRadius))
                end

                -- ★ Blobman全パーツキャッシュ (BulkMoveTo用)
                local blobParts = {}
                local blobOffsets = {}
                local blobRoot = blob.PrimaryPart or blob:FindFirstChildWhichIsA("BasePart")
                if blobRoot then
                    local rootCF = blobRoot.CFrame
                    for _, d in ipairs(blob:GetDescendants()) do
                        if d:IsA("BasePart") then
                            table.insert(blobParts, d)
                            table.insert(blobOffsets, rootCF:ToObjectSpace(d.CFrame))
                        end
                    end
                end
                local newCFs = {}

                local loopIdx = 0
                local orbitAngle = 0
                local lastOrbitTime = tick()
                local playerIdx = 1
                local roots = {}
                local lastRootRefresh = 0

                while not isStopping do
                    -- ★ 回転中はLine Lag常時ON (切れていたら再開)
                    if ROTATION_KEEP_LAG and not isSpamming then startLineLag(KICK_ALL_LAG_SEND) end
                    local now = tick()

                    -- ルート再取得: 0.3秒毎
                    if now - lastRootRefresh >= ROOT_REFRESH_SEC then
                        lastRootRefresh = now
                        local alive = {}
                        roots = {}
                        for _, p in ipairs(grabbed) do
                            if p and p.Parent then
                                local tr = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                                if tr then
                                    table.insert(alive, p)
                                    roots[p] = tr
                                end
                            end
                        end
                        grabbed = alive
                        if #grabbed == 0 then
                            onStatus("全員サーバーから退出しました")
                            break
                        end
                        if playerIdx > #grabbed then playerIdx = 1 end
                    end

                    -- ★ Blobman: 毎フレーム滑らかに更新 (BulkMoveTo)
                    local dt = now - lastOrbitTime
                    lastOrbitTime = now
                    orbitAngle = orbitAngle + dt * orbitRadPerSec
                    if #blobParts > 0 then
                        local blobPos = centerPos + Vector3.new(math.cos(orbitAngle) * orbitRadius, 0, math.sin(orbitAngle) * orbitRadius)
                        local targetCF = CFrame.lookAt(blobPos, centerPos)
                        for i = 1, #blobParts do
                            newCFs[i] = targetCF * blobOffsets[i]
                        end
                        pcall(function()
                            Workspace:BulkMoveTo(blobParts, newCFs, Enum.BulkMoveMode.FireCFrameChanged)
                        end)
                    end

                    -- プレイヤー: 2人/フレーム (ラウンドロビン)
                    if #grabbed > 0 then
                        local updateCount = math.min(PLAYERS_PER_FRAME, #grabbed)
                        for _ = 1, updateCount do
                            if playerIdx > #grabbed then playerIdx = 1 end
                            local p = grabbed[playerIdx]
                            local tRoot = roots[p]
                            if tRoot and tRoot.Parent then
                                loopIdx = loopIdx + 1
                                if loopIdx % SET_NW_INTERVAL == 1 then SetNetworkOwner(tRoot) end
                                local cframe = fixedPos[p]
                                if cframe then
                                    tRoot.Anchored = false
                                    tRoot.CFrame = cframe
                                    ungrab(tRoot)
                                end
                            end
                            playerIdx = playerIdx + 1
                        end
                    end
                    task.wait()
                end
            end

            task.wait(0.3)
            for _, p in ipairs(grabbed) do
                local tRoot = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                if tRoot then tRoot.Anchored = false; ungrab(tRoot); if TeleportToGround then pcall(function() TeleportToGround:FireServer(tRoot) end) end end
            end
        end)
        isKickAllLag = false
        isStopping = false
        stopLineLag()
        if lagAutoOffThread then pcall(function() task.cancel(lagAutoOffThread) end); lagAutoOffThread = nil end
        if kickAllLagBtn then pcall(function() kickAllLagBtn:SetTitle("🔥 Blob Kick All (無限回転 / 停止で終了)") end) end
        if success then onStatus("完了") end
    end)
end

-- ========================================
-- Blob Kick Single (Line Lag常時ON)
-- ========================================
local function executeSingleBlobKick(onStatus, lagAmount)
    task.spawn(function()
        local success, err = pcall(function()
            local myRoot = getRoot(); if not myRoot then onStatus("自分なし") return end
            local targetP = nil
            if SelectedTargetName and SelectedTargetName ~= "" then
                local found = Players:FindFirstChild(SelectedTargetName)
                if found and found.Character then targetP = found end
            end
            if not targetP then targetP = getClosestPlayer() end
            if not targetP then onStatus("対象なし") return end

            local groundY = getGroundY()
            local originPos = myRoot.Position
            local centerPos = Vector3.new(originPos.X, groundY + CIRCLE_HEIGHT_BLOB, originPos.Z)

            onStatus("Blobman準備中...")
            local blob = getBlobman() or spawnBlobman()
            if not blob then onStatus("Blobmanなし") return end
            if not ensureSit() then onStatus("騎乗失敗") return end
            task.wait(0.2)

            onStatus("TP & Grab...")
            local tRoot = targetP.Character and targetP.Character:FindFirstChild("HumanoidRootPart")
            if not tRoot then return end

            teleportBlobToTarget(blob, targetP)
            SetNetworkOwner(tRoot)
            task.wait(0.1)
            tRoot.Anchored = false
            pcall(function() tRoot.AssemblyLinearVelocity = Vector3.zero; tRoot.AssemblyAngularVelocity = Vector3.zero; tRoot.CFrame = CFrame.new(centerPos) end)
            task.wait(0.02)
            tRoot.Anchored = true
            onStatus("Grab成功")

            pcall(function() blob:PivotTo(CFrame.new(centerPos)) end)
            task.wait(0.2)

            if not isStopping then
                onStatus("Release...")
                tRoot.Anchored = false
                ungrab(tRoot)
                task.wait(0.5)
            end

            if not isStopping then
                onStatus("回転中... (停止ボタンで終了)")
                -- ★ 回転中Line Lag常時ON
                if ROTATION_KEEP_LAG and not isSpamming then startLineLag(KICK_ALL_LAG_SEND) end

                local loopIdx = 0
                local lastStatusTime = 0
                local lastRootRefresh = 0
                while not isStopping do
                    -- ★ 常時ON維持
                    if ROTATION_KEEP_LAG and not isSpamming then startLineLag(KICK_ALL_LAG_SEND) end
                    if not (targetP and targetP.Parent) then
                        onStatus("対象がサーバーから退出しました")
                        break
                    end
                    local now = tick()

                    if now - lastRootRefresh >= ROOT_REFRESH_SEC then
                        lastRootRefresh = now
                        local tr = targetP.Character and targetP.Character:FindFirstChild("HumanoidRootPart")
                        if tr and tr.Parent then
                            loopIdx = loopIdx + 1
                            if loopIdx % SET_NW_INTERVAL == 1 then SetNetworkOwner(tr) end
                            tr.Anchored = false
                            tr.CFrame = CFrame.new(centerPos)
                            ungrab(tr)
                        end
                    end

                    if now - lastStatusTime >= 1.0 then
                        lastStatusTime = now
                        onStatus(string.format("回転中... (%s) Loop:%d", targetP.Name, loopIdx))
                    end
                    task.wait()
                end
            end
            task.wait(0.3)
            local tr = targetP.Character and targetP.Character:FindFirstChild("HumanoidRootPart")
            if tr then tr.Anchored = false; ungrab(tr); if TeleportToGround then pcall(function() TeleportToGround:FireServer(tr) end) end end
            onStatus("完了")
        end)
        if not success then onStatus("Error") end
        isSingleKicking = false; isStopping = false
        stopLineLag()
        scheduleLagAfterKick(lagAmount)
    end)
end

-- ========================================
-- No Blob Kick All (Line Lag常時ON)
-- ========================================
local function executeNoBlobKickAll(onStatus, lagAmount)
    task.spawn(function()
        local success, err = pcall(function()
            local myRoot = getRoot(); if not myRoot then onStatus("自分なし") return end
            local targets = collectTargets(); if #targets == 0 then onStatus("対象なし") return end
            local groundY = getGroundY()
            local originPos = myRoot.Position
            local centerPos = Vector3.new(originPos.X, groundY + CIRCLE_HEIGHT_BLOB, originPos.Z)

            onStatus("Grab & Place...")
            local grabbed = {}
            for i, p in ipairs(targets) do
                if isStopping then break end
                local tRoot = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                if tRoot then
                    teleportToTarget(tRoot)
                    SetNetworkOwner(tRoot)
                    task.wait(0.1)
                    local angle = ((i - 1) / #targets) * math.pi * 2
                    local targetPos = centerPos + Vector3.new(math.cos(angle) * ALL_CIRCLE_RADIUS, 0, math.sin(angle) * ALL_CIRCLE_RADIUS)
                    tRoot.Anchored = false
                    pcall(function() tRoot.AssemblyLinearVelocity = Vector3.zero; tRoot.AssemblyAngularVelocity = Vector3.zero; tRoot.CFrame = CFrame.new(targetPos) end)
                    task.wait(0.02)
                    tRoot.Anchored = true
                    table.insert(grabbed, p)
                end
            end
            if #grabbed == 0 then onStatus("全Grab失敗") return end
            returnToOrigin(originPos)
            task.wait(0.2)

            if not isStopping then
                onStatus("Mass Release...")
                for _, p in ipairs(grabbed) do
                    local tRoot = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                    if tRoot then tRoot.Anchored = false end
                end
                for _, p in ipairs(grabbed) do
                    local tRoot = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                    if tRoot then ungrab(tRoot) end
                end
                task.wait(0.5)
            end

            if not isStopping then
                onStatus("回転中... (停止ボタンで終了)")
                -- ★ 回転中Line Lag常時ON
                if ROTATION_KEEP_LAG and not isSpamming then startLineLag(KICK_ALL_LAG_SEND) end

                local initialIndex = {}
                for j, gp in ipairs(grabbed) do initialIndex[gp] = j end
                local initialCount = #grabbed
                local fixedPos = {}
                for _, p in ipairs(grabbed) do
                    local idx = initialIndex[p] or 1
                    local baseAngle = ((idx - 1) / initialCount) * math.pi * 2
                    fixedPos[p] = CFrame.new(centerPos + Vector3.new(math.cos(baseAngle) * ALL_CIRCLE_RADIUS, 0, math.sin(baseAngle) * ALL_CIRCLE_RADIUS))
                end

                local loopIdx = 0
                local playerIdx = 1
                local roots = {}
                local lastRootRefresh = 0
                while not isStopping do
                    -- ★ 常時ON維持
                    if ROTATION_KEEP_LAG and not isSpamming then startLineLag(KICK_ALL_LAG_SEND) end
                    local now = tick()
                    if now - lastRootRefresh >= ROOT_REFRESH_SEC then
                        lastRootRefresh = now
                        local alive = {}
                        roots = {}
                        for _, p in ipairs(grabbed) do
                            if p and p.Parent then
                                local tr = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                                if tr then
                                    table.insert(alive, p)
                                    roots[p] = tr
                                end
                            end
                        end
                        grabbed = alive
                        if #grabbed == 0 then
                            onStatus("全員サーバーから退出しました")
                            break
                        end
                        if playerIdx > #grabbed then playerIdx = 1 end
                    end

                    if #grabbed > 0 then
                        local updateCount = math.min(PLAYERS_PER_FRAME, #grabbed)
                        for _ = 1, updateCount do
                            if playerIdx > #grabbed then playerIdx = 1 end
                            local p = grabbed[playerIdx]
                            local tRoot = roots[p]
                            if tRoot and tRoot.Parent then
                                loopIdx = loopIdx + 1
                                if loopIdx % SET_NW_INTERVAL == 1 then SetNetworkOwner(tRoot) end
                                local cframe = fixedPos[p]
                                if cframe then
                                    tRoot.Anchored = false
                                    tRoot.CFrame = cframe
                                    ungrab(tRoot)
                                end
                            end
                            playerIdx = playerIdx + 1
                        end
                    end
                    task.wait()
                end
            end
            task.wait(0.3)
            for _, p in ipairs(grabbed) do
                local tRoot = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                if tRoot then tRoot.Anchored = false; ungrab(tRoot); if TeleportToGround then pcall(function() TeleportToGround:FireServer(tRoot) end) end end
            end
            onStatus("完了")
        end)
        if not success then onStatus("Error") end
        isCombing = false; isStopping = false
        stopLineLag()
        scheduleLagAfterKick(lagAmount)
    end)
end

-- ========================================
-- No Blob Kick Single (Line Lag常時ON)
-- ========================================
local function executeNoBlobKickSingle(onStatus, lagAmount)
    task.spawn(function()
        local success, err = pcall(function()
            local myRoot = getRoot(); if not myRoot then onStatus("自分なし") return end
            local targetP = nil
            if SelectedTargetName and SelectedTargetName ~= "" then
                local found = Players:FindFirstChild(SelectedTargetName)
                if found and found.Character then targetP = found end
            end
            if not targetP then targetP = getClosestPlayer() end
            if not targetP then onStatus("対象なし") return end

            local groundY = getGroundY()
            local originPos = myRoot.Position
            local centerPos = Vector3.new(originPos.X, groundY + CIRCLE_HEIGHT_BLOB, originPos.Z)

            onStatus("TP & Grab...")
            local tRoot = targetP.Character and targetP.Character:FindFirstChild("HumanoidRootPart")
            if not tRoot then return end

            teleportToTarget(tRoot)
            SetNetworkOwner(tRoot)
            task.wait(0.1)
            tRoot.Anchored = false
            pcall(function() tRoot.AssemblyLinearVelocity = Vector3.zero; tRoot.AssemblyAngularVelocity = Vector3.zero; tRoot.CFrame = CFrame.new(centerPos) end)
            task.wait(0.02)
            tRoot.Anchored = true
            onStatus("Grab成功")

            returnToOrigin(originPos)
            task.wait(0.2)

            if not isStopping then
                onStatus("Release...")
                tRoot.Anchored = false
                ungrab(tRoot)
                task.wait(0.5)
            end

            if not isStopping then
                onStatus("回転中... (停止ボタンで終了)")
                -- ★ 回転中Line Lag常時ON
                if ROTATION_KEEP_LAG and not isSpamming then startLineLag(KICK_ALL_LAG_SEND) end

                local loopIdx = 0
                local lastRootRefresh = 0
                while not isStopping do
                    if ROTATION_KEEP_LAG and not isSpamming then startLineLag(KICK_ALL_LAG_SEND) end
                    if not (targetP and targetP.Parent) then
                        onStatus("対象がサーバーから退出しました")
                        break
                    end
                    local now = tick()
                    if now - lastRootRefresh >= ROOT_REFRESH_SEC then
                        lastRootRefresh = now
                        local tr = targetP.Character and targetP.Character:FindFirstChild("HumanoidRootPart")
                        if tr and tr.Parent then
                            loopIdx = loopIdx + 1
                            if loopIdx % SET_NW_INTERVAL == 1 then SetNetworkOwner(tr) end
                            tr.Anchored = false
                            tr.CFrame = CFrame.new(centerPos)
                            ungrab(tr)
                        end
                    end
                    task.wait()
                end
            end
            task.wait(0.3)
            local tr = targetP.Character and targetP.Character:FindFirstChild("HumanoidRootPart")
            if tr then tr.Anchored = false; ungrab(tr); if TeleportToGround then pcall(function() TeleportToGround:FireServer(tr) end) end end
            onStatus("完了")
        end)
        if not success then onStatus("Error") end
        isSingleKicking = false; isStopping = false
        stopLineLag()
        scheduleLagAfterKick(lagAmount)
    end)
end

-- ========================================
-- 5. Clash 関数
-- ========================================
local function clashF1()
    if not pcall(function()
        local rbxGeneral = TextChatService:FindFirstChild("TextChannels") and TextChatService.TextChannels:FindFirstChild("RBXGeneral")
        if rbxGeneral then rbxGeneral:SendAsync("Server clash") end
    end) then
        local smr = ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents") and ReplicatedStorage.DefaultChatSystemChatEvents:FindFirstChild("SayMessageRequest")
        if smr then smr:FireServer("Server clash", "All") end
    end
end

local function executeClash(onStatus)
    if clashRunning then if onStatus then onStatus("既に実行中...") end; return end
    if isCooldown then if onStatus then onStatus("クールダウン中...") end; return end
    clashRunning = true
    if onStatus then onStatus("Clash 実行中...") end
    clashF1()
    if updateTexturesChoice then
        for _ = 1, 3 do updateTexturesChoice:FireServer(clashPayload) end
    end
    if dataRemoteEvent then
        for _ = 1, 1000000 do dataRemoteEvent:FireServer() end
    end
    clashRunning = false
    isCooldown = true
    if onStatus then onStatus("Clash 完了 → 5秒クールダウン") end
    task.wait(5)
    isCooldown = false
    if onStatus then onStatus("待機中...") end
end

LocalPlayer.Chatted:Connect(function(msg)
    if msg:lower() == "/shutdown" then executeClash(nil) end
end)

-- ========================================
-- 6. Utility 関数
-- ========================================
local function applyJump()
    local hum = getHum(); if hum then hum.JumpPower = jumpValue end
end

local directMoveConnection = nil
local function setDirectMoveSpeed(v) directMoveSpeed = v; speedValue = v end

local function startDirectMove()
    if directMoveConnection then return end
    directMoveConnection = RunService.RenderStepped:Connect(function(dt)
        if not directMoveEnabled then return end
        local char = LocalPlayer.Character; if not char then return end
        local hrp = char:FindFirstChild("HumanoidRootPart"); if not hrp then return end
        local hum = char:FindFirstChildOfClass("Humanoid"); if not hum or hum.Health <= 0 then return end
        local moveDir = hum.MoveDirection
        if moveDir.Magnitude < 0.05 then return end
        local dir = Vector3.new(moveDir.X, 0, moveDir.Z)
        if dir.Magnitude < 0.01 then return end
        dir = dir.Unit
        local step = directMoveSpeed * dt
        local newPos = hrp.Position + dir * step
        hrp.CFrame = CFrame.new(newPos, newPos + dir)
    end)
end

local function stopDirectMove()
    if directMoveConnection then pcall(function() directMoveConnection:Disconnect() end); directMoveConnection = nil end
end

local function noclipApply()
    local char = LocalPlayer.Character; if not char then return end
    for _, p in ipairs(char:GetDescendants()) do
        if p:IsA("BasePart") then
            if noclipOriginals[p] == nil then noclipOriginals[p] = p.CanCollide end
            p.CanCollide = false
        end
    end
end

local function noclipRestore()
    for p, orig in pairs(noclipOriginals) do if p and p.Parent then p.CanCollide = orig end end
    noclipOriginals = {}
end

RunService.Stepped:Connect(function() if noclipEnabled then noclipApply() end end)

UserInputService.JumpRequest:Connect(function()
    if infJumpEnabled then local hum = getHum(); if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end end
end)

-- ESP
local function createESPFor(plr)
    if plr == LocalPlayer or espObjects[plr] then return end
    local char = plr.Character; if not char then return end
    local hl = Instance.new("Highlight")
    hl.FillColor = Color3.fromRGB(255, 50, 50)
    hl.OutlineColor = Color3.fromRGB(255, 255, 255)
    hl.FillTransparency = 0.5; hl.OutlineTransparency = 0
    hl.Adornee = char; hl.Parent = char
    local store = {hl}
    local head = char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
    if head then
        local billboard = Instance.new("BillboardGui")
        billboard.Name = "ESPName"; billboard.Size = UDim2.new(0, 200, 0, 28)
        billboard.StudsOffset = Vector3.new(0, 2.5, 0); billboard.AlwaysOnTop = true
        billboard.Parent = head
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, 0, 1, 0); lbl.BackgroundTransparency = 1
        lbl.TextColor3 = Color3.fromRGB(255, 80, 80); lbl.TextStrokeTransparency = 0
        lbl.TextStrokeColor3 = Color3.fromRGB(0, 0, 0); lbl.TextScaled = true
        lbl.Font = Enum.Font.GothamBold; lbl.Text = plr.Name; lbl.Parent = billboard
        table.insert(store, billboard)
    end
    espObjects[plr] = store
end

local function clearESPFor(plr)
    local obj = espObjects[plr]
    if obj then for _, o in ipairs(obj) do if o and o.Parent then o:Destroy() end end; espObjects[plr] = nil end
end

local function clearAllESP()
    local list = {}; for plr, _ in pairs(espObjects) do table.insert(list, plr) end
    for _, plr in ipairs(list) do clearESPFor(plr) end
end

local function refreshESP()
    if not espEnabled then return end
    for _, plr in ipairs(Players:GetPlayers()) do createESPFor(plr) end
end

-- FPS計測
RunService.RenderStepped:Connect(function()
    frameCount = frameCount + 1
    local now = tick()
    if now - lastFpsTime >= 1 then
        currentFPS = frameCount
        frameCount = 0
        lastFpsTime = now
    end
end)

-- ========================================
-- 7. WindUI (ロゴ拡大)
-- ========================================
local WindUI = loadstring(game:HttpGet("https://github.com/Footagesus/WindUI/releases/latest/download/main.lua"))()

local Window = WindUI:CreateWindow({
    Title = "Luck",
    Icon = "rbxassetid://100338456497147",
    Author = "by Luck_Azuha",
    Folder = "LuckHub",
    Size = UDim2.fromOffset(780, 460),
    Theme = "Dark",
    Transparent = true,
    SideBarWidth = 200,
    Resizable = true,
    HideSearchBar = false,
})

task.spawn(function()
    task.wait(0.5)
    local function resizeLogo(parent)
        for _, obj in ipairs(parent:GetDescendants()) do
            if obj:IsA("ImageLabel") and (string.find(obj.Image, "100338456497147") or string.find(string.lower(obj.Name), "logo") or string.find(string.lower(obj.Name), "icon")) then
                obj.Size = UDim2.new(0, 70, 0, 70)
                obj.Position = UDim2.new(0, 8, 0.5, -35)
                obj.ZIndex = 10
                obj.BackgroundTransparency = 0
                return true
            end
        end
        return false
    end
    local found = resizeLogo(game:GetService("CoreGui"))
    if not found then resizeLogo(LocalPlayer:WaitForChild("PlayerGui")) end
end)

local function notify(title, content, duration)
    pcall(function()
        if Window.Notify then
            Window:Notify({ Title = title, Content = content, Duration = duration or 3 })
        else
            game:GetService("StarterGui"):SetCore("SendNotification", { Title = title, Text = content, Duration = duration or 3 })
        end
    end)
end

-- ========================================
-- Tab: Home
-- ========================================
local HomeTab = Window:Tab({ Title = "Home", Icon = "home" })

pcall(function()
    HomeTab:Image({
        Image = "rbxthumb://type=AvatarHeadShot&id=" .. LocalPlayer.UserId .. "&w=150&h=150",
        Height = 150,
        ScaleType = Enum.ScaleType.Fit,
    })
end)

local greet = "Good Evening"
local hour = tonumber(os.date("%H"))
if hour and hour < 12 then greet = "Good Morning"
elseif hour and hour < 18 then greet = "Good Afternoon" end

HomeTab:Paragraph({
    Title = "Profile",
    Content = greet .. ", " .. LocalPlayer.DisplayName .. " (@" .. LocalPlayer.Name .. ")"
})

HomeTab:Paragraph({ Title = "Time", Content = os.date("%H:%M:%S") })
local fpsLabel = HomeTab:Paragraph({ Title = "FPS", Content = tostring(currentFPS) })
local pingLabel = HomeTab:Paragraph({ Title = "Ping", Content = "0 ms" })
local memLabel = HomeTab:Paragraph({ Title = "Memory", Content = "0 MB" })

task.spawn(function()
    while task.wait(1) do
        pcall(function()
            fpsLabel:SetDesc(tostring(currentFPS))
            local ping = 0
            pcall(function() ping = math.floor(game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()) end)
            pingLabel:SetDesc(ping .. " ms")
            local mem = 0
            pcall(function() mem = math.floor(game:GetService("Stats"):GetTotalMemoryUsageMb()) end)
            memLabel:SetDesc(mem .. " MB")
        end)
    end
end)

-- ========================================
-- Tab: Combat
-- ========================================
local CombatTab = Window:Tab({ Title = "Combat", Icon = "sword" })

CombatTab:Toggle({
    Title = "フレンド保護",
    Value = protectFriends,
    Callback = function(v) protectFriends = v end
})

CombatTab:Button({ Title = "Line Lag (25/frame / 軽量)", Callback = function()
    if isSpamming then stopLineLag(); notify("Lag", "停止") else startLineLag(25); notify("Lag", "25/frame ON") end
end })

CombatTab:Button({ Title = "Line Lag (50/frame)", Callback = function()
    if isSpamming then stopLineLag(); notify("Lag", "停止") else startLineLag(50); notify("Lag", "50/frame ON") end
end })

local kickAllLagBtn
kickAllLagBtn = CombatTab:Button({ Title = "🔥 Blob Kick All (無限回転 / Line Lag常時ON)", Callback = function()
    if isKickAllLag then
        isStopping = true
        stopLineLag()
        notify("Kick", "停止中...")
        return
    end
    if isCombing or isSingleKicking then notify("Kick", "他のキック実行中"); return end
    isKickAllLag = true
    isStopping = false
    pcall(function() kickAllLagBtn:SetTitle("⏹ Stop Blob Kick All") end)
    startLineLag(KICK_ALL_LAG_SEND)
    executeBlobKickAll(function(s) notify("Kick", s) end)
end })

local playerList = {}
for _, p in ipairs(Players:GetPlayers()) do if p ~= LocalPlayer then table.insert(playerList, p.Name) end end

local targetDropdown = CombatTab:Dropdown({
    Title = "Select Target Player",
    Values = playerList,
    Callback = function(option) SelectedTargetName = option end
})

local function updatePlayerList()
    local list = {}
    for _, p in ipairs(Players:GetPlayers()) do if p ~= LocalPlayer then table.insert(list, p.Name) end end
    pcall(function()
        if targetDropdown.SetValues then targetDropdown:SetValues(list)
        elseif targetDropdown.Refresh then targetDropdown:Refresh(list) end
    end)
end
Players.PlayerAdded:Connect(updatePlayerList)
Players.PlayerRemoving:Connect(function(p) if p ~= LocalPlayer then updatePlayerList(); if SelectedTargetName == p.Name then SelectedTargetName = nil end end end)

local blobSingleLagBtn
blobSingleLagBtn = CombatTab:Button({ Title = "Blob Kick Single (Lagあり / Line Lag常時ON)", Callback = function()
    if isSingleKicking then isStopping = true; stopLineLag(); notify("Kick", "停止中..."); return end
    isSingleKicking = true; isStopping = false
    pcall(function() blobSingleLagBtn:SetTitle("⏹ Stop Blob Kick Single") end)
    startLineLag(10)
    executeSingleBlobKick(function(s)
        notify("Kick", s)
        if s == "完了" then pcall(function() blobSingleLagBtn:SetTitle("Blob Kick Single (Lagあり / Line Lag常時ON)") end) end
    end, 10)
end })

local blobSingleNoLagBtn
blobSingleNoLagBtn = CombatTab:Button({ Title = "⚡ Blob Kick Single (Lagなし / Line Lag常時ON)", Callback = function()
    if isSingleKicking then isStopping = true; stopLineLag(); notify("Kick", "停止中..."); return end
    isSingleKicking = true; isStopping = false
    pcall(function() blobSingleNoLagBtn:SetTitle("⏹ Stop Blob Kick Single") end)
    executeSingleBlobKick(function(s)
        notify("Kick", s)
        if s == "完了" then pcall(function() blobSingleNoLagBtn:SetTitle("⚡ Blob Kick Single (Lagなし / Line Lag常時ON)") end) end
    end, nil)
end })

local noBlobAllBtn
noBlobAllBtn = CombatTab:Button({ Title = "No Blob Kick (All / Line Lag常時ON)", Callback = function()
    if isCombing then isStopping = true; stopLineLag(); notify("Kick", "停止中..."); return end
    isCombing = true; isStopping = false
    pcall(function() noBlobAllBtn:SetTitle("⏹ Stop No Blob Kick (All)") end)
    startLineLag(25)
    executeNoBlobKickAll(function(s)
        notify("Kick", s)
        if s == "完了" then pcall(function() noBlobAllBtn:SetTitle("No Blob Kick (All / Line Lag常時ON)") end) end
    end, 25)
end })

local noBlobSingleBtn
noBlobSingleBtn = CombatTab:Button({ Title = "No Blob Kick (Single / Line Lag常時ON)", Callback = function()
    if isSingleKicking then isStopping = true; stopLineLag(); notify("Kick", "停止中..."); return end
    isSingleKicking = true; isStopping = false
    pcall(function() noBlobSingleBtn:SetTitle("⏹ Stop No Blob Kick (Single)") end)
    startLineLag(25)
    executeNoBlobKickSingle(function(s)
        notify("Kick", s)
        if s == "完了" then pcall(function() noBlobSingleBtn:SetTitle("No Blob Kick (Single / Line Lag常時ON)") end) end
    end, 25)
end })

-- ========================================
-- Tab: Utility
-- ========================================
local UtilTab = Window:Tab({ Title = "Utility", Icon = "settings" })

UtilTab:Paragraph({ Title = "Movement & Speed", Content = "移動とスピード設定" })

UtilTab:Toggle({
    Title = "直接移動モード (WalkSpeed不使用)",
    Value = directMoveEnabled,
    Callback = function(v) directMoveEnabled = v; if v then startDirectMove() else stopDirectMove() end end
})

local speedInput = UtilTab:Input({
    Title = "Speed (studs/秒)",
    Value = tostring(directMoveSpeed),
    Placeholder = "16",
    Callback = function(text)
        local num = tonumber(text)
        if num then setDirectMoveSpeed(num) end
    end
})

UtilTab:Button({ Title = "Speed +5", Callback = function()
    local newVal = math.min(directMoveSpeed + 5, 500)
    pcall(function() speedInput:Set(tostring(newVal)) end)
    setDirectMoveSpeed(newVal)
end })
UtilTab:Button({ Title = "Speed -5", Callback = function()
    local newVal = math.max(directMoveSpeed - 5, 0)
    pcall(function() speedInput:Set(tostring(newVal)) end)
    setDirectMoveSpeed(newVal)
end })

UtilTab:Paragraph({ Title = "Jump", Content = "ジャンプ設定" })

local jumpInput = UtilTab:Input({
    Title = "Jump Power",
    Value = tostring(jumpValue),
    Placeholder = "50",
    Callback = function(text)
        local num = tonumber(text)
        if num then jumpValue = num; applyJump() end
    end
})

UtilTab:Button({ Title = "Jump +10", Callback = function()
    local newVal = math.min(jumpValue + 10, 500)
    pcall(function() jumpInput:Set(tostring(newVal)) end)
    jumpValue = newVal; applyJump()
end })
UtilTab:Button({ Title = "Jump -10", Callback = function()
    local newVal = math.max(jumpValue - 10, 0)
    pcall(function() jumpInput:Set(tostring(newVal)) end)
    jumpValue = newVal; applyJump()
end })

UtilTab:Paragraph({ Title = "Miscellaneous", Content = "その他" })

UtilTab:Toggle({ Title = "Noclip", Value = false, Callback = function(v) noclipEnabled = v; if not v then noclipRestore() end end })
UtilTab:Toggle({ Title = "Infinity Jump", Value = false, Callback = function(v) infJumpEnabled = v end })
UtilTab:Toggle({ Title = "Player ESP", Value = false, Callback = function(v) espEnabled = v; if v then refreshESP() else clearAllESP() end end })

UtilTab:Paragraph({ Title = "Teleport", Content = "テレポート" })

local tpList = {}
for _, p in ipairs(Players:GetPlayers()) do if p ~= LocalPlayer then table.insert(tpList, p.Name) end end

local tpDropdown = UtilTab:Dropdown({
    Title = "TP先プレイヤー",
    Values = tpList,
    Callback = function(option) tpTarget = option end
})

local function updateTPList()
    local list = {}
    for _, p in ipairs(Players:GetPlayers()) do if p ~= LocalPlayer then table.insert(list, p.Name) end end
    pcall(function()
        if tpDropdown.SetValues then tpDropdown:SetValues(list)
        elseif tpDropdown.Refresh then tpDropdown:Refresh(list) end
    end)
end
Players.PlayerAdded:Connect(updateTPList)
Players.PlayerRemoving:Connect(updateTPList)

UtilTab:Button({ Title = "選択プレイヤーへTP", Callback = function()
    if not tpTarget then notify("TP", "プレイヤー未選択"); return end
    local target = Players:FindFirstChild(tpTarget)
    if not target then notify("TP", "見つかりません"); return end
    local char, tchar = LocalPlayer.Character, target.Character
    if not char or not tchar then notify("TP", "キャラ未ロード"); return end
    local troot = tchar:FindFirstChild("HumanoidRootPart")
    if not troot then notify("TP", "無効なターゲット"); return end
    char:PivotTo(troot.CFrame + Vector3.new(0, 3, 0))
    notify("TP", target.Name .. " にTP")
end })

-- ========================================
-- Tab: Clash
-- ========================================
local ClashTab = Window:Tab({ Title = "Clash", Icon = "bomb" })
ClashTab:Button({ Title = "💥 Server Clash (Execute)", Callback = function()
    task.spawn(function() executeClash(function(s) notify("Clash", s) end) end)
end })
ClashTab:Paragraph({ Title = "⚠ 警告", Content = "この機能はサーバー全体に負荷をかけます。自分もラグくなるので注意。" })
ClashTab:Paragraph({ Title = "情報", Content = "Payload: 5MB x 3 / DataRemoteEvent: 1,000,000回 / チャット: /shutdown でも実行可" })

-- ========================================
-- Tab: Settings
-- ========================================
local SettingsTab = Window:Tab({ Title = "Settings", Icon = "cog" })

SettingsTab:Button({ Title = "🔄 Clash ステータスリセット", Callback = function()
    isCooldown = false
    notify("Clash", "リセット完了")
end })

SettingsTab:Paragraph({ Title = "DataEvents", Content = (DataEvents and "OK" or "未検出") .. " / UpdateTexturesChoice: " .. (updateTexturesChoice and "OK" or "未検出") .. " / DataRemoteEvent: " .. (dataRemoteEvent and "OK" or "未検出") })

SettingsTab:Button({ Title = "三人称 / 1人称 切替", Callback = function()
    if LocalPlayer.CameraMode == Enum.CameraMode.Classic then
        LocalPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
        notify("Camera", "1人称")
    else
        LocalPlayer.CameraMode = Enum.CameraMode.Classic
        pcall(function() LocalPlayer.CameraMaxZoomDistance = 128 end)
        notify("Camera", "3人称")
    end
end })

-- ========================================
-- 初期化
-- ========================================
startDirectMove()

local function hookCharacterAdded(plr)
    if plr == LocalPlayer then return end
    plr.CharacterAdded:Connect(function()
        task.wait(0.5)
        if espEnabled then clearESPFor(plr); createESPFor(plr) end
    end)
end
for _, plr in ipairs(Players:GetPlayers()) do if plr ~= LocalPlayer then hookCharacterAdded(plr) end end
Players.PlayerAdded:Connect(function(plr) if plr ~= LocalPlayer then hookCharacterAdded(plr) end end)
Players.PlayerRemoving:Connect(function(plr) clearESPFor(plr) end)

LocalPlayer.CharacterAdded:Connect(function(char)
    local hum = char:WaitForChild("Humanoid", 5)
    if hum then task.wait(0.5); hum.JumpPower = jumpValue end
    noclipOriginals = {}
    if directMoveEnabled then stopDirectMove(); startDirectMove() end
end)

print("[Luck Hub] Complete Edition (Line Lag ON during rotation) Loaded.")
