# Office Setup V2 | Technician guide

Use on one spare x64 Windows 11 Pro or Enterprise workstation first. Requires Windows PowerShell 5.1, Active Directory Domain Services, LAN access to a writable domain controller and working time sync. Finish updates and restart first. Keep a working local administrator for recovery. Do not use on a server, Windows Home, ARM, Entra-only devices or a PC already joined to a different domain.

## Run twice
1. Extract the full ZIP to a trusted local folder or an IT-controlled USB. Keep Setup.cmd next to Office.ps1. Use Check.cmd for a read-only inventory. For online use paste the single line in Command.txt into normal 64-bit Windows PowerShell for each run. It fetches a fixed GitHub revision and checks its SHA-256 before opening it. If the line fails, use the extracted kit. No installer binaries are bundled.
2. Start Setup.cmd normally. Approve Windows elevation with a local administrator, then enter the AD DNS domain and unique PC name. Examples are example.loc and OPS-021. Enter a delegated join account such as technician@example.loc in the separate Windows credentials prompt. Never store a password in this folder. This tool only joins workgroup PCs. It does not move existing accounts, force reuse, create users or change group membership.
3. When DNS discovery fails, verify domain spelling. If multiple adapters are active, choose the office adapter by index. Enter the IP of an internal DNS server hosting/forwarding the AD zone. Blank cancels. The tool tests LDAP SRV records, sets IPv4 DNS on that adapter, then checks again. A successful join retains the new static DNS. The server must resolve Internet names too. A failed/cancelled join after a change attempts to restore the prior static list or DHCP mode. An interrupted process may require manual recovery.
4. Save work, answer Y to restart or restart manually. No startup task is installed. After reboot sign in as the actual employee and start Setup.cmd normally again. A pending record checks the last boot, joined domain and PC name. An already joined PC without a pending record goes directly to apps. Verify the displayed domain.
5. Tick the approved apps and click Install selected. Only the selected machine installs need an elevated process. Windows UAC may ask for a workstation admin account, consent or deny elevation under policy. A delegated IT account in the PC's local Administrators group is sufficient. Avoid entering Domain Admin credentials. Never share the credential with the employee. Personal apps run after the administrator stage in the original profile. Admin-only installs can be completed before employee sign-in by selecting only machine apps.
6. Confirm applications open in the employee profile. Run Check.cmd again. Check one domain sign-in, the PC object's location in AD, expected policies (gpresult /r), external resolution and the secure channel (Test-ComputerSecureChannel in elevated Windows PowerShell) before wider rollout. Domain membership alone does not prove a healthy trust relationship.

## Deployment notes
- The default AD computer location applies. If workstation policies target a particular OU, have IT pre-stage the computer correctly or move it there using AD tools. For new objects you can add an approved OUPath to the Add-Computer parameter table in a private build. Follow existing account reuse rules.
- If your GPO blocks PowerShell, batch files or elevation for employees, prepare an approved signed deployment or assign apps via managed deployment before rollout. This kit does not override Group Policy. RemoteSigned is process-only. The scripts themselves are unsigned. Run only copies from a trusted source, keep the kit read-only for employees and supervise elevation. For high-assurance use sign the script and deploy from a protected IT location. The online command uses a temporary file and should be used only on a trusted workstation.
- DNS backup and pending join details reside in HKLM\SOFTWARE\OfficePCSetup. RestoreDNS.cmd explicitly restores the last saved IPv4 DNS config after confirmation. Inspect current settings first, especially after a network change. Restoring old DNS can break AD. No changes to IP address, default gateway, IPv6 or DHCP server. Successful DNS repair uses one DNS server. For permanent redundancy distribute your internal DNS pair via DHCP option 006 or managed settings.
- Join troubleshooting: review C:\Windows\debug\NetSetup.log, time, VPN and firewall, duplicate names, delegated rights and domain connectivity. If post-boot verification fails, inspect the actual PC name and domain. Only after reviewing a failed/stale join should IT clear the Pending value to retry. Never blindly delete a computer account.
- Install results are appended to %ProgramFiles%\OfficeSetup-install.log and %LOCALAPPDATA%\OfficeSetup-install.log for personal apps. Failure messages appear in the console. Installed detection uses uninstall display names, so verify unusual or custom versions manually. A successful installer exit still needs a launch check. Re-running skips detected apps. This is an onboarding tool, not an update service.

## Sources and maintenance
| Software | Scope | Method |
|---|---|---|
| Chrome | All users | Google Enterprise x64 MSI, valid Google LLC signature required |
| RingCentral desktop | All users | Vendor x64 non-auto-update MSI, valid RingCentral, Inc. signature required. Schedule updates via IT. |
| Telegram Desktop | Current user | Version 7.5.3 x64 Inno installer, pinned SHA-256 |
| AnyDesk | All users | Microsoft WinGet source, exact AnyDesk.AnyDesk ID, silent machine install. Requires functional App Installer in the elevated environment. No unattended access/password configured. |
| Lightshot | All users | Version 5.5.0.7 Inno installer, pinned SHA-256 |

Review software licensing, screenshot sharing, data handling and remote support policy first. No apps are preselected. Never disable hash or signature checks to work around a failure. Check current vendor packages and hashes before each deployment wave. The standard downloads require Internet access. Publisher checks fail closed if the vendor changes signing identity.

## Edit the live app list without replacing the launcher

Open [Apps.txt on GitHub](https://github.com/Olimjon-Abdullayev/it-support/edit/office-setup/Office/Apps.txt) and edit the office-setup branch. Save with Commit changes. The next menu fetch uses the published file. GitHub caching can delay a change for several minutes. The bundled Apps.txt is a reference snapshot only. Internet access to raw.githubusercontent.com is required even for the USB app menu. If the list cannot be loaded, setup stops. The join stage works independently from the catalog.

- Keep one entry per line. Prefix a line with # to hide it. Reorder lines to move entries. Hiding an app never removes installed software. This does not push changes to running PCs.
- The built-ins are Chrome, RingCentral, Telegram, AnyDesk, Lightshot, Microsoft365Business, Microsoft365Enterprise, Office2024Standard and Office2024ProPlus. Hide all Office editions except your licensed one for faster deployment.
- To add WinGet apps use the following syntax. First confirm exact ID, publisher, installer scope and silent support on a test PC with winget search and winget show --id 7zip.7zip --exact --source winget.

    machine 7zip.7zip
    machine VideoLAN.VLC
    user Microsoft.VisualStudioCode

Only add IDs you trust. Newly added machine packages prompt for IT confirmation. Additional WinGet IDs use --no-upgrade and may report an already-installed package as a nonzero result. Their existing installation state is not detected in the picker. Never put passwords, license keys, private names or package links into this public catalog. Protect repository write access with MFA and review changes. The launcher checks the list is identical at selection and elevation. This is not a publisher signature or a guarantee that a newly listed package is safe. The menu accepts no shell commands, arbitrary URLs or installer switches.

## Microsoft Office
Select one matching licensed product or skip Office. V2 downloads the Office Deployment Tool from Microsoft, checks its Authenticode publisher, and uses /configure for 64-bit English installations. Microsoft 365 options use O365BusinessRetail or O365ProPlusRetail on Current. LTSC 2024 volume options use Standard2024Volume or ProPlus2024Volume on PerpetualVL2024. Confirm the product ID fits the subscription including Teams entitlement. Other SKUs and architectures need a different configuration. Activation uses your normal licensed account or organization-managed activation. There is no embedded key. Close Office apps first. A different existing Click-to-Run product blocks the install. Check legacy MSI installations manually. This script does not remove existing products or force-close apps.

## Validation
Tests.ps1 runs input, integrity and mock join checks. Run it in a separate PowerShell process. The development tests used PowerShell 7 on Linux with simulated Windows commands. Windows 5.1, AD, UAC, DNS changes, WinForms and actual unattended installer behavior require a Windows pilot.

References
- https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/add-computer?view=powershell-5.1
- https://learn.microsoft.com/en-us/powershell/module/dnsclient/set-dnsclientserveraddress
- https://learn.microsoft.com/en-us/windows/package-manager/winget/install
- https://support.ringcentral.com/download.html
- https://github.com/microsoft/winget-pkgs/tree/master/manifests/t/Telegram/TelegramDesktop
- https://github.com/microsoft/winget-pkgs/tree/master/manifests/s/Skillbrains/Lightshot
- https://github.com/microsoft/winget-pkgs/tree/master/manifests/a/AnyDesk/AnyDesk

- https://learn.microsoft.com/en-us/microsoft-365-apps/deploy/office-deployment-tool-configuration-options
- https://learn.microsoft.com/en-us/office/ltsc/2024/deploy
