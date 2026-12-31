@echo off
rem Replica della parte utile del SetupComplete.cmd di Windows X-Lite.
rem Tolti: disattivazione SysMain/DoSvc (li gestisce Atlas), etichetta "Windows X-Lite",
rem cancellazione di defaultuser0 (puo servire alla configurazione iniziale), riavvio forzato.
rem "wmic ... PasswordExpires=False" sostituito da "net accounts" (stesso effetto, senza WMIC).
%SystemDrive%
cd \
if exist winpepge.sys (attrib winpepge.sys -s -h & del /f winpepge.sys)
if exist "$WINDOWS.~BT" rd /s /q "$WINDOWS.~BT"
if exist "$WINDOWS.~LS" rd /s /q "$WINDOWS.~LS"
net accounts /maxpwage:unlimited >nul
rem Compressione di tutto il disco di sistema come X-Lite (WOF XPRESS8K).
compact /c /s /i /a /q /exe:XPRESS8K "%SystemDrive%\*" >nul
del /q /f "%~f0"
