--[[
    ============================================
    🤖 AUTO RUBIK SOLVER - MOBILE MENU (Delta X)
    ============================================
    - Menu nổi có thể kéo thả & thu nhỏ (Pop-up)
    - Chỉnh tốc độ từ 2 giây đến 20 giây
    - Tự đọc phím hoặc nhập tay
    ============================================
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local CoreGui = game:GetService("CoreGui")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ==============================
-- ⚙️ CẤU HÌNH MẶC ĐỊNH
-- ==============================
local Config = {
    totalTime = 10, -- 2 đến 20 giây
    countdown = 3,
    autoDetect = false,
    -- Chuỗi phím mặc định (có thể nhập trong menu)
    movesText = "A I D K K J I L W",
}

local running = false
local stopRequested = false

-- Map phím chữ -> KeyCode
local KEY_MAP = {}
for _, kc in pairs(Enum.KeyCode:GetEnumItems()) do
    if #kc.Name == 1 then
        KEY_MAP[kc.Name:upper()] = kc
    end
end

-- ==============================
-- 🛠️ HÀM TIỆN ÍCH
-- ==============================

local function notify(text)
    print("[AutoRubik] " .. text)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "Auto Rubik",
            Text = text,
            Duration = 2,
        })
    end)
end

-- Nhấn 1 phím (hỗ trợ cả chữ thường/hoa)
local function pressKey(char)
    local key = char:upper()
    local kc = KEY_MAP[key]
    if not kc then
        warn("[AutoRubik] Phím không hợp lệ: " .. tostring(char))
        return
    end
    pcall(function()
        VirtualInputManager:SendKeyEvent(true, kc, false, game)
        task.wait(0.015)
        VirtualInputManager:SendKeyEvent(false, kc, false, game)
    end)
end

-- Tách chuỗi "A I D K" hoặc "AIDKK..." thành bảng phím
local function parseMoves(text)
    local moves = {}
    -- Nếu có khoảng trắng thì tách theo khoảng trắng
    if text:find("%s") then
        for word in text:gmatch("%S+") do
            for c in word:upper():gmatch("%a") do
                table.insert(moves, c)
            end
        end
    else
        -- Không có khoảng trắng => tách từng ký tự
        for c in text:upper():gmatch("%a") do
            table.insert(moves, c)
        end
    end
    return moves
end

-- Tự động quét TextLabel/TextButton trên màn hình tìm phím game
local function detectMovesFromScreen()
    local found = {}

    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if (obj:IsA("TextLabel") or obj:IsA("TextButton")) and obj.Visible then
                local txt = obj.Text
                if txt and #txt == 1 and txt:match("%a") then
                    local pos = obj.AbsolutePosition
                    local size = obj.AbsoluteSize
                    -- Vùng thanh phím phía trên màn hình
                    if size.X >= 25 and size.X <= 120 and pos.Y < 220 then
                        table.insert(found, {
                            text = txt:upper(),
                            x = pos.X,
                            y = pos.Y
                        })
                    end
                end
            end
        end
    end

    pcall(function() scan(playerGui) end)
    pcall(function() scan(CoreGui) end)

    -- Sắp xếp trái -> phải, trên -> dưới
    table.sort(found, function(a, b)
        if math.abs(a.y - b.y) < 25 then
            return a.x < b.x
        end
        return a.y < b.y
    end)

    local moves = {}
    for _, item in ipairs(found) do
        table.insert(moves, item.text)
    end
    return moves
end

-- ==============================
-- 🚀 LOGIC GIẢI RUBIK
-- ==============================

local function solveRubik(totalTime, moves)
    local n = #moves
    if n == 0 then
        notify("❌ Không có phím nào!")
        return
    end

    totalTime = math.clamp(totalTime, 2, 20)
    local delayPerMove = totalTime / n

    notify(string.format("🎯 %ds | %d phím | %.3fs/phím", totalTime, n, delayPerMove))

    for i, ch in ipairs(moves) do
        if stopRequested then
            notify("⛔ Đã dừng!")
            return
        end
        pressKey(ch)
        task.wait(delayPerMove)
    end

    notify("✅ Giải xong!")
end

local function countdown(sec)
    for i = sec, 1, -1 do
        if stopRequested then return false end
        notify("⏳ Bắt đầu sau " .. i .. "s")
        task.wait(1)
    end
    return true
end

-- ==============================
-- 🎨 TẠO GIAO DIỆN MENU NỔI
-- ==============================

-- Xóa UI cũ nếu có
pcall(function()
    local old = CoreGui:FindFirstChild("AutoRubikMenu")
    if old then old:Destroy() end
    local old2 = playerGui:FindFirstChild("AutoRubikMenu")
    if old2 then old2:Destroy() end
end)

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "AutoRubikMenu"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = CoreGui

-- Nút Pop-up (Toggle) khi thu nhỏ
local ToggleBtn = Instance.new("TextButton")
ToggleBtn.Name = "ToggleBtn"
ToggleBtn.Size = UDim2.new(0, 55, 0, 55)
ToggleBtn.Position = UDim2.new(0, 15, 0, 180)
ToggleBtn.BackgroundColor3 = Color3.fromRGB(30, 144, 255)
ToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ToggleBtn.Text = "🤖"
ToggleBtn.TextSize = 26
ToggleBtn.Font = Enum.Font.GothamBold
ToggleBtn.AutoButtonColor = true
ToggleBtn.Parent = ScreenGui
Instance.new("UICorner", ToggleBtn).CornerRadius = UDim.new(1, 0)

-- Khung Menu chính
local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.new(0, 270, 0, 310)
MainFrame.Position = UDim2.new(0, 15, 0, 180)
MainFrame.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
MainFrame.BorderSizePixel = 0
MainFrame.Visible = false
MainFrame.Active = true
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 12)

-- Viền phát sáng nhẹ
local UIStroke = Instance.new("UIStroke", MainFrame)
UIStroke.Color = Color3.fromRGB(0, 170, 255)
UIStroke.Thickness = 2

-- Thanh tiêu đề (dùng để kéo menu)
local TitleBar = Instance.new("Frame")
TitleBar.Name = "TitleBar"
TitleBar.Size = UDim2.new(1, 0, 0, 40)
TitleBar.BackgroundTransparency = 1
TitleBar.Parent = MainFrame

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -45, 1, 0)
Title.Position = UDim2.new(0, 12, 0, 0)
Title.BackgroundTransparency = 1
Title.Text = "🤖 AUTO RUBIK"
Title.TextColor3 = Color3.fromRGB(0, 200, 255)
Title.TextSize = 16
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = TitleBar

-- Nút thu nhỏ trên thanh tiêu đề
local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.new(0, 32, 0, 32)
MinBtn.Position = UDim2.new(1, -38, 0, 4)
MinBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 80)
MinBtn.Text = "─"
MinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MinBtn.TextSize = 18
MinBtn.Font = Enum.Font.GothamBold
MinBtn.Parent = TitleBar
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 6)

-- Nút đóng/dừng khẩn cấp
local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 32, 0, 32)
CloseBtn.Position = UDim2.new(1, -74, 0, 4)
CloseBtn.BackgroundColor3 = Color3.fromRGB(220, 50, 50)
CloseBtn.Text = "✕"
CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CloseBtn.TextSize = 16
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.Parent = TitleBar
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 6)

-- Label thời gian
local TimeLabel = Instance.new("TextLabel")
TimeLabel.Size = UDim2.new(1, -24, 0, 22)
TimeLabel.Position = UDim2.new(0, 12, 0, 45)
TimeLabel.BackgroundTransparency = 1
TimeLabel.Text = "⏱️ Thời gian: 10.0 giây (2s - 20s)"
TimeLabel.TextColor3 = Color3.fromRGB(255, 220, 80)
TimeLabel.TextSize = 13
TimeLabel.Font = Enum.Font.Gotham
TimeLabel.TextXAlignment = Enum.TextXAlignment.Left
TimeLabel.Parent = MainFrame

-- Thanh trượt (Slider) thời gian
local SliderBg = Instance.new("Frame")
SliderBg.Size = UDim2.new(1, -24, 0, 12)
SliderBg.Position = UDim2.new(0, 12, 0, 72)
SliderBg.BackgroundColor3 = Color3.fromRGB(55, 55, 75)
SliderBg.BorderSizePixel = 0
SliderBg.Parent = MainFrame
Instance.new("UICorner", SliderBg).CornerRadius = UDim.new(1, 0)

local SliderFill = Instance.new("Frame")
SliderFill.Size = UDim2.new(0.44, 0, 1, 0) -- (10-2)/(20-2) ~ 0.44
SliderFill.BackgroundColor3 = Color3.fromRGB(0, 170, 255)
SliderFill.BorderSizePixel = 0
SliderFill.Parent = SliderBg
Instance.new("UICorner", SliderFill).CornerRadius = UDim.new(1, 0)

local SliderKnob = Instance.new("Frame")
SliderKnob.Size = UDim2.new(0, 22, 0, 22)
SliderKnob.Position = UDim2.new(0.44, -11, 0.5, -11)
SliderKnob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
SliderKnob.BorderSizePixel = 0
SliderKnob.ZIndex = 3
SliderKnob.Parent = SliderBg
Instance.new("UICorner", SliderKnob).CornerRadius = UDim.new(1, 0)

-- Ô nhập chuỗi phím
local MovesBox = Instance.new("TextBox")
MovesBox.Size = UDim2.new(1, -24, 0, 36)
MovesBox.Position = UDim2.new(0, 12, 0, 95)
MovesBox.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
MovesBox.TextColor3 = Color3.fromRGB(255, 255, 255)
MovesBox.PlaceholderText = "Nhập phím: A I D K K J I L W"
MovesBox.Text = Config.movesText
MovesBox.TextSize = 13
MovesBox.Font = Enum.Font.Gotham
MovesBox.ClearTextOnFocus = false
MovesBox.Parent = MainFrame
Instance.new("UICorner", MovesBox).CornerRadius = UDim.new(0, 8)

-- Nút Auto Detect
local AutoBtn = Instance.new("TextButton")
AutoBtn.Size = UDim2.new(1, -24, 0, 34)
AutoBtn.Position = UDim2.new(0, 12, 0, 138)
AutoBtn.BackgroundColor3 = Color3.fromRGB(80, 60, 180)
AutoBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
AutoBtn.Text = "🔍 Tự động đọc phím trên màn hình"
AutoBtn.TextSize = 13
AutoBtn.Font = Enum.Font.GothamMedium
AutoBtn.Parent = MainFrame
Instance.new("UICorner", AutoBtn).CornerRadius = UDim.new(0, 8)

-- Nút Start
local StartBtn = Instance.new("TextButton")
StartBtn.Size = UDim2.new(0.5, -16, 0, 44)
StartBtn.Position = UDim2.new(0, 12, 0, 182)
StartBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
StartBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
StartBtn.Text = "▶ BẮT ĐẦU"
StartBtn.TextSize = 14
StartBtn.Font = Enum.Font.GothamBold
StartBtn.Parent = MainFrame
Instance.new("UICorner", StartBtn).CornerRadius = UDim.new(0, 10)

-- Nút Stop
local StopBtn = Instance.new("TextButton")
StopBtn.Size = UDim2.new(0.5, -16, 0, 44)
StopBtn.Position = UDim2.new(0.5, 4, 0, 182)
StopBtn.BackgroundColor3 = Color3.fromRGB(220, 50, 50)
StopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
StopBtn.Text = "⛔ DỪNG"
StopBtn.TextSize = 14
StopBtn.Font = Enum.Font.GothamBold
StopBtn.Parent = MainFrame
Instance.new("UICorner", StopBtn).CornerRadius = UDim.new(0, 10)

-- Trạng thái
local StatusLabel = Instance.new("TextLabel")
StatusLabel.Size = UDim2.new(1, -24, 0, 26)
StatusLabel.Position = UDim2.new(0, 12, 0, 234)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Text = "Trạng thái: Chờ lệnh..."
StatusLabel.TextColor3 = Color3.fromRGB(180, 180, 200)
StatusLabel.TextSize = 12
StatusLabel.Font = Enum.Font.Gotham
StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
StatusLabel.Parent = MainFrame

-- Dòng hướng dẫn nhỏ
local HintLabel = Instance.new("TextLabel")
HintLabel.Size = UDim2.new(1, -24, 0, 36)
HintLabel.Position = UDim2.new(0, 12, 0, 264)
HintLabel.BackgroundTransparency = 1
HintLabel.Text = "💡 Kéo thanh tiêu đề để di chuyển menu\nBấm nút 🤖 để ẩn/hiện"
HintLabel.TextColor3 = Color3.fromRGB(130, 130, 150)
HintLabel.TextSize = 11
HintLabel.Font = Enum.Font.Gotham
HintLabel.TextWrapped = true
HintLabel.TextXAlignment = Enum.TextXAlignment.Left
HintLabel.Parent = MainFrame

-- ==============================
-- 🎚️ LOGIC SLIDER THỜI GIAN
-- ==============================

local function updateSliderFromTime(t)
    t = math.clamp(t, 2, 20)
    Config.totalTime = t
    local ratio = (t - 2) / (20 - 2)
    SliderFill.Size = UDim2.new(ratio, 0, 1, 0)
    SliderKnob.Position = UDim2.new(ratio, -11, 0.5, -11)
    TimeLabel.Text = string.format("⏱️ Thời gian: %.1f giây (2s - 20s)", t)
end

updateSliderFromTime(Config.totalTime)

local draggingSlider = false

local function handleSliderInput(input)
    local bgPos = SliderBg.AbsolutePosition.X
    local bgWidth = SliderBg.AbsoluteSize.X
    local mouseX = input.Position.X
    local ratio = math.clamp((mouseX - bgPos) / bgWidth, 0, 1)
    local newTime = 2 + ratio * (20 - 2)
    updateSliderFromTime(newTime)
end

SliderBg.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        draggingSlider = true
        handleSliderInput(input)
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if draggingSlider and (input.UserInputType == Enum.UserInputType.MouseMovement
    or input.UserInputType == Enum.UserInputType.Touch) then
        handleSliderInput(input)
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        draggingSlider = false
    end
end)

-- ==============================
-- 🖐️ KÉO THẢ MENU & TOGGLE
-- ==============================

-- Kéo menu bằng thanh tiêu đề
local draggingFrame = false
local dragStartPos, frameStartPos

TitleBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        draggingFrame = true
        dragStartPos = input.Position
        frameStartPos = MainFrame.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if draggingFrame and (input.UserInputType == Enum.UserInputType.MouseMovement
    or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStartPos
        MainFrame.Position = UDim2.new(
            frameStartPos.X.Scale, frameStartPos.X.Offset + delta.X,
            frameStartPos.Y.Scale, frameStartPos.Y.Offset + delta.Y
        )
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        draggingFrame = false
    end
end)

-- Kéo nút Toggle
local draggingToggle = false
local toggleStartPos, toggleStartFramePos

ToggleBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        draggingToggle = true
        toggleStartPos = input.Position
        toggleStartFramePos = ToggleBtn.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if draggingToggle and (input.UserInputType == Enum.UserInputType.MouseMovement
    or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - toggleStartPos
        ToggleBtn.Position = UDim2.new(
            toggleStartFramePos.X.Scale, toggleStartFramePos.X.Offset + delta.X,
            toggleStartFramePos.Y.Scale, toggleStartFramePos.Y.Offset + delta.Y
        )
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        draggingToggle = false
    end
end)

-- Phân biệt bấm (click) và kéo (drag) cho nút Toggle
local togglePressed = false
local togglePressPos = nil

ToggleBtn.MouseButton1Down:Connect(function()
    togglePressed = true
    togglePressPos = ToggleBtn.Position
end)

ToggleBtn.MouseButton1Click:Connect(function()
    -- Chỉ toggle khi không kéo xa
    if togglePressed then
        local moved = math.abs(ToggleBtn.Position.X.Offset - togglePressPos.X.Offset) > 10
            or math.abs(ToggleBtn.Position.Y.Offset - togglePressPos.Y.Offset) > 10
        if not moved then
            MainFrame.Visible = not MainFrame.Visible
            if MainFrame.Visible then
                -- Đặt menu cạnh nút toggle
                MainFrame.Position = UDim2.new(0, ToggleBtn.Position.X.Offset + 65,
                    0, ToggleBtn.Position.Y.Offset)
            end
        end
        togglePressed = false
    end
end)

-- Nút thu nhỏ trên thanh tiêu đề
MinBtn.MouseButton1Click:Connect(function()
    MainFrame.Visible = false
end)

-- Nút đóng khẩn cấp (dừng + ẩn menu)
CloseBtn.MouseButton1Click:Connect(function()
    stopRequested = true
    running = false
    MainFrame.Visible = false
    StatusLabel.Text = "Trạng thái: Đã dừng khẩn cấp"
end)

-- ==============================
-- 🔍 NÚT AUTO DETECT
-- ==============================

AutoBtn.MouseButton1Click:Connect(function()
    StatusLabel.Text = "🔍 Đang quét màn hình..."
    task.wait(0.1)
    local moves = detectMovesFromScreen()
    if #moves > 0 then
        Config.movesText = table.concat(moves, " ")
        MovesBox.Text = Config.movesText
        StatusLabel.Text = string.format("✅ Đã đọc %d phím!", #moves)
        notify("Đọc được " .. #moves .. " phím")
    else
        StatusLabel.Text = "⚠️ Không đọc được! Nhập tay vào ô trên."
        notify("Không đọc được phím, vui lòng nhập tay")
    end
end)

-- ==============================
-- ▶️ NÚT START / STOP
-- ==============================

StartBtn.MouseButton1Click:Connect(function()
    if running then
        StatusLabel.Text = "⚠️ Đang chạy rồi!"
        return
    end

    local moves = parseMoves(MovesBox.Text)
    if #moves == 0 then
        StatusLabel.Text = "❌ Chưa có phím nào!"
        MovesBox.Text = "Nhập phím vào đây..."
        return
    end

    running = true
    stopRequested = false
    StartBtn.Text = "⏳ ĐANG CHẠY..."
    StartBtn.BackgroundColor3 = Color3.fromRGB(100, 100, 120)

    task.spawn(function()
        StatusLabel.Text = string.format("⏳ Đếm ngược %ds...", Config.countdown)
        for i = Config.countdown, 1, -1 do
            if stopRequested then break end
            StatusLabel.Text = "⏳ Bắt đầu sau " .. i .. "s..."
            task.wait(1)
        end

        if not stopRequested then
            local n = #moves
            local delayPerMove = Config.totalTime / n
            StatusLabel.Text = string.format("▶️ %d phím | %.2fs/phím", n, delayPerMove)

            for i, ch in ipairs(moves) do
                if stopRequested then break end
                pressKey(ch)
                StatusLabel.Text = string.format("▶️ [%d/%d] %s", i, n, ch)
                task.wait(delayPerMove)
            end

            if stopRequested then
                StatusLabel.Text = "⛔ Đã dừng giữa chừng"
            else
                StatusLabel.Text = "✅ Giải xong!"
                notify("Giải xong!")
            end
        else
            StatusLabel.Text = "⛔ Đã hủy"
        end

        running = false
        StartBtn.Text = "▶ BẮT ĐẦU"
        StartBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
    end)
end)

StopBtn.MouseButton1Click:Connect(function()
    if running then
        stopRequested = true
        StatusLabel.Text = "⛔ Đang dừng..."
    else
        StatusLabel.Text = "⚠️ Không có gì đang chạy"
    end
end)

-- ==============================
-- 📱 HIỂN THỊ BAN ĐẦU
-- ==============================

notify("✅ Auto Rubik Menu đã load! Bấm 🤖 để mở menu.")
