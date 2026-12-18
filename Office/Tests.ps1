# Test in an isolated PowerShell process. No real AD, registry or network actions.
$ErrorActionPreference='Stop'
. "$PSScriptRoot/Office.ps1"
$count=0
function Assert($Ok,$Label) {
    if (!$Ok) { throw "FAIL $Label" }
    $script:count++
    Write-Output "PASS $Label"
}
foreach ($s in 'example.loc','office.example.local','ab.cd','sub-1.site2.test') { Assert (Test-DomainName $s) $s }
foreach ($s in 'localhost','127.0.0.1','http://abc.local','-corp.local','bad..local','corp-.test','corp.loc ;test') { Assert (!(Test-DomainName $s)) $s }
foreach ($s in 'OPS-001','A','12345678901234A') { Assert (Test-PCName $s) $s }
foreach ($s in 'OPS 9','-pc','PC-','0099','123456789012345A','abc.foo') { Assert (!(Test-PCName $s)) $s }
foreach ($s in '192.168.1.1','10.0.0.1','172.16.0.9') { Assert (Test-Address $s) $s }
foreach ($s in '0.0.0.0','127.0.0.1','10.1','10.0.0.999','224.1.2.3','10.0.02.5','10.0.0.1;cmd') { Assert (!(Test-Address $s)) $s }
$temp=[IO.Path]::GetTempFileName()
try {
    $entry=@{Hash=(Get-FileHash $temp).Hash}
    Confirm-Installer $entry $temp
    Add-Content $temp 'tamper'
    $blocked=$false
    try { Confirm-Installer $entry $temp } catch { $blocked=$true }
    Assert $blocked 'modified installer blocked'
} finally { Remove-Item $temp }
function Get-DnsClientServerAddress { [pscustomobject]@{ServerAddresses=@('1.1.1.1')} }
function Get-NetAdapter { [pscustomobject]@{Status='Up';ifIndex=2;Name='LAN';InterfaceGuid='{00000000-0000-0000-0000-000000000001}'} }
function Get-NetIPAddress { '192.168.1.3' }
function Get-ItemProperty { [pscustomobject]@{NameServer=$script:static;DnsBackup=$script:backup} }
function New-ItemProperty { param($Name,$Value,$Path,$PropertyType,[switch]$Force)
    if ($Name -eq 'DnsBackup') { $script:backup=$Value } else { $script:pending=$Value }
}
function Remove-ItemProperty { $script:backup=$null }
function Test-Path { $true }
function New-Item { throw 'Unexpected New-Item' }
function Read-Host { if (!$script:answers.Count) { throw 'Input ended' }; $script:answers.Dequeue() }
function Set-IPv4Dns($Index,$Servers) { $script:sets+=1; $script:dns=$Servers -join ',' }
function Resolve-DnsName {
    param($Name,$Server,$Type,[switch]$DnsOnly,$ErrorAction)
    if ($Server -and $Server -ne '192.168.1.2') { throw 'Bad DNS' }
    if (!$Server -and !$script:discovered -and $script:dns -ne '192.168.1.2') { throw 'No AD DNS' }
    [pscustomobject]@{NameTarget='dc.example.loc'; Port=389}
}
function Get-Credential { if (!$script:cancel) { 'mock' } }
function Add-Computer {
    param($DomainName,$NewName,$Credential,[switch]$Force,[switch]$PassThru,$ErrorAction)
    $script:attempts++
    $script:actualPC=$NewName
    if ($script:failure -eq 'login') { throw 'Access denied' }
    if ($script:failure -eq 'retry' -and $script:attempts -eq 1) { throw '1355' }
    [pscustomobject]@{HasSucceeded=$true}
}
function Request-Restart { $script:restart=$true }
function Simulate($initial,$failure,$cancel,$staticDns) {
    $script:discovered=$initial; $script:failure=$failure; $script:cancel=$cancel; $script:static=$staticDns
    $script:answers=[Collections.Queue]@('example.loc','OPS-001','192.168.1.7','192.168.1.2')
    $script:restart=$false; $script:sets=0; $script:attempts=0; $script:backup=$null; $script:pending=$null; $script:dns=''
    $script:reason=''
    try { Join-Office } catch { $script:reason=$_.Exception.Message }
}
Simulate $true '' $false ''
Assert ($restart -and !$sets -and $attempts -eq 1 -and $actualPC -eq 'OPS-001') 'healthy join without DNS edits'
Simulate $false '' $false ''
Assert ($restart -and $sets -eq 1 -and $dns -eq '192.168.1.2' -and $pending) 'bad DNS skipped and good server retained'
Simulate $true 'retry' $false ''
Assert ($restart -and $sets -eq 1 -and $attempts -eq 2) 'join DNS error retried once'
Simulate $true 'login' $false ''
Assert (!$restart -and !$sets -and $reason -eq 'Access denied') 'credentials error leaves DNS alone'
Simulate $false 'login' $false '10.0.0.1,10.0.0.2'
Assert (!$restart -and $sets -eq 2 -and $dns -eq '10.0.0.1,10.0.0.2' -and !$backup) 'restore both static servers'
Simulate $false '' $true ''
Assert (!$restart -and !$attempts -and $sets -eq 2 -and !$dns -and !$backup) 'cancel restores DHCP mode'
$blocked=$false
try { Install-Group @(2) $false } catch { $blocked=$_.Exception.Message -eq 'Invalid application scope.' }
Assert $blocked 'Telegram excluded from elevated installation'
Write-Host "$count checks passed."
$script:apps=@(Convert-Menu (Get-Content "$PSScriptRoot/Apps.txt" -Raw))
Assert ($apps.Count -gt 0) 'valid catalog'
foreach ($id in 'O365BusinessRetail','O365ProPlusRetail','ProPlus2024Volume','Standard2024Volume') {
    [xml]$xml=Get-OfficeXml $id
    $add=$xml.Configuration.Add
    Assert ($add.Product.ID -eq $id -and $add.OfficeClientEdition -eq '64' -and !$xml.Configuration.RemoveMSI -and $add.Product.Language.ID -eq 'en-us') "Office config $id"
    Assert (($add.Channel -eq 'PerpetualVL2024') -eq ($id -like '*2024Volume')) "channel $id"
}
$extra=@(Convert-Menu "machine VideoLAN.VLC`nuser Microsoft.VisualStudioCode")
Assert ($extra.Count -eq 2 -and $extra[1].User -and !$extra[0].User -and $extra[0].Winget -eq 'VideoLAN.VLC') 'WinGet scopes'
foreach ($bad in 'machine --silent','user ABC.abc;test','machine https://example.com','machine A.B /cmd','fakeapp',"Chrome`nChrome","AnyDesk`nmachine AnyDesk.AnyDesk") {
    $blocked=$false
    try { $null=Convert-Menu $bad } catch { $blocked=$true }
    Assert $blocked "reject $bad"
}
$script:apps=@(Convert-Menu "Office2024Standard`nMicrosoft365Business")
$blocked=$false
try { Confirm-Choices @(0,1) } catch { $blocked=$true }
Assert $blocked 'only one edition'
function Invoke-WebRequest { [pscustomobject]@{Content=$script:body} }
$script:body="Chrome`nTelegram"
$Mode='Auto'
Read-Menu
$MenuDigest=$script:menuHash
$Mode='Install'
Read-Menu
Assert ($apps.Count -eq 2) 'unchanged catalog accepted'
$script:body="Telegram`nChrome"
$blocked=$false
try { Read-Menu } catch { $blocked=$true }
Assert $blocked 'changed catalog blocked after elevation'
Write-Host "$count checks passed in total."
