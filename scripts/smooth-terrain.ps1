<#
.SYNOPSIS
  Fluidifie un sentier (profil en long lisse, devers plat) et lisse legerement des zones.

.DESCRIPTION
  Couloir (-Path) : les sommets de la bande centrale (-Band) prennent l'altitude d'un profil en long
  lisse (moyenne gaussienne sur -Sigma metres d'abscisse) ; raccord progressif sur -Blend de chaque cote.
  Le devers reste plat, la largeur praticable est conservee.
  Zones (-Polygon) : passes de lissage laplacien d'intensite -Strength.
  Lit -MapDir, ecrit dans -OutDir (jamais en place).
#>
[CmdletBinding()]
param(
    [string]$MapDir  = 'E:\noggit\RelWithDebInfo\projects\gilneas2\world\maps\gilneas2',
    [Parameter(Mandatory)][string]$OutDir,
    [string[]]$Tiles = @('26_35', '27_35'),
    [string[]]$Path,
    [double]$Band     = 6,     # largeur de la bande praticable (m)
    [double]$Blend    = 4,     # raccord de chaque cote (m)
    [double]$Sigma    = 5,     # lissage du profil en long (m)
    [string[]]$Polygon,
    [int]$Passes      = 2,
    [double]$Strength = 0.4
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\AdtTerrain.ps1"
if ((Resolve-Path $MapDir).Path -eq [IO.Path]::GetFullPath($OutDir).TrimEnd('\')) { throw 'OutDir doit etre different de MapDir.' }

$T = Read-AdtTerrain -Dir $MapDir -Tiles $Tiles; $h = $T.H; $new = $h.Clone(); $changed = @{}

if ($Path) {
    $pp = Get-ChaikinPoints (ConvertTo-Points $Path) 3
    $info = @{}; $samples = New-Object System.Collections.ArrayList
    foreach ($k in $h.Keys) {
        $p = $k -split ','; $X = [int]$p[1] * $AdtHalf; $Z = [int]$p[0] * $AdtHalf
        $r = Get-PolylineDistance $X $Z $pp
        if ($r[0] -lt $Band / 2 + $Blend) { $info[$k] = $r; if ($r[0] -lt $Band / 2) { [void]$samples.Add(@($r[1], $h[$k])) } }
    }
    # profil en long lisse
    $prof = @{}
    $Lmax = [int][math]::Ceiling((@($samples | ForEach-Object { $_[0] }) | Measure-Object -Maximum).Maximum)
    for ($L = 0; $L -le $Lmax; $L++) {
        $sw = 0; $sz = 0
        foreach ($s in $samples) { $d = $s[0] - $L; if ([math]::Abs($d) -lt 3 * $Sigma) { $wt = [math]::Exp(- $d * $d / (2 * $Sigma * $Sigma)); $sw += $wt; $sz += $wt * $s[1] } }
        if ($sw -gt 0) { $prof[$L] = $sz / $sw }
    }
    foreach ($k in $info.Keys) {
        $r = $info[$k]; $L0 = [math]::Floor($r[1]); $f = $r[1] - $L0
        $a = $prof[[int]$L0]; $b = $prof[[int]$L0 + 1]; if ($null -eq $a) { $a = $b }; if ($null -eq $b) { $b = $a }; if ($null -eq $a) { continue }
        $target = $a * (1 - $f) + $b * $f
        $wk = if ($r[0] -le $Band / 2) { 1.0 } else { $u = 1 - ($r[0] - $Band / 2) / $Blend; $u * $u * (3 - 2 * $u) }
        $new[$k] = $h[$k] * (1 - $wk) + $target * $wk; $changed[$k] = 1
    }
    $grades = for ($L = 1; $L -le $Lmax; $L++) { if ($prof.ContainsKey($L) -and $prof.ContainsKey($L - 1)) { [math]::Atan([math]::Abs($prof[$L] - $prof[$L - 1])) * 180 / [math]::PI } }
    Write-Host ("Profil en long : {0} m, pente max {1:N0} deg, moyenne {2:N0} deg" -f $Lmax, ($grades | Measure-Object -Maximum).Maximum, ($grades | Measure-Object -Average).Average)
}

if ($Polygon) {
    $poly = ConvertTo-Points $Polygon
    $keys = @($h.Keys | Where-Object { $p = $_ -split ','; Test-PointInPolygon ([int]$p[1] * $AdtHalf) ([int]$p[0] * $AdtHalf) $poly })
    for ($it = 0; $it -lt $Passes; $it++) {
        $tmp = @{}
        foreach ($k in $keys) {
            $p = $k -split ','; $gx = [int]$p[0]; $gy = [int]$p[1]; $s = 0; $c = 0
            foreach ($e in @(@(1, 1), @(1, -1), @(-1, 1), @(-1, -1))) { $v = $new["$($gx + $e[0]),$($gy + $e[1])"]; if ($null -ne $v) { $s += $v; $c++ } }
            if ($c) { $tmp[$k] = (1 - $Strength) * $new[$k] + $Strength * $s / $c }
        }
        foreach ($k in $tmp.Keys) { $new[$k] = $tmp[$k]; $changed[$k] = 1 }
    }
}

$keys = @($changed.Keys); $dz = $keys | ForEach-Object { [math]::Abs($new[$_] - $h[$_]) }
Write-Host ("Sommets modifies : {0}. Ecart moyen {1:N2} m, max {2:N1} m" -f $keys.Count, ($dz | Measure-Object -Average).Average, ($dz | Measure-Object -Maximum).Maximum)
Set-AdtHeights $T $new $keys
Save-AdtFiles $T $OutDir
Write-Host "Ecrit dans : $OutDir"
