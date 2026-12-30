-- 紹介の動く画像: ロボットが成長促進剤を届け、範囲の内に植えた木が外より早く育つ。
-- 内と外は同時に植え、同じ倍率で早回しする。範囲の枠と見出しは、撮影で描き足した注記。
return {
  size = {960, 576}, zoom = 0.6, radius = 64, position = {4, 0},
  start = 60, stop = 1140, every = 9,
  ticks = 1200,
  build = function(surface, force, place)
    force.worker_robots_speed_modifier = 2
    place("electric-energy-interface", -4, -30)
    place("substation", -4, -24)
    place("substation", -4, -11)
    place("substation", -1, -4)
    local hub = place("roboport", -10, -6)
    hub.energy = 100000000
    hub.get_inventory(defines.inventory.roboport_robot).insert{name = "construction-robot", count = 10}
    place("passive-provider-chest", -11.5, 0.5).insert{name = "agronet-fertilizer", count = 100}
    local port = place("agronet-fertilizer-station", -4, 0)
    surface.find_entities_filtered{name = "agronet-fertilizer-station-machine", position = port.position}[1].set_recipe("agronet-dose")
    remote.call("agricultural-engineering", "set_auto", port, true)
    rendering.draw_rectangle{surface = surface, color = {0.5, 0.8, 0.4}, width = 4, filled = false,
      left_top = {-20, -14}, right_bottom = {12, 14}}
    for x, title in pairs{[-4] = "In range", [20] = "Out of range"} do
      rendering.draw_text{surface = surface, target = {x, -13}, text = title, color = {1, 1, 1}, scale = 3,
        alignment = "center", vertical_alignment = "middle"}
    end
  end,
  at = {
    [180] = function(surface)
      for y = -6, 6, 6 do
        for _, x in ipairs{1, 5, 9, 16, 20, 24} do
          local plant = surface.create_entity{name = "tree-plant", position = {x, y}, force = "neutral", raise_built = true}
          if plant then plant.tick_grown = game.tick + math.floor((plant.tick_grown - game.tick) / 45) end
        end
      end
    end,
  },
  report = function(surface)
    local port = surface.find_entities_filtered{name = "agronet-fertilizer-station"}[1]
    local inside, outside = 0, 0
    for _, plant in pairs(surface.find_entities_filtered{type = "plant"}) do
      local left = math.max(0, plant.tick_grown - game.tick)
      if plant.position.x < 12 then inside = math.max(inside, left) else outside = math.max(outside, left) end
    end
    return tostring(remote.call("agricultural-engineering", "status", port)) .. " left " .. inside .. " / " .. outside
  end,
}
