-- 1 回の操作ごとに、減った回数まで確かめる試験 (独立レビュー rev-20261229-agn1 の見逃し)。
local STATION, MACHINE = "agronet-fertilizer-station", "agronet-fertilizer-station-machine"
local function surface() return game.surfaces.nauvis end
local function check(name, ok, detail) log(("TEST %s %s %s"):format(ok and "ok" or "NG", name, detail or "")) end
local function call(...) return remote.call("agricultural-engineering", ...) end
local function place(name, x, y, quality)
  local e = assert(surface().create_entity{name = name, position = {x, y}, force = "player", quality = quality, raise_built = true}, name)
  -- 置いた時点では自動配送がオフなので、試験の装置はオンにする。
  if name == STATION then call("set_auto", e, true) end
  return e
end
local function machines(x, y) return surface().find_entities_filtered{name = MACHINE, position = {x, y}} end
local function machine(port) return machines(port.position.x, port.position.y)[1] end
local function doses(list)
  local n = 0
  for _, port in ipairs(list) do n = n + machine(port).get_fluid_count("agronet-dose") end
  return n
end

local units = {}

function units.init()
  for name, weight in pairs{["agronet-fertilizer"] = 1000, ["agronet-fertilizer-advanced"] = 2000, ["agronet-fertilizer-quality"] = 2000,
    [STATION] = 100000, ["agrobot-station-small"] = 50000, ["agrobot-station-medium"] = 100000, ["agrobot-station-large"] = 200000} do
    check("weight-" .. name, prototypes.item[name].weight == weight, prototypes.item[name].weight)
  end
  local u = {}
  storage.units = u
  place("electric-energy-interface", 93, 58)
  for _, at in ipairs{{93, 66}, {108, 66}, {86, 76}, {108, 76}, {100, 71}} do place("substation", at[1], at[2]) end
  local hub = place("roboport", 100, 75)
  hub.insert{name = "logistic-robot", count = 10}
  hub.insert{name = "construction-robot", count = 10}
  place("passive-provider-chest", 91.5, 74.5).insert{name = "agronet-fertilizer", count = 200}
  place("passive-provider-chest", 94.5, 74.5).insert{name = "agronet-fertilizer", count = 50, quality = "uncommon"}
  u.store = place("storage-chest", 110.5, 74.5)
  u.a, u.b, u.off = place(STATION, 90.5, 62.5), place(STATION, 96.5, 62.5), place(STATION, 108.5, 62.5)
  for _, port in ipairs{u.a, u.b, u.off} do machine(port).set_recipe("agronet-dose") end
  call("set_auto", u.off, false)
  u.q = place(STATION, 108.5, 80.5)
  machine(u.q).set_recipe("agronet-dose", "uncommon")
  -- 伝説の装置: 置いた場合と、建設ロボットが下半分を先に建てた場合。
  u.gold = place(STATION, 84.5, 80.5, "legendary")
  local ghosts = {}
  for i, name in ipairs{STATION, MACHINE} do
    ghosts[i] = surface().create_entity{name = "entity-ghost", inner_name = name, position = {84.5, 90.5}, force = "player", quality = "legendary"}
  end
  ghosts[2].revive{raise_revive = true}
  local _, port = ghosts[1].revive{raise_revive = true}
  u.gold2 = port
end

local function plant(x, y, list)
  local before = doses(list)
  local tree = place("tree-plant", x, y)
  local spent = before - doses(list)
  tree.destroy()
  return spent, before
end

function units.tick(t)
  local u = storage.units
  local all = u and {u.a, u.b, u.off}
  if t == 1850 then
    for name, port in pairs{placed = u.gold, ["robot-first"] = u.gold2} do
      local found = machines(port.position.x, port.position.y)
      check("quality-station-" .. name, #found == 1 and found[1].quality.name == "legendary", #found .. " halves")
    end
    local q = machine(u.q)
    check("quality-recipe", q.get_fluid_count("agronet-dose") > 0, "doses " .. q.get_fluid_count("agronet-dose"))
    local proxy = machine(u.off).item_request_proxy
    check("auto-off", machine(u.off).get_inventory(defines.inventory.crafter_input).get_item_count() == 0 and proxy == nil)
    local spent, before = plant(93.5, 62.5, all)
    check("stacked-spends-one", before >= 2 and doses{u.a} > 0 and doses{u.b} > 0 and math.abs(spent - 1) < 0.01, spent .. " of " .. before)
    check("range-inside", math.abs(plant(74.5, 62.5, all) - 1) < 0.01)
    check("range-outside", plant(73.5, 62.5, all) == 0)
    call("set_auto", u.a, false)
    call("paste", machine(u.a), machine(u.b))
    check("paste-auto", call("get_auto", u.b) == false)
    call("set_auto", u.a, true) call("set_auto", u.b, true)
    local force = game.forces.player
    local function highest()
      local seen = {}
      for _ = 1, 500 do seen[call("raise", "normal", "player", 1)] = true end
      return seen
    end
    force.lock_quality("rare")
    local locked = highest()
    force.unlock_quality("rare")
    local open = highest()
    check("quality-unlocked-only", locked.uncommon and table_size(locked) == 1 and open.rare, serpent.line(locked) .. " / " .. serpent.line(open))
    local low = machine(u.a)
    local comb = place("constant-combinator", 90.5, 59.5)
    comb.get_wire_connector(defines.wire_connector_id.circuit_red, true).connect_to(low.get_wire_connector(defines.wire_connector_id.circuit_red, true))
    local behavior = low.get_or_create_control_behavior()
    behavior.circuit_enable_disable = true
    behavior.circuit_condition = {first_signal = {type = "virtual", name = "signal-A"}, comparator = ">", constant = 0}
  elseif t == 1870 then
    local spent, before = plant(79.5, 62.5, all)
    check("disabled-unused", machine(u.a).get_control_behavior().disabled and before > 0 and spent == 0, spent)
    machine(u.a).get_control_behavior().circuit_enable_disable = false
  elseif t == 1880 then
    check("enabled-again", math.abs(plant(79.5, 62.5, all) - 1) < 0.01)
    for _, e in pairs(surface().find_entities_filtered{name = "electric-energy-interface", position = {93, 58}}) do e.destroy() end
  elseif t == 2060 then
    local spent, before = plant(93.5, 62.5, all)
    check("unpowered-unused", surface().find_entities_filtered{name = STATION .. "-power", position = u.a.position}[1].energy == 0 and before > 0 and spent == 0, "spent " .. spent)
    place("electric-energy-interface", 93, 58)
  elseif t == 2500 then
    u.gold_at = u.gold.position
    u.gold.order_deconstruction("player")
    local at = u.gold2.position
    machine(u.gold2).destroy{raise_destroy = true}
    check("quality-removed-by-machine", not u.gold2.valid and #machines(at.x, at.y) == 0)
  elseif t == 3000 then
    -- Undo は画面なしでは起こせないので、戻る ghost を同じ形で置いて、組を揃える処理を呼ぶ。
    local port = u.b
    u.undo_at = port.position
    call("set_auto", port, false)
    u.undo_tags = machine(port).get_recipe().name
    machine(port).destroy{raise_destroy = true}
    surface().create_entity{name = "entity-ghost", inner_name = MACHINE, position = u.undo_at, force = "player"}
    call("restore", surface().index, u.undo_at, game.forces.enemy.index)  -- CDX40-03: 別の勢力の Undo では戻さない
    check("undo-other-force", not surface().find_entities_filtered{position = u.undo_at, ghost_name = STATION}[1])
    call("restore", surface().index, u.undo_at)
    local ghost = surface().find_entities_filtered{position = u.undo_at, ghost_name = STATION}[1]
    check("undo-bottom", ghost and ghost.tags["agronet-auto"] == false and ghost.tags["agronet-recipe"] == u.undo_tags, serpent.line(ghost and ghost.tags))
    if ghost then
      local _, built = ghost.revive{raise_revive = true}
      local found = machines(u.undo_at.x, u.undo_at.y)
      check("undo-rebuilt", built and #found == 1 and found[1].get_recipe() and call("get_auto", built) == false
        and surface().count_entities_filtered{position = u.undo_at, ghost_name = MACHINE} == 0, #found .. " halves")
      u.b = built
    end
  elseif t == 3010 then
    local at = u.b.position
    u.b.destroy{raise_destroy = true}
    surface().create_entity{name = "entity-ghost", inner_name = STATION, position = at, force = "player"}
    call("restore", surface().index, at)
    local ghost = surface().find_entities_filtered{position = at, ghost_name = STATION}[1]
    check("undo-top", ghost and ghost.tags["agronet-recipe"] == "agronet-dose", serpent.line(ghost and ghost.tags))
    ghost.destroy()
  elseif t == 3020 then
    -- 見えない下半分の ghost が残っていても、重なった上半分の ghost を作らない。
    local function lower(x, y) return surface().count_entities_filtered{position = {x, y}, ghost_name = MACHINE} end
    local function upper(x, y) return surface().count_entities_filtered{position = {x, y}, ghost_name = STATION} end
    local function ghost(name, x, y) return surface().create_entity{name = "entity-ghost", inner_name = name, position = {x, y}, force = "player"} end
    local first = place(STATION, 90.5, 92.5)
    machine(first).destroy{raise_destroy = true}
    ghost(MACHINE, 90.5, 92.5)
    call("restore", surface().index, {x = 100.5, y = 92.5})
    check("undo-only-its-position", upper(90.5, 92.5) == 0)
    local other = place(STATION, 92.5, 93.5)
    check("stale-lower-removed", lower(90.5, 92.5) == 0 and #machines(92.5, 93.5) == 1, lower(90.5, 92.5))
    ghost(MACHINE, 90.5, 92.5)
    call("restore", surface().index, {x = 90.5, y = 92.5})
    check("undo-blocked", upper(90.5, 92.5) == 0 and lower(90.5, 92.5) == 0, upper(90.5, 92.5) .. " " .. lower(90.5, 92.5))
    machine(other).destroy{raise_destroy = true}
    local top = ghost(STATION, 90.5, 96.5)
    ghost(MACHINE, 90.5, 96.5)
    top.destroy{raise_destroy = true}
    check("ghost-pair-removed", lower(90.5, 96.5) == 0, lower(90.5, 96.5))
  elseif t == 3030 then
    -- 回した設計図: 下半分と配線も一緒に建ち、下半分は北向きのまま。
    local s, red = surface(), defines.wire_connector_id.circuit_red
    local port = place(STATION, 80.5, 92.5)
    local low = machine(port)
    low.set_recipe("agronet-dose")
    local comb = place("constant-combinator", 80.5, 95.5)
    comb.get_wire_connector(red, true).connect_to(low.get_wire_connector(red, true))
    local inventory = game.create_inventory(1)
    local stack = inventory[1]
    stack.set_stack{name = "blueprint"}
    stack.create_blueprint{surface = s, force = "player", area = {{78, 90}, {83, 97}}}
    for i, name in ipairs{"east", "south", "west"} do
      local at = {x = 80.5 + 8 * i, y = 92.5}
      local area = {{at.x - 4, at.y - 4}, {at.x + 3.9, at.y + 4}}
      local ghosts = stack.build_blueprint{surface = s, force = "player", position = at, direction = defines.direction[name],
        build_mode = defines.build_mode.forced}
      local station
      for _, g in pairs(ghosts) do if g.valid and g.ghost_name == STATION then station = g end end
      local count = #ghosts
      local built
      -- south は建設ロボットが下半分を先に建てた順。
      if name == "south" then
        for _, g in pairs(ghosts) do if g.valid and g.ghost_name == MACHINE then g.revive{raise_revive = true} end end
      end
      if station then _, built = station.revive{raise_revive = true} end
      local m = built and machine(built)
      local wires = m and #m.get_wire_connector(red, true).connections or -1
      check("rotated-blueprint-" .. name, count == 3 and m and m.direction == defines.direction.north and wires == 1
        and m.get_recipe() and not m.rotate(), count .. " ghosts, direction " .. tostring(m and m.direction) .. " wires " .. wires)
      for _, e in pairs(s.find_entities_filtered{area = area}) do
        if e.name == STATION then e.destroy{raise_destroy = true} elseif e.valid and e.name ~= MACHINE then e.destroy() end
      end
    end
    inventory.destroy()
    port.destroy{raise_destroy = true}
    comb.destroy()
  elseif t == 3100 then
    -- 在庫がある分だけ要求し、切れた装置は専用のアラートの対象にする。
    place("substation", 119, 87)
    u.epic = {place(STATION, 116.5, 90.5), (place(STATION, 122.5, 90.5))}
    place("passive-provider-chest", 119.5, 94.5).insert{name = "agronet-fertilizer", count = 12, quality = "epic"}
    u.rare = place(STATION, 110.5, 90.5)
    for _, port in ipairs(u.epic) do machine(port).set_recipe("agronet-dose", "epic") end
    machine(u.rare).set_recipe("agronet-dose", "rare")
  elseif t == 3900 then
    local got, waiting = 0, 0
    for _, port in ipairs(u.epic) do
      local m = machine(port)
      got = got + (m.is_crafting() and 1 or 0) + m.get_fluid_count("agronet-dose") / 10 + m.get_inventory(defines.inventory.crafter_input).get_item_count{name = "agronet-fertilizer", quality = "epic"}
      if m.item_request_proxy then waiting = waiting + 1 end
    end
    check("request-within-stock", math.abs(got - 12) < 0.01 and waiting == 0, got .. " got, waiting " .. waiting)
    check("out-of-stock-no-request", machine(u.rare).item_request_proxy == nil and call("lacking", u.rare) == true)
    place("passive-provider-chest", 113.5, 94.5).insert{name = "agronet-fertilizer", count = 20, quality = "rare"}
  elseif t == 4400 then
    check("restocked", machine(u.rare).get_fluid_count("agronet-dose") > 0 and call("lacking", u.rare) == false,
      "doses " .. machine(u.rare).get_fluid_count("agronet-dose"))
    for _, port in ipairs{u.epic[1], u.epic[2], u.rare} do port.destroy{raise_destroy = true} end
  elseif t == 7000 then
    -- 品質で減る液の量。ほかの装置が届かない場所に置く。
    place("electric-energy-interface", 350, 74) place("substation", 350, 80)
    place("substation", 336, 84) place("substation", 364, 84)
    place("roboport", 350, 90)
    u.grades = {uncommon = place(STATION, 335.5, 80.5, "uncommon"), legendary = place(STATION, 365.5, 80.5, "legendary")}
    for _, port in pairs(u.grades) do
      call("set_auto", port, false)
      machine(port).set_recipe("agronet-dose")
      machine(port).insert{name = "agronet-fertilizer", count = 10}
    end
  elseif t == 7600 then
    u.dark = place(STATION, 350.5, 106.5)
    machine(u.dark).set_recipe("agronet-dose")
    place("passive-provider-chest", 350.5, 95.5).insert{name = "agronet-fertilizer", count = 200}
    local a, a_before = plant(322.5, 80.5, {u.grades.uncommon})
    local b, b_before = plant(378.5, 80.5, {u.grades.legendary})
    check("quality-uses-less", math.abs(a - 0.9) < 0.001 and math.abs(b - 0.5) < 0.001,
      a .. " of " .. a_before .. ", " .. b .. " of " .. b_before)
  elseif t == 7620 then
    local fresh = surface().create_entity{name = STATION, position = {350.5, 116.5}, force = "player", raise_built = true}
    check("auto-off-when-placed", call("get_auto", fresh) == false)
    -- 停電中は、在庫があっても届けを頼まない。電気の届く装置は頼む (比べる相手)。
    for _, port in ipairs{u.dark, u.grades.uncommon} do
      machine(port).get_inventory(defines.inventory.crafter_input).clear()
      call("set_auto", port, true)
    end
    check("unpowered-no-delivery", machine(u.dark).item_request_proxy == nil and machine(u.grades.uncommon).item_request_proxy ~= nil,
      tostring(machine(u.dark).item_request_proxy) .. " / " .. tostring(machine(u.grades.uncommon).item_request_proxy))
    call("set_auto", u.grades.uncommon, false)
  elseif t == 7660 then
    for name, want in pairs{uncommon = 200000 * 5 / 6, legendary = 200000 / 6} do
      local port = u.grades[name]
      local parts = port.surface.find_entities_filtered{name = STATION .. "-power", position = port.position}
      check("power-" .. name, #parts == 1 and math.abs(parts[1].power_usage * 60 - want) < 1,
        #parts .. " " .. (parts[1] and parts[1].power_usage * 60 or -1))
    end
    u.gone = {surface = u.grades.legendary.surface, position = u.grades.legendary.position}
    u.grades.legendary.destroy{raise_destroy = true}
  elseif t == 7670 then
    local left = u.gone.surface.count_entities_filtered{name = STATION .. "-power", position = u.gone.position}
    check("power-removed", left == 0, left)
  elseif t == 7700 then
    -- ロボットの品質アップグレードで、自動配送・レシピ・配線・回路の設定が残ること。
    local port = u.grades.uncommon
    local hub = surface().find_entities_filtered{name = "roboport", position = {350, 90}}[1]
    hub.insert{name = "construction-robot", count = 10}
    place("passive-provider-chest", 352.5, 95.5).insert{name = STATION, quality = "legendary", count = 1}
    call("set_auto", port, true)
    local box = place("constant-combinator", 333.5, 80.5)
    machine(port).get_wire_connector(defines.wire_connector_id.circuit_red, true).connect_to(box.get_wire_connector(defines.wire_connector_id.circuit_red, true))
    machine(port).get_or_create_control_behavior().circuit_enable_disable = true
    machine(port).get_control_behavior().circuit_read_working = true
    machine(port).get_control_behavior().include_in_crafting = false
    -- 中身の行き先を見るので、ほかから届かないように在庫を空にする。
    for _, chest in pairs(surface().find_entities_filtered{name = "passive-provider-chest", area = {{320, 60}, {380, 120}}}) do
      chest.get_inventory(defines.inventory.chest).remove{name = "agronet-fertilizer", count = 1000}
    end
    if machine(port).item_request_proxy then machine(port).item_request_proxy.destroy() end
    machine(port).get_inventory(defines.inventory.crafter_input).insert{name = "agronet-fertilizer", count = 40}
    u.held = machine(port).get_item_count("agronet-fertilizer") + machine(port).get_fluid_count("agronet-dose")
    port.order_upgrade{force = "player", target = {name = STATION, quality = "legendary"}}
  elseif t == 8800 then
    local port = surface().find_entities_filtered{name = STATION, position = {335.5, 80.5}}[1]
    local m = port and machine(port)
    local recipe = m and m.get_recipe()
    local wires = m and #m.get_wire_connector(defines.wire_connector_id.circuit_red, true).connections
    local behavior = m and m.get_control_behavior()
    check("upgrade-keeps", port and port.quality.name == "legendary" and call("get_auto", port) == true and recipe and recipe.name == "agronet-dose"
      and wires == 1 and behavior and behavior.circuit_enable_disable == true
      and behavior.circuit_read_working == true and behavior.include_in_crafting == false,
      port and (port.quality.name .. " auto " .. tostring(call("get_auto", port)) .. " recipe " .. tostring(recipe and recipe.name) .. " wires " .. tostring(wires)))
    local ground = surface().count_entities_filtered{name = "item-on-ground", area = {{320, 60}, {380, 120}}}
    local now = m and (m.get_item_count("agronet-fertilizer") + m.get_fluid_count("agronet-dose")) or -1
    check("upgrade-keeps-contents", ground == 0 and now >= u.held - 1, "ground " .. ground .. " held " .. u.held .. " -> " .. now)
  elseif t == 8860 then
    machine(surface().find_entities_filtered{name = STATION, position = {335.5, 80.5}}[1]).get_control_behavior().circuit_enable_disable = false  -- 前の試験の回路の条件を外す
  elseif t == 8900 then
    -- 手で植えた木。成長を早めたら、農場ステーションの収穫も早まること。
    place("agrobot-station-small", 340, 70)
    u.stray = place("tree-plant", 335.5, 72.5)
    u.stray_due = u.stray.tick_grown
    check("stray-boosted", u.stray_due - t <= 30000, "grows in " .. (u.stray_due - t) .. " status " .. tostring(call("status", surface().find_entities_filtered{name = STATION, position = {335.5, 80.5}}[1])))
  elseif u.stray_due and t == u.stray_due + 5 then
    check("stray-harvested-early", not u.stray.valid or u.stray.to_be_deconstructed(), u.stray_due - 8900)
  elseif t == 9100 then
    -- 「中身の読み取り」がオンでも、液が満タンの装置が回路の指定で切り替わること。
    u.full = place(STATION, 360.5, 110.5)
    local m = machine(u.full)
    local comb = place("constant-combinator", 360.5, 113.5)
    comb.get_wire_connector(defines.wire_connector_id.circuit_red, true).connect_to(m.get_wire_connector(defines.wire_connector_id.circuit_red, true))
    local behavior = m.get_or_create_control_behavior()
    behavior.circuit_set_recipe, behavior.circuit_read_contents = true, true
    u.signal = comb.get_control_behavior().get_section(1) or comb.get_control_behavior().add_section()
    u.signal.set_slot(1, {value = {type = "recipe", name = "agronet-dose", quality = "normal"}, min = 1})
    u.brew = place(STATION, 350.5, 125.5)
    local bm = machine(u.brew)
    local bc = place("constant-combinator", 350.5, 128.5)
    bc.get_wire_connector(defines.wire_connector_id.circuit_red, true).connect_to(bm.get_wire_connector(defines.wire_connector_id.circuit_red, true))
    bm.get_or_create_control_behavior().circuit_set_recipe = true
    u.brew_signal = bc.get_control_behavior().get_section(1) or bc.get_control_behavior().add_section()
    u.brew_signal.set_slot(1, {value = {type = "recipe", name = "agronet-dose", quality = "normal"}, min = 1})
    -- 無い品質のタグが付いた装置を建てても、ノーマルのレシピで建つこと。
    local ghost = surface().create_entity{name = "entity-ghost", inner_name = STATION, position = {370.5, 110.5}, force = "player"}
    ghost.tags = {["agronet-recipe"] = "agronet-dose", ["agronet-quality"] = "quality-from-removed-mod"}
    local _, port = ghost.revive{raise_revive = true}
    local recipe, grade = machine(port).get_recipe()
    check("unknown-quality-tag", recipe and recipe.name == "agronet-dose" and grade.name == "normal")
  elseif t == 9110 then
    local m = machine(u.full)
    m.insert{name = "agronet-fertilizer", count = 8}
    m.insert_fluid{name = "agronet-dose", amount = 50}
    local b = machine(u.brew)
    b.insert{name = "agronet-fertilizer", count = 8}
    b.insert_fluid{name = "agronet-dose", amount = 50}
  elseif t == 9400 then
    check("brew-full", machine(u.brew).status == defines.entity_status.full_output, machine(u.brew).status)
    u.brew_signal.set_slot(1, {value = {type = "recipe", name = "agronet-test-brew", quality = "normal"}, min = 1})
    local m = machine(u.full)
    check("full-tank", m.status == defines.entity_status.full_output, m.status)
    u.signal.set_slot(1, {value = {type = "recipe", name = "agronet-dose-quality", quality = "normal"}, min = 1})
  elseif t == 9600 then
    -- 回収はロボットの仕事。ここには物流網が無いので、代わりに空にする (残る間は、その信号で本体がレシピを選ぶ)。
    machine(u.full).get_inventory(defines.inventory.assembling_machine_dump).clear()
    machine(u.brew).get_inventory(defines.inventory.assembling_machine_dump).clear()
  elseif t == 9800 then
    local recipe = machine(u.full).get_recipe()
    check("full-tank-switch", recipe and recipe.name == "agronet-dose-quality", recipe and recipe.name)
    local other = machine(u.brew).get_recipe()
    check("other-named-recipe-switch", other and other.name == "agronet-test-brew", other and other.name)
  elseif t == 9900 then
    -- 設計図の上書き貼りで、下半分の ghost だけが残らないこと。何も無い所へ貼った ghost は両方残ること。
    local s = surface()
    local source = place(STATION, 390.5, 110.5)
    machine(source).set_recipe("agronet-dose")
    local inv = game.create_inventory(1)
    local bp = inv[1]
    bp.set_stack{name = "blueprint"}
    bp.create_blueprint{surface = s, force = "player", area = {{388, 108}, {393, 113}}}
    place(STATION, 400.5, 110.5)
    local function paste(x, y) return bp.build_blueprint{surface = s, force = "player", position = {x, y},
      build_mode = defines.build_mode.forced, raise_built = true} end
    paste(401.5, 110.5)  -- 1 マスずれた上書き
    paste(400.5, 110.5)  -- 同じ位置の上書き
    paste(410.5, 110.5)  -- 何も無い所
    inv.destroy()
  elseif t == 9910 then
    local function count(name, x) return #surface().find_entities_filtered{ghost_name = name, area = {{x - 1.4, 109.1}, {x + 1.4, 111.9}}} end
    check("paste-no-stray-ghost", count(MACHINE, 400.5) == 0 and count(MACHINE, 402) == 0, count(MACHINE, 400.5) .. " " .. count(MACHINE, 402))
    check("paste-keeps-ghost", count(MACHINE, 410.5) == 1 and count(STATION, 410.5) == 1, count(MACHINE, 410.5) .. " " .. count(STATION, 410.5))
  elseif t == 9920 then
    -- 装置だけを絞った解体プランナーでも、下半分の ghost が残らないこと。
    local upper = surface().find_entities_filtered{ghost_name = STATION, area = {{408.6, 109.1}, {411.4, 111.9}}}[1]
    upper.order_deconstruction("player")
    check("ghost-deconstruct", #surface().find_entities_filtered{ghost_name = MACHINE, area = {{408.6, 109.1}, {411.4, 111.9}}} == 0)
  elseif t == 9930 then
    -- 設計図の ghost から建てた時は、前の回路の設定を上書きしないこと。
    local old = place(STATION, 420.5, 110.5)
    machine(old).get_or_create_control_behavior().include_in_crafting = false
    old.destroy{raise_destroy = true}
    surface().create_entity{name = "entity-ghost", inner_name = MACHINE, position = {420.5, 110.5}, force = "player"}
    local new = place(STATION, 420.5, 110.5)
    check("blueprint-behavior-wins", machine(new).get_or_create_control_behavior().include_in_crafting == true)
  elseif t == 9940 then
    -- 利用者が出した配送要求は、自動配送がオフでも消さない。型の違うタグでも止まらない。
    u.asked = place(STATION, 430.5, 110.5)
    local m = machine(u.asked)
    m.set_recipe("agronet-dose")
    surface().create_entity{name = "item-request-proxy", target = m, position = m.position, force = "player",
      modules = {{id = {name = "agronet-fertilizer"}, items = {in_inventory = {{inventory = defines.inventory.crafter_input, stack = 0, count = 5}}}}}}
    local bad = surface().create_entity{name = "entity-ghost", inner_name = STATION, position = {380.5, 125.5}, force = "player"}
    bad.tags = {["agronet-recipe"] = {a = 1}, ["agronet-quality"] = 3, ["agronet-auto"] = "yes"}
    local _, port = bad.revive{raise_revive = true}
    check("bad-tags", port ~= nil and machine(port).get_recipe() == nil and call("get_auto", port) == false)
  elseif t == 10240 then
    check("user-request-kept", machine(u.asked).item_request_proxy ~= nil)
  elseif t == 4600 then
    -- ためる量が少なくても、植え付けが続く間に作り足せるか (1 秒 5 本を 20 秒)。
    u.busy = place(STATION, 122.5, 80.5)
    place("passive-provider-chest", 119.5, 74.5).insert{name = "agronet-fertilizer", count = 300}
    machine(u.busy).set_recipe("agronet-dose")
    u.hits = 0
  elseif t >= 5600 and t < 6800 and t % 12 == 8 then
    if plant(135.5, 80.5, {u.busy}) > 0.5 then u.hits = u.hits + 1 end
  elseif t == 6802 then
    local m = machine(u.busy)
    check("busy-planting", u.hits == 100, u.hits .. " of 100, doses " .. m.get_fluid_count("agronet-dose"))
    local held = m.get_inventory(defines.inventory.crafter_input).get_item_count("agronet-fertilizer")
    check("small-hoard", m.get_fluid_count("agronet-dose") <= 50 and held <= 50, "input " .. held)
  elseif t == 4500 then
    local gold = u.store.get_item_count{name = STATION, quality = "legendary"}
    check("quality-removed-by-robot", not u.gold.valid and #machines(u.gold_at.x, u.gold_at.y) == 0 and gold == 1
      and u.store.get_item_count{name = STATION, quality = "normal"} == 0, "legendary items " .. gold)
  end
end

return units
