# Office Setup | Windows PowerShell 5.1, x64
[CmdletBinding()]
param([ValidateSet('Auto','Join','Install','RestoreDNS','Check')][string]$Mode='Auto',
      [ValidatePattern('^[0-9,]*$')][string]$Selection='',
      [ValidatePattern('^[A-Fa-f0-9]{64}$')][string]$MenuDigest)
$ErrorActionPreference='Stop'
$stateKey='HKLM:\SOFTWARE\OfficePCSetup'
$scriptFile=$PSCommandPath
$apps=@(
    @{Name='Google Chrome'; Match='^Google Chrome$'; Url='https://dl.google.com/dl/chrome/install/googlechromestandaloneenterprise64.msi'; Publisher='Google LLC'}
    @{Name='RingCentral'; Match='^RingCentral( App)?$'; Url='https://app.ringcentral.com/download/RingCentral-x64.msi'; Publisher='RingCentral, Inc.'}
    @{Name='Telegram Desktop'; Match='^Telegram Desktop'; User=$true; Url='https://github.com/telegramdesktop/tdesktop/releases/download/v7.5.3/td-setup-win-x64-7.5.3.exe'; Hash='3DF4528EC476A548120BE47B2162107E28AD15401F7D0B758252B640A5973C6C'; Options='/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-'}
    @{Name='AnyDesk'; Match='^AnyDesk($| )'; Winget='AnyDesk.AnyDesk'}
    @{Name='Lightshot'; Match='^Lightshot'; Url='https://updater.prntscr.com/builds/setup-lightshot-5.5.0.7.exe'; Hash='928C2808421DFD487FFA697379548CBE682C0E13AEB595EB89973BA9C515B8A1'; Options='/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-'}

)
$catalogUrl='https://raw.githubusercontent.com/Olimjon-Abdullayev/it-support/office-setup/Office/Apps.txt'
$builtins=@{Chrome=$apps[0];RingCentral=$apps[1];Telegram=$apps[2];AnyDesk=$apps[3];Lightshot=$apps[4]}
foreach ($item in @(
    @{Key='Microsoft365Business';Name='Microsoft 365 Business';Product='O365BusinessRetail'}
    @{Key='Microsoft365Enterprise';Name='Microsoft 365 Enterprise';Product='O365ProPlusRetail'}
    @{Key='Office2024Standard';Name='Office LTSC 2024 Standard';Product='Standard2024Volume'}
    @{Key='Office2024ProPlus';Name='Office LTSC 2024 Pro Plus';Product='ProPlus2024Volume'}
)) {
    $item.Url='https://officecdn.microsoft.com/pr/wsus/setup.exe'
    $item.Publisher='Microsoft Corporation'
    $builtins[$item.Key]=$item
}
function Convert-Menu([string]$Text) {
    if ($Text.Length -gt 16384) { throw 'Catalog too large.' }
    $seen=@{}
    foreach ($line in ($Text -split '\r?\n')) {
        $key=$line.Trim().TrimStart([char]0xfeff).Trim()
        if (!$key -or $key.StartsWith('#')) { continue }
        if ($builtins.ContainsKey($key)) { $entry=$builtins[$key]; $id=$key }
        elseif ($key -match '^(machine|user) +([a-z0-9][a-z0-9_-]*(?:\.[a-z0-9][a-z0-9_-]*)+)$') {
            $id=$Matches[2]
            if ($id.Length -gt 100) { throw 'WinGet ID too long.' }
            $entry=@{Name=$id;Winget=$id;User=($Matches[1] -eq 'user');Extra=$true}
        } else { throw "Invalid catalog row: $key" }
        if ($entry.Winget) { $id=$entry.Winget }
        if ($seen.ContainsKey($id)) { throw "Duplicate catalog entry: $id" }
        $seen[$id]=$true
        if ($seen.Count -gt 100) { throw 'Limit of 100 apps.' }
        $entry
    }
}
function Read-Menu {
    $ProgressPreference='SilentlyContinue'
    $response=Invoke-WebRequest -UseBasicParsing -Uri $catalogUrl -TimeoutSec 25 -MaximumRedirection 0 -Headers @{'Cache-Control'='no-cache'}
    $body=$response.Content
    if ($body -is [byte[]]) { $body=[Text.Encoding]::UTF8.GetString($body) }
    $sha=[Security.Cryptography.SHA256]::Create()
    try { $script:menuHash=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($body))).Replace('-','') }
    finally { $sha.Dispose() }
    if ($Mode -eq 'Install' -and $MenuDigest -ne $script:menuHash) { throw 'The app list changed. Restart Setup and select again.' }
    $script:apps=@(Convert-Menu $body)
    if (!$script:apps.Count) { throw 'Catalog is empty. No apps available.' }
}
function Get-OfficeProducts {
    $reg=Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' -ErrorAction SilentlyContinue
    if ($reg.ProductReleaseIds) { $reg.ProductReleaseIds -split '[,;\s]+' | Where-Object { $_ } }
}
function Get-OfficeXml($Product) {
    if ($Product -notin @('O365BusinessRetail','O365ProPlusRetail','Standard2024Volume','ProPlus2024Volume')) { throw 'Unsupported Office edition.' }
    $channel=if ($Product -like '*2024Volume') { 'PerpetualVL2024' } else { 'Current' }
    return @"
<Configuration>
  <Add OfficeClientEdition="64" Channel="$channel">
    <Product ID="$Product"><Language ID="en-us" /></Product>
  </Add>
  <Display Level="None" AcceptEULA="TRUE" />
  <Updates Enabled="TRUE" />
  <Property Name="FORCEAPPSHUTDOWN" Value="FALSE" />
</Configuration>
"@
}
function Confirm-Choices([int[]]$Ids) {
    $products=0
    foreach ($i in $Ids) {
        if ($i -lt 0 -or $i -ge $apps.Count) { throw 'Invalid selection.' }
        if ($apps[$i].Product) { $products++ }
    }
    if ($products -gt 1) { throw 'Choose only one Office edition licensed for this computer.' }
}
function Test-Admin {
    $id=[Security.Principal.WindowsIdentity]::GetCurrent()
    return ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Test-DomainName([string]$Value) {
    return ($Value.Length -le 253 -and $Value -match '^(?=.+\.)[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+$' -and $Value -match '[a-z]')
}
function Test-PCName([string]$Value) {
    return ($Value -match '^[a-z0-9](?:[a-z0-9-]{0,13}[a-z0-9])?$' -and $Value -match '[a-z]')
}
function Test-Address([string]$Value) {
    $parsed=$null
    return ($Value -match '^(?:0|[1-9]\d{0,2})(?:\.(?:0|[1-9]\d{0,2})){3}$' -and [ipaddress]::TryParse($Value,[ref]$parsed) -and $parsed.GetAddressBytes()[0] -in (1..126+128..223))
}
function Test-Discovery([string]$Domain,[string]$Server) {
    $params=@{Name="_ldap._tcp.dc._msdcs.$Domain.";Type='SRV';DnsOnly=$true;ErrorAction='Stop'}
    if ($Server) { $params.Server=$Server }
    try {
        $records=@(Resolve-DnsName @params | Where-Object { $_.NameTarget -and $_.Port -eq 389 })
        if (!$records.Count) { throw "No LDAP SRV records for $Domain." }
        Write-Host "AD DNS found $($records[0].NameTarget)" -ForegroundColor Green
        return $true
    } catch { Write-Warning $_.Exception.Message; return $false }
}
function Get-DnsBackup {
    return (Get-ItemProperty -LiteralPath $stateKey -Name DnsBackup -ErrorAction SilentlyContinue).DnsBackup
}
function Set-IPv4Dns($Index,$Servers) {
    $client=Get-DnsClientServerAddress -InterfaceIndex $Index -AddressFamily IPv4
    if (!$client) { throw 'No IPv4 DNS client for this interface.' }
    if ($Servers) { $client | Set-DnsClientServerAddress -ServerAddresses $Servers }
    else { $client | Set-DnsClientServerAddress -ResetServerAddresses }
    Clear-DnsClientCache
}
function Restore-PreviousDns {
    $raw=Get-DnsBackup
    if (!$raw) { throw 'No saved DNS settings.' }
    $old=$raw | ConvertFrom-Json
    $adapter=Get-NetAdapter | Where-Object { ([guid]$_.InterfaceGuid).ToString('B') -eq $old.Guid }
    if (!$adapter) { throw 'Original network adapter missing. DNS backup preserved.' }
    Set-IPv4Dns $adapter.ifIndex $old.Servers
    Remove-ItemProperty -LiteralPath $stateKey -Name DnsBackup
    Write-Host "Restored IPv4 DNS on $($adapter.Name)."
}
function Repair-Discovery([string]$Domain) {
    if (Get-DnsBackup) { throw 'A DNS backup exists. Review it or run RestoreDNS before another change.' }
    $cards=@(Get-NetAdapter | Where-Object Status -eq Up | Where-Object {
        Get-NetIPAddress -InterfaceIndex $_.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue
    })
    if (!$cards.Count) { throw 'Connect to the office network first.' }
    foreach ($nic in $cards) {
        $dns=(Get-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4).ServerAddresses
        Write-Host "[$($nic.ifIndex)] $($nic.Name)  DNS $($dns -join ', ')"
    }
    $card=$cards[0]
    if ($cards.Count -gt 1) {
        $choice=Read-Host 'Office adapter index'
        $card=$cards | Where-Object { "$($_.ifIndex)" -eq $choice }
        if (!$card) { throw 'Invalid interface index.' }
    }
    do {
        $ip=(Read-Host "AD DNS server IPv4 for $($card.Name) (blank cancels)").Trim()
        if (!$ip) { throw 'DNS change cancelled.' }
        if (!(Test-Address $ip)) { Write-Warning 'Enter a valid IPv4 address.'; continue }
        if (Test-Discovery $Domain $ip) { break }
        Write-Warning 'That server did not return domain controller records. Check the domain and VPN/LAN.'
    } while ($true)
    $guid=([guid]$card.InterfaceGuid).ToString('B')
    $reg="HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$guid"
    $static=(Get-ItemProperty -LiteralPath $reg).NameServer
    $servers=@()
    if ($static) { $servers=@($static -split '[,;\s]+' | Where-Object { $_ }) }
    $backup=@{Guid=$guid; Servers=$servers; New=$ip} | ConvertTo-Json -Compress
    if (!(Test-Path $stateKey)) { New-Item $stateKey | Out-Null }
    New-ItemProperty -Path $stateKey -Name DnsBackup -Value $backup -PropertyType String | Out-Null
    try {
        Set-IPv4Dns $card.ifIndex @($ip)
        if (!(Test-Discovery $Domain)) { throw 'Domain discovery still failed after the DNS update.' }
        Write-Host "Using $ip on $($card.Name)."
    } catch { Restore-PreviousDns; throw }
}
function Request-Restart {
    Write-Host 'Restart required. Save your work, then run Office Setup again after reboot.' -ForegroundColor Yellow
    if ((Read-Host 'Restart now? [y/N]') -eq 'y') { Restart-Computer }
}
function Join-Office {
    do { $domain=(Read-Host 'AD domain (e.g. example.local)').Trim().ToLowerInvariant() } until (Test-DomainName $domain)
    do { $pc=(Read-Host 'PC name (1-15 letters, digits or hyphens, e.g. OPS-023)').Trim().ToUpperInvariant() } until (Test-PCName $pc)
    $changed=$false
    $joined=$false
    try {
        if (!(Test-Discovery $domain)) {
            Write-Warning 'Domain discovery failed. Verify spelling and the office network.'
            Repair-Discovery $domain
            $changed=$true
        }
        while ($true) {
            $cred=Get-Credential -Message "Account authorized to join $pc to $domain (user@$domain)"
            if (!$cred) { throw 'Join cancelled.' }
            $p=@{DomainName=$domain; Credential=$cred; PassThru=$true; ErrorAction='Stop'; Force=$true}
            if ($pc -ne $env:COMPUTERNAME) { $p.NewName=$pc }
            try {
                $result=Add-Computer @p
                if (!$result.HasSucceeded) { throw 'Windows did not confirm the join.' }
                $joined=$true
                break
            } catch {
                Write-Warning $_.Exception.Message
                if ($changed -or ((Test-Discovery $domain) -and $_.Exception.Message -notmatch 'DNS|domain.*(contacted|exist)|1355|0x54b')) { throw }
                Repair-Discovery $domain
                $changed=$true
            } finally { $p=$null; $cred=$null }
        }
    } finally { if ($changed -and !$joined) { Restore-PreviousDns } }
    Write-Host "Windows accepted the join for $pc in $domain." -ForegroundColor Green
    if (!(Test-Path $stateKey)) { New-Item $stateKey | Out-Null }
    $pending=@{Boot=$script:boot; Domain=$domain; PC=$pc} | ConvertTo-Json -Compress
    New-ItemProperty -Path $stateKey -Name Pending -Value $pending -PropertyType String -Force | Out-Null
    Request-Restart
}
function Test-Installed($App) {
    if ($App.Product) { return (@(Get-OfficeProducts) -contains $App.Product) }
    if (!$App.Match) { return $false }
    $roots=@('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*')
    if ($App.User) { $roots=@('HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*') }
    $found=Get-ItemProperty -Path $roots -Name DisplayName -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -match $App.Match } | Select-Object -First 1
    return [bool]$found
}
function Select-Apps {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [Windows.Forms.Application]::EnableVisualStyles()
    $form=New-Object Windows.Forms.Form
    $form.Text="Office Setup  |  $env:COMPUTERNAME"
    $form.StartPosition='CenterScreen'
    $form.ClientSize=New-Object Drawing.Size(640,548)
    $form.FormBorderStyle='FixedDialog'
    $form.MaximizeBox=$false
    $form.Font=New-Object Drawing.Font('Segoe UI',10)
    $form.BackColor=[Drawing.Color]::White
    $heading=New-Object Windows.Forms.Label
    $heading.SetBounds(22,18,590,36)
    $heading.Font=New-Object Drawing.Font('Segoe UI Semibold',16)
    $heading.Text='Choose your applications'
    $sub=New-Object Windows.Forms.Label
    $sub.SetBounds(24,60,590,46)
    $sub.Text="Signed in as $env:USERDOMAIN\$env:USERNAME. Personal apps install only for this account. Installed apps are skipped."
    $list=New-Object Windows.Forms.CheckedListBox
    $list.SetBounds(24,112,592,288)
    $list.CheckOnClick=$true
    $list.HorizontalScrollbar=$true
    $list.Font=New-Object Drawing.Font('Segoe UI',12)
    $list.BorderStyle='FixedSingle'
    foreach ($app in $apps) {
        $scope=if ($app.User) {'this user'} else {'all users'}
        if (Test-Installed $app) { $scope+=' / installed' }
        [void]$list.Items.Add("$($app.Name)    ($scope)",$false)
    }
    $notice=New-Object Windows.Forms.Label
    $notice.SetBounds(24,412,592,64)
    $notice.Text='Choose ONE licensed Office edition (English, 64-bit) or skip Office. Approve remote support before selecting AnyDesk. Install accepts the selected license terms.'
    $ok=New-Object Windows.Forms.Button
    $ok.SetBounds(462,488,154,40)
    $ok.Text='Install selected'
    $ok.BackColor=[Drawing.Color]::FromArgb(20,83,158)
    $ok.ForeColor=[Drawing.Color]::White
    $ok.FlatStyle='Flat'
    $ok.DialogResult='OK'
    $cancel=New-Object Windows.Forms.Button
    $cancel.SetBounds(340,488,108,40)
    $cancel.Text='Cancel'
    $cancel.DialogResult='Cancel'
    $form.CancelButton=$cancel
    $form.Controls.AddRange(@($heading,$sub,$list,$notice,$ok,$cancel))
    try {
        while ($form.ShowDialog() -eq 'OK') {
            $ids=@(foreach ($i in $list.CheckedIndices) { [int]$i })
            try { Confirm-Choices $ids; return $ids }
            catch { [void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Office Setup'); $form.DialogResult='None' }
        }
    }
    finally { $form.Dispose() }
}
function Confirm-Installer($App,$Path) {
    if ($App.Hash) {
        if ($App.Hash -notmatch '^[a-f0-9]{64}$' -or (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $App.Hash) { throw 'SHA-256 mismatch. Installer blocked.' }
    } elseif (!$App.Publisher) { throw 'Missing installer integrity check.' }
    if ($App.Publisher) {
        $sig=Get-AuthenticodeSignature -LiteralPath $Path
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.GetNameInfo([System.Security.Cryptography.X509Certificates.X509NameType]::SimpleName,$false) -ne $App.Publisher) { throw "Expected a valid signature from $($App.Publisher). Installer blocked." }
    }
}
function Install-One($App) {
    if ($App.Winget) {
        $pkg=Get-AppxPackage -Name Microsoft.DesktopAppInstaller | Sort-Object Version -Descending | Select-Object -First 1
        if (!$pkg -and (Test-Admin)) { $pkg=Get-AppxPackage -AllUsers -Name Microsoft.DesktopAppInstaller | Sort-Object Version -Descending | Select-Object -First 1 }
        if (!$pkg -or $pkg.PackageFamilyName -ne 'Microsoft.DesktopAppInstaller_8wekyb3d8bbwe') { throw 'Install/update Microsoft App Installer (WinGet) and retry.' }
        $exe=Join-Path $pkg.InstallLocation 'winget.exe'
        $scope=if ($App.User) { 'user' } else { 'machine' }
        & $exe install --id $App.Winget --exact --source winget --scope $scope --silent --disable-interactivity --no-upgrade --accept-source-agreements --accept-package-agreements | Out-Host
        $rc=$LASTEXITCODE
        if ($rc -ne 0 -and !(Test-Installed $App)) { throw "WinGet exit $rc. Check App Installer, vendor access and package availability." }
        return 'Installed'
    }
    if ($App.Product) {
        $existing=@(Get-OfficeProducts)
        if ($existing.Count) { throw "Found Click-to-Run products: $($existing -join ', '). Review existing Office before installing a different edition." }
    }
    $uri=[uri]$App.Url
    $ext=[IO.Path]::GetExtension($uri.AbsolutePath)
    if ($uri.Scheme -ne 'https' -or $ext -notin '.msi','.exe') { throw 'Expected an HTTPS MSI or EXE URL.' }
    $root=if ($App.User) { [IO.Path]::GetTempPath() } else { [Environment]::GetFolderPath('ProgramFiles') }
    $dir=Join-Path $root ('OfficeSetup-'+[guid]::NewGuid().ToString('N'))
    $file=Join-Path $dir "setup$ext"
    [void](New-Item -ItemType Directory -Path $dir)
    try {
        $ProgressPreference='SilentlyContinue'
        Invoke-WebRequest -UseBasicParsing -Uri $uri -OutFile $file -TimeoutSec 900
        Confirm-Installer $App $file
        if ($App.Product) {
            $xml=Join-Path $dir 'Office.xml'
            Set-Content -LiteralPath $xml -Encoding UTF8 -Value (Get-OfficeXml $App.Product)
            $bin=$file
            $options='/configure "'+$xml+'"'
        } elseif ($ext -eq '.msi') {
            $bin=Join-Path ([Environment]::SystemDirectory) 'msiexec.exe'
            $options='/i "'+$file+'" /qn /norestart '+$App.Options
        } else {
            if (!$App.Options) { throw 'Missing silent install switches.' }
            $bin=$file
            $options=$App.Options
        }
        $proc=Start-Process -FilePath $bin -ArgumentList $options -WorkingDirectory $dir -PassThru
        $proc.WaitForExit()
        if ($App.Product -and $proc.ExitCode -eq 0 -and !(Test-Installed $App)) {
            throw 'Office setup exited but the selected product was not detected. Check Office setup logs.'
        }
        switch ($proc.ExitCode) {
            0 { return 'Installed' }
            3010 { return 'Installed - restart needed' }
            1641 { return 'Restart initiated by installer' }
            default { throw "Installer returned $($proc.ExitCode)." }
        }
    } finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
}
function Install-Group([int[]]$Ids,[bool]$Personal) {
    Confirm-Choices $Ids
    $extras=@(foreach ($i in $Ids) { if ($apps[$i].Extra) { $apps[$i].Winget } })
    if ($extras.Count -and !$Personal) {
        Write-Host "Additional WinGet packages: $($extras -join ', ')" -ForegroundColor Yellow
        if ((Read-Host 'IT approval for these machine packages? [y/N]') -ne 'y') { throw 'Extra package installation cancelled.' }
    }
    $failed=0
    foreach ($i in $Ids) {
        if ($i -lt 0 -or $i -ge $apps.Count -or [bool]$apps[$i].User -ne $Personal) { throw 'Invalid application scope.' }
        $app=$apps[$i]
        Write-Host "`n$($app.Name)" -ForegroundColor Cyan
        try {
            if (Test-Installed $app) { $status='Already installed' }
            else { $status=Install-One $app }
            Write-Host $status -ForegroundColor Green
        } catch { $failed++; $status="Failed - $($_.Exception.Message)"; Write-Warning $status }
        $base=if ($Personal) { [Environment]::GetFolderPath('LocalApplicationData') } else { [Environment]::GetFolderPath('ProgramFiles') }
        $log=Join-Path $base 'OfficeSetup-install.log'
        try { Add-Content -LiteralPath $log -Value "$(Get-Date -Format s)  $($app.Name)  $status" -Encoding UTF8 }
        catch { Write-Warning "Could not write $log" }
    }
    if ($failed) { throw "$failed package(s) failed. Check the messages above." }
}
function Start-AdminStage([string]$Stage,[int[]]$Ids) {
    if ($Stage -notin 'Join','Install','RestoreDNS') { throw 'Invalid stage.' }
    if (!$scriptFile) { throw 'Save Office.ps1 as a file first.' }
    $line='-NoProfile -ExecutionPolicy RemoteSigned -File "'+$scriptFile+'" -Mode '+$Stage
    if ($Ids.Count) { $line+=' -Selection '+($Ids -join ',')+' -MenuDigest '+$script:menuHash }
    Write-Host 'Windows will ask for a workstation administrator. Check the account and prompt.'
    $child=Start-Process -FilePath "$PSHOME\powershell.exe" -Verb RunAs -ArgumentList $line -Wait -PassThru
    if ($child.ExitCode -ne 0) { throw 'Administrator stage failed or was cancelled.' }
}
function Start-Office {
    if ($PSVersionTable.PSEdition -ne 'Desktop' -or ![Environment]::Is64BitProcess -or $env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { throw 'Use 64-bit Windows PowerShell 5.1 on an Intel/AMD PC.' }
    [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $sys=Get-CimInstance Win32_ComputerSystem
    $os=Get-CimInstance Win32_OperatingSystem
    $script:boot=$os.LastBootUpTime.ToUniversalTime().Ticks.ToString()
    if ($os.ProductType -ne 1) { throw 'Workstations only. Do not run this on a server.' }
    $admin=Test-Admin
    Write-Host "Office Setup  |  $($sys.Name)  |  $($sys.Domain)  |  $($os.Caption)" -ForegroundColor Cyan
    if ($Mode -eq 'Check') {
        Get-DnsClientServerAddress -AddressFamily IPv4 | Format-Table InterfaceAlias,InterfaceIndex,ServerAddresses
        Write-Host "Domain joined: $($sys.PartOfDomain)   Elevated: $admin"
        if ($sys.PartOfDomain) { [void](Test-Discovery $sys.Domain) }
        Write-Host "WinGet registered: $([bool](Get-AppxPackage Microsoft.DesktopAppInstaller))"
        Read-Menu
        foreach ($a in $apps) { Write-Host "$($a.Name) detected: $(Test-Installed $a)" }
        return
    }
    if ($Mode -eq 'RestoreDNS') {
        if (!$admin) { Start-AdminStage RestoreDNS; return }
        if ((Read-Host 'Restoring old DNS may disconnect AD. Type RESTORE to continue') -ceq 'RESTORE') { Restore-PreviousDns }
        return
    }
    $raw=(Get-ItemProperty -LiteralPath $stateKey -Name Pending -ErrorAction SilentlyContinue).Pending
    if ($raw) {
        $pending=$raw | ConvertFrom-Json
        if ($pending.Boot -eq $script:boot) { Request-Restart; return }
        if (!$sys.PartOfDomain -or $sys.Domain -ne $pending.Domain -or $sys.Name -ne $pending.PC) { throw "Expected $($pending.PC) in $($pending.Domain). Inspect C:\Windows\debug\NetSetup.log before continuing." }
        if ($admin) { Remove-ItemProperty -LiteralPath $stateKey -Name Pending -ErrorAction SilentlyContinue }
    }
    if (!$sys.PartOfDomain) {
        if ($Mode -eq 'Install') { throw 'Join the domain first.' }
        if ((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').EditionID -match '^Core|^Starter|^CloudEdition') { throw 'A domain-capable Windows edition such as Pro or Enterprise is required.' }
        if (!$admin) { Start-AdminStage Join; return }
        Join-Office
        return
    }
    if ($Mode -eq 'Join') { throw 'This PC already belongs to a domain.' }
    Read-Menu
    if ($Mode -eq 'Install') {
        if (!$admin -or !$Selection) { throw 'An elevated selection is required.' }
        $chosen=[int[]]($Selection -split ',')
        Confirm-Choices $chosen
        Install-Group $chosen $false
        return
    }
    if (!$raw) { Write-Host "Already joined to $($sys.Domain). Check this is the intended domain." }
    if ($admin) { Write-Warning 'For Telegram, open this normally as the employee.' }
    $selected=@(Select-Apps)
    if (!$selected.Count) { Write-Host 'No changes selected.'; return }
    $machine=@($selected | Where-Object { !$apps[$_].User })
    $user=@($selected | Where-Object { $apps[$_].User })
    $bad=$false
    if ($machine.Count) {
        try {
            if ($admin) { Install-Group $machine $false }
            else { Start-AdminStage Install $machine }
        } catch { $bad=$true; Write-Warning $_.Exception.Message }
    }
    if ($user.Count) {
        if ($admin) { throw 'For personal apps, start Office Setup normally as the employee. Machine selections were processed.' }
        Install-Group $user $true
    }
    if ($bad) { throw 'One or more machine apps need attention.' }
    Write-Host 'Selected applications processed.' -ForegroundColor Green
}
if ($MyInvocation.InvocationName -ne '.') {
    try { Start-Office }
    catch {
        Write-Host $_.Exception.Message -ForegroundColor Red
        if ($Mode -in 'Join','Install','RestoreDNS') { [void](Read-Host 'Press Enter to close') }
        exit 1
    }
    if ($Mode -in 'Join','Install','RestoreDNS') { [void](Read-Host 'Press Enter to close') }
}
