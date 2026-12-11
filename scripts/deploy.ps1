<#
.SYNOPSIS
  Deploie le contenu de patch\ vers le dossier de patchs d'Epsilon, avec sauvegarde.

.DESCRIPTION
  - Ne supprime jamais rien dans la destination.
  - Avant d'ecraser un fichier existant, en garde une copie dans backups\deploy-<date>\.
  - Ecrit backups\deploy-<date>\_manifest.json (fichiers ajoutes / ecrases) pour rollback.ps1.
  - -WhatIf affiche ce qui serait fait sans rien copier (a lancer en premier).

.EXAMPLE
  .\scripts\deploy.ps1 -WhatIf
  .\scripts\deploy.ps1
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$Source      = (Join-Path $PSScriptRoot '..\patch'),
    # A VERIFIER : dossier de patchs d'Epsilon. Le script s'arrete si le dossier n'existe pas.
    [string]$Destination = 'E:\Epsilon927\Epsilon\_retail_\patches',
    [string]$BackupRoot  = (Join-Path $PSScriptRoot '..\backups')
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path $Source))      { throw "Source introuvable : $Source" }
if (-not (Test-Path $Destination)) { throw "Destination introuvable : $Destination (verifie le chemin du dossier de patchs d'Epsilon)" }

$Source = (Resolve-Path $Source).Path
$files  = @(Get-ChildItem -Path $Source -Recurse -File | Where-Object { $_.Name -ne '.gitkeep' })
if ($files.Count -eq 0) { throw "Rien a deployer dans $Source" }

$versionFile = Join-Path $PSScriptRoot '..\VERSION'
$version = 'inconnue'
if (Test-Path $versionFile) { $version = ([System.IO.File]::ReadAllText($versionFile)).Trim() }

$stamp  = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = Join-Path $BackupRoot "deploy-$stamp"

$plan = foreach ($f in $files) {
    $rel    = $f.FullName.Substring($Source.Length).TrimStart('\')
    $target = Join-Path $Destination $rel
    [pscustomobject]@{
        Relatif = $rel
        Source  = $f.FullName
        Cible   = $target
        Existe  = (Test-Path -LiteralPath $target)
    }
}

$added = @($plan | Where-Object { -not $_.Existe } | ForEach-Object { $_.Relatif })
$over  = @($plan | Where-Object { $_.Existe }      | ForEach-Object { $_.Relatif })

Write-Host "Version       : $version"
Write-Host "Source        : $Source"
Write-Host "Destination   : $Destination"
Write-Host "Fichiers      : $($plan.Count) ($($added.Count) nouveaux, $($over.Count) ecraseront un existant)"
Write-Host "Sauvegarde    : $backup"

if (-not $WhatIfPreference) {
    $answer = Read-Host 'Deployer ? (o/N)'
    if ($answer -notin @('o', 'O', 'oui', 'y', 'Y')) { Write-Host 'Annule.'; return }

    # Manifeste ecrit AVANT la copie : un deploiement interrompu reste annulable.
    New-Item -ItemType Directory -Force -Path $backup | Out-Null
    $manifest = [pscustomobject]@{
        date        = (Get-Date).ToString('s')
        version     = $version
        destination = $Destination
        added       = $added
        overwritten = $over
    }
    [System.IO.File]::WriteAllText((Join-Path $backup '_manifest.json'), ($manifest | ConvertTo-Json -Depth 4))
}

foreach ($p in $plan) {
    if ($p.Existe -and $PSCmdlet.ShouldProcess($p.Cible, 'Sauvegarder avant ecrasement')) {
        $bk = Join-Path $backup $p.Relatif
        New-Item -ItemType Directory -Force -Path (Split-Path $bk) | Out-Null
        Copy-Item -LiteralPath $p.Cible -Destination $bk
    }
    if ($PSCmdlet.ShouldProcess($p.Cible, 'Copier')) {
        New-Item -ItemType Directory -Force -Path (Split-Path $p.Cible) | Out-Null
        Copy-Item -LiteralPath $p.Source -Destination $p.Cible -Force
    }
}

Write-Host "Termine. $($plan.Count) fichier(s) traite(s)."
