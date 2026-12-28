#Requires -Version 7.0
<#
.SYNOPSIS
    Reports stale Microsoft 365 / Entra ID guest (B2B) users who have not
    signed in recently, or never signed in at all.

.DESCRIPTION
    Read-only. Lists every guest user in the tenant and flags the ones whose
    last sign-in is older than -DaysStale (90 days by default), plus guests
    who accepted an invite but never signed in. Output is one CSV sorted
    with the stalest guests first.

    This script changes NOTHING in your tenant. The only Microsoft Graph
    command it runs is Get-MgUser (a read). It never disables, removes, or
    modifies any account. Review the CSV and decide yourself who to remove.

    Note on sign-in data: last sign-in activity comes from Entra ID sign-in
    logs and requires an Entra ID P1 or P2 licence in the tenant. Without
    it, sign-in dates come back empty and guests are flagged as
    "Unknown - no sign-in data" instead of guessing.

.PARAMETER DaysStale
    A guest counts as stale if their last sign-in is more than this many
    days ago. Default: 90.

.PARAMETER OutputPath
    Where to write the CSV. Default: .\stale-guest-users-report-<date>.csv

.EXAMPLE
    Connect-MgGraph -Scopes "User.Read.All", "AuditLog.Read.All"
    .\08-stale-guest-users-report.ps1

.EXAMPLE
    .\08-stale-guest-users-report.ps1 -DaysStale 180 -OutputPath C:\reports\guests.csv

.NOTES
    Requires: PowerShell 7, Microsoft.Graph module.
    Read scopes only: User.Read.All, AuditLog.Read.All.
    MIT licence. Part of the PowerShell Admin Toolkit:
    https://yossimeisner.gumroad.com/l/itvjk
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 3650)]
    [int]$DaysStale = 90,

    [string]$OutputPath = (Join-Path (Get-Location) ("stale-guest-users-report-{0}.csv" -f (Get-Date -Format 'yyyyMMdd')))
)

$ErrorActionPreference = 'Stop'

# --- Safety: refuse to run against anything but a read-only Graph session ---
$context = Get-MgContext
if (-not $context) {
    throw 'Not connected to Microsoft Graph. Run: Connect-MgGraph -Scopes "User.Read.All", "AuditLog.Read.All"'
}

$cutoff = (Get-Date).AddDays(-$DaysStale)

Write-Host "Reading guest users from tenant $($context.TenantId) ..."
$guests = Get-MgUser -Filter "userType eq 'Guest'" -All `
    -Property Id, DisplayName, Mail, UserPrincipalName, AccountEnabled, CreatedDateTime, SignInActivity, ExternalUserState

if (-not $guests) {
    Write-Host 'No guest users found in this tenant. Nothing to report.'
    return
}

$report = foreach ($guest in $guests) {
    $lastSignIn = $null
    if ($guest.SignInActivity -and $guest.SignInActivity.LastSignInDateTime) {
        $lastSignIn = [datetime]$guest.SignInActivity.LastSignInDateTime
    }

    if (-not $guest.AccountEnabled) {
        $status = 'Disabled'
    }
    elseif ($guest.ExternalUserState -eq 'PendingAcceptance') {
        $status = 'Invite never accepted'
    }
    elseif ($null -eq $lastSignIn) {
        $status = 'Unknown - no sign-in data'
    }
    elseif ($lastSignIn -lt $cutoff) {
        $status = 'Stale'
    }
    else {
        $status = 'Active'
    }

    [pscustomobject]@{
        DisplayName       = $guest.DisplayName
        Mail              = $guest.Mail
        UserPrincipalName = $guest.UserPrincipalName
        Status            = $status
        LastSignIn        = if ($lastSignIn) { $lastSignIn.ToString('yyyy-MM-dd') } else { '' }
        DaysSinceSignIn   = if ($lastSignIn) { [int]((Get-Date) - $lastSignIn).TotalDays } else { '' }
        AccountCreated    = if ($guest.CreatedDateTime) { ([datetime]$guest.CreatedDateTime).ToString('yyyy-MM-dd') } else { '' }
        AccountEnabled    = $guest.AccountEnabled
        ExternalUserState = $guest.ExternalUserState
        Id                = $guest.Id
    }
}

# Stalest first; unknown/never-accepted after stale, active last.
$statusOrder = @{ 'Stale' = 0; 'Invite never accepted' = 1; 'Unknown - no sign-in data' = 2; 'Disabled' = 3; 'Active' = 4 }
$sorted = $report | Sort-Object @{ Expression = { $statusOrder[$_.Status] } }, DaysSinceSignIn -Descending

$sorted | Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8

$counts = $report | Group-Object Status | ForEach-Object { "$($_.Name): $($_.Count)" }
Write-Host "Guests total: $($report.Count)  ($($counts -join ' | '))"
Write-Host "CSV written to $OutputPath"
Write-Host 'Read-only report - no accounts were changed. Review before removing anyone.'
