<#
.SYNOPSIS
Exports all Microsoft Purview / Compliance RBAC role groups and their members to a
simple text file.

.DESCRIPTION
Connects to Exchange Online and the Microsoft Purview (Compliance) endpoint, retrieves
all RBAC role groups, resolves each member to a display name / email, flags non-user
members (groups, service principals), and writes a text file with each role group and
its members indented beneath it. The file name includes the tenant name and a timestamp.

See README.md for requirements, permissions, example output and troubleshooting.

.PARAMETER DisableWAM
Disable the WAM broker if interactive sign-in fails with a token/broker error. Must be
used from a fresh PowerShell session to take effect. See the troubleshooting section in
README.md.

.EXAMPLE
.\rolegroups.ps1

.EXAMPLE
.\rolegroups.ps1 -DisableWAM

.NOTES
Requires the ExchangeOnlineManagement module (v3.2.0+) and an account that can connect
to both Exchange Online and the Compliance endpoint.

#>

[CmdletBinding()]
param(
    # Disable the WAM broker if interactive sign-in fails with a token/broker error.
    # Must be used from a fresh PowerShell session to take effect.
    [switch]$DisableWAM
)

#------------------------------------------------------------
# 1 - Check the ExchangeOnlineManagement module
#------------------------------------------------------------
if (-not (Get-Module -ListAvailable -Name ExchangeOnlineManagement)) {
    Write-Error @"
The ExchangeOnlineManagement module is missing. Install it with:
    Install-Module ExchangeOnlineManagement -Scope CurrentUser
and run the script again.
"@
    return
}
Import-Module ExchangeOnlineManagement -ErrorAction Stop

#------------------------------------------------------------
# 2 - Connect to services
#------------------------------------------------------------
Write-Host ""
Write-Host "This script will:" -ForegroundColor Cyan
Write-Host " - Retrieve all Microsoft Purview RBAC role groups" -ForegroundColor Cyan
Write-Host " - Resolve the members of each role group" -ForegroundColor Cyan
Write-Host " - Write a text file with role group + indented members" -ForegroundColor Cyan
Write-Host ""

Write-Host "Connecting to Exchange Online..." -ForegroundColor Cyan
$connectArgs = @{}
if ($DisableWAM) { $connectArgs.DisableWAM = $true }
Connect-ExchangeOnline -ShowBanner:$false @connectArgs -ErrorAction Stop

Write-Host "Connecting to Microsoft Purview (Compliance)..." -ForegroundColor Cyan
Connect-IPPSSession @connectArgs -ErrorAction Stop | Out-Null

# Determine tenant name for the file name
$tenantDomain = (Get-AcceptedDomain | Where-Object { $_.IsInitialDomain }).DomainName
if (-not $tenantDomain) {
    $tenantDomain = (Get-OrganizationConfig).Identity
}
Write-Host ("Tenant: {0}" -f $tenantDomain) -ForegroundColor Yellow

#------------------------------------------------------------
# 3 - Retrieve all role groups
#------------------------------------------------------------
Write-Host "Retrieving role groups from Microsoft Purview..." -ForegroundColor Cyan
[array]$RoleGroups = Get-RoleGroup -ResultSize Unlimited | Sort-Object DisplayName

#------------------------------------------------------------
# 4 - Prepare the output file (includes tenant name)
#------------------------------------------------------------
$timestamp  = Get-Date -Format "yyyyMMdd_HHmmss"
$tenantSafe = ($tenantDomain -replace '[\\/:*?"<>|]', '_')
$outFile    = ".\Purview_RoleGroups_and_Members_{0}_{1}.txt" -f $tenantSafe, $timestamp

Write-Host ("Writing results to: {0}" -f $outFile) -ForegroundColor Cyan
Write-Host ""

#------------------------------------------------------------
# 5 - Loop through role groups and write the output
#------------------------------------------------------------
foreach ($RoleGroup in $RoleGroups) {
    $rgName = $RoleGroup.DisplayName
    Write-Host ("Processing: {0}" -f $rgName) -ForegroundColor Green

    Add-Content -Path $outFile -Value $rgName

    # Resolve members with the idiomatic cmdlet instead of parsing raw identities
    $Members = @()
    try {
        $Members = @(Get-RoleGroupMember -Identity $rgName -ResultSize Unlimited -ErrorAction Stop)
    }
    catch {
        Add-Content -Path $outFile -Value ("    (could not read members: {0})" -f $_.Exception.Message)
        Add-Content -Path $outFile -Value ""
        continue
    }

    if ($Members.Count -eq 0) {
        Add-Content -Path $outFile -Value "    (no members)"
        Add-Content -Path $outFile -Value ""
        continue
    }

    foreach ($Member in $Members) {
        $name  = if ($Member.DisplayName) { $Member.DisplayName } elseif ($Member.Name) { $Member.Name } else { "$Member" }
        $email = $Member.PrimarySmtpAddress
        $type  = if ($Member.RecipientTypeDetails) { $Member.RecipientTypeDetails } else { $Member.RecipientType }

        $line = if ($email) { "{0} <{1}>" -f $name, $email } else { $name }

        # Flag anything that is not a regular user mailbox (groups, service principals, etc.)
        if ($type -and $type -notin @('UserMailbox','User')) {
            $line = "{0}  [{1}]" -f $line, $type
        }

        Add-Content -Path $outFile -Value ("    " + $line)
    }

    Add-Content -Path $outFile -Value ""
}

#------------------------------------------------------------
# 6 - Summary
#------------------------------------------------------------
Write-Host ""
Write-Host "Done. Role groups and members exported to:" -ForegroundColor Green
Write-Host $outFile -ForegroundColor Green

#------------------------------------------------------------
# 7 - Disconnect
#------------------------------------------------------------
try { Disconnect-ExchangeOnline -Confirm:$false -ErrorAction SilentlyContinue } catch {}
Write-Host "Sessions closed. Script finished." -ForegroundColor Cyan
