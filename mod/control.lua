-- 植えた時に、範囲内の装置の dose を使う。種類 (成長・品質) ごとに、一番上の段を 1 つだけ。毎 tick の見回りはしない。
-- 装置が働くのは、電気があり、ほかのロボステーションと同じ網につながっている時だけ。
local STATION = "agronet-fertilizer-station"
local MACHINE = STATION .. "-machine"
local POWER = STATION .. "-power"  -- 常時の電力を使う、見えない部品
local RADIUS = 16
local STOCK, LOW = 10, 4  -- 自動配送: 材料が LOW 回分を切ったら、STOCK 回分まで届ける

-- 品質を問わずに、その位置の装置を探す (find_entity(名前) は通常品質にしか当たらない)。
local function find(surface, name, position)
  return surface.find_entities_filtered{name = name, position = position, limit = 1}[1]
end

local function tiers() return prototypes.mod_data["agricultural-engineering"].data.tiers end

-- 装置の索引: チャンクごと。植えた時は周り 3x3 チャンクだけを調べる (RADIUS はチャンク 1 つより小さい)。
local function cell_key(surface_index, cx, cy) return surface_index .. ":" .. cx .. ":" .. cy end
local function index(id, port, on)
  local p = port.position
  local key = cell_key(port.surface_index, math.floor(p.x / 32), math.floor(p.y / 32))
  local cell = storage.grid[key] or {}
  cell[id] = on or nil
  storage.grid[key] = next(cell) and cell or nil
end

-- 要求中の材料の数。同じ在庫を何台もが要求して、届かない要求 (建設の資材不足のアラートになる) を出さないように。
local function release(one)
  local claim = one.claim
  if not claim then return end
  one.claim = nil
  local left = (storage.claims[claim.key] or 0) - claim.count
  storage.claims[claim.key] = left > 0 and left or nil
end

local function forget(id)
  local one = storage.stations[id]
  if not one then return end
  release(one)
  if one.power and one.power.valid then one.power.destroy() end
  storage.stations[id] = nil
  local cell = one.cell and storage.grid[one.cell]
  if cell then cell[id] = nil if not next(cell) then storage.grid[one.cell] = nil end end
end

local function register(id, one)
  local p = one.port.position
  one.cell = cell_key(one.port.surface_index, math.floor(p.x / 32), math.floor(p.y / 32))
  index(id, one.port, true)
end

-- 常時の消費電力は、ビーコンと同じ品質の比率 (200kW → 伝説は 1/6)。
-- 組立機やロボステーションは品質で待機電力が変わらないので、別の部品に script で値を入れる。
local function power_up(one)
  local port = one.port
  local power = one.power
  if not (power and power.valid) then
    power = find(port.surface, POWER, port.position)
      or port.surface.create_entity{name = POWER, position = port.position, force = port.force, quality = port.quality}
    power.destructible = false
    one.power = power
  end
  local usage = 200000 / 60 * port.quality.beacon_power_usage_multiplier  -- J/tick
  power.power_usage, power.electric_buffer_size = usage, usage * 60
end

local update_art  -- 中身は「絵」の節。定期処理がそれより前にあるので先に名前を置く。
local sweep_ghosts  -- 定義は下

-- 撤去した装置の控え (位置ごと)。Undo は掘った方の ghost しか戻さないので、これで組を揃える。
local function spot(surface_index, p) return surface_index .. ":" .. p.x .. ":" .. p.y end
local function tags_of(one)
  local recipe, grade = one.machine.get_recipe()
  return {["agronet-recipe"] = recipe and recipe.name or "", ["agronet-quality"] = grade and grade.name or "normal",
    ["agronet-auto"] = one.auto}
end

local function setup()
  storage.stations = storage.stations or {}  -- ロボステーションの unit_number → {port, machine, auto, boosted}
  storage.fed = storage.fed or {}            -- 植物の登録番号 → 収穫の時に使う {yield, quality, force}
  storage.stats = storage.stats or {boosted = 0, bonus = 0}
  storage.nets = {}  -- 網の番号 → {tick, value}
  storage.claims = {}  -- 網と材料 → 要求中の数
  storage.removed = storage.removed or {}  -- 位置 → 撤去した装置の控え
  storage.ghosts = storage.ghosts or {}
  storage.grid = {}
  for id, one in pairs(storage.stations) do
    one.claim = nil
    if one.port.valid and one.machine.valid then register(id, one) power_up(one) else forget(id) end
  end
end
script.on_init(setup)

-- 装置だけの網 (単独や装置どうし) では働かない。
-- 網の全ロボステーションを取り出すのは重いので、網ごとに 1 秒だけ覚えておく (storage に置くのはマルチプレイで揃えるため)。
local function linked(net)
  local id = net.network_id
  local known = storage.nets[id]
  if known and game.tick - known.tick < 60 then return known.value end
  local value = false
  for _, other in pairs(net.cells) do
    if other.owner.name ~= STATION then value = true break end
  end
  storage.nets[id] = {tick = game.tick, value = value}
  return value
end

-- 電気があるか。装置の上下は電力を使わないので、常時の電力を使う部品 (蓄電は 1 秒分) を見る。
local function powered(one)
  local power = one.power
  return power ~= nil and power.valid and power.energy > 0
end

local function connected(port)
  local cell = port.logistic_cell
  local net = cell and cell.logistic_network
  return net ~= nil and linked(net)
end

-- ためている散布液の量 (水は数えない)。
local function doses(machine)
  local n = 0
  for name in pairs(tiers()) do n = n + machine.get_fluid_count(name) end
  return n
end

-- 植物 1 本に使う液の量。装置の品質 1 段ごとに 1 割減る (本体の品質の段: 0, 1, 2, 3, 5 → 1, 0.9, 0.8, 0.7, 0.5)。
local function cost(one) return math.max(0.1, 1 - 0.1 * one.port.quality.level) end
local function enough(one, amount) return amount >= cost(one) - 0.001 end

-- 回路の条件で止められている。
local function switched_off(machine)
  local behavior = machine.get_control_behavior()
  return behavior ~= nil and behavior.disabled
end

-- online (網につながっているか) は、調べ済みなら渡す。
local function status(one, online)
  if not powered(one) then return "no-power" end
  if online == nil then online = connected(one.port) end
  if not online then return "not-connected" end
  if switched_off(one.machine) then return "disabled" end
  local recipe = one.machine.get_recipe()
  if not (recipe and recipe.enabled) then return "no-recipe" end  -- 研究前のレシピは選んでいない扱い
  if not enough(one, doses(one.machine)) then return "no-material" end
  return "working"
end

local function boost(plant)
  if not (plant and plant.valid and plant.type == "plant") then return end
  local left = plant.tick_grown - game.tick
  if left <= 0 then return end
  local surface, p = plant.surface, plant.position
  local picked, force = {}, nil  -- 種類 → {one, name, tier}
  local surface_index, cx, cy = surface.index, math.floor(p.x / 32), math.floor(p.y / 32)
  local all = tiers()
  for dx = -1, 1 do
    for dy = -1, 1 do
      for id in pairs(storage.grid[cell_key(surface_index, cx + dx, cy + dy)] or {}) do
        local one = storage.stations[id]
        local e = one and one.port
        if not (e and e.valid and one.machine.valid) then forget(id)
        else
          local q = e.position
          if math.abs(p.x - q.x) <= RADIUS and math.abs(p.y - q.y) <= RADIUS and powered(one) and connected(e) and not switched_off(one.machine) then
            local fluids = one.machine.get_fluid_contents()
            for name, amount in pairs(fluids) do
              local tier = all[name]
              local now = tier and picked[tier.kind]
              if tier and enough(one, amount) and (not now or tier.rank > now.tier.rank) then
                picked[tier.kind] = {one = one, name = name, tier = tier}
              end
            end
          end
        end
      end
    end
  end
  if not next(picked) then return end
  local fed = {yield = 0, quality = 0}
  for _, use in pairs(picked) do
    use.one.machine.extract_fluid{name = use.name, amount = cost(use.one)}
    use.one.boosted = (use.one.boosted or 0) + 1
    if use.tier.time then plant.tick_grown = game.tick + math.ceil(left * use.tier.time) end
    fed.yield = fed.yield + (use.tier.yield or 0)
    fed.quality = fed.quality + (use.tier.quality or 0)
    force = use.one.port.force_index
  end
  if fed.yield > 0 or fed.quality > 0 then
    fed.force = force
    storage.fed[script.register_on_object_destroyed(plant)] = fed
  end
  storage.stats.boosted = storage.stats.boosted + 1
  -- 農場ステーションは、手で植えた物などを元の時刻で刈る予定にしているので、早めたことを知らせる。
  local farms = remote.interfaces["agricultural-robotics"]
  if farms and farms.regrown then remote.call("agricultural-robotics", "regrown", plant) end
end

-- 解禁済みの 1 段上の品質。当たった時はさらに 1/10 でもう 1 段。
local function raise(quality, force, chance)
  if math.random() >= chance then return quality end
  local up = quality
  repeat
    local further = up.next
    if not (further and force.is_quality_unlocked(further.name)) then break end
    up = further
  until math.random() >= 0.1
  return up
end

-- 収穫を変える: 掘った物の入る buffer を書き換える。品質を上げてから、増える分を足す。
local function harvest(plant, buffer)
  if not (plant and plant.valid and buffer) then return end
  local number = script.register_on_object_destroyed(plant)
  local fed = storage.fed[number]
  if not fed then return end
  storage.fed[number] = nil
  local force = game.forces[fed.force]
  if fed.quality > 0 and force then
    for i = 1, #buffer do
      local stack = buffer[i]
      if stack.valid_for_read then
        local up = raise(stack.quality, force, fed.quality)
        if up.name ~= stack.quality.name then
          local count = stack.count
          stack.set_stack{name = stack.name, count = count, quality = up.name, spoil_percent = stack.spoil_percent}
          storage.stats.upgraded = (storage.stats.upgraded or 0) + count
        end
      end
    end
  end
  local extra = {}
  for i = 1, #buffer do
    local stack = buffer[i]
    if stack.valid_for_read then
      local n = math.floor(stack.count * fed.yield + math.random())
      if n > 0 then extra[#extra + 1] = {name = stack.name, count = n, quality = stack.quality.name} end
    end
  end
  for _, one in ipairs(extra) do storage.stats.bonus = storage.stats.bonus + buffer.insert(one) end
end
script.on_event(defines.events.on_tower_mined_plant, function(event) harvest(event.plant, event.buffer) end)
script.on_event(defines.events.on_object_destroyed, function(event) storage.fed[event.registration_number] = nil end)

---------------------------------------------------------------- 自動配送

-- 肥料が切れて止まった装置は、専用のアラートで知らせる (名前が nil なら消す)。
local function alert(one, item)
  if not (item or one.lacking) then return end
  one.lacking = item and true or nil
  for _, player in pairs(one.port.force.connected_players) do
    if item then
      player.add_custom_alert(one.port, {type = "item", name = item.name, quality = item.quality},
        {"agricultural-engineering.alert-no-fertilizer"}, true)
    else
      player.remove_alert{entity = one.port, type = defines.alert_type.custom}
    end
  end
end

local function cancel(one)
  release(one)
  alert(one)
  local proxy = one.machine.item_request_proxy
  if proxy and proxy == one.proxy then proxy.destroy() end
end

-- 信号などでレシピが変わると、残った材料は取り出し待ちの枠に移り、空になるまで次のレシピが入らない (本体の組立機の動き)。
-- 装置は物流網の要求点を持たないので、建設ロボットに回収させる。戻り値は、回収を待っているか。
local function clear_dump(one, online)
  local machine = one.machine
  local dump = machine.get_inventory(defines.inventory.assembling_machine_dump)
  if not dump or dump.is_empty() then return false end
  local proxy = machine.item_request_proxy
  if proxy and next(proxy.removal_plan) then return true end
  if proxy then
    if proxy ~= one.proxy then return true end  -- 利用者が出した要求がある間は、回収を後にする
    release(one) proxy.destroy()
  end
  if not online then return true end
  local plan = {}
  for i = 1, #dump do
    local stack = dump[i]
    if stack.valid_for_read then
      plan[#plan + 1] = {id = {name = stack.name, quality = stack.quality.name},
        items = {in_inventory = {{inventory = defines.inventory.assembling_machine_dump, stack = i - 1, count = stack.count}}}}
    end
  end
  one.proxy = machine.surface.create_entity{name = "item-request-proxy", target = machine, modules = {}, removal_plan = plan, position = machine.position, force = machine.force}
  return true
end

-- 液が満タンの組立機は、回路が別のレシピを指しても切り替わらない。その時だけ液を抜く (レシピを変えると液が消えるのは本体と同じ)。
local function unstick(machine)
  -- レシピの名前と、出来る液の名前は同じとは限らない (他の MOD が足す段)。
  local function dose_of(name)
    local proto = prototypes.recipe[name]
    for _, p in pairs(proto and proto.products or {}) do
      if p.type == "fluid" and tiers()[p.name] then return p.name end
    end
  end
  if machine.status ~= defines.entity_status.full_output then return end
  local behavior = machine.get_control_behavior()
  if not (behavior and behavior.circuit_set_recipe) then return end
  local signals = machine.get_signals(defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green)
  local recipe = machine.get_recipe()
  if not (signals and recipe) then return end
  -- 本体はレシピの信号でも液の信号でもレシピを選ぶ。レシピの信号があればそれだけを見る。
  -- 液の信号を見る時は、「中身の読み取り」で出る今の液は指定に数えない。
  local current = dose_of(recipe.name)
  local recipes, fluids = {}, {}
  for _, s in pairs(signals) do
    local name = s.signal.name
    if s.count > 0 then
      if s.signal.type == "recipe" then
        if dose_of(name) then recipes[name] = true end
      elseif s.signal.type == "fluid" and tiers()[name] and not (behavior.circuit_read_contents and name == current) then fluids[name] = true end
    end
  end
  local other
  if next(recipes) then other = not recipes[recipe.name]
  else other = next(fluids) ~= nil and not fluids[current] end
  if other then machine.clear_fluid_inside() end
end

-- 材料が減ったら、建設ロボットに届けさせる (モジュールの後差しと同じ仕組み)。
-- 届けられない要求は建設の資材不足のアラートになって紛らわしいので、網にある分だけを要求する。
local function supply(one, online)
  local machine = one.machine
  if online == nil then online = connected(one.port) end
  unstick(one.machine)
  if clear_dump(one, online) then return end
  local recipe, grade = machine.get_recipe()
  if not (one.auto and recipe and recipe.enabled and online and powered(one)) then cancel(one) return end  -- 停電中は届けない
  local quality = grade and grade.name or "normal"
  local items, wanted = {}, {}
  for _, ingredient in ipairs(recipe.ingredients) do
    if ingredient.type == "item" then items[#items + 1] = ingredient wanted[ingredient.name] = true end
  end
  local item = items[1]  -- どのレシピも、品の材料は 1 つ
  if not item then cancel(one) return end
  local net = one.port.logistic_cell.logistic_network
  local id = {name = item.name, quality = quality}
  local proxy = machine.item_request_proxy
  if proxy then
    if proxy ~= one.proxy then return end  -- 利用者が出した要求。終わるまで待つ
    for _, plan in pairs(proxy.insert_plan) do
      local name, q = plan.id.name, plan.id.quality or "normal"
      if not wanted[type(name) == "string" and name or name.name] or (type(q) == "string" and q or q.name) ~= quality then
        release(one)
        proxy.destroy()
        return
      end
    end
    -- 要求した後で在庫が無くなった時。ロボットが運んでいる間も在庫は 0 になるので、10 秒続いたら取り下げる。
    one.stale = net.get_item_count(id) == 0 and (one.stale or 0) + 1 or nil
    if one.stale and one.stale >= 5 then
      one.stale = nil
      release(one)
      proxy.destroy()
    end
    return  -- 配送中
  end
  release(one)
  one.stale = nil
  local input = machine.get_inventory(defines.inventory.crafter_input)
  -- 信号でレシピを切り替える装置は、切り替えのたびに手元の材料を回収して届け直すので、少なく持つ (ロボットが混む)。
  local behavior = machine.get_control_behavior()
  local stock, low = STOCK, LOW
  if behavior and behavior.circuit_set_recipe then stock, low = 4, 2 end
  local have = input.get_item_count(id)
  if have >= item.amount * low then alert(one) return end
  local there = net.get_item_count(id)
  -- 手元にも液にも残っていない時だけ知らせる。
  alert(one, there == 0 and have < item.amount and not enough(one, doses(machine)) and id or nil)
  local key = net.network_id .. ":" .. item.name .. ":" .. quality
  local count = math.min(item.amount * stock - have, there - (storage.claims[key] or 0))
  if count <= 0 then return end
  one.claim = {key = key, count = count}
  storage.claims[key] = (storage.claims[key] or 0) + count
  one.proxy = machine.surface.create_entity{name = "item-request-proxy", target = machine, position = machine.position, force = machine.force,
    modules = {{id = id, items = {in_inventory = {{inventory = defines.inventory.crafter_input, stack = 0, count = count}}}}}}
end

-- 1 台あたり 120 tick に 1 回。まとめて処理しないように、番号で 60 組に分けて 2 tick ごとに 1 組ずつ。
script.on_nth_tick(2, function(event)
  local turn = (event.tick / 2) % 60
  if storage.ghosts[1] then sweep_ghosts() end
  for id, one in pairs(storage.stations) do
    if id % 60 == turn then
      if one.port.valid and one.machine.valid then
        local online = connected(one.port)
        supply(one, online)
        update_art(one, online)
      else forget(id) end
    end
  end
  if turn == 0 then
    for id, known in pairs(storage.nets) do
      if event.tick - known.tick > 600 then storage.nets[id] = nil end
    end
  end
end)

---------------------------------------------------------------- 絵

-- 効く状態の間は腕が回って噴霧し、それ以外は止まった腕。液の窓は、ためている施肥の色。
update_art = function(one, online)
  local art = one.art
  if not (art and art.liquid.valid) then return end
  if online == nil then online = connected(one.port) end  -- nil のままだと、液がある装置の描き直しで落ちる
  -- status() == "working" と同じ条件。液の中身は 1 回だけ取り出して、色にも使う。
  local name, amount = nil, 0
  for fluid, n in pairs(one.machine.get_fluid_contents()) do
    if tiers()[fluid] then name, amount = fluid, amount + n end
  end
  local working = enough(one, amount) and online and powered(one)
    and not switched_off(one.machine) and one.machine.get_recipe() ~= nil
  local key = (working and "1" or "0") .. (name or "")
  if one.art_key == key then return end
  one.art_key = key
  art.spin.visible, art.spray.visible, art.idle.visible = working, working, not working
  art.liquid.visible = name ~= nil
  if name then art.liquid.color = prototypes.fluid[name].base_color end
end

local function draw(one)
  local port = one.port
  local s, forces = port.surface, {port.force}
  -- ALT 表示の時だけ、効く範囲(装置の中心から ±RADIUS)を枠で出す。装置が消えると絵も枠も消える。
  rendering.draw_rectangle{color = {0.2, 0.4, 0.1, 0.45}, width = 3, filled = false, draw_on_ground = true,
    left_top = {entity = port, offset = {-RADIUS, -RADIUS}}, right_bottom = {entity = port, offset = {RADIUS, RADIUS}},
    surface = s, forces = forces, only_in_alt_mode = true}
  local function sprite(name, layer) return rendering.draw_sprite{sprite = name, target = port, surface = s, render_layer = layer} end
  local function animation(name, layer) return rendering.draw_animation{animation = name, target = port, surface = s, render_layer = layer} end
  one.art = {liquid = sprite("agronet-liquid", "higher-object-under"), glass = sprite("agronet-glass", "higher-object-under"),
    idle = sprite("agronet-idle", "higher-object-above"), spin = animation("agronet-arms", "higher-object-above"),
    spray = animation("agronet-spray", "higher-object-above")}
  one.art_key = nil
  update_art(one)
end

---------------------------------------------------------------- 設置と撤去

-- 品質の置き換え (アップグレードや重ね置き) は、同じ tick の撤去と設置になる。下半分は作り直すので、配線と回路の設定も控える。
local WIRES = {defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green}
local BEHAVIOR = {"circuit_enable_disable", "circuit_condition", "circuit_set_recipe", "circuit_read_contents", "connect_to_logistic_network", "logistic_condition",
  "circuit_read_working", "circuit_working_signal", "circuit_read_recipe_finished", "circuit_recipe_finished_signal",
  "circuit_read_ingredients", "include_in_crafting", "read_fuel"}
local function wiring_of(machine)
  local out = {wires = {}, behavior = {}}
  for _, id in ipairs(WIRES) do
    local connector = machine.get_wire_connector(id, false)
    for _, c in pairs(connector and connector.connections or {}) do out.wires[#out.wires + 1] = {id = id, target = c.target} end
  end
  local behavior = machine.get_control_behavior()
  if behavior then
    for _, key in ipairs(BEHAVIOR) do out.behavior[key] = behavior[key] end
  end
  return out
end
local function rewire(machine, wiring, keep_settings)
  for _, wire in ipairs(wiring.wires) do
    if wire.target.valid then machine.get_wire_connector(wire.id, true).connect_to(wire.target) end
  end
  if not keep_settings and next(wiring.behavior) then
    local behavior = machine.get_or_create_control_behavior()
    for key, value in pairs(wiring.behavior) do behavior[key] = value end
  end
end

-- 手で書き換えた設計図のタグは型が違うことがある。そのまま使うとゲームが止まる。
local function tag(tags, key, kind)
  local value = tags[key]
  if type(value) == kind then return value end
end

-- 品質を足す MOD を外した後の設計図や記録には、無い品質の名前が残る。そのまま渡すとゲームが止まる。
local function known_quality(name) return name and prototypes.quality[name] and name or "normal" end

local function add(port, tags)
  local s, p = port.surface, port.position
  -- ずれた位置に残った下半分の ghost を片付ける (当たりが無いので、上に建てても消えない)。
  for _, ghost in pairs(s.find_entities_filtered{area = {{p.x - 1.4, p.y - 1.4}, {p.x + 1.4, p.y + 1.4}}, ghost_name = MACHINE}) do
    if ghost.position.x ~= p.x or ghost.position.y ~= p.y then ghost.destroy() end
  end
  local machine = find(s, MACHINE, p)
  local from_blueprint = false
  if not machine then
    -- 設計図から建てた時は下半分の ghost がある。起こすと配線と回路の設定が戻る。
    for _, ghost in pairs(s.find_entities_filtered{position = p, ghost_name = MACHINE}) do
      local _, revived = ghost.revive()
      machine = machine or revived
      from_blueprint = from_blueprint or revived ~= nil
    end
  end
  if not machine then
    machine = s.create_entity{name = MACHINE, position = p, force = port.force, quality = port.quality}
  end
  machine.destructible = false
  -- 回すと選ぶ範囲も回って上半分に重なるので、北向きに固定する。not-rotatable の指定は設計図全体を回せなくするので使わない。
  machine.direction = defines.direction.north
  machine.mirroring = false
  machine.rotatable = false
  local old = storage.removed[spot(s.index, p)]
  storage.removed[spot(s.index, p)] = nil
  local replaced = not tags and old and old.tick == game.tick and old.wiring
  if replaced then tags = old.tags end
  local one = {port = port, machine = machine, auto = false}  -- 置いただけでは配送を始めない
  storage.stations[port.unit_number] = one
  register(port.unit_number, one)
  power_up(one)
  -- 設計図から建てた時は、レシピと自動配送を戻す。
  if tags then
    local recipe = tag(tags, "agronet-recipe", "string")
    if recipe and port.force.recipes[recipe] and port.force.recipes[recipe].enabled then machine.set_recipe(recipe, known_quality(tag(tags, "agronet-quality", "string"))) end
    local auto = tag(tags, "agronet-auto", "boolean")
    if auto ~= nil then one.auto = auto end
  end
  if replaced then
    rewire(machine, replaced, from_blueprint)
    local input = machine.get_inventory(defines.inventory.crafter_input)
    for _, stack in pairs(old.items or {}) do
      local n = input.insert(stack)
      if n < stack.count then s.spill_item_stack{position = p, stack = {name = stack.name, quality = stack.quality, count = stack.count - n}, force = port.force, allow_belts = false} end
    end
    for name, amount in pairs(old.fluids or {}) do machine.insert_fluid{name = name, amount = amount} end
  end
  draw(one)
end

-- find は当たりに入れば拾うので、ずれた下半分が隣の装置を相手にしないよう、位置を比べる。
local function partner(s, name, p)
  local found = find(s, name, p)
  return found and found.position.x == p.x and found.position.y == p.y and found or nil
end

-- 設計図の上書き貼りでは、上半分が置けなくても下半分の ghost だけが置かれる (当たりが無いため)。
-- 上半分の ghost が後から置かれることがあるので、少し後でまとめて調べる。
sweep_ghosts = function()
  for _, ghost in pairs(storage.ghosts) do
    if ghost.valid then
      local s, p = ghost.surface, ghost.position
      local wanted = false
      for _, upper in pairs(s.find_entities_filtered{position = p, ghost_name = STATION}) do
        if upper.position.x == p.x and upper.position.y == p.y then wanted = true end
      end
      local port = partner(s, STATION, p)
      -- 下半分がまだ無い装置と、置き換えを待っている装置の分は残す。
      if port and (port.to_be_upgraded() or not partner(s, MACHINE, p)) then wanted = true end
      if not wanted then ghost.destroy() end
    end
  end
  storage.ghosts = {}
end

local function built(event)
  local e = event.entity or event.destination
  if not (e and e.valid) then return end
  if e.name == "entity-ghost" then storage.ghosts[#storage.ghosts + 1] = e
  elseif e.name == STATION then add(e, event.tags)
  elseif e.name == MACHINE then
    -- 下半分が先に建った時は、上半分の ghost が残っていれば待つ (建つ時に add がこれを使う)。
    -- 上半分が無いまま残すと、掘るだけで装置の品が増えるので消す。
    local s, p = e.surface, e.position
    if partner(s, STATION, p) or s.count_entities_filtered{position = p, ghost_name = STATION} > 0 then
      e.destructible, e.rotatable = false, false
    else
      e.destroy()
    end
  else boost(e) end
end
local filters = {{filter = "name", name = STATION}, {filter = "name", name = MACHINE}, {filter = "type", type = "plant"},
  {filter = "ghost_name", name = MACHINE}}
for _, id in ipairs{"on_built_entity", "on_robot_built_entity", "script_raised_built", "script_raised_revive", "on_entity_cloned"} do
  script.on_event(defines.events[id], built, filters)
end
script.on_event(defines.events.on_tower_planted_seed, function(event) boost(event.plant) end)

-- どちらの半分を掘っても、壊されても、もう片方を片付ける。材料は掘った人の手元 (buffer) へ。
-- 手で品質違いを重ねて置く直前。撤去のイベントからは見分けられないので、ここで印を付ける。
script.on_event(defines.events.on_pre_build, function(event)
  local player = game.get_player(event.player_index)
  local cursor = player.cursor_stack
  if not (cursor and cursor.valid_for_read and cursor.name == STATION) then return end
  local old = find(player.surface, STATION, event.position)
  if old and old.quality.name ~= cursor.quality.name then storage.replacing = {position = old.position, tick = game.tick} end
end)
local function replacing(e, event)
  -- 予約中の装置を手で掘るのは、ただの撤去。
  local by_robot = event.name == defines.events.on_robot_mined_entity or event.name == defines.events.on_space_platform_mined_entity
  if by_robot and e.to_be_upgraded() then return true end
  local mark = storage.replacing
  return mark ~= nil and mark.tick == game.tick and mark.position.x == e.position.x and mark.position.y == e.position.y
end

local function removed(event)
  local e = event.entity or event.ghost  -- ghost の解体の知らせは ghost で届く
  if not (e and e.valid) then return end
  if e.type == "entity-ghost" then
    for _, one in pairs(e.surface.find_entities_filtered{position = e.position, ghost_name = MACHINE}) do one.destroy() end
    return
  end
  if e.type == "plant" then harvest(e, event.buffer) return end
  local other = partner(e.surface, e.name == STATION and MACHINE or STATION, e.position)
  local port = e.name == STATION and e or other
  local kept = port and storage.stations[port.unit_number]
  if kept and kept.machine.valid then
    for key, old in pairs(storage.removed) do  -- 置き換えと Undo 用の控えは 1 時間で捨てる
      if game.tick - old.tick > 216000 then storage.removed[key] = nil end
    end
    storage.removed[spot(e.surface_index, port.position)] = {surface_index = e.surface_index,
      position = {x = port.position.x, y = port.position.y}, force = port.force_index, quality = port.quality.name, tags = tags_of(kept),
      tick = game.tick, wiring = wiring_of(kept.machine)}
  end
  if e.name == STATION then
    forget(e.unit_number)
    if other then
      local input = other.get_inventory(defines.inventory.crafter_input)
      local record = storage.removed[spot(e.surface_index, e.position)]
      local dump = other.get_inventory(defines.inventory.assembling_machine_dump)
      if event.buffer and dump then
        for i = 1, #dump do
          if dump[i].valid_for_read then event.buffer.insert(dump[i]) end
        end
      end
      if record and replacing(e, event) then
        -- 置き換え: 回収させず (ロボットは持ちきれずに散らばる)、控えて新しい装置へ移す。
        record.items, record.fluids = input.get_contents(), other.get_fluid_contents()
      elseif event.buffer then
        for i = 1, #input do
          if input[i].valid_for_read then event.buffer.insert(input[i]) end
        end
      end
      other.destroy()
    end
  elseif other then
    -- 返る品の品質は上半分に合わせる (下半分は設計図の ghost から違う品質で建つことがある)。
    if event.buffer and e.quality.name ~= other.quality.name then
      local n = event.buffer.remove{name = STATION, count = 1, quality = e.quality.name}
      if n > 0 then event.buffer.insert{name = STATION, count = n, quality = other.quality.name} end
    end
    forget(other.unit_number)
    other.destroy()
  elseif event.buffer then
    -- 上半分の ghost を取り消された後の下半分。品は渡さない。
    event.buffer.remove{name = STATION, count = 1, quality = e.quality.name}
  end
end
local mined = {{filter = "name", name = STATION}, {filter = "name", name = MACHINE}, {filter = "type", type = "plant"},
  {filter = "ghost_name", name = STATION}}
for _, id in ipairs{"on_player_mined_entity", "on_robot_mined_entity", "on_space_platform_mined_entity", "on_entity_died", "script_raised_destroy"} do
  script.on_event(defines.events[id], removed, mined)
end
-- この知らせは絞り込みを付けると届かない (画面なしで確認)。要求の proxy でも届くので、装置の ghost だけを通す。
script.on_event(defines.events.on_pre_ghost_deconstructed, function(event)
  local ghost = event.ghost
  if ghost.valid and ghost.type == "entity-ghost" and ghost.ghost_name == STATION then removed(event) end
end)

-- 置き換えの指示を取り消した時は、待たせていた下半分の ghost を片付ける。
script.on_event(defines.events.on_cancelled_upgrade, function(event)
  local e = event.entity
  if e.valid and e.name == STATION then
    for _, ghost in pairs(e.surface.find_entities_filtered{position = e.position, ghost_name = MACHINE}) do ghost.destroy() end
  end
end)

---------------------------------------------------------------- Undo

-- 下半分を掘って Undo すると下半分の ghost だけが戻る (絵が無いので見えない) ので、上半分の ghost を足す。
-- 上半分を掘った時は ghost にレシピと自動配送を付ける。回路の配線は、下半分を掘った時だけ本体が戻す。
-- 扱うのは、その Undo が戻した位置だけ (下半分の ghost は見えず当たりも無いので、昔の物が残っていることがある)。
local function restore(surface_index, position, force_index)
  local key = spot(surface_index, position)
  local kept, s = storage.removed[key], game.surfaces[surface_index]
  if not (kept and s) or (force_index and kept.force ~= force_index) or game.tick - kept.tick > 216000 or find(s, STATION, kept.position) then return end
  local ghost = s.find_entities_filtered{position = kept.position, ghost_name = STATION, limit = 1}[1]
  if not ghost then
    local lower = s.find_entities_filtered{position = kept.position, ghost_name = MACHINE}
    if #lower == 0 then return end
    local force = game.forces[kept.force]
    if not s.can_place_entity{name = STATION, position = kept.position, force = force, build_check_type = defines.build_check_type.manual_ghost} then
      -- 別の建物がある。重なった ghost は作らず、下半分の ghost も残さない。
      for _, one in pairs(lower) do one.destroy() end
      return
    end
    ghost = s.create_entity{name = "entity-ghost", inner_name = STATION, position = kept.position, force = force, quality = known_quality(kept.quality)}
  end
  if ghost and not (ghost.tags and next(ghost.tags)) then ghost.tags = kept.tags end
end

script.on_event(defines.events.on_undo_applied, function(event)
  for _, action in pairs(event.actions) do
    local name = action.type == "removed-entity" and action.target.name
    if (name == STATION or name == MACHINE) and action.surface_index then restore(action.surface_index, action.target.position, game.get_player(event.player_index).force_index) end
  end
end)

script.on_configuration_changed(function()
  setup()
  rendering.clear("agricultural-engineering")
  for _, one in pairs(storage.stations) do draw(one) end
end)

---------------------------------------------------------------- 画面

-- どちらの半分の画面にも、横に同じ欄を出す。
local PANEL = "agronet-panel"
local ANCHORS = {[STATION] = "roboport_gui", [MACHINE] = "assembling_machine_gui"}

local function station_of(entity)
  local port = entity.name == STATION and entity or find(entity.surface, STATION, entity.position)
  return port and storage.stations[port.unit_number]
end

local function show(player, entity)
  local relative = player.gui.relative
  local frame = relative[PANEL]
  local one = entity and entity.valid and ANCHORS[entity.name] and station_of(entity)
  if not (one and one.port.valid and one.machine.valid) then
    if frame then frame.destroy() end
    return
  end
  local unit = one.port.unit_number
  if frame and not (frame.tags.unit == unit and frame.tags.name == entity.name) then frame.destroy() frame = nil end
  if not frame then
    frame = relative.add{type = "frame", name = PANEL, direction = "vertical", caption = {"agricultural-engineering.panel"}, tags = {unit = unit, name = entity.name},
      anchor = {gui = defines.relative_gui_type[ANCHORS[entity.name]], position = defines.relative_gui_position.right, names = {entity.name}}}
    local body = frame.add{type = "frame", name = "body", style = "inside_shallow_frame_with_padding", direction = "vertical"}
    body.add{type = "label", name = "condition_line"}
    body.add{type = "label", name = "boosted"}
    body.add{type = "checkbox", name = "auto", caption = {"agricultural-engineering.auto"}, tooltip = {"agricultural-engineering.auto-hint"},
      state = one.auto, tags = {agronet_auto = unit}}
  end
  local body, state = frame.body, status(one)
  local color = state == "working" and "[color=green]" or "[color=red]"
  body.condition_line.caption = {"", color, {"agricultural-engineering." .. state}, "[/color]"}
  body.boosted.caption = {"agricultural-engineering.boosted", one.boosted or 0}
  body.auto.state = one.auto
end

local function set_auto(one, on)
  one.auto = on
  if on then supply(one) else cancel(one) end
end

script.on_event(defines.events.on_gui_checked_state_changed, function(event)
  local element = event.element
  local id = element.valid and element.tags.agronet_auto
  local one = id and storage.stations[id]
  if one and one.port.valid and one.machine.valid then set_auto(one, element.state) end
end)
script.on_event(defines.events.on_gui_opened, function(event)
  if event.gui_type ~= defines.gui_type.entity then return end
  local player, entity = game.get_player(event.player_index), event.entity
  -- 上半分(ロボステーション)の画面には用が無いので、下半分の画面に切り替える。
  if entity and entity.valid and entity.name == STATION then
    local one = station_of(entity)
    if one and one.machine.valid then player.opened = one.machine return end
  end
  show(player, entity)
end)
-- 開いている間は 1 秒ごとに書き直す。
script.on_nth_tick(60, function()
  for _, player in pairs(game.connected_players) do
    if player.opened_gui_type == defines.gui_type.entity and player.gui.relative[PANEL] then show(player, player.opened) end
  end
end)

---------------------------------------------------------------- 設計図と設定の貼り付け

script.on_event(defines.events.on_player_setup_blueprint, function(event)
  local blueprint = event.record or event.stack
  if not (blueprint and blueprint.valid) then return end
  for i, entity in pairs(event.mapping.get()) do
    local one = entity.valid and entity.name == STATION and storage.stations[entity.unit_number]
    if one and one.machine.valid then
      for name, value in pairs(tags_of(one)) do blueprint.set_blueprint_entity_tag(i, name, value) end
    end
  end
end)

-- 建っている装置の上に設計図を重ねた時。
script.on_event(defines.events.on_blueprint_settings_pasted, function(event)
  local e, tags = event.entity, event.tags
  local one = e and e.valid and e.name == STATION and storage.stations[e.unit_number]
  if not (one and one.machine.valid and tags) then return end
  local recipe = tag(tags, "agronet-recipe", "string")
  if recipe and e.force.recipes[recipe] and e.force.recipes[recipe].enabled then one.machine.set_recipe(recipe, known_quality(tag(tags, "agronet-quality", "string"))) end
  local auto = tag(tags, "agronet-auto", "boolean")
  if auto ~= nil then set_auto(one, auto) end
end)

-- Shift+右クリックの設定の貼り付け (レシピは本体が写す)。
local function paste(from, to)
  local a, b = station_of(from), station_of(to)
  if a and b then set_auto(b, a.auto) end
end
script.on_event(defines.events.on_entity_settings_pasted, function(event)
  local from, to = event.source, event.destination
  if not (from.name == MACHINE and to.name == MACHINE) then return end
  paste(from, to)
end)

remote.add_interface("agricultural-engineering", {
  stats = function() return storage.stats end,
  status = function(port) local one = storage.stations[port.unit_number] return one and status(one) end,
  set_auto = function(port, on) local one = storage.stations[port.unit_number] if one then set_auto(one, on) end end,
  -- 以下は試験用。
  get_auto = function(port) local one = storage.stations[port.unit_number] return one and one.auto end,
  paste = paste,
  restore = restore,
  lacking = function(port) local one = storage.stations[port.unit_number] return one and one.lacking == true end,
  raise = function(quality, force, chance) return raise(prototypes.quality[quality], game.forces[force], chance).name end})
