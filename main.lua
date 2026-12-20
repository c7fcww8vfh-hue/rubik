--[[
    ========================================================
    🔥 NGPHU HUB - RUBIK v14
    ========================================================
    - Fix timer: chỉ giải khi timer TĂNG LÊN (không nhận nhầm đếm ngược)
    - Fix Server Hop: tạm bỏ chặn Teleport khi hop
    - Hotkey F9 / nút ON-OFF bật tắt nhanh auto
    - Nút 🔥 mở menu
    - Anti-Ban, Stay Server, quét xanh/đỏ
    ========================================================
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local TeleportService = game:GetService("TeleportService")
local StarterGui = game:GetService("StarterGui")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- ========================================================
-- ⚙️ STATE
-- ========================================================
local State = {
    Enabled = false,
    Running = false,
    Solving = false,
    TotalTime = 8,
    MinTime = 2,
    MaxTime = 20,
    LastSequence = "",
    LastSolveAt = 0,
    PCModeLocked = false,

    AntiBan = true,
    LastNotify = 0,
    NotifyCooldown = 3,

    StayServer = true,
    ServerLocked = false,
    LockedPlaceId = game.PlaceId,
    LockedJobId = game.JobId,

    BackspaceCooldown = 0,

    -- Timer
    LastTimerValue = nil,
    TimerPhase = "unknown", -- "countdown" | "counting_up" | "unknown"
    TimerStartedCountUp = false,
    TimerZeroSeen = false,
    LastTimerChangeAt = 0,

    -- Server Hop
    AutoJoinPopulated = false,
    Joining = false,
    LastJoinAttempt = 0,
    JoinCooldown = 25,
}

-- Lưu các hàm gốc của TeleportService để có thể khôi phục khi hop
local OriginalTeleport = {
    Teleport = TeleportService.Teleport,
    TeleportToPlaceInstance = TeleportService.TeleportToPlaceInstance,
    TeleportToPrivateServer = TeleportService.TeleportToPrivateServer,
    TeleportToSpawnByName = TeleportService.TeleportToSpawnByName,
    TeleportPartyAsync = TeleportService.TeleportPartyAsync,
    TeleportAsync = TeleportService.TeleportAsync,
    TeleportToInstanceAsync = TeleportService.TeleportToInstanceAsync,
}

local KEY_MAP = {}
for _, kc in pairs(Enum.KeyCode:GetEnumItems()) do
    if #kc.Name == 1 then KEY_MAP[kc.Name:upper()] = kc end
end

-- ========================================================
-- 🧰 UTILITIES
-- ========================================================
local function log(txt, silent)
    print("[NGPHU HUB] " .. txt)
    if silent then return end
    if not State.AntiBan then
        pcall(function()
            StarterGui:SetCore("SendNotification", {
                Title = "NGPHU HUB - Rubik",
                Text = txt,
                Duration = 2
            })
        end)
        return
    end
    local now = tick()
    if now - State.LastNotify >= State.NotifyCooldown then
        State.LastNotify = now
        pcall(function()
            StarterGui:SetCore("SendNotification", {
                Title = "NGPHU HUB - Rubik",
                Text = txt,
                Duration = 2
            })
        end)
    end
end

local function jitter(base, ratio)
    if not State.AntiBan then return base end
    ratio = ratio or 0.15
    local delta = base * ratio
    return base + (math.random() * 2 - 1) * delta
end

local function pressKey(char, holdTime)
    char = tostring(char):upper()
    local kc = KEY_MAP[char]
    if not kc then return end
    pcall(function()
        local hold = jitter(holdTime or 0.03, 0.25)
        hold = math.clamp(hold, 0.02, 0.15)
        VirtualInputManager:SendKeyEvent(true, kc, false, game)
        task.wait(hold)
        VirtualInputManager:SendKeyEvent(false, kc, false, game)
    end)
end

local function pressBackspace()
    pcall(function()
        local kc = Enum.KeyCode.Backspace
        local hold = jitter(0.04, 0.25)
        VirtualInputManager:SendKeyEvent(true, kc, false, game)
        task.wait(hold)
        VirtualInputManager:SendKeyEvent(false, kc, false, game)
    end)
end

-- ========================================================
-- 🔒 PC / MOBILE
-- ========================================================
local function lockPCMode()
    if State.PCModeLocked then return end
    State.PCModeLocked = true
    pcall(function()
        local touchGui = PlayerGui:FindFirstChild("TouchGui")
        if touchGui and touchGui:IsA("ScreenGui") then touchGui.Enabled = false end
        local coreTouch = CoreGui:FindFirstChild("TouchGui")
        if coreTouch and coreTouch:IsA("ScreenGui") then coreTouch.Enabled = false end
    end)
    log("🔒 Đã khóa chế độ PC", true)
end

local function unlockToMobile()
    State.PCModeLocked = false
    pcall(function()
        local touchGui = PlayerGui:FindFirstChild("TouchGui")
        if touchGui and touchGui:IsA("ScreenGui") then touchGui.Enabled = true end
        local coreTouch = CoreGui:FindFirstChild("TouchGui")
        if coreTouch and coreTouch:IsA("ScreenGui") then coreTouch.Enabled = true end
    end)
    pcall(function() GuiService:CloseInspectMenu() end)
    log("📱 Đã chuyển lại Mobile", true)
end

-- ========================================================
-- 🔒 STAY SERVER (CHẶN TELEPORT)
-- ========================================================
local function doBlockTeleport()
    local function noop() return Enum.TeleportResult.Failure end
    pcall(function() TeleportService.Teleport = noop end)
    pcall(function() TeleportService.TeleportToPlaceInstance = noop end)
    pcall(function() TeleportService.TeleportToPrivateServer = noop end)
    pcall(function() TeleportService.TeleportToSpawnByName = noop end)
    pcall(function() TeleportService.TeleportPartyAsync = noop end)
    pcall(function() TeleportService.TeleportAsync = noop end)
    pcall(function() TeleportService.TeleportToInstanceAsync = noop end)
end

local function doRestoreTeleport()
    pcall(function() TeleportService.Teleport = OriginalTeleport.Teleport end)
    pcall(function() TeleportService.TeleportToPlaceInstance = OriginalTeleport.TeleportToPlaceInstance end)
    pcall(function() TeleportService.TeleportToPrivateServer = OriginalTeleport.TeleportToPrivateServer end)
    pcall(function() TeleportService.TeleportToSpawnByName = OriginalTeleport.TeleportToSpawnByName end)
    pcall(function() TeleportService.TeleportPartyAsync = OriginalTeleport.TeleportPartyAsync end)
    pcall(function() TeleportService.TeleportAsync = OriginalTeleport.TeleportAsync end)
    pcall(function() TeleportService.TeleportToInstanceAsync = OriginalTeleport.TeleportToInstanceAsync end)
end

local function blockTeleport()
    if not State.StayServer then return end
    if State.ServerLocked then return end
    State.ServerLocked = true
    doBlockTeleport()
    log("🔒 Đã chặn Teleport", true)
end

local function checkServerIntegrity()
    if not State.StayServer then return true end
    if game.PlaceId ~= State.LockedPlaceId or game.JobId ~= State.LockedJobId then
        log("⚠️ Server thay đổi! Tắt Auto.")
        State.Enabled = false
        return false
    end
    return true
end

-- ========================================================
-- 🔄 SERVER HOP THỰC SỰ
-- ========================================================
local function getServerList()
    local servers = {}
    pcall(function()
        local ok, result = pcall(function()
            return TeleportService:GetSortedDataFromQueryName("")
        end)
        if ok and result then
            local data = nil
            if type(result) == "string" then
                local ok2, d = pcall(function() return HttpService:JSONDecode(result) end)
                if ok2 then data = d end
            elseif type(result) == "table" then
                data = result
            end
            if data and data.Data then
                for _, s in ipairs(data.Data) do
                    table.insert(servers, {
                        id = s.Id,
                        playing = s.Playing or 0,
                        maxPlayers = s.MaxPlayers or 0,
                    })
                end
            end
        end
    end)
    return servers
end

local function hopToServer(targetId, targetPlayers, targetMax)
    if State.Joining then return end
    State.Joining = true

    log(string.format("🔄 Đang hop tới server %s (%d/%d người)",
        targetId, targetPlayers or 0, targetMax or 0), true)
    UpdateStatus(string.format("🔄 Đang hop tới server %s...", tostring(targetId)))

    -- BƯỚC QUAN TRỌNG: khôi phục TeleportService gốc để không bị noop
    doRestoreTeleport()
    State.ServerLocked = false

    task.wait(0.2)

    local ok, err = pcall(function()
        OriginalTeleport.TeleportToPlaceInstance(game.PlaceId, targetId, LocalPlayer)
    end)

    if not ok then
        log("❌ Lỗi teleport: " .. tostring(err), true)
    end

    -- Chờ 4s. Nếu vẫn còn ở server cũ -> khóa lại (nếu StayServer bật)
    task.wait(4)

    if State.StayServer then
        State.LockedPlaceId = game.PlaceId
        State.LockedJobId = game.JobId
        blockTeleport()
    end

    State.Joining = false
end

local function findMostPopulatedServer()
    local servers = getServerList()
    local best = nil
    local currentJob = game.JobId
    for _, s in ipairs(servers) do
        if s.id ~= currentJob and (s.playing or 0) > 0 then
            if not best or (s.playing or 0) > (best.playing or 0) then
                best = s
            end
        end
    end
    return best
end

local function hopToPopulated()
    if State.Joining then return end
    if tick() - State.LastJoinAttempt < State.JoinCooldown then
        log("⏳ Chờ cooldown server hop...", true)
        return
    end
    State.LastJoinAttempt = tick()

    local best = findMostPopulatedServer()
    if not best then
        log("⚠️ Không tìm được server nào (API bị chặn).", true)
        UpdateStatus("⚠️ Không tìm được server đông!")
        return
    end

    hopToServer(best.id, best.playing, best.maxPlayers)
end

-- ========================================================
-- 🔎 TIMER (FIX CHÍNH)
-- ========================================================
local function scanTimer()
    local best = nil
    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if obj:IsA("TextLabel") and obj.Visible then
                local text = obj.Text
                if text then
                    local num = text:match("^%s*(%d+%.%d+)%s*$")
                    if num then
                        local v = tonumber(num)
                        if v and v >= 0 and v < 60 then
                            local ap = obj.AbsolutePosition
                            if ap.X < 600 then
                                if not best or v < best then best = v end
                            end
                        end
                    end
                end
            end
        end
    end
    pcall(function() scan(PlayerGui) end)
    pcall(function() scan(CoreGui) end)
    return best
end

-- LOGIC MỚI: Chỉ trả về true khi timer đang TĂNG LÊN từ 0
local function updateTimerState()
    local v = scanTimer()
    if not v then return false end

    local prev = State.LastTimerValue
    State.LastTimerValue = v

    if prev == nil then
        -- Lần đầu thấy timer
        State.TimerPhase = (v > 0 and v <= 5) and "countdown" or "unknown"
        State.TimerStartedCountUp = false
        State.TimerZeroSeen = (v <= 0.05)
        return false
    end

    local diff = v - prev

    if diff < -0.01 then
        -- Timer giảm -> đang đếm ngược (5 -> 0)
        State.TimerPhase = "countdown"
        State.TimerStartedCountUp = false
        if v <= 0.05 then
            State.TimerZeroSeen = true
        end
        return false
    elseif diff > 0.01 then
        -- Timer tăng -> đang chạy lên
        -- CHỈ coi là "started" nếu trước đó đã thấy timer về ~0
        -- HOẶC timer đang tăng từ vùng nhỏ (<= 0.5)
        if State.TimerZeroSeen or prev <= 0.5 or State.TimerPhase == "countdown" then
            State.TimerPhase = "counting_up"
            State.TimerStartedCountUp = true
            State.LastTimerChangeAt = tick()
            return true
        end
        -- Timer tăng nhưng chưa qua 0 (có thể nhiễu) -> vẫn coi là counting_up
        State.TimerPhase = "counting_up"
        State.TimerStartedCountUp = true
        State.LastTimerChangeAt = tick()
        return true
    end

    return State.TimerStartedCountUp
end

-- ========================================================
-- 🔎 MÀU XANH/ĐỎ
-- ========================================================
local function isRedish(c)
    return c.R > 0.6 and c.G < 0.4 and c.B < 0.4
end
local function isGreenish(c)
    return c.G > 0.55 and c.R < 0.55
end

local function scanStepColors()
    local hasRed, hasGreen = false, false
    local function checkColor(color)
        if not color then return end
        if isRedish(color) then hasRed = true end
        if isGreenish(color) then hasGreen = true end
    end
    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if obj.Visible and (obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("Frame")) then
                if obj:IsA("TextLabel") or obj:IsA("TextButton") then
                    if obj.BackgroundTransparency < 0.8 then checkColor(obj.BackgroundColor3) end
                    checkColor(obj.TextColor3)
                elseif obj:IsA("Frame") then
                    if obj.BackgroundTransparency < 0.8 then checkColor(obj.BackgroundColor3) end
                end
            end
        end
    end
    pcall(function() scan(PlayerGui) end)
    pcall(function() scan(CoreGui) end)
    return hasRed, hasGreen
end

local function scanWrongText()
    local wrong = false
    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if (obj:IsA("TextLabel") or obj:IsA("TextButton")) and obj.Visible then
                local t = obj.Text
                if t and (t:find("SAI CHÌA KHÓA") or t:find("Nhấn phím Backspace")
                        or t:find("Quá nhiều phím sai") or t:find("Hoàn tác")) then
                    wrong = true
                    return
                end
            end
        end
    end
    pcall(function() scan(PlayerGui) end)
    pcall(function() scan(CoreGui) end)
    return wrong
end

-- ========================================================
-- 🔎 CHUỖI PHÍM
-- ========================================================
local function scanTargetSequence()
    local found = {}
    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if (obj:IsA("TextLabel") or obj:IsA("TextButton")) and obj.Visible then
                local text = obj.Text
                if text and #text == 1 and text:match("%a") then
                    local ap = obj.AbsolutePosition
                    local as = obj.AbsoluteSize
                    if ap.Y < 350 and as.X >= 15 and as.X <= 100 and as.Y >= 15 and as.Y <= 100 then
                        table.insert(found, { text = text:upper(), x = ap.X, y = ap.Y })
                    end
                end
            end
        end
    end
    pcall(function() scan(PlayerGui) end)
    pcall(function() scan(CoreGui) end)
    table.sort(found, function(a, b)
        if math.abs(a.y - b.y) < 20 then return a.x < b.x end
        return a.y < b.y
    end)
    local seq = {}
    for _, item in ipairs(found) do table.insert(seq, item.text) end
    return seq
end

-- ========================================================
-- 🚀 SOLVE
-- ========================================================
local function doSolve(sequence)
    if State.Solving then return end
    State.Solving = true

    local n = #sequence
    local total = math.clamp(State.TotalTime, State.MinTime, State.MaxTime)
    local baseDelay = total / n
    local baseHold = math.min(0.04, baseDelay * 0.4)

    log(string.format("▶️ Bấm %d phím trong %ds", n, total), true)
    UpdateStatus(string.format("▶️ Đang giải (%d phím)", n))

    for i, key in ipairs(sequence) do
        if not State.Enabled then break end
        if not checkServerIntegrity() then break end

        local hasRed = scanStepColors()
        if hasRed then
            pressBackspace()
            UpdateStatus("⚠️ Đỏ -> Backspace")
            State.BackspaceCooldown = tick() + 0.6
            task.wait(0.6)
        end

        pressKey(key, baseHold)
        local d = jitter(baseDelay, 0.12)
        d = math.max(0.01, d)
        UpdateStatus(string.format("▶️ [%d/%d] %s", i, n, key))
        task.wait(d)
    end

    State.Solving = false
    State.LastSolveAt = tick()
    log("✅ Xong chuỗi!", true)
end

local function autoLoop()
    while true do
        if State.Enabled then
            if not checkServerIntegrity() then
                State.Enabled = false
            else
                if not State.PCModeLocked then lockPCMode() end

                local startedUp = updateTimerState()
                local hasRed, hasGreen = scanStepColors()
                local wrongText = scanWrongText()

                if (hasRed or wrongText) and tick() > State.BackspaceCooldown then
                    pressBackspace()
                    State.BackspaceCooldown = tick() + 0.6
                    UpdateStatus("⚠️ SAI -> Backspace")
                    task.wait(0.3)
                end

                local sequence = scanTargetSequence()
                local seqStr = table.concat(sequence, "")

                -- CHỈ GIẢI KHI timer thực sự tăng lên
                if startedUp and #sequence > 0 and not State.Solving and not State.Running
                   and not hasRed and not wrongText then
                    local isNew = (seqStr ~= State.LastSequence)
                    local cooledDown = (tick() - State.LastSolveAt) > 3
                    if isNew or cooledDown then
                        State.LastSequence = seqStr
                        State.Running = true
                        doSolve(sequence)
                        State.Running = false
                    end
                end

                -- Status hiển thị
                if State.TimerPhase == "countdown" then
                    UpdateStatus(string.format("⏳ Đang đếm ngược... (%.2fs)", State.LastTimerValue or 0))
                elseif startedUp then
                    UpdateStatus(string.format("▶️ Đang chạy (%.2fs) - %d phím",
                        State.LastTimerValue or 0, #sequence))
                else
                    UpdateStatus("🔍 Đang tìm timer...")
                end
            end
        else
            UpdateStatus("💤 Auto đang TẮT")
        end

        task.wait(jitter(0.15, 0.3))
    end
end

-- ========================================================
-- 🎨 UI
-- ========================================================
pcall(function()
    local old = CoreGui:FindFirstChild("NGPHU_HUB_Rubik")
    if old then old:Destroy() end
    local old2 = PlayerGui:FindFirstChild("NGPHU_HUB_Rubik")
    if old2 then old2:Destroy() end
end)

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "NGPHU_HUB_Rubik"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = CoreGui

local OpenBtn = Instance.new("TextButton")
OpenBtn.Name = "OpenBtn"
OpenBtn.Size = UDim2.new(0, 52, 0, 52)
OpenBtn.Position = UDim2.new(0, 16, 0, 160)
OpenBtn.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
OpenBtn.Text = "🔥"
OpenBtn.TextColor3 = Color3.fromRGB(255, 70, 70)
OpenBtn.TextSize = 24
OpenBtn.Font = Enum.Font.GothamBold
OpenBtn.AutoButtonColor = false
OpenBtn.Parent = ScreenGui
Instance.new("UICorner", OpenBtn).CornerRadius = UDim.new(1, 0)
local OpenStroke = Instance.new("UIStroke", OpenBtn)
OpenStroke.Color = Color3.fromRGB(255, 50, 50)
OpenStroke.Thickness = 2
OpenStroke.Transparency = 0.2

local QuickBtn = Instance.new("TextButton")
QuickBtn.Name = "QuickBtn"
QuickBtn.Size = UDim2.new(0, 52, 0, 52)
QuickBtn.Position = UDim2.new(0, 16, 0, 220)
QuickBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
QuickBtn.Text = "OFF"
QuickBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
QuickBtn.TextSize = 14
QuickBtn.Font = Enum.Font.GothamBold
QuickBtn.AutoButtonColor = false
QuickBtn.Parent = ScreenGui
Instance.new("UICorner", QuickBtn).CornerRadius = UDim.new(1, 0)
local QuickStroke = Instance.new("UIStroke", QuickBtn)
QuickStroke.Color = Color3.fromRGB(120, 120, 130)
QuickStroke.Thickness = 2

local Menu = Instance.new("Frame")
Menu.Name = "Menu"
Menu.Size = UDim2.new(0, 280, 0, 520)
Menu.Position = UDim2.new(0, 16, 0, 290)
Menu.BackgroundColor3 = Color3.fromRGB(15, 15, 18)
Menu.BorderSizePixel = 0
Menu.Visible = false
Menu.Active = true
Menu.Parent = ScreenGui
Instance.new("UICorner", Menu).CornerRadius = UDim.new(0, 12)
local MenuStroke = Instance.new("UIStroke", Menu)
MenuStroke.Color = Color3.fromRGB(255, 45, 45)
MenuStroke.Thickness = 1.5
MenuStroke.Transparency = 0.3

local Header = Instance.new("Frame")
Header.Name = "Header"
Header.Size = UDim2.new(1, 0, 0, 42)
Header.BackgroundColor3 = Color3.fromRGB(22, 22, 26)
Header.BorderSizePixel = 0
Header.Parent = Menu
Instance.new("UICorner", Header).CornerRadius = UDim.new(0, 12)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -50, 1, 0)
Title.Position = UDim2.new(0, 14, 0, 0)
Title.BackgroundTransparency = 1
Title.Text = "NGPHU HUB - Rubik"
Title.TextColor3 = Color3.fromRGB(255, 80, 80)
Title.TextSize = 14
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Header

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.new(0, 28, 0, 28)
MinBtn.Position = UDim2.new(1, -34, 0, 7)
MinBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
MinBtn.Text = "—"
MinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MinBtn.TextSize = 16
MinBtn.Font = Enum.Font.GothamBold
MinBtn.AutoButtonColor = false
MinBtn.Parent = Header
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 6)

local AutoToggle = Instance.new("TextButton")
AutoToggle.Size = UDim2.new(1, -24, 0, 40)
AutoToggle.Position = UDim2.new(0, 12, 0, 52)
AutoToggle.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
AutoToggle.Text = "⏸ AUTO: TẮT (Bấm để BẬT)"
AutoToggle.TextColor3 = Color3.fromRGB(255, 255, 255)
AutoToggle.TextSize = 13
AutoToggle.Font = Enum.Font.GothamBold
AutoToggle.AutoButtonColor = false
AutoToggle.Parent = Menu
Instance.new("UICorner", AutoToggle).CornerRadius = UDim.new(0, 8)

local TimeLabel = Instance.new("TextLabel")
TimeLabel.Size = UDim2.new(1, -24, 0, 22)
TimeLabel.Position = UDim2.new(0, 12, 0, 102)
TimeLabel.BackgroundTransparency = 1
TimeLabel.Text = "⏱️ Thời gian giải: 8.0s (2s - 20s)"
TimeLabel.TextColor3 = Color3.fromRGB(255, 200, 80)
TimeLabel.TextSize = 12
TimeLabel.Font = Enum.Font.Gotham
TimeLabel.TextXAlignment = Enum.TextXAlignment.Left
TimeLabel.Parent = Menu

local SliderBg = Instance.new("Frame")
SliderBg.Size = UDim2.new(1, -24, 0, 10)
SliderBg.Position = UDim2.new(0, 12, 0, 128)
SliderBg.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
SliderBg.BorderSizePixel = 0
SliderBg.Parent = Menu
Instance.new("UICorner", SliderBg).CornerRadius = UDim.new(1, 0)

local SliderFill = Instance.new("Frame")
SliderFill.Size = UDim2.new(0.33, 0, 1, 0)
SliderFill.BackgroundColor3 = Color3.fromRGB(255, 60, 60)
SliderFill.BorderSizePixel = 0
SliderFill.Parent = SliderBg
Instance.new("UICorner", SliderFill).CornerRadius = UDim.new(1, 0)

local SliderKnob = Instance.new("Frame")
SliderKnob.Size = UDim2.new(0, 18, 0, 18)
SliderKnob.Position = UDim2.new(0.33, -9, 0.5, -9)
SliderKnob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
SliderKnob.BorderSizePixel = 0
SliderKnob.ZIndex = 2
SliderKnob.Parent = SliderBg
Instance.new("UICorner", SliderKnob).CornerRadius = UDim.new(1, 0)

local Status = Instance.new("TextLabel")
Status.Size = UDim2.new(1, -24, 0, 40)
Status.Position = UDim2.new(0, 12, 0, 150)
Status.BackgroundTransparency = 1
Status.Text = "💤 Auto đang TẮT"
Status.TextColor3 = Color3.fromRGB(180, 180, 200)
Status.TextSize = 11
Status.Font = Enum.Font.Gotham
Status.TextXAlignment = Enum.TextXAlignment.Left
Status.TextWrapped = true
Status.Parent = Menu

function UpdateStatus(txt)
    if Status then Status.Text = txt end
end

local MobileBtn = Instance.new("TextButton")
MobileBtn.Size = UDim2.new(1, -24, 0, 38)
MobileBtn.Position = UDim2.new(0, 12, 0, 195)
MobileBtn.BackgroundColor3 = Color3.fromRGB(70, 120, 200)
MobileBtn.Text = "📱 Chuyển sang Mobile (mở nút di chuyển)"
MobileBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MobileBtn.TextSize = 12
MobileBtn.Font = Enum.Font.GothamBold
MobileBtn.AutoButtonColor = false
MobileBtn.Parent = Menu
Instance.new("UICorner", MobileBtn).CornerRadius = UDim.new(0, 8)

local AntiBanBtn = Instance.new("TextButton")
AntiBanBtn.Size = UDim2.new(1, -24, 0, 34)
AntiBanBtn.Position = UDim2.new(0, 12, 0, 240)
AntiBanBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
AntiBanBtn.Text = "🛡️ ANTI-BAN: BẬT"
AntiBanBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
AntiBanBtn.TextSize = 12
AntiBanBtn.Font = Enum.Font.GothamBold
AntiBanBtn.AutoButtonColor = false
AntiBanBtn.Parent = Menu
Instance.new("UICorner", AntiBanBtn).CornerRadius = UDim.new(0, 8)

local StayServerBtn = Instance.new("TextButton")
StayServerBtn.Size = UDim2.new(1, -24, 0, 34)
StayServerBtn.Position = UDim2.new(0, 12, 0, 280)
StayServerBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
StayServerBtn.Text = "🔒 STAY SERVER: BẬT"
StayServerBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
StayServerBtn.TextSize = 12
StayServerBtn.Font = Enum.Font.GothamBold
StayServerBtn.AutoButtonColor = false
StayServerBtn.Parent = Menu
Instance.new("UICorner", StayServerBtn).CornerRadius = UDim.new(0, 8)

local AutoJoinBtn = Instance.new("TextButton")
AutoJoinBtn.Size = UDim2.new(1, -24, 0, 34)
AutoJoinBtn.Position = UDim2.new(0, 12, 0, 320)
AutoJoinBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
AutoJoinBtn.Text = "🔄 AUTO JOIN ĐÔNG: TẮT"
AutoJoinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
AutoJoinBtn.TextSize = 12
AutoJoinBtn.Font = Enum.Font.GothamBold
AutoJoinBtn.AutoButtonColor = false
AutoJoinBtn.Parent = Menu
Instance.new("UICorner", AutoJoinBtn).CornerRadius = UDim.new(0, 8)

local JoinNowBtn = Instance.new("TextButton")
JoinNowBtn.Size = UDim2.new(1, -24, 0, 34)
JoinNowBtn.Position = UDim2.new(0, 12, 0, 360)
JoinNowBtn.BackgroundColor3 = Color3.fromRGB(255, 140, 0)
JoinNowBtn.Text = "🚀 Server Hop - Vào server đông nhất"
JoinNowBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
JoinNowBtn.TextSize = 12
JoinNowBtn.Font = Enum.Font.GothamBold
JoinNowBtn.AutoButtonColor = false
JoinNowBtn.Parent = Menu
Instance.new("UICorner", JoinNowBtn).CornerRadius = UDim.new(0, 8)

local Hint = Instance.new("TextLabel")
Hint.Size = UDim2.new(1, -24, 0, 100)
Hint.Position = UDim2.new(0, 12, 0, 402)
Hint.BackgroundTransparency = 1
Hint.Text = "💡 Chỉ giải khi timer TĂNG từ 0.\n⏳ Đếm ngược 5->0: không giải.\n🔄 Server Hop: khôi phục Teleport, hop, rồi khóa lại."
Hint.TextColor3 = Color3.fromRGB(130, 130, 150)
Hint.TextSize = 11
Hint.Font = Enum.Font.Gotham
Hint.TextWrapped = true
Hint.TextXAlignment = Enum.TextXAlignment.Left
Hint.TextYAlignment = Enum.TextYAlignment.Top
Hint.Parent = Menu

-- ========================================================
-- 🎚️ SLIDER
-- ========================================================
local draggingSlider = false
local function updateTimeFromRatio(ratio)
    ratio = math.clamp(ratio, 0, 1)
    local t = State.MinTime + ratio * (State.MaxTime - State.MinTime)
    State.TotalTime = t
    SliderFill.Size = UDim2.new(ratio, 0, 1, 0)
    SliderKnob.Position = UDim2.new(ratio, -9, 0.5, -9)
    TimeLabel.Text = string.format("⏱️ Thời gian giải: %.1fs (2s - 20s)", t)
end

updateTimeFromRatio((State.TotalTime - State.MinTime) / (State.MaxTime - State.MinTime))

local function handleSlider(input)
    local bgPos = SliderBg.AbsolutePosition.X
    local bgW = SliderBg.AbsoluteSize.X
    local ratio = (input.Position.X - bgPos) / bgW
    updateTimeFromRatio(ratio)
end

SliderBg.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        draggingSlider = true
        handleSlider(input)
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if draggingSlider and (input.UserInputType == Enum.UserInputType.MouseMovement
    or input.UserInputType == Enum.UserInputType.Touch) then
        handleSlider(input)
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        draggingSlider = false
    end
end)

-- ========================================================
-- 🖐️ KÉO THẢ & CLICK
-- ========================================================
local function setupButton(btn, onClick)
    local startPos, startAbs, moved = nil, nil, false

    btn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            startPos = input.Position
            startAbs = btn.Position
            moved = false
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if not startPos then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
            local delta = input.Position - startPos
            if math.abs(delta.X) > 8 or math.abs(delta.Y) > 8 then moved = true end
            btn.Position = UDim2.new(
                startAbs.X.Scale, startAbs.X.Offset + delta.X,
                startAbs.Y.Scale, startAbs.Y.Offset + delta.Y
            )
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if not startPos then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            local absPos = btn.AbsolutePosition
            local absSize = btn.AbsoluteSize
            local inBtn = input.Position.X >= absPos.X and input.Position.X <= absPos.X + absSize.X
                      and input.Position.Y >= absPos.Y and input.Position.Y <= absPos.Y + absSize.Y

            if not moved and inBtn and onClick then onClick() end
            startPos = nil
            startAbs = nil
            moved = false
        end
    end)
end

local function setupDragOnly(handle, target)
    local dragging = false
    local startPos, startTargetPos

    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            startPos = input.Position
            startTargetPos = target.Position
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - startPos
            target.Position = UDim2.new(
                startTargetPos.X.Scale, startTargetPos.X.Offset + delta.X,
                startTargetPos.Y.Scale, startTargetPos.Y.Offset + delta.Y
            )
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

-- ========================================================
-- 🔘 TOGGLE AUTO
-- ========================================================
local function toggleAuto()
    State.Enabled = not State.Enabled
    if State.Enabled then
        AutoToggle.Text = "▶ AUTO: BẬT (Đang chạy)"
        AutoToggle.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
        QuickBtn.Text = "ON"
        QuickBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
        QuickStroke.Color = Color3.fromRGB(0, 255, 130)
        -- Reset timer state khi bật
        State.LastTimerValue = nil
        State.TimerStartedCountUp = false
        State.TimerZeroSeen = false
        State.TimerPhase = "unknown"
        log("✅ Auto đã BẬT", true)
    else
        AutoToggle.Text = "⏸ AUTO: TẮT (Bấm để BẬT)"
        AutoToggle.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
        QuickBtn.Text = "OFF"
        QuickBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
        QuickStroke.Color = Color3.fromRGB(120, 120, 130)
        log("⛔ Auto đã TẮT", true)
    end
end

-- ========================================================
-- 🎨 SETUP NÚT
-- ========================================================
setupButton(OpenBtn, function()
    Menu.Visible = not Menu.Visible
    if Menu.Visible then
        Menu.Position = UDim2.new(0, OpenBtn.Position.X.Offset + 65,
            0, OpenBtn.Position.Y.Offset)
    end
end)

setupButton(QuickBtn, function()
    toggleAuto()
end)

setupDragOnly(Header, Menu)

MinBtn.MouseButton1Click:Connect(function()
    Menu.Visible = false
end)

-- ========================================================
-- ⌨️ HOTKEY F9
-- ========================================================
UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.F9 then
        toggleAuto()
    end
end)

-- ========================================================
-- 🔘 BUTTON EVENTS
-- ========================================================
AutoToggle.MouseButton1Click:Connect(function()
    toggleAuto()
end)

MobileBtn.MouseButton1Click:Connect(function()
    if State.Enabled then toggleAuto() end
    unlockToMobile()
    UpdateStatus("📱 Đã chuyển sang Mobile!")
end)

AntiBanBtn.MouseButton1Click:Connect(function()
    State.AntiBan = not State.AntiBan
    if State.AntiBan then
        AntiBanBtn.Text = "🛡️ ANTI-BAN: BẬT"
        AntiBanBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
    else
        AntiBanBtn.Text = "🛡️ ANTI-BAN: TẮT"
        AntiBanBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
    end
end)

StayServerBtn.MouseButton1Click:Connect(function()
    State.StayServer = not State.StayServer
    if State.StayServer then
        StayServerBtn.Text = "🔒 STAY SERVER: BẬT"
        StayServerBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
        State.ServerLocked = false
        blockTeleport()
    else
        StayServerBtn.Text = "🔒 STAY SERVER: TẮT"
        StayServerBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
        -- Khôi phục Teleport gốc
        doRestoreTeleport()
        State.ServerLocked = false
    end
end)

AutoJoinBtn.MouseButton1Click:Connect(function()
    State.AutoJoinPopulated = not State.AutoJoinPopulated
    if State.AutoJoinPopulated then
        AutoJoinBtn.Text = "🔄 AUTO JOIN ĐÔNG: BẬT"
        AutoJoinBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
    else
        AutoJoinBtn.Text = "🔄 AUTO JOIN ĐÔNG: TẮT"
        AutoJoinBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
    end
end)

JoinNowBtn.MouseButton1Click:Connect(function()
    hopToPopulated()
end)

-- ========================================================
-- 🚀 KHỞI CHẠY
-- ========================================================
-- Nếu StayServer bật ngay khi load, chặn teleport
if State.StayServer then blockTeleport() end

-- Nếu AutoJoin bật -> chờ 3s rồi hop
if State.AutoJoinPopulated then
    task.spawn(function()
        task.wait(3)
        hopToPopulated()
    end)
end

task.spawn(autoLoop)

log("✅ NGPHU HUB - Rubik v14 đã load! Bấm 🔥 để mở menu.")
