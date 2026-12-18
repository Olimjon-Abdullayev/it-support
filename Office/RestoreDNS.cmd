@echo off
setlocal
set "OFFICE_FILE=%~dp0Office.ps1"
set "WINPS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "WINPS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
"%WINPS%" -NoProfile -Command "$ErrorActionPreference='Stop'; if((Get-FileHash -LiteralPath $env:OFFICE_FILE -Algorithm SHA256).Hash -ne '7cdd4a2fc48fba3fa06909025eb8ca1cf3b8c0c72906d1f5d348d6855eeadc99'){throw 'Unexpected Office.ps1. Get a fresh copy.'}; Unblock-File -LiteralPath $env:OFFICE_FILE"
if errorlevel 1 goto failed
"%WINPS%" -NoProfile -ExecutionPolicy RemoteSigned -File "%OFFICE_FILE%" -Mode RestoreDNS
if errorlevel 1 goto failed
echo.
pause
exit /b 0
:failed
echo Office Setup could not complete. Review the messages above.
pause
exit /b 1
