-- Vanagear :: the whole game's data, driven through the engine.
--   luajit tests/corpus.lua          (from the repo root)
--
-- run.lua checks the logic against fixtures an author chose. This checks it
-- against every spell, weaponskill, ability and equippable item LandSandBoat
-- publishes - 17,273 rows - because a fixture only ever agrees with whatever
-- its author already believed.
--
-- Copyright (c) 2026 Daniel Bates / Bates LLC. All rights reserved.

package.path = './vanagear/?.lua;./tests/?.lua;' .. package.path;

local H = require('harness');
H.installPath = '/tmp/vanagear-corpus';
os.execute('rm -rf "' .. H.installPath .. '"');

local slots   = require('modules.slots');
local profile = require('modules.profile');
local rules   = require('modules.rules');
local gear    = require('modules.gear');
local engine  = require('modules.engine');

local corpus = dofile('tests/corpus_data.lua');

local passed, failed, notes = 0, 0, {};
local function check(name, ok, detail)
    if ok then passed = passed + 1; else
        failed = failed + 1;
        print(('FAIL  %s%s'):format(name, detail and ('  -- ' .. detail) or ''));
    end
end
local function eq(name, a, b) check(name, a == b, ('got %s want %s'):format(tostring(a), tostring(b))); end
local function note(text) notes[#notes + 1] = text; end
local function section(title) print(('\n== %s'):format(title)); end

local function doc()
    local d = profile.defaults();
    d.settings.debug = false;
    return d;
end

local function actionPacket(category, id)
    local bytes = {};
    for i = 1, 16 do bytes[i] = 0; end
    bytes[0x0A + 1] = category % 256; bytes[0x0A + 2] = math.floor(category / 256);
    bytes[0x0C + 1] = id % 256;       bytes[0x0C + 2] = math.floor(id / 256);
    return string.char(unpack(bytes));
end

local function hasBit(value, index) return math.floor(value / (2 ^ index)) % 2 == 1; end

-- ============================================================ A. the data

section('A. the corpus itself');
check('equipment loaded', #corpus.equipment > 15000, tostring(#corpus.equipment));
check('spells loaded', #corpus.spells > 900, tostring(#corpus.spells));
check('weaponskills loaded', #corpus.weaponskills > 150, tostring(#corpus.weaponskills));
check('abilities loaded', #corpus.abilities > 600, tostring(#corpus.abilities));

-- Every real item must land inside the 16 slots this addon knows about. If the
-- game ever adds a seventeenth, this is where it shows up.
local outside, empty, perSlot = 0, 0, {};
for _, row in ipairs(corpus.equipment) do
    local mask = row[5];
    if mask == 0 then empty = empty + 1; end
    if mask >= 2 ^ 16 then outside = outside + 1; end
    for _, name in ipairs(slots.order) do
        if hasBit(mask, slots.id[name]) then perSlot[name] = (perSlot[name] or 0) + 1; end
    end
end
eq('no item outside the 16 known slots', outside, 0);
eq('no item with an empty slot mask', empty, 0);
for _, name in ipairs(slots.order) do
    check('real items exist for ' .. name, (perSlot[name] or 0) > 100, tostring(perSlot[name]));
end
-- The paired slots must be symmetric: an earring fits either ear, a ring either hand.
eq('ear1 and ear2 hold the same items', perSlot.ear1, perSlot.ear2);
eq('ring1 and ring2 hold the same items', perSlot.ring1, perSlot.ring2);
note(('slot coverage: %s'):format((function()
    local parts = {};
    for _, n in ipairs(slots.order) do parts[#parts + 1] = ('%s=%d'):format(n, perSlot[n] or 0); end
    return table.concat(parts, ' ');
end)()));

-- ====================================================== B. every spell

section('B. all ' .. #corpus.spells .. ' spells');
H.reset();
for _, s in ipairs(corpus.spells) do H.defineSpell(s[1], s[2], s[3]); end

local badName, badSkill, badChain, badMid = 0, 0, 0, 0;
local skillsSeen = {};
for _, s in ipairs(corpus.spells) do
    local id, name, skill = s[1], s[2], s[3];
    local pre, mid = engine.describeAction(actionPacket(0x03, id));
    if pre == nil or pre.name ~= name then badName = badName + 1; end
    if pre == nil or pre.skill ~= skill then badSkill = badSkill + 1; end
    if mid == nil or mid.kind ~= 'midcast' then badMid = badMid + 1; end
    skillsSeen[skill] = true;

    local chain = rules.chain(pre or {}, { engaged = false });
    local wanted = { 'idle', 'precast', 'precast.' .. skill:lower(), 'precast.' .. name:lower() };
    if table.concat(chain, '|') ~= table.concat(wanted, '|') then badChain = badChain + 1; end
end
eq('every spell resolves its name', badName, 0);
eq('every spell resolves its skill', badSkill, 0);
eq('every spell schedules a midcast', badMid, 0);
eq('every spell builds the expected chain', badChain, 0);
local skillCount = 0; for _ in pairs(skillsSeen) do skillCount = skillCount + 1; end
check('spells span many skills', skillCount >= 12, tostring(skillCount));
note(('spell skills exercised: %d'):format(skillCount));

-- ================================================ C. every weaponskill

section('C. all ' .. #corpus.weaponskills .. ' weaponskills');
H.reset();
for _, w in ipairs(corpus.weaponskills) do H.defineAbility(w[1], w[2], w[3]); end
local wsBad, wsChainBad = 0, 0;
for _, w in ipairs(corpus.weaponskills) do
    local id, name, skill = w[1], w[2], w[3];
    local event = engine.describeAction(actionPacket(0x07, id));
    if event == nil or event.kind ~= 'ws' or event.name ~= name or event.skill ~= skill then
        wsBad = wsBad + 1;
    else
        local chain = rules.chain(event, { engaged = true });
        local wanted = { 'idle', 'tp', 'ws', 'ws.' .. skill:lower(), 'ws.' .. name:lower() };
        if table.concat(chain, '|') ~= table.concat(wanted, '|') then wsChainBad = wsChainBad + 1; end
    end
end
eq('every weaponskill resolves', wsBad, 0);
eq('every weaponskill builds the expected chain', wsChainBad, 0);

-- =================================================== D. every ability

section('D. all ' .. #corpus.abilities .. ' job abilities');
H.reset();
for _, a in ipairs(corpus.abilities) do H.defineAbility(0x200 + a[1], a[2], nil); end
local jaBad = 0;
for _, a in ipairs(corpus.abilities) do
    local event = engine.describeAction(actionPacket(0x09, a[1]));
    if event == nil or event.kind ~= 'ja' or event.name ~= a[2] then jaBad = jaBad + 1; end
end
eq('every job ability resolves', jaBad, 0);

-- ============================================ E. equipping real items

section('E. equipping real gear, slot by slot');
H.reset();
H.simulate = true;
local placed = H.loadCorpus(corpus, { job = 1, level = 75, bagLimit = 300 });
check('a WAR75 inventory was built from real items', placed > 100, tostring(placed));

local bags = gear.snapshotBags();
local ctx  = { job = 1, level = 75, race = 1 };
local wrongSlot, resolved = 0, 0;
for _, slotName in ipairs(slots.order) do
    -- Find real items that declare this slot and are in the bags.
    for _, row in ipairs(corpus.equipment) do
        if hasBit(row[5], slots.id[slotName]) and bags[gear.normalizeName(row[2])] then
            local pick = gear.pick(row[2], slotName, bags, ctx, {});
            if pick ~= nil and pick ~= 'remove' then
                resolved = resolved + 1;
                if not hasBit(pick.Resource.Slots, slots.id[slotName]) then
                    wrongSlot = wrongSlot + 1;
                end
            end
            break;
        end
    end
end
eq('every slot resolved a real item', resolved, #slots.order);
eq('no item was equipped into a slot it does not fit', wrongSlot, 0);

-- ========================================== F. simulated swap sessions

section('F. simulated swaps');
local d = doc();
engine.doc = d;

-- Build a full 16-slot set out of real gear that this job can actually wear.
local full = {};
for _, slotName in ipairs(slots.order) do
    for _, row in ipairs(corpus.equipment) do
        if hasBit(row[5], slots.id[slotName]) and bags[gear.normalizeName(row[2])] then
            full[slotName] = row[2];
            break;
        end
    end
end
d.sets['idle'] = full;

H.sent = {};
local first = gear.apply(d, full);
check('a full set equips', #first > 0, tostring(#first));
check('no more than sixteen actions', #first <= 16, tostring(#first));

H.sent = {};
local second = gear.apply(d, full);
eq('applying the same set twice sends nothing', #second, 0);
eq('and no packet went out', #H.sent, 0);

-- Every action must name a distinct slot and a distinct bag entry.
local seenSlot, seenEntry, dupSlot, dupEntry = {}, {}, 0, 0;
for _, action in ipairs(first) do
    if seenSlot[action.slot] then dupSlot = dupSlot + 1; end
    seenSlot[action.slot] = true;
    local token = action.container .. ':' .. action.index;
    if seenEntry[token] then dupEntry = dupEntry + 1; end
    seenEntry[token] = true;
end
eq('no slot equipped twice in one swap', dupSlot, 0);
eq('no bag entry equipped into two slots', dupEntry, 0);

-- Alternate between two full sets repeatedly; the state must track exactly.
local other = {};
for _, slotName in ipairs(slots.order) do
    local count = 0;
    for _, row in ipairs(corpus.equipment) do
        if hasBit(row[5], slots.id[slotName]) and bags[gear.normalizeName(row[2])] then
            count = count + 1;
            if count == 2 then other[slotName] = row[2]; break; end
        end
    end
end
d.sets['tp'] = other;
local flapped = true;
for round = 1, 10 do
    gear.apply(d, other);
    H.sent = {};
    if #gear.apply(d, other) ~= 0 then flapped = false; end
    gear.apply(d, full);
    H.sent = {};
    if #gear.apply(d, full) ~= 0 then flapped = false; end
end
check('ten swaps back and forth stay settled', flapped);

-- ==================================== G. two of the same item, real rings

section('G. duplicates and fallbacks');
H.reset(); H.simulate = true;
local ringName = nil;
for _, row in ipairs(corpus.equipment) do
    if hasBit(row[5], slots.id.ring1) and row[3] <= 75 and (row[4] == 0 or hasBit(row[4], 1)) then
        ringName = row[2];
        H.defineItem(row[1], row[2], row[5], { level = row[3], jobs = row[4] });
        H.putInBag(0, 1, row[1]);
        H.putInBag(0, 2, row[1]);   -- a second copy
        break;
    end
end
check('found a real ring to duplicate', ringName ~= nil, tostring(ringName));
local rbags = gear.snapshotBags();
eq('both copies are indexed', #rbags[gear.normalizeName(ringName)], 2);
local used = {};
local a = gear.pick(ringName, 'ring1', rbags, ctx, used);
local b = gear.pick(ringName, 'ring2', rbags, ctx, used);
check('two copies resolve to different bag slots', a.Index ~= b.Index,
    ('%s vs %s'):format(a and a.Index, b and b.Index));

local missing = gear.pick({ 'No Such Item At All', ringName }, 'ring1', rbags, ctx, {});
check('a fallback list survives a missing first choice', missing ~= nil and missing.Id ~= nil);
eq('nothing at all resolves to nil', gear.pick('No Such Item At All', 'ring1', rbags, ctx, {}), nil);
eq('remove is honoured', gear.pick('remove', 'ring1', rbags, ctx, {}), 'remove');

-- ============================= H. job and level gates, real bitmasks

section('H. job and level gates against real bitmasks');
H.reset();
local gated, allowed, blockedByLevel, blockedByJob = 0, 0, 0, 0;
for _, row in ipairs(corpus.equipment) do
    local id, name, ilevel, jobs, mask = row[1], row[2], row[3], row[4], row[5];
    if gated < 400 and jobs ~= 0 then
        gated = gated + 1;
        H.defineItem(id, name, mask, { level = ilevel, jobs = jobs });
        local entry = { Resource = { Slots = mask, Jobs = jobs, Level = ilevel, Races = 0 } };
        local slotName;
        for _, n in ipairs(slots.order) do if hasBit(mask, slots.id[n]) then slotName = n; break; end end
        local warOk = gear.usable(entry, slotName, { job = 1, level = 75, race = 1 });
        local expected = hasBit(jobs, 1) and ilevel <= 75;
        if warOk == expected then allowed = allowed + 1;
        elseif not hasBit(jobs, 1) then blockedByJob = blockedByJob + 1;
        else blockedByLevel = blockedByLevel + 1; end
    end
end
eq('job and level gating agrees with the real data on all 400 sampled items', allowed, gated);
note(('gate sample: %d items, %d disagreements'):format(gated, blockedByJob + blockedByLevel));

-- ================================================= I. mode combinations

section('I. conditions');

-- Every variety of conditional swap a real Lua profile writes by hand, each
-- expressed as one saved set name. If a row here resolves, the variety is
-- covered; the ones that cannot be expressed are listed at the end.
local VARIETIES = {
    { name = 'plain set',              set = 'tp',                     tokens = {} },
    { name = 'user mode',              set = 'tp:acc',                 tokens = { acc = true } },
    { name = 'two stacked modes',      set = 'tp:acc:dt',              tokens = { acc = true, dt = true } },
    { name = 'low hp',                 set = 'tp:hp25',                tokens = { hp25 = true } },
    { name = 'low mp',                 set = 'idle:mp25',              tokens = { mp25 = true } },
    { name = 'full tp',                set = 'ws:tp3000',              tokens = { tp3000 = true } },
    { name = 'movement gear',          set = 'idle:moving',            tokens = { moving = true } },
    { name = 'sub-job',                set = 'tp:sub-nin',             tokens = { ['sub-nin'] = true } },
    { name = 'day element',            set = 'midcast:firesday',       tokens = { firesday = true } },
    { name = 'weather element',        set = 'midcast:weather-fire',   tokens = { ['weather-fire'] = true } },
    { name = 'mode plus threshold',    set = 'ws.rampage:acc:tp3000',  tokens = { acc = true, tp3000 = true } },
    { name = 'per-spell condition',    set = 'midcast.cure iv:hp25',   tokens = { hp25 = true } },
};

for _, variety in ipairs(VARIETIES) do
    local names = { [variety.set] = {} };
    local base = rules.parse(variety.set);
    local picked = rules.select(names, { base }, variety.tokens);
    eq(('condition variety: %s applies when true'):format(variety.name), picked[1], variety.set);
    local blocked = rules.select(names, { base }, {});
    check(('condition variety: %s is skipped when false'):format(variety.name),
        #blocked == (base == variety.set and 1 or 0));
end

-- Specificity: the deepest satisfied set must win each slot it names.
local layered = {
    ['tp'] = { head = 'A' }, ['tp:acc'] = { head = 'B' },
    ['tp:acc:tp3000'] = { head = 'C' }, ['tp:dt'] = { body = 'D' },
};
local ld = doc();
ld.sets = layered;
local order = rules.select(ld.sets, { 'tp' }, { acc = true, tp3000 = true, dt = true });
eq('deepest condition sorts last', order[#order], 'tp:acc:tp3000');
local merged = gear.merge(ld, order);
eq('deepest condition wins the slot', merged.head, 'C');
eq('a shallower condition still contributes its own slots', merged.body, 'D');

-- The point of walking saved names instead of enumerating subsets: many
-- simultaneous conditions must not cost anything exponential.
local wide = {};
for i = 1, 40 do wide['t' .. i] = true; end
local wideSets = { ['tp'] = {} };
for i = 1, 200 do wideSets['tp:t' .. ((i % 40) + 1)] = {}; end
local before = os.clock();
local wideResult = rules.select(wideSets, { 'tp' }, wide);
local elapsed = os.clock() - before;
check('forty simultaneous conditions resolve at all', #wideResult > 0, tostring(#wideResult));
check('and resolve in linear time', elapsed < 0.05, ('%.4fs'):format(elapsed));
note(('%d conditions x %d saved sets resolved in %.4fs'):format(40, 201, elapsed));

-- ============================== J. a generated profile per job, played

section('J. a full session per job');
local KINDS = { 'idle', 'resting', 'tp', 'precast', 'midcast', 'ws', 'ja', 'preshot', 'midshot', 'item' };
local sessions, sessionFails = 0, 0;
for job = 1, 22 do
    H.reset(); H.simulate = true;
    H.state.job = job; H.state.jobLevel = 75;
    local count = H.loadCorpus(corpus, { job = job, level = 75, bagLimit = 200 });
    if count >= 16 then
        local jbags = gear.snapshotBags();
        local jd = doc();
        engine.doc = jd;
        -- Give every trigger kind its own real set.
        for _, kind in ipairs(KINDS) do
            local set = {};
            for _, slotName in ipairs(slots.order) do
                local seen = 0;
                for _, row in ipairs(corpus.equipment) do
                    if hasBit(row[5], slots.id[slotName]) and jbags[gear.normalizeName(row[2])] then
                        seen = seen + 1;
                        if seen == ((job + #kind) % 3) + 1 then set[slotName] = row[2]; break; end
                    end
                end
            end
            jd.sets[kind] = set;
        end

        local script = {
            { status = 0,  event = { kind = 'base' },     want = 'idle' },
            { status = 33, event = { kind = 'base' },     want = 'resting' },
            { status = 1,  event = { kind = 'base' },     want = 'tp' },
            { status = 1,  event = { kind = 'precast', name = 'Fire', skill = 'Elemental' }, want = 'precast' },
            { status = 1,  event = { kind = 'midcast', name = 'Fire', skill = 'Elemental' }, want = 'midcast' },
            { status = 1,  event = { kind = 'ws', name = 'Rampage', skill = 'Great Axe' },   want = 'ws' },
            { status = 1,  event = { kind = 'ja', name = 'Berserk' },                        want = 'ja' },
            { status = 1,  event = { kind = 'preshot' },  want = 'preshot' },
            { status = 1,  event = { kind = 'midshot' },  want = 'midshot' },
            { status = 1,  event = { kind = 'item', name = 'Hi-Potion' }, want = 'item' },
            { status = 1,  event = { kind = 'base' },     want = 'tp' },     -- aftercast
            { status = 0,  event = { kind = 'base' },     want = 'idle' },   -- disengage
        };
        for _, step in ipairs(script) do
            H.state.status = step.status;
            local _, matched = gear.merge(jd, rules.resolve(jd.sets, step.event, engine.activeCtx()));
            if matched[#matched] ~= step.want then
                sessionFails = sessionFails + 1;
                if sessionFails <= 3 then
                    print(('   job %d: %s wanted %s got %s'):format(job, step.event.kind, step.want,
                        tostring(matched[#matched])));
                end
            end
            engine.equipEvent(step.event, step.event.kind);
        end
        sessions = sessions + 1;
    end
end
check('a session ran for most jobs', sessions >= 18, tostring(sessions));
eq('every step of every session picked the right set', sessionFails, 0);
note(('played %d jobs x %d steps'):format(sessions, 12));

-- ================================================ K. random property sweep

section('K. random sets, 2000 swaps');
math.randomseed(20260823);
H.reset(); H.simulate = true;
H.loadCorpus(corpus, { job = 1, level = 75, bagLimit = 250 });
local sbags = gear.snapshotBags();
local names = {};
for name in pairs(sbags) do names[#names + 1] = name; end
table.sort(names);

local rd = doc();
local violations = { slot = 0, dupSlot = 0, dupEntry = 0, locked = 0, oversize = 0 };
for iteration = 1, 2000 do
    local set = {};
    for _, slotName in ipairs(slots.order) do
        local roll = math.random();
        if roll < 0.55 then
            set[slotName] = names[math.random(#names)];
        elseif roll < 0.62 then
            set[slotName] = { names[math.random(#names)], names[math.random(#names)] };
        elseif roll < 0.66 then
            set[slotName] = 'remove';
        end
    end
    rd.locks = {};
    if iteration % 7 == 0 then rd.locks[slots.order[math.random(#slots.order)]] = true; end
    rd.settings.equipset = (iteration % 2 == 0);

    H.sent = {};
    local actions = gear.apply(rd, set);
    local seenS, seenE = {}, {};
    for _, action in ipairs(actions) do
        if action.index ~= 0 then
            -- Random sets ask for items in slots they cannot go in. The engine
            -- must simply not equip those, no matter how the set was written.
            local res = H.resourceOf(action.id);
            if res ~= nil and not hasBit(res.Slots, action.slotId) then
                violations.slot = violations.slot + 1;
            end
        end
        if seenS[action.slot] then violations.dupSlot = violations.dupSlot + 1; end
        seenS[action.slot] = true;
        local token = action.container .. ':' .. action.index;
        if action.index ~= 0 then
            if seenE[token] then violations.dupEntry = violations.dupEntry + 1; end
            seenE[token] = true;
        end
        if rd.locks[action.slot] then violations.locked = violations.locked + 1; end
    end
    if #actions > 16 then violations.oversize = violations.oversize + 1; end
    for _, packet in ipairs(H.sent) do
        if packet.id == 0x51 and #packet.data ~= 72 then violations.oversize = violations.oversize + 1; end
        if packet.id == 0x50 and #packet.data ~= 8 then violations.oversize = violations.oversize + 1; end
    end
end
eq('never equipped an item into a slot it does not fit', violations.slot, 0);
eq('never equipped two items into one slot', violations.dupSlot, 0);
eq('never equipped one bag entry into two slots', violations.dupEntry, 0);
eq('never touched a locked slot', violations.locked, 0);
eq('never built a malformed packet', violations.oversize, 0);

print(('\n%d passed, %d failed'):format(passed, failed));
for _, text in ipairs(notes) do print('   ' .. text); end
os.exit(failed == 0 and 0 or 1);
