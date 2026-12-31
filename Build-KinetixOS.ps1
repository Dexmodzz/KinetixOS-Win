# Crea la ISO KinetixOS-win SENZA NTLite: da una ISO ufficiale di Windows 11 fino alla ISO finale.
#  1. New-DualSource.ps1: monta la ISO in sola lettura, copia i file, la smonta e crea le versioni
#     "Defender Off" e "Defender On" in install.wim
#  2. per ogni versione: monta con DISM, esegue Apply-KinetixOS.ps1, pulisce WinSxS (ResetBase), salva
#  3. ricomprime install.wim
#  4. crea la ISO avviabile BIOS+UEFI con oscdimg (Windows ADK, Deployment Tools) e ne verifica l'avvio
# Il lavoro gira in un processo NASCOSTO; la finestra visibile mostra solo l'avanzamento leggendo il log,
# quindi cliccarci dentro o selezionare testo non ferma mai la creazione.
# Si ferma al primo errore: l'immagine montata viene scartata, la ISO di partenza non viene mai modificata.
# Uso: trascina la ISO su Crea-ISO-KinetixOS.cmd, oppure
#   powershell -ExecutionPolicy Bypass -File C:\KinetixOS-win\Build-KinetixOS.ps1 -IsoPath "D:\Win11.iso" [-OutIso "D:\KinetixOS-win.iso"]
param(
    [string]$IsoPath,
    [string]$OutIso,
    [string]$WorkDir = 'C:\KinetixOSWork',
    [string]$Edition = 'Windows 11 Pro',
    [string]$Version = '26H2',
    [switch]$SkipResetBase,
    [switch]$Pause,
    [switch]$Worker,
    [string]$LogPath,
    [string]$Oscdimg,
    [string]$Wimlib
)
$ErrorActionPreference = 'Stop'
$Here = $PSScriptRoot
function Exit-Viewer([int]$Code) { if ($Pause) { Write-Host ''; Read-Host 'Premi INVIO per chiudere' | Out-Null }; exit $Code }

if (-not $Worker) {
    # ================================================================ finestra visibile
    if ([string]::IsNullOrWhiteSpace($IsoPath)) {
        Add-Type -AssemblyName System.Windows.Forms
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Title = 'Scegli la ISO di Windows 11 da trasformare'
        $dlg.Filter = 'Immagini ISO (*.iso)|*.iso'
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { Write-Host 'Nessuna ISO scelta.'; exit 1 }
        $IsoPath = $dlg.FileName
    }
    if (-not (Test-Path -LiteralPath $IsoPath -PathType Leaf)) { Write-Host "ISO non trovata: $IsoPath"; Exit-Viewer 1 }
    $IsoPath = (Resolve-Path -LiteralPath $IsoPath).ProviderPath
    if ([string]::IsNullOrWhiteSpace($OutIso)) {
        # ISO finale accanto all'originale: KinetixOS-win.iso (con data e ora se esiste gia)
        $base = Join-Path (Split-Path -Parent $IsoPath) 'KinetixOS-win'
        $OutIso = "$base.iso"
        if (Test-Path -LiteralPath $OutIso) { $OutIso = "{0}_{1:yyyyMMdd-HHmmss}.iso" -f $base, (Get-Date) }
    }
    $common = @('-IsoPath', "`"$IsoPath`"", '-OutIso', "`"$OutIso`"", '-WorkDir', "`"$WorkDir`"", '-Edition', "`"$Edition`"", '-Version', $Version)
    if ($SkipResetBase) { $common += '-SkipResetBase' }

    # Senza permessi di amministratore: mi riavvio con i permessi (richiesta di Windows).
    if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Start-Process powershell.exe -Verb RunAs -ArgumentList (@('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"") + $common + '-Pause')
        exit 0
    }

    # ---- dipendenze: prima la copia nella cartella Tools, poi il programma installato,
    #      altrimenti lo installo in automatico con winget (Windows ADK / NTLite).
    function Install-WithWinget([string]$Id, [string[]]$Extra) {
        $wg = Get-Command winget.exe -ErrorAction SilentlyContinue
        if (-not $wg) { Write-Host "winget non disponibile: installa a mano $Id (vedi LEGGIMI-BUILD.txt)" -ForegroundColor Red; Exit-Viewer 1 }
        Write-Host "Installo $Id con winget (qualche minuto)..." -ForegroundColor Cyan
        & $wg.Source install --id $Id --exact --silent --accept-package-agreements --accept-source-agreements --disable-interactivity @Extra
        Write-Host "winget: codice $LASTEXITCODE"
    }
    $adkOsc = 'C:\Program Files (x86)\Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe'
    if (-not $Oscdimg) { $Oscdimg = Join-Path $Here 'Tools\oscdimg.exe' }
    if (-not (Test-Path $Oscdimg)) { $Oscdimg = $adkOsc }
    if (-not (Test-Path $Oscdimg)) {
        # Solo la parte "Deployment Tools" di Windows ADK (contiene oscdimg)
        Install-WithWinget 'Microsoft.WindowsADK' @('--override', '/features OptionId.DeploymentTools /quiet /norestart /ceip off')
        if (-not (Test-Path $Oscdimg)) { Write-Host "oscdimg ancora mancante dopo l'installazione di Windows ADK" -ForegroundColor Red; Exit-Viewer 1 }
    }
    $ntlWim = 'C:\Program Files\NTLite\Tools\wimlib\x64\libwim-15.dll'
    if (-not $Wimlib) { $Wimlib = Join-Path $Here 'Tools\wimlib\libwim-15.dll' }
    if (-not (Test-Path $Wimlib)) { $Wimlib = $ntlWim }
    if (-not (Test-Path $Wimlib)) {
        Install-WithWinget 'Nlitesoft.NTLite' @()
        if (-not (Test-Path $Wimlib)) { Write-Host 'wimlib ancora mancante dopo l''installazione di NTLite' -ForegroundColor Red; Exit-Viewer 1 }
    }
    Write-Host "oscdimg : $Oscdimg"
    Write-Host "wimlib  : $Wimlib"
    $common += @('-Oscdimg', "`"$Oscdimg`"", '-Wimlib', "`"$Wimlib`"")

    $running = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -match 'Build-KinetixOS\.ps1' -and $_.CommandLine -match '-Worker' }
    if ($running) { Write-Host 'Una creazione ISO e'' gia'' in corso: attendi che finisca.'; Exit-Viewer 1 }

    New-Item -ItemType Directory -Force (Join-Path $Here 'Logs') | Out-Null
    $LogPath = Join-Path $Here ("Logs\Build-{0:yyyyMMdd-HHmmss}.log" -f (Get-Date))
    $workerArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$PSCommandPath`"") + $common + @('-Worker', '-LogPath', "`"$LogPath`"")
    $proc = Start-Process powershell.exe -ArgumentList $workerArgs -WindowStyle Hidden -PassThru

    try { $Host.UI.RawUI.WindowTitle = 'Creazione ISO KinetixOS-win' } catch { }
    Write-Host 'Creazione ISO KinetixOS-win avviata.' -ForegroundColor Cyan
    Write-Host "ISO di partenza : $IsoPath"
    Write-Host "ISO finale      : $OutIso"
    Write-Host 'Il lavoro continua anche se clicchi in questa finestra o la chiudi. Dura circa 30-40 minuti.'
    Write-Host ''
    $start = Get-Date; $shown = 0; $result = $null
    while ($true) {
        if (Test-Path -LiteralPath $LogPath) {
            $all = @(Get-Content -LiteralPath $LogPath -Encoding UTF8)
            for ($i = $shown; $i -lt $all.Count; $i++) {
                $line = $all[$i]
                $color = if ($line -match 'ERRORE') { 'Red' } elseif ($line -match 'COMPLETATO') { 'Green' } else { 'Gray' }
                Write-Host ("`r" + $line.PadRight(100)) -ForegroundColor $color
                if ($line -match 'COMPLETATO\. ') { $result = 0 } elseif ($line -match 'ERRORE, mi fermo') { $result = 1 }
            }
            $shown = $all.Count
        }
        if ($proc.HasExited) { break }
        $el = (Get-Date) - $start
        Write-Host ("`r  in corso... {0:00}:{1:00}" -f [int][Math]::Floor($el.TotalMinutes), $el.Seconds) -NoNewline
        Start-Sleep -Seconds 2
    }
    Write-Host ''
    if ($null -eq $result) { $result = if ($proc.ExitCode -eq 0) { 0 } else { 1 } }
    if ($result -eq 0) { Write-Host "FATTO: $OutIso" -ForegroundColor Green } else { Write-Host "NON COMPLETATO: vedi il log $LogPath" -ForegroundColor Red }
    Exit-Viewer $result
}

# ==================================================================== processo nascosto (lavoro)
$Media = Join-Path $WorkDir 'Media'; $Mnt = Join-Path $WorkDir 'Mount'
$Log = $LogPath
New-Item -ItemType Directory -Force (Split-Path $Log) | Out-Null
function Write-Log([string]$m) { $l = "{0:HH:mm:ss} {1}" -f (Get-Date), $m; Add-Content -LiteralPath $Log $l -Encoding UTF8 }
function Invoke-Child([string]$Script, [string[]]$ChildArgs) {
    # Esegue uno script figlio e riporta le sue righe nel log principale.
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Here $Script) @ChildArgs 2>&1 | ForEach-Object {
        $t = "$_".Trim(); if ($t) { Write-Log "   $($t -replace '^\d\d:\d\d:\d\d ', '')" }
    }
    $code = $LASTEXITCODE; $ErrorActionPreference = $prev
    return $code
}

$mounted = $false
try {
    # ---- controlli iniziali
    if (-not (Test-Path -LiteralPath $IsoPath)) { throw "ISO non trovata: $IsoPath" }
    if (-not (Test-Path $Oscdimg)) { throw "oscdimg non trovato: installa Windows ADK con 'Deployment Tools' ($Oscdimg)" }
    foreach ($f in 'Apply-KinetixOS.ps1', 'OfflineReg.cs', 'TweakPlan.json', 'New-DualSource.ps1', 'autounattend.xml', 'Set-OobeLocale.ps1') { if (-not (Test-Path (Join-Path $Here $f))) { throw "Manca $f in $Here" } }
    if (Test-Path -LiteralPath $OutIso) { throw "Il file $OutIso esiste gia: scegli un altro -OutIso." }
    $marker = Join-Path $WorkDir '.kinetixoswork'
    if (Test-Path $WorkDir) {
        # Cartella di lavoro lasciata da una creazione precedente: la svuoto solo se e' mia e non c'e' nulla montato.
        if (-not (Test-Path $marker)) { throw "La cartella $WorkDir esiste e non e' una cartella di lavoro di questo script: usa -WorkDir con una cartella nuova." }
        if (Get-WindowsImage -Mounted | Where-Object { $_.Path -like "*$Mnt*" }) { throw "C'e' ancora un'immagine montata in ${Mnt}: smontala prima (Dismount-WindowsImage -Path $Mnt -Discard)." }
        Write-Log "Svuoto la cartella di lavoro precedente $WorkDir"
        cmd /c "dism /Cleanup-Mountpoints >nul 2>&1"
        try { Remove-Item -LiteralPath $WorkDir -Recurse -Force -ErrorAction Stop }
        catch {
            # File di Windows rimasti da un montaggio interrotto: hanno i permessi di TrustedInstaller.
            Write-Log '   permessi protetti: prendo la proprieta dei file rimasti e riprovo'
            cmd /c "takeown /f `"$WorkDir`" /r /d Y /a >nul 2>&1"
            cmd /c "icacls `"$WorkDir`" /grant *S-1-5-32-544:F /t /c /q >nul 2>&1"
            cmd /c "attrib -r -s -h `"$WorkDir\*`" /s /d >nul 2>&1"
            Remove-Item -LiteralPath $WorkDir -Recurse -Force
        }
    }
    New-Item -ItemType Directory -Force $WorkDir | Out-Null; Set-Content $marker 'cartella di lavoro di Build-KinetixOS.ps1'
    $free = (Get-PSDrive ($WorkDir.Substring(0, 1))).Free / 1GB
    if ($free -lt 40) { throw ("Spazio libero insufficiente: {0:N0} GB (servono circa 40 GB)" -f $free) }
    Write-Log "ISO di partenza: $IsoPath"
    Write-Log "SHA256 ISO di partenza: $((Get-FileHash -LiteralPath $IsoPath).Hash)"

    # ---- aggiornamenti da integrare: file .msu x64 in C:\KinetixOS-win\Updates (facoltativi)
    $Lcu = $null
    $msus = @(Get-ChildItem (Join-Path $Here 'Updates') -Filter '*-x64*.msu' -ErrorAction SilentlyContinue)
    if ($msus.Count) {
        foreach ($m in $msus) {
            $sig = Get-AuthenticodeSignature $m.FullName
            if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') { throw "Firma non valida su $($m.Name) ($($sig.Status))" }
            Write-Log "Aggiornamento trovato: $($m.Name) (firma Microsoft valida)"
        }
        # Il cumulativo da installare e' quello con il numero KB piu alto; gli altri sono i suoi prerequisiti.
        $Lcu = $msus | Sort-Object { [int](([regex]::Match($_.Name, 'kb(\d+)')).Groups[1].Value) } | Select-Object -Last 1
    }
    else { Write-Log 'Nessun aggiornamento in Updates: ISO alla build originale' }

    # ---- 1. sorgente con due versioni
    Write-Log '[1/4] Copia dei file della ISO e creazione delle versioni Defender Off / On'
    if ((Invoke-Child 'New-DualSource.ps1' @('-IsoPath', $IsoPath, '-Destination', $Media, '-Edition', $Edition, '-Version', $Version, '-Wimlib', $Wimlib)) -ne 0) { throw 'New-DualSource fallito' }
    $wim = Join-Path $Media 'sources\install.wim'
    $images = @(Get-WindowsImage -ImagePath $wim)
    if ($images.Count -ne 2) { throw "Attese 2 immagini, trovate $($images.Count)" }

    # ---- 2. modifiche su ogni versione
    New-Item -ItemType Directory -Force $Mnt | Out-Null
    foreach ($img in $images) {
        Write-Log "[2/4] Versione $($img.ImageIndex) di 2: $($img.ImageName)"
        Write-Log '   montaggio immagine'
        Mount-WindowsImage -ImagePath $wim -Index $img.ImageIndex -Path $Mnt | Out-Null; $mounted = $true
        if ($Lcu) {
            # Aggiornamento cumulativo integrato PRIMA della pulizia: quello che rimette, la pulizia lo toglie.
            # DISM trova da solo il pacchetto checkpoint che sta nella stessa cartella.
            Write-Log "   integrazione aggiornamento $($Lcu.Name) (10-25 minuti)"
            $scratch = Join-Path $WorkDir 'Scratch'; New-Item -ItemType Directory -Force $scratch | Out-Null
            & dism.exe "/Image:$Mnt" /Add-Package "/PackagePath:$($Lcu.FullName)" "/ScratchDir:$scratch" | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "DISM Add-Package fallito ($LASTEXITCODE) su $($Lcu.Name): mi fermo senza forzare" }
            Write-Log '   aggiornamento integrato'
        }
        Write-Log '   applicazione modifiche (app, Edge, registro, servizi, Defender)'
        if ((Invoke-Child 'Apply-KinetixOS.ps1' @('-MountDir', $Mnt)) -ne 0) { throw "Apply-KinetixOS fallito sulla versione $($img.ImageIndex)" }
        if (-not $SkipResetBase) {
            Write-Log '   pulizia WinSxS (qualche minuto)'
            & dism.exe "/Image:$Mnt" /Cleanup-Image /StartComponentCleanup /ResetBase | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "DISM ResetBase fallito ($LASTEXITCODE)" }
        }
        Write-Log '   salvataggio immagine'
        Dismount-WindowsImage -Path $Mnt -Save | Out-Null; $mounted = $false
        Write-Log "   versione $($img.ImageIndex) salvata"
    }

    # ---- 3. ricompressione (elimina i dati orfani lasciati dalle modifiche)
    Write-Log '[3/4] Ricompressione di install.wim (qualche minuto)'
    $tmp = Join-Path $WorkDir 'install.new.wim'
    foreach ($img in $images) {
        & dism.exe /Export-Image "/SourceImageFile:$wim" "/SourceIndex:$($img.ImageIndex)" "/DestinationImageFile:$tmp" /Compress:max /CheckIntegrity | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "DISM export fallito ($LASTEXITCODE)" }
    }
    Move-Item $tmp $wim -Force
    Get-WindowsImage -ImagePath $wim | ForEach-Object { $i = Get-WindowsImage -ImagePath $wim -Index $_.ImageIndex; Write-Log ("   install.wim versione {0}: {1} (build {2})" -f $_.ImageIndex, $_.ImageName, $i.Version) }
    Write-Log ("   install.wim {0:N2} GB" -f ((Get-Item $wim).Length / 1GB))

    # ---- 4. ISO avviabile BIOS + UEFI
    Write-Log '[4/4] Creazione della ISO'
    foreach ($f in 'sources\ei.cfg', 'sources\pid.txt') { if (Test-Path (Join-Path $Media $f)) { throw "Trovato $f nei file della ISO: rimuovilo se vuoi il Setup interattivo" } }
    [xml](Get-Content (Join-Path $Here 'autounattend.xml') -Raw) | Out-Null   # si ferma se l'XML non e' valido
    Copy-Item (Join-Path $Here 'autounattend.xml') (Join-Path $Media 'autounattend.xml') -Force
    Write-Log '   autounattend.xml aggiunto alla radice della ISO'
    New-Item -ItemType Directory -Force (Split-Path $OutIso) | Out-Null
    $boot = "2#p0,e,b$Media\boot\etfsboot.com#pEF,e,b$Media\efi\microsoft\boot\efisys.bin"
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    & $Oscdimg -m -o -u2 -udfver102 '-lKINETIXOS_WIN' "-bootdata:$boot" $Media $OutIso 2>&1 | Out-Null
    $code = $LASTEXITCODE; $ErrorActionPreference = $prev
    if ($code -ne 0) { throw "oscdimg fallito ($code)" }

    $fs = [IO.File]::OpenRead($OutIso)
    try {
        $br = New-Object IO.BinaryReader($fs); $fs.Position = 17 * 2048; $v = $br.ReadBytes(2048)
        $fs.Position = [int64][BitConverter]::ToUInt32($v, 0x47) * 2048; $c = $br.ReadBytes(2048)
    }
    finally { $fs.Close() }
    $bios = ($c[1] -eq 0 -and $c[32] -eq 0x88)
    $uefi = $false; for ($o = 64; $o -lt 2048; $o += 32) { if ($c[$o] -in 0x90, 0x91 -and $c[$o + 1] -eq 0xEF -and $c[$o + 32] -eq 0x88) { $uefi = $true } }
    if (-not ($bios -and $uefi)) { throw "Avvio ISO non valido (BIOS=$bios UEFI=$uefi)" }
    Write-Log "   ISO avviabile: BIOS=$bios UEFI=$uefi"
    Write-Log ("   ISO {0} | {1:N2} GB" -f $OutIso, ((Get-Item $OutIso).Length / 1GB))
    Write-Log "   SHA256 ISO finale: $((Get-FileHash $OutIso).Hash)"
    Remove-Item -LiteralPath $WorkDir -Recurse -Force -ErrorAction SilentlyContinue
    Write-Log 'COMPLETATO. Cartella di lavoro rimossa.'
    exit 0
}
catch {
    Write-Log "ERRORE, mi fermo: $($_.Exception.Message)"
    if ($mounted) { try { Dismount-WindowsImage -Path $Mnt -Discard | Out-Null; Write-Log 'Immagine montata scartata' } catch { Write-Log "Smontaggio fallito: $($_.Exception.Message)" } }
    exit 1
}
