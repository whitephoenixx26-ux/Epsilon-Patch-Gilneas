<#
.SYNOPSIS
  Valide le contenu de patch\ avant livraison. Ne modifie rien.

.DESCRIPTION
  Erreurs (code de sortie 1) : dossier vide, fichiers interdits, fichiers vides, doublons de casse.
  Avertissements : espaces ou caracteres non ASCII dans les chemins, tuiles ADT dont le jeu
  de fichiers differe de celui de la majorite (heuristique, a verifier a la main).
  Avec -Strict, les avertissements font aussi echouer.

.EXAMPLE
  .\scripts\validate.ps1
  .\scripts\validate.ps1 -Strict
#>
[CmdletBinding()]
param(
    [string]$PatchDir = (Join-Path $PSScriptRoot '..\patch'),
    [switch]$Strict
)

$ErrorActionPreference = 'Stop'
$errors   = New-Object System.Collections.Generic.List[string]
$warnings = New-Object System.Collections.Generic.List[string]

if (-not (Test-Path $PatchDir)) {
    Write-Host "ERREUR : dossier introuvable : $PatchDir"
    exit 1
}
$root  = (Resolve-Path $PatchDir).Path
$files = @(Get-ChildItem -Path $root -Recurse -File | Where-Object { $_.Name -ne '.gitkeep' })

if ($files.Count -eq 0) { $errors.Add('patch\ est vide.') }

$forbiddenExt  = @('.bak', '.tmp', '.log', '.blend', '.blend1', '.blend2', '.psd', '.xcf')
$forbiddenName = @('Thumbs.db', 'desktop.ini', '.DS_Store')
$seen = @{}

foreach ($f in $files) {
    $rel = $f.FullName.Substring($root.Length).TrimStart('\')

    if (($forbiddenExt -contains $f.Extension.ToLowerInvariant()) -or ($forbiddenName -contains $f.Name)) {
        $errors.Add("Fichier interdit dans le patch : $rel")
    }
    if ($f.Length -eq 0) { $errors.Add("Fichier vide : $rel") }

    $key = $rel.ToLowerInvariant()
    if ($seen.ContainsKey($key)) { $errors.Add("Doublon (casse) : $rel / $($seen[$key])") }
    else { $seen[$key] = $rel }

    if ($rel -match '\s')          { $warnings.Add("Espace dans le chemin : $rel") }
    if ($rel -match '[^\x20-\x7E]') { $warnings.Add("Caractere non ASCII dans le chemin : $rel") }
}

# Heuristique tuiles ADT : <map>_<x>_<y>[_suffixe...].adt
$tiles = @{}
foreach ($f in $files) {
    if ($f.Name -match '^(?<map>.+?)_(?<x>\d+)_(?<y>\d+)(?<suffix>(_[A-Za-z0-9]+)*)\.adt$') {
        $k = '{0}_{1}_{2}' -f $Matches['map'], $Matches['x'], $Matches['y']
        if (-not $tiles.ContainsKey($k)) { $tiles[$k] = New-Object System.Collections.Generic.List[string] }
        $tiles[$k].Add($Matches['suffix'].ToLowerInvariant())
    }
}
if ($tiles.Count -ge 3) {
    $sig = @{}
    foreach ($k in $tiles.Keys) {
        $sig[$k] = (($tiles[$k] | Sort-Object -Unique) | ForEach-Object { if ($_ -eq '') { '(base)' } else { $_ } }) -join ' '
    }
    $majority = ($sig.Values | Group-Object | Sort-Object Count -Descending | Select-Object -First 1).Name
    foreach ($k in ($sig.Keys | Sort-Object)) {
        if ($sig[$k] -ne $majority) {
            $warnings.Add("Tuile $k : fichiers [$($sig[$k])] differents de la majorite [$majority]")
        }
    }
}

$totalMb = [math]::Round((($files | Measure-Object Length -Sum).Sum) / 1MB, 1)
Write-Host "Patch      : $root"
Write-Host "Fichiers   : $($files.Count) ($totalMb Mo)"
Write-Host "Tuiles ADT : $($tiles.Count)"
Write-Host "Erreurs    : $($errors.Count)"
Write-Host "Avertis.   : $($warnings.Count)"

foreach ($e in $errors)   { Write-Host "  [ERREUR] $e" }
foreach ($w in $warnings) { Write-Host "  [ATTENTION] $w" }

if ($errors.Count -gt 0) { exit 1 }
if ($Strict -and $warnings.Count -gt 0) { exit 1 }
Write-Host 'Validation OK.'
exit 0
