local function notify(source, msg, type)
    TriggerClientEvent('ox_lib:notify', source, { title = 'Company', description = msg, type = type or 'inform' })
end

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `m3_bossmenu_payroll` (
        `group` VARCHAR(50) NOT NULL, `enabled` TINYINT(1) NOT NULL DEFAULT 0,
        `intervalMin` INT NOT NULL DEFAULT 60, `lastPaid` TIMESTAMP NULL DEFAULT NULL,
        PRIMARY KEY (`group`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `m3_bossmenu_salaries` (
        `group` VARCHAR(50) NOT NULL, `grade` INT NOT NULL, `amount` INT NOT NULL DEFAULT 0,
        PRIMARY KEY (`group`, `grade`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `m3_bossmenu_accounts` (
        `group` VARCHAR(50) NOT NULL, `charId` INT NOT NULL, `accountId` INT NOT NULL,
        PRIMARY KEY (`group`, `charId`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `m3_bossmenu_locations` (
        `group` VARCHAR(50) NOT NULL, `x` DOUBLE NOT NULL, `y` DOUBLE NOT NULL, `z` DOUBLE NOT NULL,
        `label` VARCHAR(64) DEFAULT 'Open bossmenu',
        PRIMARY KEY (`group`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci]])

    for _, t in ipairs({ 'm3_bossmenu_payroll', 'm3_bossmenu_salaries', 'm3_bossmenu_accounts', 'm3_bossmenu_locations' }) do
        pcall(MySQL.query.await,
            ('ALTER TABLE `%s` CONVERT TO CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci'):format(t))
    end
end)


local locationsCache = nil

local function getAllLocations()
    if locationsCache then return locationsCache end

    local map, order = {}, {}
    for _, l in ipairs(Config.Locations or {}) do
        if not map[l.group] then order[#order + 1] = l.group end
        map[l.group] = { group = l.group, x = l.coords.x, y = l.coords.y, z = l.coords.z, label = l.label or 'Open bossmenu' }
    end

    local ok, rows = pcall(MySQL.query.await, 'SELECT `group`, `x`, `y`, `z`, `label` FROM `m3_bossmenu_locations`')
    if ok then
        for _, r in ipairs(rows or {}) do
            if not map[r.group] then order[#order + 1] = r.group end
            map[r.group] = { group = r.group, x = r.x, y = r.y, z = r.z, label = r.label or 'Open bossmenu' }
        end
    end

    local out = {}
    for _, g in ipairs(order) do out[#out + 1] = map[g] end
    locationsCache = out
    return out
end

local function invalidateLocations()
    locationsCache = nil
    TriggerClientEvent('m3_bossmenu:locationsUpdated', -1, getAllLocations())
end

lib.callback.register('m3_bossmenu:getLocations', function()
    return getAllLocations()
end)

local function groupAllowed(group)
    local locs = getAllLocations()
    if #locs == 0 then return true end
    for _, loc in ipairs(locs) do
        if loc.group == group then return true end
    end
    return false
end

local function getBossCtx(source)
    local group = Bridge.GetActiveGroup(source)
    if not group or not groupAllowed(group) then return nil end

    local myGrade = Bridge.GetGroupGrade(source, group) or 0
    local maxGrade = Bridge.GetMaxGrade(group)
    if maxGrade <= 0 or myGrade < maxGrade then return nil end

    return {
        group    = group,
        grade    = myGrade,
        maxGrade = maxGrade,
        charId   = Bridge.GetCharId(source),
    }
end

local function getGroupAccountId(group)
    local ok, id = pcall(MySQL.scalar.await,
        'SELECT `id` FROM `accounts` WHERE `group` = ? ORDER BY `isDefault` DESC, `id` ASC LIMIT 1', { group })
    if ok and id then return id end

    local ok2, acc = pcall(function() return exports.ox_core:GetGroupAccount(group) end)
    if ok2 and acc and acc.accountId then return acc.accountId end
    return nil
end

local function countActiveOnline(group)
    local n = 0
    for _, sid in ipairs(GetPlayers()) do
        if Bridge.GetActiveGroup(tonumber(sid)) == group then n = n + 1 end
    end
    return n
end

lib.callback.register('m3_bossmenu:isBoss', function(source)
    return getBossCtx(source) ~= nil
end)

lib.callback.register('m3_bossmenu:getBossGroup', function(source)
    local ctx = getBossCtx(source)
    return ctx and ctx.group or false
end)

lib.callback.register('m3_bossmenu:overview', function(source)
    local ctx = getBossCtx(source)
    if not ctx then return false end

    local accountId = getGroupAccountId(ctx.group)
    local balance = nil
    if accountId then
        balance = MySQL.scalar.await('SELECT `balance` FROM `accounts` WHERE `id` = ?', { accountId })
    end

    local totalEmployees = MySQL.scalar.await(
        'SELECT COUNT(*) FROM `character_groups` WHERE `name` = ?', { ctx.group }) or 0

    local vehTotal = MySQL.scalar.await(
        'SELECT COUNT(*) FROM `m3_garage_vehicles` WHERE `groupname` = ?', { ctx.group }) or 0
    local vehOut = MySQL.scalar.await(
        'SELECT COUNT(*) FROM `m3_garage_vehicles` WHERE `groupname` = ? AND `stored` = 0 AND `impound` = 0',
        { ctx.group }) or 0
    local vehImpound = MySQL.scalar.await(
        'SELECT COUNT(*) FROM `m3_garage_vehicles` WHERE `groupname` = ? AND `impound` = 1', { ctx.group }) or 0

    local unpaidCount, unpaidSum = 0, 0
    if accountId then
        local ok, row = pcall(MySQL.single.await,
            'SELECT COUNT(*) AS c, COALESCE(SUM(`amount`), 0) AS s FROM `accounts_invoices` WHERE `fromAccount` = ? AND `paidAt` IS NULL',
            { accountId })
        if ok and row then
            unpaidCount = row.c or 0
            unpaidSum = row.s or 0
        end
    end

    local income7 = {}
    local byDay = {}
    if accountId then
        local ok, rows = pcall(MySQL.query.await, [[
            SELECT DATE_FORMAT(paidAt, '%d.%m') AS d, SUM(amount) AS total
            FROM `accounts_invoices`
            WHERE `fromAccount` = ? AND `paidAt` IS NOT NULL AND `paidAt` >= DATE_SUB(CURDATE(), INTERVAL 6 DAY)
            GROUP BY DATE(paidAt)
        ]], { accountId })
        if ok then
            for _, r in ipairs(rows or {}) do byDay[r.d] = r.total end
        end
    end
    for i = 6, 0, -1 do
        local key = os.date('%d.%m', os.time() - i * 86400)
        income7[#income7 + 1] = { d = key, total = byDay[key] or 0 }
    end

    local gradeDist = MySQL.query.await([[
        SELECT ogg.label, COUNT(cg.charId) AS cnt
        FROM `ox_group_grades` ogg
        LEFT JOIN `character_groups` cg ON cg.name = ogg.`group` AND cg.grade = ogg.grade
        WHERE ogg.`group` = ?
        GROUP BY ogg.grade, ogg.label
        ORDER BY ogg.grade ASC
    ]], { ctx.group }) or {}

    return {
        income7      = income7,
        gradeDist    = gradeDist,
        group        = ctx.group,
        label        = Bridge.GetGroupLabel(ctx.group),
        bossName     = Bridge.GetCharName(ctx.charId),
        gradeLabel   = Bridge.GetGradeLabel(ctx.group, ctx.grade) or ('Grade ' .. ctx.grade),
        accountId    = accountId,
        balance      = balance,
        employees    = totalEmployees,
        activeNow    = countActiveOnline(ctx.group),
        vehTotal     = vehTotal,
        vehOut       = vehOut,
        vehImpound   = vehImpound,
        unpaidCount  = unpaidCount,
        unpaidSum    = unpaidSum,
        grades       = Bridge.GetGroupGrades(ctx.group),
        accountRoles = Config.AccountRoles,
    }
end)

lib.callback.register('m3_bossmenu:employees', function(source)
    local ctx = getBossCtx(source)
    if not ctx then return false end

    local rows = MySQL.query.await([[
        SELECT cg.charId, cg.grade, cg.isActive,
               c.fullName,
               ogg.label AS gradeLabel,
               ba.accountId AS payoutAccount
        FROM `character_groups` cg
        LEFT JOIN `characters` c ON c.charId = cg.charId
        LEFT JOIN `ox_group_grades` ogg ON ogg.`group` = cg.name AND ogg.grade = cg.grade
        LEFT JOIN `m3_bossmenu_accounts` ba ON ba.`group` = cg.name COLLATE utf8mb4_general_ci AND ba.charId = cg.charId
        WHERE cg.name = ?
        ORDER BY cg.grade DESC, c.fullName ASC
    ]], { ctx.group }) or {}

    local onlineChars = {}
    for _, sid in ipairs(GetPlayers()) do
        local cid = Bridge.GetCharId(tonumber(sid))
        if cid then onlineChars[cid] = Bridge.GetActiveGroup(tonumber(sid)) end
    end

    for _, r in ipairs(rows) do
        r.fullName = r.fullName or ('#' .. r.charId)
        r.online   = onlineChars[r.charId] ~= nil
        r.onDuty   = onlineChars[r.charId] == ctx.group
        r.isSelf   = r.charId == ctx.charId
        r.editable = (not r.isSelf) and r.grade < ctx.grade
    end

    return { list = rows, grades = Bridge.GetGroupGrades(ctx.group), myGrade = ctx.grade }
end)

lib.callback.register('m3_bossmenu:setGrade', function(source, data)
    local ctx = getBossCtx(source)
    if not ctx then return false, 'No permission' end
    if type(data) ~= 'table' then return false, 'Invalid data' end

    local charId = tonumber(data.charId)
    local grade  = tonumber(data.grade)
    if not charId or not grade then return false, 'Invalid data' end
    if charId == ctx.charId then return false, 'You cannot change your own grade' end

    local current = MySQL.scalar.await(
        'SELECT `grade` FROM `character_groups` WHERE `charId` = ? AND `name` = ?', { charId, ctx.group })
    if not current then return false, 'This person is not an employee' end
    if current >= ctx.grade then return false, 'You cannot manage someone at your grade or above' end

    local exists = MySQL.scalar.await(
        'SELECT 1 FROM `ox_group_grades` WHERE `group` = ? AND `grade` = ?', { ctx.group, grade })
    if not exists then return false, 'Invalid grade' end

    MySQL.update.await(
        'UPDATE `character_groups` SET `grade` = ? WHERE `charId` = ? AND `name` = ?',
        { grade, charId, ctx.group })
    Bridge.SetGroupLive(charId, ctx.group, grade)

    local tsrc = Bridge.GetSourceByCharId(charId)
    if tsrc then
        local gl = Bridge.GetGradeLabel(ctx.group, grade) or ('grade ' .. grade)
        notify(tsrc, ('Your position was changed to: %s'):format(gl), 'inform')
    end
    return true
end)

lib.callback.register('m3_bossmenu:fire', function(source, data)
    local ctx = getBossCtx(source)
    if not ctx then return false, 'No permission' end

    local charId = tonumber(type(data) == 'table' and data.charId or data)
    if not charId then return false, 'Invalid data' end
    if charId == ctx.charId then return false, 'You cannot fire yourself' end

    local current = MySQL.scalar.await(
        'SELECT `grade` FROM `character_groups` WHERE `charId` = ? AND `name` = ?', { charId, ctx.group })
    if not current then return false, 'This person is not an employee' end
    if current >= ctx.grade then return false, 'You cannot manage someone at your grade or above' end

    Bridge.RemoveGroupLive(charId, ctx.group)
    MySQL.query.await(
        'DELETE FROM `character_groups` WHERE `charId` = ? AND `name` = ?', { charId, ctx.group })

    local tsrc = Bridge.GetSourceByCharId(charId)
    if tsrc then
        notify(tsrc, ('You were fired from %s.'):format(Bridge.GetGroupLabel(ctx.group)), 'error')
    end
    return true
end)

RegisterNetEvent('m3_bossmenu:hire', function(targetServerId)
    local src = source
    local ctx = getBossCtx(src)
    if not ctx then return notify(src, 'No permission.', 'error') end

    targetServerId = tonumber(targetServerId)
    if not targetServerId or not GetPlayerName(targetServerId) then
        return notify(src, 'Invalid person.', 'error')
    end

    local targetChar = Bridge.GetCharId(targetServerId)
    if not targetChar then return notify(src, 'Cannot load this player.', 'error') end
    if targetChar == ctx.charId then return notify(src, 'You cannot hire yourself.', 'error') end

    local already = MySQL.scalar.await(
        'SELECT 1 FROM `character_groups` WHERE `charId` = ? AND `name` = ?', { targetChar, ctx.group })
    if already then return notify(src, 'This person already works for the company.', 'error') end

    local minGrade = Bridge.GetMinGrade(ctx.group)
    MySQL.insert.await(
        'INSERT INTO `character_groups` (charId, name, grade, isActive) VALUES (?, ?, ?, 0)',
        { targetChar, ctx.group, minGrade })
    Bridge.SetGroupLive(targetChar, ctx.group, minGrade)

    local label = Bridge.GetGroupLabel(ctx.group)
    notify(src, ('%s was hired at %s.'):format(Bridge.GetCharName(targetChar), label), 'success')
    notify(targetServerId, ('You were hired at %s!'):format(label), 'success')
end)

lib.callback.register('m3_bossmenu:vehicles', function(source)
    local ctx = getBossCtx(source)
    if not ctx then return false end

    local rows = MySQL.query.await([[
        SELECT id, plate, vin, model, garage, stored, impound, use_grade
        FROM `m3_garage_vehicles`
        WHERE `groupname` = ?
        ORDER BY plate ASC
    ]], { ctx.group }) or {}

    return { list = rows, grades = Bridge.GetGroupGrades(ctx.group) }
end)

lib.callback.register('m3_bossmenu:setVehicleGrade', function(source, data)
    local ctx = getBossCtx(source)
    if not ctx then return false, 'No permission' end
    if type(data) ~= 'table' then return false, 'Invalid data' end

    local id = tonumber(data.id)
    if not id then return false, 'Invalid vehicle' end

    local row = MySQL.single.await('SELECT groupname FROM `m3_garage_vehicles` WHERE `id` = ?', { id })
    if not row or row.groupname ~= ctx.group then return false, 'Invalid vehicle' end

    local grade = tonumber(data.grade)
    if grade and grade > 0 then
        local exists = MySQL.scalar.await(
            'SELECT 1 FROM `ox_group_grades` WHERE `group` = ? AND `grade` = ?', { ctx.group, grade })
        if not exists then return false, 'Invalid grade' end
        MySQL.update.await('UPDATE `m3_garage_vehicles` SET `use_grade` = ? WHERE `id` = ?', { grade, id })
    else
        MySQL.update.await('UPDATE `m3_garage_vehicles` SET `use_grade` = NULL WHERE `id` = ?', { id })
    end
    return true
end)

lib.callback.register('m3_bossmenu:invoices', function(source)
    local ctx = getBossCtx(source)
    if not ctx then return false end

    local accountId = getGroupAccountId(ctx.group)
    if not accountId then return { list = {} } end

    local ok, rows = pcall(MySQL.query.await, [[
        SELECT i.id, i.amount, i.message,
               DATE_FORMAT(i.sentAt,  '%d.%m.%Y') AS sentAt,
               DATE_FORMAT(i.dueDate, '%d.%m.%Y') AS dueDate,
               (i.paidAt IS NOT NULL) AS paid,
               (i.paidAt IS NULL AND i.dueDate IS NOT NULL AND i.dueDate < NOW()) AS overdue,
               DATE_FORMAT(i.paidAt, '%d.%m.%Y') AS paidAtF,
               rc.fullName AS toName,
               ac.fullName AS actorName
        FROM `accounts_invoices` i
        LEFT JOIN `accounts` ra ON ra.id = i.toAccount
        LEFT JOIN `characters` rc ON rc.charId = ra.owner
        LEFT JOIN `characters` ac ON ac.charId = i.actorId
        WHERE i.fromAccount = ?
        ORDER BY i.id DESC
        LIMIT 200
    ]], { accountId })

    if not ok then
        print('[m3_bossmenu] invoices query failed: ' .. tostring(rows))
        return { list = {} }
    end
    return { list = rows or {} }
end)

lib.callback.register('m3_bossmenu:setAccountRole', function(source, data)
    local ctx = getBossCtx(source)
    if not ctx then return false, 'No permission' end
    if type(data) ~= 'table' then return false, 'Invalid data' end

    local grade = tonumber(data.grade)
    if not grade then return false, 'Invalid grade' end

    local role = data.role
    if role == 'none' or role == '' then role = nil end
    if role ~= nil then
        local valid = false
        for _, r in ipairs(Config.AccountRoles) do
            if r == role then valid = true break end
        end
        if not valid then return false, 'Invalid role' end
    end

    MySQL.update.await(
        'UPDATE `ox_group_grades` SET `accountRole` = ? WHERE `group` = ? AND `grade` = ?',
        { role, ctx.group, grade })
    return true
end)

lib.callback.register('m3_bossmenu:settings', function(source)
    local ctx = getBossCtx(source)
    if not ctx then return false end

    local accountId = getGroupAccountId(ctx.group)
    local balance = nil
    if accountId then
        balance = MySQL.scalar.await('SELECT `balance` FROM `accounts` WHERE `id` = ?', { accountId })
    end

    local accounts = {}
    local okA, rowsA = pcall(MySQL.query.await,
        'SELECT `id`, `label`, `balance`, `isDefault` FROM `accounts` WHERE `group` = ? ORDER BY `isDefault` DESC, `id` ASC',
        { ctx.group })
    if okA then accounts = rowsA or {} end

    return {
        group        = ctx.group,
        label        = Bridge.GetGroupLabel(ctx.group),
        accountId    = accountId,
        balance      = balance,
        accounts     = accounts,
        grades       = Bridge.GetGroupGrades(ctx.group),
        accountRoles = Config.AccountRoles,
    }
end)

lib.callback.register('m3_bossmenu:setAccountNumber', function(source, data)
    local ctx = getBossCtx(source)
    if not ctx then return false, 'No permission' end

    local id = tonumber(type(data) == 'table' and data.accountId or data)
    if not id then return false, 'Enter a valid account number' end

    local row = MySQL.single.await('SELECT `id`, `group` FROM `accounts` WHERE `id` = ?', { id })
    if not row then return false, 'Account not found' end
    if row.group ~= ctx.group then return false, 'This account does not belong to your company' end

    local ok, err = pcall(function()
        MySQL.update.await('UPDATE `accounts` SET `isDefault` = 0 WHERE `group` = ?', { ctx.group })
        MySQL.update.await('UPDATE `accounts` SET `isDefault` = 1 WHERE `id` = ?', { id })
    end)
    if not ok then
        print('[m3_bossmenu] setAccountNumber failed: ' .. tostring(err))
        return false, 'Failed to switch the account'
    end
    return true
end)

lib.callback.register('m3_bossmenu:renameCompany', function(source, label)
    local ctx = getBossCtx(source)
    if not ctx then return false, 'No permission' end

    label = tostring(label or ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 60)
    if label == '' then return false, 'Enter a name' end

    MySQL.update.await('UPDATE `ox_groups` SET `label` = ? WHERE `name` = ?', { label, ctx.group })
    Bridge.InvalidateGroupLabel(ctx.group)
    return true
end)

lib.callback.register('m3_bossmenu:renameGrade', function(source, data)
    local ctx = getBossCtx(source)
    if not ctx then return false, 'No permission' end
    if type(data) ~= 'table' then return false, 'Invalid data' end

    local grade = tonumber(data.grade)
    local label = tostring(data.label or ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 40)
    if not grade or label == '' then return false, 'Invalid data' end

    MySQL.update.await(
        'UPDATE `ox_group_grades` SET `label` = ? WHERE `group` = ? AND `grade` = ?',
        { label, ctx.group, grade })
    return true
end)

lib.callback.register('m3_bossmenu:announce', function(source, message)
    local ctx = getBossCtx(source)
    if not ctx then return false, 'No permission' end

    message = tostring(message or ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 200)
    if message == '' then return false, 'Empty message' end

    local label = Bridge.GetGroupLabel(ctx.group)
    local sent = 0
    for _, sid in ipairs(GetPlayers()) do
        local s = tonumber(sid)
        if Bridge.GetActiveGroup(s) == ctx.group then
            TriggerClientEvent('ox_lib:notify', s, {
                title = label,
                description = message,
                type = 'inform',
                duration = 10000,
            })
            sent = sent + 1
        end
    end
    return true, sent
end)


local function isAdmin(source)
    return source == 0 or IsPlayerAceAllowed(source, Config.AdminAce or 'm3_bossmenu.admin')
end

lib.callback.register('m3_bossmenu:admin:isAdmin', function(source)
    return isAdmin(source)
end)

lib.callback.register('m3_bossmenu:admin:groups', function(source)
    if not isAdmin(source) then return false end

    local rows = MySQL.query.await([[
        SELECT g.name, g.label,
               (SELECT COUNT(*) FROM `ox_group_grades` gg WHERE gg.`group` = g.name) AS gradeCount,
               (SELECT COUNT(*) FROM `character_groups` cg WHERE cg.name = g.name) AS memberCount
        FROM `ox_groups` g
        ORDER BY g.label ASC
    ]]) or {}

    return { list = rows, accountRoles = Config.AccountRoles }
end)

local groupColumns = nil
local function hasGroupColumn(col)
    if not groupColumns then
        groupColumns = {}
        local ok, cols = pcall(MySQL.query.await, 'SHOW COLUMNS FROM `ox_groups`')
        if ok then
            for _, c in ipairs(cols or {}) do
                groupColumns[c.Field] = true
            end
        end
    end
    return groupColumns[col] == true
end

lib.callback.register('m3_bossmenu:admin:createGroup', function(source, data)
    if not isAdmin(source) then return false, 'No permission' end
    if type(data) ~= 'table' then return false, 'Invalid data' end

    local name = tostring(data.name or ''):lower():gsub('%s+', '')
    if #name < 2 or #name > 30 or name:match('[^a-z0-9_]') then
        return false, 'Group id: 2-30 characters, only a-z, 0-9 and _'
    end

    local label = tostring(data.label or ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 60)
    if label == '' then return false, 'Enter a display name' end

    if type(data.grades) ~= 'table' or #data.grades == 0 then
        return false, 'Add at least one grade'
    end
    if #data.grades > 20 then return false, 'Too many grades (max 20)' end

    local exists = MySQL.scalar.await('SELECT 1 FROM `ox_groups` WHERE `name` = ?', { name })
    if exists then return false, 'A group with this id already exists' end

    local grades = {}
    for i, g in ipairs(data.grades) do
        local gl = tostring(type(g) == 'table' and g.label or ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 40)
        if gl == '' then return false, ('Grade %d has no name'):format(i) end
        local role = type(g) == 'table' and g.accountRole or nil
        if role == 'none' or role == '' then role = nil end
        if role ~= nil then
            local valid = false
            for _, r in ipairs(Config.AccountRoles) do
                if r == role then valid = true break end
            end
            if not valid then role = nil end
        end
        grades[#grades + 1] = { label = gl, accountRole = role }
    end

    if hasGroupColumn('hasAccount') then
        MySQL.insert.await('INSERT INTO `ox_groups` (name, label, hasAccount) VALUES (?, ?, 1)', { name, label })
    else
        MySQL.insert.await('INSERT INTO `ox_groups` (name, label) VALUES (?, ?)', { name, label })
    end

    for i, g in ipairs(grades) do
        MySQL.insert.await(
            'INSERT INTO `ox_group_grades` (`group`, grade, label, accountRole) VALUES (?, ?, ?, ?)',
            { name, i, g.label, g.accountRole })
    end

    print(('[m3_bossmenu] admin %s created group %q (%d grades)'):format(GetPlayerName(source) or source, name, #grades))
    return true
end)


lib.callback.register('m3_bossmenu:admin:deleteGroup', function(source, groupName)
    if not isAdmin(source) then return false, 'No permission' end

    if type(groupName) == 'table' then groupName = groupName.name end
    groupName = tostring(groupName or '')
    local exists = MySQL.scalar.await('SELECT 1 FROM `ox_groups` WHERE `name` = ?', { groupName })
    if not exists then return false, 'Group not found' end

    MySQL.query.await('DELETE FROM `character_groups` WHERE `name` = ?', { groupName })
    MySQL.query.await('DELETE FROM `ox_group_grades` WHERE `group` = ?', { groupName })
    MySQL.query.await('DELETE FROM `ox_groups` WHERE `name` = ?', { groupName })

    print(('[m3_bossmenu] admin %s deleted group %q'):format(GetPlayerName(source) or source, groupName))
    return true
end)


local function getSalaries(group)
    local out = {}
    local rows = MySQL.query.await(
        'SELECT `grade`, `amount` FROM `m3_bossmenu_salaries` WHERE `group` = ?', { group }) or {}
    for _, r in ipairs(rows) do out[r.grade] = r.amount end
    return out
end

local function getPayoutAccount(group, charId)
    local assigned = MySQL.scalar.await(
        'SELECT `accountId` FROM `m3_bossmenu_accounts` WHERE `group` = ? AND `charId` = ?', { group, charId })
    if assigned then return assigned end
    local ok, acc = pcall(function() return exports.ox_core:GetCharacterAccount(charId) end)
    if ok and acc and acc.accountId then return acc.accountId end
    return nil
end

local function runPayroll(group)
    local socId = getGroupAccountId(group)
    if not socId then return 0, 0 end

    local salaries = getSalaries(group)
    if not next(salaries) then return 0, 0 end

    local label = Bridge.GetGroupLabel(group)
    local paid, total = 0, 0

    for _, sid in ipairs(GetPlayers()) do
        local src = tonumber(sid)
        if Bridge.GetActiveGroup(src) == group then
            local charId = Bridge.GetCharId(src)
            local grade = charId and MySQL.scalar.await(
                'SELECT `grade` FROM `character_groups` WHERE `charId` = ? AND `name` = ?', { charId, group })
            local amount = grade and salaries[grade] or nil

            if amount and amount > 0 then
                local balance = MySQL.scalar.await('SELECT `balance` FROM `accounts` WHERE `id` = ?', { socId }) or 0
                if balance < amount then
                    break
                end

                local target = getPayoutAccount(group, charId)
                if target then
                    local ok = pcall(function()
                        exports.ox_core:CallAccount(socId, 'removeBalance', {
                            amount = amount, message = ('Salary: %s'):format(Bridge.GetCharName(charId)),
                        })
                        exports.ox_core:CallAccount(target, 'addBalance', {
                            amount = amount, message = ('Salary - %s'):format(label),
                        })
                    end)
                    if ok then
                        paid = paid + 1
                        total = total + amount
                        notify(src, ('Salary received: $%s (%s)'):format(amount, label), 'success')
                    end
                end
            end
        end
    end

    return paid, total
end

CreateThread(function()
    Wait(10000)
    while true do
        local ok, rows = pcall(MySQL.query.await,
            'SELECT `group`, `intervalMin`, UNIX_TIMESTAMP(`lastPaid`) AS lp FROM `m3_bossmenu_payroll` WHERE `enabled` = 1')
        if ok then
            local now = os.time()
            for _, r in ipairs(rows or {}) do
                local due = (not r.lp) or (now - r.lp) >= (math.max(1, r.intervalMin) * 60)
                if due then
                    MySQL.update.await('UPDATE `m3_bossmenu_payroll` SET `lastPaid` = NOW() WHERE `group` = ?', { r.group })
                    runPayroll(r.group)
                end
            end
        end
        Wait(60000)
    end
end)

lib.callback.register('m3_bossmenu:payroll', function(source)
    local ctx = getBossCtx(source)
    if not ctx then return false end

    local row = MySQL.single.await(
        'SELECT `enabled`, `intervalMin` FROM `m3_bossmenu_payroll` WHERE `group` = ?', { ctx.group })

    return {
        enabled     = (row and row.enabled == 1) or false,
        intervalMin = (row and row.intervalMin) or 60,
        salaries    = getSalaries(ctx.group),
        grades      = Bridge.GetGroupGrades(ctx.group),
    }
end)

lib.callback.register('m3_bossmenu:setPayroll', function(source, data)
    local ctx = getBossCtx(source)
    if not ctx then return false, 'No permission' end
    if type(data) ~= 'table' then return false, 'Invalid data' end

    local enabled = data.enabled == true and 1 or 0
    local interval = math.max(5, math.min(1440, math.floor(tonumber(data.intervalMin) or 60)))

    MySQL.query.await([[
        INSERT INTO `m3_bossmenu_payroll` (`group`, `enabled`, `intervalMin`)
        VALUES (?, ?, ?)
        ON DUPLICATE KEY UPDATE `enabled` = VALUES(`enabled`), `intervalMin` = VALUES(`intervalMin`)
    ]], { ctx.group, enabled, interval })
    return true
end)

lib.callback.register('m3_bossmenu:setSalary', function(source, data)
    local ctx = getBossCtx(source)
    if not ctx then return false, 'No permission' end
    if type(data) ~= 'table' then return false, 'Invalid data' end

    local grade = tonumber(data.grade)
    local amount = math.max(0, math.floor(tonumber(data.amount) or 0))
    if not grade then return false, 'Invalid grade' end

    MySQL.query.await([[
        INSERT INTO `m3_bossmenu_salaries` (`group`, `grade`, `amount`)
        VALUES (?, ?, ?)
        ON DUPLICATE KEY UPDATE `amount` = VALUES(`amount`)
    ]], { ctx.group, grade, amount })
    return true
end)

lib.callback.register('m3_bossmenu:payNow', function(source)
    local ctx = getBossCtx(source)
    if not ctx then return false, 'No permission' end

    local paid, total = runPayroll(ctx.group)
    return true, ('Paid %d employees, total $%s'):format(paid, total)
end)

lib.callback.register('m3_bossmenu:setEmployeeAccount', function(source, data)
    local ctx = getBossCtx(source)
    if not ctx then return false, 'No permission' end
    if type(data) ~= 'table' then return false, 'Invalid data' end

    local charId = tonumber(data.charId)
    if not charId then return false, 'Invalid employee' end

    local member = MySQL.scalar.await(
        'SELECT 1 FROM `character_groups` WHERE `charId` = ? AND `name` = ?', { charId, ctx.group })
    if not member then return false, 'This person is not an employee' end

    local accStr = tostring(data.accountId or ''):gsub('%s+', '')
    if accStr == '' then
        MySQL.query.await('DELETE FROM `m3_bossmenu_accounts` WHERE `group` = ? AND `charId` = ?', { ctx.group, charId })
        return true
    end

    local accId = tonumber(accStr)
    if not accId then return false, 'Enter a valid account number' end

    local owner = MySQL.scalar.await('SELECT `owner` FROM `accounts` WHERE `id` = ?', { accId })
    if owner == nil then return false, 'Account not found' end
    if owner ~= charId then return false, 'The account does not belong to this employee' end

    MySQL.query.await([[
        INSERT INTO `m3_bossmenu_accounts` (`group`, `charId`, `accountId`)
        VALUES (?, ?, ?)
        ON DUPLICATE KEY UPDATE `accountId` = VALUES(`accountId`)
    ]], { ctx.group, charId, accId })
    return true
end)


lib.callback.register('m3_bossmenu:admin:groupDetail', function(source, data)
    if not isAdmin(source) then return false end
    local name = tostring(type(data) == 'table' and data.name or data or '')

    local g = MySQL.single.await('SELECT `name`, `label` FROM `ox_groups` WHERE `name` = ?', { name })
    if not g then return false end

    g.grades = MySQL.query.await([[
        SELECT gg.`grade`, gg.`label`, gg.`accountRole`,
               (SELECT COUNT(*) FROM `character_groups` cg WHERE cg.name = gg.`group` AND cg.grade = gg.grade) AS members
        FROM `ox_group_grades` gg
        WHERE gg.`group` = ?
        ORDER BY gg.`grade` ASC
    ]], { name }) or {}

    for _, loc in ipairs(getAllLocations()) do
        if loc.group == name then
            g.location = loc
            break
        end
    end

    g.accountRoles = Config.AccountRoles
    return g
end)

lib.callback.register('m3_bossmenu:admin:renameGrade', function(source, data)
    if not isAdmin(source) then return false, 'No permission' end
    if type(data) ~= 'table' then return false, 'Invalid data' end

    local grade = tonumber(data.grade)
    local label = tostring(data.label or ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 40)
    if not grade or label == '' then return false, 'Invalid data' end

    MySQL.update.await(
        'UPDATE `ox_group_grades` SET `label` = ? WHERE `group` = ? AND `grade` = ?',
        { label, tostring(data.name or ''), grade })
    return true
end)

lib.callback.register('m3_bossmenu:admin:setGradeRole', function(source, data)
    if not isAdmin(source) then return false, 'No permission' end
    if type(data) ~= 'table' then return false, 'Invalid data' end

    local role = data.role
    if role == 'none' or role == '' then role = nil end

    MySQL.update.await(
        'UPDATE `ox_group_grades` SET `accountRole` = ? WHERE `group` = ? AND `grade` = ?',
        { role, tostring(data.name or ''), tonumber(data.grade) })
    return true
end)

lib.callback.register('m3_bossmenu:admin:addGrade', function(source, data)
    if not isAdmin(source) then return false, 'No permission' end
    if type(data) ~= 'table' then return false, 'Invalid data' end

    local name = tostring(data.name or '')
    local label = tostring(data.label or ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 40)
    if label == '' then return false, 'Enter a position name' end

    local maxGrade = MySQL.scalar.await(
        'SELECT MAX(`grade`) FROM `ox_group_grades` WHERE `group` = ?', { name }) or 0

    local role = data.accountRole
    if role == 'none' or role == '' then role = nil end

    MySQL.insert.await(
        'INSERT INTO `ox_group_grades` (`group`, `grade`, `label`, `accountRole`) VALUES (?, ?, ?, ?)',
        { name, maxGrade + 1, label, role })
    return true
end)

lib.callback.register('m3_bossmenu:admin:deleteGrade', function(source, data)
    if not isAdmin(source) then return false, 'No permission' end
    if type(data) ~= 'table' then return false, 'Invalid data' end

    local name = tostring(data.name or '')
    local grade = tonumber(data.grade)
    if not grade then return false, 'Invalid grade' end

    local maxGrade = MySQL.scalar.await(
        'SELECT MAX(`grade`) FROM `ox_group_grades` WHERE `group` = ?', { name }) or 0
    if grade ~= maxGrade then return false, 'Only the highest position can be removed' end
    if maxGrade <= 1 then return false, 'A group needs at least one position' end

    local members = MySQL.scalar.await(
        'SELECT COUNT(*) FROM `character_groups` WHERE `name` = ? AND `grade` = ?', { name, grade }) or 0
    if members > 0 then return false, 'This position still has members' end

    MySQL.query.await('DELETE FROM `ox_group_grades` WHERE `group` = ? AND `grade` = ?', { name, grade })
    return true
end)

lib.callback.register('m3_bossmenu:admin:setLocation', function(source, data)
    if not isAdmin(source) then return false, 'No permission' end
    if type(data) ~= 'table' then return false, 'Invalid data' end

    local name = tostring(data.name or '')
    local x, y, z = tonumber(data.x), tonumber(data.y), tonumber(data.z)
    if not x or not y or not z then return false, 'Invalid coordinates' end

    local exists = MySQL.scalar.await('SELECT 1 FROM `ox_groups` WHERE `name` = ?', { name })
    if not exists then return false, 'Group not found' end

    MySQL.query.await([[
        INSERT INTO `m3_bossmenu_locations` (`group`, `x`, `y`, `z`, `label`)
        VALUES (?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE `x` = VALUES(`x`), `y` = VALUES(`y`), `z` = VALUES(`z`), `label` = VALUES(`label`)
    ]], { name, x, y, z, tostring(data.label or 'Open bossmenu'):sub(1, 64) })

    invalidateLocations()
    return true
end)

lib.callback.register('m3_bossmenu:admin:assignPlayer', function(source, data)
    if not isAdmin(source) then return false, 'No permission' end
    if type(data) ~= 'table' then return false, 'Invalid data' end

    local name = tostring(data.name or '')
    local targetSrc = tonumber(data.serverId)
    local grade = tonumber(data.grade)
    if not targetSrc or not grade then return false, 'Invalid data' end
    if not GetPlayerName(targetSrc) then return false, 'Player is not online' end

    local gradeExists = MySQL.scalar.await(
        'SELECT 1 FROM `ox_group_grades` WHERE `group` = ? AND `grade` = ?', { name, grade })
    if not gradeExists then return false, 'Invalid grade' end

    local charId = Bridge.GetCharId(targetSrc)
    if not charId then return false, 'Cannot load this player' end

    MySQL.query.await([[
        INSERT INTO `character_groups` (charId, name, grade, isActive)
        VALUES (?, ?, ?, 0)
        ON DUPLICATE KEY UPDATE grade = VALUES(grade)
    ]], { charId, name, grade })
    Bridge.SetGroupLive(charId, name, grade)

    notify(targetSrc, ('You were assigned to %s.'):format(Bridge.GetGroupLabel(name)), 'inform')
    return true
end)
