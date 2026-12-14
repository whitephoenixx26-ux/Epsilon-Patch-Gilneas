<#
.SYNOPSIS
  Verifie que les ground effects convertis correspondent a ceux des ADT Noggit (detection du "Sodague").

.DESCRIPTION
  Compare, calque par calque, l'effectId des ADT 3.3.5 du projet Noggit et celui des tex0 convertis.
  LECTURE SEULE. Code de sortie 1 si au moins une tuile differe.

.EXAMPLE
  .\scripts\check-groundeffects.ps1
#>
[CmdletBinding()]
param(
    [string]$NoggitMapDir = 'E:\noggit\RelWithDebInfo\projects\gilneas2\world\maps\gilneas2',
    [string]$ConvertedDir = (Join-Path $PSScriptRoot '..\patch\gilneas2\world\maps\Gilneas2')
)

$ErrorActionPreference = 'Stop'

function Read-Tag([byte[]]$d, [int]$i) { -join ([char[]]$d[($i + 3)..$i]) }

# ADT 3.3.5 : effectId de chaque calque, dans l'ordre des MCNK
function Get-SourceEffects([string]$path) {
    $d = [IO.File]::ReadAllBytes($path); $i = 0
    while ($i + 8 -le $d.Length) {
        $size = [BitConverter]::ToInt32($d, $i + 4)
        if ((Read-Tag $d $i) -eq 'MCNK') {
            $nl  = [BitConverter]::ToUInt32($d, $i + 8 + 0xC)
            $ofs = [BitConverter]::ToUInt32($d, $i + 8 + 0x1C)
            for ($k = 0; $k -lt $nl; $k++) { [BitConverter]::ToUInt32($d, $i + $ofs + 8 + $k * 16 + 12) }
        }
        $i += 8 + $size
    }
}

# tex0 moderne : effectId de chaque calque, dans l'ordre des MCNK
function Get-ConvertedEffects([string]$path) {
    $d = [IO.File]::ReadAllBytes($path); $i = 0
    while ($i + 8 -le $d.Length) {
        $size = [BitConverter]::ToInt32($d, $i + 4)
        if ((Read-Tag $d $i) -eq 'MCNK') {
            $j = $i + 8; $end = $i + 8 + $size
            while ($j + 8 -le $end) {
                $ss = [BitConverter]::ToInt32($d, $j + 4)
                if ((Read-Tag $d $j) -eq 'MCLY') { for ($k = 0; $k -lt $ss / 16; $k++) { [BitConverter]::ToUInt32($d, $j + 8 + 16 * $k + 12) } }
                $j += 8 + $ss
            }
        }
        $i += 8 + $size
    }
}

$bad = @(); $ok = 0
foreach ($src in Get-ChildItem (Join-Path $NoggitMapDir '*.adt') | Sort-Object Name) {
    $tex0 = Join-Path $ConvertedDir ($src.BaseName + '_tex0.adt')
    if (-not (Test-Path $tex0)) { continue }
    $a = @(Get-SourceEffects $src.FullName); $b = @(Get-ConvertedEffects $tex0)
    $tile = $src.BaseName -replace '^gilneas2_', ''
    if ($a.Count -ne $b.Count) { $bad += "$tile (nombre de calques different : $($a.Count) / $($b.Count))"; continue }
    $diff = 0; for ($k = 0; $k -lt $a.Count; $k++) { if ($a[$k] -ne $b[$k]) { $diff++ } }
    if ($diff) { $bad += "$tile ($diff/$($a.Count) calques)" } else { $ok++ }
}

Write-Host "Tuiles conformes : $ok"
Write-Host "Tuiles en ecart  : $($bad.Count)"
foreach ($t in $bad) { Write-Host "  [ECART] $t" }
if ($bad.Count) { exit 1 }
Write-Host 'Ground effects OK.'
exit 0
