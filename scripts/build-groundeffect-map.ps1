<#
.SYNOPSIS
  Reconstruit GroundEffectIDsByTextureFileID.json pour que MapUpconverter garde les ground effects d'origine.

.DESCRIPTION
  Cause du "Sodague" (canettes et autres ground effects etrangers en jeu, invisibles dans Noggit) :
  MapUpconverter remplace l'effectId de chaque calque (MCLY) par un ID choisi dans sa table
  meta\GroundEffectIDsByTextureFileID.json, prevue pour des cartes 3.3.5. Notre carte vient du retail :
  les IDs des ADT Noggit sont deja les bons, la "correction" les remplace par ceux d'autres zones.

  Le script apparie, calque par calque, les ADT 3.3.5 du projet Noggit (effectId d'origine) et les tex0
  convertis de la production (FileDataID de la texture), puis ecrit une copie de la table ou chaque
  texture utilisee sur la carte ne propose que ses IDs d'origine (le plus frequent en premier).
  Les autres entrees de la table sont conservees telles quelles.

  LECTURE SEULE sur Noggit, MapUpconverter et la production. Ecrit uniquement -OutFile.
  Installer le resultat dans MapUpconverter\meta est une operation manuelle (voir le rapport).

.EXAMPLE
  .\scripts\build-groundeffect-map.ps1
#>
[CmdletBinding()]
param(
    [string]$NoggitMapDir = 'E:\noggit\RelWithDebInfo\projects\gilneas2\world\maps\gilneas2',
    [string]$ConvertedDir = 'E:\Epsilon927\Epsilon\_retail_\Patches\gilneas2\world\maps\Gilneas2',
    [string]$SourceTable  = 'E:\noggit\MapUpconverter\meta\GroundEffectIDsByTextureFileID.json',
    [string]$OutFile      = (Join-Path $PSScriptRoot '..\source\mapupconverter\GroundEffectIDsByTextureFileID.json')
)

$ErrorActionPreference = 'Stop'

function Read-Chunk([byte[]]$d, [int]$i) {
    [pscustomobject]@{ Tag = -join ([char[]]$d[($i + 3)..$i]); Size = [BitConverter]::ToInt32($d, $i + 4) }
}

# ADT 3.3.5 : liste, par MCNK, des effectId de chaque calque
function Get-SourceEffects([string]$path) {
    $d = [IO.File]::ReadAllBytes($path); $i = 0; $chunks = @()
    while ($i + 8 -le $d.Length) {
        $c = Read-Chunk $d $i
        if ($c.Tag -eq 'MCNK') {
            $nl  = [BitConverter]::ToUInt32($d, $i + 8 + 0xC)
            $ofs = [BitConverter]::ToUInt32($d, $i + 8 + 0x1C)
            $chunks += , @(for ($k = 0; $k -lt $nl; $k++) { [BitConverter]::ToUInt32($d, $i + $ofs + 8 + $k * 16 + 12) })
        }
        $i += 8 + $c.Size
    }
    , $chunks
}

# tex0 moderne : liste, par MCNK, des FileDataID de chaque calque
function Get-ConvertedTextures([string]$path) {
    $d = [IO.File]::ReadAllBytes($path); $i = 0; $mdid = @(); $chunks = @()
    while ($i + 8 -le $d.Length) {
        $c = Read-Chunk $d $i
        if ($c.Tag -eq 'MDID') { for ($k = 0; $k -lt $c.Size / 4; $k++) { $mdid += [BitConverter]::ToUInt32($d, $i + 8 + 4 * $k) } }
        if ($c.Tag -eq 'MCNK') {
            $layers = @(); $j = $i + 8; $end = $i + 8 + $c.Size
            while ($j + 8 -le $end) {
                $s = Read-Chunk $d $j
                if ($s.Tag -eq 'MCLY') { for ($k = 0; $k -lt $s.Size / 16; $k++) { $layers += $mdid[[BitConverter]::ToUInt32($d, $j + 8 + 16 * $k)] } }
                $j += 8 + $s.Size
            }
            $chunks += , $layers
        }
        $i += 8 + $c.Size
    }
    , $chunks
}

$counts = @{}   # FDID -> @{ effectId -> nombre de calques }
$skipped = 0
foreach ($src in Get-ChildItem (Join-Path $NoggitMapDir '*.adt')) {
    $tex0 = Join-Path $ConvertedDir ($src.BaseName + '_tex0.adt')
    if (-not (Test-Path $tex0)) { $skipped++; continue }
    $eff = Get-SourceEffects $src.FullName
    $tex = Get-ConvertedTextures $tex0
    if ($eff.Count -ne $tex.Count) { Write-Host "  [ATTENTION] $($src.Name) : nombre de MCNK different, tuile ignoree"; $skipped++; continue }
    for ($c = 0; $c -lt $eff.Count; $c++) {
        if ($eff[$c].Count -ne $tex[$c].Count) { Write-Host "  [ATTENTION] $($src.Name) chunk $c : nombre de calques different, chunk ignore"; continue }
        for ($l = 0; $l -lt $eff[$c].Count; $l++) {
            $f = [string]$tex[$c][$l]; $e = $eff[$c][$l]
            if ($e -eq 0 -or $e -eq [uint32]::MaxValue) { continue }   # 0 et 0xFFFFFFFF : pas d'effet
            if (-not $counts.ContainsKey($f)) { $counts[$f] = @{} }
            $counts[$f][$e] = 1 + [int]$counts[$f][$e]
        }
    }
}

$table = Get-Content $SourceTable -Raw | ConvertFrom-Json
$changed = 0
foreach ($f in $counts.Keys) {
    $ids = @($counts[$f].GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { [int]$_.Key })
    $old = if ($table.PSObject.Properties[$f]) { @($table.$f) } else { @() }
    if (($old -join ',') -ne ($ids -join ',')) { $changed++ }
    if ($table.PSObject.Properties[$f]) { $table.$f = $ids } else { $table | Add-Member -NotePropertyName $f -NotePropertyValue $ids }
    Write-Host ("FDID {0,-8} : {1}   (avant : {2})" -f $f, ($ids -join ','), ($old -join ','))
}

New-Item -ItemType Directory -Force -Path (Split-Path $OutFile) | Out-Null
[IO.File]::WriteAllText((Resolve-Path (Split-Path $OutFile)).Path + '\' + (Split-Path $OutFile -Leaf), ($table | ConvertTo-Json -Depth 3 -Compress))

Write-Host "Textures de la carte : $($counts.Count) ($changed entree(s) modifiee(s)). Tuiles ignorees : $skipped."
Write-Host "Ecrit : $OutFile"
Write-Host "Installation (manuelle, MapUpconverter ferme) : sauvegarder puis remplacer $SourceTable par ce fichier."
