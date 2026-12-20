--[[
    ========================================================
    🔥 NGPHU HUB - RUBIK v19 (Server Hop 1 lần duy nhất)
    ========================================================
    - Server Hop chỉ dùng được 1 lần (lưu vào file state)
    - Sau khi hop xong -> khóa vĩnh viễn, có nút mở khóa
    - Tự động kích hoạt lại AUTO sau teleport
    - Timer chỉ giải khi TĂNG từ 0
    - Xanh/Đỏ -> Backspace
    - Anti-Ban, Stay Server, Hotkey F9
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

local TARGET_PLACE_ID = 104488514364885

-- ========================================================
-- 💾 LƯU STATE
-- ========================================================
local SAVE_FILE = "ngphu_hub_rubik_state.json"

local function loadState()
    local default = {
        Enabled = false,
        TotalTime = 8,
        StayServer = true,
        AutoJoinPopulated = false,
        AntiBan = true,
        PCModeLocked = false,
        HopUsed = false,   -- 🆕 cờ 1 lần hop
    }
    local ok, data = pcall(function()
        if readfile and isfile and isfile(SAVE_FILE) then
            local content = readfile(SAVE_FILE)
            local decoded = HttpService:JSONDecode(content)
            for k, v in pairs(default) do
                if decoded[k] ~= nil then default[k] = decoded[k] end
            end
        end
        return default
    end)
    if ok and data then return data end
    return default
end

local function saveState(state)
    pcall(function()
        if writefile then
            writefile(SAVE_FILE, HttpService:JSONEncode(state))
        end
    end)
end

local SavedState = loadState()

-- ========================================================
-- ⚙️ STATE
-- ========================================================
local State = {
    Enabled = SavedState.Enabled or false,
    Running = false, Solving = false,
    TotalTime = SavedState.TotalTime or 8,
    MinTime = 2, MaxTime = 20,
    LastSequence = "", LastSolveAt = 0,
    PCModeLocked = SavedState.PCModeLocked or false,

    AntiBan = SavedState.AntiBan ~= false,
    LastNotify = 0, NotifyCooldown = 3,

    StayServer = SavedState.StayServer ~= false,
    ServerLocked = false,
    LockedPlaceId = game.PlaceId, LockedJobId = game.JobId,

    BackspaceCooldown = 0,

    LastTimerValue = nil, TimerPhase = "unknown",
    TimerStartedCountUp = false, TimerZeroSeen = false,

    AutoJoinPopulated = SavedState.AutoJoinPopulated or false,
    Joining = false, LastJoinAttempt = 0, JoinCooldown = 25,

    HopUsed = SavedState.HopUsed or false,   -- 🆕 1 lần duy nhất
}

local function persistState()
    saveState({
        Enabled = State.Enabled,
        TotalTime = State.TotalTime,
        StayServer = State.StayServer,
        AutoJoinPopulated = State.AutoJoinPopulated,
        AntiBan = State.AntiBan,
        PCModeLocked = State.PCModeLocked,
        HopUsed = State.HopUsed,
    })
end

local Status = nil
local function UpdateStatus(txt)
    if Status and Status.Parent then Status.Text = tostring(txt) end
end

-- ========================================================
-- 🧰 UTILITIES
-- ========================================================
local function log(txt, silent)
    print("[NGPHU HUB] " .. tostring(txt))
    if silent then return end
    local now = tick()
    if now - State.LastNotify < State.NotifyCooldown then return end
    State.LastNotify = now
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = "NGPHU HUB - Rubik",
            Text = tostring(txt), Duration = 2
        })
    end)
end

local function jitter(base, ratio)
    if not State.AntiBan then return base end
    ratio = ratio or 0.15
    local delta = base * ratio
    return base + (math.random() * 2 - 1) * delta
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
local parentOk = pcall(function() ScreenGui.Parent = CoreGui end)
if not parentOk or not ScreenGui.Parent then
    pcall(function() ScreenGui.Parent = PlayerGui end)
end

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
Menu.Size = UDim2.new(0, 280, 0, 580)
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
AutoToggle.Text = State.Enabled and "▶ AUTO: BẬT (Đang chạy)" or "⏸ AUTO: TẮT (Bấm để BẬT)"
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
TimeLabel.Text = string.format("⏱️ Thời gian giải: %.1fs (2s - 20s)", State.TotalTime)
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

Status = Instance.new("TextLabel")
Status.Size = UDim2.new(1, -24, 0, 40)
Status.Position = UDim2.new(0, 12, 0, 150)
Status.BackgroundTransparency = 1
Status.Text = State.Enabled and "▶ Auto sẽ tự kích hoạt!" or "💤 Auto đang TẮT"
Status.TextColor3 = Color3.fromRGB(180, 180, 200)
Status.TextSize = 11
Status.Font = Enum.Font.Gotham
Status.TextXAlignment = Enum.TextXAlignment.Left
Status.TextWrapped = true
Status.Parent = Menu

local MobileBtn = Instance.new("TextButton")
MobileBtn.Size = UDim2.new(1, -24, 0, 38)
MobileBtn.Position = UDim2.new(0, 12, 0, 195)
MobileBtn.BackgroundColor3 = Color3.fromRGB(70, 120, 200)
MobileBtn.Text = "📱 Chuyển sang Mobile"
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
JoinNowBtn.Text = "🚀 Server Hop (1 lần)"
JoinNowBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
JoinNowBtn.TextSize = 12
JoinNowBtn.Font = Enum.Font.GothamBold
JoinNowBtn.AutoButtonColor = false
JoinNowBtn.Parent = Menu
Instance.new("UICorner", JoinNowBtn).CornerRadius = UDim.new(0, 8)

-- Nút mở khóa Server Hop
local UnlockHopBtn = Instance.new("TextButton")
UnlockHopBtn.Size = UDim2.new(1, -24, 0, 34)
UnlockHopBtn.Position = UDim2.new(0, 12, 0, 400)
UnlockHopBtn.BackgroundColor3 = Color3.fromRGB(120, 45, 45)
UnlockHopBtn.Text = "🔒 Server Hop đã khóa (bấm để mở khóa)"
UnlockHopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
UnlockHopBtn.TextSize = 12
UnlockHopBtn.Font = Enum.Font.GothamBold
UnlockHopBtn.AutoButtonColor = false
UnlockHopBtn.Parent = Menu
Instance.new("UICorner", UnlockHopBtn).CornerRadius = UDim.new(0, 8)

local Hint = Instance.new("TextLabel")
Hint.Size = UDim2.new(1, -24, 0, 120)
Hint.Position = UDim2.new(0, 12, 0, 440)
Hint.BackgroundTransparency = 1
Hint.Text = "💡 Server Hop chỉ dùng 1 lần duy nhất.\nSau khi hop xong -> tự khóa, không hop thêm.\nBấm nút đỏ trên để mở khóa nếu muốn hop lại.\nAUTO tự bật lại sau khi teleport."
Hint.TextColor3 = Color3.fromRGB(130, 130, 150)
Hint.TextSize = 11
Hint.Font = Enum.Font.Gotham
Hint.TextWrapped = true
Hint.TextXAlignment = Enum.TextXAlignment.Left
Hint.TextYAlignment = Enum.TextYAlignment.Top
Hint.Parent = Menu

-- Cập nhật trạng thái nút UnlockHopBtn
local function updateHopButtons()
    if State.HopUsed then
        JoinNowBtn.Text = "🚀 Server Hop (Đã dùng)"
        JoinNowBtn.BackgroundColor3 = Color3.fromRGB(80, 60, 60)
        UnlockHopBtn.Visible = true
    else
        JoinNowBtn.Text = "🚀 Server Hop (1 lần)"
        JoinNowBtn.BackgroundColor3 = Color3.fromRGB(255, 140, 0)
        UnlockHopBtn.Visible = false
    end
end
updateHopButtons()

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
    updateTimeFromRatio((input.Position.X - bgPos) / bgW)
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
        persistState()
    end
end)

-- ========================================================
-- 🧰 KÉO THẢ & CLICK
-- ========================================================
local function setupButton(btn, onClick)
    local startPos, startAbs, moved = nil, nil, false
    btn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            startPos = input.Position; startAbs = btn.Position; moved = false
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
            startPos, startAbs, moved = nil, nil, false
        end
    end)
end

local function setupDragOnly(handle, target)
    local dragging, startPos, startTargetPos = false, nil, nil
    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true; startPos = input.Position; startTargetPos = target.Position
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
        or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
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
    persistState()
end

-- Hiển thị trạng thái nút Auto từ state đã lưu
if State.Enabled then
    AutoToggle.Text = "▶ AUTO: BẬT (Đang chạy)"
    AutoToggle.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
    QuickBtn.Text = "ON"
    QuickBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
    QuickStroke.Color = Color3.fromRGB(0, 255, 130)
end

setupButton(OpenBtn, function()
    Menu.Visible = not Menu.Visible
    if Menu.Visible then
        Menu.Position = UDim2.new(0, OpenBtn.Position.X.Offset + 65, 0, OpenBtn.Position.Y.Offset)
    end
end)
setupButton(QuickBtn, toggleAuto)
setupDragOnly(Header, Menu)

MinBtn.MouseButton1Click:Connect(function() Menu.Visible = false end)
AutoToggle.MouseButton1Click:Connect(toggleAuto)

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.F9 then toggleAuto() end
end)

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
    persistState()
end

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
    persistState()
end)

-- ========================================================
-- 🔒 STAY SERVER + SERVER HOP (1 LẦN)
-- ========================================================
local OriginalTeleport = {}
pcall(function()
    OriginalTeleport.Teleport = TeleportService.Teleport
    OriginalTeleport.TeleportToPlaceInstance = TeleportService.TeleportToPlaceInstance
    OriginalTeleport.TeleportToPrivateServer = TeleportService.TeleportToPrivateServer
    OriginalTeleport.TeleportToSpawnByName = TeleportService.TeleportToSpawnByName
    OriginalTeleport.TeleportPartyAsync = TeleportService.TeleportPartyAsync
    OriginalTeleport.TeleportAsync = TeleportService.TeleportAsync
    OriginalTeleport.TeleportToInstanceAsync = TeleportService.TeleportToInstanceAsync
end)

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
    if OriginalTeleport.Teleport then pcall(function() TeleportService.Teleport = OriginalTeleport.Teleport end) end
    if OriginalTeleport.TeleportToPlaceInstance then pcall(function() TeleportService.TeleportToPlaceInstance = OriginalTeleport.TeleportToPlaceInstance end) end
    if OriginalTeleport.TeleportToPrivateServer then pcall(function() TeleportService.TeleportToPrivateServer = OriginalTeleport.TeleportToPrivateServer end) end
    if OriginalTeleport.TeleportToSpawnByName then pcall(function() TeleportService.TeleportToSpawnByName = OriginalTeleport.TeleportToSpawnByName end) end
    if OriginalTeleport.TeleportPartyAsync then pcall(function() TeleportService.TeleportPartyAsync = OriginalTeleport.TeleportPartyAsync end) end
    if OriginalTeleport.TeleportAsync then pcall(function() TeleportService.TeleportAsync = OriginalTeleport.TeleportAsync end) end
    if OriginalTeleport.TeleportToInstanceAsync then pcall(function() TeleportService.TeleportToInstanceAsync = OriginalTeleport.TeleportToInstanceAsync end) end
end

local function blockTeleport()
    if not State.StayServer then return end
    if State.ServerLocked then return end
    State.ServerLocked = true
    doBlockTeleport()
end

local function checkServerIntegrity()
    if not State.StayServer then return true end
    if game.PlaceId ~= State.LockedPlaceId or game.JobId ~= State.LockedJobId then
        State.Enabled = false
        persistState()
        return false
    end
    return true
end

local function getServerList()
    local servers = {}
    local url = string.format(
        "https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Desc&limit=100",
        TARGET_PLACE_ID
    )
    local ok, response = pcall(function()
        return game:HttpGet(url)
    end)
    if not ok or not response then return servers end
    local decodeOk, data = pcall(function()
        return HttpService:JSONDecode(response)
    end)
    if not decodeOk or not data then return servers end
    if data.data then
        for _, s in ipairs(data.data) do
            table.insert(servers, {
                id = s.id, playing = s.playing or 0, maxPlayers = s.maxPlayers or 0,
            })
        end
    end
    return servers
end

local function findMostPopulatedServer()
    local servers = getServerList()
    local best = nil
    local currentJob = game.JobId
    for _, s in ipairs(servers) do
        if s.id ~= currentJob and s.playing < s.maxPlayers and s.playing > 0 then
            if not best or s.playing > best.playing then best = s end
        end
    end
    return best
end

local function hopToServer(targetId, targetPlayers, targetMax)
    -- 🆕 CHẶN NẾU ĐÃ HOP 1 LẦN
    if State.HopUsed then
        UpdateStatus("🔒 Server Hop đã bị khóa (1 lần duy nhất)!")
        log("🔒 Server Hop đã bị khóa sau lần hop đầu tiên.", true)
        return
    end

    if State.Joining then return end
    State.Joining = true
    UpdateStatus(string.format("🔄 Hop tới %s...", tostring(targetId)))

    -- Đánh dấu đã dùng trước khi teleport để chắc chắn không hop lần 2
    State.HopUsed = true
    persistState()

    doRestoreTeleport()
    State.ServerLocked = false
    task.wait(0.2)

    local ok, err = pcall(function()
        local fn = OriginalTeleport.TeleportToPlaceInstance
        if fn then fn(TeleportService, TARGET_PLACE_ID, targetId, LocalPlayer)
        else TeleportService:TeleportToPlaceInstance(TARGET_PLACE_ID, targetId, LocalPlayer) end
    end)
    if not ok then log("❌ Lỗi teleport: " .. tostring(err), true) end

    task.wait(4)
    -- Bật lại Stay Server
    State.StayServer = true
    State.ServerLocked = false
    State.LockedPlaceId = game.PlaceId
    State.LockedJobId = game.JobId
    blockTeleport()
    persistState()

    updateHopButtons()
    State.Joining = false
end

local function hopToPopulated()
    -- 🆕 CHẶN NẾU ĐÃ HOP 1 LẦN
    if State.HopUsed then
        UpdateStatus("🔒 Server Hop đã bị khóa (1 lần)!")
        log("🔒 Server Hop đã bị khóa sau lần hop đầu tiên.", true)
        return
    end

    if State.Joining then return end
    if tick() - State.LastJoinAttempt < State.JoinCooldown then
        UpdateStatus("⏳ Chờ cooldown Server Hop...")
        return
    end
    State.LastJoinAttempt = tick()
    local best = findMostPopulatedServer()
    if not best then
        UpdateStatus("⚠️ Không tìm được server đông!")
        return
    end
    hopToServer(best.id, best.playing, best.maxPlayers)
end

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
        doRestoreTeleport()
        State.ServerLocked = false
    end
    persistState()
end)

AutoJoinBtn.MouseButton1Click:Connect(function()
    if State.HopUsed then
        UpdateStatus("🔒 Server Hop đã bị khóa (1 lần)!")
        return
    end
    State.AutoJoinPopulated = not State.AutoJoinPopulated
    if State.AutoJoinPopulated then
        AutoJoinBtn.Text = "🔄 AUTO JOIN ĐÔNG: BẬT"
        AutoJoinBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
    else
        AutoJoinBtn.Text = "🔄 AUTO JOIN ĐÔNG: TẮT"
        AutoJoinBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
    end
    persistState()
end)

JoinNowBtn.MouseButton1Click:Connect(hopToPopulated)

-- Nút mở khóa Server Hop
UnlockHopBtn.MouseButton1Click:Connect(function()
    State.HopUsed = false
    State.LastJoinAttempt = 0
    persistState()
    updateHopButtons()
    UpdateStatus("🔓 Đã mở khóa Server Hop (còn 1 lần)!")
    log("🔓 Server Hop đã được mở khóa.", true)
end)

-- ========================================================
-- 🚀 SOLVE LOGIC
-- ========================================================
local KEY_MAP = {}
for _, kc in pairs(Enum.KeyCode:GetEnumItems()) do
    if #kc.Name == 1 then KEY_MAP[kc.Name:upper()] = kc end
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

local function updateTimerState()
    local v = scanTimer()
    if not v then return false end
    local prev = State.LastTimerValue
    State.LastTimerValue = v
    if prev == nil then
        State.TimerPhase = (v > 0 and v <= 5) and "countdown" or "unknown"
        State.TimerStartedCountUp = false
        State.TimerZeroSeen = (v <= 0.05)
        return false
    end
    local diff = v - prev
    if diff < -0.01 then
        State.TimerPhase = "countdown"
        State.TimerStartedCountUp = false
        if v <= 0.05 then State.TimerZeroSeen = true end
        return false
    elseif diff > 0.01 then
        State.TimerPhase = "counting_up"
        State.TimerStartedCountUp = true
        return true
    end
    return State.TimerStartedCountUp
end

local function isRedish(c) return c.R > 0.6 and c.G < 0.4 and c.B < 0.4 end
local function isGreenish(c) return c.G > 0.55 and c.R < 0.55 end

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

local function doSolve(sequence)
    if State.Solving then return end
    State.Solving = true
    local n = #sequence
    local total = math.clamp(State.TotalTime, State.MinTime, State.MaxTime)
    local baseDelay = total / n
    local baseHold = math.min(0.04, baseDelay * 0.4)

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
        local d = math.max(0.01, jitter(baseDelay, 0.12))
        UpdateStatus(string.format("▶️ [%d/%d] %s", i, n, key))
        task.wait(d)
    end
    State.Solving = false
    State.LastSolveAt = tick()
end

local function autoLoop()
    while true do
        if State.Enabled then
            if not checkServerIntegrity() then
                State.Enabled = false
                AutoToggle.Text = "⏸ AUTO: TẮT (Bấm để BẬT)"
                AutoToggle.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
                QuickBtn.Text = "OFF"
                QuickBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
                QuickStroke.Color = Color3.fromRGB(120, 120, 130)
            else
                if not State.PCModeLocked then lockPCMode() end

                local startedUp = updateTimerState()
                local hasRed = scanStepColors()
                local wrongText = scanWrongText()

                if (hasRed or wrongText) and tick() > State.BackspaceCooldown then
                    pressBackspace()
                    State.BackspaceCooldown = tick() + 0.6
                    UpdateStatus("⚠️ SAI -> Backspace")
                    task.wait(0.3)
                end

                local sequence = scanTargetSequence()
                local seqStr = table.concat(sequence, "")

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

                if State.TimerPhase == "countdown" then
                    UpdateStatus(string.format("⏳ Đếm ngược... (%.2fs)", State.LastTimerValue or 0))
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
-- 🚀 START
-- ========================================================
pcall(function()
    if State.StayServer then blockTeleport() end
end)

-- Nếu Auto Join bật và chưa hop lần nào -> hop sau 3s
pcall(function()
    if State.AutoJoinPopulated and not State.HopUsed then
        task.spawn(function()
            task.wait(3)
            hopToPopulated()
        end)
    end
end)

pcall(function()
    task.spawn(autoLoop)
end)

log("✅ NGPHU HUB - Rubik v19 đã load! Bấm 🔥 để mở menu.")
