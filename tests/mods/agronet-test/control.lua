-- 確かめること: 網の中だけ働く、自動配送で材料が届く、インサーターと水で上位の段が動く、収穫が早まり増える、撤去。
local units = require("units")
local function surface() return game.surfaces.nauvis end
local function place(name, x, y, direction)
  local e = assert(surface().create_entity{name = name, position = {x, y}, force = "player", direction = direction, raise_built = true}, name)
  -- 置いた時点では自動配送がオフなので、試験の装置はオンにする。
  if name == "agronet-fertilizer-station" then remote.call("agricultural-engineering", "set_auto", e, true) end
  return e
end
local function check(name, ok, detail) log(("TEST %s %s %s"):format(ok and "ok" or "NG", name, detail or "")) end
local function plants(x, y, r) return surface().find_entities_filtered{type = "plant", area = {{x - r, y - r}, {x + r, y + r}}} end
local function status(port) return remote.call("agricultural-engineering", "status", port) end
local function machine(port) return surface().find_entity("agronet-fertilizer-station-machine", port.position) end
local function input(port, name) return machine(port).get_inventory(defines.inventory.crafter_input).get_item_count(name) end

local function power(x, y) place("electric-energy-interface", x, y - 8) place("substation", x, y - 6) end
local function tower(x, y)
  local t = place("agricultural-tower", x, y)
  t.get_inventory(defines.inventory.agricultural_tower_input or 2).insert{name = "tree-seed", count = 30}
  return t
end
-- ロボステーション 1 台の網: 物流と建設のロボット、肥料の供給箱、収納箱。
local function network(x, y, fertilizer)
  local port = place("roboport", x, y)
  port.insert{name = "logistic-robot", count = 10}
  port.insert{name = "construction-robot", count = 10}
  place("substation", x, y - 4)
  if fertilizer then place("passive-provider-chest", x - 8.5, y - 0.5).insert{name = fertilizer, count = 200} end
end

script.on_init(function()
  local s = surface()
  s.always_day = true
  -- 研究前は作れず、研究すると解放される。結果は画面なしの実行で出す。
  local station = game.forces.player.recipes["agronet-fertilizer-station"]
  local locked = not station.enabled
  game.forces.player.research_all_technologies()
  storage.research_ok = locked and station.enabled
  s.request_to_generate_chunks({200, 0}, 10) s.force_generate_chunk_requests()
  for _, e in pairs(s.find_entities_filtered{area = {{-60, -60}, {460, 60}}}) do e.destroy() end
  local tiles = {}
  for x = -60, 459 do for y = -60, 99 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end end
  s.set_tiles(tiles)

  -- A: 網の中、自動配送。
  power(0, 0) network(0, -14, "agronet-fertilizer")
  storage.a = place("agronet-fertilizer-station", -5.5, 0.5)
  storage.bare = place("agronet-fertilizer-station", 250.5, 30.5)
  machine(storage.a).set_recipe("agronet-dose")
  -- F: 上位の段。自動配送を切り、インサーターと水のパイプで入れる。
  power(60, 0) network(60, -14)
  storage.f = place("agronet-fertilizer-station", 60, 0)
  remote.call("agricultural-engineering", "set_auto", storage.f, false)
  machine(storage.f).set_recipe("agronet-dose-advanced")
  place("infinity-pipe", 58.5, 0.5).set_infinity_pipe_filter{name = "water", percentage = 1}
  place("wooden-chest", 60.5, 3.5).insert{name = "agronet-fertilizer-advanced", count = 100}
  place("fast-inserter", 60.5, 2.5, defines.direction.south)
  place("substation", 63, 3)
  -- B: ロボステーションにつながらない装置。材料は手で入れる。
  power(150, 0)
  storage.b = place("agronet-fertilizer-station", 145, 0)
  machine(storage.b).set_recipe("agronet-dose")
  machine(storage.b).insert{name = "agronet-fertilizer", count = 50}
  -- E: 装置 2 台だけの網。
  power(200, 0) power(220, 0)
  storage.e = {}
  for i, x in ipairs{205, 225} do
    storage.e[i] = place("agronet-fertilizer-station", x, 0)
    machine(storage.e[i]).set_recipe("agronet-dose")
    machine(storage.e[i]).insert{name = "agronet-fertilizer", count = 50}
  end
  -- C: 農場ステーションと装置。D: 装置の無い農場ステーション。ステーションは装置に施肥の準備ができてから建てる。
  power(300, -12) place("substation", 300, -3)
  local c = machine(place("agronet-fertilizer-station", 300.5, 4.5))
  c.set_recipe("agronet-dose")
  c.insert{name = "agronet-fertilizer", count = 200}
  local q = machine(place("agronet-fertilizer-station", 295.5, 4.5))
  q.set_recipe("agronet-dose-quality")
  q.insert{name = "agronet-fertilizer-quality", count = 200}
  units.init()
  -- 版を上げた後の読み込み (Test-Network.ps1) で、描き直されることを range-frames と art で確かめる。
  rendering.clear("agricultural-engineering")
end)

local function farms()
  for _, x in ipairs{300, 400} do
    power(x, -12)
    local farm = place("agrobot-station-small", x, 0)
    place("substation", x, -3)
    farm.insert{name = "construction-robot", count = 50}
    place("passive-provider-chest", x - 2.5, 0.5).insert{name = "tree-seed", count = 200}
    place("storage-chest", x + 2.5, 0.5)
  end
end

-- 回路: 信号でレシピを切り替える、条件で止める、設計図で配線と設定が残る。
local function circuit_steps(t)
  local s, red = surface(), defines.wire_connector_id.circuit_red
  if t == 2000 then
    local dev = s.create_entity{name = "agronet-fertilizer-station", position = {200.5, 60.5}, force = "player", raise_built = true}
    local low = s.find_entity("agronet-fertilizer-station-machine", dev.position)
    s.create_entity{name = "substation", position = {195, 61}, force = "player"}
    s.create_entity{name = "electric-energy-interface", position = {192, 61}, force = "player"}
    local hub = s.create_entity{name = "roboport", position = {185, 60}, force = "player"}
    hub.get_inventory(defines.inventory.roboport_robot).insert{name = "construction-robot", count = 20}
    s.create_entity{name = "storage-chest", position = {190.5, 55.5}, force = "player"}
    local comb = s.create_entity{name = "constant-combinator", position = {200.5, 63.5}, force = "player"}
    check("circuit-wire", comb.get_wire_connector(red, true).connect_to(low.get_wire_connector(red, true)))
    low.get_or_create_control_behavior().circuit_set_recipe = true
    storage.circuit = {low = low, comb = comb}
  end
  local c = storage.circuit
  if not c then return end
  local low = c.low
  local function signal(name)
    local behavior = c.comb.get_control_behavior()
    local section = behavior.get_section(1) or behavior.add_section()
    section.set_slot(1, {value = {type = "recipe", name = name, quality = "normal"}, min = 1})
  end
  local function recipe() local r = low.get_recipe() return r and r.name end
  local function held(id)
    local inventory, found = low.get_inventory(id), {}
    for i = 1, inventory and #inventory or 0 do
      if inventory[i].valid_for_read then found[#found + 1] = inventory[i].name .. " " .. inventory[i].count end
    end
    return "[" .. table.concat(found, ",") .. "]"
  end
  if t == 2002 then signal("agronet-dose")
  elseif t == 2006 then
    check("circuit-recipe", recipe() == "agronet-dose", tostring(recipe()))
    low.insert{name = "agronet-fertilizer", count = 30}
  elseif t == 2300 then
    c.before = low.get_fluid_count("agronet-dose")
    signal("agronet-dose-advanced")
  elseif t == 3200 then
    check("circuit-switch", recipe() == "agronet-dose-advanced", tostring(recipe()) .. " dump " .. held(defines.inventory.assembling_machine_dump))
    check("circuit-switch-returned", s.find_entities_filtered{name = "storage-chest", position = {190.5, 55.5}}[1].get_item_count("agronet-fertilizer") > 0, "doses lost " .. c.before)
    low.insert{name = "agronet-fertilizer-advanced", count = 10}
    low.insert_fluid{name = "water", amount = 500}
  elseif t == 3400 then
    check("circuit-switch-works", low.get_fluid_count("agronet-dose-advanced") > 0, low.get_fluid_count("agronet-dose-advanced"))
    local behavior = low.get_control_behavior()
    behavior.circuit_enable_disable = true
    behavior.circuit_condition = {first_signal = {type = "virtual", name = "signal-A"}, comparator = ">", constant = 0}
  elseif t == 3406 then
    check("circuit-disabled", low.get_control_behavior().disabled, tostring(low.status))
    local inv = game.create_inventory(1)
    local stack = inv[1]
    stack.set_stack{name = "blueprint"}
    stack.create_blueprint{surface = s, force = "player", area = {{198, 58}, {203, 65}}}
    local ghosts = stack.build_blueprint{surface = s, force = "player", position = {220.5, 61.5}, build_mode = defines.build_mode.forced}
    local port
    for _, g in pairs(ghosts) do if g.valid and g.ghost_name == "agronet-fertilizer-station" then port = g end end
    check("blueprint-has-both", #ghosts == 3 and port ~= nil, #ghosts .. " ghosts")
    local _, built = port.revive{raise_revive = true}
    local m = built and s.find_entity("agronet-fertilizer-station-machine", built.position)
    local b = m and m.get_control_behavior()
    local wires = m and #m.get_wire_connector(red, true).connections or -1
    check("blueprint-circuit", b and b.circuit_set_recipe and b.circuit_enable_disable and wires == 1, "wires " .. wires)
    -- 建設ロボットに建てさせる (利用者の操作の経路)。
    local alone = s.create_entity{name = "entity-ghost", inner_name = "agronet-fertilizer-station-machine", position = {240.5, 71.5}, force = "player"}
    alone.revive{raise_revive = true}
    check("no-orphan-half", s.find_entity("agronet-fertilizer-station-machine", {240.5, 71.5}) == nil)
    local store = s.find_entities_filtered{name = "storage-chest", position = {190.5, 55.5}}[1]
    store.insert{name = "agronet-fertilizer-station", count = 3}
    store.insert{name = "constant-combinator", count = 3}
    stack.build_blueprint{surface = s, force = "player", position = {205.5, 71.5}, build_mode = defines.build_mode.forced}
    c.store = store
    inv.destroy()
  elseif t == 5000 then
    local port = s.find_entities_filtered{name = "agronet-fertilizer-station", area = {{202, 66}, {209, 77}}}[1]
    local m = port and s.find_entity("agronet-fertilizer-station-machine", port.position)
    local b = m and m.get_control_behavior()
    local wires = m and #m.get_wire_connector(red, true).connections or -1
    local used = 3 - c.store.get_item_count("agronet-fertilizer-station")
    local left = s.count_entities_filtered{name = "entity-ghost", area = {{202, 66}, {209, 77}}}
    check("robot-blueprint", b and b.circuit_set_recipe and wires == 1 and used == 1 and left == 0,
      "built " .. tostring(port ~= nil) .. " wires " .. wires .. " items used " .. used .. " ghosts left " .. left)
    storage.circuit = nil
  end
end

script.on_event(defines.events.on_tick, function(event)
  local t = event.tick
  circuit_steps(t)
  units.tick(t)
  if t == 1800 then
    check("no-recipe-on-place", machine(storage.bare).get_recipe() == nil and status(storage.bare) ~= "working", status(storage.bare))
    check("auto-delivered", input(storage.a, "agronet-fertilizer") > 0 or status(storage.a) == "working",
      "input " .. input(storage.a, "agronet-fertilizer") .. " " .. status(storage.a))
    local left = surface().find_entities_filtered{name = "wooden-chest"}[1].get_item_count("agronet-fertilizer-advanced")
    check("inserter-fed", left < 100, "left in chest " .. left)
    local m = machine(storage.f)
    local before = m.direction
    local turned = m.rotate()
    check("not-rotatable", not turned and m.direction == before, tostring(turned) .. " " .. m.direction)
    local full = machine(storage.e[1]).get_fluid_count("agronet-dose")
    check("buffer", full >= 49 and full <= 50 and machine(storage.e[1]).get_output_inventory().is_empty(), "fluid " .. full)
    check("advanced-ready", status(storage.f) == "working", status(storage.f))
    check("status", status(storage.a) == "working" and status(storage.b) == "not-connected" and status(storage.e[1]) == "not-connected",
      status(storage.a) .. " " .. status(storage.b) .. " " .. status(storage.e[1]))
    tower(-2.5, 0.5) tower(147.5, 0.5) tower(202.5, 0.5) tower(63.5, -1.5)
    farms()
  elseif t == 6000 then
    local function longest(x, y)
      local max, n = 0, 0
      for _, p in pairs(plants(x, y, 11)) do n = n + 1 max = math.max(max, p.tick_grown) end
      return max, n
    end
    local a, na = longest(-2.5, 0.5)
    local b, nb = longest(147.5, 0.5)
    local f, nf = longest(63.5, -1.5)
    check("tower-planted", na > 10 and nb > 10 and nf > 10, na .. " " .. nb .. " " .. nf)
    check("faster", f < a - 800 and a < b - 5000, f .. " < " .. a .. " < " .. b)
    local ex = machine(storage.e[1]).get_fluid_count("agronet-dose")
    local unused = #plants(202.5, 0.5, 11) > 10 and longest(202.5, 0.5) > b - 3000
    check("pair-unused", unused and ex > 0, "doses " .. ex)
    log("TEST stats " .. serpent.line(remote.call("agricultural-engineering", "stats")))
  elseif t == 34000 then
    local function count(name, at, what)
      local n = 0
      for _, e in pairs(surface().find_entities_filtered{name = name, position = at}) do n = e.get_item_count(what) end
      return n
    end
    local none = count("agricultural-tower", {147.5, 0.5}, "wood")
    local a, f = count("agricultural-tower", {-2.5, 0.5}, "wood"), count("agricultural-tower", {63.5, -1.5}, "wood")
    check("tower-harvest-earlier", a > 0 and none == 0, a .. " vs " .. none)
    local stats = remote.call("agricultural-engineering", "stats")
    check("bonus", stats.bonus > 0 and f > a, "bonus " .. stats.bonus .. " tower " .. f .. " vs " .. a)
    local c, d = count("storage-chest", {302.5, 0.5}, "wood"), count("storage-chest", {402.5, 0.5}, "wood")
    local high = 0
    for _, chest in pairs(surface().find_entities_filtered{name = "storage-chest", position = {302.5, 0.5}}) do
      for _, item in pairs(chest.get_inventory(defines.inventory.chest).get_contents()) do
        if item.name == "wood" and item.quality ~= "normal" then high = high + item.count end
      end
    end
    local frames, alt = 0, 0
    for _, o in pairs(rendering.get_all_objects("agricultural-engineering")) do
      if o.type == "rectangle" then frames = frames + 1 end
      if o.only_in_alt_mode and o.type == "rectangle" then alt = alt + 1 end
    end
    local devices = 0
    for _ in pairs(surface().find_entities_filtered{name = "agronet-fertilizer-station"}) do devices = devices + 1 end
    local bare = surface().find_entities_filtered{name = "agronet-fertilizer-station", position = {250.5, 30.5}}[1]
    local ghost = surface().create_entity{name = "entity-ghost", inner_name = "agronet-fertilizer-station", position = {270.5, 30.5}, force = "player",
      tags = {["agronet-recipe"] = "agronet-dose", ["agronet-quality"] = "uncommon", ["agronet-auto"] = false}}
    local _, built = ghost.revive{raise_revive = true}
    local m = built and surface().find_entity("agronet-fertilizer-station-machine", built.position)
    local recipe, grade
    if m then recipe, grade = m.get_recipe() end
    check("blueprint-tags", recipe and recipe.name == "agronet-dose" and grade.name == "uncommon"
      and remote.call("agricultural-engineering", "get_auto", built) == false, recipe and (recipe.name .. " " .. grade.name) or "no recipe")
    if built then built.destroy{raise_destroy = true} end
    local shown = {}
    for _, o in pairs(rendering.get_all_objects("agricultural-engineering")) do
      if o.type ~= "rectangle" and o.visible then
        local key = o.type == "sprite" and o.sprite or o.animation
        shown[key] = (shown[key] or 0) + 1
      end
    end
    check("art", (shown["agronet-arms"] or 0) > 0 and shown["agronet-arms"] == shown["agronet-spray"]
      and (shown["agronet-idle"] or 0) + shown["agronet-arms"] == devices, serpent.line(shown))
    check("range-frames", frames == devices and alt == devices and devices > 0, frames .. " frames, " .. devices .. " devices")
    check("quality", high > 0 and stats.upgraded > 0, "quality wood " .. high .. " of " .. c .. ", upgraded " .. tostring(stats.upgraded))
    check("station-harvest-earlier", c > 0 and d == 0, c .. " vs " .. d)
    -- 建設ロボットに撤去させる: 工場も消え、材料は収納箱へ。
    place("storage-chest", -6.5, -13.5)
    -- 水の無い上位のレシピにすると、入れた材料は使われずに残る。
    remote.call("agricultural-engineering", "set_auto", storage.a, false)
    machine(storage.a).set_recipe("agronet-dose-advanced")
    machine(storage.a).insert{name = "agronet-fertilizer-advanced", count = 5}
    storage.a_at, storage.a_had = storage.a.position, input(storage.a, "agronet-fertilizer-advanced")
    storage.a.order_deconstruction("player")
  elseif t == 36000 then
    local back = 0
    for _, e in pairs(surface().find_entities_filtered{name = "storage-chest", position = {-6.5, -13.5}}) do back = e.get_item_count("agronet-fertilizer-advanced") end
    check("removed-by-robot", not storage.a.valid and not surface().find_entity("agronet-fertilizer-station-machine", storage.a_at))
    check("material-returned", storage.a_had > 0 and back >= storage.a_had, back .. " of " .. storage.a_had)
    local at = storage.b.position
    surface().find_entity("agronet-fertilizer-station-machine", at).destroy{raise_destroy = true}
    check("removed-by-machine", not storage.b.valid)
    log("TEST done")
  end
end)

script.on_nth_tick(7, function()
  if storage.research_ok == nil then return end
  log("TEST " .. (storage.research_ok and "ok" or "NG") .. " research-unlocks-recipes")
  storage.research_ok = nil
end)
