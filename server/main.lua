local PlayerTrolls = {}   -- [targetId] = { blindfold = bool, upside_down = bool, ... }
local VehicleTrolls = {}  -- [vehNetId] = { jump = bool, rocket = bool, ... }
local PossessPairs = {}   -- [adminSrc] = targetId
local RemotePairs = {}    -- [adminSrc] = { vehNetId = number, targetOwnerSrc = number }

-- =========================================================================
-- HELPERS
-- =========================================================================
local function isAdmin(src)
    if not src or src <= 0 then return false end

    if Config.Admins then
        for _, id in ipairs(GetPlayerIdentifiers(src)) do
            if Config.Admins[id] then
                return true
            end
        end
    end

    return IsPlayerAceAllowed(src, Config.AcePermission)
        or IsPlayerAceAllowed(src, 'command.' .. Config.Command)
        or IsPlayerAceAllowed(src, 'group.admin')
end

local function sendWebhook(title, message, color)
    if not Config.Webhook or Config.Webhook == '' then return end
    PerformHttpRequest(Config.Webhook, function() end, 'POST', json.encode({
        username = Config.MenuTitle,
        embeds = {{
            title = title,
            description = message,
            color = color or 38911,
            footer = { text = os.date('%Y-%m-%d %H:%M:%S') }
        }}
    }), { ['Content-Type'] = 'application/json' })
end

local function ensurePlayerState(targetId)
    if not PlayerTrolls[targetId] then
        PlayerTrolls[targetId] = {
            blindfold = false,
            upside_down = false,
            one_punch = false,
            explosive_punch = false,
            possessed = false,
            invert_controls = false,
            drunk = false,
            ragdoll = false,
            force_dance = false,
            screen_trip = false,
            morphed = false
        }
    end
    return PlayerTrolls[targetId]
end

local function ensureVehicleState(vehNetId)
    if not VehicleTrolls[vehNetId] then
        VehicleTrolls[vehNetId] = {
            jump = false,
            rocket = false,
            dash = false,
            rainbow = false,
            spin = false,
            low_gravity = false,
            horn_spam = false,
            lock_doors = false,
            no_brakes = false,
            npc_driver = false,
            remote_control = false
        }
    end
    return VehicleTrolls[vehNetId]
end

local function buildPlayersList()
    local list = {}
    for _, idStr in ipairs(GetPlayers()) do
        local id = tonumber(idStr)
        if id then
            local ped = GetPlayerPed(id)
            local veh = ped ~= 0 and GetVehiclePedIsIn(ped, false) or 0
            local vehNetId = (veh ~= 0 and DoesEntityExist(veh)) and NetworkGetNetworkIdFromEntity(veh) or nil
            local vehPlate = (veh ~= 0 and DoesEntityExist(veh)) and GetVehicleNumberPlateText(veh) or nil
            local pState = ensurePlayerState(id)

            local activeCount = 0
            for _, v in pairs(pState) do
                if v then activeCount = activeCount + 1 end
            end

            list[#list + 1] = {
                id = id,
                name = GetPlayerName(id) or ('Player ' .. id),
                ping = GetPlayerPing(id),
                inVehicle = veh ~= 0,
                vehNetId = vehNetId,
                vehPlate = vehPlate,
                trolls = pState,
                activeCount = activeCount
            }
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

local function getVehicleOwnerOrFallback(vehNetId, fallbackSrc)
    local ent = NetworkGetEntityFromNetworkId(vehNetId)
    if ent and ent ~= 0 and DoesEntityExist(ent) then
        local owner = NetworkGetEntityOwner(ent)
        if owner and owner > 0 then
            return owner
        end
    end
    return fallbackSrc
end

-- =========================================================================
-- READY & MENU DATA
-- =========================================================================
RegisterNetEvent('prae_troll:playerReady', function()
    local src = source
    TriggerClientEvent('prae_troll:setAdminStatus', src, isAdmin(src))
end)

RegisterNetEvent('prae_troll:requestMenuData', function(selectedVehNetId)
    local src = source
    if not isAdmin(src) then return end

    local vehState = selectedVehNetId and ensureVehicleState(selectedVehNetId) or nil
    TriggerClientEvent('prae_troll:receiveMenuData', src, {
        players = buildPlayersList(),
        pedModels = Config.PedModels,
        npcDestinations = Config.NpcDestinations,
        vehicleState = vehState
    })
end)

RegisterNetEvent('prae_troll:requestVehicleState', function(vehNetId)
    local src = source
    if not isAdmin(src) or not vehNetId then return end
    TriggerClientEvent('prae_troll:receiveVehicleState', src, vehNetId, ensureVehicleState(vehNetId))
end)

-- =========================================================================
-- PLAYER TROLLS (TOGGLES & ACTIONS)
-- =========================================================================
RegisterNetEvent('prae_troll:togglePlayerTroll', function(targetId, key, state)
    local src = source
    if not isAdmin(src) then return end
    targetId = tonumber(targetId)
    if not targetId or not GetPlayerName(targetId) then return end

    local pState = ensurePlayerState(targetId)
    if state == nil then
        pState[key] = not pState[key]
    else
        pState[key] = state == true
    end

    TriggerClientEvent('prae_troll:applyPlayerToggle', targetId, key, pState[key])
    TriggerClientEvent('prae_troll:syncPlayerState', src, targetId, pState)

    sendWebhook('Player Troll Toggle', ('Admin **%s** (%d) set **%s** = `%s` on **%s** (%d)'):format(
        GetPlayerName(src), src, key, tostring(pState[key]), GetPlayerName(targetId), targetId
    ), 38911)
end)

RegisterNetEvent('prae_troll:actionPlayerTroll', function(targetId, action, payload)
    local src = source
    if not isAdmin(src) then return end
    targetId = tonumber(targetId)
    if not targetId or not GetPlayerName(targetId) then return end

    local pState = ensurePlayerState(targetId)

    if action == 'morph' then
        pState.morphed = true
        TriggerClientEvent('prae_troll:syncPlayerState', src, targetId, pState)
    elseif action == 'restore_morph' then
        pState.morphed = false
        TriggerClientEvent('prae_troll:syncPlayerState', src, targetId, pState)
    elseif action == 'clear_all' then
        for k in pairs(pState) do
            pState[k] = false
        end
        if PossessPairs[src] == targetId then
            PossessPairs[src] = nil
            TriggerClientEvent('prae_troll:stopPossessAdmin', src)
        end
        TriggerClientEvent('prae_troll:syncPlayerState', src, targetId, pState)
    end

    TriggerClientEvent('prae_troll:executePlayerAction', targetId, action, payload)
    sendWebhook('Player Troll Action', ('Admin **%s** (%d) executed **%s** on **%s** (%d)'):format(
        GetPlayerName(src), src, action, GetPlayerName(targetId), targetId
    ), 15844367)
end)

-- =========================================================================
-- POSSESS SYSTEM (สิงร่าง: พูดได้แต่ขยับตัวไม่ได้)
-- =========================================================================
RegisterNetEvent('prae_troll:togglePossess', function(targetId, enable)
    local src = source
    if not isAdmin(src) then return end
    targetId = tonumber(targetId)
    if not targetId or not GetPlayerName(targetId) then return end
    if targetId == src then
        TriggerClientEvent('prae_troll:notify', src, 'ไม่สามารถสิงร่างตัวเองได้', 'error')
        return
    end

    local pState = ensurePlayerState(targetId)
    local active = enable
    if active == nil then
        active = not pState.possessed
    end

    if active then
        -- Release any previous target possessed by this admin
        if PossessPairs[src] and PossessPairs[src] ~= targetId then
            local prev = PossessPairs[src]
            if PlayerTrolls[prev] then PlayerTrolls[prev].possessed = false end
            TriggerClientEvent('prae_troll:setPossessedTarget', prev, false, nil)
        end

        PossessPairs[src] = targetId
        pState.possessed = true

        local tPed = GetPlayerPed(targetId)
        local tCoords = tPed ~= 0 and GetEntityCoords(tPed) or vector3(0, 0, 0)
        TriggerClientEvent('prae_troll:setPossessedTarget', targetId, true, src)
        TriggerClientEvent('prae_troll:startPossessAdmin', src, targetId, tCoords)
    else
        PossessPairs[src] = nil
        pState.possessed = false
        TriggerClientEvent('prae_troll:setPossessedTarget', targetId, false, nil)
        TriggerClientEvent('prae_troll:stopPossessAdmin', src)
    end

    TriggerClientEvent('prae_troll:syncPlayerState', src, targetId, pState)
end)

RegisterNetEvent('prae_troll:possessInput', function(targetId, inputData)
    local src = source
    if PossessPairs[src] ~= targetId then return end
    TriggerClientEvent('prae_troll:applyPossessInput', targetId, inputData)
end)

-- =========================================================================
-- VEHICLE TROLLS (TOGGLES & ACTIONS)
-- =========================================================================
RegisterNetEvent('prae_troll:toggleVehicleTroll', function(vehNetId, key, state)
    local src = source
    if not isAdmin(src) or not vehNetId then return end

    local vState = ensureVehicleState(vehNetId)
    if state == nil then
        vState[key] = not vState[key]
    else
        vState[key] = state == true
    end

    -- Broadcast to all clients so whoever owns/sits in the vehicle applies the effect smoothly
    TriggerClientEvent('prae_troll:applyVehicleToggle', -1, vehNetId, key, vState[key])
    TriggerClientEvent('prae_troll:receiveVehicleState', src, vehNetId, vState)

    sendWebhook('Vehicle Troll Toggle', ('Admin **%s** (%d) set vehicle `%s` **%s** = `%s`'):format(
        GetPlayerName(src), src, tostring(vehNetId), key, tostring(vState[key])
    ), 38911)
end)

RegisterNetEvent('prae_troll:actionVehicleTroll', function(vehNetId, action, payload)
    local src = source
    if not isAdmin(src) or not vehNetId then return end

    if action == 'clear_all_veh' then
        local vState = ensureVehicleState(vehNetId)
        for k in pairs(vState) do
            vState[k] = false
        end
        TriggerClientEvent('prae_troll:receiveVehicleState', src, vehNetId, vState)
    end

    local owner = getVehicleOwnerOrFallback(vehNetId, src)
    TriggerClientEvent('prae_troll:executeVehicleAction', -1, vehNetId, action, payload, owner)
end)

-- =========================================================================
-- NPC DRIVER SYSTEM
-- =========================================================================
RegisterNetEvent('prae_troll:npcDriveStart', function(vehNetId, destData)
    local src = source
    if not isAdmin(src) or not vehNetId then return end

    local vState = ensureVehicleState(vehNetId)
    vState.npc_driver = true

    local owner = getVehicleOwnerOrFallback(vehNetId, src)
    TriggerClientEvent('prae_troll:npcDriveClientStart', -1, vehNetId, destData, owner)
    TriggerClientEvent('prae_troll:receiveVehicleState', src, vehNetId, vState)
end)

-- =========================================================================
-- POWER PUNCH IMPACT RELAY (POWER PUNCH RELAY)
-- =========================================================================
local function clampNum(val, minV, maxV)
    local n = tonumber(val) or 0.0
    if n < minV then return minV end
    if n > maxV then return maxV end
    return n
end

RegisterNetEvent('prae_troll:powerImpactVehicle', function(netId, vx, vy, vz, ax, ay, az, isExplosive)
    local src = source
    local pState = PlayerTrolls[src]
    if not pState or (not pState.explosive_punch and not pState.one_punch) then return end

    netId = tonumber(netId)
    if not netId then return end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return end

    local fx = clampNum(vx, -180.0, 180.0)
    local fy = clampNum(vy, -180.0, 180.0)
    local fz = clampNum(vz, -120.0, 120.0)
    local rx = clampNum(ax, -50.0, 50.0)
    local ry = clampNum(ay, -50.0, 50.0)
    local rz = clampNum(az, -50.0, 50.0)

    local owner = NetworkGetEntityOwner(ent)
    local targetOwner = (owner and owner > 0) and owner or src
    TriggerClientEvent('prae_troll:applyPowerVehicleForce', targetOwner, netId, fx, fy, fz, rx, ry, rz, isExplosive == true)
end)

RegisterNetEvent('prae_troll:powerImpactPlayer', function(targetId, vx, vy, vz, shouldKill)
    local src = source
    local pState = PlayerTrolls[src]
    if not pState or (not pState.explosive_punch and not pState.one_punch) then return end

    targetId = tonumber(targetId)
    if not targetId or targetId <= 0 or not GetPlayerName(targetId) then return end

    local fx = clampNum(vx, -120.0, 120.0)
    local fy = clampNum(vy, -120.0, 120.0)
    local fz = clampNum(vz, -90.0, 90.0)

    TriggerClientEvent('prae_troll:receivePowerPlayerImpact', targetId, fx, fy, fz, shouldKill == true)
end)

RegisterNetEvent('prae_troll:npcDriveStop', function(vehNetId)
    local src = source
    if not isAdmin(src) or not vehNetId then return end

    local vState = ensureVehicleState(vehNetId)
    vState.npc_driver = false

    TriggerClientEvent('prae_troll:npcDriveClientStop', -1, vehNetId)
    TriggerClientEvent('prae_troll:receiveVehicleState', src, vehNetId, vState)
end)

-- =========================================================================
-- POWER PUNCH IMPACT RELAY (POWER PUNCH RELAY)
-- =========================================================================
local function clampNum(val, minV, maxV)
    local n = tonumber(val) or 0.0
    if n < minV then return minV end
    if n > maxV then return maxV end
    return n
end

RegisterNetEvent('prae_troll:powerImpactVehicle', function(netId, vx, vy, vz, ax, ay, az, isExplosive)
    local src = source
    local pState = PlayerTrolls[src]
    if not pState or (not pState.explosive_punch and not pState.one_punch) then return end

    netId = tonumber(netId)
    if not netId then return end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return end

    local fx = clampNum(vx, -180.0, 180.0)
    local fy = clampNum(vy, -180.0, 180.0)
    local fz = clampNum(vz, -120.0, 120.0)
    local rx = clampNum(ax, -50.0, 50.0)
    local ry = clampNum(ay, -50.0, 50.0)
    local rz = clampNum(az, -50.0, 50.0)

    local owner = NetworkGetEntityOwner(ent)
    local targetOwner = (owner and owner > 0) and owner or src
    TriggerClientEvent('prae_troll:applyPowerVehicleForce', targetOwner, netId, fx, fy, fz, rx, ry, rz, isExplosive == true)
end)

RegisterNetEvent('prae_troll:powerImpactPlayer', function(targetId, vx, vy, vz, shouldKill)
    local src = source
    local pState = PlayerTrolls[src]
    if not pState or (not pState.explosive_punch and not pState.one_punch) then return end

    targetId = tonumber(targetId)
    if not targetId or targetId <= 0 or not GetPlayerName(targetId) then return end

    local fx = clampNum(vx, -120.0, 120.0)
    local fy = clampNum(vy, -120.0, 120.0)
    local fz = clampNum(vz, -90.0, 90.0)

    TriggerClientEvent('prae_troll:receivePowerPlayerImpact', targetId, fx, fy, fz, shouldKill == true)
end)

RegisterNetEvent('prae_troll:npcDriveFinished', function(vehNetId)
    if not vehNetId then return end
    if VehicleTrolls[vehNetId] then
        VehicleTrolls[vehNetId].npc_driver = false
        TriggerClientEvent('prae_troll:receiveVehicleState', -1, vehNetId, VehicleTrolls[vehNetId])
    end
end)

-- =========================================================================
-- REMOTE CONTROL VEHICLE (แอดมินคุมรถเอง)
-- =========================================================================
RegisterNetEvent('prae_troll:toggleRemoteDrive', function(vehNetId, enable)
    local src = source
    if not isAdmin(src) or not vehNetId then return end

    local vState = ensureVehicleState(vehNetId)
    local active = enable
    if active == nil then
        active = not vState.remote_control
    end

    if active then
        if RemotePairs[src] and RemotePairs[src].vehNetId ~= vehNetId then
            local prevNet = RemotePairs[src].vehNetId
            if VehicleTrolls[prevNet] then VehicleTrolls[prevNet].remote_control = false end
            TriggerClientEvent('prae_troll:remoteDriveOccupantLock', -1, prevNet, false)
        end

        local ent = NetworkGetEntityFromNetworkId(vehNetId)
        local coords = (ent and ent ~= 0 and DoesEntityExist(ent)) and GetEntityCoords(ent) or vector3(0, 0, 0)
        RemotePairs[src] = { vehNetId = vehNetId }
        vState.remote_control = true

        TriggerClientEvent('prae_troll:remoteDriveOccupantLock', -1, vehNetId, true)
        TriggerClientEvent('prae_troll:startRemoteDriveAdmin', src, vehNetId, coords)
    else
        RemotePairs[src] = nil
        vState.remote_control = false
        TriggerClientEvent('prae_troll:remoteDriveOccupantLock', -1, vehNetId, false)
        TriggerClientEvent('prae_troll:stopRemoteDriveAdmin', src)
    end

    TriggerClientEvent('prae_troll:receiveVehicleState', src, vehNetId, vState)
end)

-- =========================================================================
-- POWER PUNCH IMPACT RELAY (POWER PUNCH RELAY)
-- =========================================================================
local function clampNum(val, minV, maxV)
    local n = tonumber(val) or 0.0
    if n < minV then return minV end
    if n > maxV then return maxV end
    return n
end

RegisterNetEvent('prae_troll:powerImpactVehicle', function(netId, vx, vy, vz, ax, ay, az, isExplosive)
    local src = source
    local pState = PlayerTrolls[src]
    if not pState or (not pState.explosive_punch and not pState.one_punch) then return end

    netId = tonumber(netId)
    if not netId then return end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return end

    local fx = clampNum(vx, -180.0, 180.0)
    local fy = clampNum(vy, -180.0, 180.0)
    local fz = clampNum(vz, -120.0, 120.0)
    local rx = clampNum(ax, -50.0, 50.0)
    local ry = clampNum(ay, -50.0, 50.0)
    local rz = clampNum(az, -50.0, 50.0)

    local owner = NetworkGetEntityOwner(ent)
    local targetOwner = (owner and owner > 0) and owner or src
    TriggerClientEvent('prae_troll:applyPowerVehicleForce', targetOwner, netId, fx, fy, fz, rx, ry, rz, isExplosive == true)
end)

RegisterNetEvent('prae_troll:powerImpactPlayer', function(targetId, vx, vy, vz, shouldKill)
    local src = source
    local pState = PlayerTrolls[src]
    if not pState or (not pState.explosive_punch and not pState.one_punch) then return end

    targetId = tonumber(targetId)
    if not targetId or targetId <= 0 or not GetPlayerName(targetId) then return end

    local fx = clampNum(vx, -120.0, 120.0)
    local fy = clampNum(vy, -120.0, 120.0)
    local fz = clampNum(vz, -90.0, 90.0)

    TriggerClientEvent('prae_troll:receivePowerPlayerImpact', targetId, fx, fy, fz, shouldKill == true)
end)

RegisterNetEvent('prae_troll:remoteDriveInput', function(vehNetId, ctrl)
    local src = source
    if not RemotePairs[src] or RemotePairs[src].vehNetId ~= vehNetId then return end
    local owner = getVehicleOwnerOrFallback(vehNetId, src)
    TriggerClientEvent('prae_troll:applyRemoteDriveInput', owner, vehNetId, ctrl)
end)

-- =========================================================================
-- CLEANUP ON DISCONNECT
-- =========================================================================
AddEventHandler('playerDropped', function()
    local src = source
    PlayerTrolls[src] = nil

    -- If disconnected player was an admin possessing someone
    if PossessPairs[src] then
        local targetId = PossessPairs[src]
        PossessPairs[src] = nil
        if PlayerTrolls[targetId] then
            PlayerTrolls[targetId].possessed = false
        end
        TriggerClientEvent('prae_troll:setPossessedTarget', targetId, false, nil)
    end

    -- If disconnected player was being possessed
    for adminSrc, targetId in pairs(PossessPairs) do
        if targetId == src then
            PossessPairs[adminSrc] = nil
            TriggerClientEvent('prae_troll:stopPossessAdmin', adminSrc)
        end
    end

    -- If disconnected player was remote driving
    if RemotePairs[src] then
        local vehNetId = RemotePairs[src].vehNetId
        RemotePairs[src] = nil
        if VehicleTrolls[vehNetId] then
            VehicleTrolls[vehNetId].remote_control = false
        end
        TriggerClientEvent('prae_troll:remoteDriveOccupantLock', -1, vehNetId, false)
    end
end)
