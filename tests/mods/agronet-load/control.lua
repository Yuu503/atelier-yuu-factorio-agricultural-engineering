-- 負荷の測定。config = {装置の数, ほかのロボステーションの数, 場面}。
-- plant: 毎 tick 3 本を植える / harvest: 農業タワーが育った木を刈り続ける / deliver: 建設ロボットが材料を配り続ける
-- short: 材料がどこにも無い / dense: 装置を狭い所に重ねる / circuit: 信号でレシピを切り替え続ける / apart: 装置だけの網
local n, r, pattern = table.unpack(require("config"))
pattern = pattern or "plant"
local PERIOD = 3600  -- 回路の場面で、1 台のレシピを切り替える間隔
local STEP = pattern == "dense" and 3 or 30
local side = 32
local far = side * 30

local function place(name, x, y, extra)
  local e = {name = name, position = {x, y}, force = "player", raise_built = true}
  for k, v in pairs(extra or {}) do e[k] = v end
  return game.surfaces[1].create_entity(e)
end

script.on_init(function()
  local s = game.surfaces[1]
  game.forces.player.research_all_technologies()
  s.peaceful_mode = true
  local extra = math.max(1, math.ceil(math.sqrt(r)))
  s.request_to_generate_chunks({far / 2, far / 2}, math.ceil(far / 64) + 2)
  s.request_to_generate_chunks({far / 2, -extra * 25}, math.ceil(extra * 25 / 32) + 2)
  s.force_generate_chunk_requests()
  for _, e in pairs(s.find_entities_filtered{force = "neutral"}) do e.destroy() end
  local tiles = {}
  for x = 0, far do for y = 0, far do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end end
  s.set_tiles(tiles, false)
  s.create_global_electric_network()
  place("electric-energy-interface", -20, 20)
  if pattern ~= "apart" then place("roboport", -10, 0) end
  for i = 0, r - 1 do place("roboport", (i % extra) * 48, -40 - math.floor(i / extra) * 48) end
  storage.combinators, storage.towers = {}, {}
  if pattern == "deliver" or pattern == "circuit" or pattern == "short" then
    for x = 45, far, 90 do
      for y = 45, far, 90 do
        local hub = place("roboport", x, y)
        hub.get_inventory(defines.inventory.roboport_robot).insert{name = "construction-robot", count = 50}
        place("storage-chest", x + 2.5, y + 2.5)
        if pattern ~= "short" then
          local chest = place("infinity-chest", x - 2.5, y + 2.5)
          chest.set_infinity_container_filter(1, {name = "agronet-fertilizer", count = 100, index = 1})
          chest.set_infinity_container_filter(2, {name = "agronet-fertilizer-advanced", count = 100, index = 2})
        end
      end
    end
    -- infinity-chest は物流の箱ではないので、供給は青紫の箱へインサーターなしで入れ直す。
    if pattern ~= "short" then
      for _, chest in pairs(s.find_entities_filtered{name = "infinity-chest"}) do
        local p = chest.position
        chest.destroy()
        local provider = place("passive-provider-chest", p.x, p.y)
        provider.insert{name = "agronet-fertilizer", count = 2000}
        provider.insert{name = "agronet-fertilizer-advanced", count = 2000}
      end
    end
  end
  local red = defines.wire_connector_id.circuit_red
  for i = 0, n - 1 do
    local x, y = (i % side) * STEP + 8.5, math.floor(i / side) * STEP + 0.5
    local port = place("agronet-fertilizer-station", x, y)
    remote.call("agricultural-engineering", "set_auto", port, true)
    if port then
      local m = s.find_entity("agronet-fertilizer-station-machine", port.position)
      if pattern == "circuit" then
        local comb = place("constant-combinator", x + 2, y)
        comb.get_wire_connector(red, true).connect_to(m.get_wire_connector(red, true))
        m.get_or_create_control_behavior().circuit_set_recipe = true
        local section = comb.get_control_behavior().get_section(1) or comb.get_control_behavior().add_section()
        section.set_slot(1, {value = {type = "recipe", name = "agronet-dose", quality = "normal"}, min = 1})
        storage.combinators[#storage.combinators + 1] = section
      elseif pattern == "harvest" then
        local kind = (i % 2 == 0) and "quality" or "advanced"
        m.set_recipe("agronet-dose-" .. kind)
        m.insert{name = "agronet-fertilizer-" .. kind, count = 100}
        if kind == "advanced" then m.insert_fluid{name = "water", amount = 1000} end
      else
        m.set_recipe("agronet-dose")
        if pattern ~= "deliver" and pattern ~= "short" then m.insert{name = "agronet-fertilizer", count = 100} end
      end
    end
  end
  if pattern == "harvest" then
    for i = 0, 99 do
      local tower = place("agricultural-tower", (i % 10) * 90 + 23.5, math.floor(i / 10) * 90 + 15.5)
      if tower then storage.towers[#storage.towers + 1] = tower end
    end
  end
  storage.plants, storage.i = {}, 0
end)

script.on_event(defines.events.on_tick, function(event)
  local t = event.tick
  if pattern == "harvest" then
    -- タワーの周りに、すぐ育つ木を毎 tick 3 本。刈られる前の木は残す。
    for _ = 1, 3 do
      storage.i = storage.i + 1
      local tower = storage.towers[storage.i % #storage.towers + 1]
      local k = math.floor(storage.i / #storage.towers) % 40
      local x, y = tower.position.x - 9 + (k % 7) * 3, tower.position.y - 9 + math.floor(k / 7) * 3 + 3
      local s = tower.surface
      if not (math.abs(x - tower.position.x) < 3 and math.abs(y - tower.position.y) < 3) and s.count_entities_filtered{position = {x, y}, type = "plant"} == 0 then
        local plant = place("tree-plant", x, y)
        if plant then plant.tick_grown = t + 60 end
      end
    end
    if t % 300 == 0 then
      for _, tower in pairs(storage.towers) do
        storage.wood = (storage.wood or 0) + tower.get_output_inventory().get_item_count()
        tower.get_output_inventory().clear()
      end
    end
  else
    for _, p in pairs(storage.plants) do if p.valid then p.destroy() end end
    storage.plants = {}
    local span = pattern == "dense" and side * STEP or far - 40
    for _ = 1, 3 do
      storage.i = storage.i + 1
      local i = storage.i
      storage.plants[#storage.plants + 1] = place("tree-plant", (i * 37) % span + 4.5, (i * 101) % math.max(20, pattern == "dense" and math.ceil(n / side) * STEP or span) + 4.5)
    end
  end
  -- 1 台あたり 600 tick ごとにレシピを切り替える (毎 tick に分けて送る)。
  if pattern == "circuit" then
    local count = #storage.combinators
    for k = math.floor((t % PERIOD) * count / PERIOD) + 1, math.floor((t % PERIOD + 1) * count / PERIOD) do
      local name = math.floor(t / PERIOD) % 2 == 0 and "agronet-dose-advanced" or "agronet-dose"
      storage.combinators[k].set_slot(1, {value = {type = "recipe", name = name, quality = "normal"}, min = 1})
    end
  end
  if t == 3500 or t == 1500 then
    local st = remote.call("agricultural-engineering", "stats")
    local s = game.surfaces[1]
    log(("LOAD t%d boosted %d bonus %d upgraded %d wood %d proxies %d plants %d"):format(t, st.boosted, st.bonus, st.upgraded or 0, storage.wood or 0,
      s.count_entities_filtered{name = "item-request-proxy"}, s.count_entities_filtered{type = "plant"}))
  end
end)
if pattern == "circuit" then
  script.on_nth_tick(1800, function(event)
    local s, states, dump, robots, chests, held = game.surfaces[1], {}, 0, 0, 0, {}
    for _, port in pairs(s.find_entities_filtered{name = "agronet-fertilizer-station"}) do
      local m = s.find_entity("agronet-fertilizer-station-machine", port.position)
      local r = m.get_recipe()
      local key = remote.call("agricultural-engineering", "status", port) .. "/" .. (r and r.name:gsub("agronet%-", "") or "-")
      states[key] = (states[key] or 0) + 1
      if not m.get_inventory(defines.inventory.assembling_machine_dump).is_empty() then dump = dump + 1 end
    end
    for _, hub in pairs(s.find_entities_filtered{name = "roboport"}) do robots = robots + hub.get_inventory(defines.inventory.roboport_robot).get_item_count() end
    for _, c in pairs(s.find_entities_filtered{name = "storage-chest"}) do chests = chests + c.get_inventory(defines.inventory.chest).get_item_count() end
    log("DBG t" .. event.tick .. " " .. serpent.line(states) .. " dump " .. dump .. " idle-robots " .. robots .. " returned " .. chests)
  end)
end
