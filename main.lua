--[[
    ========================================================
    🔥 NGPHU HUB - RUBIK v5 (Mobile Touch chuẩn - Fix PvP)
    ========================================================
    - Tên menu: NGHU HUB - Rubik
    - Tự quét đồng hồ đếm ngược -> về 0 là giải
    - Quét CHUỖI PHÍM CẦN BẤM ở thanh trên cùng
    - Tìm & CHẠM trực tiếp vào nút bàn phím tím bên dưới
    - Không dùng phím PC -> giữ nút di chuyển Mobile
    - Hoạt động cả PvP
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
    Enabled = false,
    Running = false,
    Solving = false,
    TotalTime = 8,
    MinTime = 2,
    MaxTime = 20,
    LastSequence = "",
    LastSolveAt = 0,
    DetectedTimer = nil,
}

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

-- CHẠM CHUẨN MOBILE: MouseMove -> MouseDown -> wait -> MouseUp
-- + fallback TouchEvent
local function tapScreen(x, y)
    local ok = pcall(function()
        -- 1. Di chuyển tới tọa độ trước (quan trọng cho một số game)
        VirtualInputManager:SendMouseMovementEvent(x, y, Vector3.new(0, 0, 0), true, game)
        task.wait(0.015)

        -- 2. Nhấn xuống
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 0)
        task.wait(0.03)

        -- 3. Nhả lên
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 0)
    end)

    -- Fallback Touch (dùng cho game check TouchEnabled)
    if not ok then
        pcall(function()
            VirtualInputManager:SendTouchEvent(
                Enum.UserInputType.Touch,
                Vector3.new(x, y, 0),
                Vector3.new(0, 0, 0),
                true,
                game
            )
            task.wait(0.03)
            VirtualInputManager:SendTouchEvent(
                Enum.UserInputType.Touch,
                Vector3.new(x, y, 0),
                Vector3.new(0, 0, 0),
                false,
                game
            )
        end)
    end
end

-- Chạm vào tâm của 1 GuiObject
local function tapGuiObject(obj)
    if not obj then return end
    local pos = obj.AbsolutePosition
    local size = obj.AbsoluteSize
    local cx = pos.X + size.X / 2
    local cy = pos.Y + size.Y / 2
    tapScreen(cx, cy)
end

-- ========================================================
-- 🔎 QUÉT ĐỒNG HỒ ĐẾM NGƯỢC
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
                            local as = obj.AbsoluteSize
                            if as.X > 40 and ap.X < 600 then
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

-- ========================================================
-- 🔎 QUÉT CHUỖI PHÍM MỤC TIÊU (THANH TRÊN CÙNG)
-- ========================================================
-- Thanh trên cùng có nền trắng/xám, chữ đen, nằm ở y < 250
-- Trả về danh sách ký tự theo đúng thứ tự trái -> phải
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
                    -- Thanh trên cùng nằm ngang hàng, y < 250
                    if ap.Y < 250 and as.X >= 15 and as.X <= 100 and as.Y >= 15 and as.Y <= 100 then
                        table.insert(found, {
                            text = text:upper(),
                            x = ap.X,
                            y = ap.Y,
                            obj = obj,
                        })
                    end
                end
            end
        end
    end

    pcall(function() scan(PlayerGui) end)
    pcall(function() scan(CoreGui) end)

    -- Sắp xếp trái -> phải (thanh trên cùng 1 hàng ngang)
    table.sort(found, function(a, b)
        if math.abs(a.y - b.y) < 20 then
            return a.x < b.x
        end
        return a.y < b.y
    end)

    local seq = {}
    for _, item in ipairs(found) do
        table.insert(seq, item.text)
    end
    return seq
end

-- ========================================================
-- 🔎 QUÉT BÀN PHÍM ẢO (CÁC NÚT BẤM ĐƯỢC BÊN DƯỚI)
-- ========================================================
-- Trả về bảng map: ["Q"] = {obj, x, y, w, h}
-- Bàn phím tím nằm dưới y > 280
local function scanKeyboard()
    local map = {}

    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if (obj:IsA("TextButton") or obj:IsA("TextLabel")) and obj.Visible then
                local text = obj.Text
                if text and #text == 1 and text:match("%a") then
                    local ap = obj.AbsolutePosition
                    local as = obj.AbsoluteSize
                    -- Bàn phím dưới: y > 280, ô lớn hơn 40px
                    if ap.Y > 280 and as.X >= 40 and as.X <= 200 and as.Y >= 40 and as.Y <= 200 then
                        local key = text:upper()
                        -- Nếu cùng 1 phím có nhiều nút (bàn phím QWERTY chỉ có 1)
                        if not map[key] then
                            map[key] = {
                                obj = obj,
                                x = ap.X + as.X / 2,
                                y = ap.Y + as.Y / 2,
                            }
                        end
                    end
                end
            end
        end
    end

    pcall(function() scan(PlayerGui) end)
    pcall(function() scan(CoreGui) end)

    return map
end

-- ========================================================
-- 🔎 QUÉT "SAI" & NÚT HỦY
-- ========================================================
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

local function findBackspaceButton()
    local result = nil
    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if (obj:IsA("TextButton") or obj:IsA("TextLabel")) and obj.Visible then
                local t = obj.Text
                if t and (t == "Hủy" or t == "HỦY" or t:find("Backspace") or t == "⌫") then
                    result = obj
                    return
                end
            end
        end
    end
    pcall(function() scan(PlayerGui) end)
    pcall(function() scan(CoreGui) end)
    return result
end

-- ========================================================
-- 🚀 AUTO SOLVE (TOUCH ON REAL BUTTONS)
-- ========================================================
local function doSolve(sequence, keyboard)
    if State.Solving then return end
    State.Solving = true

    local n = #sequence
    local total = math.clamp(State.TotalTime, State.MinTime, State.MaxTime)
    local delay = total / n

    log(string.format("▶️ Chạm %d phím trong %ds (%.3fs/phím)", n, total, delay))
    UpdateStatus(string.format("▶️ Đang giải (%d phím)", n))

    for i, key in ipairs(sequence) do
        if not State.Enabled then break end

        local btn = keyboard[key]
        if btn then
            tapScreen(btn.x, btn.y)
            UpdateStatus(string.format("▶️ [%d/%d] %s", i, n, key))
        else
            UpdateStatus(string.format("⚠️ Không tìm thấy nút %s", key))
        end

        task.wait(delay)
    end

    State.Solving = false
    State.LastSolveAt = tick()
    log("✅ Hoàn tất ván!")
end

local function autoLoop()
    while true do
        if State.Enabled then
            -- 1. Phát hiện SAI -> chạm nút Hủy
            if not State.Solving and scanWrongKey() then
                local bs = findBackspaceButton()
                if bs then
                    tapGuiObject(bs)
                    UpdateStatus("⚠️ SAI -> chạm Hủy/Backspace")
                end
                task.wait(0.6)
            end

            -- 2. Quét đồng hồ
            local timer = scanTimer()
            State.DetectedTimer = timer

            if timer then
                UpdateStatus(string.format("⏱️ Đồng hồ: %.2fs", timer))
            else
                UpdateStatus("🔍 Đang tìm đồng hồ...")
            end

            -- 3. Đồng hồ về 0 -> lấy chuỗi phím & giải
            if timer and timer <= 0.15 and not State.Solving and not State.Running then
                task.wait(0.15) -- đợi UI hiện chuỗi phím mới

                local sequence = scanTargetSequence()
                local keyboard = scanKeyboard()

                local seqStr = table.concat(sequence, "")
                UpdateStatus(string.format("🔎 %d phím: %s", #sequence, seqStr))

                if #sequence > 0 and (seqStr ~= State.LastSequence or (tick() - State.LastSolveAt) > 3) then
                    State.LastSequence = seqStr
                    State.Running = true
                    doSolve(sequence, keyboard)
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

local TestBtn = Instance.new("TextButton")
TestBtn.Size = UDim2.new(1, -24, 0, 34)
TestBtn.Position = UDim2.new(0, 12, 0, 195)
TestBtn.BackgroundColor3 = Color3.fromRGB(70, 120, 200)
TestBtn.Text = "🧪 Test quét chuỗi + bàn phím"
TestBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
TestBtn.TextSize = 12
TestBtn.Font = Enum.Font.GothamMedium
TestBtn.AutoButtonColor = false
TestBtn.Parent = Menu
Instance.new("UICorner", TestBtn).CornerRadius = UDim.new(0, 8)

local TestTapBtn = Instance.new("TextButton")
TestTapBtn.Size = UDim2.new(1, -24, 0, 34)
TestTapBtn.Position = UDim2.new(0, 12, 0, 235)
TestTapBtn.BackgroundColor3 = Color3.fromRGB(70, 180, 120)
TestTapBtn.Text = "👆 Test chạm nút Q đầu tiên"
TestTapBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
TestTapBtn.TextSize = 12
TestTapBtn.Font = Enum.Font.GothamMedium
TestTapBtn.AutoButtonColor = false
TestTapBtn.Parent = Menu
Instance.new("UICorner", TestTapBtn).CornerRadius = UDim.new(0, 8)

local Hint = Instance.new("TextLabel")
Hint.Size = UDim2.new(1, -24, 0, 70)
Hint.Position = UDim2.new(0, 12, 0, 278)
Hint.BackgroundTransparency = 1
Hint.Text = "💡 Bật AUTO 1 lần. Đồng hồ về 0 -> tự quét\nchuỗi phím & chạm nút trên màn hình.\nKhông dùng phím PC -> giữ nút Mobile."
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
        log("✅ Auto đã BẬT - Chờ đồng hồ về 0...")
    else
        AutoToggle.Text = "⏸ AUTO: TẮT (Bấm để BẬT)"
        AutoToggle.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
        log("⛔ Auto đã TẮT")
    end
end)

TestBtn.MouseButton1Click:Connect(function()
    local sequence = scanTargetSequence()
    local keyboard = scanKeyboard()

    local seqStr = table.concat(sequence, " ")
    local kbKeys = {}
    for k, _ in pairs(keyboard) do table.insert(kbKeys, k) end
    table.sort(kbKeys)
    local kbStr = table.concat(kbKeys, " ")

    UpdateStatus(string.format("🔎 Chuỗi (%d): %s | Bàn phím (%d): %s",
        #sequence, seqStr, #kbKeys, kbStr))
    log("Chuỗi: " .. seqStr .. " | Bàn phím: " .. kbStr)
end)

TestTapBtn.MouseButton1Click:Connect(function()
    local keyboard = scanKeyboard()
    local btn = keyboard["Q"]
    if btn then
        tapScreen(btn.x, btn.y)
        UpdateStatus(string.format("👆 Đã chạm Q tại (%.0f, %.0f)", btn.x, btn.y))
    else
        UpdateStatus("⚠️ Không tìm thấy nút Q!")
    end
end)

-- ========================================================
-- 🚀 KHỞI CHẠY
-- ========================================================
task.spawn(autoLoop)

log("✅ NGPHU HUB - Rubik v5 (Touch chuẩn) đã load! Bấm 🔥 để mở menu.")
