---@diagnostic disable: undefined-global, param-type-mismatch, lowercase-global
--[[
    Подпишись на @loveka2 в телеграмме
]]
script_author("MrRazrab aka Ctatapolka")
script_name("Videocard Lover")
script_version("1.2.5")
local sampev = require('lib.samp.events')
local imgui = require 'mimgui'
local encoding = require 'encoding'
local inicfg = require 'inicfg'
local ti = require 'tabler_icons'
local success, wm = pcall(require, "windows.message")
local ffi = require("ffi")
local directIni = 'videocardlover.ini'

ffi.cdef[[
    typedef unsigned short WORD;

    typedef struct _SYSTEMTIME {
        WORD wYear;
        WORD wMonth;
        WORD wDayOfWeek;
        WORD wDay;
        WORD wHour;
        WORD wMinute;
        WORD wSecond;
        WORD wMilliseconds;
    } SYSTEMTIME, *PSYSTEMTIME;

    void GetSystemTime(
        PSYSTEMTIME lpSystemTime
    );

    void GetLocalTime(
        PSYSTEMTIME lpSystemTime
    );
]]

local function getSystemTimeWithMS()
    local time = ffi.new("SYSTEMTIME")
    ffi.C.GetLocalTime(time)
    return string.format("%02d:%02d:%02d.%03d", time.wHour, time.wMinute, time.wSecond, time.wMilliseconds)
end
local ini = inicfg.load(inicfg.load({
    main = {
        floodWait = 50,
        sendWaitMin = 200,
        sendWaitMax = 500,
        inputWaitMin = 50,
        inputWaitMax = 100,
        autoAnswerNumbers = false,
        autoAnswerKeySpoof = false,
        deleteFlood = false,
        mode = 0 -- 0 - моментальный, 1 - отправка ответа с задержкой, 2 - ввод каждой цифры с задержкой, 3 - кейспуфер
    },
}, directIni))
inicfg.save(ini, directIni)

local floodState = false
local captchaState = false
local floodWait = imgui.new.int(ini.main.floodWait)
local sendWaitMin = imgui.new.int(ini.main.sendWaitMin)
local sendWaitMax = imgui.new.int(ini.main.sendWaitMax)
local inputWaitMin = imgui.new.int(ini.main.inputWaitMin)
local inputWaitMax = imgui.new.int(ini.main.inputWaitMax)
local autoAnswerNumbers = imgui.new.bool(ini.main.autoAnswerNumbers)
local autoAnswerKeySpoof = imgui.new.bool(ini.main.autoAnswerKeySpoof)
local mode = imgui.new.int(ini.main.mode)
local deleteFlood = imgui.new.bool(ini.main.deleteFlood)
local entered = false
local dialogCount = 0
local lastTime = os.clock()
local textdraw_data = {}
local captcha = ""
local legitcef = false
local legitdialog = false

encoding.default = 'CP1251'
u8 = encoding.UTF8

local mainWindow = imgui.new.bool(false)
local settingsWindow = imgui.new.bool(false)

local fontSmall, fontNormal, fontLarge, fontTitle, fontIcons

local dialogsPerSecond = 0
local dialogTimes = {}
local maxDialogTimes = 25
local lastUpdateTime = 0
local updateInterval = 0.1

local actionHistory = {}
local maxActionHistory = 15

local lastInput = ""
local captchaDialogId = 0

function main()
    while not isSampAvailable() do wait(0) end
    sampRegisterChatCommand('vcl', function()
        mainWindow[0] = not mainWindow[0]
    end)
    addEventHandler('onWindowMessage', function(msg, wparam, lparam)
        if wparam == 27 then
            if settingsWindow[0] then
                if msg == wm.WM_KEYDOWN then
                    consumeWindowMessage(true, false)
                elseif msg == wm.WM_KEYUP then
                    settingsWindow[0] = false
                end
            elseif mainWindow[0] then
                if msg == wm.WM_KEYDOWN then
                    consumeWindowMessage(true, false)
                elseif msg == wm.WM_KEYUP then
                    mainWindow[0] = false
                end
            end
        end
    end)
    msg("Загружен")
    addActionToHistory("INFO", "Loaded")
    lua_thread.create(function ()
        while true do
            wait(floodWait[0])
            if floodState then
                send_cef("mountain.testDrive.selectVehicle|0")
                local currentTime = os.clock()
                if currentTime - lastTime >= 1.0 then
                    dialogCount = 0
                    lastTime = currentTime
                end
            end
        end
    end)
    while true do
        wait(0)
        if captchaState and sampIsDialogActive() and (sampGetCurrentDialogId() == captchaDialogId) and #captcha == 5 then
            if mode[0] == 3 then
                if #sampGetCurrentDialogEditboxText() - #lastInput > 3 then
                    sampSetCurrentDialogEditboxText("")
                end
                if string.len(sampGetCurrentDialogEditboxText()) > 5 and autoAnswerKeySpoof[0] then
                    sampSetCurrentDialogEditboxText(captcha)
                    sampCloseCurrentDialogWithButton(1)
                    addActionToHistory("CAPTCHA", "Send answer: " .. captcha)
                    entered = true
                end
                sampSetCurrentDialogEditboxText(string.sub(captcha, 1, string.len(sampGetCurrentDialogEditboxText())))
                lastInput = sampGetCurrentDialogEditboxText()
            end
            if entered then
                sampSetCurrentDialogEditboxText(captcha)
                sampCloseCurrentDialogWithButton(1)
                sampSendDialogResponse(sampGetCurrentDialogId(), 1, 65535, captcha)
                wait(50)
            end
        end
    end
end

function addActionToHistory(actionType, description)
    local fullTimeStr = getSystemTimeWithMS()
    local currentTime = os.time()

    local action = {
        type = actionType,
        description = description,
        time = fullTimeStr,
        timestamp = currentTime
    }

    table.insert(actionHistory, 1, action)

    if #actionHistory > maxActionHistory then
        table.remove(actionHistory, #actionHistory)
    end
end

function getCurrentTimeString()
    return getSystemTimeWithMS()
end

function splitDigits(textdraws)
    local validTextdraws = {}
    for _, textdraw in ipairs(textdraws) do
        if sampTextdrawIsExists(textdraw.textdrawId) then
            table.insert(validTextdraws, textdraw)
        end
    end
    textdraws = validTextdraws

    if #textdraws == 0 then
        return false, "No textdraws"
    end
    local left, leftX = nil, math.huge
    for _, td in ipairs(textdraws) do
        if td.position[1] < leftX then
            leftX, left = td.position[1], td
        end
    end
    if not left then return false, "Dont find left" end

    left.position[1] = left.position[1] + 3
    left.lineWidth = left.lineWidth - 7
    local digitY = left.position[2] + left.lineHeight

    local uniq = {}
    for _, td in ipairs(textdraws) do
        local k = td.position[1] .. ":" .. td.position[2]
        if not uniq[k] or uniq[k].textdrawId < td.textdrawId then
            uniq[k] = td
        end
    end

    local filtered = {}
    for _, td in pairs(uniq) do filtered[#filtered+1] = td end

    local boxes = {}
    for _, td in ipairs(filtered) do
        if td.boxColor == -13491174 then boxes[#boxes+1] = td end
    end
    if #boxes ~= 5 then return false, "Dont find 5 boxes" end

    table.sort(boxes, function(a,b) return a.position[1] < b.position[1] end)

    local digits = {}
    for i = 1, 5 do digits[i] = { boxes[i] } end

    local eps = 3
    for _, td in ipairs(filtered) do
        if td.modelId == 19201 then
            for i = 1, 5 do
                local prev = boxes[i-1] or left
                local minX = prev == left and prev.position[1] or prev.position[1] - td.lineWidth/4
                if td.position[1] > minX
                   and td.position[1] + td.lineWidth <= boxes[i].position[1] + eps
                   and td.position[2] < digitY
                   and td.textdrawId > boxes[i].textdrawId
                then
                    digits[i][#digits[i]+1] = td
                end
            end
        end
    end

    return true, digits
end

function recognize_digit(textdraws)
    local box, cutters = {}, {}
    for _, td in ipairs(textdraws) do
        if td.boxColor == -13491174 then
            box = td
        elseif td.modelId == 19201 then
            cutters[#cutters+1] = td
        end
    end

    local bottom = box.position[2] + box.letterHeight * 7.75
    table.sort(cutters, function(a,b) return a.position[2] < b.position[2] end)

    local dx, dy = 3, 3
    local function exits(td)
        return {
            R = td.position[1] + td.lineWidth >= box.position[1] - dx,
            L = td.position[1] <= box.lineWidth + dx,
            T = td.position[2] <= box.position[2],
            B = td.position[2] + td.lineHeight >= bottom - dy,
        }
    end

    local patterns1 = {
        [7] = { R=false, L=true,  T=false, B=nil },
        [0] = { R=false, L=false },
        [1] = { T=true,  B=true }
    }
    if #cutters == 1 then
        local e = exits(cutters[1])
        for d, pat in pairs(patterns1) do
            local find = true
            for side, val in pairs(pat) do
                if val ~= nil and e[side] ~= val then find = false break end
            end
            if find then return d end
        end
    end

    local patterns2 = {
        [9] = { {R=false, L=false, T=false, B=false}, {L=true} },
        [8] = { {R=false, L=false, T=false, B=false}, {R=false, L=false, T=false} },
        [6] = { {R=true,  L=false, T=false, B=false}, {R=false, L=false, T=false} },
        [5] = { {R=true,  L=false, B=false}, {L=true,  R=false, T=false} },
        [4] = { {T=true,  R=false, L=false, B=false}, {L=true,  B=true,  R=false, T=false} },
        [3] = { {L=true,  R=false, T=false, B=false}, {L=true,  R=false, T=false} },
        [2] = { {L=true,  R=false, T=false, B=false}, {R=true,  L=false, T=false} },
        [1] = { {B=true,  T=true},              {B=true,  T=true} }
    }
    if #cutters == 2 then
        local e1, e2 = exits(cutters[1]), exits(cutters[2])
        for d, pats in pairs(patterns2) do
            local find = true
            for i, pat in ipairs(pats) do
                local e = (i == 1) and e1 or e2
                for side, val in pairs(pat) do
                    if val ~= nil and e[side] ~= val then find = false break end
                end
                if not find then break end
            end
            if find then return d end
        end
    end

    return 0
end

function predict(json_data)
    local res, digits = splitDigits(json_data)
    if res then
        local code = ''
        for _, v in ipairs(digits) do
            local digit = recognize_digit(v)
            code = code .. digit
        end
        return true, code
    else
        return false, digits
    end
end

local function loadIconicFont(fontSize)
    local config = imgui.ImFontConfig()
    config.MergeMode = true
    config.PixelSnapH = true
    local iconRanges = imgui.new.ImWchar[3](ti.min_range, ti.max_range, 0)
    imgui.GetIO().Fonts:AddFontFromMemoryCompressedBase85TTF(ti.get_font_data_base85(), fontSize, config, iconRanges)
end

imgui.OnInitialize(function()
    imgui.GetIO().IniFilename = nil

    local glyph_ranges = imgui.GetIO().Fonts:GetGlyphRangesCyrillic()

    fontSmall = imgui.GetIO().Fonts:AddFontFromFileTTF(getFolderPath(0x14) .. '\\trebucbd.ttf', 12.0, nil, glyph_ranges)
    fontNormal = imgui.GetIO().Fonts:AddFontFromFileTTF(getFolderPath(0x14) .. '\\trebucbd.ttf', 16.0, nil, glyph_ranges)
    fontLarge = imgui.GetIO().Fonts:AddFontFromFileTTF(getFolderPath(0x14) .. '\\trebucbd.ttf', 24.0, nil, glyph_ranges)
    fontTitle = imgui.GetIO().Fonts:AddFontFromFileTTF(getFolderPath(0x14) .. '\\trebucbd.ttf', 32.0, nil, glyph_ranges)

    loadIconicFont(12.0)
    loadIconicFont(16.0)
    loadIconicFont(24.0)
    loadIconicFont(32.0)

    local iconConfig = imgui.ImFontConfig()
    iconConfig.MergeMode = false
    iconConfig.PixelSnapH = true
    local iconRanges = imgui.new.ImWchar[3](ti.min_range, ti.max_range, 0)
    fontIcons = imgui.GetIO().Fonts:AddFontFromMemoryCompressedBase85TTF(ti.get_font_data_base85(), 16.0, iconConfig, iconRanges)

    local style = imgui.GetStyle()

    style.Colors[imgui.Col.Button] =             imgui.ImVec4(0.2, 0.2, 0.2, 0.8)
    style.Colors[imgui.Col.ButtonHovered] =      imgui.ImVec4(0.3, 0.3, 0.3, 0.9)
    style.Colors[imgui.Col.ButtonActive] =       imgui.ImVec4(0.4, 0.4, 0.4, 1.0)

    style.Colors[imgui.Col.SliderGrab] =         imgui.ImVec4(0.4, 0.4, 0.4, 1.0)
    style.Colors[imgui.Col.SliderGrabActive] =   imgui.ImVec4(0.5, 0.5, 0.5, 1.0)
    style.Colors[imgui.Col.FrameBg] =            imgui.ImVec4(0.25, 0.25, 0.25, 0.8)
    style.Colors[imgui.Col.FrameBgHovered] =     imgui.ImVec4(0.3, 0.3, 0.3, 0.9)
    style.Colors[imgui.Col.FrameBgActive] =      imgui.ImVec4(0.35, 0.35, 0.35, 1.0)
    style.Colors[imgui.Col.CheckMark] =          imgui.ImVec4(0.4, 0.4, 0.4, 1.0)

    style.FrameRounding = 6.0
    style.GrabRounding = 6.0
    style.ScrollbarRounding = 6.0
    style.TabRounding = 6.0
    style.ChildRounding = 6.0
    style.PopupRounding = 6.0
    style.WindowRounding = 6.0
end)

local mainFrame = imgui.OnFrame(
    function() return mainWindow[0] end,
    function(this)
        local currentTime = os.clock()
        if currentTime - lastUpdateTime >= updateInterval then
            if #dialogTimes >= 2 then
                local lastDialogTime = dialogTimes[#dialogTimes]
                local timeSinceLastDialog = currentTime - lastDialogTime
                if timeSinceLastDialog > 1.0 then
                    dialogsPerSecond = 0
                    dialogTimes = {}
                else
                    local totalTime = currentTime - dialogTimes[1]
                    local dialogCount = #dialogTimes
                    if totalTime > 0 then
                        dialogsPerSecond = math.floor(dialogCount / totalTime)
                    end
                end
            else
                dialogsPerSecond = 0
            end
            lastUpdateTime = currentTime
        end

        local resX, resY = getScreenResolution()
        local sizeX, sizeY = 500, 500
        imgui.SetNextWindowPos(imgui.ImVec2(resX / 2, resY / 2), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
        imgui.SetNextWindowSize(imgui.ImVec2(sizeX, sizeY), imgui.Cond.FirstUseEver)
        if imgui.Begin('Main Window', mainWindow, imgui.WindowFlags.NoResize + imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.NoBringToFrontOnFocus) then
            local windowWidth, windowHeight = imgui.GetWindowWidth(), imgui.GetWindowHeight()

            imgui.PushFont(fontIcons)

            local settingsIcon = ti('settings')
            local settingsIconSize = imgui.CalcTextSize(settingsIcon)
            local settingsButtonSize = imgui.ImVec2(settingsIconSize.x + 10, settingsIconSize.y + 6)
            local settingsButtonPos = imgui.ImVec2(10, 10)

            imgui.SetCursorPos(settingsButtonPos)

            if imgui.Button(settingsIcon, settingsButtonSize) then
                settingsWindow[0] = not settingsWindow[0]
            end

            local closeIcon = ti('x')
            local closeIconSize = imgui.CalcTextSize(closeIcon)
            local closeButtonSize = imgui.ImVec2(closeIconSize.x + 10, closeIconSize.y + 6)
            local closeButtonPos = imgui.ImVec2(windowWidth - closeButtonSize.x - 10, 10)

            imgui.SetCursorPos(closeButtonPos)

            if imgui.Button(closeIcon, closeButtonSize) then
                mainWindow[0] = false
            end

            imgui.PopFont()

            imgui.PushFont(fontTitle)
            local mainTitle = "VIDEOCARD LOVER"
            local mainTitleWidth = imgui.CalcTextSize(mainTitle).x
            local mainTitleX = (windowWidth - mainTitleWidth) * 0.5
            imgui.SetCursorPos(imgui.ImVec2(mainTitleX, 10))
            imgui.Text(mainTitle)
            imgui.PopFont()

            imgui.PushFont(fontLarge)

            local flooderTitle = string.format("{FFFFFF}FLOODER %s", (floodState and "{AAFFAA}ON" or "{FFAAAA}OFF"))
            local captchaTitle = string.format("{FFFFFF}CAPTCHA %s", (captchaState and "{AAFFAA}ON" or "{FFAAAA}OFF"))

            local flooderTitle2 = tostring(flooderTitle):gsub("{......}", "")
            local captchaTitle2 = tostring(captchaTitle):gsub("{......}", "")
            local flooderWidth = imgui.CalcTextSize(flooderTitle2).x
            local captchaWidth = imgui.CalcTextSize(captchaTitle2).x

            local centerX = windowWidth * 0.5
            local spacing = 150
            local flooderX = centerX - spacing * 0.5 - flooderWidth * 0.5
            local captchaX = centerX + spacing * 0.5 - captchaWidth * 0.5

            imgui.SetCursorPos(imgui.ImVec2(flooderX, 50))

            local flooderHovered = imgui.TextColoredRGB(flooderTitle, function()
                floodState = not floodState
                addActionToHistory("STATE", "Changed flooder state to " .. (floodState and "ON" or "OFF"))
            end)

            if flooderHovered then
                imgui.BeginTooltip()
                imgui.PopFont()
                imgui.PushFont(fontNormal)
                imgui.Text(u8"Флудер cef диалогами и ответами на диалог")
                imgui.PopFont()
                imgui.PushFont(fontLarge)
                imgui.EndTooltip()
            end

            imgui.SetCursorPos(imgui.ImVec2(captchaX, 50))

            local captchaHovered = imgui.TextColoredRGB(captchaTitle, function()
                captchaState = not captchaState
                addActionToHistory("STATE", "Changed captcha state to " .. (captchaState and "ON" or "OFF"))
            end)

            if captchaHovered then
                imgui.BeginTooltip()
                imgui.PopFont()
                imgui.PushFont(fontNormal)
                imgui.Text(u8"Автоматическое решение капчи")
                imgui.PopFont()
                imgui.PushFont(fontLarge)
                imgui.EndTooltip()
            end

            imgui.PopFont()

            imgui.PushFont(fontLarge)
            local text = "DIALOGS PER SECOND: " .. tostring(dialogsPerSecond)
            local textWidth = imgui.CalcTextSize(text).x
            local textX = (windowWidth - textWidth) * 0.5
            imgui.SetCursorPos(imgui.ImVec2(textX, 100))
            imgui.Text(text)
            imgui.PushFont(fontNormal)
            local historyTitle = "ACTION HISTORY:"
            local historyTitleWidth = imgui.CalcTextSize(historyTitle).x
            local historyTitleX = (windowWidth - historyTitleWidth) * 0.5
            imgui.SetCursorPos(imgui.ImVec2(historyTitleX, 160))
            imgui.Text(historyTitle)
            imgui.PopFont()

            imgui.PushFont(fontSmall)
            local startY = 190
            local lineHeight = 20
            local maxActions = 14

            for i = 1, math.min(maxActions, #actionHistory) do
                local action = actionHistory[i]
                local yPos = startY + (i - 1) * lineHeight
                local alpha = 1.0 - (i - 1) * 0.08
                alpha = math.max(0.1, alpha)
                imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(1.0, 1.0, 1.0, alpha))
                local actionText = string.format("[%s] %s: %s", action.time, action.type, action.description)
                local actionWidth = imgui.CalcTextSize(actionText).x
                local actionX = (windowWidth - actionWidth) * 0.5
                imgui.SetCursorPos(imgui.ImVec2(actionX, yPos))
                imgui.Text(actionText)
                imgui.PopStyleColor()
            end
            imgui.PopFont()

            imgui.End()
        end
    end
)

local settingsFrame = imgui.OnFrame(
    function() return settingsWindow[0] and mainWindow[0] end,
    function(this)
        local resX, resY = getScreenResolution()
        local sizeX, sizeY = 500, 500
        imgui.SetNextWindowPos(imgui.ImVec2(resX / 2, resY / 2), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
        imgui.SetNextWindowSize(imgui.ImVec2(sizeX, sizeY), imgui.WindowFlags.NoResize + imgui.WindowFlags.NoTitleBar)
        if imgui.Begin('Settings', settingsWindow, imgui.WindowFlags.NoResize + imgui.WindowFlags.NoTitleBar) then
            local windowWidth, windowHeight = imgui.GetWindowWidth(), imgui.GetWindowHeight()

            imgui.PushFont(fontTitle)
            local title = u8"НАСТРОЙКИ"
            local titleWidth = imgui.CalcTextSize(title).x
            local titleX = (windowWidth - titleWidth) * 0.5
            imgui.SetCursorPos(imgui.ImVec2(titleX, 20))
            imgui.Text(title)
            imgui.PopFont()

            imgui.PushFont(fontIcons)
            local closeIcon = ti('x')
            local closeIconSize = imgui.CalcTextSize(closeIcon)
            local closeButtonSize = imgui.ImVec2(closeIconSize.x + 10, closeIconSize.y + 6)
            local closeButtonPos = imgui.ImVec2(windowWidth - closeButtonSize.x - 10, 10)
            imgui.SetCursorPos(closeButtonPos)
            if imgui.Button(closeIcon, closeButtonSize) then
                settingsWindow[0] = false
            end
            imgui.PopFont()

            imgui.PushFont(fontNormal)

            local floodWaitText = u8"КД ФЛУДА: " .. floodWait[0] .. "ms"
            local floodWaitWidth = imgui.CalcTextSize(floodWaitText).x
            local floodWaitX = (windowWidth - floodWaitWidth) * 0.5
            imgui.SetCursorPos(imgui.ImVec2(floodWaitX, 65))
            imgui.Text(floodWaitText)
            if imgui.IsItemHovered() then
                imgui.BeginTooltip()
                imgui.Text(u8"Задержка между отправкой нажатий на покупку видеокарты")
                imgui.EndTooltip()
                local wheel = imgui.GetIO().MouseWheel
                if wheel ~= 0 then
                    if wheel > 0 then
                        floodWait[0] = math.max(0, floodWait[0] + 5)
                        SaveCfg()
                        addActionToHistory("SETTINGS", "Changed flood wait to " .. floodWait[0] .. "ms")
                    else
                        floodWait[0] = math.max(0, floodWait[0] - 5)
                        SaveCfg()
                        addActionToHistory("SETTINGS", "Changed flood wait to " .. floodWait[0] .. "ms")
                    end
                end
            end

            local sliderWidth = 300
            local sliderX = (windowWidth - sliderWidth) * 0.5
            imgui.SetCursorPos(imgui.ImVec2(sliderX, 90))
            imgui.PushItemWidth(sliderWidth)
            local changed, value = imgui.SliderInt("##floodWait", floodWait, 0, 1000, u8"%d ms")
            imgui.PopItemWidth()
            if changed then
                SaveCfg()
                addActionToHistory("SETTINGS", "Changed flood wait to " .. floodWait[0] .. "ms")
            end

            local deleteFloodText = u8"УДАЛЯТЬ СООБЩЕНИЯ ОБ ОШИБКАХ"
            local deleteFloodWidth = imgui.CalcTextSize(deleteFloodText).x
            local deleteFloodX = (windowWidth - deleteFloodWidth) * 0.5
            imgui.SetCursorPos(imgui.ImVec2(deleteFloodX, 125))
            imgui.Text(deleteFloodText)
            if imgui.IsItemHovered() then
                imgui.BeginTooltip()
                imgui.Text(u8"Удалять сообщения об ошибках при покупке видеокарты")
                imgui.EndTooltip()
            end

            local checkboxWidth = 20
            local checkboxX = (windowWidth - checkboxWidth) * 0.5
            imgui.SetCursorPos(imgui.ImVec2(checkboxX, 145))
            if imgui.Checkbox("##deleteFlood", deleteFlood) then
                SaveCfg()
                addActionToHistory("SETTINGS", "Changed delete flood to " .. (deleteFlood[0] and "ON" or "OFF"))
            end

            local modeText = u8"РЕЖИМ РАБОТЫ:"
            local modeWidth = imgui.CalcTextSize(modeText).x
            local modeX = (windowWidth - modeWidth) * 0.5
            imgui.SetCursorPos(imgui.ImVec2(modeX, 175))
            imgui.Text(modeText)

            local modeNames = {
                {name = u8"Моментальный", description = u8"Отправка ответа сразу после получения диалога"},
                {name = u8"Обычный", description = u8"Отправка ответа со случайной задержкой"},
                {name = u8"Цифры", description = u8"Ввод каждой цифры со случайной задержкой"},
                {name = u8"Кейспуфер", description = u8"Замена ваших введенных символов в диалог на правильные"}
            }
            local buttonWidth = 120
            local buttonHeight = 30
            local totalWidth = buttonWidth * 3 + 20
            local startX = (windowWidth - totalWidth) * 0.5

            imgui.SetCursorPos(imgui.ImVec2(startX, 200))
            local isSelected = (mode[0] == 0)
            local currentButtonWidth = totalWidth - 10
            local currentButtonHeight = buttonHeight + 5

            if not isSelected then
                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.2, 0.2, 0.2, 0.4))
                imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.3, 0.3, 0.3, 0.6))
                imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(0.4, 0.4, 0.4, 0.8))
            else
                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.3, 0.3, 0.3, 0.9))
                imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.4, 0.4, 0.4, 1.0))
                imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(0.5, 0.5, 0.5, 1.0))
            end

            if imgui.Button(modeNames[1].name, imgui.ImVec2(currentButtonWidth, currentButtonHeight)) then
                mode[0] = 0
                SaveCfg()
                addActionToHistory("SETTINGS", "Changed mode to " .. modeNames[1].name)
            end

            if imgui.IsItemHovered() then
                imgui.BeginTooltip()
                imgui.Text(modeNames[1].description)
                imgui.EndTooltip()
            end

            imgui.PopStyleColor(3)

            imgui.SetCursorPos(imgui.ImVec2(startX, 245))

            for i = 1, 3 do
                local modeIndex = i
                local modeNameIndex = i + 1
                local isSelected = (mode[0] == modeIndex)
                local currentButtonWidth = (totalWidth - 30) / 3
                local currentButtonHeight = buttonHeight + 5

                if not isSelected then
                    imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.2, 0.2, 0.2, 0.4))
                    imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.3, 0.3, 0.3, 0.6))
                    imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(0.4, 0.4, 0.4, 0.8))
                else
                    imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.3, 0.3, 0.3, 0.9))
                    imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.4, 0.4, 0.4, 1.0))
                    imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(0.5, 0.5, 0.5, 1.0))
                end

                if imgui.Button(modeNames[modeNameIndex].name, imgui.ImVec2(currentButtonWidth, currentButtonHeight)) then
                    mode[0] = modeIndex
                    SaveCfg()
                    addActionToHistory("SETTINGS", "Changed mode to " .. modeNames[modeNameIndex].name)
                end

                if imgui.IsItemHovered() then
                    imgui.BeginTooltip()
                    imgui.Text(modeNames[modeNameIndex].description)
                    imgui.EndTooltip()
                end

                imgui.PopStyleColor(3)

                if i < 3 then
                    imgui.SameLine(nil, 10)
                end
            end

            if mode[0] == 1 then
                local sendWaitMinText = u8"МИН. ЗАДЕРЖКА ОТПРАВКИ: " .. sendWaitMin[0] .. "ms"
                local sendWaitMinWidth = imgui.CalcTextSize(sendWaitMinText).x
                local sendWaitMinX = (windowWidth - sendWaitMinWidth) * 0.5
                imgui.SetCursorPos(imgui.ImVec2(sendWaitMinX, 295))
                imgui.Text(sendWaitMinText)
                if imgui.IsItemHovered() then
                    local wheel = imgui.GetIO().MouseWheel
                    if wheel ~= 0 then
                        if wheel > 0 then
                            sendWaitMin[0] = math.max(0, sendWaitMin[0] + 10)
                            if sendWaitMin[0] > sendWaitMax[0] then
                                sendWaitMax[0] = sendWaitMin[0]
                            end
                            SaveCfg()
                            addActionToHistory("SETTINGS", "Changed send wait min to " .. sendWaitMin[0] .. "ms")
                        else
                            sendWaitMin[0] = math.max(0, sendWaitMin[0] - 10)
                            SaveCfg()
                            addActionToHistory("SETTINGS", "Changed send wait min to " .. sendWaitMin[0] .. "ms")
                        end
                    end
                end

                imgui.SetCursorPos(imgui.ImVec2(sliderX, 320))
                imgui.PushItemWidth(sliderWidth)
                local changed, value = imgui.SliderInt("##sendWaitMin", sendWaitMin, 0, 1000, u8"%d ms")
                imgui.PopItemWidth()
                if changed then
                    if sendWaitMin[0] > sendWaitMax[0] then
                        sendWaitMax[0] = sendWaitMin[0]
                    end
                    SaveCfg()
                    addActionToHistory("SETTINGS", "Changed send wait min to " .. sendWaitMin[0] .. "ms")
                end

                local sendWaitMaxText = u8"МАКС. ЗАДЕРЖКА ОТПРАВКИ: " .. sendWaitMax[0] .. "ms"
                local sendWaitMaxWidth = imgui.CalcTextSize(sendWaitMaxText).x
                local sendWaitMaxX = (windowWidth - sendWaitMaxWidth) * 0.5
                imgui.SetCursorPos(imgui.ImVec2(sendWaitMaxX, 350))
                imgui.Text(sendWaitMaxText)
                if imgui.IsItemHovered() then
                    local wheel = imgui.GetIO().MouseWheel
                    if wheel ~= 0 then
                        if wheel > 0 then
                            sendWaitMax[0] = math.max(sendWaitMin[0], sendWaitMax[0] + 10)
                            SaveCfg()
                            addActionToHistory("SETTINGS", "Changed send wait max to " .. sendWaitMax[0] .. "ms")
                        else
                            sendWaitMax[0] = math.max(sendWaitMin[0], sendWaitMax[0] - 10)
                            SaveCfg()
                            addActionToHistory("SETTINGS", "Changed send wait max to " .. sendWaitMax[0] .. "ms")
                        end
                    end
                end

                imgui.SetCursorPos(imgui.ImVec2(sliderX, 375))
                imgui.PushItemWidth(sliderWidth)
                local changed, value = imgui.SliderInt("##sendWaitMax", sendWaitMax, sendWaitMin[0], 2000, u8"%d ms")
                imgui.PopItemWidth()
                if changed then
                    SaveCfg()
                    addActionToHistory("SETTINGS", "Changed send wait max to " .. sendWaitMax[0] .. "ms")
                end
            end

            if mode[0] == 2 then
                local inputWaitMinText = u8"МИН. ЗАДЕРЖКА ВВОДА: " .. inputWaitMin[0] .. "ms"
                local inputWaitMinWidth = imgui.CalcTextSize(inputWaitMinText).x
                local inputWaitMinX = (windowWidth - inputWaitMinWidth) * 0.5
                imgui.SetCursorPos(imgui.ImVec2(inputWaitMinX, 295))
                imgui.Text(inputWaitMinText)
                if imgui.IsItemHovered() then
                    local wheel = imgui.GetIO().MouseWheel
                    if wheel ~= 0 then
                        if wheel > 0 then
                            inputWaitMin[0] = math.max(0, inputWaitMin[0] + 5)
                            if inputWaitMin[0] > inputWaitMax[0] then
                                inputWaitMax[0] = inputWaitMin[0]
                            end
                            SaveCfg()
                            addActionToHistory("SETTINGS", "Changed input wait min to " .. inputWaitMin[0] .. "ms")
                        else
                            inputWaitMin[0] = math.max(0, inputWaitMin[0] - 5)
                            SaveCfg()
                            addActionToHistory("SETTINGS", "Changed input wait min to " .. inputWaitMin[0] .. "ms")
                        end
                    end
                end

                imgui.SetCursorPos(imgui.ImVec2(sliderX, 320))
                imgui.PushItemWidth(sliderWidth)
                local changed, value = imgui.SliderInt("##inputWaitMin", inputWaitMin, 0, 250, u8"%d ms")
                imgui.PopItemWidth()
                if changed then
                    if inputWaitMin[0] > inputWaitMax[0] then
                        inputWaitMax[0] = inputWaitMin[0]
                    end
                    SaveCfg()
                    addActionToHistory("SETTINGS", "Changed input wait min to " .. inputWaitMin[0] .. "ms")
                end

                local inputWaitMaxText = u8"МАКС. ЗАДЕРЖКА ВВОДА: " .. inputWaitMax[0] .. "ms"
                local inputWaitMaxWidth = imgui.CalcTextSize(inputWaitMaxText).x
                local inputWaitMaxX = (windowWidth - inputWaitMaxWidth) * 0.5
                imgui.SetCursorPos(imgui.ImVec2(inputWaitMaxX, 350))
                imgui.Text(inputWaitMaxText)
                if imgui.IsItemHovered() then
                    local wheel = imgui.GetIO().MouseWheel
                    if wheel ~= 0 then
                        if wheel > 0 then
                            inputWaitMax[0] = math.max(inputWaitMin[0], inputWaitMax[0] + 5)
                            SaveCfg()
                            addActionToHistory("SETTINGS", "Changed input wait max to " .. inputWaitMax[0] .. "ms")
                        else
                            inputWaitMax[0] = math.max(inputWaitMin[0], inputWaitMax[0] - 5)
                            SaveCfg()
                            addActionToHistory("SETTINGS", "Changed input wait max to " .. inputWaitMax[0] .. "ms")
                        end
                    end
                end

                imgui.SetCursorPos(imgui.ImVec2(sliderX, 375))
                imgui.PushItemWidth(sliderWidth)
                local changed, value = imgui.SliderInt("##inputWaitMax", inputWaitMax, inputWaitMin[0], 500, u8"%d ms")
                imgui.PopItemWidth()
                if changed then
                    SaveCfg()
                    addActionToHistory("SETTINGS", "Changed input wait max to " .. inputWaitMax[0] .. "ms")
                end

                local autoAnswerText = u8"ОТПРАВЛЯТЬ ОТВЕТ ПОСЛЕ ВВОДА"
                local autoAnswerWidth = imgui.CalcTextSize(autoAnswerText).x
                local autoAnswerX = (windowWidth - autoAnswerWidth) * 0.5
                imgui.SetCursorPos(imgui.ImVec2(autoAnswerX, 405))
                imgui.Text(autoAnswerText)

                local checkboxWidth = 20
                local checkboxX = (windowWidth - checkboxWidth) * 0.5
                imgui.SetCursorPos(imgui.ImVec2(checkboxX, 425))
                if imgui.Checkbox("##autoAnswerNumbers", autoAnswerNumbers) then
                    SaveCfg()
                    addActionToHistory("SETTINGS", "Changed auto answer numbers to " .. (autoAnswerNumbers[0] and "ON" or "OFF"))
                end
            end

            if mode[0] == 3 then
                local autoAnswerText = u8"ОТПРАВЛЯТЬ ОТВЕТ ПОСЛЕ ВВОДА 6-Й ЦИФРЫ"
                local autoAnswerWidth = imgui.CalcTextSize(autoAnswerText).x
                local autoAnswerX = (windowWidth - autoAnswerWidth) * 0.5
                imgui.SetCursorPos(imgui.ImVec2(autoAnswerX, 295))
                imgui.Text(autoAnswerText)

                local checkboxWidth = 20
                local checkboxX = (windowWidth - checkboxWidth) * 0.5
                imgui.SetCursorPos(imgui.ImVec2(checkboxX, 315))
                if imgui.Checkbox("##autoAnswerKeySpoof", autoAnswerKeySpoof) then
                    SaveCfg()
                    addActionToHistory("SETTINGS", "Changed auto answer key spoof to " .. (autoAnswerKeySpoof[0] and "ON" or "OFF"))
                end
            end

            local warn = false

            if mode[0] == 0 then
                warn = true
            elseif mode[0] == 1 then
                if sendWaitMin[0] < 500 then
                    warn = true
                end
            elseif mode[0] == 2 then
                if inputWaitMin[0] * 5 < 500 then
                    warn = true
                end
            end

            if warn then
                local warnText = u8"Слишком быстро!"
                imgui.SetCursorPos(imgui.ImVec2((windowWidth - imgui.CalcTextSize(warnText).x) * 0.5, windowHeight - imgui.CalcTextSize(vers).y - 30))
                imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(1.0, 0.0, 0.0, 1.0))
                imgui.Text(warnText)
                if imgui.IsItemHovered() then
                    imgui.BeginTooltip()
                    imgui.Text(u8"С 12.09 сервер выводит ошибку если вы ввели капчу меньше чем за 500мс")
                    imgui.EndTooltip()
                end
                imgui.PopStyleColor()
            end

            local vers = "v" .. thisScript().version
            local versSize = imgui.CalcTextSize(vers)

            imgui.SetCursorPos(imgui.ImVec2((windowWidth - versSize.x) * 0.5, windowHeight - versSize.y - 10))
            imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(1.0, 1.0, 1.0, 0.25))
            imgui.Text(vers)
            imgui.PopStyleColor()

            imgui.PopFont()

            imgui.End()
        end
    end
)

function onSendPacket(id, bs, priority, reliability, orderingChannel) 
    if id == 220 then
        local id = raknetBitStreamReadInt8(bs)
        local packettype = raknetBitStreamReadInt8(bs)
        local strlen = raknetBitStreamReadInt16(bs)
        local str = raknetBitStreamReadString(bs, strlen)
        if packettype ~= 0 and packettype ~= 1 and #str > 2 then
            if str:find("mountain%.testDrive%.selectVehicle|0") then
                legitcef = true
            end
        end
    end
end

function sampev.onSendDialogResponse(dialogId, button, listboxId, input)
    if dialogId == 25242 then
        legitdialog = true
    end
end

function sampev.onShowDialog(dialogId, style, title, button1, button2, text)
    if floodState and title:find("Покупка видеокарты") then
        textdraw_data = {}
        captcha = ""
        entered = false
        sampSendDialogResponse(dialogId, 1, 0, "")
        dialogCount = dialogCount + 1

        local currentTime = os.clock()
        table.insert(dialogTimes, currentTime)

        if #dialogTimes > maxDialogTimes then
            table.remove(dialogTimes, 1)
        end

        if not legitcef then
            return false
        end
        legitcef = false
    end
    if captchaState and title:find('Проверка на робота') then
        captchaDialogId = dialogId
        entered = false
        floodState = false
        lastInput = ""
        addActionToHistory("CAPTCHA", "Received captcha")
        lua_thread.create(function ()
            wait(0)
            local res, code = predict(textdraw_data)
            if res then
                addActionToHistory("CAPTCHA", "Solved captcha: " .. code)
                captcha = code
                if mode[0] == 0 then
                    sampSendDialogResponse(dialogId, 1, 65535, code)
                    sampSetCurrentDialogEditboxText(code)
                    sampCloseCurrentDialogWithButton(1)
                    addActionToHistory("CAPTCHA", "Send answer: " .. code)
                    entered = true
                elseif mode[0] == 1 then
                    wait(math.random(sendWaitMin[0], sendWaitMax[0]))
                    sampSetCurrentDialogEditboxText(code)
                    sampCloseCurrentDialogWithButton(1)
                    addActionToHistory("CAPTCHA", "Send answer: " .. code)
                    entered = true
                elseif mode[0] == 2 then
                    for i = 1, #code do
                        wait(math.random(inputWaitMin[0], inputWaitMax[0]))
                        inputWaitMin[0] = math.random(inputWaitMin[0], inputWaitMax[0])
                        sampSetCurrentDialogEditboxText(code:sub(1, i))
                    end
                    if autoAnswerNumbers[0] then
                        wait(math.random(inputWaitMin[0], inputWaitMax[0]))
                        sampCloseCurrentDialogWithButton(1)
                        addActionToHistory("CAPTCHA", "Send answer: " .. code)
                        entered = true
                    end
                end
            else
                addActionToHistory("CAPTCHA", "Failed to solve captcha: " .. code)
            end
            textdraw_data = {}
        end)
        if mode[0] == 0 then
            return false
        end
    end
end

function sampev.onShowTextDraw(textdrawId, data)
    if captchaState then
        local textdrawData = {
            textdrawId = textdrawId,
            time = os.date("%H:%M:%S"),
            flags = data.flags,
            letterWidth = data.letterWidth,
            letterHeight = data.letterHeight,
            letterColor = data.letterColor,
            lineWidth = data.lineWidth,
            lineHeight = data.lineHeight,
            boxColor = data.boxColor,
            shadow = data.shadow,
            outline = data.outline,
            backgroundColor = data.backgroundColor,
            style = data.style,
            selectable = data.selectable,
            position = {data.position.x, data.position.y},
            modelId = data.modelId,
            rotation = {data.rotation.x, data.rotation.y, data.rotation.z},
            zoom = data.zoom,
            color = data.color,
            text = data.text
        }
        table.insert(textdraw_data, textdrawData)
    end
end

function sampev.onServerMessage(color, text)
    if text:find("^%[Информация%] {......}Вы купили обычную видеокарту%.") then
        addActionToHistory("DIALOG", "Purchased videocard")
        captchaState = false
        floodState = false
        captcha = ""
    end
    if text:find("%[Ошибка%] {......}Сейчас в магазине нет обычных видеокарт, ожидайте нового завоза%.") then
        if deleteFlood[0] then
            if not legitdialog then
                return false
            else
                legitdialog = false
            end
        end
    end
end

function send_cef(str)
    local bs = raknetNewBitStream()
    raknetBitStreamWriteInt8(bs, 220)
    raknetBitStreamWriteInt8(bs, 18)
    raknetBitStreamWriteInt16(bs, #str)
    raknetBitStreamWriteString(bs, str)
    raknetBitStreamWriteInt32(bs, 0)
    raknetSendBitStream(bs)
    raknetDeleteBitStream(bs)
end

function imgui.TextColoredRGB(text, func)
    local style = imgui.GetStyle()
    local colors = style.Colors
    local ImVec4 = imgui.ImVec4
    local explode_argb = function(argb)
        local a = bit.band(bit.rshift(argb, 24), 0xFF)
        local r = bit.band(bit.rshift(argb, 16), 0xFF)
        local g = bit.band(bit.rshift(argb, 8), 0xFF)
        local b = bit.band(argb, 0xFF)
        return a, r, g, b
    end
    local getcolor = function(color)
        if color:sub(1, 6):upper() == 'SSSSSS' then
            local r, g, b = colors[1].x, colors[1].y, colors[1].z
            local a = tonumber(color:sub(7, 8), 16) or colors[1].w * 255
            return ImVec4(r, g, b, a / 255)
        end
        local color = type(color) == 'string' and tonumber(color, 16) or color
        if type(color) ~= 'number' then return end
        local r, g, b, a = explode_argb(color)
        return imgui.ImVec4(r/255, g/255, b/255, a/255)
    end
    
    local anyItemHovered = false
    local render_text = function(text_)
        for w in text_:gmatch('[^\r\n]+') do
            local text, colors_, m = {}, {}, 1
            w = w:gsub('{(......)}', '{%1FF}')
            while w:find('{........}') do
                local n, k = w:find('{........}')
                local color = getcolor(w:sub(n + 1, k - 1))
                if color then
                    text[#text], text[#text + 1] = w:sub(m, n - 1), w:sub(k + 1, #w)
                    colors_[#colors_ + 1] = color
                    m = n
                end
                w = w:sub(1, n - 1) .. w:sub(k + 1, #w)
            end
            if text[0] then
                for i = 0, #text do
                    imgui.TextColored(colors_[i] or colors[1], u8(text[i]))
                    if imgui.IsItemHovered() then
                        anyItemHovered = true
                    end
                    if func and type(func) == "function" then
                        if imgui.IsItemClicked() then
                            func()
                        end
                    end
                    imgui.SameLine(nil, 0)
                end
                imgui.NewLine()
            else 
                imgui.Text(u8(w))
                if imgui.IsItemHovered() then
                    anyItemHovered = true
                end
            end
        end
    end
    render_text(text)
    return anyItemHovered
end

function SaveCfg()
    ini.main.floodWait = floodWait[0]
    ini.main.sendWaitMin = sendWaitMin[0]
    ini.main.sendWaitMax = sendWaitMax[0]
    ini.main.inputWaitMin = inputWaitMin[0]
    ini.main.inputWaitMax = inputWaitMax[0]
    ini.main.autoAnswerNumbers = autoAnswerNumbers[0]
    ini.main.autoAnswerKeySpoof = autoAnswerKeySpoof[0]
    ini.main.mode = mode[0]
    ini.main.deleteFlood = deleteFlood[0]
    inicfg.save(ini, directIni)
end

function msg(...)
    sampAddChatMessage("| {ffffff}" .. ..., 0x8FFF5F)
end