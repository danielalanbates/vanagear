-- Vanagear :: every call into Ashita goes through here.
-- Copyright (c) 2026 Daniel Bates / Bates LLC. All rights reserved.
--
-- The addon has to survive Ashita API drift and running head-less in the test
-- harness, so nothing below is allowed to throw. A missing field degrades to a
-- sane default instead of dropping the player out of the game mid-fight.

local M = {};

local function try(fn, fallback)
    local ok, result = pcall(fn);
    if not ok or result == nil then return fallback; end
    return result;
end
M.try = try;

local function core()
    return _G.AshitaCore;
end

function M.available()
    return core() ~= nil;
end

function M.memory()
    return try(function() return core():GetMemoryManager(); end, nil);
end

function M.resources()
    return try(function() return core():GetResourceManager(); end, nil);
end

function M.inventory()
    return try(function() return M.memory():GetInventory(); end, nil);
end

function M.player()
    return try(function() return M.memory():GetPlayer(); end, nil);
end

function M.installPath()
    return try(function() return core():GetInstallPath(); end, '.');
end

function M.print(text)
    local ok = pcall(function()
        print(('\30\03[Vanagear]\30\01 %s'):format(text));
    end);
    if not ok then print('[Vanagear] ' .. tostring(text)); end
end

function M.mainJob()
    return try(function() return M.player():GetMainJob(); end, 0);
end

function M.subJob()
    return try(function() return M.player():GetSubJob(); end, 0);
end

function M.mainJobLevel()
    return try(function() return M.player():GetMainJobLevel(); end, 99);
end

-- 0 idle, 1 engaged, 2/3 dead, 33 resting. Anything else is treated as idle.
function M.status()
    return try(function() return M.player():GetStatus(); end, 0);
end

function M.isZoning()
    return try(function() return M.player():GetIsZoning() ~= 0; end, false);
end

function M.jobName(id)
    return try(function()
        return M.resources():GetString('jobs_abbr', id);
    end, nil) or ('JOB' .. tostring(id));
end

function M.playerName()
    return try(function()
        return M.memory():GetParty():GetMemberName(0);
    end, nil) or 'unknown';
end

function M.playerRace()
    return try(function()
        local party = M.memory():GetParty();
        local index = party:GetMemberTargetIndex(0);
        return M.memory():GetEntity():GetRace(index);
    end, 0);
end

function M.itemResource(id)
    if id == nil or id == 0 then return nil; end
    return try(function() return M.resources():GetItemById(id); end, nil);
end

function M.itemName(id)
    local res = M.itemResource(id);
    return try(function() return res.Name[1]; end, nil) or ('#' .. tostring(id));
end

function M.spellResource(id)
    return try(function() return M.resources():GetSpellById(id); end, nil);
end

function M.abilityResource(id)
    return try(function() return M.resources():GetAbilityById(id); end, nil);
end

function M.skillName(id)
    if id == nil or id == 0 then return nil; end
    local name = try(function() return M.resources():GetString('skills', id); end, nil);
    if type(name) == 'string' then
        name = name:gsub('%z.*$', '');
        if #name > 0 then return name; end
    end
    return nil;
end

function M.containerCount(container)
    return try(function() return M.inventory():GetContainerCount(container); end, 0);
end

function M.containerItem(container, index)
    return try(function() return M.inventory():GetContainerItem(container, index); end, nil);
end

function M.equippedItem(slotId)
    return try(function() return M.inventory():GetEquippedItem(slotId); end, nil);
end

function M.sendPacket(id, data)
    return pcall(function()
        core():GetPacketManager():AddOutgoingPacket(id, data);
    end);
end

return M;
