# Replica delle rimozioni di Windows X-Lite "Optimum 11" 26H1 v2 su un'immagine 26H2 ufficiale.
# Eseguito da NTLite (Commands > PostUpdates) con -MountDir "[MOUNTDIR]".
# Nomi presi dal confronto DISM in sola lettura (C:\XLiteCompare\Lists).
# Escluso di proposito: Microsoft Store (serve ad Atlas), Edge (lo toglie Atlas),
# WMIC, servizi/policy/Defender (li gestisce Atlas), blocco Windows Update, OOBE automatica.
# Si ferma al primo errore DISM senza forzare nulla.
param([Parameter(Mandatory)][string]$MountDir)

$ErrorActionPreference = 'Stop'
$logDir = 'C:\XLiteReplica\Logs'
New-Item -ItemType Directory -Force $logDir | Out-Null
$log = Join-Path $logDir ("Apply-{0:yyyyMMdd-HHmmss}.log" -f (Get-Date))
function Write-Log([string]$m) { $l = "{0:HH:mm:ss} {1}" -f (Get-Date), $m; Add-Content -Path $log -Value $l; Write-Host $l }

$Appx = @(
    'Clipchamp.Clipchamp'
    'Microsoft.ApplicationCompatibilityEnhancements'
    'Microsoft.AV1VideoExtension'
    'Microsoft.AVCEncoderVideoExtension'
    'Microsoft.BingNews'
    'Microsoft.BingSearch'
    'Microsoft.BingWeather'
    'Microsoft.GamingApp'
    'Microsoft.GetHelp'
    'Microsoft.MicrosoftOfficeHub'
    'Microsoft.MicrosoftSolitaireCollection'
    'Microsoft.MicrosoftStickyNotes'
    'Microsoft.MPEG2VideoExtension'
    'Microsoft.OutlookForWindows'
    'Microsoft.Paint'
    'Microsoft.PowerAutomateDesktop'
    'Microsoft.RawImageExtension'
    'Microsoft.ScreenSketch'
    'Microsoft.Todos'
    'Microsoft.Windows.DevHome'
    'Microsoft.Windows.Photos'
    'Microsoft.WindowsAlarms'
    'Microsoft.WindowsCalculator'
    'Microsoft.WindowsCamera'
    'Microsoft.WindowsFeedbackHub'
    'Microsoft.WindowsNotepad'
    'Microsoft.WindowsSoundRecorder'
    'Microsoft.WindowsTerminal'
    'Microsoft.Xbox.TCUI'
    'Microsoft.XboxGamingOverlay'
    'Microsoft.XboxIdentityProvider'
    'Microsoft.XboxSpeechToTextOverlay'
    'Microsoft.YourPhone'
    'Microsoft.ZuneMusic'
    'MicrosoftCorporationII.QuickAssist'
    'MicrosoftWindows.Client.WebExperience'
    'MicrosoftWindows.CrossDevice'
    'MSTeams'
)
$Capabilities = @('Hello.Face.20134', 'MathRecognizer', 'Windows.Kernel.LA57')
$FeaturesRemovePayload = @('VirtualMachinePlatform', 'DirectoryServices-ADAM-Client')

try {
    if (-not (Test-Path (Join-Path $MountDir 'Windows\System32\config\SOFTWARE'))) { throw "MountDir non valido: $MountDir" }
    Write-Log "Immagine: $MountDir"

    $provisioned = Get-AppxProvisionedPackage -Path $MountDir
    foreach ($name in $Appx) {
        $pkg = $provisioned | Where-Object DisplayName -EQ $name
        if (-not $pkg) { Write-Log "APPX gia assente: $name"; continue }
        foreach ($p in $pkg) {
            Remove-AppxProvisionedPackage -Path $MountDir -PackageName $p.PackageName | Out-Null
            Write-Log "APPX rimossa: $($p.PackageName)"
        }
    }

    $caps = Get-WindowsCapability -Path $MountDir
    foreach ($prefix in $Capabilities) {
        $cap = $caps | Where-Object { $_.Name -like "$prefix~*" -and $_.State -eq 'Installed' }
        if (-not $cap) { Write-Log "CAPABILITY gia assente: $prefix"; continue }
        foreach ($c in $cap) {
            Remove-WindowsCapability -Path $MountDir -Name $c.Name | Out-Null
            Write-Log "CAPABILITY rimossa: $($c.Name)"
        }
    }

    foreach ($f in $FeaturesRemovePayload) {
        $feat = Get-WindowsOptionalFeature -Path $MountDir -FeatureName $f -ErrorAction SilentlyContinue
        if (-not $feat) { Write-Log "FEATURE non presente: $f"; continue }
        if ($feat.State -eq 'DisabledWithPayloadRemoved') { Write-Log "FEATURE gia rimossa: $f"; continue }
        Disable-WindowsOptionalFeature -Path $MountDir -FeatureName $f -Remove -NoRestart | Out-Null
        Write-Log "FEATURE disattivata con payload rimosso: $f"
    }

    $scripts = Join-Path $MountDir 'Windows\Setup\Scripts'
    $target = Join-Path $scripts 'SetupComplete.cmd'
    if (Test-Path $target) {
        if ((Get-FileHash $target).Hash -eq (Get-FileHash 'C:\XLiteReplica\SetupComplete.cmd').Hash) {
            Write-Log 'SetupComplete.cmd gia presente e identico: salto.'
            Write-Log 'COMPLETATO senza errori.'
            exit 0
        }
        throw "Esiste gia un altro $target nell'immagine: non lo sovrascrivo."
    }
    New-Item -ItemType Directory -Force $scripts | Out-Null
    Copy-Item 'C:\XLiteReplica\SetupComplete.cmd' $target
    Write-Log "SetupComplete.cmd copiato in $target"

    Write-Log 'COMPLETATO senza errori.'
    exit 0
}
catch {
    Write-Log "ERRORE, mi fermo: $($_.Exception.Message)"
    exit 1
}
