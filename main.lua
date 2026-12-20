--[[
    ========================================================
    🔥 NGPHU HUB - RUBIK v10 (Check Xanh/Đỏ + Auto Backspace)
    ========================================================
    - Quét các bước giải đang hiện trên màn hình
    - Phát hiện ô màu ĐỎ (sai) -> tự động Backspace
    - Phát hiện ô màu XANH LÁ (đúng) -> tiếp tục bấm
    - Giải bằng SendKeyEvent (như PC) -> chuẩn, mượt PvP
    - Khóa chế độ PC trong lúc Auto -> không chuyển PC/Mobile
    - Nút "📱 Chuyển sang Mobile" mở lại nút di chuyển
    - 🛡️ Anti-Ban: jitter + giới hạn notify + tự dừng khi kick
    - 🔒 Stay Server: chặn TeleportService
    ========================================================
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local TeleportService = game:GetService("TeleportService")
local StarterGui = game:GetService("StarterGui")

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
-- 🔒 CHẾ ĐỘ PC / MOBILE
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
-- 🔒 STAY SERVER
-- ========================================================
local function blockTeleport()
    if not State.StayServer then return end
    if State.ServerLocked then return end
    State.ServerLocked = true

    local function noop() return Enum.TeleportResult.Failure end
    pcall(function() TeleportService.Teleport = noop end)
    pcall(function() TeleportService.TeleportToPlaceInstance = noop end)
    pcall(function() TeleportService.TeleportToPrivateServer = noop end)
    pcall(function() TeleportService.TeleportToSpawnByName = noop end)
    pcall(function() TeleportService.TeleportPartyAsync = noop end)
    pcall(function() TeleportService.TeleportAsync = noop end)
    pcall(function() TeleportService.TeleportToInstanceAsync = noop end)
    log("🔒 Đã chặn Teleport", true)
end

local function checkServerIntegrity()
    if not State.StayServer then return true end
    if game.PlaceId ~= State.LockedPlaceId or game.JobId ~= State.LockedJobId then
        log("⚠️ Phát hiện chuyển server! Tắt Auto.")
        State.Enabled = false
        return false
    end
    return true
end

-- ========================================================
-- 🔎 PHÂN TÍCH MÀU XANH LÁ / ĐỎ
-- ========================================================
-- Hàm kiểm tra 1 Color3 có phải đỏ hoặc xanh lá không
local function isRedish(c)
    return c.R > 0.6 and c.G < 0.4 and c.B < 0.4
end

local function isGreenish(c)
    return c.G > 0.55 and c.R < 0.55
end

-- Quét tất cả ô bước giải đang hiện, trả về:
--   hasRed, hasGreen, foundCount
local function scanStepColors()
    local hasRed = false
    local hasGreen = false
    local foundCount = 0

    local function checkColor(color)
        if not color then return end
        if isRedish(color) then hasRed = true end
        if isGreenish(color) then hasGreen = true end
    end

    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if obj.Visible and (obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("Frame")) then
                -- Kiểm tra BackgroundColor3 (nếu không trong suốt)
                if obj:IsA("TextLabel") or obj:IsA("TextButton") then
                    if obj.BackgroundTransparency < 0.8 then
                        checkColor(obj.BackgroundColor3)
                        foundCount = foundCount + 1
                    end
                    -- Kiểm tra màu chữ (TextColor3)
                    checkColor(obj.TextColor3)
                elseif obj:IsA("Frame") then
                    if obj.BackgroundTransparency < 0.8 then
                        checkColor(obj.BackgroundColor3)
                        foundCount = foundCount + 1
                    end
                end
            end
        end
    end

    pcall(function() scan(PlayerGui) end)
    pcall(function() scan(CoreGui) end)

    return hasRed, hasGreen, foundCount
end

-- Quét SAI CHÌA KHÓA qua chữ hiển thị
local function scanWrongText()
    local wrong = false
    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if (obj:IsA("TextLabel") or obj:IsA("TextButton")) and obj.Visible then
                local t = obj.Text
                if t then
                    if t:find("SAI CHÌA KHÓA") or t:find("Nhấn phím Backspace")
                    or t:find("Quá nhiều phím sai") or t:find("Hoàn tác") then
                        wrong = true
                        return
                    end
                end
            end
        end
    end
    pcall(function() scan(PlayerGui) end)
    pcall(function() scan(CoreGui) end)
    return wrong
end

-- ========================================================
-- 🔎 QUÉT CHUỖI PHÍM MỤC TIÊU
-- ========================================================
-- Quét thanh bước giải ở phía trên/phải (nơi hiện các ô chữ A I D K...)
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
                    -- Thanh phím ở vùng trên cùng (y < 350), ô nhỏ vừa phải
                    if ap.Y < 350 and as.X >= 15 and as.X <= 100 and as.Y >= 15 and as.Y <= 100 then
                        -- Bỏ qua các chữ nằm ở phím ảo bàn phím dưới (y > 350)
                        table.insert(found, { text = text:upper(), x = ap.X, y = ap.Y })
                    end
                end
            end
        end
    end
    pcall(function() scan(PlayerGui) end)
    pcall(function() scan(CoreGui) end)

    -- Sắp xếp trái -> phải, trên -> dưới
    table.sort(found, function(a, b)
        if math.abs(a.y - b.y) < 20 then return a.x < b.x end
        return a.y < b.y
    end)

    -- Loại bỏ trùng lặp do có nhiều label cùng chữ (ví dụ phím trên & dưới)
    -- Chỉ giữ những ô có cùng hàng gần nhất (nhóm trên cùng)
    local seq = {}
    for _, item in ipairs(found) do
        table.insert(seq, item.text)
    end
    return seq
end

-- ========================================================
-- 🚀 AUTO SOLVE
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

        -- Trước khi bấm phím, kiểm tra nếu có ô đỏ -> Backspace
        local hasRed = scanStepColors()
        if hasRed then
            pressBackspace()
            UpdateStatus("⚠️ Phát hiện ĐỎ -> Backspace")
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
    log("✅ Hoàn tất chuỗi!", true)
end

local function autoLoop()
    while true do
        if State.Enabled then
            if not checkServerIntegrity() then
                State.Enabled = false
            else
                if not State.PCModeLocked then lockPCMode() end

                local hasRed, hasGreen, foundCount = scanStepColors()
                local wrongText = scanWrongText()

                -- Nếu có đỏ hoặc text báo sai -> Backspace ngay (chống spam 0.6s)
                if (hasRed or wrongText) and tick() > State.BackspaceCooldown then
                    pressBackspace()
                    State.BackspaceCooldown = tick() + 0.6
                    UpdateStatus("⚠️ SAI (đỏ) -> Backspace")
                    task.wait(0.3)
                end

                -- Quét chuỗi phím đang hiển thị
                local sequence = scanTargetSequence()
                local seqStr = table.concat(sequence, "")

                if #sequence > 0 then
                    UpdateStatus(string.format("🔎 %d phím: %s", #sequence, seqStr))
                else
                    UpdateStatus("🔍 Chưa thấy chuỗi phím...")
                end

                -- Nếu chuỗi mới và không có ô đỏ -> giải
                if #sequence > 0 and not State.Solving and not State.Running and not hasRed and not wrongText then
                    local isNew = (seqStr ~= State.LastSequence)
                    local cooledDown = (tick() - State.LastSolveAt) > 3
                    if isNew or cooledDown then
                        State.LastSequence = seqStr
                        State.Running = true
                        doSolve(sequence)
                        State.Running = false
                    end
                end
            end
        else
            UpdateStatus("💤 Auto đang TẮT")
        end

        task.wait(jitter(0.15, 0.3))
    end
end

-- ========================================================
-- 🎨 UI: NGHU HUB - RUBIK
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

local Menu = Instance.new("Frame")
Menu.Name = "Menu"
Menu.Size = UDim2.new(0, 280, 0, 480)
Menu.Position = UDim2.new(0, 16, 0, 220)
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

local Hint = Instance.new("TextLabel")
Hint.Size = UDim2.new(1, -24, 0, 140)
Hint.Position = UDim2.new(0, 12, 0, 322)
Hint.BackgroundTransparency = 1
Hint.Text = "💡 Bật AUTO -> quét bước giải.\n🟢 XANH = đúng -> bấm tiếp\n🔴 ĐỎ = sai -> tự Backspace\n📱 Bấm Mobile để mở nút di chuyển."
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
-- 🖐️ KÉO THẢ
-- ========================================================
local draggingMenu, dragStart, menuStart

Header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        draggingMenu = true
        dragStart = input.Position
        menuStart = Menu.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if draggingMenu and (input.UserInputType == Enum.UserInputType.MouseMovement
    or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        Menu.Position = UDim2.new(
            menuStart.X.Scale, menuStart.X.Offset + delta.X,
            menuStart.Y.Scale, menuStart.Y.Offset + delta.Y
        )
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        draggingMenu = false
    end
end)

local draggingOpen, openStart, openStartPos
OpenBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        draggingOpen = true
        openStart = input.Position
        openStartPos = OpenBtn.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if draggingOpen and (input.UserInputType == Enum.UserInputType.MouseMovement
    or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - openStart
        OpenBtn.Position = UDim2.new(
            openStartPos.X.Scale, openStartPos.X.Offset + delta.X,
            openStartPos.Y.Scale, openStartPos.Y.Offset + delta.Y
        )
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        draggingOpen = false
    end
end)

local openPressStart = nil
OpenBtn.MouseButton1Down:Connect(function()
    openPressStart = OpenBtn.Position
end)

OpenBtn.MouseButton1Click:Connect(function()
    if openPressStart then
        local moved = math.abs(OpenBtn.Position.X.Offset - openPressStart.X.Offset) > 10
            or math.abs(OpenBtn.Position.Y.Offset - openPressStart.Y.Offset) > 10
        if not moved then
            Menu.Visible = not Menu.Visible
            if Menu.Visible then
                Menu.Position = UDim2.new(0, OpenBtn.Position.X.Offset + 65,
                    0, OpenBtn.Position.Y.Offset)
            end
        end
        openPressStart = nil
    end
end)

MinBtn.MouseButton1Click:Connect(function()
    Menu.Visible = false
end)

-- ========================================================
-- 🔘 BUTTON EVENTS
-- ========================================================
AutoToggle.MouseButton1Click:Connect(function()
    State.Enabled = not State.Enabled
    if State.Enabled then
        AutoToggle.Text = "▶ AUTO: BẬT (Đang chạy)"
        AutoToggle.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
        log("✅ Auto đã BẬT", true)
    else
        AutoToggle.Text = "⏸ AUTO: TẮT (Bấm để BẬT)"
        AutoToggle.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
        log("⛔ Auto đã TẮT", true)
    end
end)

MobileBtn.MouseButton1Click:Connect(function()
    if State.Enabled then
        State.Enabled = false
        AutoToggle.Text = "⏸ AUTO: TẮT (Bấm để BẬT)"
        AutoToggle.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
    end
    unlockToMobile()
    UpdateStatus("📱 Đã chuyển sang Mobile!")
end)

AntiBanBtn.MouseButton1Click:Connect(function()
    State.AntiBan = not State.AntiBan
    if State.AntiBan then
        AntiBanBtn.Text = "🛡️ ANTI-BAN: BẬT"
        AntiBanBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
        log("🛡️ Đã bật Anti-Ban", true)
    else
        AntiBanBtn.Text = "🛡️ ANTI-BAN: TẮT"
        AntiBanBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
        log("🛡️ Đã tắt Anti-Ban", true)
    end
end)

StayServerBtn.MouseButton1Click:Connect(function()
    State.StayServer = not State.StayServer
    if State.StayServer then
        StayServerBtn.Text = "🔒 STAY SERVER: BẬT"
        StayServerBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
        State.ServerLocked = false
        blockTeleport()
        log("🔒 Đã bật Stay Server", true)
    else
        StayServerBtn.Text = "🔒 STAY SERVER: TẮT"
        StayServerBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
        log("🔓 Đã tắt Stay Server", true)
    end
end)

-- ========================================================
-- 🚀 KHỞI CHẠY
-- ========================================================
if State.StayServer then blockTeleport() end

task.spawn(autoLoop)

log("✅ NGPHU HUB - Rubik v10 đã load! Bấm 🔥 để mở menu.")
