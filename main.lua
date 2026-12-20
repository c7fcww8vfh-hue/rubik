--[[
    ============================================
    🤖 AUTO RUBIK SOLVER - Delta Executor (Roblox)
    ============================================
    Đọc chuỗi phím trên màn hình game và tự động bấm.
    Tốc độ: 2s (nhanh nhất) → 20s (chậm nhất)
    Hotkey: F9 = Start | F10 = Stop
    ============================================
]]

-- ==============================
-- ⚙️ CẤU HÌNH
-- ==============================

local Config = {
    -- Tổng thời gian giải (2 - 20 giây)
    totalTime = 10,

    -- Đếm ngược trước khi chạy
    countdown = 3,

    -- Thời gian chờ giữa các phím (tự tính)
    -- Nếu totalTime = 10, 45 phím => ~0.222s/phím

    -- Tự động đọc phím từ màn hình?
    autoDetectMoves = true,

    -- Nếu autoDetectMoves = false, dùng danh sách này:
    manualMoves = {
        "a", "i", "d", "k", "k", "j", "i", "l", "w",
    },

    -- Hotkey (dùng cho PC; trên mobile dùng nút bấm)
    startKey = Enum.KeyCode.F9,
    stopKey  = Enum.KeyCode.F10,
}

-- ==============================
-- 🛠️ SERVICES
-- ==============================

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")

local player = Players.LocalPlayer
local running = false
local stopRequested = false

-- Map chữ cái → KeyCode
local KEY_MAP = {}
for _, kc in pairs(Enum.KeyCode:GetEnumItems()) do
    local name = kc.Name
    if #name == 1 then
        KEY_MAP[name:lower()] = kc
    end
end

-- ==============================
-- 🛠️ HÀM HỖ TRỢ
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

-- Nhấn 1 phím
local function pressKey(char)
    local keyCode = KEY_MAP[char:lower()]
    if not keyCode then
        warn("[AutoRubik] Không tìm thấy phím: " .. tostring(char))
        return
    end

    -- Gửi cả 2 kiểu để chắc chắn game nhận (dùng cho GUI game)
    VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
    task.wait(0.01)
    VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
end

-- Quét màn hình tìm các TextLabel chứa chữ cái đơn (A, I, D, K...)
local function detectMovesFromScreen()
    local moves = {}
    local found = {}

    local function scan(parent)
        if not parent then return end
        for _, obj in ipairs(parent:GetDescendants()) do
            if obj:IsA("TextLabel") or obj:IsA("TextButton") then
                local text = obj.Text
                if text and #text == 1 and text:match("%a") then
                    -- Kiểm tra có phải phím trên màn hình game
                    -- (kích thước và vị trí ở nửa trên màn hình)
                    local pos = obj.AbsolutePosition
                    local size = obj.AbsoluteSize
                    if pos.Y < 200 and size.X > 30 and size.X < 120 then
                        -- Lấy X position để sort đúng thứ tự trái → phải
                        table.insert(found, {
                            text = text:lower(),
                            x = pos.X,
                            y = pos.Y,
                        })
                    end
                end
            end
        end
    end

    -- Quét PlayerGui và CoreGui
    pcall(function()
        scan(player:WaitForChild("PlayerGui"))
    end)
    pcall(function()
        scan(CoreGui)
    end)
    pcall(function()
        scan(game:GetService("ReplicatedStorage"))
    end)

    -- Sắp xếp theo Y rồi X (hàng trên → hàng dưới, trái → phải)
    table.sort(found, function(a, b)
        if math.abs(a.y - b.y) < 20 then
            return a.x < b.x
        end
        return a.y < b.y
    end)

    for _, item in ipairs(found) do
        table.insert(moves, item.text)
    end

    return moves
end

-- ==============================
-- 🚀 HÀM GIẢI CHÍNH
-- ==============================

local function solveRubik(totalTime, moves)
    local n = #moves
    if n == 0 then
        notify("❌ Không có phím nào để bấm!")
        return
    end

    totalTime = math.clamp(totalTime, 2, 20)
    local delayPerMove = totalTime / n

    notify(string.format("🎯 Bắt đầu: %ds | %d phím | %.3fs/phím",
        totalTime, n, delayPerMove))

    for i, char in ipairs(moves) do
        if stopRequested then
            notify("⛔ Đã dừng theo yêu cầu")
            return
        end

        pressKey(char)
        print(string.format("   [%d/%d] %s", i, n, char:upper()))
        task.wait(delayPerMove)
    end

    notify("✅ Giải xong!")
end

local function countdown(seconds)
    notify(string.format("⏳ Bắt đầu sau %d giây...", seconds))
    for i = seconds, 1, -1 do
        if stopRequested then return false end
        print("   " .. i .. "...")
        task.wait(1)
    end
    return true
end

-- ==============================
-- 🎮 HOTKEY
-- ==============================

UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end

    if input.KeyCode == Config.startKey and not running then
        running = true
        stopRequested = false

        task.spawn(function()
            -- Lấy danh sách phím
            local moves
            if Config.autoDetectMoves then
                notify("🔍 Đang đọc phím từ màn hình...")
                moves = detectMovesFromScreen()
                if #moves == 0 then
                    notify("⚠️ Không đọc được, dùng danh sách manual")
                    moves = Config.manualMoves
                else
                    notify("📋 Đọc được " .. #moves .. " phím")
                end
            else
                moves = Config.manualMoves
            end

            if countdown(Config.countdown) then
                solveRubik(Config.totalTime, moves)
            end
            running = false
            notify("Nhấn F9 để chạy lại")
        end)

    elseif input.KeyCode == Config.stopKey and running then
        stopRequested = true
        notify("⛔ Đang dừng...")
    end
end)

-- ==============================
-- 🎨 TẠO NÚT BẤM CHO MOBILE
-- ==============================

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "AutoRubikUI"
screenGui.ResetOnSpawn = false
screenGui.Parent = player:WaitForChild("PlayerGui")

local mainBtn = Instance.new("TextButton")
mainBtn.Size = UDim2.new(0, 120, 0, 50)
mainBtn.Position = UDim2.new(0, 20, 0, 300)
mainBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 255)
mainBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
mainBtn.Text = "▶ START"
mainBtn.TextSize = 18
mainBtn.Font = Enum.Font.GothamBold
mainBtn.Parent = screenGui

local stopBtn = Instance.new("TextButton")
stopBtn.Size = UDim2.new(0, 120, 0, 50)
stopBtn.Position = UDim2.new(0, 20, 0, 360)
stopBtn.BackgroundColor3 = Color3.fromRGB(255, 60, 60)
stopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
stopBtn.Text = "⛔ STOP"
stopBtn.TextSize = 18
stopBtn.Font = Enum.Font.GothamBold
stopBtn.Parent = screenGui

local timeBox = Instance.new("TextBox")
timeBox.Size = UDim2.new(0, 120, 0, 40)
timeBox.Position = UDim2.new(0, 20, 0, 250)
timeBox.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
timeBox.TextColor3 = Color3.fromRGB(255, 255, 0)
timeBox.Text = tostring(Config.totalTime)
timeBox.TextSize = 16
timeBox.PlaceholderText = "Thời gian (2-20)"
timeBox.Parent = screenGui

-- ==============================
-- 🖱️ XỬ LÝ NÚT BẤM
-- ==============================

mainBtn.MouseButton1Click:Connect(function()
    if running then return end

    local t = tonumber(timeBox.Text) or Config.totalTime
    if t < 2 then t = 2 end
    if t > 20 then t = 20 end
    timeBox.Text = tostring(t)
    Config.totalTime = t

    running = true
    stopRequested = false
    mainBtn.Text = "⏳ RUNNING"

    task.spawn(function()
        local moves
        if Config.autoDetectMoves then
            notify("🔍 Đang đọc phím từ màn hình...")
            moves = detectMovesFromScreen()
            if #moves == 0 then
                notify("⚠️ Không đọc được, dùng danh sách manual")
                moves = Config.manualMoves
            else
                notify("📋 Đọc được " .. #moves .. " phím")
            end
        else
            moves = Config.manualMoves
        end

        if countdown(Config.countdown) then
            solveRubik(Config.totalTime, moves)
        end

        running = false
        mainBtn.Text = "▶ START"
    end)
end)

stopBtn.MouseButton1Click:Connect(function()
    stopRequested = true
    notify("⛔ Đang dừng...")
end)

-- Kéo UI
local dragging = false
local dragStart, startPos

mainBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = mainBtn.Position

        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
    or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        mainBtn.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)

notify("✅ Auto Rubik đã load! Nhấn START để chạy.")
