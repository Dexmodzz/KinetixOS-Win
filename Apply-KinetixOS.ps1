# KinetixOS-win: modifiche offline su Windows 11 26H2. Eseguito da Build-KinetixOS.ps1
# (oppure da NTLite, preset KinetixOS-win-26H2, Commands > PostUpdates) con -MountDir "[MOUNTDIR]".
#  1. app (Store compreso), funzionalita su richiesta, funzionalita Windows
#  2. Edge rimosso (WebView2 tenuto)
#  3. policy, Windows Update spento, aggiornamenti driver disattivati
#  4. piano TweakPlan.json: registro, servizi, attivita, comandi
#  5. se il nome dell'immagine contiene "Defender Off": Defender disattivato
# Si ferma al primo errore non ignorabile, senza forzare.
param([Parameter(Mandatory)][string]$MountDir)

$ErrorActionPreference = 'Stop'
$Here = $PSScriptRoot   # cartella dello script (funziona in qualunque percorso)
$Mnt = $MountDir.TrimEnd('\')
New-Item -ItemType Directory -Force "$Here\Logs" | Out-Null
$LogFile = Join-Path "$Here\Logs" ("Full-{0:yyyyMMdd-HHmmss}.log" -f (Get-Date))
function Write-Log([string]$m) { $l = "{0:HH:mm:ss} {1}" -f (Get-Date), $m; Add-Content -Path $LogFile -Value $l -Encoding UTF8; Write-Host $l }

# ------------------------------------------------------------------ dati
$Appx = @(
    'Clipchamp.Clipchamp', 'Microsoft.ApplicationCompatibilityEnhancements', 'Microsoft.AV1VideoExtension', 'Microsoft.AVCEncoderVideoExtension',
    'Microsoft.BingNews', 'Microsoft.BingSearch', 'Microsoft.BingWeather', 'Microsoft.GamingApp', 'Microsoft.GetHelp', 'Microsoft.MicrosoftOfficeHub',
    'Microsoft.MicrosoftSolitaireCollection', 'Microsoft.MicrosoftStickyNotes', 'Microsoft.MPEG2VideoExtension', 'Microsoft.OutlookForWindows',
    'Microsoft.Paint', 'Microsoft.PowerAutomateDesktop', 'Microsoft.RawImageExtension', 'Microsoft.ScreenSketch', 'Microsoft.Todos',
    'Microsoft.Windows.DevHome', 'Microsoft.Windows.Photos', 'Microsoft.WindowsAlarms', 'Microsoft.WindowsCalculator', 'Microsoft.WindowsCamera',
    'Microsoft.WindowsFeedbackHub', 'Microsoft.WindowsNotepad', 'Microsoft.WindowsSoundRecorder', 'Microsoft.WindowsTerminal', 'Microsoft.Xbox.TCUI',
    'Microsoft.XboxGamingOverlay', 'Microsoft.XboxIdentityProvider', 'Microsoft.XboxSpeechToTextOverlay', 'Microsoft.YourPhone', 'Microsoft.ZuneMusic',
    'MicrosoftCorporationII.QuickAssist', 'MicrosoftWindows.Client.WebExperience', 'MicrosoftWindows.CrossDevice', 'MSTeams',
    # Microsoft Store: si reinstalla con "Enable Store" in C:\sysconfig (wsreset -i, serve internet)
    'Microsoft.WindowsStore', 'Microsoft.StorePurchaseApp'
)
$StoreFamilies = @('Microsoft.WindowsStore_8wekyb3d8bbwe', 'Microsoft.StorePurchaseApp_8wekyb3d8bbwe')
$Capabilities = @('Hello.Face.20134', 'MathRecognizer', 'Windows.Kernel.LA57')
$FeaturesRemovePayload = @('VirtualMachinePlatform', 'DirectoryServices-ADAM-Client')
# Funzionalita Windows da attivare. ".NET Framework 4.8 Advanced Services" ha attivi di default solo i
# Servizi WCF: qui si attiva anche ASP.NET 4.8 (con -All si accende anche la voce padre NetFx4-AdvSrvs).
$FeaturesEnable = @('NetFx4Extended-ASPNET45')
# rustyfiles minimal (https://github.com/Dexmodzz/rustyfiles) come gestore file, incluso di default.
# Per una ISO senza: Enabled = $false. Per una versione nuova: cambia Tag e Sha256 (GitHub lo mostra accanto
# a rustyfiles-minimal-Setup.exe nella pagina della release) e cancella il vecchio file da Apps\.
$RustyFiles = @{
    Enabled = $true
    Tag     = 'minimale-1.3.6-beta.2-r3'
    Sha256  = '695a3389edfe8f9cd7ab06ead24a94d5ece64d90f056faf8cef083edda706673'
}

$KinetixServices = [ordered]@{
    AppXSvc = 3; BDESVC = 4; camsvc = 3; DiagTrack = 4; dmwappushservice = 4; DPS = 3; EventSystem = 3
    FontCache = 2   # Automatico come in Windows: spento, ogni programma (e installer) ricostruisce da solo la cache dei caratteri e si apre piu lento
    MapsBroker = 3; NetSetupSvc = 3; RpcLocator = 4; Spooler = 3; UsoSvc = 3; whesvc = 3; Winmgmt = 3; WSAIFabricSvc = 3
    WerSvc = 4; tzautoupdate = 3; SysMain = 4
}
# Opzioni prestazioni > Effetti visivi ("Personalizzato"). SPENTI: animazione controlli nelle finestre,
# animazione minimizza/ingrandisci, animazioni barra delle applicazioni, dissolvenza/scorrimento menu e
# descrizioni comandi, dissolvenza voci menu dopo il clic, salvataggio anteprime miniature, ombra del
# puntatore, ombra sotto le finestre, apertura caselle combinate. RESTANO ACCESI: Peek, miniature invece
# delle icone, rettangolo di selezione traslucido, contenuto finestra durante il trascinamento,
# caratteri smussati, scorrimento uniforme caselle di riepilogo, ombre etichette icone.
# UserPreferencesMask 98 12 03 80 10 00 00 00 = (default 9E 3E 07 80 12) senza i bit di menu/combo/
# dissolvenza selezione/animazione tooltip/ombra puntatore/ombra finestre/animazione controlli.
$VisualFx = @(
    ,@('Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects', 'VisualFXSetting', 'DWord', 3)
    ,@('Control Panel\Desktop', 'UserPreferencesMask', 'Binary', @(0x98, 0x12, 0x03, 0x80, 0x10, 0x00, 0x00, 0x00))
    ,@('Control Panel\Desktop\WindowMetrics', 'MinAnimate', 'String', '0')
    ,@('Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced', 'TaskbarAnimations', 'DWord', 0)
    ,@('Software\Microsoft\Windows\DWM', 'AlwaysHibernateThumbnails', 'DWord', 0)
    ,@('Software\Microsoft\Windows\DWM', 'EnableAeroPeek', 'DWord', 1)
    ,@('Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced', 'IconsOnly', 'DWord', 0)
    ,@('Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced', 'ListviewAlphaSelect', 'DWord', 1)
    ,@('Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced', 'ListviewShadow', 'DWord', 1)
    ,@('Control Panel\Desktop', 'DragFullWindows', 'String', '1')
    ,@('Control Panel\Desktop', 'FontSmoothing', 'String', '2')
)
$PrintServices = @('Spooler', 'PrintDeviceConfigurationService', 'PrintWorkflowUserSvc')
# Valore di Windows originale per la riattivazione: RasMan, RasAuto, SstpSvc, PolicyAgent = manuale
# IKEEXT NON si tocca: ne dipende XboxNetApiSvc (rete Xbox Live dei giochi). E' manuale e parte solo se serve.
$VpnServices = @('RasMan', 'RasAuto', 'SstpSvc', 'PolicyAgent')
# Modifiche del piano NON applicate:
# - disable-background-apps (GlobalUserDisabled=1, BackgroundAppGlobalToggle=0) blocca SearchHost:
#   la ricerca del menu Start non mostra risultati.
# - restore-old-context-menu: si tiene il menu del tasto destro di Windows 11 (nessuna differenza di prestazioni)
$SkipSources = @('performance/disable-background-apps', 'qol/shell/show-more-pins',   # show-more-pins allarga lo Start
    'qol/shell/restore-old-context-menu',
    'qol/taskbar/search-icon')   # il piano metteva l'icona di ricerca (1): ricerca nascosta, vedi $UserLook
# Start compatto e tema scuro (scritti nel profilo predefinito e riapplicati al primo accesso)
$UserLook = @(
     ,@('Software\Microsoft\Windows\CurrentVersion\Start', 'AllAppsViewMode', 'DWord', 2)      # Tutte le app a elenco
    ,@('Software\Microsoft\Windows\CurrentVersion\Start', 'ShowRecentList', 'DWord', 0)       # niente "app aggiunte di recente"
    ,@('Software\Microsoft\Windows\CurrentVersion\Start', 'ShowFrequentList', 'DWord', 0)     # niente "app piu usate"
    ,@('Software\Microsoft\Windows\CurrentVersion\Start', 'VisiblePlaces', 'Binary', @())     # niente icone Impostazioni/Esplora file accanto ad Arresta
    ,@('Software\Microsoft\Windows\CurrentVersion\Start', 'PlacesInitializedVersion', 'DWord', 2)
    ,@('Software\Microsoft\Windows\CurrentVersion\Themes\Personalize', 'AppsUseLightTheme', 'DWord', 0)
    ,@('Software\Microsoft\Windows\CurrentVersion\Themes\Personalize', 'SystemUsesLightTheme', 'DWord', 0)
    # Barra delle applicazioni > Cerca: "Nascondi" (0). La ricerca resta nel menu Start (Win, poi scrivi).
    ,@('Software\Microsoft\Windows\CurrentVersion\Search', 'SearchboxTaskbarMode', 'DWord', 0)
    ,@('Software\Microsoft\Windows\CurrentVersion\Search', 'SearchboxTaskbarModeCache', 'DWord', 0)
)
# Tagli extra per RAM/processi (non toccano rete, VPN, RDP, audio, Store, stampa)
$LeanServices = [ordered]@{
    TrkWks   = 4   # Rilevamento collegamenti distribuiti (solo domini NTFS)
    cbdhsvc  = 4   # Servizio utente Appunti: cronologia (Win+V) e sincronizzazione; copia/incolla normale funziona
    WSearch  = 2   # Ricerca di Windows: serve alla ricerca del menu Start (avvio ritardato, vedi sotto)
}
$LeanPolicies = @(
    ,@('Policies\Microsoft\Windows\WindowsAI', 'DisableAIDataAnalysis', 'DWord', 1)
    ,@('Policies\Microsoft\Windows\WindowsAI', 'AllowRecallEnablement', 'DWord', 0)
    ,@('Policies\Microsoft\Windows\WindowsCopilot', 'TurnOffWindowsCopilot', 'DWord', 1)
)
# VBS / Integrita della memoria (HVCI) / Credential Guard spenti: Windows li accende da solo al setup
# sui PC compatibili (WasEnabledBy) e costano RAM. La policy impedisce la riaccensione automatica.
# L'hypervisor resta disponibile (WSL, Hyper-V, macchine virtuali continuano a funzionare).
$VbsOff = @(
    ,@('SYS', 'ControlSet001\Control\DeviceGuard', 'EnableVirtualizationBasedSecurity', 'DWord', 0)
    ,@('SYS', 'ControlSet001\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity', 'Enabled', 'DWord', 0)
    ,@('SYS', 'ControlSet001\Control\DeviceGuard\Scenarios\CredentialGuard', 'Enabled', 'DWord', 0)
    ,@('SYS', 'ControlSet001\Control\Lsa', 'LsaCfgFlags', 'DWord', 0)
    ,@('SOFT', 'Policies\Microsoft\Windows\DeviceGuard', 'EnableVirtualizationBasedSecurity', 'DWord', 0)
    ,@('SOFT', 'Policies\Microsoft\Windows\DeviceGuard', 'HypervisorEnforcedCodeIntegrity', 'DWord', 0)
    ,@('SOFT', 'Policies\Microsoft\Windows\DeviceGuard', 'LsaCfgFlags', 'DWord', 0)
)
# Windows Update spento: servizio, orchestratore, "riparatore" (WaaSMedicSvc, riaccende wuauserv) e
# servizio di integrita degli aggiornamenti. Non vengono cancellati: senza wuauserv non funzionano
# Microsoft Store (installazioni e aggiornamenti app), funzionalita facoltative, lingue e .NET 3.5.
# Si riattivano con "Enable Windows Update" in C:\sysconfig (collegamento sul desktop).
$WuServices = [ordered]@{ wuauserv = 4; UsoSvc = 4; WaaSMedicSvc = 4; uhssvc = 4 }
# Pagina Windows Update (e Programma Windows Insider) nascosta dalle Impostazioni
$WuHidePage = @('Microsoft\Windows\CurrentVersion\Policies\Explorer', 'SettingsPageVisibility', 'String', 'hide:windowsupdate;windowsinsider')
$WuTasks = @('\Microsoft\Windows\WindowsUpdate\Scheduled Start', '\Microsoft\Windows\WaaSMedic\PerformRemediation',
    '\Microsoft\Windows\UpdateOrchestrator\Schedule Scan', '\Microsoft\Windows\UpdateOrchestrator\Schedule Scan Static Task',
    '\Microsoft\Windows\UpdateOrchestrator\USO_UxBroker', '\Microsoft\Windows\UpdateOrchestrator\Report policies',
    '\Microsoft\Windows\UpdateOrchestrator\UpdateModelTask', '\Microsoft\Windows\UpdateOrchestrator\Schedule Work',
    '\Microsoft\Windows\UpdateOrchestrator\Start Oobe Expedite Work', '\Microsoft\Windows\UpdateOrchestrator\Schedule Maintenance Work')
$DefenderServices = @('WinDefend', 'WdNisSvc', 'Sense', 'SecurityHealthService', 'webthreatdefsvc', 'webthreatdefusersvc', 'MDCoreSvc')
# Driver di Defender: con WdFilter/WdBoot attivi Defender si protegge da solo e, con l'aggiornamento
# cumulativo integrato, il setup lo riaccende (evento 7040: WinDefend/MDCoreSvc da Disabilitato ad Automatico).
$DefenderDrivers = @('WdFilter', 'WdBoot', 'WdNisDrv')
# Smart App Control (Controllo intelligente delle app): Windows lo mette in "valutazione" (2) a ogni
# installazione pulita. Per ogni .msi chiede il parere a Defender: con Defender spento la chiamata va in
# timeout e Windows Installer resta fermo 120 s su "SOFTWARE RESTRICTION POLICY: Verifying package"
# (AppLocker evento 8045, DefenderCallAttempted=1, DefenderCalled=0). Senza Defender non puo funzionare: 0 = spento.
$SacOff = @('ControlSet001\Control\CI\Policy', 'VerifiedAndReputablePolicyState', 0)
$DefenderPolicies = @(
    ,@('Policies\Microsoft\Windows Defender', 'DisableAntiSpyware', 'DWord', 1)
    ,@('Policies\Microsoft\Windows Defender', 'DisableAntiVirus', 'DWord', 1)
    ,@('Policies\Microsoft\Windows Defender\Real-Time Protection', 'DisableRealtimeMonitoring', 'DWord', 1)
    ,@('Policies\Microsoft\Windows Defender\Real-Time Protection', 'DisableBehaviorMonitoring', 'DWord', 1)
    ,@('Policies\Microsoft\Windows Defender\Real-Time Protection', 'DisableOnAccessProtection', 'DWord', 1)
    ,@('Policies\Microsoft\Windows Defender\Spynet', 'SpynetReporting', 'DWord', 0)
    ,@('Policies\Microsoft\Windows Defender\Spynet', 'SubmitSamplesConsent', 'DWord', 2)
    ,@('Microsoft\Windows Defender\Features', 'TamperProtection', 'DWord', 4)
)
# Mai toccati: RDP, rete, VPN, firewall, audio, GPU, gaming/anti-cheat.
$Protected = @('TermService', 'SessionEnv', 'UmRdpService', 'Dhcp', 'Dnscache', 'NlaSvc', 'netprofm', 'nsi', 'MpsSvc', 'BFE',
    'IKEEXT', 'WlanSvc', 'Wcmsvc', 'WwanSvc', 'Audiosrv', 'AudioEndpointBuilder',
    'XblAuthManager', 'XblGameSave', 'XboxGipSvc', 'XboxNetApiSvc', 'GamingServices', 'GamingServicesNet', 'EasyAntiCheat',
    'EasyAntiCheat_EOS', 'vgc', 'vgk', 'BEService', 'FACEIT', 'nvlddmkm', 'NVDisplay.ContainerLocalSystem', 'amdkmdag', 'igfx')
$Policies = @(
    ,@('Policies\Microsoft\Dsh', 'AllowNewsAndInterests', 'DWord', 0)
    ,@('Policies\Microsoft\MicrosoftEdge\Main', 'AllowPrelaunch', 'DWord', 0)
    ,@('Policies\Microsoft\MRT', 'DontOfferThroughWUAU', 'DWord', 1)
    ,@('Policies\Microsoft\SQMClient\Windows', 'CEIPEnable', 'DWord', 0)
    ,@('Policies\Microsoft\Windows\CloudContent', 'DisableWindowsConsumerFeatures', 'DWord', 1)
    ,@('Policies\Microsoft\Windows\Explorer', 'NoUseStoreOpenWith', 'DWord', 1)
    # NON scrivere Policies\Microsoft\Windows\safer\codeidentifiers (authenticodeenabled=0): la chiave
    # attiva le "Software Restriction Policy" e msiexec restava fermo fino a 120 s su "SOFTWARE
    # RESTRICTION POLICY: Verifying package" a ogni installazione .msi (VC++, driver Intel/Bluetooth).
    ,@('Policies\Microsoft\Windows\System', 'DisableAcrylicBackgroundOnLogon', 'DWord', 1)
    ,@('Policies\Microsoft\Windows\System', 'EnableSmartScreen', 'DWord', 0)
    ,@('Policies\Microsoft\Windows\Windows Error Reporting', 'Disabled', 'DWord', 1)
    ,@('Policies\Microsoft\WindowsInkWorkspace', 'AllowWindowsInkWorkspace', 'DWord', 0)
    ,@('Policies\Microsoft\WindowsMediaPlayer', 'GroupPrivacyAcceptance', 'DWord', 1)
    ,@('Policies\Microsoft\Windows\WindowsUpdate\AU', 'NoAutoUpdate', 'DWord', 1)
    ,@('Policies\Microsoft\Windows\WindowsUpdate', 'ProductVersion', 'String', 'Windows 11')
    ,@('Policies\Microsoft\Windows\WindowsUpdate', 'TargetReleaseVersion', 'DWord', 1)
    ,@('Policies\Microsoft\Windows\WindowsUpdate', 'TargetReleaseVersionInfo', 'String', '26H2')
    ,@('Policies\Microsoft\Windows\WindowsUpdate', 'ExcludeWUDriversInQualityUpdate', 'DWord', 1)
    ,@('Policies\Microsoft\Windows\DriverSearching', 'DontSearchWindowsUpdate', 'DWord', 1)
    ,@('Policies\Microsoft\Windows\DeviceMetadata', 'PreventDeviceMetadataFromNetwork', 'DWord', 1)
    ,@('Microsoft\Windows\CurrentVersion\DriverSearching', 'SearchOrderConfig', 'DWord', 0)
    ,@('Microsoft\Windows\CurrentVersion\Device Metadata', 'PreventDeviceMetadataFromNetwork', 'DWord', 1)
    ,@('Microsoft\EdgeUpdate', 'DoNotUpdateToEdgeWithChromium', 'DWord', 1)
)

# ------------------------------------------------------------------ registro offline
Add-Type -Path "$Here\OfflineReg.cs"
$HiveMap = @{}
function Mount-Hives {
    $files = [ordered]@{
        SOFT = "$Mnt\Windows\System32\config\SOFTWARE"
        SYS  = "$Mnt\Windows\System32\config\SYSTEM"
        DEF  = "$Mnt\Users\Default\NTUSER.DAT"
    }
    foreach ($k in $files.Keys) {
        & cmd.exe /c "reg load HKLM\XLF_$k `"$($files[$k])`" >nul 2>&1"
        if ($LASTEXITCODE -ne 0) { throw "reg load $k fallito: la hive potrebbe essere gia caricata da NTLite" }
        $script:HiveMap[$k] = "XLF_$k"
    }
    [W11XL.OfflineReg]::EnablePrivileges()
    Write-Log 'Hive caricate'
}
function Dismount-Hives {
    foreach ($k in @($script:HiveMap.Keys)) {
        $ok = $false
        for ($i = 0; $i -lt 10 -and -not $ok; $i++) {
            [gc]::Collect(); [gc]::WaitForPendingFinalizers()
            & cmd.exe /c "reg unload HKLM\XLF_$k >nul 2>&1"; $ok = ($LASTEXITCODE -eq 0); if (-not $ok) { Start-Sleep 2 }
        }
        if (-not $ok) { throw "reg unload XLF_$k fallito" }
    }
    $script:HiveMap = @{}
    Write-Log 'Hive scaricate'
}
$TypeCode = @{ None = 0; String = 1; ExpandString = 2; Binary = 3; DWord = 4; MultiString = 7; QWord = 11 }
function ConvertTo-RegBytes([string]$Type, $Data) {
    switch ($Type) {
        'DWord' { return [BitConverter]::GetBytes([uint32]([int64]$Data -band 0xFFFFFFFFL)) }
        'QWord' { return [BitConverter]::GetBytes([uint64][int64]$Data) }
        'String' { return [Text.Encoding]::Unicode.GetBytes("$Data`0") }
        'ExpandString' { return [Text.Encoding]::Unicode.GetBytes("$Data`0") }
        'MultiString' { return [Text.Encoding]::Unicode.GetBytes((@($Data) -join "`0") + "`0`0") }
        'Binary' { return [byte[]]@($Data | ForEach-Object { [byte]$_ }) }
        'None' { return [byte[]]@() }
    }
    throw "Tipo non gestito: $Type"
}
function Get-RegPath([string]$Hive, [string]$Sub) { ("{0}\{1}" -f $HiveMap[$Hive], $Sub).TrimEnd('\') }
function Set-Reg([string]$Hive, [string]$Sub, [string]$Name, [string]$Type, $Data) { [W11XL.OfflineReg]::SetValue((Get-RegPath $Hive $Sub), $Name, $TypeCode[$Type], (ConvertTo-RegBytes $Type $Data)) }
function Remove-RegKey([string]$Hive, [string]$Sub) { [W11XL.OfflineReg]::DeleteKey((Get-RegPath $Hive $Sub)) }
function Remove-RegValue([string]$Hive, [string]$Sub, [string]$Name) { [W11XL.OfflineReg]::DeleteValue((Get-RegPath $Hive $Sub), $Name) }
function Test-RegKey([string]$Hive, [string]$Sub) { [W11XL.OfflineReg]::KeyExists((Get-RegPath $Hive $Sub)) }
function Get-MaskedData($e) {
    $t = 0; $cur = [W11XL.OfflineReg]::GetValue((Get-RegPath $e.Hive $e.Sub), $e.Name, [ref]$t)
    if ($e.Type -eq 'Binary') {
        $mask = [byte[]]@($e.Mask | ForEach-Object { [byte]$_ }); $want = [byte[]]@($e.Data | ForEach-Object { [byte]$_ })
        if ($null -eq $cur) { return $want }
        if ($cur.Length -ne $mask.Length) { throw "Lunghezza binaria inattesa per $($e.Name)" }
        $res = [byte[]]$cur.Clone(); for ($i = 0; $i -lt $mask.Length; $i++) { $res[$i] = ($cur[$i] -band (255 -bxor $mask[$i])) -bor ($want[$i] -band $mask[$i]) }
        return $res
    }
    $mask = [uint32]$e.Mask; $want = [uint32]$e.Data
    if ($null -eq $cur) { return [string]$want }
    if ($t -eq 4) { $existing = [BitConverter]::ToUInt32($cur, 0) } else { $existing = [uint32]([Text.Encoding]::Unicode.GetString($cur).TrimEnd([char]0)) }
    return [string](($existing -band ([uint32]::MaxValue -bxor $mask)) -bor ($want -band $mask))
}
function Set-ServiceStart([string]$Name, [int]$Start, [string]$Why) {
    if ($Protected -contains $Name) { Write-Log "SERVIZIO protetto, non toccato: $Name ($Why)"; return }
    $sub = "ControlSet001\Services\$Name"
    if (-not (Test-RegKey SYS $sub)) { Write-Log "SERVIZIO assente: $Name"; return }
    Set-Reg SYS $sub 'Start' 'DWord' $Start
    Write-Log "SERVIZIO $Name Start=$Start ($Why)"
}

# ------------------------------------------------------------------ parti
function Remove-Apps {
    $prov = Get-AppxProvisionedPackage -Path $Mnt
    foreach ($name in $Appx) {
        $pkg = $prov | Where-Object DisplayName -EQ $name
        if (-not $pkg) { Write-Log "APPX gia assente: $name"; continue }
        foreach ($p in $pkg) {
            Remove-AppxProvisionedPackage -Path $Mnt -PackageName $p.PackageName | Out-Null; Write-Log "APPX rimossa: $($p.PackageName)"
            # Nome_Versione_Arch_Risorsa_Editore -> famiglia Nome_Editore (per la chiave Deprovisioned)
            $parts = $p.PackageName -split '_'; $script:Deprovisioned += "$($parts[0])_$($parts[-1])"
        }
    }
    $caps = Get-WindowsCapability -Path $Mnt
    foreach ($prefix in $Capabilities) {
        $cap = $caps | Where-Object { $_.Name -like "$prefix~*" -and $_.State -eq 'Installed' }
        if (-not $cap) { Write-Log "CAPABILITY gia assente: $prefix"; continue }
        foreach ($c in $cap) { Remove-WindowsCapability -Path $Mnt -Name $c.Name | Out-Null; Write-Log "CAPABILITY rimossa: $($c.Name)" }
    }
    foreach ($f in $FeaturesRemovePayload) {
        $feat = Get-WindowsOptionalFeature -Path $Mnt -FeatureName $f -ErrorAction SilentlyContinue
        if (-not $feat) { Write-Log "FEATURE non presente: $f"; continue }
        if ($feat.State -eq 'DisabledWithPayloadRemoved') { Write-Log "FEATURE gia rimossa: $f"; continue }
        Disable-WindowsOptionalFeature -Path $Mnt -FeatureName $f -Remove -NoRestart | Out-Null
        Write-Log "FEATURE disattivata con payload rimosso: $f"
    }
    foreach ($f in $FeaturesEnable) {
        $feat = Get-WindowsOptionalFeature -Path $Mnt -FeatureName $f -ErrorAction SilentlyContinue
        if (-not $feat) { throw "FEATURE da attivare non presente nell'immagine: $f" }
        if ($feat.State -eq 'Enabled') { Write-Log "FEATURE gia attiva: $f"; continue }
        Enable-WindowsOptionalFeature -Path $Mnt -FeatureName $f -All -NoRestart | Out-Null
        Write-Log "FEATURE attivata: $f"
    }
}

function Remove-EdgeOffline {
    $pf86 = "$Mnt\Program Files (x86)\Microsoft"
    foreach ($d in 'Edge', 'EdgeUpdate', 'EdgeCore', 'Temp') {
        $p = Join-Path $pf86 $d
        if (Test-Path $p) { Remove-Item $p -Recurse -Force; Write-Log "EDGE rimossa cartella: $p" }
    }
    if (Test-Path "$pf86\EdgeWebView") { Write-Log 'EDGE: WebView2 mantenuto' }
    foreach ($l in "$Mnt\ProgramData\Microsoft\Windows\Start Menu\Programs\Microsoft Edge.lnk", "$Mnt\Users\Public\Desktop\Microsoft Edge.lnk", "$Mnt\Users\Default\Desktop\Microsoft Edge.lnk") {
        if (Test-Path $l) { Remove-Item $l -Force; Write-Log "EDGE rimosso collegamento: $l" }
    }
    foreach ($s in 'edgeupdate', 'edgeupdatem', 'MicrosoftEdgeElevationService') {
        if (Test-RegKey SYS "ControlSet001\Services\$s") { Remove-RegKey SYS "ControlSet001\Services\$s"; Write-Log "EDGE rimosso servizio: $s" }
    }
    foreach ($k in 'WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft Edge', 'WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft Edge Update', 'Microsoft\Windows\CurrentVersion\App Paths\msedge.exe') {
        if (Test-RegKey SOFT $k) { Remove-RegKey SOFT $k; Write-Log "EDGE rimossa chiave: $k" }
    }
}

function Remove-OneDriveOffline {
    # Il programma di installazione viene cancellato: OneDrive non si installa piu per nessun utente.
    foreach ($f in "$Mnt\Windows\System32\OneDriveSetup.exe", "$Mnt\Windows\SysWOW64\OneDriveSetup.exe", "$Mnt\Windows\System32\OneDrive.ico") {
        if (-not (Test-Path $f)) { continue }
        cmd /c "takeown /f `"$f`" /a >nul 2>&1 & icacls `"$f`" /grant *S-1-5-32-544:F >nul 2>&1"
        Remove-Item $f -Force
        Write-Log "ONEDRIVE rimosso file: $f"
    }
    foreach ($v in 'OneDriveSetup', 'OneDrive') {
        foreach ($k in 'Software\Microsoft\Windows\CurrentVersion\Run', 'Software\Microsoft\Windows\CurrentVersion\RunOnce') {
            $t = 0
            if ($null -ne [W11XL.OfflineReg]::GetValue((Get-RegPath DEF $k), $v, [ref]$t)) { Remove-RegValue DEF $k $v; Write-Log "ONEDRIVE rimosso avvio automatico: $k\$v" }
        }
    }
    # Policy: OneDrive bloccato anche se qualcuno lo reinstalla; niente salvataggi predefiniti su OneDrive.
    Set-Reg SOFT 'Policies\Microsoft\Windows\OneDrive' 'DisableFileSyncNGSC' 'DWord' 1
    Set-Reg SOFT 'Policies\Microsoft\Windows\OneDrive' 'DisableLibrariesDefaultSaveToOneDrive' 'DWord' 1
    Set-Reg SOFT 'Policies\Microsoft\OneDrive' 'KFMBlockOptIn' 'DWord' 1
    # Niente OneDrive nel riquadro di Esplora file
    foreach ($c in 'Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}', 'WOW6432Node\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}') {
        Set-Reg SOFT $c 'System.IsPinnedToNameSpaceTree' 'DWord' 0
    }
    Write-Log 'ONEDRIVE: policy di blocco e voce di Esplora file nascosta'
}

function Write-StartLayout {
    # Le aggiunte predefinite del menu Start restano quelle di Windows (Informazioni di base,
    # Sicurezza di Windows...). Si spengono solo i suggerimenti e le app consigliate.
    Set-Reg DEF 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'Start_IrisRecommendations' 'DWord' 0
    Set-Reg DEF 'Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' 'SubscribedContent-338388Enabled' 'DWord' 0
    Set-Reg DEF 'Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' 'SubscribedContent-338389Enabled' 'DWord' 0
    Set-Reg DEF 'Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' 'ScoobeSystemSettingEnabled' 'DWord' 0
    Write-Log 'START: suggerimenti off'
    # Nessuna app aggiunta di default al menu Start. Il layout vuoto vale solo al primo accesso:
    # la policy viene tolta 2 minuti dopo (KinetixOS-UnlockStart.cmd), poi puoi aggiungere app come vuoi.
    $shell = "$Mnt\Users\Default\AppData\Local\Microsoft\Windows\Shell"
    New-Item -ItemType Directory -Force $shell | Out-Null
    [IO.File]::WriteAllText("$shell\LayoutModification.json", '{"pinnedList":[]}', (New-Object Text.UTF8Encoding $false))
    # Barra delle applicazioni (primo accesso di ogni nuovo utente): Brave, poi Esplora file.
    # Brave e installato per tutti da SetupComplete.cmd PRIMA del primo accesso, quindi il collegamento
    # esiste gia quando Windows legge questo file. Le icone si possono togliere o spostare dopo.
    $taskbar = @(
        '<?xml version="1.0" encoding="utf-8"?>',
        '<LayoutModificationTemplate xmlns="http://schemas.microsoft.com/Start/2014/LayoutModification"',
        '    xmlns:defaultlayout="http://schemas.microsoft.com/Start/2014/FullDefaultLayout"',
        '    xmlns:start="http://schemas.microsoft.com/Start/2014/StartLayout"',
        '    xmlns:taskbar="http://schemas.microsoft.com/Start/2014/TaskbarLayout" Version="1">',
        '  <CustomTaskbarLayoutCollection PinListPlacement="Replace">',
        '    <defaultlayout:TaskbarLayout>',
        '      <taskbar:TaskbarPinList>',
        '        <taskbar:DesktopApp DesktopApplicationLinkPath="%ALLUSERSPROFILE%\Microsoft\Windows\Start Menu\Programs\Brave.lnk" />',
        '        <taskbar:DesktopApp DesktopApplicationID="Microsoft.Windows.Explorer" />',
        '      </taskbar:TaskbarPinList>',
        '    </defaultlayout:TaskbarLayout>',
        '  </CustomTaskbarLayoutCollection>',
        '</LayoutModificationTemplate>'
    )
    [xml]($taskbar -join "`n") | Out-Null   # si ferma se l'XML non e valido
    [IO.File]::WriteAllLines("$shell\LayoutModification.xml", [string[]]$taskbar, (New-Object Text.UTF8Encoding $false))
    Write-Log 'BARRA: Brave aggiunto a sinistra di Esplora file (LayoutModification.xml)'
    Set-Reg SOFT 'Microsoft\PolicyManager\current\device\Start' 'ConfigureStartPins' 'String' '{"pinnedList":[]}'
    Set-Reg SOFT 'Microsoft\PolicyManager\current\device\Start' 'ConfigureStartPins_LastWrite' 'DWord' 1
    $unlock = @(
        '@echo off',
        'reg delete "HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\Start" /v ConfigureStartPins /f >nul 2>&1',
        'reg delete "HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\Start" /v ConfigureStartPins_LastWrite /f >nul 2>&1',
        'schtasks /Delete /TN "KinetixOS-UnlockStart" /F >nul 2>&1',
        'del /q /f "%~f0"'
    )
    New-Item -ItemType Directory -Force "$Mnt\Windows\Setup\Scripts" | Out-Null
    [IO.File]::WriteAllLines("$Mnt\Windows\Setup\Scripts\KinetixOS-UnlockStart.cmd", [string[]]$unlock, (New-Object Text.ASCIIEncoding))
    # Tutte le app: visualizzazione a elenco (0 = categorie, 1 = griglia, 2 = elenco)
    foreach ($v in $UserLook) { Set-Reg DEF $v[0] $v[1] $v[2] $v[3] }
    Write-Log 'START: nessuna app aggiunta, compatto, Tutte le app a elenco; tema scuro'
    # Cartella "Accessibilita" del menu Start: solo i collegamenti (i programmi restano, li apri da
    # Impostazioni > Accessibilita). Niente Assistente vocale con Win+Ctrl+Invio.
    $acc = "$Mnt\Users\Default\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Accessibility"
    if (Test-Path $acc) { Remove-Item $acc -Recurse -Force; Write-Log 'START: cartella Accessibilita rimossa dal menu Start' }
    Set-Reg DEF 'Software\Microsoft\Narrator\NoRoam' 'WinEnterLaunchEnabled' 'DWord' 0
}

function Add-DesktopSysconfig {
    # Cartella "sysconfig" sul disco di sistema (C:\sysconfig dopo l'installazione) con i collegamenti
    # ai driver e gli script per accendere/spegnere stampa, VPN, Windows Update e Store.
    # Sul desktop di ogni nuovo utente c'e solo il collegamento alla cartella.
    $dir = "$Mnt\sysconfig"
    New-Item -ItemType Directory -Force $dir | Out-Null
    $old = "$Mnt\Users\Default\Desktop\sysconfig"
    if (Test-Path $old) { Remove-Item $old -Recurse -Force }
    $deskDir = "$Mnt\Users\Default\Desktop"; New-Item -ItemType Directory -Force $deskDir | Out-Null
    $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut("$deskDir\sysconfig.lnk")
    $lnk.TargetPath = 'C:\Windows\explorer.exe'
    $lnk.Arguments = 'C:\sysconfig'
    $lnk.IconLocation = 'C:\Windows\System32\imageres.dll,3'
    $lnk.Description = 'C:\sysconfig'
    $lnk.Save()
    Write-Log 'DESKTOP: cartella C:\sysconfig, sul desktop solo il collegamento'
    $links = [ordered]@{
        'AMD Drivers (official)'    = 'https://www.amd.com/it/support/download/drivers.html'
        'NVIDIA Drivers (official)' = 'https://www.nvidia.com/it-it/drivers/'
        'NVCleanstall (clean NVIDIA drivers)' = 'https://www.techpowerup.com/download/techpowerup-nvcleanstall/'
    }
    foreach ($n in $links.Keys) {
        [IO.File]::WriteAllLines("$dir\$n.url", @('[InternetShortcut]', "URL=$($links[$n])"), (New-Object Text.ASCIIEncoding))
    }
    Write-Log "DESKTOP: cartella sysconfig con $($links.Count) collegamenti ai driver"

    # Stampa: un file per disattivarla (libera spoolsv.exe e i servizi collegati) e uno per riattivarla.
    # Si chiedono da soli i permessi di amministratore. Scanner (StiSvc) e PrintScanBroker non vengono toccati.
    $head = @(
        '@echo off',
        'net session >nul 2>&1 || (powershell -NoProfile -Command "Start-Process -FilePath ''%~f0'' -Verb RunAs" & exit /b)'
    )
    # Messaggi degli script sempre in inglese (il testo italiano resta solo come commento nel codice)
    function Msg([string]$It, [string]$En) { "echo $En" }
    $loop = 'for /f "tokens=2" %%s in (''sc query state^= all ^| findstr /i /c:"SERVICE_NAME: PrintWorkflowUserSvc_"'') do (sc stop %%s >nul 2>&1 & reg add "HKLM\SYSTEM\CurrentControlSet\Services\%%s" /v Start /t REG_DWORD /d {0} /f >nul 2>&1)'
    $off = $head + @(
        (Msg 'Disattivo la stampa: Spooler e servizi collegati...' 'Disabling printing: Spooler and related services...'),
        'sc stop Spooler >nul 2>&1',
        'sc config Spooler start= disabled >nul',
        'sc stop PrintDeviceConfigurationService >nul 2>&1',
        'sc config PrintDeviceConfigurationService start= disabled >nul 2>&1',
        'reg add "HKLM\SYSTEM\CurrentControlSet\Services\PrintWorkflowUserSvc" /v Start /t REG_DWORD /d 4 /f >nul',
        ($loop -f 4),
        'schtasks /Change /TN "\Microsoft\Windows\Printing\PrinterCleanupTask" /Disable >nul 2>&1',
        'schtasks /Change /TN "\Microsoft\Windows\Printing\EduPrintProv" /Disable >nul 2>&1',
        'echo.',
        (Msg 'Fatto: stampa disattivata. Per riattivarla usa "Enable Printing".' 'Done: printing disabled. To turn it back on use "Enable Printing".'),
        'pause'
    )
    $on = $head + @(
        (Msg 'Riattivo la stampa: Spooler e servizi collegati...' 'Enabling printing: Spooler and related services...'),
        'sc config Spooler start= auto >nul',
        'sc start Spooler >nul 2>&1',
        'sc config PrintDeviceConfigurationService start= demand >nul 2>&1',
        'reg add "HKLM\SYSTEM\CurrentControlSet\Services\PrintWorkflowUserSvc" /v Start /t REG_DWORD /d 3 /f >nul',
        ($loop -f 3).Replace('sc stop %%s >nul 2>&1 & ', ''),
        'schtasks /Change /TN "\Microsoft\Windows\Printing\PrinterCleanupTask" /Enable >nul 2>&1',
        'schtasks /Change /TN "\Microsoft\Windows\Printing\EduPrintProv" /Enable >nul 2>&1',
        'echo.',
        (Msg 'Fatto: stampa attiva. Se una stampante non compare, riavvia il PC.' 'Done: printing enabled. If a printer does not show up, restart the PC.'),
        'pause'
    )
    [IO.File]::WriteAllLines("$dir\Disable Printing.cmd", [string[]]@($off | ForEach-Object { $_ }), (New-Object Text.ASCIIEncoding))
    [IO.File]::WriteAllLines("$dir\Enable Printing.cmd", [string[]]@($on | ForEach-Object { $_ }), (New-Object Text.ASCIIEncoding))
    Write-Log 'DESKTOP: sysconfig con "Disable Printing" e "Enable Printing"'

    $vOff = $head + @(Msg 'Disattivo la VPN integrata di Windows...' 'Disabling the built-in Windows VPN...') +
        ($VpnServices | ForEach-Object { "net stop $_ /y >nul 2>&1"; "sc config $_ start= disabled >nul 2>&1" }) +
        @('echo.') + (Msg 'Fatto: VPN di Windows disattivata. Per riattivarla usa "Enable VPN".' 'Done: Windows VPN disabled. To turn it back on use "Enable VPN".') + @('pause')
    $vOn = $head + @(Msg 'Riattivo la VPN integrata di Windows...' 'Enabling the built-in Windows VPN...') +
        ($VpnServices | ForEach-Object { "sc config $_ start= demand >nul 2>&1" }) +
        @('echo.') + (Msg 'Fatto: VPN di Windows attiva (i servizi partono quando servono).' 'Done: Windows VPN enabled (services start when needed).') + @('pause')
    [IO.File]::WriteAllLines("$dir\Disable VPN.cmd", [string[]]$vOff, (New-Object Text.ASCIIEncoding))
    [IO.File]::WriteAllLines("$dir\Enable VPN.cmd", [string[]]$vOn, (New-Object Text.ASCIIEncoding))
    Write-Log 'DESKTOP: sysconfig con "Disable VPN" e "Enable VPN"'

    # Windows Update: spento di default. "Enable" lo rende manuale (scarica solo quando premi
    # "Cerca aggiornamenti" o lo usa lo Store) e rimette la pagina nelle Impostazioni.
    $pageKey = "HKLM\SOFTWARE\$($WuHidePage[0])"
    $wOff = $head + @(Msg 'Disattivo Windows Update...' 'Disabling Windows Update...') +
        ($WuServices.Keys | ForEach-Object { "sc stop $_ >nul 2>&1"; "reg add `"HKLM\SYSTEM\CurrentControlSet\Services\$_`" /v Start /t REG_DWORD /d 4 /f >nul 2>&1" }) +
        ($WuTasks | ForEach-Object { "schtasks /Change /TN `"$_`" /Disable >nul 2>&1" }) +
        @("reg add `"$pageKey`" /v $($WuHidePage[1]) /t REG_SZ /d `"$($WuHidePage[3])`" /f >nul", 'echo.') +
        (Msg 'Fatto: Windows Update spento e nascosto. Per riattivarlo usa "Enable Windows Update".' 'Done: Windows Update disabled and hidden. To turn it back on use "Enable Windows Update".') + @('pause')
    $wOn = $head + @(Msg 'Riattivo Windows Update (manuale)...' 'Enabling Windows Update (manual)...') +
        ($WuServices.Keys | ForEach-Object { "reg add `"HKLM\SYSTEM\CurrentControlSet\Services\$_`" /v Start /t REG_DWORD /d 3 /f >nul 2>&1" }) +
        ($WuTasks | ForEach-Object { "schtasks /Change /TN `"$_`" /Enable >nul 2>&1" }) +
        @("reg delete `"$pageKey`" /v $($WuHidePage[1]) /f >nul 2>&1", 'echo.') +
        (Msg 'Fatto: Windows Update attivo, pagina di nuovo nelle Impostazioni. Gli aggiornamenti restano in pausa: premi "Riprendi aggiornamenti" per scaricarli.' 'Done: Windows Update enabled, page back in Settings. Updates stay paused: press "Resume updates" to download them.') + @('pause')
    [IO.File]::WriteAllLines("$dir\Disable Windows Update.cmd", [string[]]$wOff, (New-Object Text.ASCIIEncoding))
    [IO.File]::WriteAllLines("$dir\Enable Windows Update.cmd", [string[]]$wOn, (New-Object Text.ASCIIEncoding))
    Write-Log 'DESKTOP: sysconfig con "Disable Windows Update" e "Enable Windows Update"'

    # Microsoft Store: rimosso dall'immagine. "Enable Store" lo riscarica da Microsoft (wsreset -i)
    # e mette wuauserv in manuale, perche lo Store scarica le app tramite Windows Update.
    $depKey = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Appx\AppxAllUserStore\Deprovisioned'
    $sOn = $head + @(Msg 'Reinstallo Microsoft Store (serve internet)...' 'Reinstalling Microsoft Store (internet required)...') +
        ($StoreFamilies | ForEach-Object { "reg delete `"$depKey\$_`" /f >nul 2>&1" }) +
        @('reg add "HKLM\SYSTEM\CurrentControlSet\Services\wuauserv" /v Start /t REG_DWORD /d 3 /f >nul 2>&1',
          'sc start wuauserv >nul 2>&1',
          'wsreset.exe -i',
          'echo.') +
        (Msg 'Download avviato in background: tra qualche minuto Microsoft Store compare nel menu Start (arriva una notifica).' 'Download started in the background: Microsoft Store shows up in the Start menu in a few minutes (you get a notification).') +
        (Msg 'Se dopo 10 minuti non c''e, apri il Terminale come amministratore ed esegui: winget install 9WZDNCRFJBMP -s msstore' 'If it is not there after 10 minutes, open Terminal as administrator and run: winget install 9WZDNCRFJBMP -s msstore') +
        (Msg 'Nota: il servizio Windows Update ora e manuale (serve allo Store). Gli aggiornamenti di Windows restano bloccati.' 'Note: the Windows Update service is now manual (the Store needs it). Windows updates stay blocked.') + @('pause')
    $sOff = $head + @(Msg 'Rimuovo Microsoft Store...' 'Removing Microsoft Store...') +
        @('powershell -NoProfile -Command "Get-AppxPackage -AllUsers | Where-Object { $_.Name -in ''Microsoft.WindowsStore'',''Microsoft.StorePurchaseApp'' } | Remove-AppxPackage -AllUsers -ErrorAction SilentlyContinue"') +
        ($StoreFamilies | ForEach-Object { "reg add `"$depKey\$_`" /f >nul 2>&1" }) + @('echo.') +
        (Msg 'Fatto: Microsoft Store rimosso. Per reinstallarlo usa "Enable Store". Per spegnere anche il servizio Windows Update usa "Disable Windows Update".' 'Done: Microsoft Store removed. To reinstall it use "Enable Store". To also turn off the Windows Update service use "Disable Windows Update".') + @('pause')
    [IO.File]::WriteAllLines("$dir\Enable Store.cmd", [string[]]$sOn, (New-Object Text.ASCIIEncoding))
    [IO.File]::WriteAllLines("$dir\Disable Store.cmd", [string[]]$sOff, (New-Object Text.ASCIIEncoding))
    Write-Log 'DESKTOP: sysconfig con "Enable Store" e "Disable Store"'
}

function Add-BraveSetup {
    # Installer offline di Brave (firmato da Brave Software): copiato nell'immagine, installato
    # da SetupComplete.cmd prima del primo accesso, poi cancellato.
    $src = "$Here\Apps\BraveBrowserStandaloneSilentSetup.exe"
    if (-not (Test-Path $src)) {
        Write-Log 'BRAVE: installer non presente, lo scarico da GitHub (ultima versione)'
        [Net.ServicePointManager]::SecurityProtocol = 'Tls12'
        $rel = Invoke-RestMethod 'https://api.github.com/repos/brave/brave-browser/releases/latest' -Headers @{ 'User-Agent' = 'kinetixos-builder' }
        $url = ($rel.assets | Where-Object name -EQ 'BraveBrowserStandaloneSilentSetup.exe').browser_download_url
        if (-not $url) { throw 'BRAVE: installer non trovato nella release' }
        New-Item -ItemType Directory -Force (Split-Path $src) | Out-Null
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest $url -OutFile $src -UseBasicParsing
        $want = ([Text.Encoding]::ASCII.GetString((Invoke-WebRequest "$url.sha256" -UseBasicParsing).Content) -split '\s')[0]
        if ((Get-FileHash $src).Hash -ne $want.ToUpperInvariant()) { Remove-Item $src -Force; throw 'BRAVE: hash SHA256 non corrisponde' }
    }
    $sig = Get-AuthenticodeSignature $src
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Brave Software') { throw "BRAVE: firma non valida ($($sig.Status))" }
    Copy-Item $src "$Mnt\Windows\Setup\Scripts\BraveSetup.exe" -Force
    Write-Log "BRAVE: installer copiato ($([math]::Round((Get-Item $src).Length/1MB)) MB, firma valida)"
    Write-Log 'BRAVE: versione script 2 (per tutti da SetupComplete, altrimenti per utente al primo accesso; log KinetixOS-Brave.log)'
}

function Add-RustyFilesSetup {
    # rustyfiles (gestore file): l'installer e solo per l'utente corrente, quindi viene copiato nell'immagine
    # e lanciato da UserFirstLogon.cmd al primo accesso di ogni utente (per questo NON viene cancellato).
    # I file non sono firmati: la versione e fissata e si accetta solo lo SHA256 scritto in $RustyFiles.
    if (-not $RustyFiles.Enabled) { Write-Log 'RUSTYFILES: disattivato in $RustyFiles, non aggiunto'; return }
    $src = "$Here\Apps\rustyfiles-minimal-Setup.exe"
    if (-not (Test-Path $src)) {
        Write-Log "RUSTYFILES: installer non presente, lo scarico da GitHub ($($RustyFiles.Tag))"
        [Net.ServicePointManager]::SecurityProtocol = 'Tls12'
        New-Item -ItemType Directory -Force (Split-Path $src) | Out-Null
        $ProgressPreference = 'SilentlyContinue'
        # Prima in un file .part: un download interrotto non resta in Apps come se fosse buono
        Invoke-WebRequest "https://github.com/Dexmodzz/rustyfiles/releases/download/$($RustyFiles.Tag)/rustyfiles-minimal-Setup.exe" -OutFile "$src.part" -UseBasicParsing
        Move-Item "$src.part" $src -Force
    }
    $hash = (Get-FileHash $src -Algorithm SHA256).Hash
    if ($hash -ne $RustyFiles.Sha256) {
        throw "RUSTYFILES: SHA256 di $src diverso da quello atteso ($hash). Se hai cambiato versione aggiorna Tag e Sha256 in `$RustyFiles, altrimenti cancella il file"
    }
    Copy-Item $src "$Mnt\Windows\Setup\Scripts\RustyFilesSetup.exe" -Force
    Write-Log "RUSTYFILES: installer $($RustyFiles.Tag) copiato ($([math]::Round((Get-Item $src).Length/1MB)) MB, SHA256 verificato), si installa al primo accesso"
}

function Get-ReapplyLines($p, [string[]]$Hives) {
    # Righe "reg add" per riscrivere sul sistema installato i valori del piano: il setup e il primo accesso
    # (con l'aggiornamento cumulativo integrato) ne rimettono alcuni ai valori di Windows.
    $rt = @{ DWord = 'REG_DWORD'; String = 'REG_SZ'; ExpandString = 'REG_EXPAND_SZ' }
    foreach ($e in $p.Registry) {
        if ($e.Op -ne 'Set' -or $null -ne $e.Mask -or $Hives -notcontains $e.Hive -or $SkipSources -contains $e.Source) { continue }
        $t = if ($e.Type) { $e.Type } else { 'String' }
        if (-not $rt.ContainsKey($t) -or [string]::IsNullOrEmpty($e.Name) -or "$($e.Data)$($e.Sub)$($e.Name)" -match '"') { continue }
        $root = switch ($e.Hive) {
            'SYS' { 'HKLM\SYSTEM\CurrentControlSet' + $e.Sub.Substring($e.Sub.IndexOf('\')) }
            'SOFT' { "HKLM\SOFTWARE\$($e.Sub)" }
            'DEF' { "HKCU\$($e.Sub)" }
        }
        $d = if ($t -eq 'DWord') { [string][uint32]([int64]$e.Data -band 0xFFFFFFFFL) } else { [string]$e.Data }
        "reg add `"$root`" /v `"$($e.Name)`" /t $($rt[$t]) /d `"$($d.Replace('%', '%%'))`" /f >nul 2>&1"
    }
}

function Write-SetupScripts($p) {
    $scripts = "$Mnt\Windows\Setup\Scripts"; New-Item -ItemType Directory -Force $scripts | Out-Null
    $sc = New-Object Collections.Generic.List[string]
    $sc.Add('@echo off'); $sc.Add('rem Eseguito da Windows Setup prima del primo accesso.')
    foreach ($t in 'MicrosoftEdgeUpdateTaskMachineCore', 'MicrosoftEdgeUpdateTaskMachineUA') { $sc.Add("schtasks /Delete /TN `"$t`" /F >nul 2>&1") }
    foreach ($t in $p.Tasks) {
        $verb = switch ($t.Operation) { 'Enable' { '/Change /Enable' } 'Delete' { '/Delete /F' } default { '/Change /Disable' } }
        $sc.Add(("schtasks {0} /TN `"{1}`" >nul 2>&1" -f $verb, $t.Path))
    }
    foreach ($r in $p.Runs) {
        # Args e' un elenco: prima veniva scritto "System.Object[]" e i comandi non facevano nulla
        $a = (@($r.Args) | ForEach-Object { if ("$_" -match '\s') { "`"$_`"" } else { "$_" } }) -join ' '
        $sc.Add(("`"{0}`" {1} >nul 2>&1" -f $r.Exe, $a))
    }
    $sc.Add('sc config SysMain start= disabled >nul 2>&1'); $sc.Add('sc config DoSvc start= demand >nul 2>&1')
    # Valori di sistema del piano riscritti (es. RestrictAnonymous, ProtectionMode, RespectPowerModes)
    foreach ($l in Get-ReapplyLines $p @('SYS', 'SOFT')) { $sc.Add($l) }
    # VBS/HVCI: riscritti a fine setup nel caso l'attivazione automatica di Windows li abbia riaccesi
    foreach ($x in $VbsOff) {
        $root = if ($x[0] -eq 'SYS') { 'HKLM\SYSTEM\CurrentControlSet' + $x[1].Substring('ControlSet001'.Length) } else { "HKLM\SOFTWARE\$($x[1])" }
        $sc.Add("reg add `"$root`" /v $($x[2]) /t REG_DWORD /d $($x[4]) /f >nul 2>&1")
    }
    if ($defenderOff) {
        # Il setup (componente Defender dell'aggiornamento cumulativo) rimette i servizi ad Automatico:
        # li rispengo qui, a WdFilter non caricato, prima del primo accesso.
        foreach ($s in $DefenderServices + $DefenderDrivers) { $sc.Add("reg add `"HKLM\SYSTEM\CurrentControlSet\Services\$s`" /v Start /t REG_DWORD /d 4 /f >nul 2>&1") }
        # Smart App Control spento anche qui, nel caso il setup lo rimetta in valutazione (vedi $SacOff)
        $sc.Add("reg add `"HKLM\SYSTEM\CurrentControlSet\Control\CI\Policy`" /v $($SacOff[1]) /t REG_DWORD /d $($SacOff[2]) /f >nul 2>&1")
    }
    # Windows Update: il setup puo rimettere i servizi al valore originale, li rispengo e fermo.
    # WaaSMedicSvc e alcune attivita di UpdateOrchestrator sono protette: se il comando fallisce
    # resta il valore scritto nell'immagine (offline non c'e protezione).
    foreach ($s in $WuServices.Keys) {
        $sc.Add("sc stop $s >nul 2>&1")
        $sc.Add("reg add `"HKLM\SYSTEM\CurrentControlSet\Services\$s`" /v Start /t REG_DWORD /d $($WuServices[$s]) /f >nul 2>&1")
    }
    foreach ($t in $WuTasks) { $sc.Add("schtasks /Change /TN `"$t`" /Disable >nul 2>&1") }
    $sc.Add("reg add `"HKLM\SOFTWARE\$($WuHidePage[0])`" /v $($WuHidePage[1]) /t REG_SZ /d `"$($WuHidePage[3])`" /f >nul 2>&1")
    foreach ($t in 'PrinterCleanupTask', 'EduPrintProv') { $sc.Add("schtasks /Change /TN `"\Microsoft\Windows\Printing\$t`" /Disable >nul 2>&1") }
    $sc.Add('%SystemDrive%'); $sc.Add('cd \')
    $sc.Add('if exist winpepge.sys (attrib winpepge.sys -s -h & del /f winpepge.sys)')
    $sc.Add('if exist "$WINDOWS.~BT" rd /s /q "$WINDOWS.~BT"'); $sc.Add('if exist "$WINDOWS.~LS" rd /s /q "$WINDOWS.~LS"')
    # L'installer "StandaloneSilent" ha il tag needsadmin=False (installazione per utente): lanciato cosi
    # da SYSTEM finiva nel profilo di sistema e nessun utente vedeva Brave. Qui gli passo lo stesso tag
    # con needsadmin=True (installazione per tutti in Program Files). Se non riesce l'installer resta
    # e UserFirstLogon.cmd installa Brave per l'utente al primo accesso.
    # Esito in C:\Windows\Setup\Scripts\KinetixOS-Brave.log
    $sc.Add('set "BL=%~dp0KinetixOS-Brave.log"')
    $sc.Add('echo %DATE% %TIME% SetupComplete: utente %USERNAME% >> "%BL%"')
    $sc.Add('if not exist "%~dp0BraveSetup.exe" echo BraveSetup.exe ASSENTE in %~dp0 >> "%BL%"')
    $sc.Add('if exist "%~dp0BraveSetup.exe" start "" /wait "%~dp0BraveSetup.exe" /silent /install "appguid={AFE6A462-C574-4B8A-AF43-4CC60DF4563B}&appname=Brave-Release&needsadmin=True&ap=release"')
    $sc.Add('echo installazione per tutti: codice uscita %ERRORLEVEL% >> "%BL%"')
    $sc.Add('if exist "%ProgramFiles%\BraveSoftware\Brave-Browser\Application\brave.exe" (echo OK: Brave in Program Files >> "%BL%" & del /f /q "%~dp0BraveSetup.exe" >nul 2>&1) else (echo Brave NON in Program Files: lo installa UserFirstLogon >> "%BL%")')
    # Brave e sulla barra delle applicazioni: niente collegamento sul desktop pubblico
    $sc.Add('if exist "%PUBLIC%\Desktop\Brave.lnk" del /f /q "%PUBLIC%\Desktop\Brave.lnk" >nul 2>&1')
    $sc.Add('schtasks /Create /TN "KinetixOS-UnlockStart" /SC ONLOGON /DELAY 0002:00 /RU SYSTEM /RL HIGHEST /F /TR "%WINDIR%\Setup\Scripts\KinetixOS-UnlockStart.cmd" >nul 2>&1')
    # Windows Update in pausa per 10 anni dalla data di installazione (oltre alle policy di blocco)
    $pause = @(
        '$k = ''HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings''',
        'if (-not (Test-Path $k)) { New-Item $k -Force | Out-Null }',   # New-Item -Force svuotava la chiave (perdeva HideMCTLink)
        '$s = (Get-Date).ToUniversalTime(); $e = $s.AddYears(10); $f = ''yyyy-MM-ddTHH:mm:ssZ''',
        'Set-ItemProperty $k FlightSettingsMaxPauseDays 3653 -Type DWord',
        'foreach ($n in ''Feature'', ''Quality'') {',
        '    Set-ItemProperty $k "Pause${n}UpdatesStartTime" $s.ToString($f) -Type String',
        '    Set-ItemProperty $k "Pause${n}UpdatesEndTime" $e.ToString($f) -Type String',
        '}',
        'Set-ItemProperty $k PauseUpdatesStartTime $s.ToString($f) -Type String',
        'Set-ItemProperty $k PauseUpdatesExpiryTime $e.ToString($f) -Type String'
    )
    [IO.File]::WriteAllLines("$scripts\KinetixOS-PauseWU.ps1", [string[]]$pause, (New-Object Text.ASCIIEncoding))
    $sc.Add('powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0KinetixOS-PauseWU.ps1" >nul 2>&1')
    $sc.Add('del /f /q "%~dp0KinetixOS-PauseWU.ps1" >nul 2>&1')
    $sc.Add('net accounts /maxpwage:unlimited >nul')
    # CompactOS di Windows: comprime solo i file di sistema che Microsoft considera sicuri (XPRESS4K) e
    # lascia fuori Windows\Installer, DriverStore, catroot2 e i file che cambiano spesso. Prima si
    # comprimeva tutto C:\ con XPRESS8K e installer/driver leggevano file compressi (piu CPU, piu lenti).
    $sc.Add('compact /compactos:always >nul 2>&1')
    $sc.Add('del /q /f "%~f0"')
    [IO.File]::WriteAllLines("$scripts\SetupComplete.cmd", $sc, (New-Object Text.UTF8Encoding $false))
    Write-Log "SetupComplete.cmd scritto ($($sc.Count) righe)"

    $uc = New-Object Collections.Generic.List[string]; $uc.Add('@echo off')
    $regType = @{ String = 'REG_SZ'; ExpandString = 'REG_EXPAND_SZ'; DWord = 'REG_DWORD'; QWord = 'REG_QWORD'; None = 'REG_NONE' }
    foreach ($e in $p.Registry | Where-Object { $_.Hive -eq 'DEFCLS' -and $SkipSources -notcontains $_.Source }) {
        $key = "HKCU\Software\Classes\$($e.Sub)"
        $vn = if ([string]::IsNullOrEmpty($e.Name)) { '/ve' } else { "/v `"$($e.Name)`"" }
        switch ($e.Op) {
            'DeleteKey' { $uc.Add("reg delete `"$key`" /f >nul 2>&1") }
            'Delete' { $uc.Add("reg delete `"$key`" $vn /f >nul 2>&1") }
            'AddKey' { $uc.Add("reg add `"$key`" /f >nul 2>&1") }
            default {
                if (-not $regType.ContainsKey($e.Type)) { throw "Tipo $($e.Type) non gestito per HKCU Classes" }
                $d = if ($e.Type -eq 'None') { '' } else { " /d `"$($e.Data)`"" }
                $uc.Add("reg add `"$key`" $vn /t $($regType[$e.Type])$d /f >nul 2>&1")
            }
        }
    }
    # Valori utente del piano riscritti (es. ContentDeliveryAllowed, pin Copilot/Mail sulla barra)
    foreach ($l in Get-ReapplyLines $p @('DEF')) { $uc.Add($l) }
    # Effetti visivi riapplicati sull'utente reale (Windows a volte li ricalcola al primo accesso)
    foreach ($v in $VisualFx) {
        $rt = @{ DWord = 'REG_DWORD'; String = 'REG_SZ'; Binary = 'REG_BINARY' }[$v[2]]
        $d = if ($v[2] -eq 'Binary') { ($v[3] | ForEach-Object { '{0:X2}' -f $_ }) -join '' } else { $v[3] }
        $uc.Add("reg add `"HKCU\$($v[0])`" /v $($v[1]) /t $rt /d $d /f >nul 2>&1")
    }
    foreach ($v in $UserLook) {
        if ($v[2] -eq 'Binary') { $uc.Add("reg add `"HKCU\$($v[0])`" /v $($v[1]) /t REG_BINARY /d `"$((@($v[3]) | ForEach-Object { '{0:X2}' -f $_ }) -join '')`" /f >nul 2>&1") }
        else { $uc.Add("reg add `"HKCU\$($v[0])`" /v $($v[1]) /t REG_DWORD /d $($v[3]) /f >nul 2>&1") }
    }
    # Brave per l'utente se l'installazione per tutti (SetupComplete) non e' riuscita
    # Esito in %LOCALAPPDATA%\KinetixOS-Brave.log
    $uc.Add('set "BL=%LOCALAPPDATA%\KinetixOS-Brave.log"')
    $uc.Add('echo %DATE% %TIME% UserFirstLogon: utente %USERNAME% >> "%BL%"')
    $uc.Add('if exist "%ProgramFiles%\BraveSoftware\Brave-Browser\Application\brave.exe" goto :braveok')
    $uc.Add('if exist "%LOCALAPPDATA%\BraveSoftware\Brave-Browser\Application\brave.exe" goto :braveok')
    $uc.Add('if not exist "%WINDIR%\Setup\Scripts\BraveSetup.exe" (echo BraveSetup.exe ASSENTE >> "%BL%" & goto :braveok)')
    $uc.Add('start "" /wait "%WINDIR%\Setup\Scripts\BraveSetup.exe"')
    $uc.Add('echo installazione per utente: codice uscita %ERRORLEVEL% >> "%BL%"')
    # L'installer puo creare il collegamento sul desktop qualche secondo dopo: aspetto fino a 30 secondi
    $uc.Add('set /a BW=0')
    $uc.Add(':bravewait')
    $uc.Add('if exist "%USERPROFILE%\Desktop\Brave.lnk" goto :braveok')
    $uc.Add('if %BW% GEQ 30 goto :braveok')
    $uc.Add('timeout /t 2 /nobreak >nul')
    $uc.Add('set /a BW+=2')
    $uc.Add('goto :bravewait')
    $uc.Add(':braveok')
    $uc.Add('if exist "%LOCALAPPDATA%\BraveSoftware\Brave-Browser\Application\brave.exe" echo OK: Brave per l''utente >> "%BL%"')
    $uc.Add('if exist "%ProgramFiles%\BraveSoftware\Brave-Browser\Application\brave.exe" echo OK: Brave per tutti >> "%BL%"')
    # Collegamento di Brave sul desktop tolto (Brave resta sulla barra e nel menu Start).
    # Il desktop puo essere in OneDrive o spostato: uso la cartella Desktop vera dell'utente.
    $uc.Add('for /f "usebackq delims=" %%d in (`powershell -NoProfile -Command "[Environment]::GetFolderPath(''Desktop'')"`) do if exist "%%d\Brave.lnk" del /f /q "%%d\Brave.lnk" >nul 2>&1')
    $uc.Add('if exist "%USERPROFILE%\Desktop\Brave.lnk" del /f /q "%USERPROFILE%\Desktop\Brave.lnk" >nul 2>&1')
    $uc.Add('if exist "%PUBLIC%\Desktop\Brave.lnk" del /f /q "%PUBLIC%\Desktop\Brave.lnk" >nul 2>&1')
    $uc.Add('rundll32.exe user32.dll,UpdatePerUserSystemParameters 1, True')
    $uc.Add('taskkill /f /im explorer.exe >nul 2>&1'); $uc.Add('start "" explorer.exe')
    if ($RustyFiles.Enabled) {
        # rustyfiles per l'utente, poi avvio in background a ogni accesso (stessa voce che scrive il programma
        # con "Avvia con Windows"): cosi le cartelle aperte in Esplora file passano a rustyfiles.
        # Explorer resta per barra, desktop e menu Start. Esito in %LOCALAPPDATA%\KinetixOS-RustyFiles.log
        $uc.Add('set "RL=%LOCALAPPDATA%\KinetixOS-RustyFiles.log"')
        $uc.Add('set "RF=%LOCALAPPDATA%\rustyfiles\current\rustyfiles.exe"')
        $uc.Add('echo %DATE% %TIME% UserFirstLogon: utente %USERNAME% >> "%RL%"')
        $uc.Add('if exist "%RF%" goto :rfok')
        $uc.Add('if not exist "%WINDIR%\Setup\Scripts\RustyFilesSetup.exe" (echo RustyFilesSetup.exe ASSENTE >> "%RL%" & goto :rfend)')
        $uc.Add('start "" /wait "%WINDIR%\Setup\Scripts\RustyFilesSetup.exe" --silent')
        $uc.Add('echo installazione: codice uscita %ERRORLEVEL% >> "%RL%"')
        $uc.Add('if not exist "%RF%" (echo rustyfiles NON installato: resta Esplora file >> "%RL%" & goto :rfend)')
        $uc.Add(':rfok')
        $uc.Add('reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Run" /v rustyfiles /t REG_SZ /d "\"%RF%\" --background" /f >nul 2>&1')
        $uc.Add('start "" "%RF%" --background')
        $uc.Add('echo OK: rustyfiles installato e avviato in background >> "%RL%"')
        $uc.Add(':rfend')
    }
    # Start: Windows aggiunge da solo Impostazioni ed Esplora file tra le app aggiunte quando il layout
    # vuoto viene sbloccato (KinetixOS-UnlockStart, 2 minuti dopo l'accesso). 3 minuti dopo l'accesso
    # questo script li toglie con "Rimuovi da Start", come faresti a mano. Esito in %LOCALAPPDATA%\KinetixOS-Start.log
    $unpin = @(
        'Start-Sleep -Seconds 180',
        '$log = Join-Path $env:LOCALAPPDATA ''KinetixOS-Start.log''',
        '$want = @(''windows.immersivecontrolpanel_cw5n1h2txyewy!microsoft.windows.immersivecontrolpanel'', ''Microsoft.Windows.Explorer'')',
        'try {',
        '    $apps = (New-Object -ComObject Shell.Application).NameSpace(''shell:::{4234d49b-0245-4df3-b780-3893943456e1}'').Items()',
        '    foreach ($a in $apps) {',
        '        if ($want -notcontains $a.Path) { continue }',
        '        $v = @($a.Verbs()) | Where-Object { ($_.Name -replace ''&'', '''') -match ''Rimuovi da Start|Unpin from Start'' } | Select-Object -First 1',
        '        if ($v) { $v.DoIt(); Add-Content $log "$(Get-Date) tolto da Start: $($a.Name)" }',
        '        else { Add-Content $log "$(Get-Date) non era tra le app aggiunte: $($a.Name)" }',
        '    }',
        '}',
        'catch { Add-Content $log "$(Get-Date) errore: $($_.Exception.Message)" }'
    )
    [IO.File]::WriteAllLines("$scripts\KinetixOS-UnpinStart.ps1", [string[]]$unpin, (New-Object Text.ASCIIEncoding))
    $uc.Add('start "" /min powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "%WINDIR%\Setup\Scripts\KinetixOS-UnpinStart.ps1"')
    [IO.File]::WriteAllLines("$scripts\UserFirstLogon.cmd", $uc, (New-Object Text.UTF8Encoding $false))
    Set-Reg DEF 'Software\Microsoft\Windows\CurrentVersion\RunOnce' 'UserFirstLogon' 'ExpandString' '%windir%\System32\cmd.exe /c "%windir%\Setup\Scripts\UserFirstLogon.cmd"'
    Write-Log "UserFirstLogon.cmd scritto ($($uc.Count) righe) + RunOnce profilo predefinito"
}

function Get-MountedImageName {
    $norm = { param($x) ($x -replace '^\\\\\?\\', '').TrimEnd('\').ToLowerInvariant() }
    $m = Get-WindowsImage -Mounted | Where-Object { (& $norm $_.Path) -eq (& $norm $Mnt) } | Select-Object -First 1
    if (-not $m) { return '' }
    $img = Get-WindowsImage -ImagePath ($m.ImagePath -replace '^\\\\\?\\', '') -Index $m.ImageIndex
    return $img.ImageName
}

# ------------------------------------------------------------------ esecuzione
try {
    if (-not (Test-Path "$Mnt\Windows\System32\config\SOFTWARE")) { throw "MountDir non valido: $Mnt" }
    $imageName = Get-MountedImageName
    $defenderOff = $imageName -match 'Defender Off'
    Write-Log "Immagine: $Mnt | nome: '$imageName' | Defender Off: $defenderOff"

    $script:Deprovisioned = @()
    Remove-Apps
    $p = Get-Content "$Here\TweakPlan.json" -Raw | ConvertFrom-Json
    $errors = New-Object Collections.Generic.List[string]
    try {
        Mount-Hives
        # App rimosse segnate come "deprovisioned": Windows e lo Store non le reinstallano da soli
        # (con l'aggiornamento di dicembre MicrosoftWindows.CrossDevice tornava dallo Store).
        foreach ($f in $script:Deprovisioned | Select-Object -Unique) { [W11XL.OfflineReg]::AddKey((Get-RegPath SOFT "Microsoft\Windows\CurrentVersion\Appx\AppxAllUserStore\Deprovisioned\$f")) }
        Write-Log "APPX: $(@($script:Deprovisioned | Select-Object -Unique).Count) app segnate come deprovisioned"
        Remove-EdgeOffline
        Remove-OneDriveOffline
        Write-StartLayout
        Add-DesktopSysconfig
        foreach ($x in $Policies) { Set-Reg SOFT $x[0] $x[1] $x[2] $x[3] }
        Write-Log "POLICY KinetixOS-win/aggiornamenti/driver/Edge: $($Policies.Count) valori"
        $n = 0
        foreach ($e in $p.Registry) {
            if ($e.Hive -eq 'DEFCLS') { continue }
            if ($SkipSources -contains $e.Source) { continue }
            try {
                switch ($e.Op) {
                    'Set' {
                        $data = if ($null -ne $e.Mask) { Get-MaskedData $e } else { $e.Data }
                        $type = if ($e.Type) { $e.Type } else { 'String' }
                        Set-Reg $e.Hive $e.Sub $e.Name $type $data
                    }
                    'Delete' { Remove-RegValue $e.Hive $e.Sub $e.Name }
                    'DeleteKey' { Remove-RegKey $e.Hive $e.Sub }
                    'AddKey' { [W11XL.OfflineReg]::AddKey((Get-RegPath $e.Hive $e.Sub)) }
                    default { throw "Operazione sconosciuta $($e.Op)" }
                }
                $n++
            }
            catch {
                $msg = "REGISTRO [$($e.Source)] $($e.Op) $($e.Hive)\$($e.Sub)\$($e.Name): $($_.Exception.Message)"
                if ($e.IgnoreErrors) { Write-Log "IGNORATO $msg" } else { $errors.Add($msg); Write-Log "ERRORE $msg" }
            }
        }
        Write-Log "REGISTRO applicati $n valori dal piano"
        foreach ($s in $KinetixServices.Keys) { Set-ServiceStart $s $KinetixServices[$s] 'KinetixOS-win' }
        foreach ($s in $p.Services) { Set-ServiceStart $s.Name $s.Start $s.Source }
        # Meno processi e RAM: Windows separa ogni servizio in un svchost.exe proprio quando la RAM
        # supera 3,5 GB (valore predefinito 3670016 KB). Con il limite al massimo restano raggruppati.
        Set-Reg SYS 'ControlSet001\Control' 'SvcHostSplitThresholdInKB' 'DWord' 0xFFFFFFFF
        Write-Log 'LEGGERO: servizi svchost raggruppati (SvcHostSplitThresholdInKB=0xFFFFFFFF)'
        foreach ($s in $LeanServices.Keys) { Set-ServiceStart $s $LeanServices[$s] 'Leggero' }
        foreach ($v in $VisualFx) { Set-Reg DEF $v[0] $v[1] $v[2] $v[3] }
        Write-Log 'EFFETTI VISIVI: personalizzati (animazioni, dissolvenze e ombre spente)'
        # Stampa e VPN di Windows spente di default (si riattivano con i file in C:\sysconfig).
        # Internet via cavo/Wi-Fi non usa questi servizi; le VPN di terze parti (WireGuard, OpenVPN,
        # NordVPN...) usano i propri servizi. Serve riattivarli solo per VPN integrate di Windows o PPPoE.
        foreach ($s in $PrintServices + $VpnServices) { Set-ServiceStart $s 4 'Spento di default' }
        Set-Reg SYS 'ControlSet001\Services\WSearch' 'DelayedAutostart' 'DWord' 1
        Set-Reg SOFT 'Policies\Microsoft\Windows\System' 'AllowClipboardHistory' 'DWord' 0
        Set-Reg SOFT 'Policies\Microsoft\Windows\System' 'AllowCrossDeviceClipboard' 'DWord' 0
        foreach ($x in $LeanPolicies) { Set-Reg SOFT $x[0] $x[1] $x[2] $x[3] }
        Write-Log "LEGGERO: $($LeanPolicies.Count) policy IA/Recall"
        foreach ($x in $VbsOff) { Set-Reg $x[0] $x[1] $x[2] $x[3] $x[4] }
        Write-Log 'LEGGERO: VBS, Integrita della memoria (HVCI) e Credential Guard spenti'
        foreach ($s in $WuServices.Keys) { Set-ServiceStart $s $WuServices[$s] 'Windows Update spento' }
        Set-Reg SOFT $WuHidePage[0] $WuHidePage[1] $WuHidePage[2] $WuHidePage[3]
        Write-Log 'WINDOWS UPDATE: servizi spenti, pagina nascosta dalle Impostazioni (si riattiva con "Enable Windows Update")'
        if ($defenderOff) {
            foreach ($s in $DefenderServices + $DefenderDrivers) { Set-ServiceStart $s 4 'Defender Off' }
            foreach ($x in $DefenderPolicies) { Set-Reg SOFT $x[0] $x[1] $x[2] $x[3] }
            Write-Log "DEFENDER OFF: driver WdFilter/WdBoot/WdNisDrv spenti, protezione antimanomissione off, $($DefenderPolicies.Count) policy"
            Set-Reg SOFT 'Policies\Microsoft\Windows Defender Security Center\Notifications' 'DisableNotifications' 'DWord' 1
            Remove-RegValue SOFT 'Microsoft\Windows\CurrentVersion\Run' 'SecurityHealth'
            Write-Log 'DEFENDER OFF: servizi disattivati, notifiche off, icona tray rimossa'
            Set-Reg SYS $SacOff[0] $SacOff[1] 'DWord' $SacOff[2]
            Write-Log 'DEFENDER OFF: Smart App Control spento (senza Defender ogni .msi aspettava 120 s)'
        }
        else { Write-Log 'DEFENDER ON: Defender lasciato attivo' }
        Write-SetupScripts $p
        Add-BraveSetup
        Add-RustyFilesSetup
        # Per autounattend.xml: script della tastiera/formato e account locale senza domande di sicurezza
        Copy-Item "$Here\Set-OobeLocale.ps1" "$Mnt\Windows\Setup\Scripts\Set-OobeLocale.ps1" -Force
        Set-Reg SOFT 'Policies\Microsoft\Windows\System' 'NoLocalPasswordResetQuestions' 'DWord' 1
        Write-Log 'UNATTEND: Set-OobeLocale.ps1 copiato, domande di sicurezza dell''account locale disattivate'
    }
    finally { Dismount-Hives }
    if ($errors.Count -gt 0) { throw "$($errors.Count) errori di registro (vedi sopra)" }
    Write-Log 'COMPLETATO senza errori.'
    exit 0
}
catch {
    Write-Log "ERRORE, mi fermo: $($_.Exception.Message)"
    exit 1
}
