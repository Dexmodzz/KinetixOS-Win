# KinetixOS-Win

Builder che trasforma una ISO ufficiale di **Windows 11 26H2** in una versione più leggera: meno app, meno servizi, meno processi in background.

Qui ci sono solo gli script. **La ISO di Windows non è inclusa**: scaricala dal sito Microsoft. Serve una licenza di Windows valida.

La ISO creata contiene due versioni, da scegliere durante l'installazione:

| Versione | Per chi |
|---|---|
| **Defender On** | Microsoft Defender resta attivo. Consigliata se non hai un altro antivirus |
| **Defender Off** | Defender e Smart App Control sono spenti. Il PC resta senza antivirus |

## Cosa serve

- Windows 10 o 11 con permessi di amministratore
- Circa **40 GB liberi** su `C:`
- La ISO ufficiale di Windows 11 26H2 x64, che contenga l'edizione **Pro**
- Internet, almeno per il primo build

Se mancano, il builder scarica o installa da solo:

- **oscdimg** (Windows ADK, solo "Deployment Tools") e **wimlib** (dentro NTLite), con `winget`
- gli installer di **Brave** e **rustyfiles**, che finiscono in `Apps\`

Se `winget` non c'è, installa a mano [Windows ADK](https://learn.microsoft.com/windows-hardware/get-started/adk-install) e [NTLite](https://www.ntlite.com).

## Come creare la ISO

1. Scarica questa repo: **Code > Download ZIP**, poi estrai tutto in una cartella, per esempio `C:\KinetixOS-win`.
2. Trascina la ISO di Windows 11 sopra **`Crea-ISO-KinetixOS.cmd`**, oppure fai doppio clic e sceglila.
3. Conferma la richiesta di amministratore.
4. Aspetta 40-80 minuti. Il lavoro continua anche se chiudi la finestra.

La nuova ISO viene creata accanto all'originale con il nome `KinetixOS-win.iso`. La ISO originale non viene mai modificata.

### Da PowerShell

In un PowerShell aperto come amministratore:

```powershell
powershell -ExecutionPolicy Bypass -File C:\KinetixOS-win\Build-KinetixOS.ps1 -IsoPath "D:\Win11.iso" -OutIso "D:\KinetixOS-win.iso"
```

| Opzione | A cosa serve | Predefinito |
|---|---|---|
| `-IsoPath` | ISO di partenza | la chiede |
| `-OutIso` | ISO da creare | `KinetixOS-win.iso` accanto all'originale |
| `-WorkDir` | cartella temporanea | `C:\KinetixOSWork` |
| `-Edition` | edizione da usare | `Windows 11 Pro` |
| `-Version` | versione di Windows | `26H2` |
| `-SkipResetBase` | salta la pulizia finale: più veloce, ISO più grande | no |

## Integrare gli aggiornamenti (facoltativo)

1. Apri il [Microsoft Update Catalog](https://www.catalog.update.microsoft.com) e cerca `Cumulative Update for Windows 11 Version 26H2 x64`.
2. Scegli il più recente, evitando "Preview", ".NET" e "Dynamic".
3. Scarica **tutti** i file `.msu` proposti e mettili in `Updates\`.
4. Crea la ISO.

Il builder controlla la firma Microsoft di ogni file. Se `Updates\` è vuota, la ISO resta alla build originale.

## Installare la ISO

Scrivila su una chiavetta USB, per esempio con [Rufus](https://rufus.ie), oppure provala prima in una macchina virtuale.

Il setup chiede lingua, tastiera, versione, disco, nome utente e password. Alla pagina del codice prodotto scegli **"Non ho un codice Product Key"**: subito dopo compare la scelta tra Defender Off e Defender On. Non chiede l'account Microsoft e funziona anche senza TPM 2.0 o Secure Boot.

In **VirtualBox** spunta "Skip Unattended Installation", altrimenti compare l'errore `VERR_ALREADY_EXISTS`.

## Cosa cambia

- **Rimossi:** Edge (WebView2 resta), OneDrive, Microsoft Store e molte app preinstallate, comprese Foto, Calcolatrice, Blocco note e Terminale
- **Aggiunti:** Brave e [rustyfiles minimal](https://github.com/Dexmodzz/rustyfiles) come gestore file
- **Attivato:** ASP.NET 4.8
- **Spenti:** telemetria, Copilot, Recall, Windows Update, stampa, VPN integrata di Windows
- **Aspetto:** tema scuro, meno animazioni, menu Start vuoto

### Riattivare quello che serve

Sul desktop c'è il collegamento alla cartella `C:\sysconfig`, con file pronti da aprire con un doppio clic:

- `Enable Printing` / `Disable Printing`
- `Enable VPN` / `Disable VPN`
- `Enable Windows Update` / `Disable Windows Update`
- `Enable Store` / `Disable Store`

### Sicurezza: da sapere prima

Per guadagnare prestazioni vengono ridotte alcune protezioni, **in entrambe le versioni**:

- Windows Update è spento: gli aggiornamenti di sicurezza non arrivano finché non lo riattivi
- SmartScreen è spento
- Integrità della memoria (VBS/HVCI) e Credential Guard sono spenti
- Le mitigazioni della CPU contro Spectre e Meltdown sono disattivate
- La richiesta di amministratore (UAC) compare senza oscurare il desktop

Non è adatta a PC di lavoro o con dati delicati.

## Personalizzare

Quasi tutto si cambia all'inizio di `Apply-KinetixOS.ps1`:

| Voce | Cosa contiene |
|---|---|
| `$Appx` | app da rimuovere |
| `$FeaturesEnable` | funzionalità di Windows da attivare |
| `$RustyFiles` | versione di rustyfiles; `Enabled = $false` per escluderlo |
| `$KinetixServices`, `$LeanServices` | servizi |
| `$Policies` | policy di sistema |

Le altre modifiche di registro, servizi e attività pianificate sono in `TweakPlan.json`.

## Se qualcosa non va

- **Il build si ferma:** apri l'ultimo file in `Logs\` e cerca `ERRORE`.
- **rustyfiles non c'è dopo l'installazione:** guarda `%LOCALAPPDATA%\KinetixOS-RustyFiles.log`. I suoi file non sono firmati e nella versione Defender On l'antivirus può bloccarli.
- **Brave non c'è:** guarda `C:\Windows\Setup\Scripts\KinetixOS-Brave.log`.

## File

| File | A cosa serve |
|---|---|
| `Crea-ISO-KinetixOS.cmd` | avvio con trascinamento della ISO |
| `Build-KinetixOS.ps1` | crea la ISO dall'inizio alla fine |
| `New-DualSource.ps1` | prepara le versioni Defender Off e On |
| `Apply-KinetixOS.ps1` | applica le modifiche all'immagine |
| `TweakPlan.json` | elenco di registro, servizi e attività |
| `OfflineReg.cs` | scrive nel registro dell'immagine |
| `autounattend.xml`, `Set-OobeLocale.ps1` | installazione guidata |
| `KinetixOS-win-26H2.xml` | preset per chi usa NTLite a mano (vedi `LEGGIMI.txt`) |
| `Vecchi\` | versioni superate, non servono al build |

---

Progetto non ufficiale, non collegato a Microsoft. Usalo a tuo rischio e fai un backup prima di installare.
