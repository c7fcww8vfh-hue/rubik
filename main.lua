--[[
    ========================================================
    🔥 NGPHU HUB - RUBIK v7 (PC Key + Khóa Mode + Nút Mobile)
    ========================================================
    - Giải bằng SendKeyEvent (như PC) -> chuẩn, mượt PvP
    - KHÓA chế độ PC trong lúc Auto -> không chuyển PC/Mobile qua lại
    - Có nút "📱 Chuyển sang Mobile" để mở lại nút di chuyển
    - Tự quét đồng hồ về 0 -> giải
    - Tự Backspace khi SAI
    - Chỉnh thời gian 2s - 20s
    ========================================================
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")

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
    PCModeLocked = false, -- true khi đang ép chế độ PC (ẩn TouchGui)
}

-- Map ký tự -> KeyCode
local KEY_MAP = {}
for _, kc in pairs(Enum.KeyCode:GetEnumItems()) do
    if #kc.Name == 1 then KEY_MAP[kc.Name:upper()] = kc end
end

-- ========================================================
-- 🧰 UTILITIES
-- ========================================================
local function log(txt)
    print("[NGPHU HUB] " .. txt)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "NGPHU HUB - Rubik",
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
-- 🔒 CHẾ ĐỘ PC / MOBILE
-- ========================================================
-- Ẩn TouchGui -> game coi như PC (không vẽ nút di chuyển)
local function lockPCMode()
    if State.PCModeLocked then return end
    State.PCModeLocked = true
    pcall(function()
        local touchGui = PlayerGui:FindFirstChild("TouchGui")
        if touchGui and touchGui:IsA("ScreenGui") then
            touchGui.Enabled = false
        end
        local coreTouch = CoreGui:FindFirstChild("TouchGui")
        if coreTouch and coreTouch:IsA("ScreenGui") then
            coreTouch.Enabled = false
        end
    end)
    log("🔒 Đã khóa chế độ PC (ẩn TouchGui)")
end

-- Bật lại TouchGui -> về Mobile
local function unlockToMobile()
    State.PCModeLocked = false
    pcall(function()
        local touchGui = PlayerGui:FindFirstChild("TouchGui")
        if touchGui and touchGui:IsA("ScreenGui") then
            touchGui.Enabled = true
        end
        local coreTouch = CoreGui:FindFirstChild("TouchGui")
        if coreTouch and coreTouch:IsA("ScreenGui") then
            coreTouch.Enabled = true
        end
    end)
    pcall(function()
        GuiService:CloseInspectMenu()
    end)
    log("📱 Đã chuyển lại Mobile (hiện TouchGui)")
end

-- ========================================================
-- 🔎 QUÉT MÀN HÌNH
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
                                if not best or v < best then
                                    best = v
                                end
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
                    if ap.Y < 260 and as.X >= 15 and as.X <= 100 then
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

    table.sort(found, function(a, b)
        if math.abs(a.y - b.y) < 20 then return a.x < b.x end
        return a.y < b.y
    end)

    local seq = {}
    for _, item in ipairs(found) do table.insert(seq, item.text) end
    return seq
end

local function scanWrongKey()
    local wrong = false
    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if obj:IsA("TextLabel") and obj.Visible then
                local t = obj.Text
                if t and (t:find("SAI CHÌA KHÓA") or t:find("Nhấn phím Backspace")
                        or t:find("hoàn tác") or t:find("HOÀN TÁC")) then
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
-- 🚀 AUTO SOLVE (GỬI PHÍM PC)
-- ========================================================
local function doSolve(sequence)
    if State.Solving then return end
    State.Solving = true

    local n = #sequence
    local total = math.clamp(State.TotalTime, State.MinTime, State.MaxTime)
    local delay = total / n
    local hold = math.min(0.04, delay * 0.4)

    log(string.format("▶️ Bấm %d phím trong %ds (%.3fs/phím)", n, total, delay))
    UpdateStatus(string.format("▶️ Đang giải (%d phím)", n))

    for i, key in ipairs(sequence) do
        if not State.Enabled then break end
        pressKey(key, hold)
        UpdateStatus(string.format("▶️ [%d/%d] %s", i, n, key))
        task.wait(delay)
    end

    State.Solving = false
    State.LastSolveAt = tick()
    log("✅ Hoàn tất ván!")
end

local function autoLoop()
    while true do
        if State.Enabled then
            -- Khóa PC mode khi auto chạy (chỉ 1 lần)
            if not State.PCModeLocked then
                lockPCMode()
            end

            -- Phát hiện SAI -> Backspace
            if not State.Solving and scanWrongKey() then
                pressBackspace()
                UpdateStatus("⚠️ SAI -> Backspace")
                task.wait(0.6)
            end

            -- Quét đồng hồ
            local timer = scanTimer()
            if timer then
                UpdateStatus(string.format("⏱️ Đồng hồ: %.2fs", timer))
            else
                UpdateStatus("🔍 Đang tìm đồng hồ...")
            end

            -- Đồng hồ về 0 -> giải
            if timer and timer <= 0.15 and not State.Solving and not State.Running then
                task.wait(0.15)
                local sequence = scanTargetSequence()
                local seqStr = table.concat(sequence, "")
                UpdateStatus(string.format("🔎 %d phím: %s", #sequence, seqStr))

                if #sequence > 0 and (seqStr ~= State.LastSequence or (tick() - State.LastSolveAt) > 3) then
                    State.LastSequence = seqStr
                    State.Running = true
                    doSolve(sequence)
                    State.Running = false
                end
            end
        else
            UpdateStatus("💤 Auto đang TẮT")
        end
        task.wait(0.15)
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
Menu.Size = UDim2.new(0, 280, 0, 390)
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

-- Nút chuyển sang Mobile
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

local Hint = Instance.new("TextLabel")
Hint.Size = UDim2.new(1, -24, 0, 110)
Hint.Position = UDim2.new(0, 12, 0, 240)
Hint.BackgroundTransparency = 1
Hint.Text = "💡 Bật AUTO để khóa chế độ PC & giải.\nĐồng hồ về 0 -> tự bấm phím.\nKhi muốn chơi mobile bình thường:\nBấm nút 📱 phía trên (sẽ tắt AUTO & hiện nút di chuyển)."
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
        log("✅ Auto đã BẬT - Khóa PC mode & chờ đồng hồ về 0...")
    else
        AutoToggle.Text = "⏸ AUTO: TẮT (Bấm để BẬT)"
        AutoToggle.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
        log("⛔ Auto đã TẮT")
    end
end)

MobileBtn.MouseButton1Click:Connect(function()
    -- Tắt AUTO nếu đang bật
    if State.Enabled then
        State.Enabled = false
        AutoToggle.Text = "⏸ AUTO: TẮT (Bấm để BẬT)"
        AutoToggle.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
    end
    -- Mở lại Mobile
    unlockToMobile()
    UpdateStatus("📱 Đã chuyển sang Mobile!")
end)

-- ========================================================
-- 🚀 KHỞI CHẠY
-- ========================================================
task.spawn(autoLoop)

log("✅ NGPHU HUB - Rubik v7 đã load! Bấm 🔥 để mở menu.")
