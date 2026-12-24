local lamps = require("generated.latch-lamps")

local NAME = "latch-combinator"
local FRAME = "latch_combinator_frame"
local OPERAND = "latch_combinator_operand"           -- the "signal or constant" picker
local SLOT = "decider_combinator_signal_select_button"
local SLOT_TRUE = "decider_combinator_fulfilled_signal_select_button"
local PICKED = "train_schedule_partially_fullfilled_condition_frame"   -- a row picked up to move
local COMPARATORS = { ">", "<", "=", "≥", "≤", "≠" }
local WILDCARDS = { ["signal-each"] = true, ["signal-anything"] = true, ["signal-everything"] = true }
local CANUS_HANDOFF = "canus-latch-handoff"           -- see adopt_canus_latches
local VERSION = 2                                    -- hidden parts layout; older latches are rebuilt in init

-- Hidden parts. The trigger and reset deciders hold the player's conditions and output SET / RESET; the core is
-- the memory (SET = 1 on its private green loop while latched); the lamps read it. The two output deciders hold the
-- player's outputs and else outputs, always on, reading the latch's inputs; each gate passes its decider's
-- output through multiplied by 1 or 0: by the core's SET for the outputs, by the reset lamp's SET for the else.
local HIDDEN = {
    trigger = "latch-combinator-trigger-combinator",
    reset = "latch-combinator-reset-combinator",
    core = "latch-combinator-core-combinator",
    outputs = "latch-combinator-outputs-combinator",
    else_outputs = "latch-combinator-outputs-combinator",
    gate = "latch-combinator-output-combinator",
    else_gate = "latch-combinator-output-combinator",
    trigger_lamp = "latch-combinator-trigger-lamp",
    reset_lamp = "latch-combinator-reset-lamp",
}
local OLD_PARTS = { "trigger", "reset", "core", "out", "outputs", "else_outputs", "gate", "else_gate",
                    "trigger_lamp", "reset_lamp" }

local W = defines.wire_connector_id
local SCRIPT = defines.wire_origin.script

local SET = { type = "virtual", name = "latch-combinator-set" }
local RESET = { type = "virtual", name = "latch-combinator-reset" }
local EACH = { type = "virtual", name = "signal-each" }
local RED = { red = true, green = false }
local GREEN = { red = false, green = true }

local function both()
    return { red = true, green = true }
end

-- conditions ---------------------------------------------------------------

local function new_condition(compare_type)
    return { comparator = "<", constant = 0, compare_type = compare_type or "or",
             first_signal_networks = both(), second_signal_networks = both() }
end

local function as_conditions(v)            -- blueprints tagged when trigger / reset held one condition
    if v.comparator and not v[1] then
        if not v.signal then return {} end
        return { { first_signal = v.signal, comparator = v.comparator, constant = v.constant or 0, compare_type = "or",
                   first_signal_networks = v.networks or both(), second_signal_networks = both() } }
    end
    return v
end

local function write_conditions(decider, conditions, internal)
    conditions = as_conditions(conditions)
    local any = false
    for _, c in ipairs(conditions) do
        if c.first_signal then any = true end
    end
    decider.get_or_create_control_behavior().parameters = {
        conditions = conditions,
        -- rows with no signal yet never output anything
        outputs = any and { { signal = internal, copy_count_from_input = false, constant = 1 } } or {},
    }
end

local function read_conditions(decider)
    local out = {}
    for i, c in ipairs(decider.get_control_behavior().parameters.conditions) do
        out[i] = {
            first_signal = c.first_signal,
            second_signal = c.second_signal,
            constant = (not c.second_signal) and (c.constant or 0) or nil,
            comparator = c.comparator or "<",
            compare_type = c.compare_type or "or",
            first_signal_networks = c.first_signal_networks or both(),
            second_signal_networks = c.second_signal_networks or both(),
        }
    end
    return out
end

-- outputs ------------------------------------------------------------------

local function new_output()
    return { copy_count_from_input = true, constant = 1, networks = both() }
end

local function write_outputs(decider, outputs)
    local list = {}
    for i, o in ipairs(outputs) do
        list[i] = { signal = o.signal, copy_count_from_input = o.copy_count_from_input == true,
                    constant = (not o.copy_count_from_input) and (o.constant or 1) or nil, networks = o.networks or both() }
    end
    decider.get_or_create_control_behavior().parameters = {
        -- always true: SET is never on the player's networks
        conditions = { { first_signal = SET, constant = 0, comparator = "=", first_signal_networks = both() } },
        outputs = list,
    }
end

local function read_outputs(decider)
    local out = {}
    for i, o in ipairs(decider.get_control_behavior().parameters.outputs) do
        out[i] = { signal = o.signal, copy_count_from_input = o.copy_count_from_input == true,
                   constant = o.constant or 1, networks = o.networks or both() }
    end
    return out
end

-- sections -----------------------------------------------------------------

-- a latch's settings in blueprint / ghost tags; blueprints made while latches were part of Canus use the old key
local function tagged(tags)
    return tags and (tags.latch_combinator or tags.canus_latch)
end

-- a ghost has no hidden parts: its settings live in its tags, in the same shape blueprints carry them, and on_built
-- restores them once it's built
local function ghost_settings(ghost)
    local s = tagged(ghost.tags)
    if not s then
        return { set = { new_condition() }, reset = { new_condition() }, outputs = { new_output() }, ["else"] = {} }
    end
    if s.output and not s.outputs then           -- tagged before outputs became lists
        s.outputs = s.output.signal and { { signal = s.output.signal, copy_count_from_input = false,
                                            constant = s.output.value or 1, networks = both() } } or {}
        s.output = nil
    end
    s.set = as_conditions(s.set or {})
    s.reset = as_conditions(s.reset or {})
    s.outputs = s.outputs or {}
    s["else"] = s["else"] or {}
    return s
end

local function read(latch, section)
    if latch.ghost then return ghost_settings(latch.entity)[section]
    elseif section == "set" then return read_conditions(latch.trigger)
    elseif section == "reset" then return read_conditions(latch.reset)
    elseif section == "outputs" then return read_outputs(latch.outputs)
    else return read_outputs(latch.else_outputs) end
end

local function write(latch, section, values)
    if latch.ghost then
        local tags = latch.entity.tags or {}
        local s = ghost_settings(latch.entity)
        s[section] = values
        tags.latch_combinator = s
        tags.canus_latch = nil
        latch.entity.tags = tags
    elseif section == "set" then write_conditions(latch.trigger, values, SET)
    elseif section == "reset" then write_conditions(latch.reset, values, RESET)
    elseif section == "outputs" then write_outputs(latch.outputs, values)
    else write_outputs(latch.else_outputs, values) end
end

local SECTIONS = { "set", "reset", "outputs", "else" }

local function snapshot(latch)
    local s = {}
    for _, section in pairs(SECTIONS) do s[section] = read(latch, section) end
    return s
end

local function restore(latch, s)
    if s.output and not s.outputs then           -- tagged before outputs became lists
        s.outputs = s.output.signal and { { signal = s.output.signal, copy_count_from_input = false,
                                            constant = s.output.value or 1, networks = both() } } or {}
    end
    for _, section in pairs(SECTIONS) do
        if s[section] then write(latch, section, s[section]) end
    end
end

-- building -----------------------------------------------------------------

local function connect(a, a_id, b, b_id)
    a.get_wire_connector(a_id, true).connect_to(b.get_wire_connector(b_id, true), false, SCRIPT)
end

local function create_hidden(shell, name)
    local e = shell.surface.create_entity{ name = name, position = shell.position, direction = shell.direction,
                                           force = shell.force }
    e.destructible = false
    return e
end

local function gate(arithmetic)                       -- each (red) x SET (green)
    arithmetic.get_or_create_control_behavior().parameters = {
        first_signal = EACH, first_signal_networks = RED,
        second_signal = SET, second_signal_networks = GREEN,
        operation = "*", output_signal = EACH,
    }
end

local function build(shell)
    local latch = { entity = shell, version = VERSION }
    for key, name in pairs(HIDDEN) do
        latch[key] = create_hidden(shell, name)
    end

    -- the player's inputs reach the condition and output deciders on both colours
    for _, part in pairs({ latch.trigger, latch.reset, latch.outputs, latch.else_outputs }) do
        connect(shell, W.combinator_input_red, part, W.combinator_input_red)
        connect(shell, W.combinator_input_green, part, W.combinator_input_green)
    end
    for _, part in pairs({ latch.trigger, latch.reset }) do
        connect(part, W.combinator_output_red, latch.core, W.combinator_input_red)        -- private: S and R
    end
    connect(latch.core, W.combinator_output_green, latch.core, W.combinator_input_green)  -- private: memory
    for _, part in pairs({ latch.trigger_lamp, latch.reset_lamp, latch.gate }) do
        connect(latch.core, W.combinator_output_green, part, W.combinator_input_green)    -- private: state
    end
    connect(latch.reset_lamp, W.combinator_output_green, latch.else_gate, W.combinator_input_green)  -- not state
    connect(latch.outputs, W.combinator_output_red, latch.gate, W.combinator_input_red)
    connect(latch.else_outputs, W.combinator_output_red, latch.else_gate, W.combinator_input_red)
    for _, part in pairs({ latch.gate, latch.else_gate }) do
        connect(part, W.combinator_output_red, shell, W.combinator_output_red)
        connect(part, W.combinator_output_green, shell, W.combinator_output_green)
    end

    -- (set and not reset) or (on and not reset): reset wins
    latch.core.get_or_create_control_behavior().parameters = {
        conditions = {
            { first_signal = SET, constant = 0, comparator = ">", first_signal_networks = RED },
            { first_signal = RESET, constant = 0, comparator = "=", first_signal_networks = RED, compare_type = "and" },
            { first_signal = SET, constant = 0, comparator = "≠", first_signal_networks = GREEN, compare_type = "or" },
            { first_signal = RESET, constant = 0, comparator = "=", first_signal_networks = RED, compare_type = "and" },
        },
        outputs = { { signal = SET, copy_count_from_input = false, constant = 1 } },
    }
    for part, comparator in pairs({ [latch.trigger_lamp] = "≠", [latch.reset_lamp] = "=" }) do
        part.get_or_create_control_behavior().parameters = {
            conditions = { { first_signal = SET, constant = 0, comparator = comparator, first_signal_networks = GREEN } },
            outputs = { { signal = SET, copy_count_from_input = false, constant = 1 } },
        }
    end
    gate(latch.gate)
    gate(latch.else_gate)

    -- one blank row in each, like a new decider
    write(latch, "set", { new_condition() })
    write(latch, "reset", { new_condition() })
    write(latch, "outputs", { new_output() })
    write(latch, "else", {})
    latch.lamp_objects = lamps.create(shell)
    return latch
end

local function destroy_parts(latch)
    for _, key in pairs(OLD_PARTS) do
        if latch[key] and latch[key].valid then latch[key].destroy() end
    end
    lamps.destroy(latch.lamp_objects)
end

local function get_latch(shell)
    storage.latches = storage.latches or {}
    local latch = storage.latches[shell.unit_number]
    if not latch then
        latch = build(shell)
        storage.latches[shell.unit_number] = latch
    end
    return latch
end

-- the latch behind a window: a built latch, or the stand-in for a ghost that's being configured
local function ghost_latch(ghost)
    storage.latch_ghosts = storage.latch_ghosts or {}
    for unit, g in pairs(storage.latch_ghosts) do
        if not g.entity.valid then storage.latch_ghosts[unit] = nil end
    end
    local latch = { entity = ghost, ghost = true }
    storage.latch_ghosts[ghost.unit_number] = latch
    return latch
end

local function latch_by_unit(unit)
    local latch = (storage.latches and storage.latches[unit]) or (storage.latch_ghosts and storage.latch_ghosts[unit])
    if latch and latch.entity.valid then return latch end
end

local function is_ghost(entity)
    return entity.type == "entity-ghost" and entity.ghost_name == NAME
end

local function remove(shell)
    local latch = storage.latches[shell.unit_number]
    if not latch then return end
    destroy_parts(latch)
    storage.latches[shell.unit_number] = nil
end

-- latches from before outputs were lists: keep their conditions and output signal, rebuild the rest
local function migrate(latch)
    local s = {}
    if latch.trigger and latch.trigger.valid then s.set = read_conditions(latch.trigger) end
    if latch.reset and latch.reset.valid then s.reset = read_conditions(latch.reset) end
    if latch.core and latch.core.valid then
        local o = latch.core.get_control_behavior().parameters.outputs[1]
        if o and o.signal and o.signal.name ~= SET.name then s.output = { signal = o.signal, value = o.constant } end
    end
    destroy_parts(latch)
    local fresh = build(latch.entity)
    restore(fresh, s)
    return fresh
end

-- gui: shared --------------------------------------------------------------

local function titlebar(frame, caption, close_action)
    local bar = frame.add{ type = "flow", direction = "horizontal" }
    bar.drag_target = frame
    bar.add{ type = "label", style = "frame_title", caption = caption, ignored_by_interaction = true }
    local filler = bar.add{ type = "empty-widget", style = "draggable_space_header", ignored_by_interaction = true }
    filler.style.horizontally_stretchable = true
    filler.style.height = 24
    bar.add{ type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
             tags = { latch_action = close_action or "close" } }
end

local function status_caption(entity)
    for name, value in pairs(defines.entity_status) do
        if value == entity.status then
            return { "entity-status." .. string.gsub(name, "_", "-") }
        end
    end
    return ""
end

local DIODE_SPRITES = {
    [defines.entity_status_diode.green] = "utility/status_working",
    [defines.entity_status_diode.yellow] = "utility/status_yellow",
    [defines.entity_status_diode.red] = "utility/status_not_working",
}

-- the window's status line: the latch's own Set / Reset status while it's running, otherwise the game's
local function status_line(entity)
    local custom = entity.type ~= "entity-ghost" and entity.custom_status
    if custom then return DIODE_SPRITES[custom.diode] or "utility/status_working", custom.label end
    return "utility/status_working", status_caption(entity)
end

-- what the latch reports in its tooltip, Alt-mode and window: Set or Reset, but only while it's actually running
-- (unpowered and so on fall back to the game's own status)
local function latch_status(latch)
    if latch.entity.status ~= defines.entity_status.working then return nil end
    if latch.lit then
        return { diode = defines.entity_status_diode.green, label = { "latch-combinator.status-set" } }
    end
    return { diode = defines.entity_status_diode.red, label = { "latch-combinator.status-reset" } }
end

local WIRE_COLOURS = { "255,142,142", "142,255,142" }          -- gui_color red / green

-- the network on one of the latch's connectors, only if a player (not this script) wired it: the hidden parts'
-- script wires give every connector a network of its own
local function network_of(entity, id)
    if entity.type == "entity-ghost" then return nil end
    local connector = entity.get_wire_connector(id, false)
    if not connector then return nil end
    for _, wire in pairs(connector.connections) do
        if wire.origin ~= SCRIPT then return entity.get_circuit_network(id) end
    end
    return nil
end

local function connection_caption(entity, red_id, green_id)
    local parts = {}
    for n, id in ipairs({ red_id, green_id }) do
        local network = network_of(entity, id)
        if network then
            table.insert(parts, "[color=" .. WIRE_COLOURS[n] .. "]" .. network.network_id .. "[/color]")
        end
    end
    if #parts == 0 then return { "latch-combinator.not-connected" } end
    return { "", { "latch-combinator.connected-to" }, " ", table.concat(parts, " ") }
end

local function connections(entity)                -- what the header and the checkboxes depend on
    local key = ""
    for _, id in ipairs({ W.combinator_input_red, W.combinator_input_green, W.combinator_output_red,
                          W.combinator_output_green }) do
        local network = network_of(entity, id)
        key = key .. (network and network.network_id or "-") .. ","
    end
    return key
end

local function header(parent, entity)
    local bar = parent.add{ type = "frame", style = "subheader_frame", direction = "horizontal" }
    bar.style.horizontally_stretchable = true

    bar.add{ type = "label", style = "caption_label", caption = { "latch-combinator.input" } }
    bar.add{ type = "label", name = "latch_input_caption",
             caption = connection_caption(entity, W.combinator_input_red, W.combinator_input_green) }
    local filler = bar.add{ type = "empty-widget" }
    filler.style.horizontally_stretchable = true
    bar.add{ type = "label", style = "caption_label", caption = { "latch-combinator.output-label" } }
    bar.add{ type = "label", name = "latch_output_caption",
             caption = connection_caption(entity, W.combinator_output_red, W.combinator_output_green) }
end

local function preview(parent, entity)
    local status = parent.add{ type = "flow", direction = "horizontal" }
    status.style.vertical_align = "center"
    local sprite, caption = status_line(entity)
    status.add{ type = "sprite", name = "latch_status_sprite", sprite = sprite }
    status.add{ type = "label", name = "latch_status_label", caption = caption }

    local frame = parent.add{ type = "frame", style = "deep_frame_in_shallow_frame" }
    frame.style.horizontally_stretchable = true
    local view = frame.add{ type = "entity-preview" }
    view.style.horizontally_stretchable = true
    view.style.height = 148
    view.entity = entity
end

local function find(element, name)
    if element.name == name then return element end
    for _, child in pairs(element.children) do
        local found = find(child, name)
        if found then return found end
    end
end

local function parse_number(text)
    local num, unit = (text or ""):gsub("%s", ""):match("^([%-+]?%d*%.?%d+)([kKmMgG]?)$")
    local v = num and tonumber(num)
    if not v then return nil end
    v = v * (({ k = 1e3, m = 1e6, g = 1e9 })[unit:lower()] or 1)
    v = v < 0 and math.ceil(v - 0.5) or math.floor(v + 0.5)
    return math.max(-2147483648, math.min(2147483647, v))
end

local function short_number(n)
    local a = math.abs(n)
    for _, unit in ipairs({ { 1e9, "G" }, { 1e6, "M" }, { 1e3, "k" } }) do
        if a >= unit[1] then
            local v = n / unit[1]
            local text = math.abs(v) < 10 and string.format("%.1f", math.floor(v * 10) / 10) or
                         string.format("%d", v >= 0 and math.floor(v) or math.ceil(v))
            return (text:gsub("%.0$", "")) .. unit[2]
        end
    end
    return tostring(n)
end

local CONNECTED = { red = false, green = false }        -- the latch's input wires, set by refresh()

local function networks(parent, key, index, field, nets, direction, active)
    local stack = parent.add{ type = "flow", direction = direction or "vertical" }
    if stack.direction == "vertical" then
        stack.style.vertical_spacing = 0
    else
        stack.style.horizontal_spacing = 8
    end
    for _, colour in pairs({ "red", "green" }) do
        local live = active ~= false and CONNECTED[colour]
        stack.add{ type = "checkbox", style = live and "checkbox" or "latch_combinator_checkbox", state = nets[colour],
                   caption = colour == "red" and "R" or "G",
                   tags = { latch_section = key, latch_index = index, latch_key = field, latch_colour = colour } }
    end
end

-- the hatched handle and the x at the end of every row. Mods can't drag GUI rows, so the handle is
-- click-to-move: click one row's handle, then the handle of the row where it should go
local function row_end(frame, key, i, picked, width)
    local drag = frame.add{ type = "empty-widget", style = "draggable_space",
                            tags = { latch_section = key, latch_index = i, latch_action = "move" },
                            tooltip = { picked and "latch-combinator.move-here" or "latch-combinator.move" } }
    if width then
        drag.style.width = width
    else
        drag.style.horizontally_stretchable = true
    end
    drag.style.height = 40
    local x = frame.add{ type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
                         tags = { latch_section = key, latch_index = i, latch_action = "remove" } }
    x.style.width = 16
    x.style.height = 40
    x.style.padding = 0
    x.style.left_margin = -2
end

local function picked_row(player_index, key)
    local p = storage.latch_move and storage.latch_move[player_index]
    return p and p.section == key and p.index or nil
end

-- gui: conditions ----------------------------------------------------------

-- what a condition sees of a signal: the sum over its ticked, connected input wires (none for wildcards)
local function count_of(entity, signal, nets)
    if not signal or WILDCARDS[signal.name] then return nil end
    local total, any = 0, false
    for colour, id in pairs({ red = W.combinator_input_red, green = W.combinator_input_green }) do
        local network = nets[colour] and network_of(entity, id)
        if network then
            any = true
            total = total + network.get_signal(signal)
        end
    end
    return any and total or nil
end

local function sprite_path(signal)
    local kind = signal.type or "item"
    if kind == "virtual" then kind = "virtual-signal" end
    return kind .. "/" .. signal.name
end

local CURRENT = nil                                   -- the latch being drawn, set by refresh()
local fill_quality

local COMPARE = {
    [">"] = function(a, b) return a > b end, ["<"] = function(a, b) return a < b end,
    ["="] = function(a, b) return a == b end, ["≥"] = function(a, b) return a >= b end,
    ["≤"] = function(a, b) return a <= b end, ["≠"] = function(a, b) return a ~= b end,
}

local function input_signals(entity, nets)           -- every signal on the ticked, connected input wires
    local sum, list = {}, {}
    for colour, id in pairs({ red = W.combinator_input_red, green = W.combinator_input_green }) do
        local network = nets[colour] and network_of(entity, id)
        for _, s in pairs(network and network.signals or {}) do
            local key = (s.signal.type or "item") .. "/" .. s.signal.name
            if not sum[key] then table.insert(list, key) end
            sum[key] = (sum[key] or 0) + s.count
        end
    end
    local out = {}
    for _, key in pairs(list) do
        if sum[key] ~= 0 then table.insert(out, sum[key]) end
    end
    return out
end

local function row_true(entity, c)
    if not c.first_signal then return false end
    local cmp = COMPARE[c.comparator] or COMPARE["<"]
    local right = c.second_signal and (count_of(entity, c.second_signal, c.second_signal_networks) or 0) or (c.constant or 0)
    local name = c.first_signal.name
    if name == "signal-everything" then
        for _, v in pairs(input_signals(entity, c.first_signal_networks)) do
            if not cmp(v, right) then return false end
        end
        return true
    elseif WILDCARDS[name] then                       -- anything, each: true if any signal passes
        for _, v in pairs(input_signals(entity, c.first_signal_networks)) do
            if cmp(v, right) then return true end
        end
        return false
    end
    return cmp(count_of(entity, c.first_signal, c.first_signal_networks) or 0, right)
end

-- which rows show green: conditions that hold now, and the outputs (or else outputs) the latch is sending
local function truth(latch)
    local key = latch.lit and "on" or "off"
    for _, section in pairs({ "set", "reset" }) do
        for _, c in ipairs(read(latch, section)) do
            key = key .. (row_true(latch.entity, c) and "1" or "0")
        end
        key = key .. "|"
    end
    return key
end

-- a condition's left or right slot, like vanilla's: the signal with its count, or (right side) the constant.
-- Left click opens the signal picker (with a constant field for the right side); right click clears it
local function operand_slot(frame, key, i, side, signal, constant, nets, ok)
    local SLOT = ok and SLOT_TRUE or SLOT
    local tags = { latch_section = key, latch_index = i, latch_side = side, latch_action = "edit_operand" }
    if signal then
        local b = frame.add{ type = "sprite-button", style = SLOT, sprite = sprite_path(signal), tags = tags,
                             number = CURRENT and count_of(CURRENT.entity, signal, nets) or nil,
                             elem_tooltip = { type = "signal", signal_type = signal.type or "item", name = signal.name,
                                              quality = signal.quality } }
        if signal.quality and signal.quality ~= "normal" then b.quality = signal.quality end
    elseif side == "second" then
        local b = frame.add{ type = "button", style = SLOT, caption = short_number(constant), tags = tags }
        b.style.font = "default-large"
        b.style.font_color = { 1, 1, 1 }
        b.style.hovered_font_color = { 1, 1, 1 }
        b.style.clicked_font_color = { 1, 1, 1 }
    else
        frame.add{ type = "sprite-button", style = SLOT, tags = tags }
    end
end

local function joined(conditions, i)              -- row i is ANDed to the row above it
    return i > 1 and conditions[i] ~= nil and conditions[i].compare_type == "and"
end

-- like vanilla's: with only ANDs or only ORs there's one level and every button sits in the inner position;
-- with both, the ORs move out a level and the AND groups get brackets
local function two_levels(conditions)
    local seen = {}
    for i = 2, #conditions do seen[conditions[i].compare_type] = true end
    return seen["and"] and seen["or"]
end

local function white(parent, w, h)
    local s = parent.add{ type = "sprite", sprite = "latch-combinator-white" }
    s.style.stretch_image_to_widget_size = true
    s.style.width = w
    s.style.height = h
    return s
end

-- left of each row: the AND / OR button half a row up (it joins this row to the one above; AND sits further
-- right, like vanilla's), and the white bracket down the side of an AND group
local function gutter(row, key, conditions, i)
    local levels = two_levels(conditions)
    local g = row.add{ type = "flow", direction = "horizontal" }
    g.style.width = 100
    g.style.height = 48
    g.style.horizontal_spacing = 0
    if i > 1 then
        local is_and = joined(conditions, i)
        local holder = g.add{ type = "frame", style = "train_schedule_comparison_type_frame" }
        holder.style.left_margin = (levels and not is_and) and 6 or 22
        holder.style.bottom_margin = 0
        holder.add{ type = "button", style = "train_schedule_comparison_type_button",
                    caption = { is_and and "latch-combinator.and" or "latch-combinator.or" },
                    tags = { latch_section = key, latch_index = i, latch_action = "toggle_compare" } }
    end
    local fill = g.add{ type = "empty-widget" }
    fill.style.horizontally_stretchable = true

    local up, down = joined(conditions, i), joined(conditions, i + 1)
    if levels and (up or down) then
        local top, bottom = up and -4 or 2, down and 48 or 46      -- runs on through the gap to the next row
        local bracket = g.add{ type = "flow", direction = "vertical" }
        bracket.style.vertical_spacing = 0
        bracket.style.width = 8
        bracket.style.right_margin = 0
        bracket.style.top_margin = top
        local bar = bracket.add{ type = "flow", direction = "horizontal" }
        bar.style.horizontal_spacing = 0
        local v = white(bar, 3, bottom - top)
        if not (up and down) then
            local ticks = bar.add{ type = "flow", direction = "vertical" }
            ticks.style.vertical_spacing = 0
            if not up then white(ticks, 5, 3) end
            local gap = ticks.add{ type = "empty-widget" }
            gap.style.vertically_stretchable = true
            gap.style.height = bottom - top - (up and 0 or 3) - (down and 0 or 3)
            if not down then white(ticks, 5, 3) end
        end
    end
end

local function condition_row(rows, key, conditions, i, picked)
    local c = conditions[i]
    local tags = function(field) return { latch_section = key, latch_index = i, latch_key = field } end

    local row = rows.add{ type = "flow", direction = "horizontal" }
    row.style.horizontal_spacing = 0
    gutter(row, key, conditions, i)

    local ok = CURRENT and row_true(CURRENT.entity, c)
    local style = picked == i and PICKED or ok and "decider_combinator_fulfilled_condition_frame" or
                  "decider_combinator_condition_frame"
    local frame = row.add{ type = "frame", style = style, direction = "horizontal" }
    frame.style.width = 292
    frame.style.height = 48
    frame.style.padding = 0

    networks(frame, key, i, "first_signal_networks", c.first_signal_networks)
    operand_slot(frame, key, i, "first", c.first_signal, nil, c.first_signal_networks, ok)

    local selected = 1
    for n, cmp in ipairs(COMPARATORS) do
        if cmp == c.comparator then selected = n end
    end
    frame.add{ type = "drop-down", style = "circuit_condition_comparator_dropdown", items = COMPARATORS,
               selected_index = selected, tags = tags("comparator") }

    networks(frame, key, i, "second_signal_networks", c.second_signal_networks, nil, c.second_signal ~= nil)
    operand_slot(frame, key, i, "second", c.second_signal, c.constant or 0, c.second_signal_networks, ok)
    row_end(frame, key, i, picked)
end

local function add_button(rows, key, caption)
    local add = rows.add{ type = "button", caption = { caption },
                          tags = { latch_section = key, latch_action = "add" } }
    add.style.horizontally_stretchable = true
    add.style.horizontal_align = "left"
    add.style.height = 36
end

local function fill_conditions(rows, key, conditions, picked)
    rows.clear()
    for i in ipairs(conditions) do
        condition_row(rows, key, conditions, i, picked)
    end
    add_button(rows, key, "latch-combinator.add-condition")
end

-- gui: outputs -------------------------------------------------------------

local function output_row(rows, key, outputs, i, picked)
    local o = outputs[i]
    local tags = function(field) return { latch_section = key, latch_index = i, latch_key = field } end
    local sending = CURRENT and ((key == "outputs") == (CURRENT.lit == true))
    local style = picked == i and PICKED or sending and "decider_combinator_fulfilled_frame" or "decider_combinator_frame"
    local frame = rows.add{ type = "frame", style = style, direction = "horizontal" }
    frame.style.height = 48
    frame.style.padding = 0
    frame.style.horizontally_stretchable = true
    frame.style.left_padding = 4

    frame.add{ type = "choose-elem-button", style = sending and SLOT_TRUE or SLOT, elem_type = "signal", signal = o.signal,
               tags = tags("signal") }

    local modes = frame.add{ type = "flow", direction = "vertical" }
    modes.style.vertical_spacing = 0
    local constant = modes.add{ type = "flow", name = "latch_constant_row", direction = "horizontal" }
    constant.style.vertical_align = "center"
    constant.style.horizontal_spacing = 8
    constant.add{ type = "radiobutton", state = not o.copy_count_from_input,
                  tags = { latch_section = key, latch_index = i, latch_key = "copy_count_from_input", latch_value = false } }
    constant.add{ type = "label", caption = tostring(o.constant or 1) }
    constant.add{ type = "sprite-button", style = "mini_button", sprite = "utility/rename_icon",
                  tags = { latch_section = key, latch_index = i, latch_action = "edit_constant" } }
    local count = modes.add{ type = "flow", direction = "horizontal" }
    count.style.vertical_align = "center"
    count.style.horizontal_spacing = 8
    count.add{ type = "radiobutton", state = o.copy_count_from_input, caption = { "latch-combinator.input-count" },
               tags = { latch_section = key, latch_index = i, latch_key = "copy_count_from_input", latch_value = true } }
    networks(count, key, i, "networks", o.networks, "horizontal", o.copy_count_from_input)

    local fill = frame.add{ type = "empty-widget" }
    fill.style.horizontally_stretchable = true
    row_end(frame, key, i, picked, 58)
end

local function fill_outputs(rows, outputs, else_outputs, picked_main, picked_else)
    rows.clear()
    for i in ipairs(outputs) do
        output_row(rows, "outputs", outputs, i, picked_main)
    end
    add_button(rows, "outputs", "latch-combinator.add-output")
    local head = rows.add{ type = "frame", style = "decider_combinator_frame", direction = "horizontal" }
    head.style.horizontally_stretchable = true
    head.style.left_padding = 12
    head.style.height = 36
    head.add{ type = "label", style = "bold_label", tooltip = { "latch-combinator.else-outputs-tooltip" },
              caption = { "", { "latch-combinator.else-outputs" },
                          " [font=default-tiny-bold][img=virtual-signal/signal-info][/font]" } }
    for i in ipairs(else_outputs) do
        output_row(rows, "else", else_outputs, i, picked_else)
    end
    add_button(rows, "else", "latch-combinator.add-else")
end

-- gui: window --------------------------------------------------------------

local function refresh(frame, latch, player_index)
    if not (frame and frame.valid) then return end
    CURRENT = latch
    CONNECTED.red = network_of(latch.entity, W.combinator_input_red) ~= nil
    CONNECTED.green = network_of(latch.entity, W.combinator_input_green) ~= nil
    fill_conditions(find(frame, "latch_rows_set"), "set", read(latch, "set"), picked_row(player_index, "set"))
    fill_conditions(find(frame, "latch_rows_reset"), "reset", read(latch, "reset"), picked_row(player_index, "reset"))
    fill_outputs(find(frame, "latch_rows_outputs"), read(latch, "outputs"), read(latch, "else"),
                 picked_row(player_index, "outputs"), picked_row(player_index, "else"))
end

-- "Input signals" / "Output signals": what's on the latch's input wires, and what it's sending
local function signal_panel(parent, caption, name)
    parent.add{ type = "label", style = "bold_label", caption = { caption } }
    local frame = parent.add{ type = "frame", name = name .. "_frame", style = "slot_button_deep_frame" }
    frame.style.width = 412
    frame.style.minimal_height = 40
    frame.style.vertically_stretchable = true
    frame.add{ type = "table", name = name, style = "slot_table", column_count = 10 }
end

local function sprite_of(signal)
    local kind = signal.type or "item"
    if kind == "virtual" then kind = "virtual-signal" end
    return kind .. "/" .. signal.name
end

local function add_signals(tbl, signals, style)
    for _, s in pairs(signals or {}) do
        tbl.add{ type = "sprite-button", style = style, sprite = sprite_of(s.signal), number = s.count,
                 elem_tooltip = { type = "signal", signal_type = s.signal.type or "item", name = s.signal.name } }
    end
end

local function refresh_signals(frame, latch)
    local inputs, outputs = find(frame, "latch_input_signals"), find(frame, "latch_output_signals")
    if not (inputs and outputs) then return end
    inputs.clear()
    outputs.clear()
    inputs.parent.style.minimal_height = 40
    outputs.parent.style.minimal_height = 40
    if latch.ghost then return end
    for _, pair in pairs({ { W.combinator_input_red, "red_circuit_network_content_slot" },
                           { W.combinator_input_green, "green_circuit_network_content_slot" } }) do
        local network = network_of(latch.entity, pair[1])
        if network then add_signals(inputs, network.signals, pair[2]) end
    end
    local source = latch.lit and latch.outputs or latch.else_outputs       -- the side the gates let through
    local network = source.get_circuit_network(W.combinator_output_red)
    if network then add_signals(outputs, network.signals, "compact_slot") end
    -- at least as many rows as the signals need; otherwise they stretch to the bottom of the taller column
    inputs.parent.style.minimal_height = 40 * math.max(1, math.ceil(#inputs.children / 10))
    outputs.parent.style.minimal_height = 40 * math.max(1, math.ceil(#outputs.children / 10))

    -- the counts in the condition slots
    for _, section in pairs({ "set", "reset" }) do
        local conditions = read(latch, section)
        local function walk(e)
            local t = e.tags
            if t.latch_action == "edit_operand" and e.type == "sprite-button" and t.latch_section == section then
                local c = conditions[t.latch_index]
                if c then
                    local signal = t.latch_side == "first" and c.first_signal or c.second_signal
                    local nets = t.latch_side == "first" and c.first_signal_networks or c.second_signal_networks
                    e.number = signal and count_of(latch.entity, signal, nets) or nil
                end
            end
            for _, child in pairs(e.children) do walk(child) end
        end
        walk(find(frame, "latch_rows_" .. section))
    end
end

local function pane(parent, name, style)
    local p = parent.add{ type = "scroll-pane", name = name, style = style,
                          horizontal_scroll_policy = "never", vertical_scroll_policy = "never" }
    p.style.vertically_stretchable = false
    return p
end

local function description_box(area, text)
    local box = area.add{ type = "text-box", text = text, tags = { latch_action = "description" } }
    box.style.horizontally_stretchable = true
    box.style.height = 72
    return box
end

local function description_area(parent, shell)
    parent.add{ type = "line" }
    local area = parent.add{ type = "flow", direction = "vertical" }
    area.style.horizontally_stretchable = true
    if shell.combinator_description ~= "" then
        description_box(area, shell.combinator_description)
    else
        area.add{ type = "button", caption = { "latch-combinator.add-description" },
                  tags = { latch_action = "add_description" } }
    end
end

local function open(player, latch)
    local shell = latch.entity
    if storage.latch_move then storage.latch_move[player.index] = nil end

    if player.gui.screen[FRAME] then player.gui.screen[FRAME].destroy() end

    local frame = player.gui.screen.add{ type = "frame", name = FRAME, direction = "vertical",
                                         tags = { unit_number = shell.unit_number, connections = connections(shell) } }
    frame.auto_center = true
    titlebar(frame, { "entity-name.latch-combinator" })

    local inner = frame.add{ type = "frame", style = "inside_shallow_frame", direction = "vertical" }
    header(inner, shell)

    local body = inner.add{ type = "flow", direction = "vertical" }
    body.style.padding = 12
    body.style.vertical_spacing = 8

    preview(body, shell)

    -- two columns of the decider's width, like vanilla's
    local sections = body.add{ type = "flow", direction = "horizontal" }
    sections.style.horizontal_spacing = 12
    local left = sections.add{ type = "flow", direction = "vertical" }
    left.style.width = 412
    left.style.vertically_stretchable = true
    left.add{ type = "label", style = "bold_label", caption = { "latch-combinator.set" } }
    pane(left, "latch_rows_set", "decider_combinator_conditions_scroll_pane")
    left.add{ type = "label", style = "bold_label", caption = { "latch-combinator.reset" } }
    pane(left, "latch_rows_reset", "decider_combinator_conditions_scroll_pane")
    signal_panel(left, "latch-combinator.input-signals", "latch_input_signals")
    local right = sections.add{ type = "flow", direction = "vertical" }
    right.style.width = 412
    right.style.vertically_stretchable = true
    right.add{ type = "label", style = "bold_label", caption = { "latch-combinator.outputs" } }
    pane(right, "latch_rows_outputs", "decider_combinator_outputs_scroll_pane")
    signal_panel(right, "latch-combinator.output-signals", "latch_output_signals")
    refresh(frame, latch, player.index)
    refresh_signals(frame, latch)

    description_area(body, shell)

    player.opened = frame
end

-- the signal picker, like vanilla's: item groups along the top, the group's signals below by subgroup, and for a
-- condition's right-hand side a constant field at the bottom
-- every signal vanilla's picker offers, grouped like it: items, fluids, virtual signals, recipes that aren't an
-- item or fluid, entities you can't place from an item (enemies, trees, rocks...), asteroid chunks, space
-- locations and qualities. Built once per session (prototypes don't change while the game runs).
local GROUPS = {}

local function signal_groups(wildcards)
    local cache_key = wildcards and "with" or "without"
    if GROUPS[cache_key] then return GROUPS[cache_key] end
    local groups, by_name = {}, {}
    local function add(kind, proto)
        local sub = proto.subgroup
        if not sub or proto.hidden or proto.parameter then return end
        local g = by_name[sub.group.name]
        if not g then
            g = { group = sub.group, subs = {}, by_sub = {} }
            by_name[sub.group.name] = g
            table.insert(groups, g)
        end
        local list = g.by_sub[sub.name]
        if not list then
            list = { sub = sub, members = {} }
            g.by_sub[sub.name] = list
            table.insert(g.subs, list)
        end
        table.insert(list.members, { type = kind, name = proto.name, order = proto.order,
                                     key = kind .. "/" .. proto.name, localised_name = proto.localised_name })
    end
    for _, p in pairs(prototypes.item) do add("item", p) end
    for _, p in pairs(prototypes.fluid) do add("fluid", p) end
    for _, p in pairs(prototypes.virtual_signal) do
        if not p.special or (wildcards and WILDCARDS[p.name]) then add("virtual", p) end
    end
    for _, p in pairs(prototypes.recipe) do
        if not p.hidden_in_factoriopedia and not prototypes.item[p.name] and not prototypes.fluid[p.name] then
            add("recipe", p)
        end
    end
    for _, p in pairs(prototypes.entity) do
        local placed = p.items_to_place_this
        if not p.hidden_in_factoriopedia and not (placed and #placed > 0) then add("entity", p) end
    end
    for _, p in pairs(prototypes.asteroid_chunk or {}) do add("asteroid-chunk", p) end
    for _, p in pairs(prototypes.space_location or {}) do add("space-location", p) end
    for _, p in pairs(prototypes.quality) do add("quality", p) end
    local function by_order(x, y) return x.order < y.order end
    table.sort(groups, function(x, y) return x.group.order < y.group.order end)
    for _, g in pairs(groups) do
        table.sort(g.subs, function(x, y) return x.sub.order < y.sub.order end)
        for _, list in pairs(g.subs) do table.sort(list.members, by_order) end
    end
    GROUPS[cache_key] = groups
    return groups
end

-- search: vanilla matches the names in the player's language, which a mod only gets by asking the game to
-- translate them (once per player and language; until the answers arrive it matches internal names)
local function request_names(player, groups)
    storage.latch_names = storage.latch_names or {}
    storage.latch_pending = storage.latch_pending or {}
    local cache = storage.latch_names[player.index]
    if cache and cache.locale == player.locale then return end
    cache = { locale = player.locale, names = {} }
    storage.latch_names[player.index] = cache
    local keys, strings = {}, {}
    for _, g in pairs(groups) do
        for _, list in pairs(g.subs) do
            for _, m in pairs(list.members) do
                table.insert(keys, m.key)
                table.insert(strings, m.localised_name)
            end
        end
    end
    local ids = player.request_translations(strings) or {}
    for n, id in pairs(ids) do
        storage.latch_pending[id] = { player = player.index, key = keys[n] }
    end
end

local function matches(player_index, m, query)
    if query == "" then return true end
    local cache = storage.latch_names and storage.latch_names[player_index]
    local name = cache and cache.names[m.key] or m.name
    return name:find(query, 1, true) ~= nil or m.name:find(query, 1, true) ~= nil
end

local function fill_picker(frame, group_index)
    local t = frame.tags
    local groups = signal_groups(t.latch_side == "first")
    local current = t.current
    local query = (t.query or ""):lower()
    local player_index = frame.player_index

    -- which groups have anything matching the search
    local hits = {}
    for n, g in ipairs(groups) do
        for _, list in pairs(g.subs) do
            for _, m in pairs(list.members) do
                if matches(player_index, m, query) then hits[n] = true break end
            end
            if hits[n] then break end
        end
    end

    group_index = group_index or t.group
    if not group_index then                           -- open on the current signal's group, else Signals
        group_index = 1
        for n, g in ipairs(groups) do
            if g.group.name == "signals" then group_index = n end
        end
        for n, g in ipairs(groups) do
            for _, list in pairs(g.subs) do
                for _, m in pairs(list.members) do
                    if current and m.name == current.name and m.type == (current.type or "item") then group_index = n end
                end
            end
        end
    end
    if not hits[group_index] then                     -- the search emptied this group: first one with results
        for n in ipairs(groups) do
            if hits[n] then group_index = n break end
        end
    end
    t.group = group_index
    frame.tags = t

    local tabs, grid = find(frame, "latch_picker_groups"), find(frame, "latch_picker_grid")
    tabs.clear()
    for n, g in ipairs(groups) do
        local b = tabs.add{ type = "sprite-button", style = "filter_group_button_tab_slightly_larger",
                            sprite = "item-group/" .. g.group.name, tooltip = g.group.localised_name,
                            tags = { latch_action = "picker_group", latch_group = n } }
        b.toggled = n == group_index
        b.enabled = hits[n] == true
    end
    grid.clear()
    for _, list in pairs(groups[group_index] and groups[group_index].subs or {}) do
        local row
        for _, m in pairs(list.members) do
            if matches(player_index, m, query) then
                row = row or grid.add{ type = "table", style = "filter_slot_table", column_count = 10 }
                local is_current = current and current.name == m.name and (current.type or "item") == m.type
                row.add{ type = "sprite-button", style = is_current and "yellow_slot_button" or "slot_button",
                         sprite = sprite_path(m), elem_tooltip = { type = "signal", signal_type = m.type, name = m.name },
                         tags = { latch_action = "pick_signal", signal_type = m.type, signal_name = m.name } }
            end
        end
    end
end

local function qualities()
    local list = {}
    for _, q in pairs(prototypes.quality) do
        if not q.hidden then table.insert(list, q) end
    end
    table.sort(list, function(x, y) return x.level < y.level end)
    return list
end

function fill_quality(frame)
    local row = find(frame, "latch_picker_quality")
    row.clear()
    local chosen = frame.tags.quality or "normal"
    for _, q in pairs(qualities()) do
        local b = row.add{ type = "sprite-button", style = "slot_sized_button", sprite = "quality/" .. q.name,
                           tooltip = q.localised_name, tags = { latch_action = "picker_quality", quality = q.name } }
        b.style.size = 32
        b.toggled = q.name == chosen
    end
    local fill = row.add{ type = "empty-widget" }
    fill.style.horizontally_stretchable = true
    row.add{ type = "sprite-button", style = "item_and_count_select_confirm", sprite = "utility/check_mark",
             tags = { latch_action = "picker_confirm" } }
end

local function open_picker(player, latch, key, index, side)
    if player.gui.screen[OPERAND] then player.gui.screen[OPERAND].destroy() end
    local c = read(latch, key)[index]
    if not c then return end
    local current = side == "first" and c.first_signal or c.second_signal
    local frame = player.gui.screen.add{ type = "frame", name = OPERAND, direction = "vertical",
                                         tags = { unit_number = latch.entity.unit_number, latch_section = key,
                                                  latch_index = index, latch_side = side, current = current,
                                                  quality = current and current.quality or "normal" } }
    frame.auto_center = true
    local bar = frame.add{ type = "flow", direction = "horizontal" }
    bar.drag_target = frame
    bar.style.vertical_align = "center"
    bar.add{ type = "label", style = "frame_title", caption = { "latch-combinator.select-signal" }, ignored_by_interaction = true }
    local filler = bar.add{ type = "empty-widget", style = "draggable_space_header", ignored_by_interaction = true }
    filler.style.horizontally_stretchable = true
    filler.style.height = 24
    local search = bar.add{ type = "textfield", name = "latch_picker_search", tags = { latch_action = "picker_search" } }
    search.style.width = 150
    search.visible = false
    bar.add{ type = "sprite-button", style = "frame_action_button", sprite = "utility/search",
             tooltip = { "latch-combinator.search" },
             tags = { latch_action = "picker_search_toggle" } }
    bar.add{ type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
             tags = { latch_action = "close_operand" } }
    request_names(player, signal_groups(side == "first"))
    local inner = frame.add{ type = "frame", style = "inside_deep_frame", direction = "vertical" }
    local groups = inner.add{ type = "table", name = "latch_picker_groups", column_count = 6 }
    groups.style.horizontal_spacing = 0
    groups.style.vertical_spacing = 0
    local grid = inner.add{ type = "scroll-pane", name = "latch_picker_grid", style = "deep_slots_scroll_pane",
                            horizontal_scroll_policy = "never" }
    grid.style.width = 6 * 75
    grid.style.height = 40 * 15
    fill_picker(frame)

    -- quality, like vanilla's row under the signals: pick a quality, then a signal (or ✓ to re-quality the current one)
    local q = frame.add{ type = "frame", name = "latch_picker_quality", style = "inside_shallow_frame_with_padding",
                         direction = "horizontal" }
    q.style.top_margin = 8
    fill_quality(frame)

    if side == "second" then                           -- vanilla's "Or set a constant"
        local bottom = frame.add{ type = "frame", style = "inside_shallow_frame", direction = "vertical" }
        bottom.style.top_margin = 8
        local head = bottom.add{ type = "frame", style = "subheader_frame" }
        head.style.horizontally_stretchable = true
        head.add{ type = "label", style = "subheader_caption_label", caption = { "latch-combinator.or-set-constant" } }
        local row = bottom.add{ type = "flow", direction = "horizontal" }
        row.style.vertical_align = "center"
        row.style.horizontal_spacing = 12
        row.style.padding = 12
        local value = c.constant or 0
        local slider = row.add{ type = "slider", name = "latch_constant_slider", minimum_value = 0, maximum_value = 50000,
                                value = math.max(0, math.min(50000, value)), tags = { latch_action = "operand_slider" } }
        slider.style.horizontally_stretchable = true
        local field = row.add{ type = "textfield", name = "latch_constant", style = "slider_value_textfield",
                               text = tostring(value), tags = { latch_action = "operand_constant" } }
        field.style.width = 100
        field.style.horizontal_align = "center"
        row.add{ type = "button", style = "green_button", caption = { "latch-combinator.set-constant" },
                 tags = { latch_action = "operand_confirm" } }
        if not c.second_signal then
            field.focus()
            field.select_all()
        end
    end
end

local function frame_of(element)
    while element and element.name ~= FRAME do element = element.parent end
    return element
end

local function latch_of(element)
    local frame = frame_of(element)
    local latch = frame and latch_by_unit(frame.tags.unit_number)
    if latch then return latch, frame end
end

local function close_picker(gui)
    if gui.screen[OPERAND] then gui.screen[OPERAND].destroy() end
end

local function set_operand(element, signal, constant)
    local popup = element
    while popup and popup.name ~= OPERAND do popup = popup.parent end
    if not popup then return end
    local t = popup.tags
    local player = game.get_player(element.player_index)
    local latch = latch_by_unit(t.unit_number)
    if latch then
        local conditions = read(latch, t.latch_section)
        local c = conditions[t.latch_index]
        if c then
            if t.latch_side == "first" then
                c.first_signal = signal
            else
                c.second_signal = signal
                c.constant = (not signal) and (constant or 0) or nil
            end
            write(latch, t.latch_section, conditions)
            local main = player.gui.screen[FRAME]
            if main and main.tags.unit_number == t.unit_number then refresh(main, latch, player.index) end
        end
    end
    popup.destroy()
end

local function set_field(element, value)
    local tags = element.tags
    if not (tags.latch_section and tags.latch_key) then return end
    local latch, frame = latch_of(element)
    if not latch then return end

    local section = tags.latch_section
    local values = read(latch, section)
    local target = values[tags.latch_index]
    if not target then return end

    local key = tags.latch_key
    if tags.latch_colour then
        target[key][tags.latch_colour] = value
    elseif tags.latch_value ~= nil then                        -- radio buttons
        target[key] = tags.latch_value
    else
        target[key] = value
    end
    write(latch, section, values)
    if tags.latch_value ~= nil then refresh(frame, latch, element.player_index) end
end

-- events -------------------------------------------------------------------

-- latches built while they were part of Canus: migrations/latch-combinators.json renamed their entities, and Canus
-- hands over its records of them once (dropping the lamps it drew, which only it can touch)
local function adopt_canus_latches()
    if not remote.interfaces[CANUS_HANDOFF] then return end
    for unit, latch in pairs(remote.call(CANUS_HANDOFF, "take") or {}) do
        -- Canus kept records of some removed latches; their entities arrive as nil
        if latch.entity and latch.entity.valid and not storage.latches[unit] then
            latch.lamp_objects = lamps.create(latch.entity)
            latch.lit = nil
            latch.status_key = nil
            storage.latches[unit] = latch
        end
    end
end

-- any latch still without a record: clear whatever hidden parts it has and build it fresh, with default settings
local function rebuild_unknown_latches()
    local list = {}
    for _, name in pairs(HIDDEN) do list[#list + 1] = name end
    for _, surface in pairs(game.surfaces) do
        for _, shell in pairs(surface.find_entities_filtered{ name = NAME }) do
            if not storage.latches[shell.unit_number] then
                for _, part in pairs(surface.find_entities_filtered{ position = shell.position, name = list }) do
                    part.destroy()
                end
                get_latch(shell)
            end
        end
    end
end

local function init()
    storage.latches = storage.latches or {}
    storage.latch_move = {}
    adopt_canus_latches()
    rebuild_unknown_latches()
    for unit, latch in pairs(storage.latches) do
        if latch.entity.valid and latch.version ~= VERSION then
            storage.latches[unit] = migrate(latch)
        end
    end
end

local function update()
    for _, player in pairs(game.connected_players) do
        local frame = player.gui.screen[FRAME]
        local latch = frame and latch_by_unit(frame.tags.unit_number)
        if latch then
            refresh_signals(frame, latch)
            local sprite, caption = status_line(latch.entity)
            find(frame, "latch_status_sprite").sprite = sprite
            find(frame, "latch_status_label").caption = caption
            local key = connections(latch.entity)
            local now = truth(latch)
            if frame.tags.truth ~= now and frame.tags.connections == key then
                local tags = frame.tags
                tags.truth = now
                frame.tags = tags
                refresh(frame, latch, player.index)
            end
            if frame.tags.connections ~= key then
                local tags = frame.tags
                tags.connections = key
                frame.tags = tags
                find(frame, "latch_input_caption").caption =
                    connection_caption(latch.entity, W.combinator_input_red, W.combinator_input_green)
                find(frame, "latch_output_caption").caption =
                    connection_caption(latch.entity, W.combinator_output_red, W.combinator_output_green)
                refresh(frame, latch, player.index)
            end
        end
    end
    for _, latch in pairs(storage.latches or {}) do
        if latch.entity.valid and latch.lamp_objects and latch.trigger_lamp and latch.trigger_lamp.valid then
            local on = latch.trigger_lamp.get_control_behavior().get_signal_last_tick(SET) ~= nil
            if on ~= latch.lit then
                lamps.show(latch.lamp_objects, on)
                latch.lit = on
            end
            local status = latch_status(latch)
            local key = status and (latch.lit and "set" or "reset") or "none"
            if key ~= latch.status_key then
                latch.entity.custom_status = status
                latch.status_key = key
            end
        end
    end
end

local function on_built(event)
    local latch = get_latch(event.entity)
    if tagged(event.tags) then
        restore(latch, tagged(event.tags))
    end
end

local function on_removed(event)
    remove(event.entity)
end

local function on_rotated(event)
    local shell = event.entity
    if not (shell and shell.valid and shell.name == NAME) then return end
    local latch = storage.latches and storage.latches[shell.unit_number]
    if latch then
        lamps.destroy(latch.lamp_objects)
        latch.lamp_objects = lamps.create(shell)
        latch.lit = nil
    end
end

local function on_opened(event)
    local entity = event.entity
    if not (entity and entity.valid) then return end
    if entity.name == NAME then
        open(game.get_player(event.player_index), get_latch(entity))
    elseif is_ghost(entity) then
        open(game.get_player(event.player_index), ghost_latch(entity))
    end
end

local function on_closed(event)
    local element = event.element
    if element and element.valid and element.name == FRAME then
        if storage.latch_ghosts then storage.latch_ghosts[element.tags.unit_number] = nil end
        close_picker(element.gui)
        element.destroy()
    end
end

local function add_row(list, section)
    if section == "set" or section == "reset" then
        table.insert(list, new_condition("and"))
    else
        table.insert(list, new_output())
    end
end

local function on_click(event)
    local element = event.element
    if not element.valid then return end
    local tags = element.tags
    local action = tags.latch_action
    if not action then return end
    storage.latch_move = storage.latch_move or {}

    if action == "close" then
        local frame = frame_of(element)
        if frame then
            close_picker(frame.gui)
            frame.destroy()
        end
        return
    elseif action == "close_operand" then
        close_picker(element.gui)
        return
    elseif action == "add_description" then
        local area = element.parent
        element.destroy()
        description_box(area, "").focus()
        return
    elseif action == "picker_group" then
        local picker = element.gui.screen[OPERAND]
        if picker then fill_picker(picker, tags.latch_group) end
        return
    elseif action == "picker_search_toggle" then
        local picker = element.gui.screen[OPERAND]
        local field = picker and find(picker, "latch_picker_search")
        if not field then return end
        field.visible = not field.visible
        if field.visible then
            field.focus()
        else
            field.text = ""
            local t = picker.tags
            t.query = ""
            picker.tags = t
            fill_picker(picker)
        end
        return
    elseif action == "pick_signal" or action == "picker_confirm" or action == "picker_quality" then
        local picker = element.gui.screen[OPERAND]
        if not picker then return end
        local t = picker.tags
        if action == "picker_quality" then
            t.quality = tags.quality
            picker.tags = t
            fill_quality(picker)
            return
        end
        local signal = action == "pick_signal" and { type = tags.signal_type, name = tags.signal_name } or t.current
        if not signal then return end
        signal = { type = signal.type, name = signal.name }
        if t.quality and t.quality ~= "normal" then signal.quality = t.quality end
        set_operand(element, signal)
        return
    elseif action == "operand_confirm" then
        local value = parse_number(find(element.gui.screen[OPERAND], "latch_constant").text)
        if value then set_operand(element, nil, value) end
        return
    end

    local latch, frame = latch_of(element)
    if not latch then return end
    local section, i = tags.latch_section, tags.latch_index
    local list = section and read(latch, section)

    if action == "edit_operand" then
        if event.button == defines.mouse_button_type.right then        -- clear, like vanilla's
            local c = list[i]
            if tags.latch_side == "first" then
                c.first_signal = nil
            else
                c.second_signal, c.constant = nil, 0
            end
            write(latch, section, list)
            refresh(frame, latch, event.player_index)
        else
            open_picker(game.get_player(event.player_index), latch, section, i, tags.latch_side)
        end
        return
    elseif action == "edit_constant" then                    -- swap the output's "1" for a field
        local row = element.parent
        row.clear()
        local field = row.add{ type = "textfield", text = tostring(list[i].constant or 1),
                               tags = { latch_section = section, latch_index = i, latch_action = "output_constant" } }
        field.style.width = 80
        field.focus()
        field.select_all()
        return
    elseif action == "add" then
        add_row(list, section)
    elseif action == "remove" then
        table.remove(list, i)
        storage.latch_move[event.player_index] = nil
    elseif action == "toggle_compare" then
        list[i].compare_type = list[i].compare_type == "and" and "or" or "and"
    elseif action == "move" then
        local p = storage.latch_move[event.player_index]
        if p and p.section == section and p.index ~= i then
            local row = table.remove(list, p.index)
            table.insert(list, i, row)
            storage.latch_move[event.player_index] = nil
        elseif p and p.section == section then
            storage.latch_move[event.player_index] = nil        -- clicked the picked row again: put it back
            refresh(frame, latch, event.player_index)
            return
        else
            storage.latch_move[event.player_index] = { section = section, index = i }
            refresh(frame, latch, event.player_index)
            return
        end
    else
        return
    end
    write(latch, section, list)
    refresh(frame, latch, event.player_index)
end

local function on_elem_changed(event)
    local element = event.element
    set_field(element, element.elem_value)
end

local function on_confirmed(event)
    local element = event.element
    if not element.valid then return end
    local action = element.tags.latch_action
    if action == "operand_constant" then
        local value = parse_number(element.text)
        if value then set_operand(element, nil, value) end
    elseif action == "output_constant" then
        local latch, frame = latch_of(element)
        if not latch then return end
        local section, i = element.tags.latch_section, element.tags.latch_index
        local list = read(latch, section)
        if list[i] then
            list[i].constant = parse_number(element.text) or list[i].constant or 1
            list[i].copy_count_from_input = false
            write(latch, section, list)
        end
        refresh(frame, latch, event.player_index)
    end
end

local function on_selection_changed(event) set_field(event.element, COMPARATORS[event.element.selected_index]) end

local function on_value_changed(event)
    local element = event.element
    if element.tags.latch_action == "operand_slider" then
        local field = find(element.parent, "latch_constant")
        if field then field.text = tostring(math.floor(element.slider_value + 0.5)) end
    end
end

local function on_text_changed(event)
    local element = event.element
    if element.tags.latch_action == "picker_search" then
        local picker = element.gui.screen[OPERAND]
        if picker then
            local t = picker.tags
            t.query = element.text
            picker.tags = t
            fill_picker(picker)
        end
        return
    end
    if element.tags.latch_action == "operand_constant" then
        local value = parse_number(element.text)
        local slider = find(element.parent, "latch_constant_slider")
        if value and slider then slider.slider_value = math.max(0, math.min(50000, value)) end
        return
    end
    if element.tags.latch_action == "description" then
        local frame = frame_of(element)
        local latch = frame and latch_by_unit(frame.tags.unit_number)
        if latch then latch.entity.combinator_description = element.text end
    end
end

local function on_checked_changed(event) set_field(event.element, event.element.state) end

local function on_translated(event)
    local pending = storage.latch_pending and storage.latch_pending[event.id]
    if not pending then return end
    storage.latch_pending[event.id] = nil
    local cache = storage.latch_names and storage.latch_names[pending.player]
    if cache and event.translated then cache.names[pending.key] = event.result:lower() end
end

local function on_setup_blueprint(event)
    local blueprint = event.stack or event.record
    if not blueprint then return end
    for index, entity in pairs(event.mapping.get()) do
        if entity.valid and entity.name == NAME then
            local latch = storage.latches[entity.unit_number]
            if latch then blueprint.set_blueprint_entity_tag(index, "latch_combinator", snapshot(latch)) end
        elseif entity.valid and is_ghost(entity) and tagged(entity.tags) then
            blueprint.set_blueprint_entity_tag(index, "latch_combinator", tagged(entity.tags))
        end
    end
end

local function on_settings_pasted(event)
    local source, destination = event.source, event.destination
    if destination.name ~= NAME then return end

    -- the shell is a decider underneath: never let pasted decider settings make it output anything
    destination.get_or_create_control_behavior().parameters = { conditions = {}, outputs = {} }

    if source.name == NAME then
        restore(get_latch(destination), snapshot(get_latch(source)))
    end
end

return {
    NAME = NAME,

    init = init,
    update = update,

    on_built = on_built,
    on_removed = on_removed,
    on_rotated = on_rotated,

    on_opened = on_opened,
    on_closed = on_closed,
    on_click = on_click,
    on_elem_changed = on_elem_changed,
    on_selection_changed = on_selection_changed,
    on_text_changed = on_text_changed,
    on_checked_changed = on_checked_changed,
    on_confirmed = on_confirmed,
    on_value_changed = on_value_changed,
    on_translated = on_translated,

    on_setup_blueprint = on_setup_blueprint,
    on_settings_pasted = on_settings_pasted,
}