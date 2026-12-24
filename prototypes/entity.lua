local util = require("util")
local latch_gfx = require("generated.latch-graphics")

local function hidden_combinator(base_type, base_name, name)
    local e = table.deepcopy(data.raw[base_type][base_name])

    e.name = name

    e.flags = {
        "hide-alt-info",
        "not-blueprintable",
        "not-deconstructable",
        "not-on-map",
        "not-selectable-in-game",
        "not-upgradable",
        "no-copy-paste",
        "placeable-off-grid",
    }

    e.hidden = true
    e.hidden_in_factoriopedia = true
    e.minable = nil
    e.selectable_in_game = false
    e.selection_box = nil
    e.collision_mask = { layers = {} }
    e.corpse = nil
    e.dying_explosion = nil
    e.working_sound = nil
    e.open_sound = nil
    e.close_sound = nil
    e.draw_circuit_wires = false
    e.draw_copper_wires = false

    for key, value in pairs(e) do
        if type(value) == "table" and string.find(key, "sprites$") then
            e[key] = util.empty_sprite()
        end
    end
    e.activity_led_light = nil
    e.screen_light = nil

    e.energy_source = { type = "void" }

    return e
end

local trigger_combinator_entity = hidden_combinator("decider-combinator", "decider-combinator", "latch-combinator-trigger-combinator")

data:extend({ trigger_combinator_entity })

local reset_combinator_entity = hidden_combinator("decider-combinator", "decider-combinator", "latch-combinator-reset-combinator")

data:extend({ reset_combinator_entity })

local core_combinator_entity = hidden_combinator("decider-combinator", "decider-combinator", "latch-combinator-core-combinator")

data:extend({ core_combinator_entity })

local output_combinator_entity = hidden_combinator("arithmetic-combinator", "arithmetic-combinator", "latch-combinator-output-combinator")

data:extend({ output_combinator_entity })

local outputs_combinator_entity = hidden_combinator("decider-combinator", "decider-combinator", "latch-combinator-outputs-combinator")

data:extend({ outputs_combinator_entity })

local trigger_lamp_entity = hidden_combinator("decider-combinator", "decider-combinator", "latch-combinator-trigger-lamp")
latch_gfx.apply_lamp(trigger_lamp_entity, "trigger")

data:extend({ trigger_lamp_entity })

local reset_lamp_entity = hidden_combinator("decider-combinator", "decider-combinator", "latch-combinator-reset-lamp")
latch_gfx.apply_lamp(reset_lamp_entity, "reset")

data:extend({ reset_lamp_entity })


local entity = table.deepcopy(data.raw["decider-combinator"]["decider-combinator"])

entity.name = "latch-combinator"

entity.minable = {
    mining_time = 0.1,
    result = "latch-combinator"
}

latch_gfx.apply(entity)

data:extend({ entity })

data:extend(latch_gfx.prototypes)
