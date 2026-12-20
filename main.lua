--[[
    ========================================================
    🔥 NGPHU HUB - RUBIK v4 (Touch Tap - Không dùng phím PC)
    ========================================================
    - Tên menu: NGHU HUB - Rubik
    - Bật 1 lần là chạy tự động
    - Tự quét đồng hồ đếm ngược -> về 0 là giải
    - TỰ QUÉT NÚT PHÍM TRÊN MÀN HÌNH & CHẠM TRỰC TIẾP (Touch)
    - Hoạt động cả PvP (đấu người chơi) lẫn Huấn luyện
    - Không giả lập phím PC -> KHÔNG mất nút di chuyển Mobile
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
    LastMoves = "",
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

-- Giả lập CHẠM (Touch Tap) vào tọa độ X, Y trên màn hình
-- Dùng cho game mobile/PvP nhận input trực tiếp từ màn hình
local function touchTap(x, y)
    pcall(function()
        -- 1. Gửi sự kiện Touch
        VirtualInputManager:SendTouchEvent(
            Enum.UserInputType.Touch,
            Vector3.new(x, y, 0),
            Vector3.new(0, 0, 0),
            true,
            game
        )
        task.wait(0.02)
        VirtualInputManager:SendTouchEvent(
            Enum.UserInputType.Touch,
            Vector3.new(x, y, 0),
            Vector3.new(0, 0, 0),
            false,
            game
        )
    end)

    -- Dự phòng: gửi Mouse Button Event (một số game mobile dùng chuột ảo)
    pcall(function()
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 0)
        task.wait(0.02)
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 0)
    end)
end

-- Giả lập chạm vào 1 GuiObject (TextButton/TextLabel)
local function tapGuiObject(obj)
    if not obj then return end
    local pos = obj.AbsolutePosition
    local size = obj.AbsoluteSize
    local cx = pos.X + size.X / 2
    local cy = pos.Y + size.Y / 2
    touchTap(cx, cy)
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
-- 🔎 QUÉT CÁC NÚT PHÍM HIỂN THỊ TRÊN MÀN HÌNH
-- ========================================================
-- Trả về danh sách các object nút phím đang hiện trên màn hình
-- Đã sắp xếp theo thứ tự từ trái -> phải, trên -> dưới
-- (ưu tiên thanh chuỗi phím cần bấm ở trên cùng)
local function scanButtonsOnScreen()
    local validButtons = {}

    -- Danh sách chữ cái có thể là phím
    local validLetters = {}
    for c in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ"):gmatch(".") do
        validLetters[c] = true
    end

    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if (obj:IsA("TextButton") or obj:IsA("TextLabel")) and obj.Visible then
                local text = obj.Text
                if text and #text == 1 and validLetters[text:upper()] then
                    local ap = obj.AbsolutePosition
                    local as = obj.AbsoluteSize
                    -- Chỉ lấy các ô vuông vừa phải, không lấy label chữ nhỏ
                    if as.X >= 20 and as.X <= 150 and as.Y >= 20 and as.Y <= 150 then
                        -- Lọc vùng màn hình hợp lệ
                        if ap.X >= 0 and ap.Y >= 0 and ap.X < 1000 and ap.Y < 700 then
                            table.insert(validButtons, {
                                obj = obj,
                                text = text:upper(),
                                x = ap.X,
                                y = ap.Y,
                                w = as.X,
                                h = as.Y,
                            })
                        end
                    end
                end
            end
        end
    end

    pcall(function() scan(PlayerGui) end)
    pcall(function() scan(CoreGui) end)

    -- Sắp xếp theo Y (hàng) rồi X (cột) để đúng thứ tự trái -> phải
    table.sort(validButtons, function(a, b)
        if math.abs(a.y - b.y) < 25 then
            return a.x < b.x
        end
        return a.y < b.y
    end)

    return validButtons
end

-- ========================================================
-- 🔎 QUÉT "SAI CHÌA KHÓA" -> TÌM NÚT HỦY/BACKSPACE ĐỂ CHẠM
-- ========================================================
local function scanWrongKey()
    local wrong = false
    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if obj:IsA("TextLabel") and obj.Visible then
                local t = obj.Text
                if t and (t:find("SAI CHÌA KHÓA") or t:find("Nhấn phím Backspace") or t:find("HOÀN TÁC")) then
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

-- Tìm nút "Hủy" / "Backspace" trên màn hình để chạm
local function findBackspaceButton()
    local result = nil
    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if (obj:IsA("TextButton") or obj:IsA("TextLabel")) and obj.Visible then
                local t = obj.Text
                if t and (t:find("Hủy") or t:find("HỦY") or t:find("Backspace") or t:find("⌫")) then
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
-- 🚀 AUTO SOLVE (TOUCH TAP)
-- ========================================================
local function doSolve(buttons)
    if State.Solving then return end
    State.Solving = true

    local n = #buttons
    local total = math.clamp(State.TotalTime, State.MinTime, State.MaxTime)
    local delay = total / n

    log(string.format("▶️ Chạm %d nút trong %ds (%.3fs/nút)", n, total, delay))
    UpdateStatus(string.format("▶️ Đang giải (%d nút)", n))

    for i, btn in ipairs(buttons) do
        if not State.Enabled then break end

        -- Chạm trực tiếp vào nút trên màn hình
        tapGuiObject(btn.obj)

        UpdateStatus(string.format("▶️ [%d/%d] %s", i, n, btn.text))
        task.wait(delay)
    end

    State.Solving = false
    State.LastSolveAt = tick()
    State.LastMoves = ""
    log("✅ Hoàn tất ván!")
end

local function autoLoop()
    while true do
        if State.Enabled then
            -- 1. Phát hiện SAI -> chạm nút Hủy/Backspace
            if not State.Solving and scanWrongKey() then
                local bs = findBackspaceButton()
                if bs then
                    tapGuiObject(bs)
                    UpdateStatus("⚠️ Phát hiện SAI -> chạm Hủy")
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

            -- 3. Đồng hồ về 0 -> quét các nút phím & giải
            if timer and timer <= 0.15 and not State.Solving and not State.Running then
                -- Đợi 1 chút cho các nút phím xuất hiện trên màn hình
                task.wait(0.1)

                local buttons = scanButtonsOnScreen()
                local movesStr = ""
                for _, b in ipairs(buttons) do movesStr = movesStr .. b.text end

                if #buttons > 0 and (movesStr ~= State.LastMoves or (tick() - State.LastSolveAt) > 3) then
                    State.Running = true
                    doSolve(buttons)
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
-- 🎨 UI: NGHU HUB - RUBIK (Redz style)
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
Menu.Size = UDim2.new(0, 280, 0, 320)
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
Status.Size = UDim2.new(1, -24, 0, 36)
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

-- Nút Test chạm (để kiểm tra touch hoạt động)
local TestTapBtn = Instance.new("TextButton")
TestTapBtn.Size = UDim2.new(1, -24, 0, 34)
TestTapBtn.Position = UDim2.new(0, 12, 0, 195)
TestTapBtn.BackgroundColor3 = Color3.fromRGB(70, 120, 200)
TestTapBtn.Text = "🧪 Test quét nút trên màn hình"
TestTapBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
TestTapBtn.TextSize = 12
TestTapBtn.Font = Enum.Font.GothamMedium
TestTapBtn.AutoButtonColor = false
TestTapBtn.Parent = Menu
Instance.new("UICorner", TestTapBtn).CornerRadius = UDim.new(0, 8)

local Hint = Instance.new("TextLabel")
Hint.Size = UDim2.new(1, -24, 0, 60)
Hint.Position = UDim2.new(0, 12, 0, 238)
Hint.BackgroundTransparency = 1
Hint.Text = "💡 Bật AUTO 1 lần. Script tự quét đồng hồ,\nđồng hồ về 0 -> tự chạm nút phím trên màn hình.\nHoạt động cả PvP."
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

TestTapBtn.MouseButton1Click:Connect(function()
    local buttons = scanButtonsOnScreen()
    if #buttons > 0 then
        local txt = ""
        for _, b in ipairs(buttons) do
            txt = txt .. b.text .. " "
        end
        UpdateStatus("🔎 Tìm thấy " .. #buttons .. " nút: " .. txt)
    else
        UpdateStatus("⚠️ Không quét được nút nào trên màn hình!")
    end
end)

-- ========================================================
-- 🚀 KHỞI CHẠY
-- ========================================================
task.spawn(autoLoop)

log("✅ NGPHU HUB - Rubik v4 (Touch) đã load! Bấm 🔥 để mở menu.")
