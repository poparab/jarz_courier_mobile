<#
.SYNOPSIS
    Publishes the signed Courier Android APK to the courier-web server so couriers and staff
    can install it from https://<host>/courier/download/ without a Firebase account.

.DESCRIPTION
    Firebase App Distribution stays the primary channel. This is the zero-account fallback:
    it takes the exact APK CI built and distributed (the courier-<env>-release-v<version>
    artifact of the "Android Release" workflow), renders the shared Jarz download page around
    it, stores both in a durable directory on the server, and rebuilds the courier-web
    container so nginx serves them.

    Two server-side details drive the design (same as the POS page):
      * scripts/courier-web/Dockerfile COPYs web/ into the image, so the container MUST be
        rebuilt after the files land; dropping the APK on the host alone serves nothing.
      * deploy_courier_web.ps1 wipes web/ on every upload, so the APK cannot live in web/.
        The durable copy lives in /home/ubuntu/courier-web/downloads and is mirrored into
        web/download here, and again by every web deploy.

    Unlike the POS publisher this script never touches an update floor: the courier app has no
    forced-update gate, so publishing only makes the build available.

.PARAMETER Environment
    staging | production

.PARAMETER RunId
    Specific "Android Release" run to publish. Default: the newest successful run for this
    environment that still has an unexpired APK artifact (artifacts live 14 days).

.PARAMETER ApkPath
    Publish a local APK instead of a CI artifact (validation builds only).

.PARAMETER DryRun
    Render the page with fake values to C:\ERPNext\.scratch\app_icons\download_preview\
    courier_<env>.html and exit. Touches neither GitHub nor the server.

.PARAMETER PlanOnly
    Resolve and checksum the APK, print what would be published, upload nothing.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File scripts\publish_courier_apk.ps1 -Environment staging

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File scripts\publish_courier_apk.ps1 -Environment production -RunId 123456789
#>
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('staging', 'production')]
    [string]$Environment,

    [string]$RunId,
    [string]$ApkPath,
    [string]$SshKeyPath,
    [switch]$DryRun,
    [switch]$PlanOnly
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$workspaceRoot = Split-Path -Parent $repoRoot
if (-not $SshKeyPath) {
    $SshKeyPath = Join-Path $workspaceRoot 'jarz_pos_mobile\ERPNext-stg.pem'
}

$ghRepo = 'poparab/jarz_courier_mobile'
$workflowName = 'Android Release'
$remoteRoot = '/home/ubuntu/courier-web'
$remoteStoreDir = "$remoteRoot/downloads"
$remoteWebDir = "$remoteRoot/web"
$remoteServedDir = "$remoteWebDir/download"

# Built a segment at a time (nested Join-Path: the multi-argument form is PowerShell 6+).
$composeDir = Join-Path (Join-Path $repoRoot 'scripts') 'courier-web'
$localPageTemplate = Join-Path $composeDir 'download-page.html'
$localIcon = Join-Path $composeDir "download-icon-$Environment.png"

$config = switch ($Environment) {
    'staging' {
        @{ ServerIp = '13.36.219.136'; BaseUrl = 'https://erpstg.orderjarz.com'; EnvLabel = 'Staging'; AppName = 'Jarz Courier STG' }
    }
    'production' {
        @{ ServerIp = '13.36.132.13'; BaseUrl = 'https://erp.orderjarz.com'; EnvLabel = 'Production'; AppName = 'Jarz Courier' }
    }
}

$apkFileName = "jarz-courier-$Environment-latest.apk"
$downloadUrl = "$($config.BaseUrl)/courier/download/"
$apkUrl = "$downloadUrl$apkFileName"
$sshTarget = "ubuntu@$($config.ServerIp)"

function Write-Info([string]$Message) { Write-Host "[INFO] $Message" -ForegroundColor Green }
function Write-Warn([string]$Message) { Write-Host "[WARN] $Message" -ForegroundColor Yellow }
function Write-Step([string]$Message) { Write-Host "[STEP] $Message" -ForegroundColor Cyan }

function Invoke-Remote {
    param(
        [Parameter(Mandatory = $true)][string]$Command,
        [switch]$IgnoreExitCode
    )

    $output = ssh -q -o StrictHostKeyChecking=no -o ConnectTimeout=10 -i $SshKeyPath $sshTarget $Command 2>&1
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0 -and -not $IgnoreExitCode) {
        throw "Remote command failed ($exitCode): $Command`n$($output -join "`n")"
    }

    return ($output -join "`n").TrimEnd()
}

function Invoke-Scp {
    param(
        [Parameter(Mandatory = $true)][string]$LocalPath,
        [Parameter(Mandatory = $true)][string]$RemotePath
    )

    & scp -o StrictHostKeyChecking=no -i $SshKeyPath $LocalPath "${sshTarget}:$RemotePath" 2>&1 |
        ForEach-Object { Write-Host $_ }
    if ($LASTEXITCODE -ne 0) {
        throw "Upload failed: $LocalPath -> $RemotePath"
    }
}

function Invoke-Gh {
    param([string[]]$Arguments)

    $output = & gh @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "gh $($Arguments -join ' ') failed ($LASTEXITCODE)`n$($output -join "`n")"
    }

    return ($output -join "`n")
}

function Get-RunArtifacts {
    param([string]$Id)

    $raw = Invoke-Gh -Arguments @(
        'api', "repos/$ghRepo/actions/runs/$Id/artifacts",
        '--jq', '[.artifacts[] | {name, expired, size: .size_in_bytes}]'
    )

    return ($raw | ConvertFrom-Json)
}

function Format-DownloadPage {
    param([hashtable]$Values)

    # -Encoding UTF8 is not optional: Windows PowerShell 5.1 reads a BOM-less file as ANSI,
    # which turns the page's Arabic half into mojibake.
    $page = Get-Content -Path $localPageTemplate -Raw -Encoding UTF8
    foreach ($key in $Values.Keys) {
        $page = $page.Replace($key, [string]$Values[$key])
    }
    if ($page -match '\{\{[A-Z_]+\}\}') {
        throw "Download page still has an unfilled placeholder: $($Matches[0])"
    }
    return $page
}

function Get-PageValues {
    param(
        [string]$Version, [string]$BuildNumber, [string]$Commit,
        [string]$PublishedAt, [string]$SizeMb, [string]$Sha256
    )

    return @{
        '{{APP_NAME}}'       = $config.AppName
        '{{ENV_LABEL}}'      = $config.EnvLabel
        '{{ENV_SLUG}}'       = $Environment
        '{{ICON_FILE}}'      = 'icon.png'
        '{{VERSION}}'        = $Version
        '{{BUILD_NUMBER}}'   = $BuildNumber
        '{{COMMIT}}'         = $Commit
        '{{BUILT_AT}}'       = $PublishedAt
        '{{SIZE_MB}}'        = $SizeMb
        '{{SHA256}}'         = $Sha256
        '{{APK_FILE}}'       = $apkFileName
        '{{CUR_POS}}'        = ''
        '{{CUR_STUDIO}}'     = ''
        '{{CUR_STAFF}}'      = ''
        '{{CUR_COURIER}}'    = ' class="cur"'
    }
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# --- Preflight ---------------------------------------------------------------

if (-not (Test-Path $localPageTemplate)) {
    throw "Download page template not found at $localPageTemplate"
}
if (-not (Test-Path $localIcon)) {
    throw "Download page icon not found at $localIcon"
}

# --- Dry run: render with fake values, touch nothing -------------------------

if ($DryRun) {
    $previewDir = 'C:\ERPNext\.scratch\app_icons\download_preview'
    if (-not (Test-Path $previewDir)) { New-Item -ItemType Directory -Path $previewDir -Force | Out-Null }

    $values = Get-PageValues -Version '1.1.0' -BuildNumber '2' -Commit 'abc1234' `
        -PublishedAt '2026-12-05 12:00' -SizeMb '34.2' `
        -Sha256 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'
    $page = Format-DownloadPage -Values $values

    $previewFile = Join-Path $previewDir "courier_$Environment.html"
    [System.IO.File]::WriteAllText($previewFile, $page, $utf8NoBom)
    # The page references icon.png beside it; put the real icon there so the preview shows it.
    Copy-Item -Path $localIcon -Destination (Join-Path $previewDir "courier_$Environment-icon.png") -Force
    [System.IO.File]::WriteAllText(
        $previewFile,
        $page.Replace('src="icon.png"', "src=`"courier_$Environment-icon.png`""),
        $utf8NoBom)

    Write-Info "DryRun: rendered $previewFile (fake values; nothing uploaded)"
    return
}

if (-not (Test-Path $SshKeyPath)) {
    throw "SSH key not found at $SshKeyPath"
}

Write-Step "Publishing the $($config.EnvLabel) Courier APK to $($config.ServerIp)"
Write-Info "download_page=$downloadUrl"
Write-Info "apk_url=$apkUrl"
Write-Host ''

# --- Resolve the APK ---------------------------------------------------------

$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) "jarz-courier-apk-publish-$Environment"
$metadata = $null
$localApk = $null

if ($ApkPath) {
    if (-not (Test-Path $ApkPath)) {
        throw "APK not found at $ApkPath"
    }
    $localApk = (Resolve-Path $ApkPath).Path
    Write-Warn 'Publishing a local APK; prefer a CI artifact so the served build matches what Firebase distributed.'
    if (-not (Test-Path $tempDir)) { New-Item -ItemType Directory -Path $tempDir -Force | Out-Null }
}
else {
    Write-Step 'Resolving the APK artifact from GitHub Actions...'
    $apkPattern = "courier-$Environment-release-v*"
    $metaPattern = "courier-$Environment-release-metadata-*"

    if (-not $RunId) {
        $runsRaw = Invoke-Gh -Arguments @(
            'run', 'list', '--repo', $ghRepo, '--workflow', $workflowName,
            '--branch', 'main', '--limit', '40',
            '--json', 'databaseId,displayTitle,conclusion,createdAt'
        )
        # The workflow is dispatch-only and its run title carries no environment, so the
        # artifact list -- not the title -- decides which run is publishable for this env.
        $runs = $runsRaw | ConvertFrom-Json | Where-Object { $_.conclusion -eq 'success' }

        foreach ($run in $runs) {
            $artifacts = Get-RunArtifacts -Id $run.databaseId
            $candidate = $artifacts |
                Where-Object { $_.name -like $apkPattern -and -not $_.expired } |
                Select-Object -First 1
            if ($candidate) {
                $RunId = "$($run.databaseId)"
                Write-Info "run=$RunId ($($run.displayTitle), $($run.createdAt))"
                break
            }
        }

        if (-not $RunId) {
            throw "No successful $Environment run in the last 40 carries an unexpired APK artifact. GitHub keeps artifacts for 14 days -- dispatch a fresh Android Release run, or pass -ApkPath."
        }
    }

    $artifacts = Get-RunArtifacts -Id $RunId
    $apkArtifact = $artifacts | Where-Object { $_.name -like $apkPattern } | Select-Object -First 1
    if (-not $apkArtifact) {
        throw "Run $RunId has no $Environment APK artifact ($apkPattern)."
    }
    if ($apkArtifact.expired) {
        throw "Artifact $($apkArtifact.name) has expired; dispatch a fresh Android Release run."
    }
    $metaArtifact = $artifacts |
        Where-Object { $_.name -like $metaPattern -and -not $_.expired } |
        Select-Object -First 1

    if (Test-Path $tempDir) { Remove-Item -Recurse -Force $tempDir }
    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

    Write-Info "artifact=$($apkArtifact.name)"
    $null = Invoke-Gh -Arguments @('run', 'download', $RunId, '--repo', $ghRepo, '-n', $apkArtifact.name, '-D', $tempDir)

    if ($metaArtifact) {
        $null = Invoke-Gh -Arguments @('run', 'download', $RunId, '--repo', $ghRepo, '-n', $metaArtifact.name, '-D', $tempDir)
        $metaFile = Get-ChildItem -Path $tempDir -Filter 'release-metadata.json' -Recurse -File | Select-Object -First 1
        if ($metaFile) {
            $metadata = Get-Content -Path $metaFile.FullName -Raw | ConvertFrom-Json
        }
    }

    $apkFile = Get-ChildItem -Path $tempDir -Filter '*.apk' -Recurse -File | Select-Object -First 1
    if (-not $apkFile) {
        throw "Downloaded artifact $($apkArtifact.name) contained no .apk"
    }
    $localApk = $apkFile.FullName
}

$apkItem = Get-Item $localApk
$localSha = (Get-FileHash $localApk -Algorithm SHA256).Hash.ToLowerInvariant()
$sizeMb = [math]::Round($apkItem.Length / 1MB, 1)

if ($metadata -and $metadata.sha256 -and ("$($metadata.sha256)".ToLowerInvariant() -ne $localSha)) {
    throw "APK hash $localSha does not match the CI metadata sha256 $($metadata.sha256); refusing to publish."
}

$version = 'unknown'
$buildNumber = 'unknown'
$commit = 'unknown'
if ($metadata) {
    $version = "$($metadata.version)"
    $buildNumber = "$($metadata.build_number)"
    if ($metadata.source -and $metadata.source.short_sha) { $commit = "$($metadata.source.short_sha)" }
}
elseif ($apkItem.Name -match 'jarz-courier-[a-z]+-v(?<version>.+)-(?<sha>[0-9a-f]{7})\.apk') {
    $version = $Matches['version']
    $commit = $Matches['sha']
    if ($version -match '^(?<v>.+)\+(?<build>\d+)$') { $version = $Matches['v']; $buildNumber = $Matches['build'] }
}

$publishedAtUtc = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm')

Write-Host ''
Write-Info "apk=$($apkItem.Name)"
Write-Info "version=$version build=$buildNumber commit=$commit"
Write-Info "size=$sizeMb MB sha256=$localSha"
Write-Host ''

if ($PlanOnly) {
    Write-Warn 'PlanOnly: nothing was uploaded.'
    return
}

# --- Render the landing page -------------------------------------------------

Write-Step 'Rendering the download page...'
$values = Get-PageValues -Version $version -BuildNumber $buildNumber -Commit $commit `
    -PublishedAt $publishedAtUtc -SizeMb "$sizeMb" -Sha256 $localSha
$page = Format-DownloadPage -Values $values

$localPage = Join-Path $tempDir 'index.html'
# Set-Content -Encoding UTF8 would prepend a BOM on 5.1; write the bytes directly instead.
[System.IO.File]::WriteAllText($localPage, $page, $utf8NoBom)

$downloadMetadata = [ordered]@{
    app              = 'jarz-courier'
    environment      = $Environment
    apk_file         = $apkFileName
    version          = $version
    build_number     = $buildNumber
    commit           = $commit
    sha256           = $localSha
    size_bytes       = $apkItem.Length
    source_run_id    = $RunId
    source_artifact  = $apkItem.Name
    published_at_utc = (Get-Date).ToUniversalTime().ToString('o')
}
$localMeta = Join-Path $tempDir 'download-metadata.json'
[System.IO.File]::WriteAllText($localMeta, ($downloadMetadata | ConvertTo-Json), $utf8NoBom)

# --- Upload ------------------------------------------------------------------

Write-Step 'Uploading to the durable download store...'
$null = Invoke-Remote 'echo ok'

# The container image COPYs web/, so the web bundle must already be on the server.
$webPresent = Invoke-Remote "test -f $remoteWebDir/index.html && echo yes || echo no"
if ($webPresent -ne 'yes') {
    throw "$remoteWebDir/index.html is missing: run deploy_courier_web.ps1 -Environment $Environment once before publishing the APK."
}

$null = Invoke-Remote "mkdir -p $remoteStoreDir"

# Upload under a temporary name and move it into place, so an interrupted transfer never
# leaves a truncated APK sitting behind a live download link.
Invoke-Scp -LocalPath $localApk -RemotePath "$remoteStoreDir/.upload.apk"
$null = Invoke-Remote "mv -f $remoteStoreDir/.upload.apk $remoteStoreDir/$apkFileName"
Invoke-Scp -LocalPath $localPage -RemotePath "$remoteStoreDir/index.html"
Invoke-Scp -LocalPath $localIcon -RemotePath "$remoteStoreDir/icon.png"
Invoke-Scp -LocalPath $localMeta -RemotePath "$remoteStoreDir/download-metadata.json"

# Keep exactly one build in the store.
$null = Invoke-Remote "find $remoteStoreDir -maxdepth 1 -name '*.apk' ! -name '$apkFileName' -delete"

$remoteStoreSha = (Invoke-Remote "sha256sum $remoteStoreDir/$apkFileName | cut -d ' ' -f1").Trim().ToLowerInvariant()
if ($remoteStoreSha -ne $localSha) {
    throw "Uploaded APK hash mismatch: local=$localSha remote=$remoteStoreSha"
}
Write-Info 'upload verified'
Write-Host ''

Write-Step 'Mirroring into the served web directory...'
$null = Invoke-Remote "rm -rf $remoteServedDir && mkdir -p $remoteServedDir && cp -a $remoteStoreDir/. $remoteServedDir/"
Write-Host ''

Write-Step 'Rebuilding courier-web container...'
# Required: the Dockerfile COPYs web/ into the image, so a file on the host is not served
# until the image is rebuilt.
$null = Invoke-Remote "docker ps -aq --filter name=courier-web | xargs -r docker rm -f >/dev/null 2>&1 || true ; cd $remoteRoot && docker compose up -d --build --no-deps courier-web >/dev/null 2>&1 || docker-compose up -d --build --no-deps courier-web >/dev/null 2>&1"
Write-Info 'courier-web restarted'
Write-Host ''

# --- Verify ------------------------------------------------------------------

try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }

Write-Step 'Verifying the published download...'
$servedSha = (Invoke-Remote "sha256sum $remoteServedDir/$apkFileName | cut -d ' ' -f1").Trim().ToLowerInvariant()
if ($servedSha -ne $localSha) {
    throw "Served APK hash mismatch: local=$localSha served=$servedSha"
}

try {
    $head = Invoke-WebRequest -Uri $apkUrl -Method Head -UseBasicParsing -TimeoutSec 60
    $contentType = "$($head.Headers['Content-Type'])"
    $contentLength = "$($head.Headers['Content-Length'])"
    Write-Info "http_status=$($head.StatusCode) content_type=$contentType content_length=$contentLength"
    if ("$contentLength" -ne "$($apkItem.Length)") {
        Write-Warn "Served Content-Length ($contentLength) does not match the local APK ($($apkItem.Length))."
    }
    if ($contentType -notlike '*android.package-archive*') {
        Write-Warn "Unexpected Content-Type '$contentType'; confirm the nginx download block reached the server (scripts/courier-web/nginx.conf, shipped by deploy_courier_web.ps1)."
    }
}
catch {
    Write-Warn "Could not verify $apkUrl over HTTPS: $($_.Exception.Message)"
    Write-Warn 'If this is the first publish, run deploy_courier_web.ps1 once so the updated nginx.conf reaches the server.'
}

try {
    $pageHead = Invoke-WebRequest -Uri $downloadUrl -Method Head -UseBasicParsing -TimeoutSec 30
    Write-Info "page_status=$($pageHead.StatusCode)"
}
catch {
    Write-Warn "Could not verify the landing page at $downloadUrl -- $($_.Exception.Message)"
}

Write-Host ''
Write-Info "Published: $downloadUrl"
Write-Info "Direct APK: $apkUrl"
