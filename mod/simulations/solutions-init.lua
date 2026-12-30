-- ヒントとコツの実演: 液を順に替えて、装置の見た目と植物の育ち方を見せる。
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
  game.simulation.camera_zoom = 0.9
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
place("roboport", -14, 2)
local device = place("agronet-fertilizer-station", -5.5, 1.5)
storage.demo = {device = device, text = label(0, -6, {"fluid-name.agronet-dose"}, 2)}
