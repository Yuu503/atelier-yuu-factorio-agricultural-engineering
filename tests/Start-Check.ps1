# 施肥装置 を画面で触る地図を作り、Factorio を起動する (PowerShell 7)。
# 使う mods フォルダと地図は run-check の下だけ。-NoLaunch は地図の作成と画面なしの動作確認まで。
# -Language ja や -Language en を付けると、その言語で起動する。普段の設定の写しを run-check に作り、言語と書き込み先だけを変える。
param([switch]$NoLaunch, [ValidatePattern("^[a-z]{2}(-[A-Z]{2})?$")][string]$Language, [string]$Robotics)
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot
if (-not $Robotics) { $Robotics = Join-Path $repo "..\atelier-yuu-factorio-agricultural-robotics\mod" }
if (-not (Test-Path (Join-Path $Robotics "info.json"))) { throw "Agricultural Robotics の mod フォルダを -Robotics で指定してください。" }
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$factorio = "C:\Program Files (x86)\Steam\steamapps\common\Factorio\bin\x64\Factorio.exe"
if (Get-Process factorio -ErrorAction SilentlyContinue) { throw "Factorio が起動中です。終了してから実行してください。" }
$run = Join-Path $PSScriptRoot "run-check"
$mods = Join-Path $run "mods"
if (Test-Path $run) { Get-ChildItem $run -Force | Remove-Item -Recurse -Force }
New-Item -ItemType Directory -Force $mods, (Join-Path $run "write") | Out-Null
Copy-Item (Join-Path $repo "mod") (Join-Path $mods "agricultural-engineering") -Recurse
foreach ($name in "agronet-check") { Copy-Item (Join-Path $PSScriptRoot "mods\$name") $mods -Recurse }
Copy-Item $Robotics (Join-Path $mods "agricultural-robotics") -Recurse
$names = "base", "elevated-rails", "quality", "recycler", "space-age", "agricultural-robotics", "agricultural-engineering", "agronet-check"
@{ mods = @($names | ForEach-Object { @{ name = $_; enabled = $true } }) } | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $mods "mod-list.json")
$config = Join-Path $run "config.ini"
"[path]`nread-data=__PATH__executable__/../../data`nwrite-data=$((Join-Path $run 'write') -replace '\\','/')`n" | Set-Content $config
$save = Join-Path $run "agronet-check.zip"
$launch = @()
if ($Language) {
    $own = Join-Path $env:APPDATA "Factorio\config\config.ini"
    if (-not (Test-Path $own)) { throw "普段の設定が見つかりません: $own" }
    $text = Get-Content $own -Raw
    foreach ($pair in @(@("locale", $Language), @("write-data", ((Join-Path $run 'write') -replace '\\','/')))) {
        $pattern = "(?m)^[; ]*$($pair[0])=[^\r\n]*"
        if ($text -notmatch $pattern) { throw "設定に $($pair[0]) の行がありません。" }
        $text = [regex]::Replace($text, $pattern, { "$($pair[0])=$($pair[1])" })
    }
    $languageConfig = Join-Path $run "launch.ini"
    Set-Content $languageConfig $text -NoNewline
    $launch = "--config", "`"$languageConfig`""
}
$out = (& $factorio --config $config --mod-directory $mods --create $save 2>&1 | Out-String) -split "`r?`n"
if (-not (Test-Path $save) -or -not ($out -match "CHECK ready")) { $out | Select-Object -Last 30; throw "地図の作成に失敗しました。" }
$out | Where-Object { $_ -match "CHECK" }
if ($NoLaunch) {
    $bench = (& $factorio --config $config --mod-directory $mods --benchmark $save --benchmark-ticks 14401 --disable-audio 2>&1 | Out-String) -split "`r?`n"
    $bench | Where-Object { $_ -match "CHECK|Error|stack traceback" }
    return
}
Write-Host "地図を作りました: $save"
Start-Process $factorio -ArgumentList ($launch + @("--mod-directory", "`"$mods`"", "--load-game", "`"$save`""))
