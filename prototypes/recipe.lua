local recipe = table.deepcopy(data.raw["recipe"]["decider-combinator"])

recipe.name = "latch-combinator"

recipe.enabled = false

recipe.ingredients = {
    { type = "item", name = "advanced-circuit", amount = 2 },
    { type = "item", name = "decider-combinator", amount = 5 },
}

recipe.results = {
    { type = "item", name = "latch-combinator", amount = 1 },
}

data:extend({ recipe })
