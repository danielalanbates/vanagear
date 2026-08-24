-- Vanagear :: head-less test suite. luajit tests/run.lua  (from the repo root)
-- Copyright (c) 2026 Daniel Bates / Bates LLC. All rights reserved.

package.path = './vanagear/?.lua;./tests/?.lua;' .. package.path;

local H = require('harness');
H.installPath = os.getenv('TMPDIR') and (os.getenv('TMPDIR') .. 'vanagear-test') or '/tmp/vanagear-test';
os.execute('rm -rf "' .. H.installPath .. '"');

local slots   = require('modules.slots');
local profile = require('modules.profile');
local rules   = require('modules.rules');
local gear    = require('modules.gear');
local engine  = require('modules.engine');
local commands= require('modules.commands');

local passed, failed = 0, 0;
local function check(name, condition, detail)
    if condition then
        passed = passed + 1;
    else
        failed = failed + 1;
        print(('FAIL  %s%s'):format(name, detail and ('  -- ' .. detail) or ''));
    end
end
local function eq(name, actual, expected)
    check(name, actual == expected, ('got %s, want %s'):format(tostring(actual), tostring(expected)));
end

-- ------------------------------------------------------------------- fixtures

local SLOT = {};
for name, id in pairs(slots.id) do SLOT[name] = 2 ^ id; end
local RINGS = SLOT.ring1 + SLOT.ring2;

local function fixture()
    H.reset();
    H.defineItem(1, 'Walahra Turban', SLOT.head);
    H.defineItem(2, 'Optical Hat',    SLOT.head, { level = 70 });
    H.defineItem(3, 'Fire Sword',     SLOT.main);
    H.defineItem(4, 'Rajas Ring',     RINGS);
    H.defineItem(5, 'Sniper\'s Ring', RINGS);
    H.defineItem(6, 'Relic Mitts',    SLOT.hands, { level = 99 });   -- too high
    H.defineItem(7, 'Byakko\'s Haidate', SLOT.legs, { jobs = 2 ^ 5 }); -- THF only
    H.defineItem(8, 'Wise Gorget',    SLOT.neck);

    H.putInBag(0, 1, 1);   -- Walahra
    H.putInBag(0, 2, 2);   -- Optical
    H.putInBag(0, 3, 3);
    H.putInBag(0, 4, 4);
    H.putInBag(0, 5, 5);
    H.putInBag(0, 6, 5);   -- second Sniper's Ring
    H.putInBag(8, 1, 6);   -- wardrobe
    H.putInBag(8, 2, 7);
    H.putInBag(0, 7, 8);

    H.defineSpell(144, 'Fire IV', 33);
    H.defineSpell(4,   'Cure IV', 34);
    H.defineAbility(41, 'Sturmwind', 4);
    H.defineAbility(0x200 + 1, 'Berserk', nil);
end

local function doc()
    local d = profile.defaults();
    d.settings.debug = false;
    return d;
end

-- --------------------------------------------------------------------- slots

eq('slots.resolve alias',   slots.resolve('Cape'), 'back');
eq('slots.resolve canon',   slots.resolve('RING2'), 'ring2');
eq('slots.resolve garbage', slots.resolve('spleen'), nil);

-- ------------------------------------------------------------------- profile

do
    fixture();
    local d = doc();
    d.sets['ws.rampage'] = { head = 'Walahra Turban', ring1 = { 'A', 'B' } };
    d.settings.debug = true;
    local path = profile.path('Testchar', 'WAR');
    check('profile.write', profile.write(path, d));
    local back = profile.normalize(profile.read(path));
    eq('profile roundtrip set',   back.sets['ws.rampage'].head, 'Walahra Turban');
    eq('profile roundtrip list',  back.sets['ws.rampage'].ring1[2], 'B');
    eq('profile roundtrip false', back.settings.debug, true);
    d.settings.debug = false;
    profile.write(path, d);
    eq('profile keeps false', profile.normalize(profile.read(path)).settings.debug, false);
    eq('profile.key trims', profile.key('  WS.Rampage  '), 'ws.rampage');
end

-- --------------------------------------------------------------------- rules

do
    local chain = rules.chain({ kind = 'ws', name = 'Rampage', skill = 'Great Axe' }, { engaged = true });
    eq('ws chain length', #chain, 5);
    eq('ws chain base',   chain[1], 'idle');
    eq('ws chain tp',     chain[2], 'tp');
    eq('ws chain last',   chain[5], 'ws.rampage');

    local idle = rules.chain({ kind = 'base' }, { engaged = false, resting = true });
    eq('resting chain', table.concat(idle, ','), 'idle,resting');

    local names = {
        ['idle'] = {}, ['tp'] = {}, ['tp:acc'] = {}, ['tp:acc:tp3000'] = {},
        ['ws'] = {}, ['ws:dt'] = {}, ['ws.rampage'] = {}, ['ws.rampage:acc'] = {},
        ['midcast.fire iv'] = {}, ['unrelated'] = {},
    };
    local chain = rules.chain({ kind = 'ws', name = 'Rampage', skill = 'Great Axe' }, { engaged = true });
    local picked = rules.select(names, chain, { acc = true });
    eq('conditions: unmet tokens are dropped',
        table.concat(picked, ' '), 'idle tp tp:acc ws ws.rampage ws.rampage:acc');
    eq('conditions: an unrelated set never appears',
        (table.concat(picked, ' '):find('unrelated')) == nil, true);

    local deeper = rules.select(names, chain, { acc = true, tp3000 = true });
    eq('conditions: a deeper match sorts after a shallower one',
        table.concat(deeper, ' '), 'idle tp tp:acc tp:acc:tp3000 ws ws.rampage ws.rampage:acc');

    local none = rules.select(names, chain, {});
    eq('conditions: with nothing active only plain names apply',
        table.concat(none, ' '), 'idle tp ws ws.rampage');

    local base, tokens = rules.parse('ws.rampage:acc:tp3000');
    eq('conditions: parse base', base, 'ws.rampage');
    eq('conditions: parse token count', #tokens, 2);
    eq('conditions: parse last token', tokens[2], 'tp3000');
end

-- ---------------------------------------------------------------------- gear

do
    fixture();
    local d = doc();
    d.sets['tp']         = { head = 'Walahra Turban', ring1 = 'Rajas Ring', neck = 'Wise Gorget' };
    d.sets['ws']         = { neck = 'remove' };
    d.sets['ws.sturmwind'] = { head = 'Optical Hat' };
    local merged, matched = gear.merge(d, { 'idle', 'tp', 'ws', 'ws.sturmwind' });
    eq('merge overrides',  merged.head, 'Optical Hat');
    eq('merge inherits',   merged.ring1, 'Rajas Ring');
    eq('merge remove',     merged.neck, 'remove');
    eq('merge matched',    table.concat(matched, '>'), 'tp>ws>ws.sturmwind');
end

do
    fixture();
    local bags = gear.snapshotBags();
    check('snapshot finds item', bags['walahra turban'] ~= nil);
    eq('snapshot dupes', #bags["sniper's ring"], 2);

    local ctx = { job = 1, level = 75, race = 1 };
    local used = {};
    local a = gear.pick({ "Sniper's Ring" }, 'ring1', bags, ctx, used);
    local b = gear.pick({ "Sniper's Ring" }, 'ring2', bags, ctx, used);
    check('two copies get distinct indices', a.Index ~= b.Index, ('%s vs %s'):format(a.Index, b.Index));

    local overLevel = gear.pick('Relic Mitts', 'hands', bags, ctx, {});
    check('over-level item still equips as last resort', overLevel ~= nil);
    local _, flag = gear.pick('Relic Mitts', 'hands', bags, ctx, {});
    eq('over-level item flagged', flag, 'unverified');

    local wrongJob = gear.pick({ 'Byakko\'s Haidate', 'Walahra Turban' }, 'legs', bags, ctx, {});
    eq('wrong-job falls through to next candidate', wrongJob.Id, 7); -- nothing else fits legs
    local fallback = gear.pick({ 'Nonexistent Cap', 'Walahra Turban' }, 'head', bags, ctx, {});
    eq('missing item falls through', fallback.Id, 1);
    eq('nothing at all', gear.pick('Ghost Hat', 'head', bags, ctx, {}), nil);
    eq('remove keyword', gear.pick('remove', 'head', bags, ctx, {}), 'remove');
end

-- --------------------------------------------------------------------- apply

do
    fixture();
    local d = doc();
    H.equip(slots.id.head, 0, 1);   -- already wearing Walahra
    d.sets['idle'] = { head = 'Walahra Turban', ring1 = 'Rajas Ring' };
    local actions = gear.apply(d, d.sets['idle']);
    eq('apply skips worn slot', #actions, 1);
    eq('apply changes ring',    actions[1].slot, 'ring1');
    eq('apply used 0x50 for one', H.sent[1].id, 0x50);
    eq('0x50 index',     H.sent[1].data[5], 4);
    eq('0x50 slot',      H.sent[1].data[6], slots.id.ring1);
    eq('0x50 container', H.sent[1].data[7], 0);
end

do
    fixture();
    local d = doc();
    d.sets['idle'] = { head = 'Walahra Turban', ring1 = 'Rajas Ring', main = 'Fire Sword' };
    local actions = gear.apply(d, d.sets['idle']);
    eq('apply batches', #H.sent, 1);
    eq('apply used 0x51', H.sent[1].id, 0x51);
    eq('0x51 count', H.sent[1].data[5], 3);
    eq('0x51 first slot', H.sent[1].data[10], slots.id.main);
    eq('0x51 packet size', #H.sent[1].data, 72);
end

do
    fixture();
    local d = doc();
    d.locks.main = true;
    d.sets['idle'] = { main = 'Fire Sword', head = 'Walahra Turban' };
    local actions = gear.apply(d, d.sets['idle']);
    eq('lock respected', #actions, 1);
    eq('locked slot untouched', actions[1].slot, 'head');
end

do
    fixture();
    H.equip(slots.id.head, 0, 1);
    H.equip(slots.id.ring1, 0, 4);
    local captured = gear.capture();
    eq('capture head', captured.head, 'Walahra Turban');
    eq('capture ring', captured.ring1, 'Rajas Ring');
    eq('capture empty slot', captured.feet, nil);
end

-- -------------------------------------------------------------------- engine

local function actionPacket(category, id)
    local bytes = {};
    for i = 1, 16 do bytes[i] = 0; end
    bytes[0x0A + 1] = category % 256;
    bytes[0x0A + 2] = math.floor(category / 256);
    bytes[0x0C + 1] = id % 256;
    bytes[0x0C + 2] = math.floor(id / 256);
    return string.char(unpack(bytes));
end

do
    fixture();
    local pre, mid = engine.describeAction(actionPacket(0x03, 144));
    eq('spell precast kind', pre.kind, 'precast');
    eq('spell name', pre.name, 'Fire IV');
    eq('spell skill', pre.skill, 'Elemental Magic');
    eq('spell midcast follows', mid.kind, 'midcast');

    local ws = engine.describeAction(actionPacket(0x07, 41));
    eq('ws kind', ws.kind, 'ws');
    eq('ws name', ws.name, 'Sturmwind');
    eq('ws skill', ws.skill, 'Great Axe');

    local ja = engine.describeAction(actionPacket(0x09, 1));
    eq('ja name', ja.name, 'Berserk');

    eq('unknown category ignored', engine.describeAction(actionPacket(0x05, 1)), nil);
    check('spell hold covers the cast', pre.hold > 5, tostring(pre.hold));
    check('ws hold is short', ws.hold < 3);
end

do
    fixture();
    local d = doc();
    engine.doc = d;
    engine.busyUntil = 0;
    d.sets['precast'] = { head = 'Walahra Turban' };
    d.sets['midcast.fire iv'] = { head = 'Optical Hat' };

    local reinjected = nil;
    local order = {};
    local blocked = engine.handleActionOut(actionPacket(0x03, 144), function(data)
        reinjected = data;
        order[#order + 1] = 'action';
    end);
    check('action blocked for precast', blocked);
    check('action re-sent', reinjected ~= nil);
    eq('gear went out before the action', H.sent[1].id, 0x50);
    eq('precast equipped Walahra', H.sent[1].data[5], 1);

    -- The midcast set lands on the next frame.
    H.sent = {};
    H.equip(slots.id.head, 0, 1);
    engine.tick(0);
    eq('midcast equipped Optical Hat', H.sent[1] and H.sent[1].data[5], 2);
end

do
    fixture();
    local d = doc();
    d.settings.precast = false;
    engine.doc = d;
    d.sets['ws'] = { head = 'Walahra Turban' };
    local blocked = engine.handleActionOut(actionPacket(0x07, 41), function() error('should not re-send'); end);
    eq('precast off does not block', blocked, false);
    eq('gear still swapped', H.sent[1].id, 0x50);
end

do
    fixture();
    local d = doc();
    engine.doc = d;
    engine.busyUntil = 0;
    engine.nextTick = 0;
    engine.pendingMidcast = nil;
    d.sets['idle'] = { head = 'Walahra Turban' };
    d.sets['tp']   = { head = 'Optical Hat' };
    H.state.status = 1;  -- engaged
    engine.tick(0);
    eq('engaged uses tp set', H.sent[1].data[5], 2);
    H.sent = {};
    H.equip(slots.id.head, 0, 2);
    H.state.status = 0;
    engine.nextTick = 0;
    engine.tick(0);
    eq('disengaged returns to idle', H.sent[1].data[5], 1);
end

do
    fixture();
    local d = doc();
    engine.doc = d;
    d.sets['idle'] = { head = 'Walahra Turban' };
    H.state.zoning = true;
    H.sent = {};
    engine.nextTick = 0;
    engine.tick(0);
    eq('no swapping while zoning', #H.sent, 0);
    H.state.zoning = false;
end

-- ------------------------------------------------------------------ commands

do
    fixture();
    local session = { doc = doc(), label = 'Testchar/WAR', saved = 0 };
    session.save = function() session.saved = session.saved + 1; end;
    session.reload = function() end;
    engine.doc = session.doc;

    H.equip(slots.id.head, 0, 1);
    H.equip(slots.id.ring1, 0, 4);
    commands.handle(session, 'save idle');
    eq('macro save captured head', session.doc.sets['idle'].head, 'Walahra Turban');
    check('macro save persisted', session.saved == 1);

    commands.handle(session, 'set ws.sturmwind head Optical Hat');
    eq('macro set', session.doc.sets['ws.sturmwind'].head, 'Optical Hat');
    commands.handle(session, 'add ws.sturmwind head Walahra Turban');
    eq('macro add makes a list', session.doc.sets['ws.sturmwind'].head[2], 'Walahra Turban');

    commands.handle(session, 'copy idle tp');
    eq('macro copy', session.doc.sets['tp'].head, 'Walahra Turban');
    commands.handle(session, 'rename tp engaged');
    eq('macro rename removes source', session.doc.sets['tp'], nil);
    eq('macro rename creates target', session.doc.sets['engaged'].head, 'Walahra Turban');

    commands.handle(session, 'clear engaged head');
    eq('macro clear slot', session.doc.sets['engaged'].head, nil);
    commands.handle(session, 'del engaged');
    eq('macro delete', session.doc.sets['engaged'], nil);

    commands.handle(session, 'mode offense acc');
    eq('macro mode value', session.doc.active.offense, 'acc');
    eq('macro mode registers group', session.doc.modes.offense[2], 'acc');
    commands.handle(session, 'cycle offense');
    eq('macro cycle wraps', session.doc.active.offense, 'normal');

    commands.handle(session, 'lock main');
    eq('macro lock', session.doc.locks.main, true);
    commands.handle(session, 'unlock main');
    eq('macro unlock', session.doc.locks.main, nil);

    commands.handle(session, 'tokens');
    commands.handle(session, 'conditions off');
    eq('conditions can be switched off', session.doc.settings.conditions, false);
    commands.handle(session, 'conditions on');

    commands.handle(session, 'auto off');
    eq('macro switch off', session.doc.settings.auto, false);
    commands.handle(session, 'auto');
    eq('macro switch toggles', session.doc.settings.auto, true);

    -- "save over" only stores what actually differs from the base set.
    H.equip(slots.id.ring1, 0, 5);
    commands.handle(session, 'save tp over idle');
    eq('save-over drops matching slots', session.doc.sets['tp'].head, nil);
    eq('save-over keeps changed slots', session.doc.sets['tp'].ring1, "Sniper's Ring");

    H.sent = {};
    commands.handle(session, 'equip idle');
    check('macro equip sends packets', #H.sent > 0);

    check('unknown verb does not throw', commands.handle(session, 'frobnicate') == true);

    local hud = require('modules.hud');
    commands.handle(session, 'hud on');
    eq('macro opens the panel', hud.open[1], true);
    eq('panel state is remembered', session.doc.settings.hud, true);
    commands.handle(session, 'hud');
    eq('macro toggles the panel shut', hud.open[1], false);
    commands.handle(session, 'gui on');
    eq('gui is an alias', hud.open[1], true);
    hud.render(session);
    check('render is inert without imgui', hud.open[1] == true);
end

print(('\n%d passed, %d failed'):format(passed, failed));
os.exit(failed == 0 and 0 or 1);
