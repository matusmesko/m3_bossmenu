Bridge = {}

local function getPlayer(source)
    return exports.ox_core:GetPlayer(source)
end

function Bridge.GetPlayer(source)
    return getPlayer(source)
end

function Bridge.GetCharId(source)
    local player = getPlayer(source)
    return player and player.charId or nil
end

function Bridge.GetSourceByCharId(charId)
    if not charId then return nil end
    for _, sid in ipairs(GetPlayers()) do
        local p = getPlayer(tonumber(sid))
        if p and p.charId == charId then return tonumber(sid) end
    end
    return nil
end

local charNameCache = {}
function Bridge.GetCharName(charId)
    if not charId then return 'Unknown' end
    if charNameCache[charId] then return charNameCache[charId] end
    local row = MySQL.single.await('SELECT fullName FROM `characters` WHERE `charId` = ?', { charId })
    if row and row.fullName then
        charNameCache[charId] = row.fullName
        return row.fullName
    end
    return '#' .. charId
end

local activeGroupCache = {}
local ACTIVE_GROUP_TTL = 5000

local function invalidateActiveGroup(source)
    activeGroupCache[source] = nil
end

AddEventHandler('playerDropped', function() invalidateActiveGroup(source) end)
AddEventHandler('ox:setActiveGroup', function(source) invalidateActiveGroup(source) end)
AddEventHandler('ox:setGroup', function(source) invalidateActiveGroup(source) end)

function Bridge.GetActiveGroup(source)
    local now = GetGameTimer()
    local hit = activeGroupCache[source]
    if hit and hit.expires > now then
        return hit.value or nil
    end

    local charId = Bridge.GetCharId(source)
    if not charId then return nil end
    local row = MySQL.single.await(
        'SELECT name FROM `character_groups` WHERE `charId` = ? AND `isActive` = 1 LIMIT 1', { charId })
    local value = row and row.name or false
    activeGroupCache[source] = { value = value, expires = now + ACTIVE_GROUP_TTL }
    return value or nil
end

function Bridge.GetGroupGrade(source, groupName)
    if not groupName then return nil end
    local charId = Bridge.GetCharId(source)
    if not charId then return nil end
    return MySQL.scalar.await(
        'SELECT `grade` FROM `character_groups` WHERE `charId` = ? AND `name` = ? LIMIT 1',
        { charId, groupName })
end

function Bridge.GetGroupGrades(groupName)
    if not groupName then return {} end
    return MySQL.query.await(
        'SELECT `grade`, `label`, `accountRole` FROM `ox_group_grades` WHERE `group` = ? ORDER BY `grade` ASC',
        { groupName }) or {}
end

function Bridge.GetMaxGrade(groupName)
    if not groupName then return 0 end
    return MySQL.scalar.await('SELECT MAX(`grade`) FROM `ox_group_grades` WHERE `group` = ?', { groupName }) or 0
end

function Bridge.GetMinGrade(groupName)
    if not groupName then return 1 end
    return MySQL.scalar.await('SELECT MIN(`grade`) FROM `ox_group_grades` WHERE `group` = ?', { groupName }) or 1
end

local groupLabelCache = {}
function Bridge.GetGroupLabel(name)
    if not name then return nil end
    if groupLabelCache[name] ~= nil then return groupLabelCache[name] end
    local row = MySQL.single.await('SELECT label FROM `ox_groups` WHERE `name` = ?', { name })
    local label = (row and row.label) or name
    groupLabelCache[name] = label
    return label
end

function Bridge.InvalidateGroupLabel(name)
    groupLabelCache[name] = nil
end

function Bridge.GetGradeLabel(groupName, grade)
    if not groupName or grade == nil then return nil end
    return MySQL.scalar.await(
        'SELECT `label` FROM `ox_group_grades` WHERE `group` = ? AND `grade` = ?',
        { groupName, grade })
end

function Bridge.SetGroupLive(charId, groupName, grade)
    local src = Bridge.GetSourceByCharId(charId)
    if not src then return end
    local p = getPlayer(src)
    if not p then return end
    pcall(function() p.setGroup(groupName, grade) end)
    invalidateActiveGroup(src)
end

function Bridge.RemoveGroupLive(charId, groupName)
    local src = Bridge.GetSourceByCharId(charId)
    if not src then return end
    local p = getPlayer(src)
    if not p then return end
    pcall(function() p.setGroup(groupName) end)
    invalidateActiveGroup(src)
end

return Bridge
