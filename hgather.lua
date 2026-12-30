--[[
* Goal of this addon is to build on hgather, adding configurable elements
* and extending support to other H.E.L.M., hunting, and fishing activities.
*
* Used atom0s equipmon as a base for the config elements of this addon
* https://ashitaxi.com/
--]]

addon.name      = 'hgather';
addon.author    = 'Hastega, samson-ffxi, Xua';
addon.version   = '2.0.0';
addon.desc      = 'General purpose gathering tracker.';
addon.link      = 'https://github.com/XTayuun/HGather';
addon.commands  = { '/hgather' };

require('common');
local chat      = require('chat');
local imgui     = require('imgui');
local settings  = require('settings');
local data      = require('constants');

-- Ashita 4.0-4.3+ ImGui compatibility constants
local CHILD_BORDER_FLAGS      = (ImGuiChildFlags_Borders ~= nil) and ImGuiChildFlags_Borders or true;
local TAB_BAR_FLAGS           = ImGuiTabBarFlags_NoCloseWithMiddleMouseButton or 0;
local STYLE_VAR_ITEM_SPACING  = ImGuiStyleVar_ItemSpacing or 14;
local USE_PUSH_FONT_SCALING   = (imgui.SetWindowFontScale == nil) or ((IMGUI_VERSION_NUM or 0) >= 19200);
local ITEM_PRICES_BUF_SIZE    = 32768;

local ORE_BAD_WEATHER = T{ 'Clear', 'Sunshine', 'Clouds', 'Unknown' };

-- Default Settings
local default_settings = T{
    visible          = T{ true },
    always_visible   = T{ false },
    moon_display     = T{ true },
    weather_display  = T{ false },
    lastitem_display = T{ false },
    hunt_display     = T{ false },
    fish_display     = T{ false },
    display_timeout  = T{ 600 },
    opacity          = T{ 1.0 },
    padding          = T{ 1.0 },
    scale            = T{ 1.0 },
    item_index       = data.ItemIndex,
    font_scale       = T{ 1.0 },
    x                = T{ 100 },
    y                = T{ 100 },

    -- Chocobo Digging Display Settings
    digging = T{
        gysahl_cost     = T{ 62 },
        gysahl_subtract = T{ false },
        skillup_display = T{ true },
        ore_display     = T{ false },
        dig_skill       = T{ 0 },
    },
    mining = T{
        pickaxe_cost     = T{ 120 },
        pickaxe_subtract = T{ false },
    },
    harvest = T{
        sickle_cost     = T{ 400 },
        sickle_subtract = T{ false },
    },
    logging = T{
        hatchet_cost     = T{ 300 },
        hatchet_subtract = T{ false },
    },
    reset_on_load = T{ false },
    first_attempt = 0,

    -- Save dig items/tries across sessions for fatigue tracking
    dig_rewards = T{ },
    dig_items   = 0,
    dig_tries   = 0,
    -- Mining rewards
    mine_rewards = T{ },
    mine_items   = 0,
    mine_tries   = 0,
    mine_break   = 0,
    -- Excavate rewards
    exca_rewards = T{ },
    exca_items   = 0,
    exca_tries   = 0,
    exca_break   = 0,
    -- Harvest rewards
    harv_rewards = T{ },
    harv_items   = 0,
    harv_tries   = 0,
    harv_break   = 0,
    -- Logging rewards
    logg_rewards = T{ },
    logg_items   = 0,
    logg_tries   = 0,
    logg_break   = 0,
    -- Fishing rewards
    fish_rewards = T{ },
    fish_items   = 0,
    fish_tries   = 0,
    fish_monst   = 0,
    -- Hunting rewards
    hunt_rewards = T{ },
    hunt_items   = 0,
    hunt_kills   = 0,
    hunt_steals  = 0,
    hunt_stealt  = 0,
    hunt_rawgil  = 0,
};

-- HGather Runtime State
local hgather = T{
    settings = settings.load(default_settings),

    editor = T{
        is_open = T{ false },
    },

    pos_dirty     = true,
    last_attempt  = 0,
    last_dig_time = 0,
    last_item     = '',
    attempt_type  = '',
    imgui_window  = 'digging',

    pricing = T{ },

    pointers = {
        vana_time = 0,
        weather   = 0,
    },

    digging = T{
        dig_timing     = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 },
        dig_index      = 1,
        dig_per_minute = 0,
        dig_skillup    = 0.0,
        dig_gph        = 0,
        zone_empty     = T{ false },
    },
    mining = T{
        mine_gph = 0,
    },
    excavate = T{
        exca_gph = 0,
    },
    harvest = T{
        harv_gph = 0,
    },
    logging = T{
        logg_gph = 0,
    },
    hunting = T{
        hunt_gph = 0,
    },
    fishing = T{
        fish_gph = 0,
    },
};

----------------------------------------------------------------------------------------------------
-- Utility Helpers
----------------------------------------------------------------------------------------------------

local function split(inputstr, sep)
    if (sep == nil) then
        sep = '%s';
    end
    local t = T{ };
    for str in string.gmatch(inputstr, '([^' .. sep .. ']+)') do
        table.insert(t, str);
    end
    return t;
end

local function escape_pattern(str)
    return (str:gsub('([%(%)%.%%%+%-%*%?%[%]%^%$])', '%%%1'));
end

local function get_player_name()
    local party = AshitaCore:GetMemoryManager():GetParty();
    if (party == nil) then
        return '';
    end
    local name = party:GetMemberName(0);
    if (name == nil or name == '') then
        return '';
    end
    return name;
end

local function show_help(desc)
    imgui.SameLine();
    imgui.TextDisabled('(?)');
    if (imgui.IsItemHovered()) then
        imgui.BeginTooltip();
        imgui.PushTextWrapPos(imgui.GetFontSize() * 35.0);
        imgui.TextUnformatted(desc);
        imgui.PopTextWrapPos();
        imgui.EndTooltip();
    end
end

local function push_font_scale(scale)
    local clamped = math.max(0.1, math.min(2.0, tonumber(scale) or 1.0));
    if (USE_PUSH_FONT_SCALING and imgui.PushFont ~= nil and imgui.GetFont ~= nil and imgui.GetFontSize ~= nil) then
        local font = imgui.GetFont();
        local base_size = imgui.GetFontSize();
        if (font ~= nil and base_size ~= nil and base_size > 0) then
            imgui.PushFont(font, base_size * clamped);
            return true;
        end
    elseif (imgui.SetWindowFontScale ~= nil) then
        imgui.SetWindowFontScale(clamped);
    end
    return false;
end

local function pop_font_scale(pushed)
    if (pushed and imgui.PopFont ~= nil) then
        imgui.PopFont();
    end
end

--[[
* Formats a number with thousands commas. Always returns a string.
* https://stackoverflow.com/questions/10989788/format-integer-in-lua
--]]
local function format_int(number)
    if (type(number) ~= 'number' or number ~= number or number == math.huge or number == -math.huge) then
        return '0';
    end

    local str = tostring(number);
    if (#str < 4) then
        return str;
    end

    local _, _, minus, int, fraction = str:find('([-]?)(%d+)([.]?%d*)');
    if (int == nil) then
        return str;
    end

    int = int:reverse():gsub('(%d%d%d)', '%1,');
    return minus .. int:reverse():gsub('^,', '') .. fraction;
end

--[[
* Parses item prices from hgather.settings.item_index.
* Splits on the LAST colon so item names containing colons (e.g. ninja scrolls) work properly.
--]]
local function update_pricing()
    hgather.pricing = T{ };
    if (type(hgather.settings.item_index) ~= 'table') then
        return;
    end

    for _, entry in pairs(hgather.settings.item_index) do
        if (type(entry) == 'string') then
            local itemname, itemvalue = entry:match('^%s*(.-)%s*:%s*(%d+)%s*$');
            if (itemname ~= nil and itemname ~= '' and itemvalue ~= nil) then
                local numeric_value = tonumber(itemvalue);
                if (numeric_value ~= nil) then
                    hgather.pricing[itemname:lower()] = numeric_value;
                end
            end
        end
    end
end

--[[
* Migrates legacy v1.4 settings and sanitizes numeric fields.
--]]
local function sanitize_settings()
    local s = hgather.settings;

    -- Migrate legacy v1.4 rewards table into dig_rewards if dig_rewards is empty
    if (type(s.rewards) == 'table' and next(s.rewards) ~= nil and next(s.dig_rewards) == nil) then
        for k, v in pairs(s.rewards) do
            s.dig_rewards[k] = v;
        end
        s.rewards = nil;
    end

    -- Heal string dig_skill values saved by older versions (caused ImGui InputFloat to reset to 0)
    if (s.digging ~= nil and s.digging.dig_skill ~= nil) then
        s.digging.dig_skill[1] = tonumber(s.digging.dig_skill[1]) or 0;
    end

    if (s.font_scale ~= nil) then
        s.font_scale[1] = math.max(0.1, math.min(2.0, tonumber(s.font_scale[1]) or 1.0));
    end

    if (s.opacity ~= nil) then
        s.opacity[1] = math.max(0.125, math.min(1.0, tonumber(s.opacity[1]) or 1.0));
    end
end

local function calculate_dpm(dig_time_ms)
    hgather.digging.dig_timing[hgather.digging.dig_index] = dig_time_ms;

    local total_count = 0;
    local total_time = 0;
    for i = 2, #hgather.digging.dig_timing do
        local curr = hgather.digging.dig_timing[i];
        local prev = hgather.digging.dig_timing[i - 1];
        if (curr > 0 and prev > 0 and curr > prev) then
            total_count = total_count + 1;
            total_time = total_time + (curr - prev);
        end
    end

    if (total_count > 0 and total_time > 0) then
        hgather.digging.dig_per_minute = 60.0 / ((total_time / total_count) / 1000.0);
    else
        hgather.digging.dig_per_minute = 0;
    end

    if (hgather.digging.dig_index >= #hgather.digging.dig_timing) then
        hgather.digging.dig_index = 1;
    else
        hgather.digging.dig_index = hgather.digging.dig_index + 1;
    end
end

local function get_elapsed_seconds()
    local first = hgather.settings.first_attempt or 0;
    if (first <= 0) then
        return 0;
    end

    local now_s = ashita.time.clock()['s'];
    local elapsed = now_s - math.floor(first / 1000.0);
    if (elapsed < 0) then
        -- Monotonic clock reset (e.g. after system reboot)
        hgather.settings.first_attempt = ashita.time.clock()['ms'];
        return 0;
    end
    return elapsed;
end

local function update_gph(state_table, gph_key, total_worth)
    local elapsed = get_elapsed_seconds();
    if (elapsed <= 0) then
        state_table[gph_key] = 0;
        return 0;
    end

    if ((ashita.time.clock()['s'] % 3) == 0 or state_table[gph_key] == 0) then
        state_table[gph_key] = math.floor((total_worth / elapsed) * 3600);
    end
    return state_table[gph_key];
end

local function count_inventory_item(item_id)
    local inv = AshitaCore:GetMemoryManager():GetInventory();
    if (inv == nil) then
        return 0;
    end

    local total = 0;
    for slot = 0, 80 do
        local item = inv:GetContainerItem(0, slot);
        if (item ~= nil and item.Id == item_id) then
            total = total + item.Count;
        end
    end
    return total;
end

local function get_sorted_rewards(rewards_tbl)
    local keys = { };
    for k in pairs(rewards_tbl) do
        table.insert(keys, k);
    end
    table.sort(keys);

    local lines = { };
    local total_worth = 0;
    for _, k in ipairs(keys) do
        local count = rewards_tbl[k];
        local unit_price = hgather.pricing[k] or 0;
        local item_total = unit_price * count;
        total_worth = total_worth + item_total;
        table.insert(lines, k .. ': x' .. format_int(count) .. ' (' .. format_int(item_total) .. 'g)');
    end

    return table.concat(lines, '\n'), total_worth;
end

----------------------------------------------------------------------------------------------------
-- Memory Helpers (borrowed from LuAshitacast, cached once to avoid per-frame scans)
----------------------------------------------------------------------------------------------------

local function init_memory_pointers()
    if (hgather.pointers.vana_time == 0) then
        hgather.pointers.vana_time = ashita.memory.find('FFXiMain.dll', 0, 'B0015EC390518B4C24088D4424005068', 0, 0);
    end
    if (hgather.pointers.weather == 0) then
        hgather.pointers.weather = ashita.memory.find('FFXiMain.dll', 0, '66A1????????663D????72', 0, 0);
    end
end

local function get_timestamp()
    if (hgather.pointers.vana_time == 0) then
        init_memory_pointers();
    end
    if (hgather.pointers.vana_time == 0) then
        return nil;
    end

    local pointer = ashita.memory.read_uint32(hgather.pointers.vana_time + 0x34);
    if (pointer == 0) then
        return nil;
    end

    local raw_time = ashita.memory.read_uint32(pointer + 0x0C) + 92514960;
    return {
        day    = math.floor(raw_time / 3456),
        hour   = math.floor(raw_time / 144) % 24,
        minute = math.floor((raw_time % 144) / 2.4),
    };
end

local function get_weather()
    if (hgather.pointers.weather == 0) then
        init_memory_pointers();
    end
    if (hgather.pointers.weather == 0) then
        return 'Unknown';
    end

    local pointer = ashita.memory.read_uint32(hgather.pointers.weather + 0x02);
    if (pointer == 0) then
        return 'Unknown';
    end

    local weather_id = ashita.memory.read_uint8(pointer);
    return data.Weather[weather_id] or 'Unknown';
end

local function get_moon()
    local timestamp = get_timestamp();
    if (timestamp == nil) then
        return {
            MoonPhase        = 'Unknown',
            MoonPhasePercent = 0,
        };
    end

    local moon_index = ((timestamp.day + 26) % 84) + 1;
    return {
        MoonPhase        = data.MoonPhase[moon_index] or 'Unknown',
        MoonPhasePercent = data.MoonPhasePercent[moon_index] or 0,
    };
end

local function compute_dig_estimates(moon_percent)
    -- Dig accuracy estimate formulas taken from ASB
    local dig_rate = 0.85;
    local dig_skill = tonumber(hgather.settings.digging.dig_skill[1]) or 0;
    local dig_rank = math.floor(dig_skill / 10);
    local item_cap = 100 + (dig_rank * 10);
    local skill_modifier = 0.5 + (dig_rank / 20);
    local moon_dist = moon_percent;
    if (moon_dist < 50) then
        moon_dist = 100 - moon_dist;
    end
    local moon_modifier = 1 - (100 - moon_dist) / 100;
    local rate_factor = dig_rate * moon_modifier * skill_modifier;

    return {
        dig_skill    = dig_skill,
        item_cap     = item_cap,
        rate_factor  = rate_factor,
        acc_estimate = rate_factor * 100,
    };
end

local function is_ore_possible(moon_phase, moon_percent, weather)
    if (hgather.digging.zone_empty[1]) then
        return false, 'No - EMPTY ZONE', data.ImGuiColors.RED;
    end

    -- Waxing Crescent, between 7-24%, active elemental weather (not Clear/Sunshine/Clouds)
    if (moon_phase == 'Waxing Crescent' and moon_percent > 6 and moon_percent < 25) then
        if (not ORE_BAD_WEATHER:contains(weather)) then
            return true, 'Yes!', data.ImGuiColors.GREEN;
        end
    end

    return false, 'No', data.ImGuiColors.ORANGE;
end

----------------------------------------------------------------------------------------------------
-- Session Clearing & Recording
----------------------------------------------------------------------------------------------------

local function normalize_activity(name)
    if (name == nil) then
        return nil;
    end
    local lower = name:lower();
    if (lower == 'dig' or lower == 'digg' or lower == 'digging') then return 'digg'; end
    if (lower == 'mine' or lower == 'mining') then return 'mine'; end
    if (lower == 'exca' or lower == 'excavate' or lower == 'excavating') then return 'exca'; end
    if (lower == 'harv' or lower == 'harvest' or lower == 'harvesting') then return 'harv'; end
    if (lower == 'log' or lower == 'logg' or lower == 'logging') then return 'logg'; end
    if (lower == 'hunt' or lower == 'hunting') then return 'hunt'; end
    if (lower == 'fish' or lower == 'fishing') then return 'fish'; end
    if (lower == 'all') then return 'all'; end
    return nil;
end

local function clear_rewards(target_arg)
    local target = normalize_activity(target_arg) or 'all';

    if (target == 'all') then
        hgather.last_attempt = 0;
        hgather.last_dig_time = 0;
        hgather.last_item = '';
        hgather.attempt_type = '';
        hgather.settings.first_attempt = 0;
    end

    if (target == 'all' or target == 'digg') then
        hgather.settings.dig_rewards = T{ };
        hgather.settings.dig_items = 0;
        hgather.settings.dig_tries = 0;
        hgather.digging.dig_skillup = 0.0;
        hgather.digging.dig_gph = 0;
        hgather.digging.dig_timing = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
        hgather.digging.dig_index = 1;
        hgather.digging.dig_per_minute = 0;
        hgather.digging.zone_empty[1] = false;
        hgather.last_item = '';
    end
    if (target == 'all' or target == 'mine') then
        hgather.settings.mine_rewards = T{ };
        hgather.settings.mine_break = 0;
        hgather.settings.mine_items = 0;
        hgather.settings.mine_tries = 0;
        hgather.mining.mine_gph = 0;
    end
    if (target == 'all' or target == 'exca') then
        hgather.settings.exca_rewards = T{ };
        hgather.settings.exca_break = 0;
        hgather.settings.exca_items = 0;
        hgather.settings.exca_tries = 0;
        hgather.excavate.exca_gph = 0;
    end
    if (target == 'all' or target == 'harv') then
        hgather.settings.harv_rewards = T{ };
        hgather.settings.harv_break = 0;
        hgather.settings.harv_items = 0;
        hgather.settings.harv_tries = 0;
        hgather.harvest.harv_gph = 0;
    end
    if (target == 'all' or target == 'logg') then
        hgather.settings.logg_rewards = T{ };
        hgather.settings.logg_break = 0;
        hgather.settings.logg_items = 0;
        hgather.settings.logg_tries = 0;
        hgather.logging.logg_gph = 0;
    end
    if (target == 'all' or target == 'fish') then
        hgather.settings.fish_rewards = T{ };
        hgather.settings.fish_monst = 0;
        hgather.settings.fish_items = 0;
        hgather.settings.fish_tries = 0;
        hgather.fishing.fish_gph = 0;
    end
    if (target == 'all' or target == 'hunt') then
        hgather.settings.hunt_rewards = T{ };
        hgather.settings.hunt_items = 0;
        hgather.settings.hunt_kills = 0;
        hgather.settings.hunt_steals = 0;
        hgather.settings.hunt_stealt = 0;
        hgather.settings.hunt_rawgil = 0;
        hgather.hunting.hunt_gph = 0;
    end
end

local function ensure_visible()
    if (not hgather.settings.visible[1]) then
        hgather.settings.visible[1] = true;
    end
end

local function record_reward(rewards_tbl, item_name)
    if (item_name == nil or item_name == '') then
        return;
    end
    rewards_tbl[item_name] = (rewards_tbl[item_name] or 0) + 1;
end

local function handle_dig(dig_success)
    ensure_visible();
    hgather.settings.dig_tries = hgather.settings.dig_tries + 1;

    if (dig_success ~= nil and dig_success ~= '') then
        hgather.settings.dig_items = hgather.settings.dig_items + 1;
        hgather.digging.zone_empty[1] = false;
        hgather.last_item = dig_success;
        record_reward(hgather.settings.dig_rewards, dig_success);
    end
end

local function handle_helm(prefix, item_name, broke)
    ensure_visible();
    hgather.settings[prefix .. '_tries'] = hgather.settings[prefix .. '_tries'] + 1;

    if (broke) then
        hgather.settings[prefix .. '_break'] = hgather.settings[prefix .. '_break'] + 1;
    end

    if (item_name ~= nil and item_name ~= '') then
        hgather.settings[prefix .. '_items'] = hgather.settings[prefix .. '_items'] + 1;
        hgather.last_item = item_name;
        record_reward(hgather.settings[prefix .. '_rewards'], item_name);
    end
end

local function handle_hunt(item_name)
    ensure_visible();
    if (item_name ~= nil and item_name ~= '') then
        hgather.settings.hunt_items = hgather.settings.hunt_items + 1;
        hgather.last_item = item_name;
        record_reward(hgather.settings.hunt_rewards, item_name);
    end
end

local function handle_fish(item_name)
    ensure_visible();
    if (item_name ~= nil and item_name ~= '') then
        hgather.settings.fish_items = hgather.settings.fish_items + 1;
        hgather.last_item = item_name;
        record_reward(hgather.settings.fish_rewards, item_name);
    end
end

----------------------------------------------------------------------------------------------------
-- ImGui Display Tabs & Report Formatting
----------------------------------------------------------------------------------------------------

local function render_rewards_and_gil(rewards_tbl, state_tbl, gph_key, extra_gil, subtract_cost, subtract_label)
    imgui.Separator();
    imgui.PushStyleVar(STYLE_VAR_ITEM_SPACING, { 1, 4 });
    local rewards_text, total_worth = get_sorted_rewards(rewards_tbl);
    imgui.TextUnformatted(rewards_text);
    imgui.PopStyleVar();

    imgui.Separator();
    imgui.PushStyleVar(STYLE_VAR_ITEM_SPACING, { 1, 4 });
    total_worth = total_worth + (extra_gil or 0) - (subtract_cost or 0);
    local gph = update_gph(state_tbl, gph_key, total_worth);
    local label = (subtract_label ~= nil) and ('Gil Made (' .. subtract_label .. '): ') or 'Gil Made: ';
    imgui.TextUnformatted(label .. format_int(total_worth) .. 'g (' .. format_int(gph) .. ' gph)');
    imgui.PopStyleVar();
end

local function render_dig_tab()
    local moon_table = get_moon();
    local moon_phase = moon_table.MoonPhase;
    local moon_percent = moon_table.MoonPhasePercent;
    local weather = get_weather();
    local est = compute_dig_estimates(moon_percent);

    local accuracy = 0;
    if (hgather.settings.dig_tries ~= 0) then
        accuracy = (hgather.settings.dig_items / hgather.settings.dig_tries) * 100;
    end

    local greens_total = count_inventory_item(data.ToolIds.GYSAHL_GREENS);
    local greens_cost = hgather.settings.dig_tries * hgather.settings.digging.gysahl_cost[1];

    imgui.PushStyleVar(STYLE_VAR_ITEM_SPACING, { 1, 1 });

    local header_lines = {
        'Attempted Digs: ' .. hgather.settings.dig_tries .. ' (' .. string.format('%.2f', hgather.digging.dig_per_minute) .. ' dpm)',
        'Greens Cost: ' .. format_int(greens_cost),
        'Greens Remaining: ' .. format_int(greens_total) .. ' (' .. math.floor(greens_total * est.rate_factor) .. ' est items)',
        'Items Dug: ' .. hgather.settings.dig_items .. ' (' .. (est.item_cap - hgather.settings.dig_items) .. ' to fatigue)',
    };
    imgui.TextUnformatted(table.concat(header_lines, '\n'));

    if (hgather.settings.lastitem_display[1]) then
        imgui.TextUnformatted('Last Item: ');
        imgui.SameLine();
        if (hgather.digging.zone_empty[1]) then
            imgui.TextColored(data.ImGuiColors.RED, 'ZONE EMPTY');
        else
            imgui.TextUnformatted(hgather.last_item);
        end
    end

    local mid_lines = {
        'Dig Accuracy: ' .. string.format('%.1f', accuracy) .. '% act -- ' .. string.format('%.1f', est.acc_estimate) .. '% est',
    };
    if (hgather.settings.moon_display[1]) then
        table.insert(mid_lines, 'Moon: ' .. tostring(moon_phase) .. ' (' .. tostring(moon_percent) .. '%)');
    end
    imgui.TextUnformatted(table.concat(mid_lines, '\n'));

    if (hgather.settings.weather_display[1]) then
        imgui.TextUnformatted('Weather: ');
        imgui.SameLine();
        imgui.TextColored(data.WeatherColors[weather] or data.ImGuiColors.LIGHT, tostring(weather));
    end

    if (hgather.settings.digging.ore_display[1]) then
        local _, ore_text, ore_color = is_ore_possible(moon_phase, moon_percent, weather);
        imgui.TextUnformatted('Ore Possible?: ');
        imgui.SameLine();
        imgui.TextColored(ore_color, ore_text);
    end

    if (hgather.settings.digging.skillup_display[1]) then
        imgui.TextUnformatted('Dig Skill: ' .. string.format('%.1f', est.dig_skill) .. ' (' .. string.format('%.1f', hgather.digging.dig_skillup) .. '+)');
    end

    imgui.PopStyleVar();

    local subtract_cost = 0;
    local subtract_label = nil;
    if (hgather.settings.digging.gysahl_subtract[1]) then
        subtract_cost = greens_cost;
        subtract_label = 'minus greens';
    end

    render_rewards_and_gil(hgather.settings.dig_rewards, hgather.digging, 'dig_gph', 0, subtract_cost, subtract_label);
end

local HELM_TABS = {
    mine = {
        prefix         = 'mine',
        title          = 'Mining',
        tool_name      = 'Pickaxe',
        tool_plural    = 'pickaxes',
        tool_id        = data.ToolIds.PICKAXE,
        items_label    = 'Items Mined',
        settings_group = 'mining',
        cost_key       = 'pickaxe_cost',
        subtract_key   = 'pickaxe_subtract',
        state_group    = 'mining',
        gph_key        = 'mine_gph',
    },
    exca = {
        prefix         = 'exca',
        title          = 'Excavating',
        tool_name      = 'Pickaxe',
        tool_plural    = 'pickaxes',
        tool_id        = data.ToolIds.PICKAXE,
        items_label    = 'Items Excavated',
        settings_group = 'mining',
        cost_key       = 'pickaxe_cost',
        subtract_key   = 'pickaxe_subtract',
        state_group    = 'excavate',
        gph_key        = 'exca_gph',
    },
    logg = {
        prefix         = 'logg',
        title          = 'Logging',
        tool_name      = 'Hatchet',
        tool_plural    = 'hatchets',
        tool_id        = data.ToolIds.HATCHET,
        items_label    = 'Items Chopped',
        settings_group = 'logging',
        cost_key       = 'hatchet_cost',
        subtract_key   = 'hatchet_subtract',
        state_group    = 'logging',
        gph_key        = 'logg_gph',
    },
    harv = {
        prefix         = 'harv',
        title          = 'Harvesting',
        tool_name      = 'Sickle',
        tool_plural    = 'sickles',
        tool_id        = data.ToolIds.SICKLE,
        items_label    = 'Items Harvested',
        settings_group = 'harvest',
        cost_key       = 'sickle_cost',
        subtract_key   = 'sickle_subtract',
        state_group    = 'harvest',
        gph_key        = 'harv_gph',
    },
};

local function render_helm_tab(cfg)
    local moon_table = get_moon();
    local tries = hgather.settings[cfg.prefix .. '_tries'];
    local items = hgather.settings[cfg.prefix .. '_items'];
    local breaks = hgather.settings[cfg.prefix .. '_break'];
    local rewards = hgather.settings[cfg.prefix .. '_rewards'];
    local tool_cfg = hgather.settings[cfg.settings_group];
    local tool_cost = breaks * tool_cfg[cfg.cost_key][1];
    local tools_remaining = count_inventory_item(cfg.tool_id);

    local accuracy = 0;
    if (tries ~= 0) then
        accuracy = (items / tries) * 100;
    end

    imgui.PushStyleVar(STYLE_VAR_ITEM_SPACING, { 1, 1 });

    local lines = {
        cfg.tool_name .. ' Swings: ' .. tries,
        cfg.tool_name .. ' Cost: ' .. format_int(tool_cost) .. ' (' .. format_int(breaks) .. ' breaks)',
        cfg.tool_name .. ' Remaining: ' .. format_int(tools_remaining),
        cfg.items_label .. ': ' .. items,
        'Swing Accuracy: ' .. string.format('%.2f', accuracy) .. '%',
    };
    if (hgather.settings.lastitem_display[1]) then
        table.insert(lines, 'Last Item: ' .. hgather.last_item);
    end
    if (hgather.settings.moon_display[1]) then
        table.insert(lines, 'Moon: ' .. tostring(moon_table.MoonPhase) .. ' (' .. tostring(moon_table.MoonPhasePercent) .. '%)');
    end
    imgui.TextUnformatted(table.concat(lines, '\n'));

    if (hgather.settings.weather_display[1]) then
        local weather = get_weather();
        imgui.TextUnformatted('Weather: ');
        imgui.SameLine();
        imgui.TextColored(data.WeatherColors[weather] or data.ImGuiColors.LIGHT, tostring(weather));
    end

    imgui.PopStyleVar();

    local subtract_cost = 0;
    local subtract_label = nil;
    if (tool_cfg[cfg.subtract_key][1]) then
        subtract_cost = tool_cost;
        subtract_label = 'minus ' .. cfg.tool_plural;
    end

    render_rewards_and_gil(rewards, hgather[cfg.state_group], cfg.gph_key, 0, subtract_cost, subtract_label);
end

local function render_fish_tab()
    local moon_table = get_moon();
    local accuracy = 0;
    if (hgather.settings.fish_tries ~= 0) then
        accuracy = (hgather.settings.fish_items / hgather.settings.fish_tries) * 100;
    end

    imgui.PushStyleVar(STYLE_VAR_ITEM_SPACING, { 1, 1 });

    local lines = {
        'Lines Cast: ' .. hgather.settings.fish_tries,
        'Items Caught: ' .. hgather.settings.fish_items,
        'Monsters Caught: ' .. hgather.settings.fish_monst,
        'Fishing Accuracy: ' .. string.format('%.2f', accuracy) .. '%',
    };
    if (hgather.settings.moon_display[1]) then
        table.insert(lines, 'Moon: ' .. tostring(moon_table.MoonPhase) .. ' (' .. tostring(moon_table.MoonPhasePercent) .. '%)');
    end
    imgui.TextUnformatted(table.concat(lines, '\n'));

    if (hgather.settings.weather_display[1]) then
        local weather = get_weather();
        imgui.TextUnformatted('Weather: ');
        imgui.SameLine();
        imgui.TextColored(data.WeatherColors[weather] or data.ImGuiColors.LIGHT, tostring(weather));
    end

    imgui.PopStyleVar();

    render_rewards_and_gil(hgather.settings.fish_rewards, hgather.fishing, 'fish_gph', 0, 0, nil);
end

local function render_hunt_tab()
    local moon_table = get_moon();
    local accuracy = 0;
    if (hgather.settings.hunt_kills ~= 0) then
        accuracy = (hgather.settings.hunt_items / hgather.settings.hunt_kills) * 100;
    end

    local steal_acc = 0;
    if (hgather.settings.hunt_stealt > 0) then
        steal_acc = (hgather.settings.hunt_steals / hgather.settings.hunt_stealt) * 100;
    end

    imgui.PushStyleVar(STYLE_VAR_ITEM_SPACING, { 1, 1 });

    local lines = {
        'Mobs Hunted: ' .. hgather.settings.hunt_kills,
        'Items Obtained: ' .. hgather.settings.hunt_items,
        'Items Stolen: ' .. hgather.settings.hunt_steals .. ' (' .. hgather.settings.hunt_stealt .. ' attempts / ' .. string.format('%.2f', steal_acc) .. '%)',
        'Mugged & Dropped Gil: ' .. format_int(hgather.settings.hunt_rawgil) .. ' gil',
        'Mob Output: ' .. string.format('%.2f', accuracy) .. '%',
    };
    if (hgather.settings.moon_display[1]) then
        table.insert(lines, 'Moon: ' .. tostring(moon_table.MoonPhase) .. ' (' .. tostring(moon_table.MoonPhasePercent) .. '%)');
    end
    imgui.TextUnformatted(table.concat(lines, '\n'));

    if (hgather.settings.weather_display[1]) then
        local weather = get_weather();
        imgui.TextUnformatted('Weather: ');
        imgui.SameLine();
        imgui.TextColored(data.WeatherColors[weather] or data.ImGuiColors.LIGHT, tostring(weather));
    end

    imgui.PopStyleVar();

    render_rewards_and_gil(hgather.settings.hunt_rewards, hgather.hunting, 'hunt_gph', hgather.settings.hunt_rawgil, 0, nil);
end

--[[
* Formats a plain-text session report for chat log output.
--]]
local function format_report(activity_arg)
    local activity = normalize_activity(activity_arg) or normalize_activity(hgather.imgui_window) or 'digg';
    local moon_table = get_moon();
    local moon_phase = moon_table.MoonPhase;
    local moon_percent = moon_table.MoonPhasePercent;
    local weather = get_weather();
    local divider = '~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~';

    if (activity == 'digg') then
        local est = compute_dig_estimates(moon_percent);
        local accuracy = (hgather.settings.dig_tries ~= 0) and ((hgather.settings.dig_items / hgather.settings.dig_tries) * 100) or 0;
        local greens_total = count_inventory_item(data.ToolIds.GYSAHL_GREENS);
        local greens_cost = hgather.settings.dig_tries * hgather.settings.digging.gysahl_cost[1];
        local rewards_text, total_worth = get_sorted_rewards(hgather.settings.dig_rewards);
        local subtract = hgather.settings.digging.gysahl_subtract[1];
        if (subtract) then
            total_worth = total_worth - greens_cost;
        end
        local gph = update_gph(hgather.digging, 'dig_gph', total_worth);

        local lines = {
            '~~~~~~ HGather Digging Session ~~~~~~',
            'Attempted Digs: ' .. hgather.settings.dig_tries .. ' (' .. string.format('%.2f', hgather.digging.dig_per_minute) .. ' dpm)',
            'Greens Cost: ' .. format_int(greens_cost),
            'Greens Remaining: ' .. format_int(greens_total) .. ' (' .. math.floor(greens_total * est.rate_factor) .. ' est items)',
            'Items Dug: ' .. hgather.settings.dig_items .. ' (' .. (est.item_cap - hgather.settings.dig_items) .. ' to fatigue)',
        };
        if (hgather.settings.lastitem_display[1]) then
            table.insert(lines, 'Last Item: ' .. (hgather.digging.zone_empty[1] and 'ZONE EMPTY' or hgather.last_item));
        end
        table.insert(lines, 'Dig Accuracy: ' .. string.format('%.1f', accuracy) .. '% act -- ' .. string.format('%.1f', est.acc_estimate) .. '% est');
        if (hgather.settings.moon_display[1]) then
            table.insert(lines, 'Moon: ' .. tostring(moon_phase) .. ' (' .. tostring(moon_percent) .. '%)');
        end
        if (hgather.settings.weather_display[1]) then
            table.insert(lines, 'Weather: ' .. tostring(weather));
        end
        if (hgather.settings.digging.ore_display[1]) then
            local _, ore_text = is_ore_possible(moon_phase, moon_percent, weather);
            table.insert(lines, 'Ore Possible?: ' .. ore_text);
        end
        if (hgather.settings.digging.skillup_display[1]) then
            table.insert(lines, 'Dig Skill: ' .. string.format('%.1f', est.dig_skill) .. ' (' .. string.format('%.1f', hgather.digging.dig_skillup) .. '+)');
        end
        table.insert(lines, divider);
        if (rewards_text ~= '') then
            table.insert(lines, rewards_text);
        end
        table.insert(lines, divider);
        local label = subtract and 'Gil Made (minus greens): ' or 'Gil Made: ';
        table.insert(lines, label .. format_int(total_worth) .. 'g (' .. format_int(gph) .. ' gph)');
        return table.concat(lines, '\n');
    end

    local helm = HELM_TABS[activity];
    if (helm ~= nil) then
        local tries = hgather.settings[helm.prefix .. '_tries'];
        local items = hgather.settings[helm.prefix .. '_items'];
        local breaks = hgather.settings[helm.prefix .. '_break'];
        local tool_cfg = hgather.settings[helm.settings_group];
        local tool_cost = breaks * tool_cfg[helm.cost_key][1];
        local accuracy = (tries ~= 0) and ((items / tries) * 100) or 0;
        local rewards_text, total_worth = get_sorted_rewards(hgather.settings[helm.prefix .. '_rewards']);
        local subtract = tool_cfg[helm.subtract_key][1];
        if (subtract) then
            total_worth = total_worth - tool_cost;
        end
        local gph = update_gph(hgather[helm.state_group], helm.gph_key, total_worth);

        local lines = {
            '~~~~~~ HGather ' .. helm.title .. ' Session ~~~~~~',
            helm.tool_name .. ' Swings: ' .. tries,
            helm.tool_name .. ' Cost: ' .. format_int(tool_cost) .. ' (' .. format_int(breaks) .. ' breaks)',
            helm.items_label .. ': ' .. items,
            'Swing Accuracy: ' .. string.format('%.2f', accuracy) .. '%',
            divider,
        };
        if (rewards_text ~= '') then
            table.insert(lines, rewards_text);
        end
        table.insert(lines, divider);
        local label = subtract and ('Gil Made (minus ' .. helm.tool_plural .. '): ') or 'Gil Made: ';
        table.insert(lines, label .. format_int(total_worth) .. 'g (' .. format_int(gph) .. ' gph)');
        return table.concat(lines, '\n');
    end

    if (activity == 'fish') then
        local accuracy = (hgather.settings.fish_tries ~= 0) and ((hgather.settings.fish_items / hgather.settings.fish_tries) * 100) or 0;
        local rewards_text, total_worth = get_sorted_rewards(hgather.settings.fish_rewards);
        local gph = update_gph(hgather.fishing, 'fish_gph', total_worth);
        local lines = {
            '~~~~~~ HGather Fishing Session ~~~~~~',
            'Lines Cast: ' .. hgather.settings.fish_tries,
            'Items Caught: ' .. hgather.settings.fish_items,
            'Monsters Caught: ' .. hgather.settings.fish_monst,
            'Fishing Accuracy: ' .. string.format('%.2f', accuracy) .. '%',
            divider,
        };
        if (rewards_text ~= '') then
            table.insert(lines, rewards_text);
        end
        table.insert(lines, divider);
        table.insert(lines, 'Gil Made: ' .. format_int(total_worth) .. 'g (' .. format_int(gph) .. ' gph)');
        return table.concat(lines, '\n');
    end

    if (activity == 'hunt') then
        local accuracy = (hgather.settings.hunt_kills ~= 0) and ((hgather.settings.hunt_items / hgather.settings.hunt_kills) * 100) or 0;
        local steal_acc = (hgather.settings.hunt_stealt > 0) and ((hgather.settings.hunt_steals / hgather.settings.hunt_stealt) * 100) or 0;
        local rewards_text, total_worth = get_sorted_rewards(hgather.settings.hunt_rewards);
        total_worth = total_worth + hgather.settings.hunt_rawgil;
        local gph = update_gph(hgather.hunting, 'hunt_gph', total_worth);
        local lines = {
            '~~~~~~ HGather Hunting Session ~~~~~~',
            'Mobs Hunted: ' .. hgather.settings.hunt_kills,
            'Items Obtained: ' .. hgather.settings.hunt_items,
            'Items Stolen: ' .. hgather.settings.hunt_steals .. ' (' .. hgather.settings.hunt_stealt .. ' attempts / ' .. string.format('%.2f', steal_acc) .. '%)',
            'Mugged & Dropped Gil: ' .. format_int(hgather.settings.hunt_rawgil) .. ' gil',
            'Mob Output: ' .. string.format('%.2f', accuracy) .. '%',
            divider,
        };
        if (rewards_text ~= '') then
            table.insert(lines, rewards_text);
        end
        table.insert(lines, divider);
        table.insert(lines, 'Gil Made: ' .. format_int(total_worth) .. 'g (' .. format_int(gph) .. ' gph)');
        return table.concat(lines, '\n');
    end

    return '';
end

----------------------------------------------------------------------------------------------------
-- Settings Editor UI
----------------------------------------------------------------------------------------------------

local function render_general_config()
    imgui.TextUnformatted('General Settings');
    imgui.BeginChild('settings_general', { 0, 310 }, CHILD_BORDER_FLAGS);
        if (imgui.Checkbox('Visible', hgather.settings.visible)) then
            -- Reset last_attempt so the window stays visible until the next timeout
            hgather.last_attempt = 0;
        end
        show_help('Toggles if HGather is visible or not.');
        if (imgui.Checkbox('Always Visible', hgather.settings.always_visible)) then
            if (hgather.settings.always_visible[1]) then
                hgather.settings.visible[1] = true;
            end
        end
        show_help('Keeps the HGather display open indefinitely (disables display timeout).');
        imgui.SliderFloat('Opacity', hgather.settings.opacity, 0.125, 1.0, '%.3f');
        show_help('The opacity of the HGather window.');
        imgui.SliderFloat('Font Scale', hgather.settings.font_scale, 0.1, 2.0, '%.3f');
        show_help('The scaling of the font size.');
        imgui.InputInt('Display Timeout', hgather.settings.display_timeout);
        show_help('Seconds to keep the display open after the last attempt (0 disables timeout).');

        local pos = { hgather.settings.x[1], hgather.settings.y[1] };
        if (imgui.InputInt2('Position', pos)) then
            hgather.settings.x[1] = pos[1];
            hgather.settings.y[1] = pos[2];
            hgather.pos_dirty = true;
        end
        show_help('The position of HGather on screen (you can also drag the window directly).');

        imgui.Checkbox('Moon Display', hgather.settings.moon_display);
        show_help('Toggles if moon phase / percent is shown.');
        imgui.Checkbox('Weather Display', hgather.settings.weather_display);
        show_help('Toggles if current zone weather is shown.');
        imgui.Checkbox('Hunting Display', hgather.settings.hunt_display);
        show_help('Toggles if Hunt mode tab is shown.');
        imgui.Checkbox('Fishing Display', hgather.settings.fish_display);
        show_help('Toggles if Fish mode tab is shown.');
        imgui.Checkbox('Last Item Display', hgather.settings.lastitem_display);
        show_help('Toggles if last item gathered is displayed.');
        imgui.Checkbox('Reset Rewards On Load', hgather.settings.reset_on_load);
        show_help('Toggles whether session rewards are reset each time the addon loads.');
    imgui.EndChild();

    imgui.TextUnformatted('Chocobo Digging Display Settings');
    imgui.BeginChild('dig_general', { 0, 115 }, CHILD_BORDER_FLAGS);
        imgui.InputFloat('Digging Skill', hgather.settings.digging.dig_skill, 0.1, 0.1, '%.1f');
        show_help('Current digging skill level.');
        imgui.Checkbox('Digging Skillups', hgather.settings.digging.skillup_display);
        show_help('Toggles if digging skill and skillups are shown.');
        imgui.Checkbox('Show if digging ore is possible?', hgather.settings.digging.ore_display);
        show_help('Toggles if ore eligibility (moon + weather) is shown.');
        imgui.Checkbox('Subtract Greens', hgather.settings.digging.gysahl_subtract);
        show_help('Toggles if gysahl greens are automatically subtracted from gil earned.');
    imgui.EndChild();

    imgui.TextUnformatted('Tool Loss Display Settings');
    imgui.BeginChild('tool_general', { 0, 95 }, CHILD_BORDER_FLAGS);
        imgui.Checkbox('Subtract Hatchets', hgather.settings.logging.hatchet_subtract);
        show_help('Toggles if hatchet breaks are automatically subtracted from gil earned.');
        imgui.Checkbox('Subtract Pickaxes', hgather.settings.mining.pickaxe_subtract);
        show_help('Toggles if pickaxe breaks are automatically subtracted from gil earned.');
        imgui.Checkbox('Subtract Sickles', hgather.settings.harvest.sickle_subtract);
        show_help('Toggles if sickle breaks are automatically subtracted from gil earned.');
    imgui.EndChild();
end

local function render_items_config()
    imgui.TextUnformatted('Item Settings');
    imgui.BeginChild('settings_items', { 0, 520 }, CHILD_BORDER_FLAGS);
        imgui.InputInt('Gysahl Cost', hgather.settings.digging.gysahl_cost);
        show_help('Cost of a single gysahl green.');
        imgui.InputInt('Pickaxe Cost', hgather.settings.mining.pickaxe_cost);
        show_help('Cost of a single pickaxe.');
        imgui.InputInt('Sickle Cost', hgather.settings.harvest.sickle_cost);
        show_help('Cost of a single sickle.');
        imgui.InputInt('Hatchet Cost', hgather.settings.logging.hatchet_cost);
        show_help('Cost of a single hatchet.');

        imgui.Separator();

        local temp_strings = T{ table.concat(hgather.settings.item_index, '\n') };
        if (imgui.InputTextMultiline('\nItem Prices', temp_strings, ITEM_PRICES_BUF_SIZE, { 0, 400 })) then
            hgather.settings.item_index = split(temp_strings[1], '\n');
            table.sort(hgather.settings.item_index);
            update_pricing();
        end
        show_help('One item per line in "item name:price" format (colons inside item names are supported).');
    imgui.EndChild();
end

local function render_editor()
    if (not hgather.editor.is_open[1]) then
        return;
    end

    imgui.SetNextWindowSize({ 500, 680 }, ImGuiCond_FirstUseEver);
    imgui.SetNextWindowSizeConstraints({ 500, 650 }, { FLT_MAX, FLT_MAX });
    if (imgui.Begin('HGather##Config', hgather.editor.is_open)) then
        if (imgui.Button('Save Settings')) then
            update_pricing();
            settings.save();
            print(chat.header(addon.name):append(chat.message('Settings saved.')));
        end
        imgui.SameLine();
        if (imgui.Button('Reload Settings')) then
            settings.reload();
            print(chat.header(addon.name):append(chat.message('Settings reloaded.')));
        end
        imgui.SameLine();
        if (imgui.Button('Reset Settings')) then
            settings.reset();
            print(chat.header(addon.name):append(chat.message('Settings reset to defaults.')));
        end
        if (imgui.Button('Update Pricing')) then
            update_pricing();
            print(chat.header(addon.name):append(chat.message('Pricing updated.')));
        end
        imgui.SameLine();
        if (imgui.Button('Clear Session')) then
            clear_rewards('all');
            print(chat.header(addon.name):append(chat.message('Cleared hgather rewards.')));
        end

        imgui.Separator();

        if (imgui.BeginTabBar('##hgather_tabbar', TAB_BAR_FLAGS)) then
            if (imgui.BeginTabItem('General')) then
                render_general_config();
                imgui.EndTabItem();
            end
            if (imgui.BeginTabItem('Items')) then
                render_items_config();
                imgui.EndTabItem();
            end
            imgui.EndTabBar();
        end
    end
    imgui.End();
end

----------------------------------------------------------------------------------------------------
-- Help & Settings Callbacks
----------------------------------------------------------------------------------------------------

local function print_help(isError)
    if (isError) then
        print(chat.header(addon.name):append(chat.error('Invalid command syntax for command: ')):append(chat.success('/' .. addon.name)));
    else
        print(chat.header(addon.name):append(chat.message('Available commands:')));
    end

    local cmds = T{
        { '/hgather', 'Toggles the HGather editor.' },
        { '/hgather edit', 'Toggles the HGather editor.' },
        { '/hgather save', 'Updates pricing and saves the current settings to disk.' },
        { '/hgather reload', 'Reloads the current settings from disk.' },
        { '/hgather update', 'Updates item pricing from the current settings.' },
        { '/hgather report [type]', 'Reports the current (or specified) session to the chat window.' },
        { '/hgather clear [type]', 'Clears session stats (all | digg | harv | exca | logg | mine | hunt | fish).' },
        { '/hgather show', 'Shows the HGather display window.' },
        { '/hgather hide', 'Hides the HGather display window.' },
    };

    cmds:ieach(function (v)
        print(chat.header(addon.name):append(chat.error('Usage: ')):append(chat.message(v[1]):append(' - ')):append(chat.color1(6, v[2])));
    end);
end

settings.register('settings', 'settings_update', function (s)
    if (s ~= nil) then
        hgather.settings = s;
    end

    sanitize_settings();
    hgather.pos_dirty = true;
    settings.save();
    update_pricing();
end);

----------------------------------------------------------------------------------------------------
-- Ashita Events
----------------------------------------------------------------------------------------------------

ashita.events.register('load', 'load_cb', function ()
    init_memory_pointers();
    sanitize_settings();
    update_pricing();
    if (hgather.settings.reset_on_load[1]) then
        print(chat.header(addon.name):append(chat.message('Reset rewards on reload.')));
        clear_rewards('all');
    end
end);

ashita.events.register('unload', 'unload_cb', function ()
    settings.save();
end);

ashita.events.register('command', 'command_cb', function (e)
    local args = e.command:args();
    if (#args == 0 or not args[1]:any('/hgather')) then
        return;
    end

    e.blocked = true;

    -- /hgather or /hgather edit
    if (#args == 1 or args[2]:any('edit', 'editor')) then
        hgather.editor.is_open[1] = not hgather.editor.is_open[1];
        return;
    end

    -- /hgather help
    if (args[2]:any('help')) then
        print_help(false);
        return;
    end

    -- /hgather save
    if (args[2]:any('save')) then
        update_pricing();
        settings.save();
        print(chat.header(addon.name):append(chat.message('Settings saved.')));
        return;
    end

    -- /hgather reload
    if (args[2]:any('reload')) then
        settings.reload();
        print(chat.header(addon.name):append(chat.message('Settings reloaded.')));
        return;
    end

    -- /hgather update
    if (args[2]:any('update')) then
        update_pricing();
        print(chat.header(addon.name):append(chat.message('Pricing updated.')));
        return;
    end

    -- /hgather report [type]
    if (args[2]:any('report')) then
        local report_text = format_report(args[3]);
        if (report_text ~= '') then
            print(report_text);
        end
        return;
    end

    -- /hgather clear [type]
    if (args[2]:any('clear')) then
        if (args[3] ~= nil and normalize_activity(args[3]) == nil) then
            print_help(true);
            return;
        end
        clear_rewards(args[3]);
        print(chat.header(addon.name):append(chat.message('Cleared hgather rewards.')));
        return;
    end

    -- /hgather show
    if (args[2]:any('show', 'open')) then
        hgather.last_attempt = 0;
        hgather.settings.visible[1] = true;
        return;
    end

    -- /hgather hide
    if (args[2]:any('hide', 'close')) then
        hgather.settings.visible[1] = false;
        return;
    end

    print_help(true);
end);

ashita.events.register('packet_in', 'packet_in_cb', function (e)
    -- Reset zone fatigue notification on zone change
    if (e.id == 0x00B) then
        hgather.digging.zone_empty[1] = false;
    end
end);

local HELM_TARGET_MAP = {
    ['Mining Point']     = 'mining',
    ['Excavation Point'] = 'excavate',
    ['Harvesting Poin']  = 'harvest',
    ['Harvesting Point'] = 'harvest',
    ['Logging Point']    = 'logging',
};

local HELM_FALLBACK_WINDOWS = {
    mining   = true,
    excavate = true,
    harvest  = true,
    logging  = true,
};

ashita.events.register('packet_out', 'packet_out_cb', function (e)
    local now_ms = ashita.time.clock()['ms'];
    local last_attempt_secs = (now_ms - hgather.last_attempt) / 1000.0;

    -- Outgoing Action packet (0x01A): ActionID at 0-indexed offset 0x0A (1-indexed 0x0B)
    -- 0x0011 = Chocobo Dig
    if (e.id == 0x01A and (hgather.last_attempt == 0 or last_attempt_secs > 2) and #e.data_modified >= 0x0C) then
        local action_id = struct.unpack('H', e.data_modified, 0x0A + 1);
        if (action_id == 0x0011) then
            hgather.attempt_type = 'digging';
            hgather.last_attempt = now_ms;
            hgather.last_dig_time = now_ms;
            if (hgather.settings.first_attempt == 0) then
                hgather.settings.first_attempt = now_ms;
            end
        end
    -- Outgoing Item Transfer / NPC Trade packet (0x036): ActIndex at 0-indexed offset 0x3A (1-indexed 0x3B)
    elseif (e.id == 0x036 and (hgather.last_attempt == 0 or last_attempt_secs > 1)) then
        local entity_mgr = AshitaCore:GetMemoryManager():GetEntity();
        local target_name = nil;

        -- Prefer target index directly from packet so <stnpc> / <lastst> macros always resolve accurately
        if (entity_mgr ~= nil and #e.data_modified >= 0x3C) then
            local pkt_target_idx = struct.unpack('H', e.data_modified, 0x3A + 1);
            if (pkt_target_idx ~= nil and pkt_target_idx > 0) then
                target_name = entity_mgr:GetName(pkt_target_idx);
            end
        end

        -- Fallback to current player target
        if (target_name == nil or target_name == '') then
            local target_mgr = AshitaCore:GetMemoryManager():GetTarget();
            if (target_mgr ~= nil and entity_mgr ~= nil) then
                local cur_idx = target_mgr:GetTargetIndex(0);
                if (cur_idx ~= nil and cur_idx > 0) then
                    target_name = entity_mgr:GetName(cur_idx);
                end
            end
        end

        local detected_type = (target_name ~= nil) and HELM_TARGET_MAP[target_name] or nil;
        if (detected_type == nil and HELM_FALLBACK_WINDOWS[hgather.imgui_window]) then
            detected_type = hgather.imgui_window;
        end

        if (detected_type ~= nil) then
            hgather.attempt_type = detected_type;
            hgather.last_attempt = now_ms;
            if (hgather.settings.first_attempt == 0) then
                hgather.settings.first_attempt = now_ms;
            end
        end
    end
end);

----------------------------------------------------------------------------------------------------
-- Chat Log Parsing (Digging, HELM, Hunting, Fishing)
----------------------------------------------------------------------------------------------------

ashita.events.register('text_in', 'text_in_cb', function (e)
    local now_ms = ashita.time.clock()['ms'];
    local last_attempt_secs = (now_ms - hgather.last_attempt) / 1000.0;
    local last_dig_secs = (now_ms - hgather.last_dig_time) / 1000.0;

    local message = string.strip_colors(string.lower(e.message));

    -- Digging skillup can arrive right after the dig result clears attempt_type
    if (hgather.last_dig_time > 0 and last_dig_secs < 20) then
        local dig_skill_up, dig_skill = string.match(message, 'skill increases by ([%d%.]+).-raising it to ([%d%.]+)');
        if (dig_skill_up ~= nil) then
            local up_val = tonumber(dig_skill_up);
            local skill_val = tonumber(dig_skill);
            if (up_val ~= nil) then
                hgather.digging.dig_skillup = hgather.digging.dig_skillup + up_val;
            end
            if (skill_val ~= nil) then
                hgather.settings.digging.dig_skill[1] = skill_val;
            end
        end
    end

    if (hgather.attempt_type == 'digging' and last_attempt_secs < 60) then
        local dig_success = string.match(message, 'obtained: (.-)%.');
        local dig_unable = string.contains(message, 'you dig and you dig');
        local zone_empty = string.contains(message, 'the zone has nothing left to dig up');

        if (zone_empty) then
            hgather.digging.zone_empty[1] = true;
        end

        if (dig_success or dig_unable) then
            calculate_dpm(hgather.last_attempt);
            handle_dig(dig_success);
            hgather.attempt_type = '';
        end
    elseif (hgather.attempt_type == 'mining' and last_attempt_secs < 60) then
        local mine_success = string.match(message, 'dig up an? ([^,!%.]+)');
        local mine_break = string.contains(message, 'our pickaxe breaks');
        local mine_unable = string.contains(message, 'unable to mine anything');

        if (mine_success or mine_break or mine_unable) then
            handle_helm('mine', mine_success, mine_break);
            hgather.attempt_type = '';
        end
    elseif (hgather.attempt_type == 'excavate' and last_attempt_secs < 60) then
        local exca_success = string.match(message, 'dig up an? ([^,!%.]+)');
        local exca_break = string.contains(message, 'our pickaxe breaks');
        local exca_unable = string.contains(message, 'unable to mine anything');

        if (exca_success or exca_break or exca_unable) then
            handle_helm('exca', exca_success, exca_break);
            hgather.attempt_type = '';
        end
    elseif (hgather.attempt_type == 'logging' and last_attempt_secs < 60) then
        local logg_success = string.match(message, 'cut off an? ([^,!%.]+)');
        local logg_break = string.contains(message, 'our hatchet breaks');
        local logg_unable = string.contains(message, 'unable to log anything');

        if (logg_success or logg_break or logg_unable) then
            handle_helm('logg', logg_success, logg_break);
            hgather.attempt_type = '';
        end
    elseif (hgather.attempt_type == 'harvest' and last_attempt_secs < 60) then
        local harv_success = string.match(message, 'harvest an? ([^,!%.]+)');
        local harv_break = string.contains(message, 'our sickle breaks');
        local harv_unable = string.contains(message, 'unable to harvest anything');

        if (harv_success or harv_break or harv_unable) then
            handle_helm('harv', harv_success, harv_break);
            hgather.attempt_type = '';
        end
    elseif (hgather.imgui_window == 'hunting') then
        local player = get_player_name();
        if (player == '') then
            return;
        end
        local pname = escape_pattern(player:lower());

        local hstealt    = string.match(message, pname .. ' uses steal%.');
        local hsteals    = string.match(message, pname .. ' steals an? ([^,!%.]+) from ');
        local hmug       = string.match(message, pname .. ' mugs ([0-9,]+) gil from ');
        -- simplelog handling
        local hstealtsmp = string.match(message, '%[' .. pname .. '%] steal ');
        local hstealssmp = string.match(message, '%[' .. pname .. '%] steal .* %(([^,!]+)%)');
        local hmugsmp    = string.match(message, '%[' .. pname .. '%] ([0-9,]+) gil mug');

        local hitem      = string.match(message, pname .. ' obtains an? ([^,!%.]+)%.');
        local hkill      = string.match(message, pname .. ' defeats the ');
        local hgil       = string.match(message, pname .. ' obtains ([0-9,]+) gil%.');
        local hchest     = string.match(message, 'obtained ([0-9,]+) gil%.');

        local matched = hkill or hstealt or hstealtsmp or hitem or hsteals or hstealssmp or hgil or hchest or hmugsmp or hmug;
        if (not matched) then
            return;
        end

        if (hgather.settings.first_attempt == 0) then
            hgather.settings.first_attempt = now_ms;
        end
        hgather.last_attempt = now_ms;

        if (hkill) then
            hgather.settings.hunt_kills = hgather.settings.hunt_kills + 1;
        elseif (hstealt or hstealtsmp) then
            hgather.settings.hunt_stealt = hgather.settings.hunt_stealt + 1;
        end

        if (hitem) then
            handle_hunt(hitem);
        elseif (hsteals) then
            hgather.settings.hunt_steals = hgather.settings.hunt_steals + 1;
            handle_hunt(hsteals);
        elseif (hstealssmp) then
            hgather.settings.hunt_steals = hgather.settings.hunt_steals + 1;
            handle_hunt(hstealssmp);
        elseif (hgil) then
            hgather.settings.hunt_rawgil = hgather.settings.hunt_rawgil + (tonumber((hgil:gsub(',', ''))) or 0);
        elseif (hchest) then
            hgather.settings.hunt_rawgil = hgather.settings.hunt_rawgil + (tonumber((hchest:gsub(',', ''))) or 0);
        elseif (hmugsmp) then
            hgather.settings.hunt_rawgil = hgather.settings.hunt_rawgil + (tonumber((hmugsmp:gsub(',', ''))) or 0);
        elseif (hmug) then
            hgather.settings.hunt_rawgil = hgather.settings.hunt_rawgil + (tonumber((hmug:gsub(',', ''))) or 0);
        end
    elseif (hgather.imgui_window == 'fishing') then
        local player = get_player_name();
        if (player == '') then
            return;
        end
        local pname = escape_pattern(player:lower());

        local fishgu            = string.contains(message, 'you give up');
        local fishnothing       = string.contains(message, "you didn't catch anything");
        local fishhook          = string.contains(message, 'something caught the hook');
        local fishmhook         = string.contains(message, 'something clamps onto your line ferociously!');
        local fishlost          = string.contains(message, 'you lost your catch');
        local fishmonst         = string.match(message, '^' .. pname .. ' caught a monster!$');
        local fishnum, fishxcatch = string.match(message, '^' .. pname .. ' caught ([0-9]+) ([^!]+)!$');
        local fishcatch         = (not fishmonst) and string.match(message, '^' .. pname .. ' caught an? ([^!]+)!$') or nil;

        local matched = fishgu or fishnothing or fishhook or fishmhook or fishlost or fishcatch or fishmonst or fishxcatch;
        if (not matched) then
            return;
        end

        hgather.last_attempt = now_ms;
        if (hgather.settings.first_attempt == 0) then
            hgather.settings.first_attempt = now_ms;
        end

        if (fishgu or fishnothing or fishlost or fishcatch or fishmonst or fishxcatch) then
            hgather.settings.fish_tries = hgather.settings.fish_tries + 1;
        end
        if (fishmonst) then
            hgather.settings.fish_monst = hgather.settings.fish_monst + 1;
        elseif (fishnum and fishxcatch) then
            local qty = tonumber(fishnum) or 0;
            for _ = 1, qty do
                handle_fish(fishxcatch);
            end
        elseif (fishcatch) then
            handle_fish(fishcatch);
        end
    end
end);

----------------------------------------------------------------------------------------------------
-- Direct3D Render Event
----------------------------------------------------------------------------------------------------

ashita.events.register('d3d_present', 'present_cb', function ()
    local last_attempt_secs = (ashita.time.clock()['ms'] - hgather.last_attempt) / 1000.0;
    render_editor();

    local timeout = hgather.settings.display_timeout[1];
    if (not hgather.settings.always_visible[1] and timeout > 0 and hgather.last_attempt ~= 0 and last_attempt_secs > timeout) then
        hgather.settings.visible[1] = false;
    end

    if (not hgather.settings.visible[1]) then
        return;
    end

    if (not AshitaCore:GetFontManager():GetVisible()) then
        return;
    end

    local pos_cond = hgather.pos_dirty and ImGuiCond_Always or ImGuiCond_FirstUseEver;
    imgui.SetNextWindowPos({ hgather.settings.x[1], hgather.settings.y[1] }, pos_cond);
    hgather.pos_dirty = false;

    imgui.SetNextWindowBgAlpha(hgather.settings.opacity[1]);
    imgui.SetNextWindowSize({ -1, -1 }, ImGuiCond_Always);

    local window_flags = bit.bor(
        ImGuiWindowFlags_NoDecoration,
        ImGuiWindowFlags_AlwaysAutoResize,
        ImGuiWindowFlags_NoFocusOnAppearing,
        ImGuiWindowFlags_NoNav
    );

    if (imgui.Begin('HGather##Display', hgather.settings.visible, window_flags)) then
        -- Sync position back to settings when the user drags the window
        if (imgui.GetWindowPos ~= nil) then
            local wx, wy = imgui.GetWindowPos();
            if (wx ~= nil and wy ~= nil) then
                hgather.settings.x[1] = math.floor(wx);
                hgather.settings.y[1] = math.floor(wy);
            end
        end

        local font_pushed = push_font_scale(hgather.settings.font_scale[1]);

        if (imgui.BeginTabBar('##hgather_helmtabbar', TAB_BAR_FLAGS)) then
            if (imgui.BeginTabItem('Digg')) then
                hgather.imgui_window = 'digging';
                render_dig_tab();
                imgui.EndTabItem();
            end
            if (imgui.BeginTabItem('Harv')) then
                hgather.imgui_window = 'harvest';
                render_helm_tab(HELM_TABS.harv);
                imgui.EndTabItem();
            end
            if (imgui.BeginTabItem('Exca')) then
                hgather.imgui_window = 'excavate';
                render_helm_tab(HELM_TABS.exca);
                imgui.EndTabItem();
            end
            if (imgui.BeginTabItem('Logg')) then
                hgather.imgui_window = 'logging';
                render_helm_tab(HELM_TABS.logg);
                imgui.EndTabItem();
            end
            if (imgui.BeginTabItem('Mine')) then
                hgather.imgui_window = 'mining';
                render_helm_tab(HELM_TABS.mine);
                imgui.EndTabItem();
            end
            if (hgather.settings.hunt_display[1] and imgui.BeginTabItem('Hunt')) then
                hgather.imgui_window = 'hunting';
                render_hunt_tab();
                imgui.EndTabItem();
            end
            if (hgather.settings.fish_display[1] and imgui.BeginTabItem('Fish')) then
                hgather.imgui_window = 'fishing';
                render_fish_tab();
                imgui.EndTabItem();
            end
            imgui.EndTabBar();
        end

        pop_font_scale(font_pushed);
    end
    imgui.End();
end);
