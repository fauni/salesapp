<#
.SYNOPSIS
    Bulk-creates SalesApp users from a CSV through the API (POST /api/users).

.DESCRIPTION
    Logs in as an Administrator, reads the CSV and creates one user per row,
    with the same validations and password hashing as the app. Rows that fail
    (duplicate username, unknown SAP account...) are reported and skipped; the
    rest continue. Existing users are never modified.

    CSV (semicolon-separated, as Excel saves it with a Spanish locale):
        username;password;role;salesEmployeeCode;sapAccount;isActive
    - role: Salesperson | Supervisor | Administrator (aliases: Admin, Vendedor)
    - salesEmployeeCode: SAP SlpCode; empty = sees all customers
    - sapAccount: name of an active "Usuarios SAP" entry; empty = technical account
    - isActive: true/false (empty = true)
    Empty rows and extra empty columns are ignored.

.EXAMPLE
    .\import-users.ps1 -ApiUrl http://177.222.46.162:9090 -CsvPath .\usuarios.csv -DryRun
    .\import-users.ps1 -ApiUrl http://177.222.46.162:9090 -CsvPath .\usuarios.csv
#>
param(
    [Parameter(Mandatory = $true)] [string] $ApiUrl,
    [Parameter(Mandatory = $true)] [string] $CsvPath,
    [string] $AdminUser = 'admin',
    [string] $Delimiter = ';',
    # Validates every row (roles, SAP accounts) without creating anything.
    [switch] $DryRun
)

$ErrorActionPreference = 'Stop'
$ApiUrl = $ApiUrl.TrimEnd('/')

# Local dev API uses a self-signed HTTPS certificate (Windows PowerShell 5.1).
if ($ApiUrl -like 'https://localhost*') {
    Add-Type @"
using System.Net; using System.Security.Cryptography.X509Certificates;
public class TrustAllCerts : ICertificatePolicy {
    public bool CheckValidationResult(ServicePoint s, X509Certificate c, WebRequest r, int p) { return true; }
}
"@
    [System.Net.ServicePointManager]::CertificatePolicy = New-Object TrustAllCerts
}
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12

# Fixed role catalog (seeded server-side).
$roleIds = @{
    'salesperson' = 1; 'vendedor' = 1
    'supervisor' = 2
    'administrator' = 3; 'admin' = 3; 'administrador' = 3
}

function Get-ApiError($err) {
    $body = $err.ErrorDetails.Message
    if ($body) {
        try { return ($body | ConvertFrom-Json).message } catch { return $body }
    }
    return $err.Exception.Message
}

function Get-Value($row, $name) {
    $v = $row.$name
    if ($null -eq $v) { return '' }
    return $v.ToString().Trim()
}

if (-not (Test-Path $CsvPath)) { throw "CSV not found: $CsvPath" }
$rows = Import-Csv -Path $CsvPath -Delimiter $Delimiter -Encoding UTF8 |
    Where-Object { (Get-Value $_ 'username') -ne '' }
if (-not $rows) { throw 'The CSV has no rows with a username.' }
Write-Host "Rows to process: $(@($rows).Count)" -ForegroundColor Cyan

# --- Login as Administrator ---
$securePwd = Read-Host "Password for '$AdminUser'" -AsSecureString
$plainPwd = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePwd))
try {
    $login = Invoke-RestMethod -Method Post -Uri "$ApiUrl/api/auth/login" `
        -ContentType 'application/json' `
        -Body (@{ username = $AdminUser; password = $plainPwd } | ConvertTo-Json)
} catch {
    throw "Login failed: $(Get-ApiError $_)"
}
$headers = @{ Authorization = "Bearer $($login.token)" }

# --- SAP accounts, matched by their Name OR their SAP username (only active
# ones can be assigned) ---
$sapAccounts = @{}
try {
    $response = Invoke-RestMethod -Uri "$ApiUrl/api/sap-accounts" -Headers $headers
    # Windows PowerShell 5.1 returns a JSON array as ONE object; piping it
    # unrolls it into one item per account.
    $allAccounts = @($response | ForEach-Object { $_ })
} catch {
    throw "Could not read SAP accounts (is the user an Administrator?): $(Get-ApiError $_)"
}
foreach ($a in $allAccounts) {
    if (-not $a.isActive) { continue }
    $sapAccounts[$a.name.Trim().ToLower()] = $a.id
    if (-not $sapAccounts.ContainsKey($a.username.Trim().ToLower())) {
        $sapAccounts[$a.username.Trim().ToLower()] = $a.id
    }
}
Write-Host "SAP accounts on the server: $($allAccounts.Count)" -ForegroundColor Cyan
foreach ($a in $allAccounts) {
    $state = if ($a.isActive) { 'active' } else { 'INACTIVE' }
    Write-Host "   - name: '$($a.name)'  SAP user: '$($a.username)'  ($state)" -ForegroundColor Gray
}

$created = 0; $failed = 0; $line = 1
foreach ($row in $rows) {
    $line++
    $username = Get-Value $row 'username'
    $roleName = (Get-Value $row 'role').ToLower()
    $sapName = Get-Value $row 'sapAccount'
    $code = Get-Value $row 'salesEmployeeCode'
    $activeText = (Get-Value $row 'isActive').ToLower()

    $problems = @()
    if (-not $roleIds.ContainsKey($roleName)) { $problems += "unknown role '$($row.role)'" }
    $sapId = $null
    if ($sapName -ne '') {
        if ($sapAccounts.ContainsKey($sapName.ToLower())) { $sapId = $sapAccounts[$sapName.ToLower()] }
        else { $problems += "SAP account '$sapName' not found or inactive" }
    }
    if ($problems) {
        Write-Host "  x $username : $($problems -join '; ')" -ForegroundColor Red
        $failed++; continue
    }

    $body = @{
        username          = $username
        password          = Get-Value $row 'password'
        roleId            = $roleIds[$roleName]
        salesEmployeeCode = $(if ($code -eq '') { $null } else { $code })
        sapAccountId      = $sapId
        isActive          = -not ($activeText -in @('false', 'no', '0'))
    }

    if ($DryRun) {
        Write-Host "  ok $username (validated, not created)" -ForegroundColor Gray
        continue
    }

    try {
        Invoke-RestMethod -Method Post -Uri "$ApiUrl/api/users" -Headers $headers `
            -ContentType 'application/json; charset=utf-8' `
            -Body ([System.Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json))) | Out-Null
        Write-Host "  + $username created" -ForegroundColor Green
        $created++
    } catch {
        Write-Host "  x $username : $(Get-ApiError $_)" -ForegroundColor Red
        $failed++
    }
}

Write-Host ''
if ($DryRun) {
    Write-Host "Dry run finished. Rows with problems: $failed" -ForegroundColor Cyan
} else {
    Write-Host "Done. Created: $created  Failed: $failed" -ForegroundColor Cyan
}
