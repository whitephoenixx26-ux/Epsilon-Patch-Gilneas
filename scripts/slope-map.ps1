<#
.SYNOPSIS
  Genere une carte des pentes (PNG) d'une zone, a partir des ADT 3.3.5 du projet Noggit.

.DESCRIPTION
  LECTURE SEULE sur Noggit. Ecrit uniquement le PNG (par defaut dans dist\, non versionne).
  Nord en haut. Couleurs : vert < 35 deg (praticable), jaune 35-45, orange 45-55 (limite de marche),
  rouge > 55 (falaise : a couvrir de rochers M2). La luminosite suit l'altitude.
  Les WMO dont le nom correspond a -Mark sont marques d'une croix blanche.

.EXAMPLE
  .\scripts\slope-map.ps1 -Mark 'lighthouse_broken'
  .\scripts\slope-map.ps1 -CenterWmo 'ld_shadowfang' -RadiusM 150
#>
[CmdletBinding()]
param(
    [string]$MapDir    = 'E:\noggit\RelWithDebInfo\projects\gilneas2\world\maps\gilneas2',
    [string]$CenterWmo = 'gilneas_lighthouse_broken',   # centre l'image sur le premier WMO de ce nom (tuiles 26-27 / 34-35)
    [string[]]$Tiles   = @('26_34', '26_35', '27_34', '27_35'),
    [double]$RadiusM   = 80,
    [string]$Mark      = 'lighthouse|ld_shadowfang',
    [int]$Scale        = 4,
    [string[]]$Point   = @(),                            # points a marquer, coordonnees Noggit "x,z" (ex. '14334,18666')
    [string]$Out       = (Join-Path $PSScriptRoot '..\dist\slope-map.png')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$Max  = 17066.66656
$Unit = 33.33333 / 8          # ecart entre sommets exterieurs
$Half = $Unit / 2             # pas de la grille (exterieurs et interieurs entrelaces)

$heights = @{}                # "gx,gy" -> z
$marks   = @()

foreach ($t in $Tiles) {
    $p = Join-Path $MapDir "gilneas2_$t.adt"
    if (-not (Test-Path $p)) { continue }
    $d = [IO.File]::ReadAllBytes($p); $i = 0; $mwmo = ''; $mwid = @()
    while ($i + 8 -le $d.Length) {
        $tag = -join ([char[]]$d[($i + 3)..$i]); $size = [BitConverter]::ToInt32($d, $i + 4)
        if ($tag -eq 'MWMO') { $mwmo = [Text.Encoding]::ASCII.GetString($d, $i + 8, $size) }
        if ($tag -eq 'MWID') { for ($k = 0; $k -lt $size / 4; $k++) { $mwid += [BitConverter]::ToUInt32($d, $i + 8 + 4 * $k) } }
        if ($tag -eq 'MODF') {
            for ($k = 0; $k -lt $size / 64; $k++) {
                $o = $i + 8 + 64 * $k
                $name = $mwmo.Substring($mwid[[BitConverter]::ToUInt32($d, $o)]).Split([char]0)[0].ToLower()
                $marks += [pscustomobject]@{
                    Name = ($name -split '\\')[-1]
                    X = $Max - [BitConverter]::ToSingle($d, $o + 16)
                    Y = $Max - [BitConverter]::ToSingle($d, $o + 8)
                    Z = [BitConverter]::ToSingle($d, $o + 12)
                }
            }
        }
        if ($tag -eq 'MCNK') {
            $h  = $i + 8
            $cx = [BitConverter]::ToSingle($d, $h + 0x68); $cy = [BitConverter]::ToSingle($d, $h + 0x6C); $cz = [BitConverter]::ToSingle($d, $h + 0x70)
            $v  = $i + [BitConverter]::ToUInt32($d, $h + 0x14) + 8; $n = 0
            for ($r = 0; $r -lt 17; $r++) {
                $cols = if ($r % 2 -eq 0) { 9 } else { 8 }
                for ($c = 0; $c -lt $cols; $c++) {
                    $wx = $cx - $r * $Half
                    $wy = $cy - ($c * 2 + ($r % 2)) * $Half
                    $gx = [math]::Round(($Max - $wx) / $Half); $gy = [math]::Round(($Max - $wy) / $Half)
                    $heights["$gx,$gy"] = $cz + [BitConverter]::ToSingle($d, $v + 4 * $n); $n++
                }
            }
        }
        $i += 8 + $size
    }
}
if ($heights.Count -eq 0) { throw 'Aucune tuile lue.' }

$center = $marks | Where-Object { $_.Name -match $CenterWmo } | Select-Object -First 1
if (-not $center) { throw "WMO '$CenterWmo' introuvable dans les tuiles $($Tiles -join ', ')." }

# Fenetre en indices de grille (gx = vers le sud, gy = vers l'est)
$gx0 = [math]::Round(($Max - $center.X - $RadiusM) / $Half); $gy0 = [math]::Round(($Max - $center.Y - $RadiusM) / $Half)
$n   = [int][math]::Round(2 * $RadiusM / $Half)
$diag = $Half * [math]::Sqrt(2)

$slope = New-Object 'double[,]' $n, $n; $alt = New-Object 'double[,]' $n, $n
$zmin = [double]::MaxValue; $zmax = [double]::MinValue
for ($a = 0; $a -lt $n; $a++) {
    for ($b = 0; $b -lt $n; $b++) {
        $gx = $gx0 + $a; $gy = $gy0 + $b; $key = "$gx,$gy"
        if (-not $heights.ContainsKey($key)) { $slope[$a, $b] = -1; continue }
        $z = $heights[$key]; $alt[$a, $b] = $z
        if ($z -lt $zmin) { $zmin = $z }; if ($z -gt $zmax) { $zmax = $z }
        $m = 0
        foreach ($dlt in @(@(1, 1), @(1, -1), @(-1, 1), @(-1, -1))) {
            $k2 = "$($gx + $dlt[0]),$($gy + $dlt[1])"
            if ($heights.ContainsKey($k2)) { $s = [math]::Atan([math]::Abs($heights[$k2] - $z) / $diag) * 180 / [math]::PI; if ($s -gt $m) { $m = $s } }
        }
        $slope[$a, $b] = $m
    }
}

$bmp = New-Object System.Drawing.Bitmap ($n * $Scale), ($n * $Scale)
$g = [System.Drawing.Graphics]::FromImage($bmp); $g.Clear([System.Drawing.Color]::Black)
$counts = @{ vert = 0; jaune = 0; orange = 0; rouge = 0 }
for ($a = 0; $a -lt $n; $a++) {
    for ($b = 0; $b -lt $n; $b++) {
        $s = $slope[$a, $b]
        if ($s -lt 0) {   # case sans sommet (grille entrelacee) : reprendre un voisin
            foreach ($dlt in @(@(0, 1), @(1, 0), @(0, -1), @(-1, 0))) {
                $aa = $a + $dlt[0]; $bb = $b + $dlt[1]
                if ($aa -ge 0 -and $bb -ge 0 -and $aa -lt $n -and $bb -lt $n -and $slope[$aa, $bb] -ge 0) { $s = $slope[$aa, $bb]; $alt[$a, $b] = $alt[$aa, $bb]; break }
            }
            if ($s -lt 0) { continue }
        }
        if ($s -lt 35) { $rgb = 60, 170, 70; $counts.vert++ }
        elseif ($s -lt 45) { $rgb = 225, 205, 50; $counts.jaune++ }
        elseif ($s -lt 55) { $rgb = 235, 130, 40; $counts.orange++ }
        else { $rgb = 205, 45, 45; $counts.rouge++ }
        $lum = 0.45 + 0.55 * (($alt[$a, $b] - $zmin) / [math]::Max(1, $zmax - $zmin))
        $col = [System.Drawing.Color]::FromArgb([int]($rgb[0] * $lum), [int]($rgb[1] * $lum), [int]($rgb[2] * $lum))
        $brush = New-Object System.Drawing.SolidBrush $col
        $g.FillRectangle($brush, $b * $Scale, $a * $Scale, $Scale, $Scale); $brush.Dispose()
    }
}

$pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::White), 2
$font = New-Object System.Drawing.Font 'Segoe UI', 9
foreach ($m in $marks | Where-Object { $_.Name -match $Mark } | Sort-Object Name, X -Unique) {
    $px = (($Max - $m.Y) / $Half - $gy0) * $Scale; $py = (($Max - $m.X) / $Half - $gx0) * $Scale
    if ($px -lt 0 -or $py -lt 0 -or $px -ge $bmp.Width -or $py -ge $bmp.Height) { continue }
    $g.DrawLine($pen, $px - 8, $py - 8, $px + 8, $py + 8); $g.DrawLine($pen, $px - 8, $py + 8, $px + 8, $py - 8)
    $g.DrawString(("{0} (z {1:N0})" -f ($m.Name -replace '\.wmo$', ''), $m.Z), $font, [System.Drawing.Brushes]::White, $px + 10, $py - 8)
}
$pen2 = New-Object System.Drawing.Pen ([System.Drawing.Color]::Cyan), 2
foreach ($pt in $Point) {
    $c = $pt -split ','; $px = ([double]$c[0] / $Half - $gy0) * $Scale; $py = ([double]$c[1] / $Half - $gx0) * $Scale
    $g.DrawEllipse($pen2, $px - 7, $py - 7, 14, 14)
    $g.DrawString($pt, $font, [System.Drawing.Brushes]::Cyan, $px + 9, $py + 4)
}
$g.DrawString(("N ^  {0:N0} m de cote, z {1:N0} a {2:N0}" -f (2 * $RadiusM), $zmin, $zmax), $font, [System.Drawing.Brushes]::White, 6, 6)

New-Item -ItemType Directory -Force -Path (Split-Path $Out) | Out-Null
$outPath = [IO.Path]::GetFullPath($Out)
$bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose()

$tot = [math]::Max(1, $counts.vert + $counts.jaune + $counts.orange + $counts.rouge)
Write-Host ("Pentes : vert {0:N0}%  jaune {1:N0}%  orange {2:N0}%  rouge {3:N0}%" -f (100 * $counts.vert / $tot), (100 * $counts.jaune / $tot), (100 * $counts.orange / $tot), (100 * $counts.rouge / $tot))
Write-Host "Centre : $($center.Name) (z $([math]::Round($center.Z)))"
Write-Host "Ecrit : $outPath"
