<#
.SYNOPSIS
Eksporterer alle Microsoft Purview / Compliance RBAC-rollegrupper og medlemmer til en enkel TXT-fil.

.BESKRIVELSE
Dette skriptet:
- Kobler til Exchange Online og Microsoft Purview (Compliance)
- Henter alle RBAC-rollegrupper for Microsoft Purview-løsninger
- Oversetter interne medlems-ID-er til brukernavn / e-post der det er mulig
- Lager en TXT-fil der hver rollegruppe står på egen linje,
  og medlemmene står innrykket under

Eksempel på output:

  Audit Manager
      Admin
      Partner Care
      Admin365

Filnavnet inneholder tenant-navnet og tidspunktet for kjøringen.
#>

#------------------------------------------------------------
# 1 - Sjekk og last inn ExchangeOnlineManagement-modul
#------------------------------------------------------------
if (-not (Get-Module -ListAvailable -Name ExchangeOnlineManagement)) {
    Write-Host "Installerer ExchangeOnlineManagement..." -ForegroundColor Yellow
    Install-Module ExchangeOnlineManagement -Scope CurrentUser -Force -AllowClobber
}

Import-Module ExchangeOnlineManagement -ErrorAction Stop

#------------------------------------------------------------
# 2 - Rydd opp eventuelle gamle sesjoner
#------------------------------------------------------------
Get-PSSession | Where-Object {
    $_.ComputerName -like "*outlook*" -or $_.ComputerName -like "*compliance*"
} | ForEach-Object {
    Remove-PSSession -Id $_.Id -ErrorAction SilentlyContinue
}

#------------------------------------------------------------
# 3 - Koble til tjenester
#------------------------------------------------------------
Write-Host ""
Write-Host "Dette skriptet vil:" -ForegroundColor Cyan
Write-Host " - Hente alle Microsoft Purview RBAC-rollegrupper" -ForegroundColor Cyan
Write-Host " - Finne medlemmer i hver rollegruppe" -ForegroundColor Cyan
Write-Host " - Lage en TXT-fil med rollegruppe + innrykkede medlemmer" -ForegroundColor Cyan
Write-Host ""

Write-Host "Kobler til Exchange Online..." -ForegroundColor Cyan
Connect-ExchangeOnline -ShowBanner:$false

Write-Host "Kobler til Microsoft Purview (Compliance)..." -ForegroundColor Cyan
Connect-IPPSSession | Out-Null

# Finn tenant-navn til bruk i filnavn
$tenantDomain = (Get-AcceptedDomain | Where-Object { $_.IsInitialDomain }).DomainName
if (-not $tenantDomain) {
    $tenantDomain = (Get-OrganizationConfig).Identity
}

Write-Host ("Tenant: {0}" -f $tenantDomain) -ForegroundColor Yellow

#------------------------------------------------------------
# 4 - Hent alle rollegrupper
#------------------------------------------------------------
Write-Host "Henter rollegrupper fra Microsoft Purview..." -ForegroundColor Cyan
[array]$RoleGroups = Get-RoleGroup -ResultSize Unlimited | Sort-Object DisplayName

#------------------------------------------------------------
# 5 - Forbered TXT-fil (inkluder tenant-navn)
#------------------------------------------------------------
$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$tenantSafe = ($tenantDomain -replace '[\\/:*?\"<>|]', '_')

$outFile = ".\Purview_RoleGroups_and_Members_{0}_{1}.txt" -f $tenantSafe, $timestamp
if (Test-Path $outFile) { Remove-Item $outFile }

Write-Host ("Skriver resultat til fil: {0}" -f $outFile) -ForegroundColor Cyan
Write-Host ""

#------------------------------------------------------------
# 6 - Loop gjennom rollegrupper og skriv TXT-output
#------------------------------------------------------------
foreach ($RoleGroup in $RoleGroups) {
    $rgName = $RoleGroup.DisplayName
    Write-Host ("Behandler: {0}" -f $rgName) -ForegroundColor Green

    $Members = @()
    if ($RoleGroup.Members) {
        $Members = @($RoleGroup.Members)
    }

    Add-Content -Path $outFile -Value $rgName

    if (-not $Members -or $Members.Count -eq 0) {
        Add-Content -Path $outFile -Value "    (ingen medlemmer)"
        Add-Content -Path $outFile -Value ""
        continue
    }

    foreach ($Member in $Members) {
        $display = $null
        $guid = $null

        if ($Member -match "onmicrosoft\.com/(.+)$") {
            $guid = $Matches[1]
        } elseif ($Member -match ".+/(.+)$") {
            $guid = $Matches[1]
        }

        if ($guid) {
            $mbx = $null
            $usr = $null
            try { $mbx = Get-ExoMailbox -Identity $guid -ErrorAction SilentlyContinue } catch {}
            if (-not $mbx) {
                try { $usr = Get-User -Identity $guid -ErrorAction SilentlyContinue } catch {}
            }

            if ($mbx) {
                if ($mbx.PrimarySmtpAddress) {
                    $display = "{0} <{1}>" -f $mbx.DisplayName, $mbx.PrimarySmtpAddress
                } else {
                    $display = $mbx.DisplayName
                }
            } elseif ($usr) {
                if ($usr.PrimarySmtpAddress) {
                    $display = "{0} <{1}>" -f $usr.DisplayName, $usr.PrimarySmtpAddress
                } else {
                    $display = $usr.DisplayName
                }
            }
        }

        if (-not $display) {
            $display = $Member
        }

        Add-Content -Path $outFile -Value ("    " + $display)
    }

    Add-Content -Path $outFile -Value ""
}

#------------------------------------------------------------
# 7 - Oppsummering
#------------------------------------------------------------
Write-Host ""
Write-Host "Ferdig! Rollegrupper og medlemmer er eksportert til:" -ForegroundColor Green
Write-Host $outFile -ForegroundColor Green

#------------------------------------------------------------
# 8 - Koble fra
#------------------------------------------------------------
try { Disconnect-ExchangeOnline -Confirm:$false -ErrorAction SilentlyContinue } catch {}
try {
    Get-PSSession | Where-Object { $_.ComputerName -like "*compliance*" } |
        Remove-PSSession -ErrorAction SilentlyContinue
} catch {}

Write-Host "Alle sesjoner lukket. Scriptet er ferdig." -ForegroundColor Cyan
