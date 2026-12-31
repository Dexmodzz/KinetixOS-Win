# Eseguito dal file autounattend.xml (fase specialize) prima della configurazione finale.
# Copia nella sezione oobeSystem la tastiera e il formato scelti nella prima schermata del Setup,
# cosi la configurazione finale non li richiede. Se qualcosa non va, restano i valori italiani.
$u = "$env:WINDIR\Panther\unattend.xml"
$log = "$env:WINDIR\Setup\Scripts\Set-OobeLocale.log"
try {
    if (-not (Test-Path $u)) { "unattend.xml assente" | Out-File $log; exit 0 }
    $kb = (Get-ItemProperty 'Registry::HKEY_USERS\.DEFAULT\Keyboard Layout\Preload' -ErrorAction Stop).'1'
    $loc = (Get-ItemProperty 'Registry::HKEY_USERS\.DEFAULT\Control Panel\International' -ErrorAction Stop).LocaleName
    [xml]$x = Get-Content $u -Raw -Encoding UTF8
    $ns = New-Object Xml.XmlNamespaceManager $x.NameTable
    $ns.AddNamespace('u', 'urn:schemas-microsoft-com:unattend')
    $c = $x.SelectSingleNode("//u:settings[@pass='oobeSystem']/u:component[@name='Microsoft-Windows-International-Core']", $ns)
    if (-not $c) { "sezione International-Core assente" | Out-File $log; exit 0 }
    if ($kb -match '^[0-9A-Fa-f]{8}$') { $c.SelectSingleNode('u:InputLocale', $ns).InnerText = ('{0}:{1}' -f $kb.Substring(4), $kb) }
    if ($loc -match '^[a-zA-Z]{2,3}(-[A-Za-z0-9]+)+$') { $c.SelectSingleNode('u:UserLocale', $ns).InnerText = $loc }
    $x.Save($u)
    "tastiera=$kb formato=$loc" | Out-File $log
}
catch { "errore: $($_.Exception.Message)" | Out-File $log }
exit 0
