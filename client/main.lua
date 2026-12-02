local isMenuOpen = false
local isClientAdmin = false
local isPickerActive = false

-- Selected targets in UI
local selectedVehNetId = nil

-- Target-side active player toggles
local TargetToggles = {
    blindfold = false,
    upside_down = false,
    one_punch = false,
    explosive_punch = false,
    invert_controls = false,
    drunk = false,
    ragdoll = false,
    force_dance = false,
    screen_trip = false
}

local blindfoldProp = nil
local upsideDownCam = nil
local savedSkin = nil
local savedModel = nil
local cageProps = {}

-- Possess state
local isPossessedTarget = false
local isPossessingAdmin = false
local possessTargetId = nil
local possessCam = nil
local adminSavedCoords = nil

-- Vehicle active toggles: [vehNetId] = { jump = bool, rocket = bool, ... }
local ActiveVehicleToggles = {}
local NpcDrivers = {} -- [vehNetId] = { npc = ped, active = bool }
local RemoteLockedVehicles = {} -- [vehNetId] = bool

-- Admin Remote Drive state
local isRemoteDriving = false
local remoteVehNetId = nil
local remoteCam = nil
local remoteAdminSavedCoords = nil

-- =========================================================================
-- INITIALIZATION & PERMISSIONS
-- =========================================================================
CreateThread(function()
    while not NetworkIsSessionStarted() do
        Wait(250)
    end
    TriggerServerEvent('prae_troll:playerReady')
end)

RegisterNetEvent('prae_troll:setAdminStatus', function(status)
    isClientAdmin = status == true
end)

RegisterNetEvent('prae_troll:notify', function(msg, nType)
    SendNUIMessage({
        action = 'toast',
        message = msg,
        type = nType or 'info'
    })
end)

-- =========================================================================
-- MENU OPEN / CLOSE & EXPORTS
-- =========================================================================
local function openTrollMenu(initialTab)
    if not isClientAdmin then return end
    if isMenuOpen then return end
    isMenuOpen = true
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(true)
    TriggerServerEvent('prae_troll:requestMenuData', selectedVehNetId)
    SendNUIMessage({
        action = 'openMenu',
        tab = initialTab
    })

    CreateThread(function()
        while isMenuOpen do
            Wait(0)
            -- Prevent punching/shooting when clicking UI while keeping movement & camera free
            DisableControlAction(0, 24, true)  -- Attack
            DisableControlAction(0, 25, true)  -- Aim
            DisableControlAction(0, 140, true) -- Melee light
            DisableControlAction(0, 141, true) -- Melee heavy
            DisableControlAction(0, 142, true) -- Melee alt
            DisableControlAction(0, 257, true) -- Attack 2
            DisableControlAction(0, 263, true) -- Melee 1
        end
    end)
end

local function closeTrollMenu()
    if not isMenuOpen then return end
    isMenuOpen = false
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'closeMenu' })
end

RegisterNUICallback('setInputTyping', function(data, cb)
    if isMenuOpen then
        SetNuiFocusKeepInput(not (data and data.typing))
    end
    cb('ok')
end)

exports('OpenTrollMenu', function()
    openTrollMenu()
end)

RegisterNetEvent('prae_troll:openFromAdmin', function()
    openTrollMenu()
end)

RegisterCommand(Config.Command, function()
    if not isClientAdmin then return end
    if isMenuOpen then
        closeTrollMenu()
    else
        openTrollMenu()
    end
end, false)

if Config.Keybind and Config.Keybind ~= '' then
    RegisterKeyMapping(Config.Command, 'Open แพร Troll Management', 'keyboard', Config.Keybind)
end

RegisterNUICallback('closeMenu', function(_, cb)
    closeTrollMenu()
    cb('ok')
end)

RegisterNUICallback('refreshData', function(_, cb)
    if isClientAdmin then
        TriggerServerEvent('prae_troll:requestMenuData', selectedVehNetId)
    end
    cb('ok')
end)

RegisterNetEvent('prae_troll:receiveMenuData', function(data)
    SendNUIMessage({
        action = 'menuData',
        data = data
    })
end)

RegisterNetEvent('prae_troll:syncPlayerState', function(targetId, pState)
    SendNUIMessage({
        action = 'syncPlayerState',
        targetId = targetId,
        state = pState
    })
end)

RegisterNetEvent('prae_troll:receiveVehicleState', function(vehNetId, vState)
    SendNUIMessage({
        action = 'syncVehicleState',
        vehNetId = vehNetId,
        state = vState
    })
end)

-- =========================================================================
-- NUI CALLBACKS: PLAYER TROLLS
-- =========================================================================
RegisterNUICallback('togglePlayerTroll', function(data, cb)
    if not isClientAdmin or not data or not data.targetId then cb('err') return end
    if data.key == 'possessed' then
        TriggerServerEvent('prae_troll:togglePossess', data.targetId, data.state)
    else
        TriggerServerEvent('prae_troll:togglePlayerTroll', data.targetId, data.key, data.state)
    end
    cb('ok')
end)

RegisterNUICallback('actionPlayerTroll', function(data, cb)
    if not isClientAdmin or not data or not data.targetId then cb('err') return end
    TriggerServerEvent('prae_troll:actionPlayerTroll', data.targetId, data.act, data.payload)
    cb('ok')
end)

-- =========================================================================
-- NUI CALLBACKS: VEHICLE TROLLS
-- =========================================================================
RegisterNUICallback('toggleVehicleTroll', function(data, cb)
    if not isClientAdmin or not data or not data.vehNetId then cb('err') return end
    TriggerServerEvent('prae_troll:toggleVehicleTroll', data.vehNetId, data.key, data.state)
    cb('ok')
end)

RegisterNUICallback('actionVehicleTroll', function(data, cb)
    if not isClientAdmin or not data or not data.vehNetId then cb('err') return end
    TriggerServerEvent('prae_troll:actionVehicleTroll', data.vehNetId, data.act, data.payload)
    cb('ok')
end)

RegisterNUICallback('selectTargetVehicle', function(data, cb)
    if not isClientAdmin then cb('err') return end
    local targetId = tonumber(data and data.targetId)
    if not targetId then cb('err') return end
    local playerIdx = GetPlayerFromServerId(targetId)
    if playerIdx == -1 then cb('err') return end
    local ped = GetPlayerPed(playerIdx)
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or not DoesEntityExist(veh) then
        SendNUIMessage({ action = 'toast', message = 'ผู้เล่นคนนี้ไม่ได้อยู่ในรถ', type = 'error' })
        cb('err')
        return
    end
    local netId = NetworkGetNetworkIdFromEntity(veh)
    selectedVehNetId = netId
    local modelName = GetDisplayNameFromVehicleModel(GetEntityModel(veh))
    local plate = GetVehicleNumberPlateText(veh)
    TriggerServerEvent('prae_troll:requestVehicleState', netId)
    SendNUIMessage({
        action = 'vehicleSelected',
        vehicle = {
            netId = netId,
            plate = plate,
            model = modelName,
            driver = GetPlayerName(playerIdx) or ('ID ' .. targetId)
        }
    })
    cb('ok')
end)

RegisterNUICallback('npcDriveStart', function(data, cb)
    if not isClientAdmin or not data or not data.vehNetId then cb('err') return end
    local destPayload = { id = data.destId, label = data.destLabel, coords = nil }

    if data.destId == 'waypoint' then
        local wp = GetFirstBlipInfoId(8)
        if DoesBlipExist(wp) then
            local c = GetBlipInfoIdCoord(wp)
            destPayload.coords = { x = c.x, y = c.y, z = c.z }
        else
            SendNUIMessage({ action = 'toast', message = 'กรุณาปักหมุด Waypoint บนแผนที่ก่อน!', type = 'error' })
            cb('err')
            return
        end
    elseif data.destId ~= 'cruise' then
        for _, d in ipairs(Config.NpcDestinations) do
            if d.id == data.destId and type(d.coords) == 'vector3' then
                destPayload.coords = { x = d.coords.x, y = d.coords.y, z = d.coords.z }
                break
            end
        end
    end

    TriggerServerEvent('prae_troll:npcDriveStart', data.vehNetId, destPayload)
    cb('ok')
end)

RegisterNUICallback('npcDriveStop', function(data, cb)
    if not isClientAdmin or not data or not data.vehNetId then cb('err') return end
    TriggerServerEvent('prae_troll:npcDriveStop', data.vehNetId)
    cb('ok')
end)

RegisterNUICallback('toggleRemoteDrive', function(data, cb)
    if not isClientAdmin or not data or not data.vehNetId then cb('err') return end
    TriggerServerEvent('prae_troll:toggleRemoteDrive', data.vehNetId, data.state)
    cb('ok')
end)

-- =========================================================================
-- MOUSE VEHICLE PICKER (กดปุ่มแล้วชี้เมาส์ที่รถ -> เลือกอัตโนมัติ)
-- =========================================================================
local function rotationToDirection(rot)
    local radZ = math.rad(rot.z)
    local radX = math.rad(rot.x)
    local num = math.abs(math.cos(radX))
    return vector3(-math.sin(radZ) * num, math.cos(radZ) * num, math.sin(radX))
end

local function screenToWorld(cx, cy)
    local camPos = GetGameplayCamCoord()
    local camRot = GetGameplayCamRot(2)
    local camForward = rotationToDirection(camRot)
    local camRight = rotationToDirection(vector3(0.0, 0.0, camRot.z - 90.0))
    local camUp = vector3(
        camForward.y * camRight.z - camForward.z * camRight.y,
        camForward.z * camRight.x - camForward.x * camRight.z,
        camForward.x * camRight.y - camForward.y * camRight.x
    )

    local fov = math.rad(GetGameplayCamFov())
    local aspect = GetAspectRatio(false)
    local tanHalfFov = math.tan(fov / 2.0)

    local ndcX = (cx - 0.5) * 2.0 * tanHalfFov * aspect
    local ndcY = (0.5 - cy) * 2.0 * tanHalfFov

    local dir = camForward + (camRight * ndcX) + (camUp * ndcY)
    local len = #dir
    if len > 0.0 then
        dir = dir / len
    end
    return camPos, camPos + (dir * 120.0)
end

RegisterNUICallback('startVehiclePicker', function(_, cb)
    if not isClientAdmin then cb('err') return end
    if isPickerActive then cb('ok') return end

    closeTrollMenu()
    isPickerActive = true
    SendNUIMessage({ action = 'setPickerHud', active = true })

    CreateThread(function()
        while isPickerActive do
            Wait(0)
            SetMouseCursorActiveThisFrame()
            DisableControlAction(0, 1, true)
            DisableControlAction(0, 2, true)
            DisableControlAction(0, 24, true)
            DisableControlAction(0, 25, true)
            DisableControlAction(0, 200, true)

            local cx = GetDisabledControlNormal(0, 239)
            local cy = GetDisabledControlNormal(0, 240)
            local rayStart, rayEnd = screenToWorld(cx, cy)

            local handle = StartExpensiveSynchronousShapeTestLosProbe(
                rayStart.x, rayStart.y, rayStart.z,
                rayEnd.x, rayEnd.y, rayEnd.z,
                2, PlayerPedId(), 7
            )
            local _, hit, endCoords, _, entityHit = GetShapeTestResult(handle)

            if hit == 1 and entityHit ~= 0 and DoesEntityExist(entityHit) and IsEntityAVehicle(entityHit) then
                local vPos = GetEntityCoords(entityHit)
                DrawMarker(2, vPos.x, vPos.y, vPos.z + 2.2, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.6, 0.6, 0.6, 0, 149, 255, 220, true, true, 2, false, nil, nil, false)

                -- Auto-select immediately on hover as requested
                local netId = NetworkGetNetworkIdFromEntity(entityHit)
                if netId and netId ~= 0 then
                    selectedVehNetId = netId
                    local modelName = GetDisplayNameFromVehicleModel(GetEntityModel(entityHit))
                    local plate = GetVehicleNumberPlateText(entityHit)
                    local driverPed = GetPedInVehicleSeat(entityHit, -1)
                    local driverName = 'ไม่มีคนขับ'
                    if driverPed ~= 0 and IsPedAPlayer(driverPed) then
                        local pIdx = NetworkGetPlayerIndexFromPed(driverPed)
                        driverName = GetPlayerName(pIdx) or 'Player'
                    elseif driverPed ~= 0 then
                        driverName = 'NPC'
                    end

                    PlaySoundFrontend(-1, 'SELECT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
                    isPickerActive = false
                    SendNUIMessage({ action = 'setPickerHud', active = false })
                    openTrollMenu('vehicle')
                    TriggerServerEvent('prae_troll:requestVehicleState', netId)
                    SendNUIMessage({
                        action = 'vehicleSelected',
                        vehicle = {
                            netId = netId,
                            plate = plate,
                            model = modelName,
                            driver = driverName
                        }
                    })
                    break
                end
            end

            -- Cancel with Right Click or Backspace/ESC
            if IsDisabledControlJustPressed(0, 25) or IsDisabledControlJustPressed(0, 200) or IsControlJustPressed(0, 177) then
                isPickerActive = false
                SendNUIMessage({ action = 'setPickerHud', active = false })
                openTrollMenu('vehicle')
                break
            end
        end
    end)

    cb('ok')
end)

-- =========================================================================
-- TARGET PLAYER: TOGGLE EFFECTS & POWER MODE (UNLIMITED)
-- =========================================================================
local WEAPON_EXPLOSION_HASH = joaat('WEAPON_EXPLOSION')
local WEAPON_FIRE_HASH = joaat('WEAPON_FIRE')
local recentVehicleImpacts = {}
local LIMB_SEGMENTS = {
    { 28252, 57005 }, -- R_Forearm -> R_Hand
    { 61163, 18905 }, -- L_Forearm -> L_Hand
    { 36864, 52301 }, -- R_Calf    -> R_Foot
    { 63931, 14201 }  -- L_Calf    -> L_Foot
}

local epRagdollSuppressUntil = 0
local epLastExplosionAt = 0
local epLastMeleeAt = 0
local epLastTriggerAt = 0
local epHandledSwing = true
local epPendingVehCheckAt = 0

local function normalize2DOrForward(fromPos, toPos, forwardVec)
    local dx = toPos.x - fromPos.x
    local dy = toPos.y - fromPos.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len > 0.05 then
        local dirX = forwardVec.x + (dx / len) * 0.75
        local dirY = forwardVec.y + (dy / len) * 0.75
        local nLen = math.sqrt(dirX * dirX + dirY * dirY)
        if nLen > 0.01 then
            return vector3(dirX / nLen, dirY / nLen, 0.0)
        end
    end
    return vector3(forwardVec.x, forwardVec.y, 0.0)
end

local function launchVehicleLocal(veh, fx, fy, fz, rx, ry, rz)
    if not DoesEntityExist(veh) then return end
    FreezeEntityPosition(veh, false)
    ActivatePhysics(veh)
    SetEntityVelocity(veh, fx, fy, fz)
    SetEntityAngularVelocity(veh, rx, ry, rz)
end

local function launchNpcPedLocal(targetPed, fx, fy, fz, shouldKill)
    if not DoesEntityExist(targetPed) then return end
    CreateThread(function()
        if NetworkGetEntityIsNetworked(targetPed) and not NetworkHasControlOfEntity(targetPed) then
            NetworkRequestControlOfEntity(targetPed)
            local tries = 0
            while not NetworkHasControlOfEntity(targetPed) and tries < 10 do
                Wait(10)
                tries = tries + 1
            end
        end
        if not DoesEntityExist(targetPed) then return end
        SetPedCanRagdoll(targetPed, true)
        SetPedToRagdoll(targetPed, 3000, 3000, 0, false, false, false)
        SetEntityVelocity(targetPed, fx, fy, fz)
        ApplyForceToEntity(targetPed, 1, fx * 0.35, fy * 0.35, fz * 0.35, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
        if shouldKill then
            Wait(40)
            if DoesEntityExist(targetPed) then
                SetPedArmour(targetPed, 0)
                SetEntityHealth(targetPed, 0)
                SetEntityVelocity(targetPed, fx * 0.85, fy * 0.85, fz * 0.85)
            end
        end
    end)
end

local function findLimbTipVehicleContact(myPed)
    local myPos = GetEntityCoords(myPed)
    local fwd = GetEntityForwardVector(myPed)
    for _, seg in ipairs(LIMB_SEGMENTS) do
        local startPos = GetPedBoneCoords(myPed, seg[1], 0.0, 0.0, 0.0)
        local tipPos = GetPedBoneCoords(myPed, seg[2], 0.0, 0.0, 0.0)
        local dx = tipPos.x - myPos.x
        local dy = tipPos.y - myPos.y
        if (dx * fwd.x + dy * fwd.y) > 0.25 then
            local ray = StartShapeTestCapsule(startPos.x, startPos.y, startPos.z, tipPos.x, tipPos.y, tipPos.z, 0.16, 2, myPed, 7)
            local _, hit, hitCoords, _, hitEntity = GetShapeTestResult(ray)
            if hit == 1 and hitEntity and hitEntity ~= 0 and DoesEntityExist(hitEntity) and IsEntityAVehicle(hitEntity) then
                return hitEntity, hitCoords
            end
        end
    end
    return nil, nil
end

local function triggerPowerImpact(myPed, targetEnt, impactCoords)
    local myPos = GetEntityCoords(myPed)
    local fwd = GetEntityForwardVector(myPed)
    local isOnePunch = TargetToggles.one_punch
    local isExplosive = TargetToggles.explosive_punch

    if isExplosive then
        local hx = impactCoords and impactCoords.x or (myPos.x + fwd.x * 1.5)
        local hy = impactCoords and impactCoords.y or (myPos.y + fwd.y * 1.5)
        local hz = impactCoords and impactCoords.z or (myPos.z + 0.1)

        local now = GetGameTimer()
        epLastExplosionAt = now
        epRagdollSuppressUntil = now + 650
        SetPedCanRagdoll(myPed, false)
        SetEntityProofs(myPed, false, true, true, false, false, false, false, false)
        AddOwnedExplosion(myPed, hx, hy, hz, 2, 2.0, true, false, 0.9)
        if IsEntityOnFire(myPed) then StopEntityFire(myPed) end
    end

    if not targetEnt or not DoesEntityExist(targetEnt) then return end

    local tPos = GetEntityCoords(targetEnt)
    local dir = normalize2DOrForward(myPos, tPos, fwd)

    if IsEntityAVehicle(targetEnt) then
        local hSpeed = isOnePunch and 72.0 or 46.0
        local uSpeed = isOnePunch and 24.0 or 16.0
        local fx, fy, fz = dir.x * hSpeed, dir.y * hSpeed, uSpeed
        local rx = (math.random(-80, 80)) / 10.0
        local ry = (math.random(-80, 80)) / 10.0
        local rz = (math.random(-110, 110)) / 10.0

        if NetworkGetEntityIsNetworked(targetEnt) then
            local netId = VehToNet(targetEnt)
            if NetworkHasControlOfEntity(targetEnt) then
                recentVehicleImpacts[netId] = GetGameTimer()
                launchVehicleLocal(targetEnt, fx, fy, fz, rx, ry, rz)
            end
            TriggerServerEvent('prae_troll:powerImpactVehicle', netId, fx, fy, fz, rx, ry, rz, isExplosive)
        else
            launchVehicleLocal(targetEnt, fx, fy, fz, rx, ry, rz)
        end
    elseif IsEntityAPed(targetEnt) and targetEnt ~= myPed then
        local hSpeed = isOnePunch and 45.0 or 30.0
        local uSpeed = isOnePunch and 17.0 or 12.0
        local fx, fy, fz = dir.x * hSpeed, dir.y * hSpeed, uSpeed

        if IsPedAPlayer(targetEnt) then
            local playerIdx = NetworkGetPlayerIndexFromPed(targetEnt)
            if playerIdx ~= -1 then
                TriggerServerEvent('prae_troll:powerImpactPlayer', GetPlayerServerId(playerIdx), fx, fy, fz, isOnePunch)
            end
        else
            launchNpcPedLocal(targetEnt, fx, fy, fz, isOnePunch)
        end
    end
end

AddEventHandler('gameEventTriggered', function(name, args)
    if name ~= 'CEventNetworkEntityDamage' then return end
    if not TargetToggles.one_punch and not TargetToggles.explosive_punch then return end

    local victim = args[1]
    local attacker = args[2]
    local weaponHash = args[7]
    local myPed = PlayerPedId()
    if attacker ~= myPed or not victim or victim == myPed or not DoesEntityExist(victim) then return end
    if weaponHash == WEAPON_EXPLOSION_HASH or weaponHash == WEAPON_FIRE_HASH then return end

    -- Unlimited punches (minimal 80ms anti-duplicate guard only)
    local now = GetGameTimer()
    if (now - epLastExplosionAt) < 80 or (now - epLastTriggerAt) < 80 then return end
    if IsPedInAnyVehicle(myPed, false) or IsPedArmed(myPed, 6) then return end

    if IsEntityAPed(victim) or IsEntityAVehicle(victim) then
        epLastTriggerAt = now
        epHandledSwing = true
        epPendingVehCheckAt = 0
        triggerPowerImpact(myPed, victim, GetEntityCoords(victim))
    end
end)

RegisterNetEvent('prae_troll:applyPowerVehicleForce', function(netId, fx, fy, fz, rx, ry, rz)
    local lastLocal = recentVehicleImpacts[netId]
    if lastLocal and (GetGameTimer() - lastLocal) < 250 then
        recentVehicleImpacts[netId] = nil
        return
    end
    if not NetworkDoesEntityExistWithNetworkId(netId) then return end
    local veh = NetToVeh(netId)
    if veh ~= 0 and DoesEntityExist(veh) then
        launchVehicleLocal(veh, fx + 0.0, fy + 0.0, fz + 0.0, rx + 0.0, ry + 0.0, rz + 0.0)
    end
end)

RegisterNetEvent('prae_troll:receivePowerPlayerImpact', function(fx, fy, fz, shouldKill)
    local ped = PlayerPedId()
    if not DoesEntityExist(ped) then return end
    CreateThread(function()
        SetPedCanRagdoll(ped, true)
        SetPedToRagdoll(ped, 3200, 3200, 0, false, false, false)
        SetEntityVelocity(ped, fx + 0.0, fy + 0.0, fz + 0.0)
        if shouldKill then
            Wait(45)
            SetPedArmour(ped, 0)
            SetEntityHealth(ped, 0)
        end
    end)
end)

local playerEffectThreadRunning = false

local function startPlayerEffectLoop()
    if playerEffectThreadRunning then return end
    playerEffectThreadRunning = true

    CreateThread(function()
        local wasSwinging = false
        local nextProofSyncAt = 0
        while true do
            local anyActive = false
            for _, v in pairs(TargetToggles) do
                if v then anyActive = true break end
            end
            if not anyActive then
                SetEntityProofs(PlayerPedId(), false, false, false, false, false, false, false, false)
                SetPedCanRagdoll(PlayerPedId(), true)
                playerEffectThreadRunning = false
                break
            end

            local ped = PlayerPedId()
            local now = GetGameTimer()

            -- Power Mode (unlimited punches)
            if TargetToggles.one_punch or TargetToggles.explosive_punch then
                if now >= nextProofSyncAt then
                    nextProofSyncAt = now + 200
                    if TargetToggles.explosive_punch then
                        SetEntityProofs(ped, false, true, true, false, false, false, false, false)
                        if IsEntityOnFire(ped) then StopEntityFire(ped) end
                    end
                    if now >= epRagdollSuppressUntil then SetPedCanRagdoll(ped, true) end
                end
                if not IsPedInAnyVehicle(ped, false) and not IsPedArmed(ped, 6) then
                    local isSwinging = IsPedPerformingMeleeAction(ped)
                    if isSwinging and not wasSwinging then
                        epLastMeleeAt = now
                        epHandledSwing = false
                        epPendingVehCheckAt = now + 200
                    end
                    wasSwinging = isSwinging
                    if epPendingVehCheckAt > 0 and now >= epPendingVehCheckAt then
                        epPendingVehCheckAt = 0
                        if not epHandledSwing and (now - epLastTriggerAt) > 80 then
                            local hitVeh, hitCoords = findLimbTipVehicleContact(ped)
                            if hitVeh then
                                epLastTriggerAt = now
                                epHandledSwing = true
                                triggerPowerImpact(ped, hitVeh, hitCoords)
                            end
                        end
                    end
                else
                    wasSwinging = false
                    epPendingVehCheckAt = 0
                end
            else
                wasSwinging = false
                epPendingVehCheckAt = 0
            end

            -- Upside down camera
            if TargetToggles.upside_down then
                if not upsideDownCam or not DoesCamExist(upsideDownCam) then
                    upsideDownCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
                    RenderScriptCams(true, false, 0, true, true)
                end
                local camCoord = GetGameplayCamCoord()
                local camRot = GetGameplayCamRot(2)
                local fov = GetGameplayCamFov()
                SetCamCoord(upsideDownCam, camCoord.x, camCoord.y, camCoord.z)
                SetCamRot(upsideDownCam, -camRot.x, 180.0, camRot.z, 2)
                SetCamFov(upsideDownCam, fov)
            end

            -- Invert controls
            if TargetToggles.invert_controls then
                local moveUD = GetControlNormal(0, 31)
                local moveLR = GetControlNormal(0, 30)
                if math.abs(moveUD) > 0.05 or math.abs(moveLR) > 0.05 then
                    DisableControlAction(0, 30, true)
                    DisableControlAction(0, 31, true)
                    local heading = GetEntityHeading(ped)
                    local rad = math.rad(heading)
                    local fwd = vector3(-math.sin(rad), math.cos(rad), 0.0)
                    local right = vector3(math.cos(rad), math.sin(rad), 0.0)
                    local vel = (fwd * (moveUD * 4.5)) + (right * (-moveLR * 4.5))
                    local curVel = GetEntityVelocity(ped)
                    if not IsPedInAnyVehicle(ped, false) then
                        SetEntityVelocity(ped, vel.x, vel.y, curVel.z)
                    end
                end
                if IsPedInAnyVehicle(ped, false) then
                    if IsControlPressed(0, 63) then -- A
                        DisableControlAction(0, 63, true)
                        SetControlNormal(0, 64, 1.0)
                    elseif IsControlPressed(0, 64) then -- D
                        DisableControlAction(0, 64, true)
                        SetControlNormal(0, 63, 1.0)
                    end
                end
            end

            -- Ragdoll loop
            if TargetToggles.ragdoll then
                if not IsPedRagdoll(ped) then
                    SetPedToRagdoll(ped, 1000, 1000, 0, false, false, false)
                end
            end

            -- Force dance
            if TargetToggles.force_dance then
                DisableControlAction(0, 30, true)
                DisableControlAction(0, 31, true)
                DisableControlAction(0, 21, true)
                DisableControlAction(0, 22, true)
                if not IsEntityPlayingAnim(ped, 'anim@amb@nightclub@dancers@solomun_entourage@', 'mi_dance_facedj_17_v1_male^4', 3) then
                    TaskPlayAnim(ped, 'anim@amb@nightclub@dancers@solomun_entourage@', 'mi_dance_facedj_17_v1_male^4', 8.0, -8.0, -1, 1, 0, false, false, false)
                end
            end

            Wait(0)
        end
    end)
end

local function applyBlindfold(state)
    SendNUIMessage({ action = 'setBlindfold', active = state })
    if state then
        if blindfoldProp and DoesEntityExist(blindfoldProp) then
            DeleteEntity(blindfoldProp)
            blindfoldProp = nil
        end
        local candidates = { 'prop_cs_blindfold_01', 'prop_cs_blindfold', 'p_eye_mask_s', 'prop_goggles_01' }
        local modelHash = nil
        for _, m in ipairs(candidates) do
            local h = GetHashKey(m)
            if IsModelInCdimage(h) and IsModelValid(h) then
                modelHash = h
                break
            end
        end
        if modelHash then
            RequestModel(modelHash)
            local timeout = 0
            while not HasModelLoaded(modelHash) and timeout < 50 do
                Wait(20)
                timeout = timeout + 1
            end
            if HasModelLoaded(modelHash) then
                local ped = PlayerPedId()
                local pos = GetEntityCoords(ped)
                blindfoldProp = CreateObject(modelHash, pos.x, pos.y, pos.z, true, true, false)
                local bone = GetPedBoneIndex(ped, 31086) -- SKEL_Head
                AttachEntityToEntity(blindfoldProp, ped, bone, 0.03, 0.085, 0.0, 0.0, 90.0, 0.0, true, true, false, true, 1, true)
                SetModelAsNoLongerNeeded(modelHash)
            end
        end
    else
        if blindfoldProp and DoesEntityExist(blindfoldProp) then
            DeleteEntity(blindfoldProp)
            blindfoldProp = nil
        end
    end
end

RegisterNetEvent('prae_troll:applyPlayerToggle', function(key, state)
    TargetToggles[key] = state == true
    local ped = PlayerPedId()

    if key == 'blindfold' then
        applyBlindfold(state)
    elseif key == 'upside_down' then
        if not state and upsideDownCam and DoesCamExist(upsideDownCam) then
            RenderScriptCams(false, false, 0, true, true)
            DestroyCam(upsideDownCam, false)
            upsideDownCam = nil
        end
    elseif key == 'one_punch' then
        local dmg = state and 9999.0 or 1.0
        SetWeaponDamageModifier(`WEAPON_UNARMED`, dmg)
        SetPlayerMeleeWeaponDamageModifier(PlayerId(), dmg)
    elseif key == 'explosive_punch' and not state then
        SetEntityProofs(ped, false, false, false, false, false, false, false, false)
        SetPedCanRagdoll(ped, true)
    elseif key == 'drunk' then
        if state then
            SetTimecycleModifier('spectator5')
            SetTimecycleModifierStrength(0.9)
            ShakeGameplayCam('DRUNK_SHAKE', 1.5)
            RequestAnimSet('move_m@drunk@verydrunk')
            local t = 0
            while not HasAnimSetLoaded('move_m@drunk@verydrunk') and t < 50 do Wait(20) t = t + 1 end
            SetPedMovementClipset(ped, 'move_m@drunk@verydrunk', 1.0)
        else
            ClearTimecycleModifier()
            StopGameplayCamShaking(true)
            ResetPedMovementClipset(ped, 0.5)
        end
    elseif key == 'force_dance' then
        if state then
            RequestAnimDict('anim@amb@nightclub@dancers@solomun_entourage@')
            local t = 0
            while not HasAnimDictLoaded('anim@amb@nightclub@dancers@solomun_entourage@') and t < 50 do Wait(20) t = t + 1 end
            TaskPlayAnim(ped, 'anim@amb@nightclub@dancers@solomun_entourage@', 'mi_dance_facedj_17_v1_male^4', 8.0, -8.0, -1, 1, 0, false, false, false)
        else
            ClearPedTasks(ped)
        end
    elseif key == 'screen_trip' then
        if state then
            SetTimecycleModifier('DrugsDrivingIn')
            SetTimecycleModifierStrength(1.0)
        else
            ClearTimecycleModifier()
        end
    end

    if state then
        startPlayerEffectLoop()
    end
end)

-- =========================================================================
-- TARGET PLAYER: ONE-SHOT ACTIONS
-- =========================================================================
local function saveAppearanceBeforeMorph()
    if savedSkin or savedModel then return end
    savedModel = GetEntityModel(PlayerPedId())
    TriggerEvent('skinchanger:getSkin', function(skin)
        savedSkin = skin
    end)
end

RegisterNetEvent('prae_troll:executePlayerAction', function(action, payload)
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)

    if action == 'morph' and payload and payload.model then
        saveAppearanceBeforeMorph()
        local hash = GetHashKey(payload.model)
        if IsModelInCdimage(hash) and IsModelValid(hash) then
            RequestModel(hash)
            local t = 0
            while not HasModelLoaded(hash) and t < 100 do Wait(25) t = t + 1 end
            if HasModelLoaded(hash) then
                SetPlayerModel(PlayerId(), hash)
                SetModelAsNoLongerNeeded(hash)
            end
        end

    elseif action == 'restore_morph' then
        if savedSkin then
            TriggerEvent('skinchanger:loadSkin', savedSkin)
            savedSkin = nil
            savedModel = nil
        elseif savedModel then
            RequestModel(savedModel)
            local t = 0
            while not HasModelLoaded(savedModel) and t < 100 do Wait(25) t = t + 1 end
            if HasModelLoaded(savedModel) then
                SetPlayerModel(PlayerId(), savedModel)
                SetModelAsNoLongerNeeded(savedModel)
                savedModel = nil
            end
        else
            TriggerEvent('esx_skin:resetFirstSpawn')
        end

    elseif action == 'fire' then
        StartEntityFire(ped)
        SetTimeout(6000, function()
            StopEntityFire(PlayerPedId())
        end)

    elseif action == 'lightning' then
        ForceLightningFlash()
        AddExplosion(pos.x, pos.y, pos.z, 29, 0.0, true, false, 1.5)
        SetPedToRagdoll(ped, 2500, 2500, 0, false, false, false)

    elseif action == 'launch' then
        SetPedToRagdoll(ped, 4000, 4000, 0, false, false, false)
        SetEntityVelocity(ped, 0.0, 0.0, 45.0)

    elseif action == 'slap' then
        SetPedToRagdoll(ped, 2000, 2000, 0, false, false, false)
        local rx = (math.random() - 0.5) * 24.0
        local ry = (math.random() - 0.5) * 24.0
        SetEntityVelocity(ped, rx, ry, 10.0)

    elseif action == 'cage' then
        for _, p in ipairs(cageProps) do
            if DoesEntityExist(p) then DeleteEntity(p) end
        end
        cageProps = {}
        local wallModel = `prop_fnclink_02a`
        RequestModel(wallModel)
        local t = 0
        while not HasModelLoaded(wallModel) and t < 60 do Wait(20) t = t + 1 end
        if HasModelLoaded(wallModel) then
            local offsets = {
                { x = 0.0, y = 1.6, h = 0.0 },
                { x = 0.0, y = -1.6, h = 180.0 },
                { x = 1.6, y = 0.0, h = 90.0 },
                { x = -1.6, y = 0.0, h = 270.0 }
            }
            for _, o in ipairs(offsets) do
                local obj = CreateObject(wallModel, pos.x + o.x, pos.y + o.y, pos.z - 1.0, true, true, false)
                SetEntityHeading(obj, o.h)
                FreezeEntityPosition(obj, true)
                cageProps[#cageProps + 1] = obj
            end
            SetModelAsNoLongerNeeded(wallModel)
        end

    elseif action == 'remove_cage' then
        for _, p in ipairs(cageProps) do
            if DoesEntityExist(p) then DeleteEntity(p) end
        end
        cageProps = {}

    elseif action == 'spawn_attacker' then
        local m = `s_m_y_clown_01`
        RequestModel(m)
        local t = 0
        while not HasModelLoaded(m) and t < 60 do Wait(20) t = t + 1 end
        if HasModelLoaded(m) then
            for i = 1, 2 do
                local spawnPos = pos + vector3(math.cos(i * 2.0) * 5.0, math.sin(i * 2.0) * 5.0, 0.0)
                local attacker = CreatePed(4, m, spawnPos.x, spawnPos.y, spawnPos.z, 0.0, true, false)
                GiveWeaponToPed(attacker, `WEAPON_BAT`, 1, false, true)
                SetPedCombatAttributes(attacker, 46, true)
                TaskCombatPed(attacker, ped, 0, 16)
            end
            SetModelAsNoLongerNeeded(m)
        end

    elseif action == 'sound' then
        local sType = payload and payload.sound or 'siren'
        if sType == 'explosion' then
            PlaySoundFrontend(-1, 'Explosion_Countdown', 'GTAO_FM_Events_Soundset', true)
        elseif sType == 'wasted' then
            PlaySoundFrontend(-1, 'Bed', 'WastedSounds', true)
        else
            PlaySoundFrontend(-1, 'TIMER_STOP', 'HUD_MINI_GAME_SOUNDSET', true)
        end

    elseif action == 'strip' then
        saveAppearanceBeforeMorph()
        SetPedComponentVariation(ped, 11, 15, 0, 0) -- Torso
        SetPedComponentVariation(ped, 8, 15, 0, 0)  -- Undershirt
        SetPedComponentVariation(ped, 3, 15, 0, 0)  -- Arms
        SetPedComponentVariation(ped, 4, 21, 0, 0)  -- Underwear pants
        SetPedComponentVariation(ped, 6, 34, 0, 0)  -- Barefoot

    elseif action == 'clear_all' then
        for k in pairs(TargetToggles) do
            TargetToggles[k] = false
        end
        applyBlindfold(false)
        if upsideDownCam and DoesCamExist(upsideDownCam) then
            RenderScriptCams(false, false, 0, true, true)
            DestroyCam(upsideDownCam, false)
            upsideDownCam = nil
        end
        SetWeaponDamageModifier(`WEAPON_UNARMED`, 1.0)
        SetPlayerMeleeWeaponDamageModifier(PlayerId(), 1.0)
        ClearTimecycleModifier()
        StopGameplayCamShaking(true)
        ResetPedMovementClipset(ped, 0.5)
        ClearPedTasks(ped)
        StopEntityFire(ped)
        for _, p in ipairs(cageProps) do
            if DoesEntityExist(p) then DeleteEntity(p) end
        end
        cageProps = {}
        if savedSkin then
            TriggerEvent('skinchanger:loadSkin', savedSkin)
            savedSkin = nil
            savedModel = nil
        end
    end
end)

-- =========================================================================
-- POSSESS SYSTEM (สิงร่าง: เป้าหมายพูดได้ แต่ขยับตัวไม่ได้)
-- =========================================================================
RegisterNetEvent('prae_troll:setPossessedTarget', function(active)
    isPossessedTarget = active == true
    local ped = PlayerPedId()

    if isPossessedTarget then
        CreateThread(function()
            while isPossessedTarget do
                Wait(0)
                -- Disable all movement/action controls EXCEPT Push-To-Talk (249), Chat (245), Pause (200)
                DisableAllControlActions(0)
                EnableControlAction(0, 249, true) -- INPUT_PUSH_TO_TALK
                EnableControlAction(0, 245, true) -- INPUT_MP_TEXT_CHAT_ALL
                EnableControlAction(0, 200, true) -- Pause
            end
            ClearPedTasks(PlayerPedId())
        end)
    else
        ClearPedTasks(ped)
    end
end)

RegisterNetEvent('prae_troll:applyPossessInput', function(input)
    if not isPossessedTarget or not input then return end
    local ped = PlayerPedId()
    SetEntityHeading(ped, input.heading)

    if math.abs(input.moveX) > 0.1 or math.abs(input.moveY) > 0.1 then
        local rad = math.rad(input.heading)
        local fwd = vector3(-math.sin(rad), math.cos(rad), 0.0)
        local right = vector3(math.cos(rad), math.sin(rad), 0.0)
        local speed = input.sprint and 6.2 or 2.8
        local dir = (fwd * input.moveY) + (right * input.moveX)
        local len = #dir
        if len > 0.01 then dir = dir / len end
        local targetCoord = GetEntityCoords(ped) + (dir * 3.0)
        TaskGoStraightToCoord(ped, targetCoord.x, targetCoord.y, targetCoord.z, speed, 500, input.heading, 0.0)
    else
        ClearPedTasks(ped)
    end

    if input.jump and not IsPedJumping(ped) and not IsPedFalling(ped) then
        TaskJump(ped, false)
    end
end)

RegisterNetEvent('prae_troll:startPossessAdmin', function(targetId, targetCoords)
    if isPossessingAdmin then return end
    closeTrollMenu()
    isPossessingAdmin = true
    possessTargetId = targetId

    local adminPed = PlayerPedId()
    adminSavedCoords = GetEntityCoords(adminPed)
    SetEntityVisible(adminPed, false, false)
    SetEntityCollision(adminPed, false, false)
    FreezeEntityPosition(adminPed, true)
    SetEntityCoordsNoOffset(adminPed, targetCoords.x, targetCoords.y, targetCoords.z + 5.0, false, false, false)

    possessCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    RenderScriptCams(true, true, 300, true, true)
    SendNUIMessage({ action = 'setControlHud', active = true, mode = 'POSSESS' })

    CreateThread(function()
        local yaw = 0.0
        local pitch = -15.0
        local lastSync = 0

        while isPossessingAdmin do
            Wait(0)
            local pIdx = GetPlayerFromServerId(possessTargetId)
            local tPed = pIdx ~= -1 and GetPlayerPed(pIdx) or 0

            if tPed ~= 0 and DoesEntityExist(tPed) then
                local tPos = GetEntityCoords(tPed)
                SetEntityCoordsNoOffset(adminPed, tPos.x, tPos.y, tPos.z + 4.0, false, false, false)

                DisableAllControlActions(0)
                EnableControlAction(0, 249, true)

                yaw = yaw - (GetDisabledControlNormal(0, 1) * 5.0)
                pitch = math.max(-65.0, math.min(45.0, pitch - (GetDisabledControlNormal(0, 2) * 4.0)))

                local radY = math.rad(yaw)
                local radP = math.rad(pitch)
                local camDist = 3.6
                local camOffset = vector3(
                    math.sin(radY) * math.cos(radP) * camDist,
                    -math.cos(radY) * math.cos(radP) * camDist,
                    1.2 - math.sin(radP) * camDist
                )
                SetCamCoord(possessCam, tPos.x + camOffset.x, tPos.y + camOffset.y, tPos.z + camOffset.z)
                PointCamAtCoord(possessCam, tPos.x, tPos.y, tPos.z + 0.6)

                local now = GetGameTimer()
                if now - lastSync >= 60 then
                    lastSync = now
                    local moveY = (IsDisabledControlPressed(0, 32) and 1.0 or 0.0) - (IsDisabledControlPressed(0, 33) and 1.0 or 0.0)
                    local moveX = (IsDisabledControlPressed(0, 35) and 1.0 or 0.0) - (IsDisabledControlPressed(0, 34) and 1.0 or 0.0)
                    TriggerServerEvent('prae_troll:possessInput', possessTargetId, {
                        heading = (yaw + 360.0) % 360.0,
                        moveX = moveX,
                        moveY = moveY,
                        sprint = IsDisabledControlPressed(0, 21),
                        jump = IsDisabledControlPressed(0, 22)
                    })
                end
            end

            if IsDisabledControlJustPressed(0, Config.ExitModeKey) then
                TriggerServerEvent('prae_troll:togglePossess', possessTargetId, false)
                break
            end
        end
    end)
end)

RegisterNetEvent('prae_troll:stopPossessAdmin', function()
    if not isPossessingAdmin then return end
    isPossessingAdmin = false
    possessTargetId = nil
    SendNUIMessage({ action = 'setControlHud', active = false })

    if possessCam and DoesCamExist(possessCam) then
        RenderScriptCams(false, true, 300, true, true)
        DestroyCam(possessCam, false)
        possessCam = nil
    end

    local adminPed = PlayerPedId()
    FreezeEntityPosition(adminPed, false)
    SetEntityCollision(adminPed, true, true)
    SetEntityVisible(adminPed, true, false)
    if adminSavedCoords then
        SetEntityCoordsNoOffset(adminPed, adminSavedCoords.x, adminSavedCoords.y, adminSavedCoords.z, false, false, false)
        adminSavedCoords = nil
    end
end)

-- =========================================================================
-- VEHICLE TROLLS: TOGGLES & ACTIONS
-- =========================================================================
local vehEffectThreadRunning = false

local function startVehicleEffectLoop()
    if vehEffectThreadRunning then return end
    vehEffectThreadRunning = true

    CreateThread(function()
        local hue = 0
        while true do
            local anyVehActive = false
            for _, t in pairs(ActiveVehicleToggles) do
                for _, v in pairs(t) do
                    if v then anyVehActive = true break end
                end
                if anyVehActive then break end
            end
            for _, npcData in pairs(NpcDrivers) do
                if npcData.active then anyVehActive = true break end
            end
            for _, locked in pairs(RemoteLockedVehicles) do
                if locked then anyVehActive = true break end
            end

            if not anyVehActive then
                vehEffectThreadRunning = false
                break
            end

            local ped = PlayerPedId()
            local playerVeh = GetVehiclePedIsIn(ped, false)
            local playerVehNet = (playerVeh ~= 0 and DoesEntityExist(playerVeh)) and NetworkGetNetworkIdFromEntity(playerVeh) or nil

            -- Lock exit if NPC is driving or Remote Control is active
            if playerVehNet then
                if (NpcDrivers[playerVehNet] and NpcDrivers[playerVehNet].active) or RemoteLockedVehicles[playerVehNet] then
                    DisableControlAction(0, 75, true) -- INPUT_VEH_EXIT
                    DisableControlAction(0, 23, true) -- INPUT_ENTER
                    if RemoteLockedVehicles[playerVehNet] then
                        DisableControlAction(0, 71, true)
                        DisableControlAction(0, 72, true)
                        DisableControlAction(0, 59, true)
                        DisableControlAction(0, 76, true)
                    end
                end
            end

            hue = (hue + 3) % 360

            for netId, t in pairs(ActiveVehicleToggles) do
                if NetworkDoesNetworkIdExist(netId) then
                    local veh = NetworkGetEntityFromNetworkId(netId)
                    if veh ~= 0 and DoesEntityExist(veh) then
                        local isDriver = (playerVeh == veh and GetPedInVehicleSeat(veh, -1) == ped)
                        local isOwner = NetworkHasControlOfEntity(veh)

                        if isDriver then
                            if t.jump and IsControlJustPressed(0, 22) then
                                local v = GetEntityVelocity(veh)
                                SetEntityVelocity(veh, v.x, v.y, v.z + 12.5)
                            end
                            if t.rocket and IsControlPressed(0, 21) then
                                local fwd = GetEntityForwardVector(veh)
                                local v = GetEntityVelocity(veh)
                                SetEntityVelocity(veh, v.x + fwd.x * 1.4, v.y + fwd.y * 1.4, v.z + fwd.z * 0.4)
                                SetVehicleBoostActive(veh, true)
                            end
                            if t.dash and IsControlJustPressed(0, 38) then
                                SetVehicleForwardSpeed(veh, GetEntitySpeed(veh) + 28.0)
                            end
                            if t.no_brakes then
                                DisableControlAction(0, 72, true)
                                DisableControlAction(0, 76, true)
                            end
                            if t.lock_doors then
                                DisableControlAction(0, 75, true)
                            end
                        end

                        if isOwner or isDriver then
                            if t.rainbow then
                                local r = math.floor(math.sin(math.rad(hue)) * 127 + 128)
                                local g = math.floor(math.sin(math.rad(hue + 120)) * 127 + 128)
                                local b = math.floor(math.sin(math.rad(hue + 240)) * 127 + 128)
                                SetVehicleCustomPrimaryColour(veh, r, g, b)
                                SetVehicleCustomSecondaryColour(veh, r, g, b)
                            end
                            if t.spin then
                                SetEntityAngularVelocity(veh, 0.0, 0.0, 10.0)
                            end
                            if t.horn_spam then
                                StartVehicleHorn(veh, 150, `HELDDOWN`, false)
                            end
                        end
                    end
                end
            end

            local sleep = 200
            for _, t in pairs(ActiveVehicleToggles) do
                if t.rainbow or t.rocket or t.jump or t.spin or t.horn_spam then
                    sleep = 0
                    break
                end
            end
            Wait(sleep)
        end
    end)
end

RegisterNetEvent('prae_troll:applyVehicleToggle', function(vehNetId, key, state)
    if not ActiveVehicleToggles[vehNetId] then
        ActiveVehicleToggles[vehNetId] = {}
    end
    ActiveVehicleToggles[vehNetId][key] = state == true

    if NetworkDoesNetworkIdExist(vehNetId) then
        local veh = NetworkGetEntityFromNetworkId(vehNetId)
        if veh ~= 0 and DoesEntityExist(veh) and NetworkHasControlOfEntity(veh) then
            if key == 'low_gravity' then
                SetVehicleGravityAmount(veh, state and 1.5 or 9.8)
            elseif key == 'lock_doors' then
                SetVehicleDoorsLocked(veh, state and 4 or 1)
            elseif key == 'horn_spam' then
                SetVehicleAlarm(veh, state)
            end
        end
    end

    if state then
        startVehicleEffectLoop()
    end
end)

RegisterNetEvent('prae_troll:executeVehicleAction', function(vehNetId, action, _, ownerSrc)
    if not NetworkDoesNetworkIdExist(vehNetId) then return end
    local veh = NetworkGetEntityFromNetworkId(vehNetId)
    if veh == 0 or not DoesEntityExist(veh) then return end

    if action == 'clear_all_veh' then
        ActiveVehicleToggles[vehNetId] = nil
        SetVehicleGravityAmount(veh, 9.8)
        SetVehicleDoorsLocked(veh, 1)
        SetVehicleAlarm(veh, false)
        return
    end

    if action == 'eject_all' then
        local ped = PlayerPedId()
        if GetVehiclePedIsIn(ped, false) == veh then
            TaskLeaveVehicle(ped, veh, 4160)
        end
        return
    end

    if GetPlayerServerId(PlayerId()) ~= ownerSrc and not NetworkHasControlOfEntity(veh) then
        return
    end

    NetworkRequestControlOfEntity(veh)

    if action == 'pop_tires' then
        for i = 0, 5 do
            SetVehicleTyreBurst(veh, i, true, 1000.0)
        end
    elseif action == 'launch_veh' then
        local v = GetEntityVelocity(veh)
        SetEntityVelocity(veh, v.x, v.y, 38.0)
    elseif action == 'kill_engine' then
        SetVehicleEngineHealth(veh, 0.0)
        SetVehicleEngineOn(veh, false, true, true)
    elseif action == 'repair_veh' then
        SetVehicleFixed(veh)
        SetVehicleDeformationFixed(veh)
        SetVehicleUndriveable(veh, false)
        SetVehicleEngineOn(veh, true, true, false)
    elseif action == 'pop_doors' then
        for i = 0, 5 do
            SetVehicleDoorBroken(veh, i, false)
        end
    end
end)

-- =========================================================================
-- NPC DRIVER SYSTEM (ขับวนรอบเมือง หรือ ขับไปจุดหมายแล้วดีดผู้เล่นลงรถ)
-- =========================================================================
RegisterNetEvent('prae_troll:npcDriveClientStart', function(vehNetId, destData, ownerSrc)
    NpcDrivers[vehNetId] = NpcDrivers[vehNetId] or {}
    NpcDrivers[vehNetId].active = true
    startVehicleEffectLoop()

    if GetPlayerServerId(PlayerId()) ~= ownerSrc then return end
    if not NetworkDoesNetworkIdExist(vehNetId) then return end
    local veh = NetworkGetEntityFromNetworkId(vehNetId)
    if veh == 0 or not DoesEntityExist(veh) then return end

    NetworkRequestControlOfEntity(veh)

    -- If someone is in driver seat (-1), move them to passenger seat
    local curDriver = GetPedInVehicleSeat(veh, -1)
    if curDriver ~= 0 then
        local freeSeat = nil
        for s = 0, GetVehicleMaxNumberOfPassengers(veh) - 1 do
            if IsVehicleSeatFree(veh, s) then
                freeSeat = s
                break
            end
        end
        if freeSeat then
            SetPedIntoVehicle(curDriver, veh, freeSeat)
        else
            TaskLeaveVehicle(curDriver, veh, 16)
            Wait(150)
        end
    end

    local npcModel = `s_m_y_blackops_01`
    RequestModel(npcModel)
    local t = 0
    while not HasModelLoaded(npcModel) and t < 60 do Wait(20) t = t + 1 end
    if not HasModelLoaded(npcModel) then return end

    local vPos = GetEntityCoords(veh)
    local npc = CreatePed(4, npcModel, vPos.x, vPos.y, vPos.z + 1.0, 0.0, true, false)
    SetBlockingOfNonTemporaryEvents(npc, true)
    SetPedIntoVehicle(npc, veh, -1)
    SetVehicleEngineOn(veh, true, true, false)
    SetDriverAbility(npc, 1.0)
    SetDriverAggressiveness(npc, 1.0)
    SetModelAsNoLongerNeeded(npcModel)

    NpcDrivers[vehNetId].npc = npc

    -- 786475 = normal pathing & obstacle avoidance WITHOUT stopping at traffic lights (786603 - 128)
    local ignoreLightsStyle = 786475

    if destData and destData.coords then
        local c = destData.coords
        TaskVehicleDriveToCoordLongrange(npc, veh, c.x, c.y, c.z, 55.0, ignoreLightsStyle, 15.0)
        CreateThread(function()
            while NpcDrivers[vehNetId] and NpcDrivers[vehNetId].active and DoesEntityExist(veh) and DoesEntityExist(npc) do
                local dist = #(GetEntityCoords(veh) - vector3(c.x, c.y, c.z))
                if dist < 20.0 then
                    SetVehicleHandbrake(veh, true)
                    TaskVehicleTempAction(npc, veh, 27, 1500)
                    Wait(1000)
                    NpcDrivers[vehNetId].active = false
                    TriggerServerEvent('prae_troll:actionVehicleTroll', vehNetId, 'eject_all')
                    Wait(1200)
                    if DoesEntityExist(npc) then DeleteEntity(npc) end
                    SetVehicleHandbrake(veh, false)
                    TriggerServerEvent('prae_troll:npcDriveFinished', vehNetId)
                    break
                end
                Wait(500)
            end
        end)
    else
        TaskVehicleDriveWander(npc, veh, 45.0, ignoreLightsStyle)
    end
end)

RegisterNetEvent('prae_troll:npcDriveClientStop', function(vehNetId)
    if NpcDrivers[vehNetId] then
        NpcDrivers[vehNetId].active = false
        local npc = NpcDrivers[vehNetId].npc
        if npc and DoesEntityExist(npc) then
            ClearPedTasks(npc)
            DeleteEntity(npc)
        end
        NpcDrivers[vehNetId].npc = nil
    end
end)

-- =========================================================================
-- REMOTE CONTROL VEHICLE (แอดมินคุมรถเอง + เห็นจอปกติเหมือนคนขับ)
-- =========================================================================
RegisterNetEvent('prae_troll:remoteDriveOccupantLock', function(vehNetId, locked)
    RemoteLockedVehicles[vehNetId] = locked == true
    if locked then
        startVehicleEffectLoop()
    end
end)

RegisterNetEvent('prae_troll:applyRemoteDriveInput', function(vehNetId, ctrl)
    if not NetworkDoesNetworkIdExist(vehNetId) then return end
    local veh = NetworkGetEntityFromNetworkId(vehNetId)
    if veh == 0 or not DoesEntityExist(veh) then return end

    NetworkRequestControlOfEntity(veh)
    SetVehicleEngineOn(veh, true, true, false)

    if ctrl.handbrake then
        SetVehicleHandbrake(veh, true)
    else
        SetVehicleHandbrake(veh, false)
    end

    local fwd = GetEntityForwardVector(veh)
    local vel = GetEntityVelocity(veh)
    if ctrl.throttle > 0.1 then
        SetEntityVelocity(veh, vel.x + fwd.x * 0.9, vel.y + fwd.y * 0.9, vel.z)
    elseif ctrl.throttle < -0.1 then
        SetEntityVelocity(veh, vel.x - fwd.x * 0.7, vel.y - fwd.y * 0.7, vel.z)
    end

    if math.abs(ctrl.steer) > 0.1 then
        local h = GetEntityHeading(veh)
        SetEntityHeading(veh, h + (ctrl.steer * 2.5))
    end
end)

RegisterNetEvent('prae_troll:startRemoteDriveAdmin', function(vehNetId, vehCoords)
    if isRemoteDriving then return end
    closeTrollMenu()
    isRemoteDriving = true
    remoteVehNetId = vehNetId

    local adminPed = PlayerPedId()
    remoteAdminSavedCoords = GetEntityCoords(adminPed)
    SetEntityVisible(adminPed, false, false)
    SetEntityCollision(adminPed, false, false)
    FreezeEntityPosition(adminPed, true)
    SetEntityCoordsNoOffset(adminPed, vehCoords.x, vehCoords.y, vehCoords.z + 8.0, false, false, false)

    remoteCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    RenderScriptCams(true, true, 300, true, true)
    SendNUIMessage({ action = 'setControlHud', active = true, mode = 'REMOTE_DRIVE' })

    CreateThread(function()
        local lastSync = 0
        while isRemoteDriving do
            Wait(0)
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true)

            if NetworkDoesNetworkIdExist(remoteVehNetId) then
                local veh = NetworkGetEntityFromNetworkId(remoteVehNetId)
                if veh ~= 0 and DoesEntityExist(veh) then
                    local vPos = GetEntityCoords(veh)
                    local fwd = GetEntityForwardVector(veh)
                    SetEntityCoordsNoOffset(adminPed, vPos.x, vPos.y, vPos.z + 8.0, false, false, false)

                    -- Normal driver chase camera behind vehicle
                    local camPos = vPos - (fwd * 6.5) + vector3(0.0, 0.0, 2.4)
                    SetCamCoord(remoteCam, camPos.x, camPos.y, camPos.z)
                    PointCamAtCoord(remoteCam, vPos.x + fwd.x * 3.0, vPos.y + fwd.y * 3.0, vPos.z + 0.8)

                    local now = GetGameTimer()
                    if now - lastSync >= 40 then
                        lastSync = now
                        local throttle = (IsDisabledControlPressed(0, 71) and 1.0 or 0.0) - (IsDisabledControlPressed(0, 72) and 1.0 or 0.0)
                        local steer = (IsDisabledControlPressed(0, 34) and 1.0 or 0.0) - (IsDisabledControlPressed(0, 35) and 1.0 or 0.0)
                        local handbrake = IsDisabledControlPressed(0, 76) or IsDisabledControlPressed(0, 22)
                        TriggerServerEvent('prae_troll:remoteDriveInput', remoteVehNetId, {
                            throttle = throttle,
                            steer = steer,
                            handbrake = handbrake
                        })
                    end
                end
            end

            if IsDisabledControlJustPressed(0, Config.ExitModeKey) then
                TriggerServerEvent('prae_troll:toggleRemoteDrive', remoteVehNetId, false)
                break
            end
        end
    end)
end)

RegisterNetEvent('prae_troll:stopRemoteDriveAdmin', function()
    if not isRemoteDriving then return end
    isRemoteDriving = false
    remoteVehNetId = nil
    SendNUIMessage({ action = 'setControlHud', active = false })

    if remoteCam and DoesCamExist(remoteCam) then
        RenderScriptCams(false, true, 300, true, true)
        DestroyCam(remoteCam, false)
        remoteCam = nil
    end

    local adminPed = PlayerPedId()
    FreezeEntityPosition(adminPed, false)
    SetEntityCollision(adminPed, true, true)
    SetEntityVisible(adminPed, true, false)
    if remoteAdminSavedCoords then
        SetEntityCoordsNoOffset(adminPed, remoteAdminSavedCoords.x, remoteAdminSavedCoords.y, remoteAdminSavedCoords.z, false, false, false)
        remoteAdminSavedCoords = nil
    end
end)
