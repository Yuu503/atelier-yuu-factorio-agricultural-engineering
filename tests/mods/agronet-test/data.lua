-- CDX40-05: レシピの名前と液の名前が違う段 (他の MOD が足す形)。
local brew = table.deepcopy(data.raw.recipe["agronet-dose-advanced"])
brew.name = "agronet-test-brew"
brew.enabled = true
brew.localised_name = "test brew"
brew.main_product = "agronet-dose-advanced"
data:extend{brew}
