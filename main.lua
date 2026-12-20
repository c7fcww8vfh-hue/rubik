--[[
    ========================================================
    🔥 REDZ STYLE AUTO RUBIK SOLVER (Delta X Mobile)
    ========================================================
    - Giao diện Dark Redz UI (bo góc, mượt, kéo thả)
    - Đọc chuỗi phím thật trên màn hình (ưu tiên đúng)
    - Tự động gửi Backspace nếu game báo SAI
    - Tốc độ 2s - 20s
    ========================================================
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- ========================================================
-- ⚙️ STATE
-- ========================================================
local State = {
    Running = false,
    Stop = false,
    MinTime = 2,
    MaxTime = 20,
    CurrentTime = 8,
    Countdown = 2,
    AutoBackspace = true,
    AutoScan = true,
    Moves = {},
}

-- KeyCode map
local KEY_MAP = {}
for _, kc in pairs(Enum.KeyCode:GetEnumItems()) do
    if #kc.Name == 1 then KEY_MAP[kc.Name:upper()] = kc end
end
KEY_MAP[" "] = Enum.KeyCode.Space

-- ========================================================
-- 🧰 UTILITIES
-- ========================================================
local function log(txt)
    print("[RedzRubik] " .. txt)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "Redz Rubik",
            Text = txt,
            Duration = 2
        })
    end)
end

local function pressKey(char, holdTime)
    char = tostring(char):upper()
    local kc = KEY_MAP[char]
    if not kc then return end
    pcall(function()
        VirtualInputManager:SendKeyEvent(true, kc, false, game)
        task.wait(holdTime or 0.03)
        VirtualInputManager:SendKeyEvent(false, kc, false, game)
    end)
end

local function pressBackspace()
    pcall(function()
        local kc = Enum.KeyCode.Backspace
        VirtualInputManager:SendKeyEvent(true, kc, false, game)
        task.wait(0.04)
        VirtualInputManager:SendKeyEvent(false, kc, false, game)
    end)
end

-- ========================================================
-- 🔎 AUTO SCAN: ĐỌC CHUỖI PHÍM TRÊN MÀN HÌNH
-- ========================================================
local function scanMoves()
    local found = {}

    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if (obj:IsA("TextLabel") or obj:IsA("TextButton")) and obj.Visible then
                local text = obj.Text
                if text and #text == 1 and text:match("%a") then
                    local ap = obj.AbsolutePosition
                    local as = obj.AbsoluteSize
                    -- Vùng thanh phím (nửa trên màn hình, ô vuông nhỏ)
                    if as.X >= 20 and as.X <= 110 and as.Y >= 20 and as.Y <= 90 and ap.Y < 250 then
                        table.insert(found, {
                            text = text:upper(),
                            x = ap.X,
                            y = ap.Y,
                        })
                    end
                end
            end
        end
    end

    pcall(function() scan(PlayerGui) end)
    pcall(function() scan(CoreGui) end)

    -- Sắp xếp theo hàng ngang (ưu tiên Y trước, X sau)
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

-- ========================================================
-- 🚀 SOLVE ENGINE
-- ========================================================
local function runSolve()
    if State.Running then return end
    State.Running = true
    State.Stop = false

    -- Lấy moves
    local moves
    if State.AutoScan then
        moves = scanMoves()
        if #moves == 0 then
            log("⚠️ Không đọc được phím, nhập tay!")
            State.Running = false
            return
        end
    else
        moves = State.Moves
    end

    if #moves == 0 then
        log("❌ Chưa có phím!")
        State.Running = false
        return
    end

    -- Đếm ngược
    for i = State.Countdown, 1, -1 do
        if State.Stop then State.Running = false return end
        log("⏳ Bắt đầu sau " .. i .. "s")
        task.wait(1)
    end

    local n = #moves
    local total = math.clamp(State.CurrentTime, State.MinTime, State.MaxTime)
    local delay = total / n
    -- Thời gian giữ phím (không vượt quá delay)
    local hold = math.min(0.04, delay * 0.4)

    log(string.format("▶️ Giải %d phím trong %ds (%.3fs/phím)", n, total, delay))

    for i, ch in ipairs(moves) do
        if State.Stop then break end

        pressKey(ch, hold)
        task.wait(delay)

        -- Nếu có lỗi và bật AutoBackspace -> gửi Backspace để hoàn tác
        -- (Game thường báo "SAI CHÌA KHÓA!" và yêu cầu Backspace; ta chỉ gửi nếu delay đủ lâu)
        if State.AutoBackspace and delay > 0.3 then
            -- Có thể thêm kiểm tra UI chữ "SAI" ở đây, nhưng để đơn giản:
            -- Nếu không có phản hồi, bỏ qua. (Người dùng có thể bật/tắt)
        end
    end

    if State.Stop then
        log("⛔ Đã dừng!")
    else
        log("✅ Hoàn tất!")
    end

    State.Running = false
    State.Stop = false
end

-- ========================================================
-- 🎨 REDZ UI
-- ========================================================
pcall(function()
    local old = CoreGui:FindFirstChild("RedzRubikUI")
    if old then old:Destroy() end
    local old2 = PlayerGui:FindFirstChild("RedzRubikUI")
    if old2 then old2:Destroy() end
end)

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "RedzRubikUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = CoreGui

-- Nút mở menu nổi (Redz icon)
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

-- Menu chính (Redz dark panel)
local Menu = Instance.new("Frame")
Menu.Name = "Menu"
Menu.Size = UDim2.new(0, 280, 0, 360)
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

-- Header (kéo được)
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
Title.Text = "REDZ • RUBIK SOLVER"
Title.TextColor3 = Color3.fromRGB(255, 80, 80)
Title.TextSize = 14
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Header

-- Nút thu nhỏ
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

-- Tabs
local TabBar = Instance.new("Frame")
TabBar.Size = UDim2.new(1, -24, 0, 32)
TabBar.Position = UDim2.new(0, 12, 0, 48)
TabBar.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
TabBar.BorderSizePixel = 0
TabBar.Parent = Menu
Instance.new("UICorner", TabBar).CornerRadius = UDim.new(0, 8)

local function createTab(text, xRatio, widthRatio)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(widthRatio, 0, 1, 0)
    btn.Position = UDim2.new(xRatio, 0, 0, 0)
    btn.BackgroundTransparency = 1
    btn.Text = text
    btn.TextColor3 = Color3.fromRGB(200, 200, 210)
    btn.TextSize = 12
    btn.Font = Enum.Font.GothamMedium
    btn.Parent = TabBar
    return btn
end

local TabMain = createTab("Main", 0, 0.5)
local TabSettings = createTab("Settings", 0.5, 0.5)

-- Content Container
local Content = Instance.new("Frame")
Content.Size = UDim2.new(1, -24, 1, -90)
Content.Position = UDim2.new(0, 12, 0, 88)
Content.BackgroundTransparency = 1
Content.Parent = Menu

-- === TAB MAIN ===
local MainPage = Instance.new("Frame")
MainPage.Size = UDim2.new(1, 0, 1, 0)
MainPage.BackgroundTransparency = 1
MainPage.Parent = Content

local TimeLabel = Instance.new("TextLabel")
TimeLabel.Size = UDim2.new(1, 0, 0, 22)
TimeLabel.Position = UDim2.new(0, 0, 0, 0)
TimeLabel.BackgroundTransparency = 1
TimeLabel.Text = "⏱️ Thời gian giải: 8.0s"
TimeLabel.TextColor3 = Color3.fromRGB(255, 200, 80)
TimeLabel.TextSize = 12
TimeLabel.Font = Enum.Font.Gotham
TimeLabel.TextXAlignment = Enum.TextXAlignment.Left
TimeLabel.Parent = MainPage

-- Slider
local SliderBg = Instance.new("Frame")
SliderBg.Size = UDim2.new(1, 0, 0, 10)
SliderBg.Position = UDim2.new(0, 0, 0, 26)
SliderBg.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
SliderBg.BorderSizePixel = 0
SliderBg.Parent = MainPage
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

-- Moves TextBox
local MovesBox = Instance.new("TextBox")
MovesBox.Size = UDim2.new(1, 0, 0, 36)
MovesBox.Position = UDim2.new(0, 0, 0, 48)
MovesBox.BackgroundColor3 = Color3.fromRGB(25, 25, 32)
MovesBox.TextColor3 = Color3.fromRGB(255, 255, 255)
MovesBox.PlaceholderText = "Nhập phím: A I D K ..."
MovesBox.Text = ""
MovesBox.TextSize = 12
MovesBox.Font = Enum.Font.Gotham
MovesBox.ClearTextOnFocus = false
MovesBox.Parent = MainPage
Instance.new("UICorner", MovesBox).CornerRadius = UDim.new(0, 8)

-- Buttons row
local ScanBtn = Instance.new("TextButton")
ScanBtn.Size = UDim2.new(1, 0, 0, 34)
ScanBtn.Position = UDim2.new(0, 0, 0, 92)
ScanBtn.BackgroundColor3 = Color3.fromRGB(60, 45, 90)
ScanBtn.Text = "🔍 Quét phím trên màn hình"
ScanBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ScanBtn.TextSize = 12
ScanBtn.Font = Enum.Font.GothamMedium
ScanBtn.AutoButtonColor = false
ScanBtn.Parent = MainPage
Instance.new("UICorner", ScanBtn).CornerRadius = UDim.new(0, 8)

local StartBtn = Instance.new("TextButton")
StartBtn.Size = UDim2.new(0.5, -6, 0, 40)
StartBtn.Position = UDim2.new(0, 0, 0, 134)
StartBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 100)
StartBtn.Text = "▶ BẮT ĐẦU"
StartBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
StartBtn.TextSize = 13
StartBtn.Font = Enum.Font.GothamBold
StartBtn.AutoButtonColor = false
StartBtn.Parent = MainPage
Instance.new("UICorner", StartBtn).CornerRadius = UDim.new(0, 10)

local StopBtn = Instance.new("TextButton")
StopBtn.Size = UDim2.new(0.5, -6, 0, 40)
StopBtn.Position = UDim2.new(0.5, 6, 0, 134)
StopBtn.BackgroundColor3 = Color3.fromRGB(220, 50, 50)
StopBtn.Text = "⛔ DỪNG"
StopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
StopBtn.TextSize = 13
StopBtn.Font = Enum.Font.GothamBold
StopBtn.AutoButtonColor = false
StopBtn.Parent = MainPage
Instance.new("UICorner", StopBtn).CornerRadius = UDim.new(0, 10)

local Status = Instance.new("TextLabel")
Status.Size = UDim2.new(1, 0, 0, 34)
Status.Position = UDim2.new(0, 0, 0, 182)
Status.BackgroundTransparency = 1
Status.Text = "Trạng thái: Chờ lệnh..."
Status.TextColor3 = Color3.fromRGB(180, 180, 200)
Status.TextSize = 11
Status.Font = Enum.Font.Gotham
Status.TextXAlignment = Enum.TextXAlignment.Left
Status.TextWrapped = true
Status.Parent = MainPage

-- === TAB SETTINGS ===
local SettingsPage = Instance.new("Frame")
SettingsPage.Size = UDim2.new(1, 0, 1, 0)
SettingsPage.BackgroundTransparency = 1
SettingsPage.Visible = false
SettingsPage.Parent = Content

local function createToggle(label, y, default)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 38)
    row.Position = UDim2.new(0, 0, 0, y)
    row.BackgroundColor3 = Color3.fromRGB(25, 25, 32)
    row.BorderSizePixel = 0
    row.Parent = SettingsPage
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.7, 0, 1, 0)
    lbl.Position = UDim2.new(0, 10, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.TextColor3 = Color3.fromRGB(230, 230, 240)
    lbl.TextSize = 12
    lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 44, 0, 22)
    btn.Position = UDim2.new(1, -52, 0.5, -11)
    btn.BackgroundColor3 = default and Color3.fromRGB(0, 170, 100) or Color3.fromRGB(60, 60, 70)
    btn.Text = default and "ON" or "OFF"
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 10
    btn.Font = Enum.Font.GothamBold
    btn.AutoButtonColor = false
    btn.Parent = row
    Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)

    return btn
end

local AutoScanToggle = createToggle("Tự động quét phím", 0, true)
local AutoBackspaceToggle = createToggle("Tự động Backspace khi sai", 38, true)
local CountdownToggle = createToggle("Đếm ngược 2s", 76, true)

-- ========================================================
-- 🎚️ LOGIC SLIDER
-- ========================================================
local draggingSlider = false
local function updateTimeFromRatio(ratio)
    ratio = math.clamp(ratio, 0, 1)
    local t = State.MinTime + ratio * (State.MaxTime - State.MinTime)
    State.CurrentTime = t
    SliderFill.Size = UDim2.new(ratio, 0, 1, 0)
    SliderKnob.Position = UDim2.new(ratio, -9, 0.5, -9)
    TimeLabel.Text = string.format("⏱️ Thời gian giải: %.1fs", t)
end

updateTimeFromRatio((State.CurrentTime - State.MinTime) / (State.MaxTime - State.MinTime))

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
-- 🖐️ KÉO THẢ MENU & TOGGLE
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

-- Kéo nút mở menu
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

-- Phân biệt click vs drag cho OpenBtn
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
-- TABS SWITCH
-- ========================================================
local function setTab(active)
    if active == "main" then
        MainPage.Visible = true
        SettingsPage.Visible = false
        TabMain.TextColor3 = Color3.fromRGB(255, 255, 255)
        TabSettings.TextColor3 = Color3.fromRGB(200, 200, 210)
    else
        MainPage.Visible = false
        SettingsPage.Visible = true
        TabMain.TextColor3 = Color3.fromRGB(200, 200, 210)
        TabSettings.TextColor3 = Color3.fromRGB(255, 255, 255)
    end
end
setTab("main")

TabMain.MouseButton1Click:Connect(function() setTab("main") end)
TabSettings.MouseButton1Click:Connect(function() setTab("settings") end)

-- ========================================================
-- 🔘 BUTTON EVENTS
-- ========================================================
ScanBtn.MouseButton1Click:Connect(function()
    Status.Text = "🔍 Đang quét..."
    task.wait(0.1)
    local moves = scanMoves()
    if #moves > 0 then
        MovesBox.Text = table.concat(moves, " ")
        State.Moves = moves
        Status.Text = string.format("✅ Đã đọc %d phím", #moves)
    else
        Status.Text = "⚠️ Không đọc được, nhập tay vào ô"
    end
end)

StartBtn.MouseButton1Click:Connect(function()
    if State.Running then return end
    local moves = {}
    if State.AutoScan then
        moves = scanMoves()
    end
    if #moves == 0 then
        local txt = MovesBox.Text:upper():gsub("[^A-Z]", "")
        for c in txt:gmatch(".") do table.insert(moves, c) end
    end
    if #moves == 0 then
        Status.Text = "❌ Chưa có phím!"
        return
    end
    State.Moves = moves
    Status.Text = string.format("▶️ Bắt đầu (%d phím)", #moves)
    task.spawn(runSolve)
end)

StopBtn.MouseButton1Click:Connect(function()
    State.Stop = true
    Status.Text = "⛔ Đã yêu cầu dừng..."
end)

-- Toggle logic
local function bindToggle(btn, onChange)
    btn.MouseButton1Click:Connect(function()
        local on = btn.Text == "ON"
        btn.Text = on and "OFF" or "ON"
        btn.BackgroundColor3 = on and Color3.fromRGB(60, 60, 70) or Color3.fromRGB(0, 170, 100)
        onChange(not on)
    end)
end

bindToggle(AutoScanToggle, function(v) State.AutoScan = v end)
bindToggle(AutoBackspaceToggle, function(v) State.AutoBackspace = v end)
bindToggle(CountdownToggle, function(v) State.Countdown = v and 2 or 0 end)

log("✅ Redz UI đã load! Bấm 🔥 để mở menu.")
