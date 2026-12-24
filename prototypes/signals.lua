local latch_combinator_set_virtual_signal = {
    type = "virtual-signal",
    name = "latch-combinator-set",

    icon = data.raw["virtual-signal"]["signal-S"].icon,

    hidden = true,
    hidden_in_factoriopedia = true,
}

data:extend({ latch_combinator_set_virtual_signal })

local latch_combinator_reset_virtual_signal = {
    type = "virtual-signal",
    name = "latch-combinator-reset",

    icon = data.raw["virtual-signal"]["signal-R"].icon,

    hidden = true,
    hidden_in_factoriopedia = true,
}

data:extend({ latch_combinator_reset_virtual_signal })
