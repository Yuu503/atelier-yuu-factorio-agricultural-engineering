-- 同じ時に、範囲の内と外へ植える。成長は同じ倍率で早回しにして、差だけを見せる。
local demo = storage.demo
if not (demo and demo.device.valid) then return end
local s = game.surfaces[1]
if game.tick % 900 == 300 then
  for _, plant in pairs(s.find_entities_filtered{type = "plant"}) do plant.destroy() end
  for y = -3, 5, 4 do
    for _, x in ipairs{-1.5, 2.5, 6.5, 13.5, 17.5, 21.5} do
      local plant = s.create_entity{name = "tree-plant", position = {x, y}, force = "neutral", raise_built = true}
      if plant then plant.tick_grown = game.tick + math.floor((plant.tick_grown - game.tick) / 75) end
    end
  end
end
if game.tick % 60 == 0 and demo.chest.get_item_count("agronet-fertilizer") < 40 then
  demo.chest.insert{name = "agronet-fertilizer", count = 60}
end
