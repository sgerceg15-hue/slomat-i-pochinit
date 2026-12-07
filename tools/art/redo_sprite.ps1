<#
Переделать пиксельный спрайт персонажа в любой момент.
Конвейер навыка agent-sprite-forge (generate2dsprite, «pixel look by size»):
  1) дизайн: готовая картинка (-Still) или новая генерация по описанию (-PromptFile);
  2) master_still.py approve  -> дизайн в рамке героя;
  3) pixel_look.py ask-redraw -> «линейка» нужной высоты (без генерации);
  4) route_media.py image     -> Codex перерисовывает линейку начисто (1 вызов);
  5) pixel_look.py redraw     -> настоящий пиксельный спрайт 1x, палитра <= 32 цветов.
Картинки идут через локальный Codex CLI (подписка), --budget-usd 0: платный API не трогается.
Каждый запуск пишет новую папку art/generated/<Id>/runs/<время>/, старые не стираются.

Примеры (из корня репозитория):
  powershell -ExecutionPolicy Bypass -File tools\art\redo_sprite.ps1 -Id bahlan -Still art\generated\bahlan\source_v2\generated.png -IdentityFile art\generated\bahlan\prompt_v2.txt
  powershell -ExecutionPolicy Bypass -File tools\art\redo_sprite.ps1 -Id bahlan -PromptFile art\generated\bahlan\prompt_v2.txt
  powershell -ExecutionPolicy Bypass -File tools\art\redo_sprite.ps1 -Id bahlan -RunDir art\generated\bahlan\runs\<время>   # только перерисовать шаг 4-5
#>
param(
  [Parameter(Mandatory = $true)][string]$Id,
  [string]$Still,
  [string]$PromptFile,
  [string]$RunDir,
  [int]$Height = 60,
  [ValidateSet('hibit', 'pixel')][string]$Ruler = 'pixel',
  [int]$Colors = 32,
  [string]$Subject = '',
  [string]$IdentityFile
)
$ErrorActionPreference = 'Stop'
$env:PYTHONUTF8 = '1'
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
Set-Location $root
$py = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python313\python.exe'
if (-not (Test-Path $py)) { $py = 'py' }
$skills = if ($env:CODEX_HOME) { Join-Path $env:CODEX_HOME 'skills' } else { Join-Path $env:USERPROFILE '.codex\skills' }
$sprite = Join-Path $skills 'generate2dsprite\scripts'
$media = Join-Path $skills 'generate2dmedia\scripts'

function Invoke-Py { & $py @args; if ($LASTEXITCODE -ne 0) { throw "ошибка шага: $($args[0]) (код $LASTEXITCODE)" } }
function Invoke-Image([string]$prompt, [string]$out, [string[]]$refs, [string]$size) {
  # лимит вызовов считается по всему журналу .forge, поэтому даём ровно +1 к текущему числу
  $calls = (& $py "$media\media_ledger.py" summary --project-dir . | ConvertFrom-Json).calls
  $a = @("$media\route_media.py", 'image', '--prompt-file', $prompt, '--size', $size, '--out-dir', $out,
         '--route', 'codex-cli', '--project-dir', '.', '--purpose', "$Id redo_sprite",
         '--budget-usd', '0', '--max-calls', ($calls + 1), '--timeout', '600')
  foreach ($r in $refs) { $a += @('--reference', $r) }
  Invoke-Py @a
}

if ($RunDir) {
  $run = $RunDir
  $n = 1; while (Test-Path "$run\take_redraw_$n") { $n++ }
  $take = "$run\take_redraw_$n"; $out = "$run\sprite_$n"
} else {
  $run = "art\generated\$Id\runs\$(Get-Date -Format 'yyyyMMdd-HHmmss')"
  New-Item -ItemType Directory -Force $run | Out-Null
  if (-not $Still) {
    if (-not $PromptFile) { throw 'нужен -Still (готовая картинка) или -PromptFile (описание для новой генерации)' }
    Invoke-Image $PromptFile "$run\design_take" @() '1024x1024'
    $Still = "$run\design_take\generated.png"
  }
  $ap = @("$sprite\master_still.py", 'approve', '--still', $Still, '--route', 'codex-cli', '--name', $Id,
          '--class', 'hero', '--facing', 'right', '--finish', 'pixel', '--output-dir', "$run\design")
  if (-not $IdentityFile) { $IdentityFile = $PromptFile }
  if (-not $IdentityFile) { throw 'нужен -IdentityFile: подробное описание внешности (подойдёт prompt_vN.txt)' }
  $ap += @('--identity-file', $IdentityFile)
  if ($Subject) { $ap += @('--subject', $Subject) }
  if ($PromptFile) { $ap += @('--prompt-file', $PromptFile) }
  Invoke-Py @ap
  $ask = @("$sprite\pixel_look.py", 'ask-redraw', '--design', "$run\design", '--height', $Height,
           '--ruler', $Ruler, '--output-dir', "$run\ask")
  if ($Subject) { $ask += @('--subject', $Subject) }
  Invoke-Py @ask
  $take = "$run\take_redraw_1"; $out = "$run\sprite_1"
}

Invoke-Image "$run\ask\prompt.txt" $take @("$run\ask\reference.png", "$run\ask\design.png") '1536x1024'
Invoke-Py "$sprite\pixel_look.py" redraw --image "$take\generated.png" --request "$run\ask" --name $Id --colors $Colors --output-dir $out
Write-Host "Готово: $out\$Id.png  (обзор: $out\$Id-review.png)"
