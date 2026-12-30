-- 紹介の最初の 1 枚: 3 種の液を撒く施肥装置を並べる。見出しは撮影で描き足した注記。
local STATIONS = {
  {x = -16, dose = "agronet-dose", title = "Growth"},
  {x = 0, dose = "agronet-dose-advanced", title = "Concentrated"},
  {x = 16, dose = "agronet-dose-quality", title = "Quality"},
}

return {
  size = {1280, 560}, zoom = 0.8, radius = 64,
  start = 400, stop = 401,
  ticks = 430,
  build = function(surface, force, place)
    place("electric-energy-interface", 0, -24)
    for x = -16, 16, 16 do place("substation", x, -18) end
    place("roboport", 0, -14).energy = 100000000
    for _, s in ipairs(STATIONS) do
      place("substation", s.x + 5, -4)
      local port = place("agronet-fertilizer-station", s.x, 0)
      local machine = surface.find_entities_filtered{name = "agronet-fertilizer-station-machine", position = port.position}[1]
      machine.set_recipe(s.dose)
      machine.insert_fluid{name = s.dose, amount = 50}
      rendering.draw_text{surface = surface, target = {s.x, -6}, text = s.title, color = {1, 1, 1}, scale = 3,
        alignment = "center", vertical_alignment = "middle"}
    end
  end,
  at = {
    [200] = function(surface)
      for _, s in ipairs(STATIONS) do
        for x = s.x - 4, s.x + 4, 4 do
          local plant = surface.create_entity{name = "tree-plant", position = {x, 6}, force = "neutral", raise_built = true}
          if plant then plant.tick_grown = game.tick + 200 end
        end
      end
    end,
  },
  report = function(surface)
    local out = {}
    for _, port in pairs(surface.find_entities_filtered{name = "agronet-fertilizer-station"}) do
      out[#out + 1] = tostring(remote.call("agricultural-engineering", "status", port))
    end
    return table.concat(out, " ") .. " plants " .. surface.count_entities_filtered{type = "plant"}
  end,
}
