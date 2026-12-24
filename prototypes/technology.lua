-- same prerequisites and cost as the vanilla advanced combinators research
local advanced_combinators = data.raw["technology"]["advanced-combinators"]

local technology = {
    type = "technology",
    name = "latch-combinator",

    icon = "__latch-combinators__/graphics/technology/latch-combinator.png",
    icon_size = 256,

    effects = {
        { type = "unlock-recipe", recipe = "latch-combinator" },
    },

    prerequisites = table.deepcopy(advanced_combinators.prerequisites),

    unit = table.deepcopy(advanced_combinators.unit),

}

data:extend({ technology })
