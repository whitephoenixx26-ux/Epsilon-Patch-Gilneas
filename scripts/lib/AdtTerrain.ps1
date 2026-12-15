# Fonctions communes de lecture / ecriture du terrain des ADT 3.3.5 (projet Noggit).
# A charger avec : . "$PSScriptRoot\lib\AdtTerrain.ps1"
# Grille : cle "gx,gy" avec gx = Znoggit / Half (vers le sud), gy = Xnoggit / Half (vers l'est).
# Sommets exterieurs et interieurs entrelaces (damier), voisins = 4 diagonales a Half*sqrt(2).

$script:AdtMax  = 17066.66656
$script:AdtHalf = 33.33333 / 16
$script:AdtUnit = 2 * $script:AdtHalf

function Read-AdtTerrain {
    param([string]$Dir, [string[]]$Tiles, [string]$Prefix = 'gilneas2')
    $res = @{ H = @{}; Occ = @{}; Files = @{}; Chunks = @() }
    foreach ($t in $Tiles) {
        $name = "${Prefix}_$t.adt"; $p = Join-Path $Dir $name; if (-not (Test-Path $p)) { continue }
        $d = [IO.File]::ReadAllBytes($p); $res.Files[$name] = $d; $i = 0
        while ($i + 8 -le $d.Length) {
            $tag = -join ([char[]]$d[($i + 3)..$i]); $size = [BitConverter]::ToInt32($d, $i + 4)
            if ($tag -eq 'MCNK') {
                $b = $i + 8
                $cx = [BitConverter]::ToSingle($d, $b + 0x68); $cy = [BitConverter]::ToSingle($d, $b + 0x6C); $cz = [BitConverter]::ToSingle($d, $b + 0x70)
                $v = $i + [BitConverter]::ToUInt32($d, $b + 0x14) + 8; $nr = $i + [BitConverter]::ToUInt32($d, $b + 0x18) + 8; $n = 0
                $res.Chunks += [pscustomobject]@{ File = $name; Pos = $i; X0 = $script:AdtMax - $cy; Z0 = $script:AdtMax - $cx; Base = $cz }
                for ($r = 0; $r -lt 17; $r++) {
                    $cols = if ($r % 2 -eq 0) { 9 } else { 8 }
                    for ($c = 0; $c -lt $cols; $c++) {
                        $gx = [int][math]::Round(($script:AdtMax - ($cx - $r * $script:AdtHalf)) / $script:AdtHalf)
                        $gy = [int][math]::Round(($script:AdtMax - ($cy - ($c * 2 + $r % 2) * $script:AdtHalf)) / $script:AdtHalf)
                        $key = "$gx,$gy"
                        $res.H[$key] = $cz + [BitConverter]::ToSingle($d, $v + 4 * $n)
                        if (-not $res.Occ.ContainsKey($key)) { $res.Occ[$key] = New-Object System.Collections.ArrayList }
                        [void]$res.Occ[$key].Add(@($name, ($v + 4 * $n), $cz, ($nr + 3 * $n)))
                        $n++
                    }
                }
            }
            $i += 8 + $size
        }
    }
    $res
}

function Get-AdtNormal($gx, $gy, $hh) {
    $z0 = $hh["$gx,$gy"]
    $hE = $hh["$gx,$($gy + 2)"]; if ($null -eq $hE) { $hE = $z0 }
    $hW = $hh["$gx,$($gy - 2)"]; if ($null -eq $hW) { $hW = $z0 }
    $hS = $hh["$($gx + 2),$gy"]; if ($null -eq $hS) { $hS = $z0 }
    $hN = $hh["$($gx - 2),$gy"]; if ($null -eq $hN) { $hN = $z0 }
    $dE = ($hE - $hW) / (2 * $script:AdtUnit); $dS = ($hS - $hN) / (2 * $script:AdtUnit)
    $l = [math]::Sqrt($dS * $dS + $dE * $dE + 1)
    , @(($dS / $l), ($dE / $l), (1 / $l))
}

# Ecrit dans $T.Files les nouvelles hauteurs ($New) des cles $Keys et recalcule les normales autour.
function Set-AdtHeights($T, $New, $Keys) {
    $renorm = @{}
    foreach ($k in $Keys) {
        foreach ($o in $T.Occ[$k]) { [Array]::Copy([BitConverter]::GetBytes([single]($New[$k] - $o[2])), 0, $T.Files[$o[0]], $o[1], 4) }
        $p = $k -split ','; $gx = [int]$p[0]; $gy = [int]$p[1]
        for ($a = -2; $a -le 2; $a++) { for ($b = -2; $b -le 2; $b++) { $k2 = "$($gx + $a),$($gy + $b)"; if ($T.Occ.ContainsKey($k2)) { $renorm[$k2] = 1 } } }
    }
    foreach ($k in $renorm.Keys) {
        $p = $k -split ','; $nv = Get-AdtNormal ([int]$p[0]) ([int]$p[1]) $New
        $bytes = foreach ($c in $nv) { [byte]([int][math]::Round($c * 127) -band 0xFF) }
        foreach ($o in $T.Occ[$k]) { for ($j = 0; $j -lt 3; $j++) { $T.Files[$o[0]][$o[3] + $j] = $bytes[$j] } }
    }
}

function Save-AdtFiles($T, [string]$OutDir) {
    New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
    foreach ($name in $T.Files.Keys) { [IO.File]::WriteAllBytes((Join-Path $OutDir $name), $T.Files[$name]) }
}

# Distance d'un point a une polyligne (tableau de @(x,z)). Retourne @(distance, abscisse curviligne).
function Get-PolylineDistance($X, $Z, $Pts) {
    $best = 1e9; $bestL = 0; $L = 0
    for ($k = 0; $k -lt $Pts.Count - 1; $k++) {
        $ax = $Pts[$k][0]; $az = $Pts[$k][1]; $bx = $Pts[$k + 1][0]; $bz = $Pts[$k + 1][1]
        $len2 = ($bx - $ax) * ($bx - $ax) + ($bz - $az) * ($bz - $az); $len = [math]::Sqrt($len2)
        $t = if ($len2 -gt 0) { (($X - $ax) * ($bx - $ax) + ($Z - $az) * ($bz - $az)) / $len2 } else { [double]0 }
        $t = [math]::Max([double]0, [math]::Min([double]1, $t))
        $px = $ax + $t * ($bx - $ax); $pz = $az + $t * ($bz - $az)
        $dd = [math]::Sqrt(($X - $px) * ($X - $px) + ($Z - $pz) * ($Z - $pz))
        if ($dd -lt $best) { $best = $dd; $bestL = $L + $t * $len }
        $L += $len
    }
    , @($best, $bestL)
}

function ConvertTo-Points([string[]]$S) { , @(foreach ($s in $S) { $c = $s -split ','; , @([double]$c[0], [double]$c[1]) }) }

function Get-ChaikinPoints($Pts, [int]$Iter) {
    for ($it = 0; $it -lt $Iter; $it++) {
        $np = New-Object System.Collections.ArrayList; [void]$np.Add($Pts[0])
        for ($k = 0; $k -lt $Pts.Count - 1; $k++) {
            $a = $Pts[$k]; $b = $Pts[$k + 1]
            [void]$np.Add(@((0.75 * $a[0] + 0.25 * $b[0]), (0.75 * $a[1] + 0.25 * $b[1])))
            [void]$np.Add(@((0.25 * $a[0] + 0.75 * $b[0]), (0.25 * $a[1] + 0.75 * $b[1])))
        }
        [void]$np.Add($Pts[-1]); $Pts = $np.ToArray()
    }
    , $Pts
}

function Test-PointInPolygon($X, $Z, $Poly) {
    $in = $false; $j = $Poly.Count - 1
    for ($i = 0; $i -lt $Poly.Count; $i++) {
        $xi = $Poly[$i][0]; $zi = $Poly[$i][1]; $xj = $Poly[$j][0]; $zj = $Poly[$j][1]
        if ((($zi -gt $Z) -ne ($zj -gt $Z)) -and ($X -lt ($xj - $xi) * ($Z - $zi) / ($zj - $zi) + $xi)) { $in = -not $in }
        $j = $i
    }
    $in
}
