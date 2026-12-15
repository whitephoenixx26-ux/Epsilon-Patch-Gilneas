<#
.SYNOPSIS
  Efface un relief artificiel (replat, marche, rampe) dans une zone et le remplace par une pente naturelle.

.DESCRIPTION
  Les hauteurs de la zone (polygone de points "x,z", coordonnees Noggit) sont recalculees par
  interpolation harmonique depuis le bord (la pente se raccorde au terrain autour), puis on ajoute
  un bruit rocheux d'amplitude -Noise, nul au bord. Normales MCNR recalculees.
  Sommets proteges : ceux qui different entre -KeepA et -KeepB (ex. : terrain d'origine vs sentier).
  Lit -MapDir, ecrit dans -OutDir (jamais en place).
#>
[CmdletBinding()]
param(
    [string]$MapDir  = 'E:\noggit\RelWithDebInfo\projects\gilneas2\world\maps\gilneas2',
    [Parameter(Mandatory)][string]$OutDir,
    [string[]]$Tiles = @('26_35', '27_35'),
    [Parameter(Mandatory)][string[]]$Polygon,
    [double]$Noise   = 2.5,
    [int]$Seed       = 7,
    [string]$KeepA,
    [string]$KeepB,
    [double]$KeepMargin = 0,    # marge de protection autour des sommets proteges (m)
    [double]$KeepThreshold = 1  # ecart minimal (m) entre KeepA et KeepB pour proteger un sommet
)
$ErrorActionPreference = 'Stop'
$Max = 17066.66656; $Half = 33.33333 / 16; $Unit = 2 * $Half
if ((Resolve-Path $MapDir).Path -eq [IO.Path]::GetFullPath($OutDir).TrimEnd('\')) { throw 'OutDir doit etre different de MapDir.' }

function Read-Tiles($dir, [switch]$WithOcc) {
    $res = @{ H = @{}; Occ = @{}; Files = @{} }
    foreach ($t in $Tiles) {
        $name = "gilneas2_$t.adt"; $p = Join-Path $dir $name; if (-not (Test-Path $p)) { continue }
        $d = [IO.File]::ReadAllBytes($p); $res.Files[$name] = $d; $i = 0
        while ($i + 8 -le $d.Length) {
            $tag = -join ([char[]]$d[($i + 3)..$i]); $size = [BitConverter]::ToInt32($d, $i + 4)
            if ($tag -eq 'MCNK') {
                $b = $i + 8; $cx = [BitConverter]::ToSingle($d, $b + 0x68); $cy = [BitConverter]::ToSingle($d, $b + 0x6C); $cz = [BitConverter]::ToSingle($d, $b + 0x70)
                $v = $i + [BitConverter]::ToUInt32($d, $b + 0x14) + 8; $nr = $i + [BitConverter]::ToUInt32($d, $b + 0x18) + 8; $n = 0
                for ($r = 0; $r -lt 17; $r++) {
                    $cols = if ($r % 2 -eq 0) { 9 } else { 8 }
                    for ($c = 0; $c -lt $cols; $c++) {
                        $gx = [int][math]::Round(($Max - ($cx - $r * $Half)) / $Half); $gy = [int][math]::Round(($Max - ($cy - ($c * 2 + $r % 2) * $Half)) / $Half); $key = "$gx,$gy"
                        $res.H[$key] = $cz + [BitConverter]::ToSingle($d, $v + 4 * $n)
                        if ($WithOcc) { if (-not $res.Occ.ContainsKey($key)) { $res.Occ[$key] = New-Object System.Collections.ArrayList }; [void]$res.Occ[$key].Add(@($name, ($v + 4 * $n), $cz, ($nr + 3 * $n))) }
                        $n++
                    }
                }
            }
            $i += 8 + $size
        }
    }
    $res
}

function Get-Normal($gx, $gy, $hh) {
    $z0 = $hh["$gx,$gy"]; $g = { param($k) if ($hh.ContainsKey($k)) { $hh[$k] } else { $z0 } }
    $dE = ((& $g "$gx,$($gy + 2)") - (& $g "$gx,$($gy - 2)")) / (2 * $Unit); $dS = ((& $g "$($gx + 2),$gy") - (& $g "$($gx - 2),$gy")) / (2 * $Unit)
    $l = [math]::Sqrt($dS * $dS + $dE * $dE + 1); @(($dS / $l), ($dE / $l), (1 / $l))
}

$src = Read-Tiles $MapDir -WithOcc; $h = $src.H
$poly = foreach ($s in $Polygon) { $c = $s -split ','; , @([double]$c[0], [double]$c[1]) }
function Test-In($x, $z) {
    $in = $false; $j = $poly.Count - 1
    for ($i = 0; $i -lt $poly.Count; $i++) {
        $xi = $poly[$i][0]; $zi = $poly[$i][1]; $xj = $poly[$j][0]; $zj = $poly[$j][1]
        if ((($zi -gt $z) -ne ($zj -gt $z)) -and ($x -lt ($xj - $xi) * ($z - $zi) / ($zj - $zi) + $xi)) { $in = -not $in }
        $j = $i
    }
    $in
}

# sommets proteges
$keep = @{}
if ($KeepA -and $KeepB) {
    $ka = (Read-Tiles $KeepA).H; $kb = (Read-Tiles $KeepB).H; $m = [int][math]::Ceiling($KeepMargin / $Half)
    foreach ($k in $ka.Keys) {
        if ($kb.ContainsKey($k) -and [math]::Abs($ka[$k] - $kb[$k]) -gt $KeepThreshold) {
            $p = $k -split ','; for ($a = -$m; $a -le $m; $a++) { for ($b = -$m; $b -le $m; $b++) { $keep["$([int]$p[0] + $a),$([int]$p[1] + $b)"] = 1 } }
        }
    }
}

# zone libre
$free = @{}
foreach ($k in $h.Keys) { $p = $k -split ','; if ((Test-In ([int]$p[1] * $Half) ([int]$p[0] * $Half)) -and -not $keep.ContainsKey($k)) { $free[$k] = 1 } }
Write-Host ("Zone : {0} sommets recalcules, {1} proteges" -f $free.Count, @($keep.Keys | Where-Object { $h.ContainsKey($_) -and (Test-In ([int]($_ -split ',')[1] * $Half) ([int]($_ -split ',')[0] * $Half)) }).Count)

# interpolation harmonique (Gauss-Seidel sur les 4 voisins diagonaux)
$new = $h.Clone(); $nb = @(@(1, 1), @(1, -1), @(-1, 1), @(-1, -1)); $keys = @($free.Keys)
for ($it = 0; $it -lt 400; $it++) {
    foreach ($k in $keys) {
        $p = $k -split ','; $gx = [int]$p[0]; $gy = [int]$p[1]; $s = 0; $c = 0
        foreach ($e in $nb) { $k2 = "$($gx + $e[0]),$($gy + $e[1])"; if ($new.ContainsKey($k2)) { $s += $new[$k2]; $c++ } }
        if ($c) { $new[$k] = $s / $c }
    }
}

# distance au bord (en pas) pour attenuer le bruit
$dist = @{}; $q = New-Object Collections.Generic.Queue[string]
foreach ($k in $keys) { $p = $k -split ','; foreach ($e in $nb) { if (-not $free.ContainsKey("$([int]$p[0] + $e[0]),$([int]$p[1] + $e[1])")) { $dist[$k] = 1; $q.Enqueue($k); break } } }
while ($q.Count) { $k = $q.Dequeue(); $p = $k -split ','; foreach ($e in $nb) { $k2 = "$([int]$p[0] + $e[0]),$([int]$p[1] + $e[1])"; if ($free.ContainsKey($k2) -and -not $dist.ContainsKey($k2)) { $dist[$k2] = $dist[$k] + 1; $q.Enqueue($k2) } } }

# bruit rocheux (somme de sinus, deterministe)
$rnd = New-Object Random $Seed; $waves = 1..6 | ForEach-Object { , @(($rnd.NextDouble() * 2 * [math]::PI), (0.08 + $rnd.NextDouble() * 0.35), ($rnd.NextDouble() * 2 * [math]::PI)) }
foreach ($k in $keys) {
    $p = $k -split ','; $X = [int]$p[1] * $Half; $Z = [int]$p[0] * $Half; $nz = 0
    foreach ($w in $waves) { $nz += [math]::Sin(($X * [math]::Cos($w[0]) + $Z * [math]::Sin($w[0])) * $w[1] + $w[2]) / [math]::Sqrt($w[1] * 10) }
    $dk = if ($dist.ContainsKey($k)) { $dist[$k] } else { 1 }
    $taper = [math]::Min([double]1, ($dk - 1) / 3)
    $new[$k] += $Noise * $taper * $nz / 2
}

$before = ($keys | ForEach-Object { $h[$_] - $new[$_] })
Write-Host ("Variation : {0:N1} a {1:N1} m" -f ($before | Measure-Object -Minimum).Minimum, ($before | Measure-Object -Maximum).Maximum)

# ecriture
$renorm = @{}
foreach ($k in $keys) { $p = $k -split ','; for ($a = -2; $a -le 2; $a++) { for ($b = -2; $b -le 2; $b++) { $k2 = "$([int]$p[0] + $a),$([int]$p[1] + $b)"; if ($src.Occ.ContainsKey($k2)) { $renorm[$k2] = 1 } } } }
foreach ($k in $keys) { foreach ($o in $src.Occ[$k]) { [Array]::Copy([BitConverter]::GetBytes([single]($new[$k] - $o[2])), 0, $src.Files[$o[0]], $o[1], 4) } }
foreach ($k in $renorm.Keys) {
    $p = $k -split ','; $nv = Get-Normal ([int]$p[0]) ([int]$p[1]) $new
    $bytes = $nv | ForEach-Object { [byte]([int][math]::Round($_ * 127) -band 0xFF) }
    foreach ($o in $src.Occ[$k]) { for ($j = 0; $j -lt 3; $j++) { $src.Files[$o[0]][$o[3] + $j] = $bytes[$j] } }
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
foreach ($name in $src.Files.Keys) { [IO.File]::WriteAllBytes((Join-Path $OutDir $name), $src.Files[$name]) }
Write-Host "Ecrit dans : $OutDir"

