<#
.SYNOPSIS
  Retire le flag "reflexion cubemap" (MCLY 0x400) des calques dont la texture n'est pas une cubemap.

.DESCRIPTION
  Cause de la "Goudrongue" (terrain noir en jeu) : quand on remplace (Swap) dans Noggit une texture
  "tileset/terrain cube maps/tcb_*" par une texture normale, le calque garde le flag 0x400.
  Noggit (rendu 3.3.5) l'ignore, le client moderne l'applique et rend du noir.

  Travaille sur les ADT 3.3.5 du projet Noggit. Par defaut : rapport seulement, rien n'est ecrit.
  Avec -Apply : sauvegarde des ADT concernees dans backups\fix-cubemap-<date>\, puis modification
  sur place (4 octets par calque, taille du fichier inchangee).
  FERMER NOGGIT AVANT -Apply : une sauvegarde Noggit ulterieure ecraserait la correction.
  Ensuite : rouvrir Noggit, sauvegarder les tuiles (ou lancer MapUpconverter) pour reconvertir.

.EXAMPLE
  .\scripts\fix-cubemap-flags.ps1
  .\scripts\fix-cubemap-flags.ps1 -Apply
#>
[CmdletBinding()]
param(
    [string]$MapDir     = 'E:\noggit\RelWithDebInfo\projects\gilneas2\world\maps\gilneas2',
    [string]$BackupRoot = (Join-Path $PSScriptRoot '..\backups'),
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$CubemapFlag = 0x400

if (-not (Test-Path $MapDir)) { throw "Dossier introuvable : $MapDir" }

# Renvoie la liste des calques a corriger : offset du champ flags, chunk, texture.
function Get-BadLayers([byte[]]$d) {
    $tex = @(); $bad = @(); $i = 0
    while ($i + 8 -le $d.Length) {
        $tag  = -join ([char[]]$d[($i + 3)..$i])
        $size = [BitConverter]::ToInt32($d, $i + 4)
        if ($tag -eq 'MTEX') {
            $tex = [Text.Encoding]::ASCII.GetString($d, $i + 8, $size).Split([char]0) | Where-Object { $_ }
        }
        if ($tag -eq 'MCNK') {
            $ix  = [BitConverter]::ToUInt32($d, $i + 8 + 0x4)
            $iy  = [BitConverter]::ToUInt32($d, $i + 8 + 0x8)
            $nl  = [BitConverter]::ToUInt32($d, $i + 8 + 0xC)
            $ofs = [BitConverter]::ToUInt32($d, $i + 8 + 0x1C)   # ofsLayer, relatif au debut du MCNK
            for ($k = 0; $k -lt $nl; $k++) {
                $o     = $i + $ofs + 8 + $k * 16
                $name  = $tex[[BitConverter]::ToUInt32($d, $o)]
                $flags = [BitConverter]::ToUInt32($d, $o + 4)
                if (($flags -band $CubemapFlag) -and ($name -notmatch 'terrain cube maps')) {
                    $bad += [pscustomobject]@{ Offset = $o + 4; Flags = $flags; Chunk = "$ix,$iy"; Tex = $name }
                }
            }
        }
        $i += 8 + $size
    }
    $bad
}

$backup = Join-Path $BackupRoot ("fix-cubemap-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
$total = 0

foreach ($f in Get-ChildItem (Join-Path $MapDir '*.adt')) {
    $d   = [IO.File]::ReadAllBytes($f.FullName)
    $bad = @(Get-BadLayers $d)
    if ($bad.Count -eq 0) { continue }
    $total += $bad.Count
    $textures = ($bad | Group-Object Tex | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join ', '
    Write-Host ("{0} : {1} calque(s) - {2}" -f $f.Name, $bad.Count, $textures)

    if ($Apply) {
        New-Item -ItemType Directory -Force -Path $backup | Out-Null
        Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $backup $f.Name)
        foreach ($b in $bad) {
            $new = [BitConverter]::GetBytes([uint32]($b.Flags -band (-bnot $CubemapFlag)))
            [Array]::Copy($new, 0, $d, $b.Offset, 4)
        }
        [IO.File]::WriteAllBytes($f.FullName, $d)
    }
}

if ($total -eq 0) { Write-Host 'Aucun calque a corriger.'; exit 0 }
if ($Apply) { Write-Host "Corrige : $total calque(s). Sauvegarde : $backup" }
else        { Write-Host "$total calque(s) a corriger. Relancer avec -Apply (Noggit ferme)." }
exit 0
