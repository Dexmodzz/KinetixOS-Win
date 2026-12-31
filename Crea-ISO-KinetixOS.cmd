@echo off
rem Trascina una ISO di Windows 11 su questo file, oppure fai doppio clic e sceglila.
rem La nuova ISO viene creata accanto all'originale con il nome KinetixOS-win.iso.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Build-KinetixOS.ps1" -IsoPath "%~1" -Pause
