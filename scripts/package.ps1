<#
.SYNOPSIS
  Construit le zip de livraison du patch dans dist\.

.DESCRIPTION
  Lit la version dans VERSION, lance validate.ps1, puis produit :
    dist\<Nom>-v<version>.zip            contenu de patch\ a la racine du zip
    dist\<Nom>-v<version>.zip.sha256     empreinte du zip
    dist\<Nom>-v<version>.manifest.txt   empreinte et taille de chaque fichier
    dist\release-notes.md                section de CHANGELOG.md pour cette version

.EXAMPLE
  .\scripts\package.ps1
#>
[CmdletBinding()]
param(
    [string]$PatchDir = (Join-Path $PSScriptRoot '..\patch'),
    [string]$OutDir   = (Join-Path $PSScriptRoot '..\dist'),
    [string]$Name     = 'Gilneas'
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path

$version = ([System.IO.File]::ReadAllText((Join-Path $repo 'VERSION'))).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw "VERSION invalide : '$version' (attendu x.y.z)" }

& (Join-Path $PSScriptRoot 'validate.ps1') -PatchDir $PatchDir
if ($LASTEXITCODE -ne 0) { throw 'Validation en echec : packaging annule.' }

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$OutDir  = (Resolve-Path $OutDir).Path
$base    = "$Name-v$version"
$zipPath = Join-Path $OutDir "$base.zip"
if (Test-Path $zipPath) { Remove-Item -LiteralPath $zipPath }

$root  = (Resolve-Path $PatchDir).Path
$files = @(Get-ChildItem -Path $root -Recurse -File | Where-Object { $_.Name -ne '.gitkeep' } | Sort-Object FullName)

$zip = [System.IO.Compression.ZipFile]::Open($zipPath, 'Create')
try {
    foreach ($f in $files) {
        $rel = $f.FullName.Substring($root.Length).TrimStart('\') -replace '\\', '/'
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, $f.FullName, $rel, [System.IO.Compression.CompressionLevel]::Optimal)
    }
}
finally { $zip.Dispose() }

# Manifeste
$lines = New-Object System.Collections.Generic.List[string]
$lines.Add("Patch $Name version $version")
$lines.Add("Fichiers : $($files.Count)")
$lines.Add('')
foreach ($f in $files) {
    $rel  = $f.FullName.Substring($root.Length).TrimStart('\') -replace '\\', '/'
    $hash = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    $lines.Add("$hash  $($f.Length)  $rel")
}
[System.IO.File]::WriteAllLines((Join-Path $OutDir "$base.manifest.txt"), $lines)

# Empreinte du zip
$zipHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
[System.IO.File]::WriteAllText((Join-Path $OutDir "$base.zip.sha256"), "$zipHash  $base.zip`n")

# Notes de version extraites de CHANGELOG.md
$notes = "Version $version"
$clPath = Join-Path $repo 'CHANGELOG.md'
if (Test-Path $clPath) {
    $cl = [System.IO.File]::ReadAllText($clPath)
    $pattern = '(?ms)^## \[' + [regex]::Escape($version) + '\][^\r\n]*\r?\n(?<body>.*?)(?=^## \[|\z)'
    if ($cl -match $pattern -and $Matches['body'].Trim()) { $notes = $Matches['body'].Trim() }
    else { Write-Host "ATTENTION : pas de section [$version] dans CHANGELOG.md, notes minimales utilisees." }
}
[System.IO.File]::WriteAllText((Join-Path $OutDir 'release-notes.md'), $notes + "`n")

$sizeMb = [math]::Round((Get-Item -LiteralPath $zipPath).Length / 1MB, 1)
Write-Host "Zip        : $zipPath ($sizeMb Mo)"
Write-Host "SHA256     : $zipHash"
Write-Host 'Package termine.'
