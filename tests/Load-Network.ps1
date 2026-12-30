# 画面なしの負荷測定。-Cases は "装置の数,ほかのロボステーションの数" の並び。
param([string[]]$Cases = @("0,0", "100,0", "1000,0", "1000,2000"), [int]$Ticks = 3600)
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$factorio = "C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\Factorio.exe"
if (Get-Process factorio -ErrorAction SilentlyContinue) { throw "Factorio が起動中です。" }
$run = Join-Path $PSScriptRoot "run-load"
foreach ($case in $Cases) {
    $mods = Join-Path $run "mods"
    if (Test-Path $run) { Get-ChildItem $run -Force | Remove-Item -Recurse -Force }
    New-Item -ItemType Directory -Force $mods, (Join-Path $run "write") | Out-Null
    Copy-Item (Join-Path $repo "mod") (Join-Path $mods "agricultural-engineering") -Recurse
    foreach ($name in "agronet-load") { Copy-Item (Join-Path $PSScriptRoot "mods\$name") $mods -Recurse }
    "return {$case}" | Set-Content (Join-Path $mods "agronet-load\config.lua")
    $names = "base", "elevated-rails", "quality", "recycler", "space-age", "agricultural-engineering", "agronet-load"
    @{ mods = @($names | ForEach-Object { @{ name = $_; enabled = $true } }) } | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $mods "mod-list.json")
    $config = Join-Path $run "config.ini"
    "[path]`nread-data=__PATH__executable__/../../data`nwrite-data=$((Join-Path $run 'write') -replace '\\','/')`n" | Set-Content $config
    $save = Join-Path $run "s.zip"
    $out = (& $factorio --config $config --mod-directory $mods --create $save 2>&1 | Out-String) -split "`r?`n"
    if (-not (Test-Path $save)) { $out | Select-Object -Last 30; throw "地図の作成に失敗しました。" }
    $out = (& $factorio --config $config --mod-directory $mods --benchmark $save --benchmark-ticks $Ticks --benchmark-verbose "wholeUpdate,scriptUpdate" --disable-audio 2>&1 | Out-String) -split "`r?`n"
    $out | Where-Object { $_ -cmatch "DBG " } | ForEach-Object { Write-Host ($_ -replace ".*DBG ", "DBG ") }
    $rows = @($out | Where-Object { $_ -match "^t\d+,\d+" } | Select-Object -Skip 600 | ForEach-Object { , ($_ -split ",") })
    if (-not $rows.Count) { $out | Select-Object -Last 30; throw "測定の行がありません。" }
    $script = $rows | ForEach-Object { [double]$_[2] / 1e6 } | Sort-Object
    $whole = $rows | ForEach-Object { [double]$_[1] / 1e6 }
    "{0,-10} script 平均 {1:N3} ms / 99% {2:N3} / 最大 {3:N3} / 全体 平均 {4:N3} ms ({5})" -f $case,
        ($script | Measure-Object -Average).Average, $script[[int]($script.Count * 0.99)], $script[-1], ($whole | Measure-Object -Average).Average,
        (($out | Where-Object { $_ -cmatch "LOAD t3500" }) -replace ".*LOAD ", "")
}
