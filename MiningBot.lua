require "lib.moonloader"
local hook = require 'samp.events'
local inicfg = require "inicfg"
local imgui = require 'mimgui'
local encoding = require 'encoding'
encoding.default = 'CP1251'
local u8 = encoding.UTF8
local new = imgui.new
local faicons = require('fAwesome6')

local SCRIPT_VERSION = "1.0.0"

local CONFIG = {
    DIALOG_IDS = {
        MAIN = 269,
        CARD = 270,
        CONFIRM = 271,
        FILL_TYPE = 272,
        FLASH = 25182,
        HOUSE = 7238
    },
    SETTINGS = {
        MAX_FILL = 49,
        ACTION_DELAY = 750,
        ALT_SPAM_INTERVAL = 500,
        MAX_ALT_ATTEMPTS = 30
    }
}

function loadConfig()
    local defaultConfig = {
        settings = {
            MAX_FILL = 49,
            ACTION_DELAY = 750,
            ALT_SPAM_INTERVAL = 500,
            MAX_ALT_ATTEMPTS = 30
        },
        dialogs = {
            MAIN = 269,
            CARD = 270,
            CONFIRM = 271,
            FILL_TYPE = 272,
            FLASH = 25182,
            HOUSE = 7238
        }
    }
    
    local config = inicfg.load(defaultConfig, "MiningMaster.ini")
    
    if config.settings then
        CONFIG.SETTINGS.MAX_FILL = config.settings.MAX_FILL or CONFIG.SETTINGS.MAX_FILL
        CONFIG.SETTINGS.ACTION_DELAY = config.settings.ACTION_DELAY or CONFIG.SETTINGS.ACTION_DELAY
        CONFIG.SETTINGS.ALT_SPAM_INTERVAL = config.settings.ALT_SPAM_INTERVAL or CONFIG.SETTINGS.ALT_SPAM_INTERVAL
        CONFIG.SETTINGS.MAX_ALT_ATTEMPTS = config.settings.MAX_ALT_ATTEMPTS or CONFIG.SETTINGS.MAX_ALT_ATTEMPTS
    end
    
    if config.dialogs then
        CONFIG.DIALOG_IDS.MAIN = config.dialogs.MAIN or CONFIG.DIALOG_IDS.MAIN
        CONFIG.DIALOG_IDS.CARD = config.dialogs.CARD or CONFIG.DIALOG_IDS.CARD
        CONFIG.DIALOG_IDS.CONFIRM = config.dialogs.CONFIRM or CONFIG.DIALOG_IDS.CONFIRM
        CONFIG.DIALOG_IDS.FILL_TYPE = config.dialogs.FILL_TYPE or CONFIG.DIALOG_IDS.FILL_TYPE
        CONFIG.DIALOG_IDS.FLASH = config.dialogs.FLASH or CONFIG.DIALOG_IDS.FLASH
        CONFIG.DIALOG_IDS.HOUSE = config.dialogs.HOUSE or CONFIG.DIALOG_IDS.HOUSE
    end
    
    return config
end

function saveConfig()
    local configToSave = {
        settings = {
            MAX_FILL = CONFIG.SETTINGS.MAX_FILL,
            ACTION_DELAY = CONFIG.SETTINGS.ACTION_DELAY,
            ALT_SPAM_INTERVAL = CONFIG.SETTINGS.ALT_SPAM_INTERVAL,
            MAX_ALT_ATTEMPTS = CONFIG.SETTINGS.MAX_ALT_ATTEMPTS
        },
        dialogs = {
            MAIN = CONFIG.DIALOG_IDS.MAIN,
            CARD = CONFIG.DIALOG_IDS.CARD,
            CONFIRM = CONFIG.DIALOG_IDS.CONFIRM,
            FILL_TYPE = CONFIG.DIALOG_IDS.FILL_TYPE,
            FLASH = CONFIG.DIALOG_IDS.FLASH,
            HOUSE = CONFIG.DIALOG_IDS.HOUSE
        }
    }
    
    return inicfg.save(configToSave, "MiningMaster.ini")
end

local loadedConfig = loadConfig()

local AppState = {
    windowVisible = new.bool(false),
    settingsVisible = new.bool(false),
    version = SCRIPT_VERSION,
    isActive = true
}

local MiningState = {
    collectBTC = 0,
    startAllCards = 0,
    fillAllCoolant = 0,
    initialCardCount = 0,
    useFullFill = false,
    processedCards = {},
    currentProcessingCard = nil
}

local CardData = {
    statusList = {},
    btcList = {},
    fillList = {},
    nextStatusIndex = nil,
    nextBTCIndex = nil,
    nextFillIndex = nil
}

local System = {
    altSpamActive = false,
    altSpamThread = nil,
    fillActionPressed = false,
    fillTypePressed = false,
    selectedHouse = 0
}

local Settings = {
    maxFill = new.int(CONFIG.SETTINGS.MAX_FILL),
    actionDelay = new.int(CONFIG.SETTINGS.ACTION_DELAY),
    altSpamInterval = new.int(CONFIG.SETTINGS.ALT_SPAM_INTERVAL),
    maxAltAttempts = new.int(CONFIG.SETTINGS.MAX_ALT_ATTEMPTS)
}

local InputSystem = {
    keys = {
        [1024] = {structElement = 4, size = 2}
    }
}

function sendKey(keyCode)
    local _, playerId = sampGetPlayerIdByCharHandle(PLAYER_PED)
    local memory, keyData = allocateMemory(68), InputSystem.keys[keyCode]

    if keyData then
        sampStorePlayerOnfootData(playerId, memory)
        setStructElement(memory, keyData.structElement, keyData.size, keyCode, false)
        sampSendOnfootData(memory)
        setStructElement(memory, keyData.structElement, keyData.size, 0, false)
        sampSendOnfootData(memory)
    end

    freeMemory(memory)
end

function sendAltKey()
    sendKey(1024)
end

function startAltSpam()
    if System.altSpamActive then return end
    
    System.altSpamActive = true
    System.altSpamThread = lua_thread.create(function()
        local attemptCount = 0
        
        while System.altSpamActive and attemptCount < Settings.maxAltAttempts[0] and MiningState.collectBTC == 1 do
            sendAltKey()
            attemptCount = attemptCount + 1
            wait(Settings.altSpamInterval[0])
            
            if attemptCount >= Settings.maxAltAttempts[0] then
                sampAddChatMessage('[MiningMaster] {FFFFFF}Превышено время ожидания диалога.', 0xFF6060)
                MiningState.collectBTC = 0
                MiningState.initialCardCount = 0
                MiningState.processedCards = {}
                System.altSpamActive = false
            end
        end
        
        System.altSpamActive = false
    end)
end

function stopAltSpam()
    System.altSpamActive = false
    if System.altSpamThread then
        System.altSpamThread:terminate()
        System.altSpamThread = nil
    end
end

function stopAllOperations()
    MiningState.collectBTC = 0
    MiningState.startAllCards = 0
    MiningState.fillAllCoolant = 0
    MiningState.initialCardCount = 0
    MiningState.processedCards = {}
    MiningState.currentProcessingCard = nil
    stopAltSpam()
end

function applySettings()
    CONFIG.SETTINGS.MAX_FILL = Settings.maxFill[0]
    CONFIG.SETTINGS.ACTION_DELAY = Settings.actionDelay[0]
    CONFIG.SETTINGS.ALT_SPAM_INTERVAL = Settings.altSpamInterval[0]
    CONFIG.SETTINGS.MAX_ALT_ATTEMPTS = Settings.maxAltAttempts[0]
    
    if saveConfig() then
        sampAddChatMessage('[MiningMaster] {FFFFFF}Настройки успешно применены и сохранены!', 0x1560FF)
    else
        sampAddChatMessage('[MiningMaster] {FFFFFF}Ошибка сохранения настроек!', 0xFF6060)
    end
end

function applyBlueStyle()
    local style = imgui.GetStyle()
    local colors = style.Colors
    
    style.WindowRounding = 6
    style.ChildRounding = 4
    style.FrameRounding = 4
    style.PopupRounding = 4
    style.ScrollbarRounding = 4
    style.GrabRounding = 4
    style.TabRounding = 4
    
    style.WindowBorderSize = 1.2
    style.FrameBorderSize = 1.0
    style.ScrollbarSize = 12
    
    style.WindowPadding = imgui.ImVec2(12, 12)
    style.FramePadding = imgui.ImVec2(10, 6)
    style.ItemSpacing = imgui.ImVec2(8, 6)
    style.ItemInnerSpacing = imgui.ImVec2(6, 4)
    
    colors[imgui.Col.Text] = imgui.ImVec4(1.00, 1.00, 1.00, 0.95)
    colors[imgui.Col.TextDisabled] = imgui.ImVec4(0.50, 0.50, 0.50, 1.00)
    colors[imgui.Col.WindowBg] = imgui.ImVec4(0.08, 0.09, 0.12, 0.98)
    colors[imgui.Col.ChildBg] = imgui.ImVec4(0.10, 0.11, 0.14, 0.95)
    colors[imgui.Col.PopupBg] = imgui.ImVec4(0.11, 0.12, 0.15, 0.99)
    
    colors[imgui.Col.Border] = imgui.ImVec4(0.20, 0.55, 0.85, 0.70)
    colors[imgui.Col.BorderShadow] = imgui.ImVec4(0.00, 0.00, 0.00, 0.00)
    
    colors[imgui.Col.FrameBg] = imgui.ImVec4(0.15, 0.16, 0.20, 1.00)
    colors[imgui.Col.FrameBgHovered] = imgui.ImVec4(0.20, 0.21, 0.25, 1.00)
    colors[imgui.Col.FrameBgActive] = imgui.ImVec4(0.25, 0.26, 0.30, 1.00)
    
    colors[imgui.Col.TitleBg] = imgui.ImVec4(0.10, 0.11, 0.14, 1.00)
    colors[imgui.Col.TitleBgActive] = imgui.ImVec4(0.15, 0.40, 0.75, 1.00)
    colors[imgui.Col.TitleBgCollapsed] = imgui.ImVec4(0.08, 0.09, 0.12, 1.00)
    
    colors[imgui.Col.CheckMark] = imgui.ImVec4(0.15, 0.55, 0.95, 1.00)
    colors[imgui.Col.SliderGrab] = imgui.ImVec4(0.15, 0.55, 0.95, 1.00)
    colors[imgui.Col.SliderGrabActive] = imgui.ImVec4(0.20, 0.60, 1.00, 1.00)
    
    colors[imgui.Col.Button] = imgui.ImVec4(0.15, 0.40, 0.75, 0.80)
    colors[imgui.Col.ButtonHovered] = imgui.ImVec4(0.20, 0.50, 0.85, 1.00)
    colors[imgui.Col.ButtonActive] = imgui.ImVec4(0.25, 0.60, 0.95, 1.00)
    
    colors[imgui.Col.Header] = imgui.ImVec4(0.15, 0.40, 0.75, 0.40)
    colors[imgui.Col.HeaderHovered] = imgui.ImVec4(0.15, 0.40, 0.75, 0.80)
    colors[imgui.Col.HeaderActive] = imgui.ImVec4(0.15, 0.40, 0.75, 1.00)
    
    colors[imgui.Col.Separator] = imgui.ImVec4(0.20, 0.55, 0.85, 0.60)
    colors[imgui.Col.SeparatorHovered] = imgui.ImVec4(0.20, 0.55, 0.85, 0.78)
    colors[imgui.Col.SeparatorActive] = imgui.ImVec4(0.20, 0.55, 0.85, 1.00)
    
    colors[imgui.Col.Tab] = imgui.ImVec4(0.12, 0.13, 0.16, 1.00)
    colors[imgui.Col.TabHovered] = imgui.ImVec4(0.15, 0.40, 0.75, 0.80)
    colors[imgui.Col.TabActive] = imgui.ImVec4(0.15, 0.40, 0.75, 0.90)
    
    colors[imgui.Col.PlotLines] = imgui.ImVec4(0.15, 0.55, 0.95, 1.00)
    colors[imgui.Col.PlotLinesHovered] = imgui.ImVec4(0.20, 0.60, 1.00, 1.00)
    colors[imgui.Col.PlotHistogram] = imgui.ImVec4(0.15, 0.55, 0.95, 1.00)
    colors[imgui.Col.PlotHistogramHovered] = imgui.ImVec4(0.20, 0.60, 1.00, 1.00)
    
    colors[imgui.Col.TextSelectedBg] = imgui.ImVec4(0.15, 0.55, 0.95, 0.35)
end

function drawSettingsWindow()
    if AppState.settingsVisible[0] then
        imgui.SetNextWindowSize(imgui.ImVec2(400, 450), imgui.Cond.FirstUseEver)
        
        local screenWidth, screenHeight = getScreenResolution()
        local windowWidth, windowHeight = 400, 450
        local windowX = (screenWidth - windowWidth) / 2
        local windowY = (screenHeight - windowHeight) / 2
        imgui.SetNextWindowPos(imgui.ImVec2(windowX, windowY), imgui.Cond.FirstUseEver)
        
        if imgui.Begin(u8'Настройки MiningMaster', AppState.settingsVisible, imgui.WindowFlags.NoResize) then
            local headerWidth = imgui.GetContentRegionAvail().x
            local textWidth = imgui.CalcTextSize(u8'Настройки системы').x
            local iconWidth = imgui.CalcTextSize(faicons('sliders')).x
            local totalWidth = textWidth + iconWidth + 10
            
            imgui.SetCursorPosX((headerWidth - totalWidth) / 2)
            imgui.Text(faicons('sliders'))
            imgui.SameLine()
            imgui.Text(u8' Настройки системы')
            
            imgui.Separator()
            imgui.Spacing()
            
            imgui.Text(u8'Задержка действий (мс):')
            imgui.PushItemWidth(-1)
            imgui.SliderInt('##delay', Settings.actionDelay, 100, 5000, u8('%d мс'))
            imgui.PopItemWidth()
            imgui.TextDisabled(u8'Рекомендуется: 500-1000 мс')
            
            imgui.Spacing()
            imgui.Separator()
            imgui.Spacing()
            
            imgui.Text(u8'Лимит заливки охладителя (%):')
            imgui.PushItemWidth(-1)
            imgui.SliderInt('##fill', Settings.maxFill, 1, 99, u8('%d%%'))
            imgui.PopItemWidth()
            imgui.TextDisabled(u8'Заливка не будет выполняться выше этого значения')
            
            imgui.Spacing()
            imgui.Separator()
            imgui.Spacing()
            
            imgui.Text(u8'Интервал нажатия ALT (мс):')
            imgui.PushItemWidth(-1)
            imgui.SliderInt('##alt', Settings.altSpamInterval, 100, 2000, u8('%d мс'))
            imgui.PopItemWidth()
            
            imgui.Spacing()
            
            imgui.Text(u8'Макс. попыток ALT:')
            imgui.PushItemWidth(-1)
            imgui.SliderInt('##attempts', Settings.maxAltAttempts, 5, 50, u8('%d раз'))
            imgui.PopItemWidth()
            
            imgui.Spacing()
            imgui.Separator()
            imgui.Spacing()
            
            if imgui.Button(faicons('check') .. u8' Применить настройки', imgui.ImVec2(-1, 35)) then
                applySettings()
            end
            
            imgui.Spacing()
            
            if imgui.Button(faicons('rotate') .. u8' Сбросить настройки', imgui.ImVec2(-1, 35)) then
                Settings.maxFill[0] = 49
                Settings.actionDelay[0] = 750
                Settings.altSpamInterval[0] = 500
                Settings.maxAltAttempts[0] = 30
                applySettings()
            end
            
            imgui.Spacing()
            
            if imgui.Button(faicons('xmark') .. u8' Закрыть', imgui.ImVec2(-1, 30)) then
                AppState.settingsVisible[0] = false
            end
            
            imgui.Spacing()
            imgui.Separator()
            imgui.Spacing()
            imgui.TextDisabled(u8'MiningMaster v' .. AppState.version)
        end
        imgui.End()
    end
end

imgui.OnFrame(function() return AppState.windowVisible[0] or AppState.settingsVisible[0] end, function()
    applyBlueStyle()
    
    if AppState.windowVisible[0] then
        local screenWidth, screenHeight = getScreenResolution()
        local windowWidth, windowHeight = 360, screenHeight
        local windowX, windowY = screenWidth - windowWidth, 0
        
        imgui.SetNextWindowPos(imgui.ImVec2(windowX, windowY), imgui.Cond.Always)
        imgui.SetNextWindowSize(imgui.ImVec2(windowWidth, windowHeight), imgui.Cond.Always)
        
        if imgui.Begin(u8'MiningMaster', AppState.windowVisible, imgui.WindowFlags.NoResize + imgui.WindowFlags.NoMove) then
            local contentWidth = imgui.GetContentRegionAvail().x
            
            imgui.AlignTextToFramePadding()
            imgui.Text(faicons('robot') .. u8' Автоматизация майнинга')
            imgui.SameLine(contentWidth - 30)
            
            local buttonSize = imgui.ImVec2(30, 30)
            if imgui.Button(faicons('gear'), buttonSize) then
                AppState.settingsVisible[0] = not AppState.settingsVisible[0]
            end
            
            imgui.Separator()
            imgui.Spacing()
            
            if imgui.Button(faicons('coins') .. u8' Забрать всю прибыль', imgui.ImVec2(contentWidth, 42)) then
                MiningState.collectBTC = 1
                MiningState.initialCardCount = #CardData.btcList
                MiningState.processedCards = {}
                if CardData.nextBTCIndex ~= nil then
                    sampSendDialogResponse(CONFIG.DIALOG_IDS.MAIN, 1, CardData.nextBTCIndex, nil)
                    MiningState.currentProcessingCard = CardData.nextBTCIndex
                    sampAddChatMessage(('[MiningMaster] {FFFFFF}Начат сбор прибыли... Карт для обработки: ' .. MiningState.initialCardCount), 0x1560FF)
                else
                    sampAddChatMessage('[MiningMaster] {FFFFFF}Нет доступных карт для сбора.', 0x1560FF)
                    MiningState.collectBTC = 0
                end
            end
            
            if imgui.Button(faicons('play') .. u8' Запустить все видеокарты', imgui.ImVec2(contentWidth, 42)) then
                MiningState.startAllCards = 1
                if CardData.nextStatusIndex ~= nil then
                    sampSendDialogResponse(CONFIG.DIALOG_IDS.MAIN, 1, CardData.nextStatusIndex, nil)
                    sampAddChatMessage('[MiningMaster] {FFFFFF}Запуск видеокарт...', 0x1560FF)
                else
                    sampAddChatMessage('[MiningMaster] {FFFFFF}Нет карт для запуска.', 0x1560FF)
                    MiningState.startAllCards = 0
                end
            end
            
            imgui.Spacing()
            imgui.Separator()
            imgui.Spacing()
            
            imgui.Text(faicons('snowflake') .. u8' Система охлаждения:')
            imgui.Spacing()
            
            if imgui.Button(faicons('droplet') .. u8' Залить 50%', imgui.ImVec2(contentWidth, 36)) then
                MiningState.fillAllCoolant = 1
                MiningState.useFullFill = false
                if CardData.nextFillIndex ~= nil then
                    sampSendDialogResponse(CONFIG.DIALOG_IDS.MAIN, 1, CardData.nextFillIndex, nil)
                    sampAddChatMessage('[MiningMaster] {FFFFFF}Начата заливка охладителя (50%)...', 0x1560FF)
                else
                    sampAddChatMessage('[MiningMaster] {FFFFFF}Нет карт для заливки.', 0x1560FF)
                    MiningState.fillAllCoolant = 0
                end
            end
            
            if imgui.Button(faicons('droplet') .. u8' Залить 100%', imgui.ImVec2(contentWidth, 36)) then
                MiningState.fillAllCoolant = 1
                MiningState.useFullFill = true
                if CardData.nextFillIndex ~= nil then
                    sampSendDialogResponse(CONFIG.DIALOG_IDS.MAIN, 1, CardData.nextFillIndex, nil)
                    sampAddChatMessage('[MiningMaster] {FFFFFF}Начата заливка охладителя (100%)...', 0x1560FF)
                else
                    sampAddChatMessage('[MiningMaster] {FFFFFF}Нет карт для заливки.', 0x1560FF)
                    MiningState.fillAllCoolant = 0
                end
            end
            
            imgui.Spacing()
            imgui.Separator()
            imgui.Spacing()
            
            imgui.Text(faicons('microchip') .. u8' Статистика системы:')
            imgui.Text(u8' Видеокарт для сбора: ' .. tostring(#CardData.btcList))
            imgui.Text(u8' Видеокарт для запуска: ' .. tostring(#CardData.statusList))
            imgui.Text(u8' Видеокарт для заливки: ' .. tostring(#CardData.fillList))
            
            if MiningState.initialCardCount > 0 and MiningState.collectBTC == 1 then
                imgui.Spacing()
                imgui.Text(u8' Прогресс сбора:')
                local progressValue = (MiningState.initialCardCount - #CardData.btcList) / MiningState.initialCardCount
                imgui.ProgressBar(progressValue, imgui.ImVec2(contentWidth, 20), 
                    string.format(u8"Обработано: %d/%d", MiningState.initialCardCount - #CardData.btcList, MiningState.initialCardCount))
            end
            
            imgui.Spacing()
            imgui.Separator()
            imgui.Spacing()
            
            if imgui.Button(faicons('stop') .. u8' Остановить все операции', imgui.ImVec2(contentWidth, 32)) then
                stopAllOperations()
                sampAddChatMessage('[MiningMaster] {FFFFFF}Все операции остановлены.', 0x1560FF)
            end
            
            if imgui.Button(faicons('lock') .. u8' Закрыть панель', imgui.ImVec2(contentWidth, 32)) then
                AppState.windowVisible[0] = false
                stopAltSpam()
            end
            
            imgui.Spacing()
            imgui.TextDisabled(u8'MiningMaster v' .. AppState.version)
        end
        imgui.End()
    end
    
    drawSettingsWindow()
end)

imgui.OnInitialize(function()
    applyBlueStyle()
    imgui.GetIO().IniFilename = nil
    
    local config = imgui.ImFontConfig()
    config.MergeMode = true
    config.PixelSnapH = true
    local iconRanges = imgui.new.ImWchar[3](faicons.min_range, faicons.max_range, 0)
    imgui.GetIO().Fonts:AddFontFromMemoryCompressedBase85TTF(faicons.get_font_data_base85('solid'), 14, config, iconRanges)
end)

function hook.onShowDialog(dialogId, style, title, button1, button2, text)
    if not AppState.isActive then return end
    
    if dialogId == CONFIG.DIALOG_IDS.MAIN or dialogId == CONFIG.DIALOG_IDS.FLASH then
        AppState.windowVisible[0] = true
    end

    if dialogId == CONFIG.DIALOG_IDS.MAIN or dialogId == CONFIG.DIALOG_IDS.FLASH then
        local dialogLines = {}
        CardData.statusList = {}
        CardData.btcList = {}
        CardData.fillList = {}
        
        for line in text:gmatch("[^\n]+") do
            table.insert(dialogLines, line)
        end
        
        for index, line in ipairs(dialogLines) do
            if not line:find('Полка:') and not line:find('Состояние:') and not line:find('Свободна') then
                local isActive = line:find('%[BEF781%]') or line:find('Работает') and 1 or 0
                local cardLevel = tonumber(line:match('(%d+)%s+уровень'))
                local fillPercent = tonumber(line:match('(%d+%.?%d*)%%'))
                local btcAmount = tonumber(line:match('([%d%.]+)%s+BTC'))
                
                if cardLevel and fillPercent and btcAmount then
                    local cardIndex = index - 2
                    if cardIndex >= 0 then
                        if isActive == 0 then
                            table.insert(CardData.statusList, cardIndex)
                        end
                        if btcAmount >= 1 then
                            table.insert(CardData.btcList, cardIndex)
                        end
                        if fillPercent < Settings.maxFill[0] then
                            table.insert(CardData.fillList, cardIndex)
                        end
                    end
                end
            end
        end
        
        CardData.nextStatusIndex = CardData.statusList[1]
        CardData.nextBTCIndex = CardData.btcList[1]
        CardData.nextFillIndex = CardData.fillList[1]
        
        if MiningState.collectBTC == 1 then
            if #CardData.btcList > 0 then
                local nextCardIndex = nil
                for i, cardIndex in ipairs(CardData.btcList) do
                    if not MiningState.processedCards[cardIndex] then
                        nextCardIndex = cardIndex
                        break
                    end
                end
                
                if nextCardIndex then
                    MiningState.processedCards[nextCardIndex] = true
                    MiningState.currentProcessingCard = nextCardIndex
                    
                    for i, cardIndex in ipairs(CardData.btcList) do
                        if cardIndex == nextCardIndex then
                            table.remove(CardData.btcList, i)
                            break
                        end
                    end
                    
                    CardData.nextBTCIndex = CardData.btcList[1]
                    sampSendDialogResponse(dialogId, 1, nextCardIndex, nil)
                    sampAddChatMessage(('[MiningMaster] {FFFFFF}Сбор прибыли... Осталось карт: ' .. #CardData.btcList), 0x1560FF)
                else
                    sampAddChatMessage('[MiningMaster] {FFFFFF}Сбор прибыли завершен!', 0x1560FF)
                    stopAllOperations()
                end
            else
                sampAddChatMessage('[MiningMaster] {FFFFFF}Сбор прибыли завершен!', 0x1560FF)
                stopAllOperations()
            end
        end
        
        if MiningState.startAllCards == 1 then
            if #CardData.statusList > 0 then
                local currentCard = table.remove(CardData.statusList, 1)
                CardData.nextStatusIndex = CardData.statusList[1]
                sampSendDialogResponse(dialogId, 1, currentCard, nil)
                sampAddChatMessage(('[MiningMaster] {FFFFFF}Запуск видеокарт... Осталось: ' .. #CardData.statusList), 0x1560FF)
            else
                sampAddChatMessage('[MiningMaster] {FFFFFF}Запуск видеокарт завершен!', 0x1560FF)
                MiningState.startAllCards = 0
            end
        end
        
        if MiningState.fillAllCoolant == 1 then
            if #CardData.fillList > 0 then
                local currentCard = table.remove(CardData.fillList, 1)
                CardData.nextFillIndex = CardData.fillList[1]
                sampSendDialogResponse(dialogId, 1, currentCard, nil)
                sampAddChatMessage(('[MiningMaster] {FFFFFF}Заливка охладителя... Осталось: ' .. #CardData.fillList), 0x1560FF)
            else
                sampAddChatMessage('[MiningMaster] {FFFFFF}Заливка охладителя завершена!', 0x1560FF)
                MiningState.fillAllCoolant = 0
                System.fillActionPressed = false
                System.fillTypePressed = false
            end
        end
    end
    
    if dialogId == CONFIG.DIALOG_IDS.CARD then
        if MiningState.collectBTC == 1 then
            if text:find('Забрать прибыль') then
                local btcValue = tonumber(text:match('Забрать прибыль %((%d+).%d+ '))
                if btcValue and btcValue > 0 then
                    sampSendDialogResponse(dialogId, 1, 1, nil)
                else
                    lua_thread.create(function()
                        wait(Settings.actionDelay[0])
                        sampSendDialogResponse(dialogId, 0, 0, nil)
                        wait(Settings.actionDelay[0])
                        if MiningState.collectBTC == 1 then
                            sendAltKey()
                        end
                    end)
                end
            else
                sampSendDialogResponse(dialogId, 0, 0, nil)
                wait(Settings.actionDelay[0])
                if MiningState.collectBTC == 1 then
                    startAltSpam()
                end
            end
        end
        
        if MiningState.startAllCards == 1 then
            if text:find('Запустить видеокарту') then
                lua_thread.create(function()
                    wait(Settings.actionDelay[0])
                    sampSendDialogResponse(dialogId, 1, 0, nil)
                end)
            else
                sampSendDialogResponse(dialogId, 0, 0, nil)
            end
        end

        if MiningState.fillAllCoolant == 1 then
            if not System.fillActionPressed then
                sampSendDialogResponse(dialogId, 1, 2, nil)
                System.fillActionPressed = true
            else
                sampSendDialogResponse(dialogId, 0, 0, nil)
                System.fillActionPressed = false
            end
        end
    end
    
    if dialogId == CONFIG.DIALOG_IDS.CONFIRM then
        if MiningState.collectBTC == 1 then
            lua_thread.create(function()
                wait(Settings.actionDelay[0])
                sampSendDialogResponse(dialogId, 1, 1, nil)
                wait(Settings.actionDelay[0])
                if MiningState.collectBTC == 1 then
                    startAltSpam()
                end
            end)
        end
    end
    
    if dialogId == CONFIG.DIALOG_IDS.FILL_TYPE then
        if MiningState.fillAllCoolant == 1 then
            if not System.fillTypePressed then
                if MiningState.useFullFill then
                    lua_thread.create(function()
                        System.fillTypePressed = true
                        wait(Settings.actionDelay[0])
                        sampSendDialogResponse(dialogId, 1, 1, nil)
                        wait(Settings.actionDelay[0])
                        System.fillTypePressed = false
                    end)
                else
                    lua_thread.create(function()
                        System.fillTypePressed = true
                        wait(Settings.actionDelay[0])
                        sampSendDialogResponse(dialogId, 1, 0, nil)
                        wait(Settings.actionDelay[0])
                        System.fillTypePressed = false
                    end)
                end
            else
                sampSendDialogResponse(dialogId, 0, 1, nil)
            end
        end
    end
end

function hook.onHideDialog(dialogId)
    if dialogId == CONFIG.DIALOG_IDS.MAIN or dialogId == CONFIG.DIALOG_IDS.FLASH then
        AppState.windowVisible[0] = false
        if MiningState.collectBTC == 1 then
            stopAllOperations()
            sampAddChatMessage('[MiningMaster] {FFFFFF}Операции остановлены (диалог закрыт).', 0x1560FF)
        end
    end
end

function hook.onSendDialogResponse(dialogId, button, listIndex, input)
    if dialogId == CONFIG.DIALOG_IDS.HOUSE then
        for i = 0, 20 do
            if listIndex == i and button == 1 then
                System.selectedHouse = i
            end
        end
        if MiningState.startAllCards == 1 or MiningState.collectBTC == 1 then
            sampSendDialogResponse(dialogId, System.selectedHouse, 1, nil)
        end
    end
end

function main()
    while not isSampAvailable() do wait(0) end
    
    sampRegisterChatCommand("mmaster", function()
        AppState.windowVisible[0] = not AppState.windowVisible[0]
    end)
    
    sampAddChatMessage(('[MiningMaster v' .. AppState.version .. '] {FFFFFF}Система активирована. Используйте {1560FF}/mmaster {FFFFFF}для открытия панели.'), 0x1560FF)
    sampAddChatMessage(('[MiningMaster] {FFFFFF}Конфигурация загружена из MiningMaster.ini'), 0x1560FF)
    
    while true do
        wait(0)
        if AppState.windowVisible[0] and isKeyJustPressed(VK_ESCAPE) then
            AppState.windowVisible[0] = false
            stopAllOperations()
        end
    end
end