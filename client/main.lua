local tabletDict = 'amb@code_human_in_bus_passenger_idles@female@tablet@idle_a'
local tabletProp = nil

local function startTabletAnim()
    local ped = cache.ped
    lib.requestAnimDict(tabletDict)
    TaskPlayAnim(ped, tabletDict, 'idle_a', 3.0, -8.0, -1, 49, 0, false, false, false)

    local model = `prop_cs_tablet`
    lib.requestModel(model)
    tabletProp = CreateObject(model, GetEntityCoords(ped), true, true, false)
    local bone = GetPedBoneIndex(ped, 28422)
    AttachEntityToEntity(tabletProp, ped, bone, -0.05, 0.0, 0.0, 0.0, -90.0, 0.0, true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(model)
end

local function stopTabletAnim()
    ClearPedTasks(cache.ped)
    if tabletProp and DoesEntityExist(tabletProp) then DeleteEntity(tabletProp) end
    tabletProp = nil
end

local function closeMenu()
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    stopTabletAnim()
end

local function openMenu()
    if not lib.callback.await('m3_bossmenu:isBoss', false) then
        return lib.notify({ description = 'Only the company boss can open this.', type = 'error' })
    end
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open' })
    startTabletAnim()
end

exports('openBossMenu', openMenu)

RegisterCommand(Config.AdminCommand or 'groupmanager', function()
    if not lib.callback.await('m3_bossmenu:admin:isAdmin', false) then
        return lib.notify({ description = 'You do not have permission for this.', type = 'error' })
    end
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'openAdmin' })
    startTabletAnim()
end, false)


local bossGroup = nil

CreateThread(function()
    while true do
        bossGroup = lib.callback.await('m3_bossmenu:getBossGroup', false) or nil
        Wait(5000)
    end
end)

local points = {}

local function destroyPoints()
    for _, p in ipairs(points) do
        pcall(function() p:remove() end)
    end
    points = {}
end

local function buildPoints(locs)
    destroyPoints()
    for _, loc in ipairs(locs or {}) do
        local point = lib.points.new({ coords = vec3(loc.x, loc.y, loc.z), distance = 2.5 })
        local shown = false

        local function hide()
            if shown then lib.hideTextUI(); shown = false end
        end

        function point:onExit() hide() end

        function point:nearby()
            if bossGroup ~= loc.group then return hide() end

            if not shown then
                lib.showTextUI('[E] ' .. (loc.label or 'Open bossmenu'), { icon = 'briefcase' })
                shown = true
            end

            if IsControlJustReleased(0, Config.Key or 38) then
                hide()
                openMenu()
            end
        end

        points[#points + 1] = point
    end
end

CreateThread(function()
    buildPoints(lib.callback.await('m3_bossmenu:getLocations', false) or {})
end)

RegisterNetEvent('m3_bossmenu:locationsUpdated', function(locs)
    buildPoints(locs)
end)

RegisterNUICallback('close', function(_, cb)
    SetNuiFocus(false, false)
    stopTabletAnim()
    cb('ok')
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then
        if tabletProp and DoesEntityExist(tabletProp) then DeleteEntity(tabletProp) end
        SetNuiFocus(false, false)
    end
end)


local selecting = false

local function runSelector(items, title, onPick)
    if selecting then return end
    if not items or #items == 0 then
        return lib.notify({ description = 'Nobody nearby', type = 'error' })
    end

    local index = 1
    selecting = true

    local function showUI()
        lib.showTextUI(('%s'):format(items[index].label), { position = 'right-center', icon = 'list' })
    end
    showUI()

    CreateThread(function()
        while selecting do
            local c = items[index] and items[index].coords()
            if c then
                DrawMarker(2, c.x, c.y, c.z, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0,
                    0.35, 0.35, 0.35, 30, 130, 255, 200, true, true, 2, false, nil, nil, false)
            end

            DisableControlAction(0, 174, true)
            DisableControlAction(0, 175, true)
            DisableControlAction(0, 176, true)
            DisableControlAction(0, 177, true)

            if IsDisabledControlJustPressed(0, 174) then
                index = index - 1; if index < 1 then index = #items end; showUI()
            elseif IsDisabledControlJustPressed(0, 175) then
                index = index + 1; if index > #items then index = 1 end; showUI()
            elseif IsDisabledControlJustPressed(0, 176) then
                selecting = false; lib.hideTextUI(); onPick(items[index].value); return
            elseif IsDisabledControlJustPressed(0, 177) then
                selecting = false; lib.hideTextUI(); return
            end

            Wait(0)
        end
    end)
end

local function selectNearbyPlayer(onPick)
    local players = lib.getNearbyPlayers(GetEntityCoords(cache.ped), Config.NearbyDistance, false)
    local items = {}
    for i, p in ipairs(players) do
        local sid, ped = GetPlayerServerId(p.id), p.ped
        items[#items + 1] = {
            label = ('Player #%d'):format(i),
            coords = function() return GetEntityCoords(ped) + vec3(0.0, 0.0, 1.2) end,
            value = sid,
        }
    end
    runSelector(items, '', onPick)
end


RegisterNUICallback('hire', function(_, cb)
    cb('ok')
    closeMenu()
    Wait(150)
    selectNearbyPlayer(function(serverId)
        TriggerServerEvent('m3_bossmenu:hire', serverId)
    end)
end)


local labelCache = {}
local function vehLabel(model)
    if not model then return 'Unknown' end
    local hash = tonumber(model) or model
    if labelCache[hash] then return labelCache[hash] end

    local display = GetDisplayNameFromVehicleModel(hash)
    local label = GetLabelText(display)
    if not label or label == 'NULL' or label == '' then label = display end
    if not label or label == '' then label = tostring(model) end

    labelCache[hash] = label
    return label
end

RegisterNUICallback('vehicles', function(data, cb)
    local res = lib.callback.await('m3_bossmenu:vehicles', false, data)
    if res and res.list then
        for _, v in ipairs(res.list) do v.modelName = vehLabel(v.model) end
    end
    cb(res)
end)

local function bridge(event)
    RegisterNUICallback(event, function(data, cb)
        cb(lib.callback.await('m3_bossmenu:' .. event, false, data))
    end)
end

for _, e in ipairs({
    'overview', 'employees', 'setGrade', 'fire',
    'setVehicleGrade', 'invoices', 'setAccountRole', 'announce',
    'settings', 'renameCompany', 'renameGrade',
    'payroll', 'setPayroll', 'setSalary',
}) do
    bridge(e)
end

RegisterNUICallback('setAccountNumber', function(data, cb)
    local ok, err = lib.callback.await('m3_bossmenu:setAccountNumber', false, data)
    cb({ ok = ok, err = err })
end)

RegisterNUICallback('setEmployeeAccount', function(data, cb)
    local ok, err = lib.callback.await('m3_bossmenu:setEmployeeAccount', false, data)
    cb({ ok = ok, err = err })
end)

RegisterNUICallback('payNow', function(data, cb)
    local ok, msg = lib.callback.await('m3_bossmenu:payNow', false, data)
    cb({ ok = ok, err = msg })
end)

RegisterNUICallback('myCoords', function(_, cb)
    local c = GetEntityCoords(cache.ped)
    cb({ x = math.floor(c.x * 100) / 100, y = math.floor(c.y * 100) / 100, z = math.floor(c.z * 100) / 100 })
end)

local function adminBridge(event)
    RegisterNUICallback('admin_' .. event, function(data, cb)
        local ok, err = lib.callback.await('m3_bossmenu:admin:' .. event, false, data)
        cb({ ok = ok, err = err })
    end)
end

for _, e in ipairs({
    'groups', 'createGroup', 'deleteGroup', 'groupDetail',
    'renameGrade', 'setGradeRole', 'addGrade', 'deleteGrade',
    'setLocation', 'assignPlayer',
}) do
    adminBridge(e)
end
