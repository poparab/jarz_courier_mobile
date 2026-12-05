<#
.SYNOPSIS
    Builds the courier Flutter web app and deploys it to /courier/ on a server.

.DESCRIPTION
    Modelled on jarz_pos/scripts/deploy_web.ps1, with one deliberate difference:
    this script REFUSES to deploy from a dirty worktree.

    deploy_web.ps1 builds whatever is on disk but stamps release-metadata.json
    with the SHA from HEAD. When the tree is dirty those two disagree, and the
    result is uncommitted work sitting on a server labelled as a clean commit —
    which has happened, and which is invisible afterwards because the metadata is
    the only record of what was shipped. A courier build is the wrong place to
    repeat it: the artefact is the record.

.PARAMETER Environment
    staging | production

.PARAMETER PlanOnly
    Print what would happen and exit. Emits COURIER_WEB_DEPLOY_REQUIRED=true|false.

.PARAMETER ForceDeploy
    Deploy even when the server already has this commit.

.PARAMETER AllowDirty
    Escape hatch for a deliberate test build. Stamps the metadata `dirty` so the
    server always shows what it actually is.
#>
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('staging', 'production')]
    [string]$Environment,

    [switch]$PlanOnly,
    [switch]$ForceDeploy,
    [switch]$AllowDirty,
    [string]$SshKeyPath
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$workspaceRoot = Split-Path -Parent $repoRoot
if (-not $SshKeyPath) {
    $SshKeyPath = Join-Path $workspaceRoot 'jarz_pos_mobile\ERPNext-stg.pem'
}

$remoteRoot = '/home/ubuntu/courier-web'
$remoteWebDir = "$remoteRoot/web"
$remoteMetaPath = "$remoteWebDir/release-metadata.json"
$remoteStoreDir = "$remoteRoot/downloads"
$localComposeDir = Join-Path $PSScriptRoot 'courier-web'

if (-not (Test-Path $SshKeyPath)) {
    throw "SSH key not found at $SshKeyPath"
}
foreach ($f in @('nginx.conf', 'Dockerfile', 'docker-compose.yml')) {
    if (-not (Test-Path (Join-Path $localComposeDir $f))) {
        throw "Missing $f in $localComposeDir"
    }
}

$config = switch ($Environment) {
    'staging' {
        @{ ServerIp = '13.36.219.136'; Domain = 'erpstg.orderjarz.com' }
    }
    'production' {
        @{ ServerIp = '13.36.132.13'; Domain = 'erp.orderjarz.com' }
    }
}
$sshTarget = "ubuntu@$($config.ServerIp)"
$courierUrl = "https://$($config.Domain)/courier/"

function Write-Info([string]$m) { Write-Host "[INFO] $m" -ForegroundColor Green }
function Write-Step([string]$m) { Write-Host "[STEP] $m" -ForegroundColor Cyan }
function Write-Warn([string]$m) { Write-Host "[WARN] $m" -ForegroundColor Yellow }

function Invoke-Native {
    <#
      Runs a native executable and fails ONLY on a non-zero exit code.

      PowerShell 5.1 wraps every stderr line from a native command in an
      ErrorRecord, and under $ErrorActionPreference='Stop' that terminates the
      script even when the command exited 0. `flutter build web` prints its
      "Wasm dry run findings" to stderr on a completely successful build, so
      without this the first green build aborts the deploy — the same trap that
      has already bitten git, pip and bench in this repo's scripts.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Exe,
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [string]$What
    )
    $label = $What
    if (-not $label) { $label = $Exe }

    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $Exe @Arguments
        $code = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previous
    }
    if ($code -ne 0) {
        throw "$label failed (exit $code)"
    }
}

function Invoke-Remote([string]$Command) {
    # stderr merged on the REMOTE side. Redirecting a native command's stderr in
    # PowerShell 5.1 wraps each line in an ErrorRecord and sets $? to false even
    # on exit code 0, which has aborted successful deploys in this repo before.
    $output = & ssh -o StrictHostKeyChecking=no -i $SshKeyPath $sshTarget "$Command 2>&1"
    if ($LASTEXITCODE -ne 0) {
        throw "Remote command failed ($LASTEXITCODE): $Command`n$output"
    }
    return $output
}

# ── Worktree state ───────────────────────────────────────────────────────────
Push-Location $repoRoot
try {
    $dirty = & git status --porcelain
    $localHead = (& git rev-parse HEAD).Trim()
    $branch = (& git rev-parse --abbrev-ref HEAD).Trim()
}
finally { Pop-Location }

if ($dirty) {
    if (-not $AllowDirty) {
        Write-Host ''
        Write-Host 'Refusing to deploy: the worktree is dirty.' -ForegroundColor Red
        Write-Host ($dirty -join "`n")
        Write-Host ''
        Write-Host 'The build would ship these changes while the metadata claims' -ForegroundColor Red
        Write-Host "commit $localHead. Commit them, or pass -AllowDirty to stamp" -ForegroundColor Red
        Write-Host 'the release as dirty so the server shows what it really is.' -ForegroundColor Red
        exit 1
    }
    Write-Warn 'Deploying a DIRTY worktree; metadata will be stamped dirty.'
}

$commitLabel = $localHead
if ($dirty) { $commitLabel = "$localHead-dirty" }

Write-Info "Environment : $Environment"
Write-Info "Server      : $sshTarget"
Write-Info "URL         : $courierUrl"
Write-Info "Commit      : $commitLabel ($branch)"

# ── Is a deploy needed? ──────────────────────────────────────────────────────
$deployRequired = $true
$reason = 'no-remote-metadata'

$remoteMeta = $null
try {
    $remoteMeta = Invoke-Remote "cat $remoteMetaPath 2>/dev/null || true"
}
catch { $remoteMeta = $null }

if ($ForceDeploy) {
    $reason = 'force-deploy'
}
elseif ($remoteMeta) {
    try {
        $parsed = ($remoteMeta | Out-String) | ConvertFrom-Json
        if ($parsed.commit_sha -eq $commitLabel -and -not $dirty) {
            $deployRequired = $false
            $reason = 'same-commit-already-deployed'
        }
        else {
            $reason = 'commit-changed'
        }
    }
    catch { $reason = 'unreadable-remote-metadata' }
}

Write-Info "Decision    : $(if ($deployRequired) { 'DEPLOY' } else { 'SKIP' }) ($reason)"

if ($PlanOnly) {
    Write-Host "COURIER_WEB_DEPLOY_REQUIRED=$($deployRequired.ToString().ToLower())"
    exit 0
}
if (-not $deployRequired) {
    Write-Info 'Nothing to do.'
    exit 0
}

# ── Build ────────────────────────────────────────────────────────────────────
Write-Step 'flutter build web'
Push-Location $repoRoot
try {
    $envDefine = if ($Environment -eq 'production') { 'prod' } else { 'staging' }
    # --base-href must match where nginx serves it, or index.html loads and every
    # asset 404s — which reads as a broken deploy rather than a wrong flag.
    #
    # Do NOT add --no-wasm-dry-run to quieten the "Wasm dry run findings" notice.
    # On Flutter 3.35 that flag does not skip the analysis, it changes the target,
    # and the build then fails for real on `dart:html is not available` from
    # flutter_secure_storage_web. The notice is harmless: it reports that this app
    # could not *also* be compiled to WebAssembly, which nothing here asks for. It
    # goes to stderr, which is why Invoke-Native exists.
    Invoke-Native -Exe 'flutter' -What 'flutter build web' -Arguments @(
        'build', 'web', '--release',
        '--base-href', '/courier/',
        "--dart-define=ENV=$envDefine"
    )
}
finally { Pop-Location }

$buildDir = Join-Path $repoRoot 'build\web'
$mainJs = Join-Path $buildDir 'main.dart.js'
foreach ($required in @((Join-Path $buildDir 'index.html'), $mainJs)) {
    if (-not (Test-Path $required)) { throw "Build incomplete: missing $required" }
}

$indexHtml = Get-Content (Join-Path $buildDir 'index.html') -Raw
if ($indexHtml -notmatch '<base href="/courier/">') {
    throw 'index.html was not rewritten to base href /courier/'
}

# ── Staging branding ─────────────────────────────────────────────────────────
# One web/ source tree serves both environments, and web/ carries the production
# art. A staging build gets the STG-badged icons and " STG" names so an installed
# staging PWA cannot be mistaken for the real one. Only icons/manifest/title are
# touched; main.dart.js (hashed below) is not.
if ($Environment -eq 'staging') {
    Write-Step 'Applying staging branding (STG icons, manifest and title)'
    $stgIcons = Join-Path $localComposeDir 'staging-icons'
    Copy-Item -Path (Join-Path $stgIcons 'favicon.png') -Destination (Join-Path $buildDir 'favicon.png') -Force
    foreach ($icon in @('Icon-192.png', 'Icon-512.png', 'Icon-maskable-192.png', 'Icon-maskable-512.png')) {
        Copy-Item -Path (Join-Path $stgIcons $icon) -Destination (Join-Path $buildDir "icons\$icon") -Force
    }
    $manifestPath = Join-Path $buildDir 'manifest.json'
    $manifestText = [System.IO.File]::ReadAllText($manifestPath)
    $manifestText = $manifestText.Replace('"name": "Jarz Courier"', '"name": "Jarz Courier STG"').Replace('"short_name": "Jarz Courier"', '"short_name": "Courier STG"')
    [System.IO.File]::WriteAllText($manifestPath, $manifestText, (New-Object System.Text.UTF8Encoding($false)))
    $indexPath = Join-Path $buildDir 'index.html'
    $indexText = [System.IO.File]::ReadAllText($indexPath)
    $indexText = $indexText.Replace('<title>Jarz Courier</title>', '<title>Jarz Courier STG</title>').Replace('content="Jarz Courier"', 'content="Courier STG"')
    [System.IO.File]::WriteAllText($indexPath, $indexText, (New-Object System.Text.UTF8Encoding($false)))
}

$mainHash = (Get-FileHash -Path $mainJs -Algorithm SHA256).Hash.ToLower()

@{
    commit_sha         = $commitLabel
    environment        = $Environment
    generated_at_utc   = (Get-Date).ToUniversalTime().ToString('o')
    main_dart_js_sha256 = $mainHash
    dirty              = [bool]$dirty
} | ConvertTo-Json | Set-Content -Path (Join-Path $buildDir 'release-metadata.json') -Encoding utf8

# ── Upload ───────────────────────────────────────────────────────────────────
Write-Step 'Uploading bundle and container config'
Invoke-Remote "mkdir -p $remoteRoot && rm -rf $remoteWebDir"

Invoke-Native -Exe 'scp' -What 'scp of the web bundle' -Arguments @(
    '-o', 'StrictHostKeyChecking=no', '-i', $SshKeyPath, '-r', $buildDir, "${sshTarget}:$remoteRoot/"
)

foreach ($f in @('nginx.conf', 'Dockerfile', 'docker-compose.yml')) {
    Invoke-Native -Exe 'scp' -What "scp of $f" -Arguments @(
        '-o', 'StrictHostKeyChecking=no', '-i', $SshKeyPath,
        (Join-Path $localComposeDir $f), "${sshTarget}:$remoteRoot/$f"
    )
}

# The APK download store (/courier/download/, written by publish_courier_apk.ps1)
# lives OUTSIDE web/ so the `rm -rf web` above cannot wipe it. Mirror it into the
# fresh web/download before the image is rebuilt, or this deploy would take the
# download page and the APK offline.
Invoke-Remote "if [ -d $remoteStoreDir ]; then mkdir -p $remoteWebDir/download && cp -a $remoteStoreDir/. $remoteWebDir/download/; fi"

# One compose file, two environments: the host comes from .env so the Traefik
# rule cannot drift between servers.
Invoke-Remote "printf 'DOMAIN_NAME=%s\n' '$($config.Domain)' > $remoteRoot/.env"

# ── Restart ──────────────────────────────────────────────────────────────────
Write-Step 'Rebuilding the courier-web container'
# The `docker rm -f` prefix is the documented workaround for legacy
# docker-compose throwing KeyError: 'ContainerConfig' on an orphaned container.
$restart = @"
docker ps -aq --filter name=courier-web | xargs -r docker rm -f >/dev/null 2>&1 || true ; \
cd $remoteRoot && \
( docker compose up -d --build --no-deps courier-web || docker-compose up -d --build --no-deps courier-web )
"@
Invoke-Remote $restart

# ── Verify ───────────────────────────────────────────────────────────────────
Write-Step 'Verifying'
$remoteHash = (Invoke-Remote "sha256sum $remoteWebDir/main.dart.js | cut -d' ' -f1" | Out-String).Trim()
if ($remoteHash -ne $mainHash) {
    throw "Uploaded bundle does not match: local $mainHash, remote $remoteHash"
}
Write-Info "main.dart.js hash matches ($mainHash)"

# Retried, and the health route is the condition rather than an afterthought.
#
# Two things race here. Traefik discovers container labels asynchronously, so an
# early probe 404s from the ERPNext frontend catch-all; and during `compose up`
# Traefik briefly still holds the OLD container as the backend, so the top-level
# page can answer 200 while the new one is not serving yet. `/courier/health`
# exists only in courier.conf and returns a literal `ok`, so it is the one probe
# that distinguishes "our new container is serving" from both of those.
$healthUrl = $courierUrl + 'health'
$served = $false
foreach ($attempt in 1..8) {
    try {
        $health = Invoke-WebRequest -Uri $healthUrl -UseBasicParsing -TimeoutSec 15
        # PowerShell 5.1 hands back .Content as a Byte[] for text/plain under
        # -UseBasicParsing, not a string. Calling .Trim() on it throws, and a
        # catch-all then reports a type error as a network failure — which is
        # exactly how this check spent eight attempts "failing" against a server
        # that was answering 200 the whole time.
        $body = if ($health.Content -is [byte[]]) {
            [System.Text.Encoding]::UTF8.GetString($health.Content)
        }
        else {
            [string]$health.Content
        }
        if ($body.Trim() -eq 'ok') {
            Write-Info "Served by the courier-web container (attempt $attempt)"
            $served = $true
            break
        }
    }
    catch {
        if ($attempt -eq 8) {
            Write-Warn "Last health probe failed: $($_.Exception.Message)"
        }
    }
    if ($attempt -lt 8) { Start-Sleep -Seconds 5 }
}

if (-not $served) {
    Write-Warn "$healthUrl never answered 'ok'."
    Write-Warn 'Check the Traefik router: a `priority` label on this container would'
    Write-Warn 'REPLACE the length-based default and lose to the frontend catch-all.'
}
else {
    try {
        $page = Invoke-WebRequest -Uri $courierUrl -UseBasicParsing -TimeoutSec 30
        Write-Info "$courierUrl -> HTTP $($page.StatusCode)"
    }
    catch {
        Write-Warn "Health is up but $courierUrl failed: $($_.Exception.Message)"
    }
}

Write-Info 'Courier web deploy complete.'
