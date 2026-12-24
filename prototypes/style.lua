-- GUI bits for the latch window.
local styles = data.raw["gui-style"].default

-- The decider's R/G checkboxes: a dark box with a white tick and a grey caption (the default checkbox turns orange
-- when checked). Built from the checkbox's own "disabled" box and tick, kept clickable.
local function box(x)
    return { base = { position = { x, 132 }, size = { 28, 28 } }, shadow = default_dirt }
end

local function lit(x)
    return { base = { position = { x, 132 }, size = { 28, 28 } }, glow = default_glow(default_glow_color, 0.5) }
end

styles.latch_combinator_checkbox = {
    type = "checkbox_style",
    parent = "checkbox",
    font_color = { 0.62, 0.62, 0.62 },
    default_graphical_set = box(28),
    selected_graphical_set = box(28),
    selected_hovered_graphical_set = lit(56),
    selected_clicked_graphical_set = lit(84),
    checkmark = { position = { 456, 188 }, size = { 28, 28 } },
}

-- plain white, stretched into the AND group brackets
data:extend({
    { type = "sprite", name = "latch-combinator-white", filename = "__latch-combinators__/graphics/gui/latch-white.png",
      size = 4, flags = { "gui" } },
})
