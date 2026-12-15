<#
.SYNOPSIS
  Taille un sentier en pente reguliere dans le terrain (hauteurs MCVT + normales MCNR) d'ADT 3.3.5.

.DESCRIPTION
  Lit les ADT de -MapDir, ecrit les versions modifiees dans -OutDir (jamais en place).
  Le sentier suit une polyligne de points "x,z" (coordonnees Noggit). L'altitude va lineairement
  de -StartZ a -EndZ selon la longueur parcourue. Bande plate de -Width, raccord progressif sur -Blend.
  Installation dans le projet Noggit : a faire a la main, Noggit ferme, apres sauvegarde.

.EXAMPLE
  .\scripts\carve-path.ps1 -OutDir E:\temp\carve -Points '14347,18751','14377,18751' -StartZ 130 -EndZ 145
#>
[CmdletBinding()]
param(
    [string]$MapDir  = 'E:\noggit\RelWithDebInfo\projects\gilneas2\world\maps\gilneas2',
    [Parameter(Mandatory)][string]$OutDir,
    [string[]]$Tiles = @('26_34', '26_35', '27_34', '27_35'),
    [Parameter(Mandatory)][string[]]$Points,
    [Parameter(Mandatory)][double]$StartZ,
    [Parameter(Mandatory)][double]$EndZ,
    [double]$Width   = 6,      # largeur de la bande plate (m)
    [double]$Blend   = 4,      # largeur du raccord de chaque cote (m)
    [int]$Smooth     = 0,      # iterations de Chaikin : arrondit les virages de la polyligne
    [int]$BankPasses = 0,      # passes de lissage des talus (la bande plate n'est pas touchee)
    [switch]$CheckNormals      # compare les normales recalculees aux normales d'origine, sans rien ecrire
)

$ErrorActionPreference = 'Stop'
$Max = 17066.66656; $Half = 33.33333 / 16; $Unit = 2 * $Half

if ((Resolve-Path $MapDir).Path -eq [IO.Path]::GetFullPath($OutDir).TrimEnd('\')) { throw 'OutDir doit etre different de MapDir.' }

# --- lecture
$files = @{}; $h = @{}; $occ = @{}
foreach ($t in $Tiles) {
    $name = "gilneas2_$t.adt"; $p = Join-Path $MapDir $name
    if (-not (Test-Path $p)) { continue }
    $d = [IO.File]::ReadAllBytes($p); $files[$name] = $d; $i = 0
    while ($i + 8 -le $d.Length) {
        $tag = -join ([char[]]$d[($i + 3)..$i]); $size = [BitConverter]::ToInt32($d, $i + 4)
        if ($tag -eq 'MCNK') {
            $b = $i + 8
            $cx = [BitConverter]::ToSingle($d, $b + 0x68); $cy = [BitConverter]::ToSingle($d, $b + 0x6C); $cz = [BitConverter]::ToSingle($d, $b + 0x70)
            $v = $i + [BitConverter]::ToUInt32($d, $b + 0x14) + 8
            $nr = $i + [BitConverter]::ToUInt32($d, $b + 0x18) + 8
            $n = 0
            for ($r = 0; $r -lt 17; $r++) {
                $cols = if ($r % 2 -eq 0) { 9 } else { 8 }
                for ($c = 0; $c -lt $cols; $c++) {
                    $gx = [int][math]::Round(($Max - ($cx - $r * $Half)) / $Half)
                    $gy = [int][math]::Round(($Max - ($cy - ($c * 2 + $r % 2) * $Half)) / $Half)
                    $key = "$gx,$gy"
                    $h[$key] = $cz + [BitConverter]::ToSingle($d, $v + 4 * $n)
                    if (-not $occ.ContainsKey($key)) { $occ[$key] = New-Object System.Collections.ArrayList }
                    [void]$occ[$key].Add(@($name, ($v + 4 * $n), $cz, ($nr + 3 * $n)))
                    $n++
                }
            }
        }
        $i += 8 + $size
    }
}

function Get-Normal($gx, $gy, $hh) {
    $e = "$gx,$($gy + 2)"; $w = "$gx,$($gy - 2)"; $s = "$($gx + 2),$gy"; $nn = "$($gx - 2),$gy"; $z0 = $hh["$gx,$gy"]
    $hE = if ($hh.ContainsKey($e)) { $hh[$e] } else { $z0 }; $hW = if ($hh.ContainsKey($w)) { $hh[$w] } else { $z0 }
    $hS = if ($hh.ContainsKey($s)) { $hh[$s] } else { $z0 }; $hN = if ($hh.ContainsKey($nn)) { $hh[$nn] } else { $z0 }
    $dE = ($hE - $hW) / (2 * $Unit); $dS = ($hS - $hN) / (2 * $Unit)
    # repere monde WoW : x = nord, y = ouest, z = haut
    $nx = $dS; $ny = $dE; $nz = 1.0
    $l = [math]::Sqrt($nx * $nx + $ny * $ny + $nz * $nz)
    return @(($nx / $l), ($ny / $l), ($nz / $l))
}

if ($CheckNormals) {
    $err = 0; $cnt = 0
    foreach ($key in @($occ.Keys | Get-Random -Count 3000)) {
        $p = $key -split ','; $gx = [int]$p[0]; $gy = [int]$p[1]
        if ((($gx % 2) + 2) % 2 -ne 0) { continue }   # sommets exterieurs seulement
        $o = $occ[$key][0]; $d = $files[$o[0]]
        $st = 0..2 | ForEach-Object { $bv = [int]$d[$o[3] + $_]; if ($bv -gt 127) { $bv - 256 } else { $bv } }
        $cn = Get-Normal $gx $gy $h
        $calc = @([math]::Round($cn[0] * 127), [math]::Round($cn[1] * 127), [math]::Round($cn[2] * 127))
        $err += [math]::Abs($st[0] - $calc[0]) + [math]::Abs($st[1] - $calc[1]) + [math]::Abs($st[2] - $calc[2]); $cnt++
        if ($cnt -le 6) { Write-Host ("stocke {0,5} {1,5} {2,5}   calcule {3,5} {4,5} {5,5}" -f $st[0], $st[1], $st[2], $calc[0], $calc[1], $calc[2]) }
    }
    Write-Host ("Ecart moyen par composante : {0:N1} (sur 127)" -f ($err / [math]::Max(1, 3 * $cnt)))
    return
}

# --- polyligne
$pts = foreach ($s in $Points) { $c = $s -split ','; , @([double]$c[0], [double]$c[1]) }
for ($it = 0; $it -lt $Smooth; $it++) {
    $np = New-Object System.Collections.ArrayList; [void]$np.Add($pts[0])
    for ($k = 0; $k -lt $pts.Count - 1; $k++) {
        $a = $pts[$k]; $b = $pts[$k + 1]
        [void]$np.Add(@((0.75 * $a[0] + 0.25 * $b[0]), (0.75 * $a[1] + 0.25 * $b[1])))
        [void]$np.Add(@((0.25 * $a[0] + 0.75 * $b[0]), (0.25 * $a[1] + 0.75 * $b[1])))
    }
    [void]$np.Add($pts[-1]); $pts = $np.ToArray()
}
$seg = @(); $total = 0
for ($k = 0; $k -lt $pts.Count - 1; $k++) {
    $len = [math]::Sqrt([math]::Pow($pts[$k + 1][0] - $pts[$k][0], 2) + [math]::Pow($pts[$k + 1][1] - $pts[$k][1], 2))
    $seg += , @($pts[$k], $pts[$k + 1], $total, $len); $total += $len
}
$grade = [math]::Atan([math]::Abs($EndZ - $StartZ) / $total) * 180 / [math]::PI
Write-Host ("Sentier : {0:N0} m, {1:N0} -> {2:N0}, pente {3:N1} deg" -f $total, $StartZ, $EndZ, $grade)

$minX = ($pts | ForEach-Object { $_[0] } | Measure-Object -Minimum -Maximum); $minZ = ($pts | ForEach-Object { $_[1] } | Measure-Object -Minimum -Maximum)
$reach = $Width / 2 + $Blend
$new = $h.Clone(); $touched = @{}; $cut = 0; $fill = 0
foreach ($key in $h.Keys) {
    $p = $key -split ','; $gx = [int]$p[0]; $gy = [int]$p[1]
    $X = $gy * $Half; $Z = $gx * $Half
    if ($X -lt $minX.Minimum - $reach -or $X -gt $minX.Maximum + $reach -or $Z -lt $minZ.Minimum - $reach -or $Z -gt $minZ.Maximum + $reach) { continue }
    $bestD = 1e9; $bestL = 0
    foreach ($s in $seg) {
        $ax = $s[0][0]; $az = $s[0][1]; $bx = $s[1][0]; $bz = $s[1][1]
        $t = (($X - $ax) * ($bx - $ax) + ($Z - $az) * ($bz - $az)) / ($s[3] * $s[3]); $t = [math]::Max([double]0, [math]::Min([double]1, $t))
        $px = $ax + $t * ($bx - $ax); $pz = $az + $t * ($bz - $az)
        $dd = [math]::Sqrt(($X - $px) * ($X - $px) + ($Z - $pz) * ($Z - $pz))
        if ($dd -lt $bestD) { $bestD = $dd; $bestL = $s[2] + $t * $s[3] }
    }
    if ($bestD -ge $reach) { continue }
    $pathZ = $StartZ + ($EndZ - $StartZ) * $bestL / $total
    $w = if ($bestD -le $Width / 2) { 1.0 } else { $u = 1 - ($bestD - $Width / 2) / $Blend; $u * $u * (3 - 2 * $u) }
    $z = $h[$key] * (1 - $w) + $pathZ * $w
    if ($w -eq 1) { if ($h[$key] -gt $pathZ) { $cut = [math]::Max($cut, $h[$key] - $pathZ) } else { $fill = [math]::Max($fill, $pathZ - $h[$key]) } }
    $new[$key] = $z; $touched[$key] = $w
}
for ($it = 0; $it -lt $BankPasses; $it++) {
    $tmp = @{}
    foreach ($key in $touched.Keys) {
        if ($touched[$key] -ge 1) { continue }
        $p = $key -split ','; $gx = [int]$p[0]; $gy = [int]$p[1]; $sum = 0; $cnt = 0
        foreach ($e in @(@(1, 1), @(1, -1), @(-1, 1), @(-1, -1))) { $k2 = "$($gx + $e[0]),$($gy + $e[1])"; if ($new.ContainsKey($k2)) { $sum += $new[$k2]; $cnt++ } }
        if ($cnt) { $tmp[$key] = 0.5 * $new[$key] + 0.5 * $sum / $cnt }
    }
    foreach ($key in $tmp.Keys) { $new[$key] = $tmp[$key] }
}
Write-Host ("Sommets modifies : {0}. Deblai max {1:N1} m, remblai max {2:N1} m" -f $touched.Count, $cut, $fill)

# --- ecriture hauteurs + normales (sommets modifies et voisins)
$renorm = @{}
foreach ($key in $touched.Keys) { $p = $key -split ','; $gx = [int]$p[0]; $gy = [int]$p[1]; for ($a = -2; $a -le 2; $a++) { for ($b = -2; $b -le 2; $b++) { $k2 = "$($gx + $a),$($gy + $b)"; if ($occ.ContainsKey($k2)) { $renorm[$k2] = 1 } } } }
foreach ($key in $touched.Keys) {
    foreach ($o in $occ[$key]) { [Array]::Copy([BitConverter]::GetBytes([single]($new[$key] - $o[2])), 0, $files[$o[0]], $o[1], 4) }
}
foreach ($key in $renorm.Keys) {
    $p = $key -split ','; $nv = Get-Normal ([int]$p[0]) ([int]$p[1]) $new
    $bytes = $nv | ForEach-Object { $q = [int][math]::Round($_ * 127); [byte]($q -band 0xFF) }
    foreach ($o in $occ[$key]) { for ($j = 0; $j -lt 3; $j++) { $files[$o[0]][$o[3] + $j] = $bytes[$j] } }
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
foreach ($name in $files.Keys) { [IO.File]::WriteAllBytes((Join-Path $OutDir $name), $files[$name]) }
Write-Host "Ecrit dans : $OutDir"
