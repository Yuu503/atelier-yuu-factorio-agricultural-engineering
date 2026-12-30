-- ヒントとコツの実演: 箱の促進剤をロボットが届け、装置の範囲の植物が早く育つ。
-- コンソール命令として実行される (require は使えない)。画面なしの試験でも同じ中身を走らせるので、game.simulation は確かめてから使う。
local s = game.surfaces[1]
local force = game.forces.player
force.research_all_technologies()  -- レシピは研究で解放される
s.request_to_generate_chunks({0, 0}, 2)
s.force_generate_chunk_requests()
for _, e in pairs(s.find_entities()) do e.destroy() end
s.always_day = true
local tiles = {}
for x = -32, 31 do
  for y = -20, 19 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end
end
s.set_tiles(tiles)
force.worker_robots_speed_modifier = 2
if game.simulation then
  game.simulation.camera_position = {0, 0}
  game.simulation.camera_zoom = 0.7
end
local function place(name, x, y)
  return s.create_entity{name = name, position = {x, y}, force = force, raise_built = true}
end
local function label(x, y, text, scale)
  return rendering.draw_text{surface = s, target = {x, y}, text = text, color = {1, 1, 1}, scale = scale or 1.5,
    alignment = "center", use_rich_text = true}
end
place("electric-energy-interface", -15, -10)
place("substation", -9, -4)
place("substation", 6, -4)
local hub = place("roboport", -14, 2)
hub.energy = 100000000
hub.get_inventory(defines.inventory.roboport_robot).insert{name = "construction-robot", count = 10}
local chest = place("passive-provider-chest", -10.5, 1.5)
chest.insert{name = "agronet-fertilizer", count = 100}
local device = place("agronet-fertilizer-station", -7.5, 2.5)
s.find_entities_filtered{name = "agronet-fertilizer-station-machine", position = device.position}[1].set_recipe("agronet-dose")
remote.call("agricultural-engineering", "set_auto", device, true)
label(-10.5, 0, {"agronet-demo.chest"})
label(3, -7, {"agronet-demo.inside"}, 1.8)
label(17, -7, {"agronet-demo.outside"}, 1.8)
rendering.draw_line{surface = s, from = {8.5, -6}, to = {8.5, 8}, color = {0.4, 0.8, 0.3}, width = 4}
storage.demo = {chest = chest, device = device}
