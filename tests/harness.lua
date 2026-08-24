-- Vanagear :: a fake Ashita, good enough to run the whole addon head-less.
-- Copyright (c) 2026 Daniel Bates / Bates LLC. All rights reserved.

local H = {};

H.sent = {};

local items = {};      -- id -> resource
local bags = {};       -- container -> { [index] = {Id, Count} }
local equipped = {};   -- slotId -> packed index
H.state = {
    job = 1, jobLevel = 75, race = 1, status = 0, zoning = false,
    name = 'Testchar',
};

function H.defineItem(id, name, slotMask, opts)
    opts = opts or {};
    -- The real client hands back userdata here, not a table, and no LogName at
    -- all. Indexable but not type-checkable, which is what broke the bag index.
    items[id] = {
        Id = id, Name = setmetatable({}, { __index = function(_, i) return (i == 1) and name or nil; end }),
        Slots = slotMask, Jobs = opts.jobs or 0, Level = opts.level or 0,
        Races = opts.races or 0,
    };
    return id;
end

function H.putInBag(container, index, id, count)
    bags[container] = bags[container] or {};
    bags[container][index] = { Id = id, Count = count or 1 };
end

function H.equip(slotId, container, index)
    equipped[slotId] = (container * 256) + index;
end

function H.reset()
    H.sent = {};
    items, bags, equipped = {}, {}, {};
    H.state = { job = 1, jobLevel = 75, race = 1, status = 0, zoning = false, name = 'Testchar' };
end

function H.resourceOf(id) return items[id]; end

local spells = {};
local abilities = {};
function H.defineSpell(id, name, skill) spells[id] = { Name = { name }, Skill = skill, CastTime = 20 }; end
function H.defineAbility(id, name, skill) abilities[id] = { Name = { name }, Skill = skill }; end

local skillNames = { [1] = 'Hand-to-Hand', [4] = 'Great Axe', [33] = 'Elemental Magic', [34] = 'Healing Magic' };

local inventory = {
    GetContainerCount = function(_, container)
        local bag = bags[container];
        if bag == nil then return 0; end
        local max = 0;
        for index in pairs(bag) do if index > max then max = index; end end
        return max;
    end,
    GetContainerItem = function(_, container, index)
        return (bags[container] or {})[index];
    end,
    GetEquippedItem = function(_, slotId)
        return { Index = equipped[slotId] or 0 };
    end,
};

local player = {
    GetMainJob      = function() return H.state.job; end,
    GetSubJob       = function() return 0; end,
    GetMainJobLevel = function() return H.state.jobLevel; end,
    GetStatus       = function() return H.state.status; end,
    GetIsZoning     = function() return H.state.zoning and 1 or 0; end,
};

local party = {
    GetMemberName        = function() return H.state.name; end,
    GetMemberTargetIndex = function() return 1; end,
};

local entity = { GetRace = function() return H.state.race; end };

local memory = {
    GetInventory = function() return inventory; end,
    GetPlayer    = function() return player; end,
    GetParty     = function() return party; end,
    GetEntity    = function() return entity; end,
};

local resources = {
    GetItemById    = function(_, id) return items[id]; end,
    GetSpellById   = function(_, id) return spells[id]; end,
    GetAbilityById = function(_, id) return abilities[id]; end,
    GetString      = function(_, table_, id)
        -- The generated corpus carries skill labels, not ids; the fixtures in
        -- run.lua carry ids. Both have to answer.
        if table_ == 'skills' then
            if type(id) == 'string' then return id; end
            return skillNames[id];
        end
        if table_ == 'jobs_abbr' then return 'WAR'; end
        return nil;
    end,
};

-- The harness is a simulator, not just a spy: equip packets are applied to the
-- equipped state exactly as the server would apply them. That is what makes
-- "apply the same set twice and the second one sends nothing" a real test.
local function applyEquip(index, slotId, container)
    if index == 0 then
        equipped[slotId] = nil;
    else
        equipped[slotId] = (container * 256) + index;
    end
end

local packets = {
    AddOutgoingPacket = function(_, id, data)
        H.sent[#H.sent + 1] = { id = id, data = data };
        if not H.simulate then return; end
        if id == 0x50 then
            applyEquip(data[5], data[6], data[7]);
        elseif id == 0x51 then
            for position = 1, data[5] do
                local offset = 4 + (position * 4) + 1;
                applyEquip(data[offset], data[offset + 1], data[offset + 2]);
            end
        end
    end,
};

H.simulate = false;

-- Bulk-load the generated corpus: every item becomes a resource, and the first
-- `bagLimit` that fit the given job/level go into the inventory.
function H.loadCorpus(corpus, opts)
    opts = opts or {};
    local job, level = opts.job or 1, opts.level or 99;
    local limit = opts.bagLimit or 80;

    -- Every item becomes a resource; only some go in the bags.
    local wearable = {};
    for _, row in ipairs(corpus.equipment) do
        local id, name, ilevel, jobs, slot = row[1], row[2], row[3], row[4], row[5];
        H.defineItem(id, name, slot, { level = ilevel, jobs = jobs });
        if ((jobs == 0) or (math.floor(jobs / (2 ^ job)) % 2 == 1)) and ilevel <= level then
            wearable[#wearable + 1] = row;
        end
    end

    -- Round-robin by slot, so the bags hold gear for all sixteen rather than a
    -- pile of whatever has the lowest item ids.
    local bySlot = {};
    for bit = 0, 15 do bySlot[bit] = {}; end
    for _, row in ipairs(wearable) do
        for bit = 0, 15 do
            if math.floor(row[5] / (2 ^ bit)) % 2 == 1 then
                bySlot[bit][#bySlot[bit] + 1] = row;
            end
        end
    end

    local placed, bag, index, round = 0, 0, 0, 1;
    while placed < limit do
        local addedThisRound = false;
        for bit = 0, 15 do
            local row = bySlot[bit][round];
            if row ~= nil and placed < limit then
                addedThisRound = true;
                index = index + 1;
                if index > 80 then index = 1; bag = bag + 1; end
                H.putInBag(({ 0, 8, 10, 11, 12 })[bag + 1] or 0, index, row[1]);
                placed = placed + 1;
            end
        end
        if not addedThisRound then break; end
        round = round + 1;
    end
    return placed;
end

_G.AshitaCore = {
    GetMemoryManager = function() return memory; end,
    GetResourceManager = function() return resources; end,
    GetPacketManager = function() return packets; end,
    GetInstallPath = function() return H.installPath or '.'; end,
    GetConfigurationManager = function() return { GetInt32 = function() return 2; end }; end,
};

_G.ashita = {
    events = { register = function() end },
    file = { create_dir = function() end },
};

_G.addon = {};

return H;
