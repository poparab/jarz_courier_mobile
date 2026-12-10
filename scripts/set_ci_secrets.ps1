<#
.SYNOPSIS
    One-time setup: stores the GitHub Actions secrets the "Android Release" workflow needs
    in poparab/jarz_courier_mobile, reading them from local files. Run by the OWNER.

.DESCRIPTION
    Uses `gh secret set --repo <repo>`; the value of every secret is piped to gh on stdin,
    so nothing secret is ever put on a command line, echoed, or written to a temp file.
    The script prints secret NAMES and file paths only.

    Needs `gh auth login` as a user who can administer the repo's secrets.

    Secrets set (and what the workflow does without each):
      COURIER_GOOGLE_SERVICES_JSON_BASE64   required  google-services.json (one file holds the
                                                      courier prod AND staging clients)
      FIREBASE_SERVICE_ACCOUNT_JSON         required  Firebase App Distribution service account
      COURIER_UPLOAD_KEYSTORE_BASE64        required  release signing keystore (.jks)
      COURIER_UPLOAD_KEYSTORE_PASSWORD      required  keystore store password
      COURIER_UPLOAD_KEY_ALIAS              required  key alias
      COURIER_UPLOAD_KEY_PASSWORD           required  key password
      POS_WEB_SSH_KEY                       optional  ssh key for the servers; without it the
                                                      /courier/download/ page and the update
                                                      floor are skipped with a warning
      FIREBASE_TESTERS_STAGING              optional  comma-separated tester emails
      FIREBASE_TESTERS_PRODUCTION           optional  comma-separated tester emails
      SHOREBIRD_TOKEN                       optional  Shorebird API key (sb_api_...); without it
                                                      the workflow builds plain APKs, no patches

.PARAMETER Repo
    owner/name of the GitHub repo. Default poparab/jarz_courier_mobile.

.PARAMETER GoogleServicesPath
    A google-services.json that contains BOTH com.jarz.courier and com.jarz.courier.staging
    clients. The staging and production files in this repo are identical in that respect, so
    the production one is the default.

.PARAMETER FirebaseServiceAccountPath
    Firebase service-account JSON (Firebase App Distribution Admin).

.PARAMETER KeystorePath
    The release upload keystore, generated once by the orchestrator.

.PARAMETER KeystorePropertiesPath
    A properties file with the keys storePassword, keyPassword and keyAlias.

.PARAMETER SshKeyPath
    The private key used for ssh ubuntu@<server> (the company .pem). Read and piped, never printed.

.PARAMETER TestersStaging
.PARAMETER TestersProduction
    Comma-separated tester emails. Prompted when omitted; press Enter to skip.

.PARAMETER SkipShorebird
    Do not ask for SHOREBIRD_TOKEN (set it later by re-running, or with gh secret set).

.PARAMETER DryRun
    Check every input file and show which secrets WOULD be set. Calls gh for nothing.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File scripts\set_ci_secrets.ps1 -DryRun

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File scripts\set_ci_secrets.ps1
#>
param(
    [string]$Repo = 'poparab/jarz_courier_mobile',
    [string]$GoogleServicesPath,
    [string]$FirebaseServiceAccountPath = 'C:\ERPNext\jarz_pos_mobile\jarz-pos-firebase-adminsdk-fbsvc-5842596d09.json',
    [string]$KeystorePath = 'C:\ERPNext\artifacts\courier\signing\courier-upload.jks',
    [string]$KeystorePropertiesPath = 'C:\ERPNext\artifacts\courier\signing\courier-upload.properties',
    [string]$SshKeyPath = 'C:\ERPNext\jarz_pos_mobile\ERPNext-stg.pem',
    [string]$TestersStaging,
    [string]$TestersProduction,
    [switch]$SkipShorebird,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not $GoogleServicesPath) {
    $GoogleServicesPath = Join-Path $repoRoot 'android\app\src\production\google-services.json'
}

function Write-Info([string]$Message) { Write-Host "[INFO] $Message" -ForegroundColor Green }
function Write-Warn([string]$Message) { Write-Host "[WARN] $Message" -ForegroundColor Yellow }
function Write-Step([string]$Message) { Write-Host "[STEP] $Message" -ForegroundColor Cyan }

function Assert-File([string]$Path, [string]$What) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "$What not found at $Path"
    }
}

# Pipes $Bytes to `gh secret set <Name>` on stdin, exactly, with no trailing newline.
function Set-Secret {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][byte[]]$Bytes
    )

    if ($DryRun) {
        Write-Info "DryRun: would set $Name ($($Bytes.Length) bytes)"
        return
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'gh'
    $psi.Arguments = "secret set $Name --repo $Repo"
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $proc = [System.Diagnostics.Process]::Start($psi)
    $proc.StandardInput.BaseStream.Write($Bytes, 0, $Bytes.Length)
    $proc.StandardInput.Close()
    $null = $proc.StandardOutput.ReadToEnd()
    $stderr = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()
    if ($proc.ExitCode -ne 0) {
        # gh's error text never contains the value; it is safe to show.
        throw "gh secret set $Name failed ($($proc.ExitCode)): $stderr"
    }
    Write-Info "set $Name"
}

function Get-Utf8Bytes([string]$Text) {
    return (New-Object System.Text.UTF8Encoding($false)).GetBytes($Text)
}

function Read-Properties([string]$Path) {
    $map = @{}
    foreach ($line in [System.IO.File]::ReadAllLines($Path)) {
        $trimmed = $line.Trim()
        if ($trimmed -eq '' -or $trimmed.StartsWith('#')) { continue }
        $idx = $trimmed.IndexOf('=')
        if ($idx -lt 1) { continue }
        $map[$trimmed.Substring(0, $idx).Trim()] = $trimmed.Substring($idx + 1)
    }
    return $map
}

# --- Preflight: every file, before anything is sent ----------------------------

Write-Step 'Checking inputs'
Assert-File $GoogleServicesPath 'google-services.json'
Assert-File $FirebaseServiceAccountPath 'Firebase service account JSON'
Assert-File $KeystorePath 'Upload keystore'
Assert-File $KeystorePropertiesPath 'Keystore properties file'
Assert-File $SshKeyPath 'SSH key'

# The one file must carry both courier clients, or one flavor would build with the
# wrong Firebase app.
$gs = Get-Content -LiteralPath $GoogleServicesPath -Raw | ConvertFrom-Json
$packages = @($gs.client | ForEach-Object { $_.client_info.android_client_info.package_name })
foreach ($needed in @('com.jarz.courier', 'com.jarz.courier.staging')) {
    if ($packages -notcontains $needed) {
        throw "$GoogleServicesPath has no client for $needed (found: $($packages -join ', '))."
    }
}
Write-Info "google-services.json holds the courier prod + staging clients ($GoogleServicesPath)"

$sa = Get-Content -LiteralPath $FirebaseServiceAccountPath -Raw | ConvertFrom-Json
if ($sa.type -ne 'service_account' -or -not $sa.client_email) {
    throw "$FirebaseServiceAccountPath does not look like a service-account key."
}
Write-Info "service account: $($sa.client_email)"

$props = Read-Properties $KeystorePropertiesPath
foreach ($key in @('storePassword', 'keyPassword', 'keyAlias')) {
    if (-not $props.ContainsKey($key) -or [string]::IsNullOrEmpty($props[$key])) {
        throw "$KeystorePropertiesPath is missing '$key'."
    }
}
Write-Info 'keystore properties has storePassword, keyPassword and keyAlias'

if (-not $DryRun) {
    $null = & gh auth status 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw 'gh is not logged in. Run `gh auth login` first.'
    }
}

# --- Prompts (before any secret is sent, so a Ctrl+C leaves things untouched) -----

if (-not $PSBoundParameters.ContainsKey('TestersStaging')) {
    $TestersStaging = Read-Host 'Firebase testers for STAGING, comma-separated emails (Enter to skip)'
}
if (-not $PSBoundParameters.ContainsKey('TestersProduction')) {
    $TestersProduction = Read-Host 'Firebase testers for PRODUCTION, comma-separated emails (Enter to skip)'
}

$shorebirdToken = $null
if (-not $SkipShorebird -and -not $DryRun) {
    Write-Host ''
    Write-Host 'Shorebird API key: create one at https://console.shorebird.dev (Account > API keys).'
    Write-Host 'It looks like sb_api_... and lets CI create releases and patches.'
    Write-Host 'Press Enter to skip: the workflow then builds plain APKs with no over-the-air patches.'
    $secure = Read-Host 'SHOREBIRD_TOKEN' -AsSecureString
    $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { $shorebirdToken = [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

# --- Set the secrets --------------------------------------------------------------

Write-Step "Setting secrets on $Repo"

Set-Secret 'COURIER_GOOGLE_SERVICES_JSON_BASE64' `
    (Get-Utf8Bytes ([Convert]::ToBase64String([System.IO.File]::ReadAllBytes($GoogleServicesPath))))

Set-Secret 'FIREBASE_SERVICE_ACCOUNT_JSON' ([System.IO.File]::ReadAllBytes($FirebaseServiceAccountPath))

Set-Secret 'COURIER_UPLOAD_KEYSTORE_BASE64' `
    (Get-Utf8Bytes ([Convert]::ToBase64String([System.IO.File]::ReadAllBytes($KeystorePath))))
Set-Secret 'COURIER_UPLOAD_KEYSTORE_PASSWORD' (Get-Utf8Bytes $props['storePassword'])
Set-Secret 'COURIER_UPLOAD_KEY_ALIAS' (Get-Utf8Bytes $props['keyAlias'])
Set-Secret 'COURIER_UPLOAD_KEY_PASSWORD' (Get-Utf8Bytes $props['keyPassword'])

# The pem is piped as-is, with its trailing newline: ssh refuses a key without one.
Set-Secret 'POS_WEB_SSH_KEY' ([System.IO.File]::ReadAllBytes($SshKeyPath))

if ($TestersStaging -and $TestersStaging.Trim()) {
    Set-Secret 'FIREBASE_TESTERS_STAGING' (Get-Utf8Bytes $TestersStaging.Trim())
}
else { Write-Warn 'FIREBASE_TESTERS_STAGING skipped: staging builds reach Firebase with no testers invited.' }

if ($TestersProduction -and $TestersProduction.Trim()) {
    Set-Secret 'FIREBASE_TESTERS_PRODUCTION' (Get-Utf8Bytes $TestersProduction.Trim())
}
else { Write-Warn 'FIREBASE_TESTERS_PRODUCTION skipped: production builds reach Firebase with no testers invited.' }

if ($shorebirdToken -and $shorebirdToken.Trim()) {
    Set-Secret 'SHOREBIRD_TOKEN' (Get-Utf8Bytes $shorebirdToken.Trim())
}
elseif ($DryRun) {
    Write-Info 'DryRun: SHOREBIRD_TOKEN would be prompted for (hidden input).'
}
else {
    Write-Warn 'SHOREBIRD_TOKEN skipped: the workflow will build plain APKs (no Shorebird).'
}
$shorebirdToken = $null

Write-Host ''
Write-Info "Done. Verify names (values are never shown):  gh secret list --repo $Repo"
