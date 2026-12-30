-- PoC: 物流網につながっている間、範囲内に植えた植物を早く育てる装置と、その肥料。
-- 装置は同じ位置に 2 つを重ねる: ロボステーション型 (上半分を選ぶ。本体が接続の線と範囲を描く) と、工場型 (下半分を選ぶ。レシピで肥料の段を選ぶ)。
-- 絵は graphics/v2 (Codex)。本体と影はロボステーション側、液・硝子・回るノズル・噴霧は control.lua が状態に合わせて重ねる。
local util = require("util")
local NAME = "agronet-fertilizer-station"
local MACHINE = NAME .. "-machine"
local TINT = {0.6, 1, 0.55}
local ADVANCED = {0.6, 0.75, 1}
local QUALITY = {1, 0.65, 1}
local GRAPHICS = "__agricultural-engineering__/graphics/v2/"
local function icons(name) return {{icon = GRAPHICS .. "icons/" .. name .. ".png", icon_size = 64}} end
-- 寸法と shift は docs/graphics-spec.md の納品の表。
local function layer(file, width, height, shift, extra)
  local l = {filename = GRAPHICS .. "entity/" .. file .. ".png", width = width, height = height, scale = 0.5, shift = shift}
  for k, v in pairs(extra or {}) do l[k] = v end
  return l
end
local ROTOR, ROTOR_SHADOW = {0, -2.4609375}, {1.8984375, 0}
local WINDOW = {-0.0078125, -0.484375}
-- 回るノズルと噴霧は同じ 32 コマを 4 秒で 1 周 (rendering の動きは tick で揃う)。
local function turning(file, width, height, shift, extra)
  local l = layer(file, width, height, shift, {frame_count = 32, line_length = 4, animation_speed = 32 / 240})
  for k, v in pairs(extra or {}) do l[k] = v end
  return l
end

local station = table.deepcopy(data.raw.roboport.roboport)
station.name, station.minable.result, station.fast_replaceable_group = NAME, NAME, NAME
station.next_upgrade = nil
station.base = {layers = {
  layer("station-shadow", 296, 166, {0.734375, 0.359375}, {draw_as_shadow = true}),
  layer("station", 197, 346, {0.0078125, -1.0625}),
}}
station.base_patch, station.base_animation = util.empty_sprite(), util.empty_animation(1)
station.door_animation_up, station.door_animation_down = util.empty_animation(1), util.empty_animation(1)
station.recharging_animation, station.frozen_patch = util.empty_animation(1), nil
station.icons, station.icon = icons("station"), nil
station.water_reflection, station.factoriopedia_simulation = nil, nil
station.circuit_connector, station.circuit_wire_max_distance = nil, nil
station.collision_box, station.selection_box = {{-1.2, -1.2}, {1.2, 1.2}}, {{-1.5, -1.5}, {1.5, 0}}
station.logistics_radius = 16      -- 効く範囲もこれ (32x32)
station.construction_radius = 1    -- 自分の足元だけ (建設ロボットが材料を届けるため)
station.logistics_connection_distance = nil
station.charging_offsets, station.charging_station_count = {}, 0
station.robot_slots_count, station.material_slots_count = 0, 0
-- 上下とも電力は使わない (本体の電力欄は品質で変わらず、誤解になる)。常時の電力は下の POWER の部品が使う。
station.energy_usage, station.recharge_minimum = "1kW", "1MJ"
station.energy_source = {type = "void"}

-- 下半分の工場。装置と一緒に script が置き、片付ける。当たり判定は持たない (重ねるため)。
local machine = table.deepcopy(data.raw["assembling-machine"]["assembling-machine-2"])
machine.name = MACHINE
machine.localised_name, machine.localised_description = {"entity-name." .. NAME}, {"entity-description." .. NAME}
-- 図鑑には上半分の 1 項目だけを出す。
machine.hidden_in_factoriopedia, machine.factoriopedia_alternative = true, NAME
machine.flags = {"player-creation", "not-deconstructable", "not-upgradable", "not-on-map"}
machine.minable = {mining_time = 0.2, result = NAME}
machine.placeable_by = {item = NAME, count = 0}  -- 設計図から建てる時に品を二重に使わない
machine.fast_replaceable_group, machine.next_upgrade, machine.corpse, machine.dying_explosion = nil, nil, nil, nil
machine.water_reflection = nil
-- 回路の接続点は絵の端子の位置。
local function points(dx, dy)
  return {red = {0.65 + dx, 1.13 + dy}, green = {0.55 + dx, 1.13 + dy}}
end
local connector = {points = {wire = points(0, 0), shadow = points(0.5, 0.25)}}
machine.circuit_connector = {connector, connector, connector, connector}
machine.tile_width, machine.tile_height = 3, 3
machine.collision_box = {{-1.2, -1.2}, {1.2, 1.2}}
machine.collision_mask = {layers = {}}
machine.selection_box = {{-1.5, 0}, {1.5, 1.5}}
machine.selection_priority = 51
machine.icons, machine.icon = icons("station"), nil
-- 本体と影は上半分と同じ絵を重ねる。下半分の画面のプレビューと ghost にも装置が写るように。
machine.graphics_set, machine.graphics_set_flipped = {animation = {layers = table.deepcopy(station.base.layers)}}, nil
machine.module_slots, machine.allowed_effects = 0, nil
machine.crafting_categories = {"agronet-fertilizing"}
machine.crafting_speed = 1
machine.energy_usage = "50kW"
machine.energy_source = {type = "void"}
machine.fluid_boxes = {{production_type = "input", volume = 1000, pipe_covers = machine.fluid_boxes[1].pipe_covers, pipe_connections = {
  {flow_direction = "input-output", direction = defines.direction.north, position = {0, -1}},
  {flow_direction = "input-output", direction = defines.direction.east, position = {1, 0}},
  {flow_direction = "input-output", direction = defines.direction.south, position = {0, 1}},
  {flow_direction = "input-output", direction = defines.direction.west, position = {-1, 0}}}},
  -- 施肥の液。接続口を持たない。
  {production_type = "output", volume = 200, pipe_connections = {}}}
machine.fluid_boxes_off_when_no_fluid_recipe = true

local station_item = table.deepcopy(data.raw.item.roboport)
station_item.name, station_item.place_result = NAME, NAME
station_item.icons, station_item.icon = icons("station"), nil
station_item.weight = 100000
-- Agricultural Robotics があれば、農場ステーションの列の後ろに並べる。
if data.raw["item-subgroup"]["agricultural-robotics"] then
  station_item.subgroup, station_item.order = "agricultural-robotics", "d"
end

local function item(name, order, weight)
  return {type = "item", name = name, stack_size = 100, weight = weight,  -- g。ロケット 1 機は 1000kg
    subgroup = "agriculture-products", order = order,
    icons = icons((name:gsub("^agronet%-", "")))}
end
-- dose は散布する液 (1 = 植物 1 本分)。取り出し口の無い内部の液体としてたまり、植えるたびに script が 1 使う (手やインサーターで抜けない)。
local function dose(name, order, tint)
  return {type = "fluid", name = name, order = order, subgroup = "fluid", default_temperature = 15, base_color = tint, flow_color = tint,
    icons = icons((name:gsub("^agronet%-", ""))), auto_barrel = false}
end
local function dosing(name, order, ingredients)
  return {type = "recipe", name = name, enabled = false, categories = {"agronet-fertilizing"}, energy_required = 0.2, order = order,
    ingredients = ingredients, results = {{type = "fluid", name = name, amount = 10, fluidbox_multiplier = 5}}}  -- 品 1 個で植物 10 本分。ためる量 = 10 x 5 = 50 本分。多いと抱え込んで他の装置に回らない
end
local idle_rotor = {layers = {
  layer("station-rotor-idle-shadow", 165, 120, ROTOR_SHADOW, {draw_as_shadow = true}),
  layer("station-rotor-idle", 162, 123, ROTOR),
}}
data:extend{
  {type = "sprite", name = "agronet-idle", layers = idle_rotor.layers},
  {type = "sprite", name = "agronet-liquid", filename = GRAPHICS .. "entity/station-liquid.png", width = 17, height = 82, scale = 0.5, shift = WINDOW},
  {type = "sprite", name = "agronet-glass", filename = GRAPHICS .. "entity/station-glass.png", width = 17, height = 82, scale = 0.5, shift = WINDOW},
  {type = "animation", name = "agronet-arms", layers = {
    turning("station-rotor-shadow", 165, 120, ROTOR_SHADOW, {draw_as_shadow = true}),
    turning("station-rotor", 162, 123, ROTOR),
  }},
  {type = "animation", name = "agronet-spray", layers = {turning("station-spray", 324, 241, {0, -2.515625}, {scale = 1})}},
}

-- 品質で変わるのは、植物 1 本に使う液の量 (control.lua の cost と同じ式)。説明欄に品質ごとの値を出す。
local used = {}
for name, quality in pairs(data.raw.quality) do
  if not quality.hidden then used[name] = math.floor(math.max(0.1, 1 - 0.1 * quality.level) * 100 + 0.5) .. "%" end
end
local tooltip = {{name = {"agricultural-engineering.solution-use"}, value = "100%", quality_values = used, quality_header = "agronet-quality-tooltip.less-solution"}}
-- 常時の消費電力 (control.lua の power_up と同じ式)。
local drawn = {}
for name, quality in pairs(data.raw.quality) do
  if not quality.hidden then drawn[name] = math.floor(200 * (quality.beacon_power_usage_multiplier or 1) + 0.5) .. " kW" end
end
tooltip[2] = {name = {"agricultural-engineering.power-use"}, value = "200 kW", quality_values = drawn, quality_header = "quality-tooltip.reduced-energy"}
station.custom_tooltip_fields = tooltip  -- 品目の側にも入れると、説明欄に 2 回並ぶ

-- 常時の電力を使う部品。選べず、当たりも絵も無い。消費は control.lua が品質に合わせて入れる。
data:extend{{type = "electric-energy-interface", name = NAME .. "-power",
  localised_name = {"entity-name." .. NAME}, icons = icons("station"), hidden = true,
  flags = {"not-on-map", "not-blueprintable", "not-deconstructable", "not-upgradable", "placeable-off-grid"},
  collision_box = {{-0.4, -0.4}, {0.4, 0.4}}, collision_mask = {layers = {}},
  selection_box = {{-0.4, -0.4}, {0.4, 0.4}}, selectable_in_game = false,
  energy_source = {type = "electric", usage_priority = "secondary-input", input_flow_limit = "1MW", buffer_capacity = "200kJ"},
  energy_production = "0W", energy_usage = "200kW", gui_mode = "none"}}

data:extend{station, machine, station_item,
  {type = "recipe-category", name = "agronet-fertilizing"},
  item("agronet-fertilizer", "z[agronet]-a", 1000),
  item("agronet-fertilizer-advanced", "z[agronet]-b", 2000),
  item("agronet-fertilizer-quality", "z[agronet]-bb", 2000),
  dose("agronet-dose-quality", "z[agronet]-e", QUALITY),
  dosing("agronet-dose-quality", "c", {{type = "item", name = "agronet-fertilizer-quality", amount = 1}}),
  {type = "recipe", name = "agronet-fertilizer-quality", enabled = false, energy_required = 4,
    ingredients = {{type = "item", name = "agronet-fertilizer", amount = 2}, {type = "item", name = "carbon", amount = 1}},
    results = {{type = "item", name = "agronet-fertilizer-quality", amount = 1}}},
  dose("agronet-dose", "z[agronet]-c", TINT),
  dose("agronet-dose-advanced", "z[agronet]-d", ADVANCED),
  dosing("agronet-dose", "a", {{type = "item", name = "agronet-fertilizer", amount = 1}}),
  dosing("agronet-dose-advanced", "b", {{type = "item", name = "agronet-fertilizer-advanced", amount = 1}, {type = "fluid", name = "water", amount = 50}}),
  {type = "recipe", name = NAME, enabled = false, ingredients = {{type = "item", name = "steel-plate", amount = 20},
    {type = "item", name = "advanced-circuit", amount = 5}, {type = "item", name = "pump", amount = 1}}, results = {{type = "item", name = NAME, amount = 1}}},
  -- 腐敗物の使い道にする。量と材料は仮。
  {type = "recipe", name = "agronet-fertilizer", enabled = false, energy_required = 2,
    ingredients = {{type = "item", name = "spoilage", amount = 5}}, results = {{type = "item", name = "agronet-fertilizer", amount = 1}}},
  {type = "recipe", name = "agronet-fertilizer-advanced", enabled = false, energy_required = 4,
    ingredients = {{type = "item", name = "agronet-fertilizer", amount = 2}, {type = "item", name = "sulfur", amount = 1}},
    results = {{type = "item", name = "agronet-fertilizer-advanced", amount = 1}}},
  -- 同じ時間に取れる量の目安: 成長促進液 1.2 倍、高濃度 1.5 倍 (1 / 0.8 x 1.2)。
  -- 段の表。別の MOD は、レシピと dose を足してここに載せる。kind ごとに一番 rank の高いものが 1 本に 1 回効く。time は残りの成長時間の倍率、yield は増える収穫の割合、quality は品質が上がる確率。
  {type = "mod-data", name = "agricultural-engineering", data_type = "agricultural-engineering.tiers", data = {tiers = {
    ["agronet-dose"] = {kind = "growth", rank = 1, time = 5 / 6, yield = 0},
    ["agronet-dose-advanced"] = {kind = "growth", rank = 2, time = 0.8, yield = 0.2},
    ["agronet-dose-quality"] = {kind = "quality", rank = 1, quality = 0.25}}}},
}

-- 研究で解放する。前提と費用は仮 (Agricultural Robotics の研究と同じ形)。
local unlocks = {}
for _, recipe in ipairs{NAME, "agronet-fertilizer", "agronet-fertilizer-advanced", "agronet-fertilizer-quality",
    "agronet-dose", "agronet-dose-advanced", "agronet-dose-quality"} do
  unlocks[#unlocks + 1] = {type = "unlock-recipe", recipe = recipe}
end
local packs = {}
for _, name in ipairs{"automation", "logistic", "chemical", "space", "agricultural"} do
  packs[#packs + 1] = {name .. "-science-pack", 1}
end
data:extend{{type = "technology", name = "agricultural-engineering", icons = icons("station"),
  prerequisites = {"construction-robotics", "agricultural-science-pack"}, effects = unlocks,
  unit = {count = 500, time = 60, ingredients = packs}}}

-- ゲーム内のヒント。Agricultural Robotics があれば、その分類の下に入れる。無ければ自分の分類を作る。
local robotics = data.raw["tips-and-tricks-item-category"]["agricultural-robotics"]
local category = robotics and "agricultural-robotics" or "agricultural-engineering"
local function tip(name, order, indent, title)
  return {type = "tips-and-tricks-item", name = name, category = category, order = order, is_title = title,
    indent = indent, starting_status = "unlocked", icons = icons("station")}
end
if robotics then
  data:extend{tip("agronet-device", "n-a", 1), tip("agronet-solutions", "n-b", 2)}
else
  data:extend{{type = "tips-and-tricks-item-category", name = category, order = "z-agricultural-engineering"},
    tip("agricultural-engineering", "a", 0, true), tip("agronet-solutions", "b", 1)}
end

-- ヒントの動く実演。
for name, file in pairs{["agronet-device"] = "device", ["agricultural-engineering"] = "device", ["agronet-solutions"] = "solutions"} do
  local tip_item = data.raw["tips-and-tricks-item"][name]
  if tip_item then
    tip_item.simulation = {init_file = "__agricultural-engineering__/simulations/" .. file .. "-init.lua",
      update_file = "__agricultural-engineering__/simulations/" .. file .. "-update.lua",
      mods = {"agricultural-engineering"}, checkboard = true}
  end
end

-- ヒントの一覧の名前の前に出るアイコン。
for name, tag in pairs{["agronet-device"] = "[item=agronet-fertilizer-station]", ["agricultural-engineering"] = "[item=agronet-fertilizer-station]",
    ["agronet-solutions"] = "[item=agronet-fertilizer][item=agronet-fertilizer-quality]"} do
  local tip_item = data.raw["tips-and-tricks-item"][name]
  if tip_item then tip_item.tag = tag end
end
