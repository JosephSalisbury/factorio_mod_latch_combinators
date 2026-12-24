local latch = require("scripts.latch")

script.on_init(latch.init)
script.on_configuration_changed(latch.init)

local built_filter = {
    { filter = "name", name = latch.NAME },
}

for _, e in pairs({
    "on_built_entity",
    "on_robot_built_entity",
    "script_raised_built",
    "script_raised_revive",
    "on_space_platform_built_entity",
}) do
    script.on_event(defines.events[e], latch.on_built, built_filter)
end

local removed_filter = {
    { filter = "name", name = latch.NAME },
}

for _, e in pairs({
    "on_player_mined_entity",
    "on_robot_mined_entity",
    "on_space_platform_mined_entity",
    "on_entity_died",
    "script_raised_destroy",
}) do
    script.on_event(defines.events[e], latch.on_removed, removed_filter)
end

script.on_event(defines.events.on_gui_opened, latch.on_opened)
script.on_event(defines.events.on_gui_closed, latch.on_closed)

script.on_event(defines.events.on_gui_click, latch.on_click)
script.on_event(defines.events.on_gui_selection_state_changed, latch.on_selection_changed)
script.on_event(defines.events.on_gui_text_changed, latch.on_text_changed)
script.on_event(defines.events.on_gui_confirmed, latch.on_confirmed)
script.on_event(defines.events.on_gui_value_changed, latch.on_value_changed)
script.on_event(defines.events.on_gui_checked_state_changed, latch.on_checked_changed)
script.on_event(defines.events.on_gui_elem_changed, latch.on_elem_changed)

script.on_event(defines.events.on_string_translated, latch.on_translated)

script.on_event(defines.events.on_player_setup_blueprint, latch.on_setup_blueprint)
script.on_event(defines.events.on_entity_settings_pasted, latch.on_settings_pasted)
script.on_event(defines.events.on_player_rotated_entity, latch.on_rotated)
script.on_event(defines.events.on_player_flipped_entity, latch.on_rotated)

script.on_nth_tick(6, latch.update)
