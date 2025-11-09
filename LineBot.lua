
local array = {}
local imgui = require 'mimgui'
local encoding = require 'encoding'
encoding.default = 'CP1251'
local u8 = encoding.UTF8
local new = imgui.new
local checkboxone = new.bool()
local checkboxone1 = new.bool()
local checkboxone2 = new.bool()
local WinState = new.bool()

local runnermodes = {
    BASIC = 0,
    SPRINT = 1,
    BHOP = 2,
    BHOP_SPRINT = 3
}


local RUNNER_DESTINATION_RADIUS = 1.5
local RUNNER_MODE = runnermodes.BHOP_SPRINT
local RUNNER_DONTJUMP_DIST = 10


local status = {
    isRunning = {label = "Бежит:", value = false},
    nearestObject = {label = "Ближ. объект:", value = 0.0},
    runMode = {label = "Режим бега:", value = RUNNER_MODE}}



imgui.OnFrame(function() return WinState[0] end, function(player)
    imgui.SetNextWindowPos(imgui.ImVec2(500,500), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
    imgui.SetNextWindowSize(imgui.ImVec2(150, 150), imgui.Cond.Always)
    imgui.Begin('LineBot by Baika', WinState, imgui.WindowFlags.NoResize + imgui.WindowFlags.NoCollapse)
    imgui.Checkbox(u8'Лён', checkboxone)
    imgui.Checkbox(u8'Хлопок', checkboxone1)
    imgui.Checkbox(u8'АвтоЕда', checkboxone2)
    imgui.End()
end)



function main()  
    while not isSampAvailable() do wait(100) end 
    sampRegisterChatCommand('line', function() WinState[0] = not WinState[0] end)
    while true do wait(0)   
    for i = 0, 2049 do  
        if sampIs3dTextDefined(i) then  
            local text, color, x, y, z, distance, ignoreWalls, playerId, vehicleId = sampGet3dTextInfoById(i)  
            local myX, myY, myZ = getCharCoordinates(PLAYER_PED)  
            local distance = getDistanceBetweenCoords3d(myX, myY, myZ, x, y, z)  
            if text:find("Лён %(%d+ из %d+%)")  and not text:find("Для новичков") and checkboxone[0] then  
                table.insert(array,{['position'] = {x, y, z}, ['distance'] = distance})  
            end  
            if text:find("Хлопок %(%d+ из %d+%)")  and not text:find("Для новичков") and checkboxone1[0] then  
                table.insert(array,{['position'] = {x, y, z}, ['distance'] = distance})  
            end  
            for i = 1,59 do 
                if i <10 then
            if text:find("Осталось " .. i .. " сек.") and text:find("Лён")  and not text:find("Для новичков") and checkboxone[0] then  
                table.insert(array,{['position'] = {x, y, z}, ['distance'] = distance})  
            end  
        end
        end
        for i = 1,59 do 
            if i < 10 then
        if text:find("Осталось " .. i .. " сек.") and text:find("Хлопок")  and not text:find("Для новичков") and checkboxone1[0] then  
            table.insert(array,{['position'] = {x, y, z}, ['distance'] = distance})  
        end  
    end
    end
        end  
    end  
    if array ~= 0  then  
        local result, position, dist = GetNearest3DText(array)  
        if position ~= nil then  
            local x, y, z = position[1],position[2],position[3]  
            local px, py, pz = getCharCoordinates(PLAYER_PED)  
            if getDistanceBetweenCoords3d(px, py, pz, x, y, z) > 3 then   
                runToPoint(x, y) 
             else  
                 array = {}  
                 setGameKeyState(21,255)  
                 wait(0)  
                 setGameKeyState(21,0)  
             end
            end
        end
    end
end



function onReceivePacket(id, bs)  
    if id == 220 then
        raknetBitStreamIgnoreBits(bs, 8)
        if (raknetBitStreamReadInt8(bs) == 17) then
            raknetBitStreamIgnoreBits(bs, 32)
            local str = raknetBitStreamReadString(bs, raknetBitStreamReadInt32(bs))
            if str:find('vue%.call') and str:find("progressBar/updateData") and  checkboxone1[0] then
                sendClick(("@24, pressKey"))
            elseif str:find('vue%.call') and str:find("progressBar/updateData") and  checkboxone[0] then
                sendClick(("@24, pressKey"))
            end
            if str:find("window.executeEvent%('cef.hud.updatePlayerFood'") then
                local foodValue = tonumber(str:match("%[(%d+%.%d+)%]"))
                if foodValue and foodValue < 45 then
                    sampSendChat("/eat")
                end
            end
        end
    end
    end


    function getCameraHeadingAngle(x, y)
        local cx, cy, _ = getActiveCameraCoordinates()
        return math.rad(getHeadingFromVector2d(x - cx, y - cy) - 90)
    end
    
    function holdSprint() setGameKeyState(16,-256) end
    function holdW() setGameKeyState(1, -255) end

    function runToPoint(tox, toy)
        stopRun = false
        local distance = getDistanceBetweenCoords2d(tox, toy, x, y)
        local timer = 0
        local canRotateCamera = false
    
        while distance > RUNNER_DESTINATION_RADIUS do
            status.isRunning.value = true
            if RUNNER_MODE == runnermodes.BHOP then
                holdW()
                timer = timer + 1
                
                if distance > RUNNER_DONTJUMP_DIST then
                    if timer > jumpInterval then
                        setGameKeyState(14, -256)
                        timer = 0
                    else
                        setGameKeyState(14, 0)
                    end
                end
            elseif RUNNER_MODE == runnermodes.BHOP_SPRINT then
                holdW()
                holdSprint()
                timer = timer + 1
                
                if distance > RUNNER_DONTJUMP_DIST then
                    holdSprint()
                end
            elseif RUNNER_MODE == runnermodes.SPRINT then
                holdW()
                holdSprint()
            end
            
            wait(1)
            
            x, y, z = getCharCoordinates(PLAYER_PED)
            distance = getDistanceBetweenCoords2d(tox, toy, x, y)
            angle = getHeadingFromVector2d(tox - x, toy - y)
    
     
            if not canRotateCamera then
                setCameraPositionUnfixed(xAngle, math.rad(angle - 90))
            end
    
            if stopRun then
                stopRun = false
                break
            end
        end
        
    
        canRotateCamera = true
        status.isRunning.value = false

    end

      function GetNearest3DText(rbl)  
        if #rbl >= 1 then  
            table.sort(rbl, function(a, b) return (a.distance < b.distance) end)  
            return true, rbl[1].position, rbl[1].distance  
        end  
        return false  
    end  

    
    function sendClick(str)
        local bs = raknetNewBitStream()
        raknetBitStreamWriteInt8(bs, 220) -- packet id
        raknetBitStreamWriteInt8(bs, 18) -- packet type
        raknetBitStreamWriteInt8(bs, #str) -- str len
        raknetBitStreamWriteInt8(bs, 0)
        raknetBitStreamWriteInt8(bs, 0)
        raknetBitStreamWriteInt8(bs, 0)
        raknetBitStreamWriteString(bs, str)
        raknetBitStreamWriteInt32(bs, 0)
        raknetBitStreamWriteInt8(bs, 0)
        raknetBitStreamWriteInt8(bs, 0)
        raknetSendBitStreamEx(bs, 2, 9, 6)
        raknetDeleteBitStream(bs)
    end

    function samp_create_sync_data(sync_type, copy_from_player)
        local ffi = require 'ffi'
        local sampfuncs = require 'sampfuncs'
        -- from SAMP.Lua
        local raknet = require 'samp.raknet'
        require 'samp.synchronization'
      
        copy_from_player = copy_from_player or true
        local sync_traits = {
            player = {'PlayerSyncData', raknet.PACKET.PLAYER_SYNC, sampStorePlayerOnfootData},
            vehicle = {'VehicleSyncData', raknet.PACKET.VEHICLE_SYNC, sampStorePlayerIncarData},
            passenger = {'PassengerSyncData', raknet.PACKET.PASSENGER_SYNC, sampStorePlayerPassengerData},
            aim = {'AimSyncData', raknet.PACKET.AIM_SYNC, sampStorePlayerAimData},
            trailer = {'TrailerSyncData', raknet.PACKET.TRAILER_SYNC, sampStorePlayerTrailerData},
            unoccupied = {'UnoccupiedSyncData', raknet.PACKET.UNOCCUPIED_SYNC, nil},
            bullet = {'BulletSyncData', raknet.PACKET.BULLET_SYNC, nil},
            spectator = {'SpectatorSyncData', raknet.PACKET.SPECTATOR_SYNC, nil}
        }
        local sync_info = sync_traits[sync_type]
        local data_type = 'struct ' .. sync_info[1]
        local data = ffi.new(data_type, {})
        local raw_data_ptr = tonumber(ffi.cast('uintptr_t', ffi.new(data_type .. '*', data)))
        -- copy player's sync data to the allocated memory
        if copy_from_player then
            local copy_func = sync_info[3]
            if copy_func then
                local _, player_id
                if copy_from_player == true then
                    _, player_id = sampGetPlayerIdByCharHandle(PLAYER_PED)
                else
                    player_id = tonumber(copy_from_player)
                end
                copy_func(player_id, raw_data_ptr)
            end
        end
        -- function to send packet
        local func_send = function()
            local bs = raknetNewBitStream()
            raknetBitStreamWriteInt8(bs, sync_info[2])
            raknetBitStreamWriteBuffer(bs, raw_data_ptr, ffi.sizeof(data))
            raknetSendBitStreamEx(bs, sampfuncs.HIGH_PRIORITY, sampfuncs.UNRELIABLE_SEQUENCED, 1)
            raknetDeleteBitStream(bs)
        end
        -- metatable to access sync data and 'send' function
        local mt = {
            __index = function(t, index)
                return data[index]
            end,
            __newindex = function(t, index, value)
                data[index] = value
            end
        }
        return setmetatable({send = func_send}, mt)
      end