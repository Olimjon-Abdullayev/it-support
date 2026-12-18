@echo off
setlocal
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
echo Office Setup V2 - downloading and verifying the installer...
"%PS%" -NoProfile -Command "$ErrorActionPreference='Stop'; $p=Join-Path $env:TEMP ('Office-'+[guid]::NewGuid()+'.ps1'); try { Invoke-WebRequest 'https://raw.githubusercontent.com/Olimjon-Abdullayev/it-support/e36524bf916db0a4f5b54f57b0e67b6a0b83adf8/Office/Office.ps1' -UseBasicParsing -OutFile $p -ErrorAction Stop; if((Get-FileHash $p).Hash -ne '7cdd4a2fc48fba3fa06909025eb8ca1cf3b8c0c72906d1f5d348d6855eeadc99'){throw 'Wrong file hash'}; Unblock-File $p; & (Join-Path $PSHOME 'powershell.exe') -NoProfile -ExecutionPolicy RemoteSigned -File $p; $code=$LASTEXITCODE } finally { Remove-Item -LiteralPath $p -ErrorAction SilentlyContinue }; exit $code"
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" echo Setup failed or was cancelled. See the message above.
pause
exit /b %RC%
