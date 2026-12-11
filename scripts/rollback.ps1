<#
.SYNOPSIS
  Annule un deploiement fait avec deploy.ps1, a partir de backups\deploy-<date>\.

.DESCRIPTION
  - Restaure les fichiers ecrases (copies depuis la sauvegarde).
  - Supprime les fichiers AJOUTES par ce deploiement (liste dans _manifest.json), et eux seuls.
  - Sans -Backup, utilise la sauvegarde la plus recente.
  - Annule un seul deploiement a la fois : en cas de plusieurs deploiements, remonter dans l'ordre inverse.
  - -WhatIf affiche ce qui serait fait sans rien modifier (a lancer en premier).

.EXAMPLE
  .\scripts\rollback.ps1 -WhatIf
  .\scripts\rollback.ps1
  .\scripts\rollback.ps1 -Backup deploy-20261211-213000
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$Backup,
    [string]$BackupRoot = (Join-Path $PSScriptRoot '..\backups')
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path $BackupRoot)) { throw "Dossier de sauvegardes introuvable : $BackupRoot" }

if ($Backup) {
    $dir = Join-Path $BackupRoot $Backup
    if (-not (Test-Path $dir)) { throw "Sauvegarde introuvable : $dir" }
}
else {
    $latest = Get-ChildItem -Path $BackupRoot -Directory -Filter 'deploy-*' | Sort-Object Name -Descending | Select-Object -First 1
    if (-not $latest) { throw 'Aucune sauvegarde deploy-* trouvee.' }
    $dir = $latest.FullName
}

$manifestPath = Join-Path $dir '_manifest.json'
if (-not (Test-Path $manifestPath)) { throw "Manifeste absent : $manifestPath" }
$m = [System.IO.File]::ReadAllText($manifestPath) | ConvertFrom-Json

$dest = $m.destination
if (-not (Test-Path $dest)) { throw "Destination introuvable : $dest" }

$over  = @($m.overwritten)
$added = @($m.added)

Write-Host "Sauvegarde    : $dir"
Write-Host "Version       : $($m.version) (deployee le $($m.date))"
Write-Host "Destination   : $dest"
Write-Host "A restaurer   : $($over.Count) fichier(s) ecrase(s)"
Write-Host "A supprimer   : $($added.Count) fichier(s) ajoute(s) par ce deploiement"

if (-not $WhatIfPreference) {
    $answer = Read-Host 'Annuler ce deploiement ? (o/N)'
    if ($answer -notin @('o', 'O', 'oui', 'y', 'Y')) { Write-Host 'Annule.'; return }
}

foreach ($rel in $over) {
    $src    = Join-Path $dir $rel
    $target = Join-Path $dest $rel
    if (-not (Test-Path -LiteralPath $src)) { Write-Host "  [ATTENTION] sauvegarde manquante : $rel"; continue }
    if ($PSCmdlet.ShouldProcess($target, 'Restaurer')) {
        Copy-Item -LiteralPath $src -Destination $target -Force
    }
}

foreach ($rel in $added) {
    $target = Join-Path $dest $rel
    if (Test-Path -LiteralPath $target) {
        if ($PSCmdlet.ShouldProcess($target, 'Supprimer (ajoute par le deploiement)')) {
            Remove-Item -LiteralPath $target
        }
    }
}

Write-Host 'Rollback termine.'
