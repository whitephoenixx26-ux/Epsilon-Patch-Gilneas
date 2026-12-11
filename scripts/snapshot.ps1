<#
.SYNOPSIS
  Copie l'etat courant de la production et des sources Noggit dans le depot, pour versionnement.

.DESCRIPTION
  MapUpconverter ecrit directement dans la production (synchro en direct a chaque sauvegarde Noggit).
  Ce script fait le chemin inverse, en LECTURE SEULE sur la production et sur E:\noggit :
    - production\Patches\<patch>    -> patch\<patch>
    - projet Noggit gilneas2        -> source\noggit\gilneas2
    - settings.json MapUpconverter  -> source\mapupconverter\settings.json
    - dossiers de travail Shadowfang -> source\shadowfang\<dossier>
  Chaque dossier cible est un miroir (robocopy /MIR) : un fichier supprime a la source
  est aussi supprime de la copie dans le depot (Git garde l'historique).
  -WhatIf liste ce qui serait copie ou supprime, sans rien ecrire.

.EXAMPLE
  .\scripts\snapshot.ps1 -WhatIf
  .\scripts\snapshot.ps1
  git status
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$ProdPatches = 'E:\Epsilon927\Epsilon\_retail_\Patches',
    [string[]]$Patches   = @('gilneas2', 'shadowfang', 'ShadowfangVenn'),
    [string]$NoggitRoot  = 'E:\noggit',
    [string]$RepoRoot    = (Join-Path $PSScriptRoot '..')
)

$ErrorActionPreference = 'Stop'
$RepoRoot = (Resolve-Path $RepoRoot).Path

$mirrors = @()
foreach ($p in $Patches) {
    $mirrors += [pscustomobject]@{ From = Join-Path $ProdPatches $p; To = Join-Path $RepoRoot "patch\$p" }
}
$mirrors += [pscustomobject]@{ From = Join-Path $NoggitRoot 'RelWithDebInfo\projects\gilneas2'; To = Join-Path $RepoRoot 'source\noggit\gilneas2' }
foreach ($d in 'Shadowfangedit', 'Shadowfangretexture', 'exporttextures') {
    $mirrors += [pscustomobject]@{ From = Join-Path $NoggitRoot $d; To = Join-Path $RepoRoot "source\shadowfang\$d" }
}

foreach ($m in $mirrors) {
    if (-not (Test-Path $m.From)) { throw "Source introuvable : $($m.From)" }
}

$failed = 0
foreach ($m in $mirrors) {
    Write-Host "== $($m.From) -> $($m.To)"
    # /L = liste seulement (WhatIf). /NJH /NJS /NDL /NP : sortie compacte.
    $rcArgs = @($m.From, $m.To, '/MIR', '/R:1', '/W:1', '/NJH', '/NJS', '/NDL', '/NP')
    if ($WhatIfPreference) { $rcArgs += '/L' }
    & robocopy @rcArgs
    # robocopy : 0-7 = succes, 8+ = echec
    if ($LASTEXITCODE -ge 8) { Write-Host "  [ERREUR] robocopy code $LASTEXITCODE"; $failed++ }
}

$muSettings = Join-Path $NoggitRoot 'MapUpconverter\settings.json'
$muTarget   = Join-Path $RepoRoot 'source\mapupconverter\settings.json'
if ($PSCmdlet.ShouldProcess($muTarget, 'Copier settings.json MapUpconverter')) {
    New-Item -ItemType Directory -Force -Path (Split-Path $muTarget) | Out-Null
    Copy-Item -LiteralPath $muSettings -Destination $muTarget -Force
}

if ($failed -gt 0) { Write-Host "$failed copie(s) en echec."; exit 1 }
Write-Host 'Snapshot termine. Verifier avec : git status'
exit 0
