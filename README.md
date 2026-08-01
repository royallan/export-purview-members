# rolegroups

Export all **Microsoft Purview / Compliance RBAC role groups** and their members to a
simple text file. Useful for periodic access reviews and for capturing who holds
privileged compliance access in a tenant.

## What it does

- Connects to Exchange Online and the Microsoft Purview (Compliance) endpoint
- Retrieves all RBAC role groups for Microsoft Purview solutions
- Resolves each member to a display name and email using `Get-RoleGroupMember`
- Flags members that are not regular users (groups, service principals) with a type tag
- Writes a text file with each role group and its members indented beneath it

The file name includes the tenant name and a run timestamp.

## Example output

```
Audit Manager
    Admin <admin@contoso.com>
    Partner Care <care@contoso.com>  [MailUniversalSecurityGroup]
    Admin365 <admin365@contoso.com>

Organization Management
    Firstname Lastname <user@contoso.com>
    svc-purview <svc-purview@contoso.com>  [ServicePrincipal]
```

The type tag in brackets is worth attention: a mail-enabled security group means access
is granted transitively through its members, and a service principal means an
application identity holds the role. Both are easy to overlook in the portal.

## Requirements

- The **ExchangeOnlineManagement** module, version 3.2.0 or later (REST-based
  connections):
  ```powershell
  Install-Module ExchangeOnlineManagement -Scope CurrentUser
  ```
- An account that can connect to **both** Exchange Online and the Compliance endpoint,
  for example a tenant administrator or a holder of the Compliance
  **Organization Management** role. Read-only role management roles are enough to
  enumerate.

## Usage

```powershell
.\rolegroups.ps1
```

If interactive sign-in fails with a token or broker error, run from a fresh PowerShell
window with:

```powershell
.\rolegroups.ps1 -DisableWAM
```

## Parameters

| Parameter | Description |
|-----------|-------------|
| `-DisableWAM` | Disables the WAM broker if sign-in fails with a token/broker error. Must be used from a fresh session to take effect. |

## Why Exchange Online + Security & Compliance PowerShell (not Graph)

Purview role groups are workload-specific RBAC. They are not synced to Entra ID and are
not exposed through Microsoft Graph, so there is no clean Graph equivalent. The cmdlets
live in the Security & Compliance module, which is a sub-module of the Exchange Online
management module. That is why the script runs `Connect-ExchangeOnline` first and then
`Connect-IPPSSession`: the role group data comes from the Compliance endpoint, while
name resolution uses the Exchange directory.

## Troubleshooting

**"Error Acquiring Token" / RuntimeBroker / "window handle must be configured"**

This is the known WAM (Web Account Manager) broker issue introduced in the module around
version 3.7.0. It commonly appears in embedded terminals (for example the VS Code
terminal) or PowerShell ISE.

1. Open a **fresh** PowerShell window (the auth context is set on the first connect, so
   switching mid-session has no effect).
2. Run `.\rolegroups.ps1 -DisableWAM`.
3. If it persists, update the module: `Update-Module ExchangeOnlineManagement`.
4. As a last resort, some environments have had to pin an older version such as 3.6.0.

## Disclaimer

Provided as-is, without warranty. You are responsible for complying with applicable law
and your organization's authorization requirements when exporting access data.

## License

Released under the MIT License. Free to use, modify and distribute.
