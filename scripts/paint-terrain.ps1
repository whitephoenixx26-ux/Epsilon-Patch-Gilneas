<#
.SYNOPSIS
  Peint automatiquement les textures d'une zone : roche selon la pente, texture de chemin le long d'un sentier.

.DESCRIPTION
  ADT 3.3.5, alphas non compresses 64x64 (MPHD big alpha). Pour chaque chunk de la zone :
  poids actuels des textures -> melange avec roche (pente entre -RockFrom et -RockTo degres)
  et chemin (bande -PathWidth autour de -Path, bord adouci -PathSoft) -> reencodage des alphas.
  Si la texture n'est pas dans le chunk : ajout d'un calque (max 4) ou remplacement du calque le moins visible.
  Flags des nouveaux calques : 0x100 seulement (jamais de cubemap 0x400). effectId repris d'un calque
  de la meme texture dans la tuile.
  Lit -MapDir, ecrit dans -OutDir (jamais en place). -Preview ecrit aussi des PNG avant/apres.
#>
[CmdletBinding()]
param(
    [string]$MapDir = 'E:\noggit\RelWithDebInfo\projects\gilneas2\world\maps\gilneas2',
    [Parameter(Mandatory)][string]$OutDir,
    [string[]]$Tiles = @('26_35', '27_35'),
    [Parameter(Mandatory)][string[]]$Area,
    [string]$RockTexture = 'tileset/expansion03/gilneas/gn_rockb.blp',
    [double]$RockFrom = 38,
    [double]$RockTo   = 52,
    [string[]]$Path,
    [string]$PathTexture = 'tileset/expansion03/gilneas/gn_dirtb.blp',
    [double]$PathWidth = 4.5,
    [double]$PathSoft  = 1.5,
    [double]$PathNoise = 0.25,   # irregularite du bord du chemin
    [double]$Feather  = 10,      # fondu en bordure de zone (m)
    [double]$RockMax  = 0.95,    # couverture max de la roche
    [double]$RockVar  = 0.4,     # variation (laisse transparaitre la texture d'origine)
    [string]$OnlyChangedFrom,    # si fourni : roche seulement la ou le relief differe de ce dossier (surfaces remodelees)
    [double]$ChangedMin = 1,     # ecart minimal (m) pour compter un sommet comme remodele
    [switch]$Preview
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\AdtTerrain.ps1"
if ((Resolve-Path $MapDir).Path -eq [IO.Path]::GetFullPath($OutDir).TrimEnd('\')) { throw 'OutDir doit etre different de MapDir.' }

$T = Read-AdtTerrain -Dir $MapDir -Tiles $Tiles; $h = $T.H
$areaPts = ConvertTo-Points $Area
$areaFlat = [double[]]@(foreach ($q in $areaPts) { $q[0]; $q[1] })
if (-not ("PaintCore" -as [type])) { Add-Type -TypeDefinition ([IO.File]::ReadAllText("$PSScriptRoot\lib\PaintCore.cs")) }
$pp = if ($Path) { Get-ChaikinPoints (ConvertTo-Points $Path) 3 } else { $null }
$ChunkSize = 33.33333; $Px = $ChunkSize / 64
$chg = $null
if ($OnlyChangedFrom) {
    $ho = (Read-AdtTerrain -Dir $OnlyChangedFrom -Tiles $Tiles).H
    $bx = @($areaPts | ForEach-Object { $_[0] } | Measure-Object -Minimum -Maximum); $bz = @($areaPts | ForEach-Object { $_[1] } | Measure-Object -Minimum -Maximum)
    $gy0c = [int][math]::Floor($bx[0].Minimum / $AdtHalf) - 2; $gx0c = [int][math]::Floor($bz[0].Minimum / $AdtHalf) - 2
    $ny = [int][math]::Ceiling(($bx[0].Maximum - $bx[0].Minimum) / $AdtHalf) + 5; $nx = [int][math]::Ceiling(($bz[0].Maximum - $bz[0].Minimum) / $AdtHalf) + 5
    $D = New-Object 'double[]' ($nx * $ny); $nChg = 0
    for ($a = 0; $a -lt $nx; $a++) { for ($b = 0; $b -lt $ny; $b++) {
        $k = "$($gx0c + $a),$($gy0c + $b)"; $D[$a * $ny + $b] = 1e6
        if ($h.ContainsKey($k) -and $ho.ContainsKey($k) -and [math]::Abs($h[$k] - $ho[$k]) -gt $ChangedMin) { $D[$a * $ny + $b] = 0; $nChg++ }
    } }
    # chamfer 2 passes (unite = Half)
    for ($a = 0; $a -lt $nx; $a++) { for ($b = 0; $b -lt $ny; $b++) {
        $i0 = $a * $ny + $b; $v = $D[$i0]
        if ($a -gt 0) { $t1 = $D[$i0 - $ny] + 1; if ($t1 -lt $v) { $v = $t1 }; if ($b -gt 0) { $t1 = $D[$i0 - $ny - 1] + 1.414; if ($t1 -lt $v) { $v = $t1 } }; if ($b -lt $ny - 1) { $t1 = $D[$i0 - $ny + 1] + 1.414; if ($t1 -lt $v) { $v = $t1 } } }
        if ($b -gt 0) { $t1 = $D[$i0 - 1] + 1; if ($t1 -lt $v) { $v = $t1 } }
        $D[$i0] = $v
    } }
    for ($a = $nx - 1; $a -ge 0; $a--) { for ($b = $ny - 1; $b -ge 0; $b--) {
        $i0 = $a * $ny + $b; $v = $D[$i0]
        if ($a -lt $nx - 1) { $t1 = $D[$i0 + $ny] + 1; if ($t1 -lt $v) { $v = $t1 }; if ($b -lt $ny - 1) { $t1 = $D[$i0 + $ny + 1] + 1.414; if ($t1 -lt $v) { $v = $t1 } }; if ($b -gt 0) { $t1 = $D[$i0 + $ny - 1] + 1.414; if ($t1 -lt $v) { $v = $t1 } } }
        if ($b -lt $ny - 1) { $t1 = $D[$i0 + 1] + 1; if ($t1 -lt $v) { $v = $t1 } }
        $D[$i0] = $v
    } }
    $chg = $true
    Write-Host ("Sommets remodeles : {0}" -f $nChg)
}


# pente (degres) en chaque sommet exterieur
function Get-Slope($gx, $gy) {
    $z0 = $h["$gx,$gy"]; if ($null -eq $z0) { return 0 }
    $m = 0
    foreach ($e in @(@(1, 1), @(1, -1), @(-1, 1), @(-1, -1))) { $v = $h["$($gx + $e[0]),$($gy + $e[1])"]; if ($null -ne $v) { $s = [math]::Atan([math]::Abs($v - $z0) / ($AdtHalf * 1.41421356)) * 180 / [math]::PI; if ($s -gt $m) { $m = $s } } }
    $m
}

function Get-Insert([byte[]]$d, [int]$pos, [int]$len) {
    $n = New-Object byte[] ($d.Length + $len)
    [Array]::Copy($d, 0, $n, 0, $pos); [Array]::Copy($d, $pos, $n, $pos + $len, $d.Length - $pos); , $n
}

# Insere $len octets nuls a $pos dans le fichier, en corrigeant tailles et offsets (MHDR, MCIN, MCNK).
function Invoke-Insert($name, [int]$chunkPos, [int]$pos, [int]$len, [int]$subHdr) {
    $d = $T.Files[$name]
    $d = Get-Insert $d $pos $len
    # taille du sous-chunk et du MCNK
    [Array]::Copy([BitConverter]::GetBytes([BitConverter]::ToInt32($d, $subHdr + 4) + $len), 0, $d, $subHdr + 4, 4)
    [Array]::Copy([BitConverter]::GetBytes([BitConverter]::ToInt32($d, $chunkPos + 4) + $len), 0, $d, $chunkPos + 4, 4)
    # offsets internes du MCNK (relatifs au debut du MCNK)
    foreach ($f in 0x14, 0x18, 0x1C, 0x20, 0x24, 0x2C, 0x58, 0x60, 0x74) {
        $o = $chunkPos + 8 + $f; $v = [BitConverter]::ToUInt32($d, $o)
        if ($v -ne 0 -and ($chunkPos + $v) -ge $pos) { [Array]::Copy([BitConverter]::GetBytes([uint32]($v + $len)), 0, $d, $o, 4) }
    }
    # MHDR (offsets relatifs a 0x14)
    for ($f = 0x18; $f -le 0x40; $f += 4) { $v = [BitConverter]::ToUInt32($d, $f); if ($v -ne 0 -and (0x14 + $v) -gt $pos) { [Array]::Copy([BitConverter]::GetBytes([uint32]($v + $len)), 0, $d, $f, 4) } }
    # MCIN
    $mcin = 0x14 + [BitConverter]::ToUInt32($d, 0x18) + 8
    for ($k = 0; $k -lt 256; $k++) {
        $o = $mcin + 16 * $k; $off = [BitConverter]::ToUInt32($d, $o)
        if ($off -gt $chunkPos) { [Array]::Copy([BitConverter]::GetBytes([uint32]($off + $len)), 0, $d, $o, 4) }
        elseif ($off -eq $chunkPos) { [Array]::Copy([BitConverter]::GetBytes([uint32]([BitConverter]::ToUInt32($d, $o + 4) + $len)), 0, $d, $o + 4, 4) }
    }
    $T.Files[$name] = $d
}

function Get-ChunkList($name) {
    $d = $T.Files[$name]; $i = 0; $list = @(); $tex = @()
    while ($i + 8 -le $d.Length) {
        $tag = -join ([char[]]$d[($i + 3)..$i]); $s = [BitConverter]::ToInt32($d, $i + 4)
        if ($tag -eq 'MTEX') { $tex = @([Text.Encoding]::ASCII.GetString($d, $i + 8, $s).TrimEnd([char]0).Split([char]0)) }
        if ($tag -eq 'MCNK') { $list += $i }
        $i += 8 + $s
    }
    @{ Chunks = $list; Tex = $tex }
}

# couleurs d'apercu par texture
function Get-TexColor($name) {
    if ($name -match 'rock') { return @(120, 120, 130) }
    if ($name -match 'dirt|mud') { return @(140, 100, 60) }
    if ($name -match 'cobble') { return @(170, 160, 140) }
    if ($name -match 'grass|leaves') { return @(70, 120, 50) }
    if ($name -match 'sand|shore') { return @(200, 180, 120) }
    @(255, 0, 255)
}

$prevImgs = @{}
$stats = @{ chunks = 0; added = 0; replaced = 0; rockPx = 0; pathPx = 0 }

foreach ($name in @($T.Files.Keys)) {
    $info = Get-ChunkList $name; $tex = $info.Tex
    $rockId = [array]::IndexOf([string[]]$tex, $RockTexture); $pathId = [array]::IndexOf([string[]]$tex, $PathTexture)
    if ($rockId -lt 0 -or ($Path -and $pathId -lt 0)) { Write-Warning "$name : texture absente du MTEX, tuile ignoree"; continue }
    # effectId de reference par texture
    $effOf = @{}
    foreach ($cp in $info.Chunks) {
        $d = $T.Files[$name]; $n = [BitConverter]::ToUInt32($d, $cp + 8 + 0xC); $ly = $cp + [BitConverter]::ToUInt32($d, $cp + 8 + 0x1C) + 8
        for ($k = 0; $k -lt $n; $k++) { $tid = [int][BitConverter]::ToUInt32($d, $ly + 16 * $k); if (-not $effOf.ContainsKey($tid)) { $effOf[$tid] = [BitConverter]::ToUInt32($d, $ly + 16 * $k + 12) } }
    }

    # chunks de la zone (test des 4 coins et du centre)
    $todo = @()
    for ($ci = 0; $ci -lt $info.Chunks.Count; $ci++) {
        $d = $T.Files[$name]; $b = $info.Chunks[$ci] + 8
        $X0 = $AdtMax - [BitConverter]::ToSingle($d, $b + 0x6C); $Z0 = $AdtMax - [BitConverter]::ToSingle($d, $b + 0x68)
        foreach ($c in @(@(0, 0), @(1, 0), @(0, 1), @(1, 1), @(0.5, 0.5))) { if (Test-PointInPolygon ($X0 + $c[0] * $ChunkSize) ($Z0 + $c[1] * $ChunkSize) $areaPts) { $todo += $ci; break } }
    }
    $dirty = $false; $done = 0; $sw = [Diagnostics.Stopwatch]::StartNew()
    foreach ($ci in $todo) {
        if ($done -gt 0) { $eta = $sw.Elapsed.TotalSeconds / $done * ($todo.Count - $done); Write-Host ("[{0}] chunk {1}/{2} - ecoule {3:N0} s, reste environ {4:N0} s" -f $name, ($done + 1), $todo.Count, $sw.Elapsed.TotalSeconds, $eta) }
        else { Write-Host ("[{0}] {1} chunks a traiter" -f $name, $todo.Count) }
        $done++
        if ($dirty) { $info = Get-ChunkList $name; $dirty = $false }
        $cp = $info.Chunks[$ci]; $d = $T.Files[$name]
        $b = $cp + 8
        $X0 = $AdtMax - [BitConverter]::ToSingle($d, $b + 0x6C); $Z0 = $AdtMax - [BitConverter]::ToSingle($d, $b + 0x68)

        $n = [int][BitConverter]::ToUInt32($d, $b + 0xC)
        $lyHdr = $cp + [BitConverter]::ToUInt32($d, $b + 0x1C); $ly = $lyHdr + 8
        $alHdr = $cp + [BitConverter]::ToUInt32($d, $b + 0x24); $al = $alHdr + 8
        $layers = @(); for ($k = 0; $k -lt $n; $k++) { $layers += , @([int][BitConverter]::ToUInt32($d, $ly + 16 * $k), [BitConverter]::ToUInt32($d, $ly + 16 * $k + 4), [int][BitConverter]::ToUInt32($d, $ly + 16 * $k + 8)) }
        foreach ($L in $layers[1..($n - 1)]) { if ($n -gt 1 -and ($L[1] -band 0x200)) { throw "$name : alpha compresse inattendu" } }

        # poids actuels
        $alArr = New-Object 'byte[][]' $n
        for ($k = 1; $k -lt $n; $k++) { $alArr[$k] = New-Object byte[] 4096; [Array]::Copy($d, $al + $layers[$k][2], $alArr[$k], 0, 4096) }
        $Wl = [PaintCore]::Weights($alArr, $n)
        $W = @{}
        for ($k = 0; $k -lt $n; $k++) {
            $tid = $layers[$k][0]
            if ($W.ContainsKey($tid)) { [PaintCore]::Redistribute([double[][]]@($W[$tid], $Wl[$k]), 1, [int[]]@(0)) } else { $W[$tid] = $Wl[$k] }
        }
        if ($Preview) { $Wc = @{}; foreach ($k in $W.Keys) { $Wc[$k] = $W[$k].Clone() }; $prevImgs["$name|$ci|avant"] = @($X0, $Z0, $Wc, $tex) }

        # pente aux sommets exterieurs du chunk (9x9)
        $gx0 = [int][math]::Round($Z0 / $AdtHalf); $gy0 = [int][math]::Round($X0 / $AdtHalf)
        $sl = New-Object double[] 81
        for ($r = 0; $r -lt 9; $r++) { for ($c = 0; $c -lt 9; $c++) { $sl[$r * 9 + $c] = Get-Slope ($gx0 + 2 * $r) ($gy0 + 2 * $c) } }

        # segments du sentier proches du chunk
        $segs = $null
        if ($pp) {
            $m = $PathWidth / 2 + $PathSoft + 2; $sub = New-Object System.Collections.Generic.List[double]
            for ($k = 0; $k -lt $pp.Count - 1; $k++) {
                $a = $pp[$k]; $c = $pp[$k + 1]
                if ([math]::Max($a[0], $c[0]) -ge $X0 - $m -and [math]::Min($a[0], $c[0]) -le $X0 + $ChunkSize + $m -and [math]::Max($a[1], $c[1]) -ge $Z0 - $m -and [math]::Min($a[1], $c[1]) -le $Z0 + $ChunkSize + $m) { $sub.Add($a[0]); $sub.Add($a[1]); $sub.Add($c[0]); $sub.Add($c[1]) }
            }
            if ($sub.Count) { $segs = $sub.ToArray() }
        }
        $masks = if ($chg) { [PaintCore]::Masks($sl, $X0, $Z0, $Px, $areaFlat, $Feather, $RockFrom, $RockTo, $RockMax, $RockVar, $segs, $PathWidth, $PathSoft, $PathNoise, $D, $ny, $gx0c, $gy0c, $AdtHalf) }
                 else { [PaintCore]::Masks($sl, $X0, $Z0, $Px, $areaFlat, $Feather, $RockFrom, $RockTo, $RockMax, $RockVar, $segs, $PathWidth, $PathSoft, $PathNoise, $null, 0, 0, 0, $AdtHalf) }
        $rkA = $masks[0]; $pwA = $masks[1]
        $stats.rockPx += @($rkA | Where-Object { $_ -gt 0.5 }).Count; $stats.pathPx += @($pwA | Where-Object { $_ -gt 0.5 }).Count

        if (-not $W.ContainsKey($rockId)) { $W[$rockId] = New-Object double[] 4096 }
        if ($Path -and -not $W.ContainsKey($pathId)) { $W[$pathId] = New-Object double[] 4096 }
        $ids = @($W.Keys); $arr = New-Object 'double[][]' $ids.Count; for ($k = 0; $k -lt $ids.Count; $k++) { $arr[$k] = $W[$ids[$k]] }
        $nt = [PaintCore]::Mix($arr, [array]::IndexOf($ids, $rockId), $(if ($Path) { [array]::IndexOf($ids, $pathId) } else { -1 }), $rkA, $pwA)
        if ($nt -eq 0) { if ($Preview) { $prevImgs["$name|$ci|apres"] = $prevImgs["$name|$ci|avant"] }; continue }
        $stats.chunks++

        # choix des calques (4 max) : ordre existant, nouveaux en haut
        $sum = @{}; foreach ($k in $W.Keys) { $sum[$k] = [PaintCore]::Sum($W[$k]) }
        $order = @($layers | ForEach-Object { $_[0] } | Select-Object -Unique)
        foreach ($need in @($rockId, $pathId)) { if ($need -ge 0 -and $sum.ContainsKey($need) -and $sum[$need] -gt 1 -and $order -notcontains $need) { $order += $need } }
        while ($order.Count -gt 4) {
            $drop = $order | Where-Object { $_ -ne $rockId -and $_ -ne $pathId } | Sort-Object { $sum[$_] } | Select-Object -First 1
            $order = @($order | Where-Object { $_ -ne $drop })
            $tmp = New-Object 'double[][]' ($order.Count + 1); for ($k = 0; $k -lt $order.Count; $k++) { $tmp[$k] = $W[$order[$k]] }; $tmp[$order.Count] = $W[$drop]
            [PaintCore]::Redistribute($tmp, $order.Count, [int[]](0..($order.Count - 1)))
            $stats.replaced++
        }
        # textures sans calque : poids rendu au calque de base
        foreach ($k in @($W.Keys)) { if ($order -notcontains $k) { [PaintCore]::Redistribute([double[][]]@($W[$order[0]], $W[$k]), 1, [int[]]@(0)) } }

        # nouvelles valeurs d'alpha
        $Wo = New-Object 'double[][]' $order.Count; for ($k = 0; $k -lt $order.Count; $k++) { $Wo[$k] = $W[$order[$k]] }
        $alphas = [PaintCore]::Encode($Wo)

        # ecriture : agrandir MCLY / MCAL si besoin
        $add = $order.Count - $n
        if ($add -gt 0) {
            $mcalEnd = $al + [BitConverter]::ToInt32($d, $alHdr + 4)
            Invoke-Insert $name $cp $mcalEnd (4096 * $add) $alHdr
            $d = $T.Files[$name]; $o = $cp + 8 + 0x28; [Array]::Copy([BitConverter]::GetBytes([BitConverter]::ToUInt32($d, $o) + 4096 * $add), 0, $d, $o, 4)
            Invoke-Insert $name $cp ($ly + 16 * $n) (16 * $add) $lyHdr
            $d = $T.Files[$name]
            [Array]::Copy([BitConverter]::GetBytes([uint32]$order.Count), 0, $d, $b + 0xC, 4)
            $stats.added += $add; $dirty = $true
        }
        $d = $T.Files[$name]
        $lyHdr = $cp + [BitConverter]::ToUInt32($d, $b + 0x1C); $ly = $lyHdr + 8
        $alHdr = $cp + [BitConverter]::ToUInt32($d, $b + 0x24); $al = $alHdr + 8
        for ($j = 0; $j -lt $order.Count; $j++) {
            $tid = $order[$j]; $o = $ly + 16 * $j
            $old = if ($j -lt $n) { $layers[$j] } else { $null }
            $flags = if ($j -eq 0) { 0 } else { 0x100 }
            if ($old -and $old[0] -eq $tid) { $flags = ($old[1] -band (-bnot 0x200)); if ($j -gt 0) { $flags = $flags -bor 0x100 } }
            $eff = if ($old -and $old[0] -eq $tid) { [BitConverter]::ToUInt32($d, $o + 12) } elseif ($effOf.ContainsKey($tid)) { $effOf[$tid] } else { 0 }
            [Array]::Copy([BitConverter]::GetBytes([uint32]$tid), 0, $d, $o, 4)
            [Array]::Copy([BitConverter]::GetBytes([uint32]$flags), 0, $d, $o + 4, 4)
            [Array]::Copy([BitConverter]::GetBytes([uint32]([math]::Max(0, $j - 1) * 4096)), 0, $d, $o + 8, 4)
            [Array]::Copy([BitConverter]::GetBytes([uint32]$eff), 0, $d, $o + 12, 4)
            if ($j -gt 0) { [Array]::Copy($alphas[$j - 1], 0, $d, $al + ($j - 1) * 4096, 4096) }
        }
        if ($Preview) {
            $Wn = @{}; foreach ($k in $order) { $Wn[$k] = $W[$k] }
            $prevImgs["$name|$ci|apres"] = @($X0, $Z0, $Wn, $tex)
        }
    }
}
Write-Host ("Chunks repeints : {0}, calques ajoutes : {1}, textures retirees : {2}, pixels roche {3:N0} ({4:N0} m2), pixels chemin {5:N0} ({6:N0} m2)" -f $stats.chunks, $stats.added, $stats.replaced, $stats.rockPx, ($stats.rockPx * $Px * $Px), $stats.pathPx, ($stats.pathPx * $Px * $Px))
Save-AdtFiles $T $OutDir
Write-Host "Ecrit dans : $OutDir"

if ($Preview) {
    Add-Type -AssemblyName System.Drawing
    foreach ($phase in 'avant', 'apres') {
        $items = $prevImgs.Keys | Where-Object { $_ -like "*|$phase" } | ForEach-Object { , $prevImgs[$_] }
        if (-not $items) { continue }
        $minX = ($items | ForEach-Object { $_[0] } | Measure-Object -Minimum).Minimum; $minZ = ($items | ForEach-Object { $_[1] } | Measure-Object -Minimum).Minimum
        $maxX = ($items | ForEach-Object { $_[0] } | Measure-Object -Maximum).Maximum + $ChunkSize; $maxZ = ($items | ForEach-Object { $_[1] } | Measure-Object -Maximum).Maximum + $ChunkSize
        $S = 2; $bmp = New-Object Drawing.Bitmap ([int](($maxX - $minX) / $Px * $S)), ([int](($maxZ - $minZ) / $Px * $S))
        foreach ($it in $items) {
            $ox = [int](($it[0] - $minX) / $Px); $oz = [int](($it[1] - $minZ) / $Px)
            for ($p = 0; $p -lt 4096; $p++) {
                $rr = 0; $gg = 0; $bb = 0
                foreach ($k in $it[2].Keys) { $w = $it[2][$k][$p]; $col = Get-TexColor $it[3][$k]; $rr += $w * $col[0]; $gg += $w * $col[1]; $bb += $w * $col[2] }
                $c = [Drawing.Color]::FromArgb([int][math]::Min(255, $rr), [int][math]::Min(255, $gg), [int][math]::Min(255, $bb))
                for ($a = 0; $a -lt $S; $a++) { for ($e = 0; $e -lt $S; $e++) { $bmp.SetPixel((($ox + $p % 64) * $S + $a), (($oz + [math]::Floor($p / 64)) * $S + $e), $c) } }
            }
        }
        $g = [Drawing.Graphics]::FromImage($bmp); $pen = New-Object Drawing.Pen ([Drawing.Color]::Red), 1
        if ($pp) { for ($k = 0; $k -lt $pp.Count - 1; $k++) { $g.DrawLine($pen, [float](($pp[$k][0] - $minX) / $Px * $S), [float](($pp[$k][1] - $minZ) / $Px * $S), [float](($pp[$k + 1][0] - $minX) / $Px * $S), [float](($pp[$k + 1][1] - $minZ) / $Px * $S)) } }
        $fnt = New-Object Drawing.Font 'Segoe UI', 9
        $g.DrawString(("N ^  X {0:N0}-{1:N0}  Z {2:N0}-{3:N0}  gris=roche brun=terre beige=paves vert=herbe" -f $minX, $maxX, $minZ, $maxZ), $fnt, [Drawing.Brushes]::White, 4, 4); $g.Dispose()
        $f = Join-Path $OutDir "textures-$phase.png"; $bmp.Save($f); $bmp.Dispose(); Write-Host "Apercu : $f"
    }
}
