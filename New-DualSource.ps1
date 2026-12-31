# Prepara una cartella sorgente per NTLite partendo da una ISO ufficiale di Windows 11:
# copia i file della ISO e crea install.wim con due copie dell'edizione scelta,
# chiamate "<edizione> <versione> - Defender Off" e "... - Defender On".
# Esempio:
#   powershell -ExecutionPolicy Bypass -File C:\KinetixOS-win\New-DualSource.ps1 -IsoPath "D:\Win11.iso" -Destination "C:\W11XL\Source" -Version 26H2
param(
    [Parameter(Mandatory)][string]$IsoPath,
    [Parameter(Mandatory)][string]$Destination,
    [string]$Edition = 'Windows 11 Pro',
    [string]$Version = '26H2',
    [string]$Wimlib
)
$ErrorActionPreference = 'Stop'
if (-not $Wimlib) {
    # Prima la copia nella cartella Tools, poi quella di NTLite installato
    $Wimlib = Join-Path $PSScriptRoot 'Tools\wimlib\libwim-15.dll'
    if (-not (Test-Path $Wimlib)) { $Wimlib = 'C:\Program Files\NTLite\Tools\wimlib\x64\libwim-15.dll' }
}
$Log = Join-Path $PSScriptRoot ("Logs\New-DualSource-{0:yyyyMMdd-HHmmss}.log" -f (Get-Date))
New-Item -ItemType Directory -Force $Destination, (Split-Path $Log) | Out-Null
function Write-Log([string]$m) { $l = "{0:HH:mm:ss} {1}" -f (Get-Date), $m; Add-Content $Log $l -Encoding UTF8; Write-Host $l }
if (-not (Test-Path -LiteralPath $IsoPath)) { throw "ISO non trovata: $IsoPath" }
$useWimlib = Test-Path $Wimlib
if (-not $useWimlib) { Write-Log "wimlib non trovata ($Wimlib): imposto solo il nome interno con DISM; nel Setup le due versioni potrebbero apparire entrambe come '$Edition'." }
if (Get-ChildItem $Destination -Force | Select-Object -First 1) { throw "La cartella $Destination non e vuota: usane una nuova" }

# Nome mostrato nel Setup: "KinetixOS-win 26H2 - Defender Off/On" (Apply-KinetixOS.ps1 cerca "Defender Off")
$nOff = "KinetixOS-win $Version - Defender Off"; $nOn = "KinetixOS-win $Version - Defender On"
$dstWim = Join-Path $Destination 'sources\install.wim'
$img = Mount-DiskImage -ImagePath $IsoPath -Access ReadOnly -StorageType ISO -PassThru
try {
    $drv = ($img | Get-Volume).DriveLetter + ':'
    Write-Log "ISO montata in sola lettura su $drv"
    & robocopy.exe "$drv\" $Destination /E /XF install.wim install.esd /NFL /NDL /NJH /NJS /R:1 /W:1 | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "robocopy fallito ($LASTEXITCODE)" }
    Get-ChildItem $Destination -Recurse -File | ForEach-Object { $_.IsReadOnly = $false }
    $srcWim = if (Test-Path "$drv\sources\install.wim") { "$drv\sources\install.wim" } else { "$drv\sources\install.esd" }
    $index = (Get-WindowsImage -ImagePath $srcWim | Where-Object ImageName -EQ $Edition | Select-Object -First 1).ImageIndex
    if (-not $index) { throw "Edizione '$Edition' non trovata. Disponibili: $((Get-WindowsImage -ImagePath $srcWim).ImageName -join ', ')" }
    Write-Log "Edizione '$Edition' = indice $index di $srcWim"
    foreach ($n in $nOff, $nOn) {
        Write-Log "Export -> '$n'"
        & dism.exe /Export-Image "/SourceImageFile:$srcWim" "/SourceIndex:$index" "/DestinationImageFile:$dstWim" "/DestinationName:$n" /Compress:max /CheckIntegrity | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "DISM export fallito ($LASTEXITCODE)" }
    }
}
finally { Dismount-DiskImage -ImagePath $IsoPath | Out-Null; Write-Log 'ISO smontata' }

if ($useWimlib) {
Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public static class WimLibDual {
  [DllImport(@"$Wimlib", CharSet=CharSet.Unicode)] public static extern int wimlib_global_init(int flags);
  [DllImport(@"$Wimlib", CharSet=CharSet.Unicode)] public static extern int wimlib_open_wim(string path, int flags, out IntPtr wim);
  [DllImport(@"$Wimlib", CharSet=CharSet.Unicode)] public static extern int wimlib_set_image_property(IntPtr wim, int image, string name, string value);
  [DllImport(@"$Wimlib", CharSet=CharSet.Unicode)] public static extern int wimlib_overwrite(IntPtr wim, int flags, uint threads);
  [DllImport(@"$Wimlib", CharSet=CharSet.Unicode)] public static extern void wimlib_free(IntPtr wim);
}
"@
[void][WimLibDual]::wimlib_global_init(0)
$h = [IntPtr]::Zero
$rc = [WimLibDual]::wimlib_open_wim($dstWim, 0, [ref]$h); if ($rc -ne 0) { throw "wimlib_open_wim $rc" }
try {
    $names = @{ 1 = $nOff; 2 = $nOn }
    foreach ($i in 1, 2) {
        foreach ($prop in 'NAME', 'DISPLAYNAME', 'DESCRIPTION', 'DISPLAYDESCRIPTION') {
            $rc = [WimLibDual]::wimlib_set_image_property($h, $i, $prop, $names[$i]); if ($rc -ne 0) { throw "wimlib_set_image_property $prop $rc" }
        }
    }
    $rc = [WimLibDual]::wimlib_overwrite($h, 0, 0); if ($rc -ne 0) { throw "wimlib_overwrite $rc" }
}
finally { [WimLibDual]::wimlib_free($h) }
}
Get-WindowsImage -ImagePath $dstWim | ForEach-Object { Write-Log ("Indice {0}: {1}" -f $_.ImageIndex, $_.ImageName) }
foreach ($f in 'autounattend.xml', 'sources\ei.cfg', 'sources\pid.txt') { if (Test-Path (Join-Path $Destination $f)) { Write-Log "ATTENZIONE: presente $f" } }
Write-Log 'COMPLETATO'
