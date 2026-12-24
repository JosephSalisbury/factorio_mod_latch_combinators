local item = table.deepcopy(data.raw["item"]["decider-combinator"])

item.name = "latch-combinator"

item.icon = require("generated.latch-graphics").icon

item.place_result = "latch-combinator"

item.order = "c[combinators]-d[latch-combinator]"

item.weight = 20000

data:extend({ item })
