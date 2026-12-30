-- 画面で触る地図。西: 施肥装置つきの農業タワー。東: 装置の無いタワー (比較)。南: 大型農場ステーション + 施肥装置。
local function surface() return game.surfaces.nauvis end
local function place(name, x, y)
  local e = assert(surface().create_entity{name = name, position = {x, y}, force = "player", raise_built = true}, name)
  if name == "agronet-fertilizer-station" then remote.call("agricultural-engineering", "set_auto", e, true) end
  return e
end
local function provider(x, y, name, count) place("passive-provider-chest", x, y).insert{name = name, count = count} end

local function equip(character)
  local armor = character.get_inventory(defines.inventory.character_armor)[1]
  armor.set_stack{name = "mech-armor"}
  for _, name in ipairs{"fusion-reactor-equipment", "exoskeleton-equipment", "personal-roboport-mk2-equipment",
    "battery-mk2-equipment"} do armor.grid.put{name = name} end
  for _, e in ipairs{{"construction-robot", 50}, {"agronet-fertilizer-station", 10}, {"agronet-fertilizer", 200}, {"agronet-fertilizer-advanced", 100}, {"sulfur", 100}, {"agronet-fertilizer-quality", 100}, {"carbon", 100}, {"spoilage", 200},
    {"agricultural-tower", 5}, {"agrobot-station-large", 3}, {"roboport", 5}, {"logistic-robot", 100}, {"passive-provider-chest", 10},
    {"storage-chest", 10}, {"tree-seed", 200}, {"substation", 20}, {"inserter", 10}, {"transport-belt", 100},
    {"assembling-machine-3", 2}, {"deconstruction-planner", 1}, {"pipe", 100}, {"offshore-pump", 2}} do
    character.insert{name = e[1], count = e[2]}
  end
  -- 画面の確認用: 小型ステーション (端子の位置) と伝説の装置 (下半分を手で掘る)。
  character.insert{name = "agrobot-station-small", count = 3}
  -- 公開前の確認表 (docs/screen-check-release.md) 用。
  character.insert{name = "constant-combinator", count = 5}
  character.insert{name = "agrobot-station-large", quality = "uncommon", count = 1}
  character.insert{name = "upgrade-planner", count = 1}
  character.insert{name = "blueprint", count = 1}
  character.insert{name = "agronet-fertilizer-station", quality = "legendary", count = 2}
end

script.on_init(function()
  if remote.interfaces["freeplay"] then
    remote.call("freeplay", "set_skip_intro", true)
    remote.call("freeplay", "set_disable_crashsite", true)
  end
  local s = surface()
  game.forces.player.research_all_technologies()
  s.peaceful_mode, s.always_day = true, true
  game.speed = 4
  storage.done = {}
  s.request_to_generate_chunks({0, 0}, 5) s.force_generate_chunk_requests()
  for _, e in pairs(s.find_entities_filtered{area = {{-90, -60}, {90, 100}}}) do e.destroy() end
  local tiles = {}
  for x = -90, 89 do for y = -60, 99 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end end
  s.set_tiles(tiles)
  s.create_global_electric_network()
  place("electric-energy-interface", -4, -8)

  local hub = place("roboport", -30, -16)
  hub.insert{name = "logistic-robot", count = 20}
  hub.insert{name = "construction-robot", count = 20}
  provider(-34.5, -13.5, "agronet-fertilizer-advanced", 500)
  provider(-33.5, -13.5, "agronet-fertilizer", 200)
  place("storage-chest", -32.5, -13.5)  -- 建設範囲が南の畑に重なるので、刈った物の置き場が要る
  local west = place("agronet-fertilizer-station", -25.5, 0.5)
  surface().find_entity("agronet-fertilizer-station-machine", west.position).set_recipe("agronet-dose-advanced")
  for _, x in ipairs{-29.5, 30.5} do
    place("agricultural-tower", x, 0.5).get_inventory(defines.inventory.agricultural_tower_input or 2).insert{name = "tree-seed", count = 100}
  end

  place("infinity-pipe", -27.5, 0.5).set_infinity_pipe_filter{name = "water", percentage = 1}  -- 西の装置は散水もする

  storage.farm = place("agrobot-station-large", 0, 50)
  storage.farm.insert{name = "construction-robot", count = 100}
  storage.farm.insert{name = "logistic-robot", count = 20}
  storage.seeds = place("passive-provider-chest", -5.5, 50.5)
  storage.seeds.insert{name = "tree-seed", count = 480}
  place("storage-chest", 5.5, 50.5)
  provider(-5.5, 47.5, "agronet-fertilizer", 1000)
  local south = place("agronet-fertilizer-station", 6.5, 47.5)
  surface().find_entity("agronet-fertilizer-station-machine", south.position).set_recipe("agronet-dose")
  -- 南の畑の西側: 品質の施肥 (成長の施肥と重なる)。
  provider(-5.5, 53.5, "agronet-fertilizer-quality", 500)
  local q = place("agronet-fertilizer-station", -8.5, 47.5)
  surface().find_entity("agronet-fertilizer-station-machine", q.position).set_recipe("agronet-dose-quality")
  log("CHECK ready")
end)

script.on_event(defines.events.on_tick, function(event)
  for _, player in pairs(game.connected_players) do
    if not storage.done[player.index] and player.character then
      storage.done[player.index] = true
      player.character.teleport{0, 12}
      equip(player.character)
      player.print("速度は 4 倍。西は上位の施肥装置 (水のパイプつき) と農業タワー、東は装置の無いタワー、南は大型農場ステーション (中央の 32x32 だけ施肥。装置は上半分が網、下半分が肥料の箱)。/agronet で肥料を使った本数を表示します。")
    end
  end
  if event.tick % 1800 == 0 and storage.seeds.valid then
    local have = storage.seeds.get_item_count("tree-seed")
    if have < 200 then storage.seeds.insert{name = "tree-seed", count = 480 - have} end
  end
  if event.tick % 3600 == 0 then log("CHECK " .. event.tick .. " " .. serpent.line(remote.call("agricultural-engineering", "stats"))) end
end)

commands.add_command("agronet", "肥料を使った本数", function(c)
  if c.player_index then game.get_player(c.player_index).print(serpent.line(remote.call("agricultural-engineering", "stats"))) end
end)

-- Undo の内容と、その後の装置と ghost の位置 (不具合を調べる用のログ)。
script.on_event(defines.events.on_undo_applied, function(event)
  for _, a in pairs(event.actions) do
    log("UNDO " .. a.type .. " " .. tostring(a.target and a.target.name) .. " " .. serpent.line(a.target and a.target.position))
  end
  for _, e in pairs(game.surfaces[1].find_entities_filtered{name = {"agronet-fertilizer-station", "agronet-fertilizer-station-machine", "entity-ghost"}}) do
    local name = e.name == "entity-ghost" and "ghost:" .. e.ghost_name or e.name
    if name:find("agronet") then log("UNDO after " .. name .. " " .. serpent.line(e.position)) end
  end
end)

-- 装置ごとの状態と施肥した本数 (ログ用)。
script.on_nth_tick(3599, function()
  for _, port in pairs(game.surfaces[1].find_entities_filtered{name = "agronet-fertilizer-station"}) do
    local m = game.surfaces[1].find_entities_filtered{name = "agronet-fertilizer-station-machine", position = port.position}[1]
    if not m then log("CHECKDEV no machine half") goto continue end
    local r, held = m.get_recipe(), 0
    for _, n in pairs(m.get_fluid_contents()) do held = held + n end
    log(("CHECKDEV %.1f,%.1f %s %s doses %d energy %d"):format(port.position.x, port.position.y, remote.call("agricultural-engineering", "status", port) or "?",
      r and r.name or "-", math.floor(held), math.floor(port.energy)))
    ::continue::
  end
end)
