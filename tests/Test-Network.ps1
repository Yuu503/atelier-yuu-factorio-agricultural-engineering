# 画面なしの確認。Agricultural Robotics と一緒に読み込む。
param([string]$Robotics)
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot
if (-not $Robotics) { $Robotics = Join-Path $repo "..\atelier-yuu-factorio-agricultural-robotics\mod" }
if (-not (Test-Path (Join-Path $Robotics "info.json"))) { throw "Agricultural Robotics の mod フォルダを -Robotics で指定してください。" }
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$factorio = "C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\Factorio.exe"
if (Get-Process factorio -ErrorAction SilentlyContinue) { throw "Factorio が起動中です。" }
$run = Join-Path $PSScriptRoot "run"
$mods = Join-Path $run "mods"
if (Test-Path $run) { Get-ChildItem $run -Force | Remove-Item -Recurse -Force }
New-Item -ItemType Directory -Force $mods, (Join-Path $run "write") | Out-Null
Copy-Item (Join-Path $repo "mod") (Join-Path $mods "agricultural-engineering") -Recurse
foreach ($name in "agronet-test") { Copy-Item (Join-Path $PSScriptRoot "mods\$name") $mods -Recurse }
Copy-Item $Robotics (Join-Path $mods "agricultural-robotics") -Recurse
$names = "base", "elevated-rails", "quality", "recycler", "space-age", "agricultural-robotics", "agricultural-engineering", "agronet-test"
@{ mods = @($names | ForEach-Object { @{ name = $_; enabled = $true } }) } | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $mods "mod-list.json")
$config = Join-Path $run "config.ini"
"[path]`nread-data=__PATH__executable__/../../data`nwrite-data=$((Join-Path $run 'write') -replace '\\','/')`n" | Set-Content $config
$save = Join-Path $run "s.zip"
$out = (& $factorio --config $config --mod-directory $mods --create $save --map-gen-seed 1 2>&1 | Out-String) -split "`r?`n"
if (-not (Test-Path $save)) { $out | Select-Object -Last 30; throw "地図の作成に失敗しました。" }
# 作成の後で版を上げて、構成の変更 (on_configuration_changed) を通す。
$info = Join-Path $mods "agricultural-engineering\info.json"
(Get-Content $info -Raw) -replace '"version":"[\d.]+"', '"version":"99.0.0"' | Set-Content $info -NoNewline
$out = (& $factorio --config $config --mod-directory $mods --benchmark $save --benchmark-ticks 39100 --disable-audio 2>&1 | Out-String) -split "`r?`n"
$out | Where-Object { $_ -match "TEST| Error|^Error|stack traceback|^\s+(control|\[C\]|\.\.\.|__)" } | ForEach-Object { $_ -replace '.*control.lua:\d+: (TEST)', '$1' }
if (@($out | Where-Object { $_ -match "TEST NG" }).Count -or -not @($out | Where-Object { $_ -match "TEST done" }).Count) { throw "確認に失敗しました。" }
