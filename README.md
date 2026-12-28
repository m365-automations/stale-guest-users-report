# Stale guest users report — one read-only PowerShell script

Guest (B2B) accounts pile up quietly: a vendor from a 2023 project, a contractor who finished in March, invites nobody ever accepted. Each one is a door into your tenant. This script lists every guest in Microsoft 365 / Entra ID and flags who is stale, who never accepted, and who is actually active. One script, one CSV.

**It changes nothing.** The only Microsoft Graph command is `Get-MgUser` — a read. No `Set-`, `Update-`, `Remove-`, or `Disable-` commands anywhere. The only thing it creates is a CSV on your own computer. No secrets, no remote code. You review the list and decide who goes.

## What it reports

One CSV (`stale-guest-users-report-<date>.csv`), stalest guests first:

- **Stale** — last sign-in more than 90 days ago (`-DaysStale` to change the window).
- **Invite never accepted** — invited, never showed up. Safe cleanup candidates.
- **Unknown - no sign-in data** — sign-in activity is empty (see the licence note below). Check these by hand; the script never guesses.
- **Disabled** and **Active** — for completeness, so the CSV is the full guest picture.

Columns include display name, email, last sign-in date, days since sign-in, account creation date, and account state.

## One thing to know first

Last sign-in dates come from Entra ID sign-in logs, which need an **Entra ID P1 or P2** licence in the tenant. Without one, sign-in dates come back empty and guests land in "Unknown" instead of "Stale" — that is the honest answer, not a bug. The invite-pending and disabled flags work either way.

## Requirements

- PowerShell 7 (Windows 10/11 or Windows Server). Windows PowerShell 5.1 will not run it — the `#Requires -Version 7.0` line stops it with a clear error.
- The **Microsoft.Graph** module.
- A Microsoft 365 admin account. Read scopes only: `User.Read.All`, `AuditLog.Read.All`.

## Quick start

```powershell
# 1. Install the Graph module (once)
Install-Module Microsoft.Graph -Scope CurrentUser -Force

# 2. Connect with two read scopes
Connect-MgGraph -Scopes "User.Read.All", "AuditLog.Read.All"

# 3. Run it — stale = no sign-in in 90 days
.\08-stale-guest-users-report.ps1

# Or use a 180-day window
.\08-stale-guest-users-report.ps1 -DaysStale 180

# Or pick where the CSV lands
.\08-stale-guest-users-report.ps1 -OutputPath C:\reports\guests.csv
```

## Reading the CSV

```powershell
$report = Import-Csv .\stale-guest-users-report-20261227.csv
$report | Where-Object { $_.Status -eq 'Stale' } | Select-Object DisplayName, Mail, DaysSinceSignIn
```

Send the stale list to whoever owns each guest relationship before removing anyone — a guest who signs in twice a year for audit season looks identical to one who is gone for good.

## Part of a bigger toolkit

This is one of 10 scripts in the [PowerShell Admin Toolkit](https://yossimeisner.gumroad.com/l/itvjk) — user onboarding and offboarding, licence audits, group and mailbox reports, password expiry, Teams exports, bulk updates, and more. The toolkit is $79 on Gumroad; this script is free here under the MIT licence.

More free scripts: [m365-automations on GitHub](https://github.com/m365-automations)
