-- 10 秒ごとに液を替えて植え直す。
local demo = storage.demo
if not (demo and demo.device.valid) then return end
local s = game.surfaces[1]
if game.tick % 600 ~= 60 then return end
local names = {"agronet-dose", "agronet-dose-advanced", "agronet-dose-quality"}
local name = names[math.floor(game.tick / 600) % 3 + 1]
local machine = s.find_entities_filtered{name = "agronet-fertilizer-station-machine", position = demo.device.position}[1]
for _, plant in pairs(s.find_entities_filtered{type = "plant"}) do plant.destroy() end
machine.set_recipe(name)
machine.clear_fluid_inside()
machine.insert_fluid{name = name, amount = 50}
demo.text.text = {"", "[fluid=" .. name .. "] ", {"fluid-name." .. name}}
for y = -1, 3, 4 do
  for x = 0.5, 8.5, 4 do
    local plant = s.create_entity{name = "tree-plant", position = {x, y}, force = "neutral", raise_built = true}
    if plant then plant.tick_grown = game.tick + math.floor((plant.tick_grown - game.tick) / 75) end
  end
end
