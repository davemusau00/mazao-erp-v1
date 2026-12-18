#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position=0)][ValidateSet('Inspect','Prepare','Activate')][string]$Action,
    [Parameter(Mandatory)][ValidateSet('Yako','Country')][string]$Deployment,
    [string]$CommitSha,
    [long]$RunId,
    [string]$EvidencePath,
    [string]$PreparedPath,
    [string]$CutoverPath,
    [string]$OutputPath,
    [string]$ApiArtifactZip,
    [string]$PwaArtifactZip,
    [switch]$ConfirmProductionActivation
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'MazaoReleaseEvidence.psm1') -DisableNameChecking -Force
$Deployment = if ($Deployment -eq 'Yako') { 'Yako' } else { 'Country' }
$spec = Get-MazaoDeploymentSpec $Deployment
$repository = 'davemusau00/mazao-erp-v1'
$server = 'administrator@38.247.142.209'
$sshOptions = @('-o','BatchMode=yes','-o','StrictHostKeyChecking=yes','-o','ConnectTimeout=15')
$repoRoot = Split-Path $PSScriptRoot -Parent
if ($Action -ne 'Prepare' -and ($ApiArtifactZip -or $PwaArtifactZip)) {
    throw 'Downloaded artifact parameters are accepted only by Prepare.'
}

function Get-RequiredPath([string]$Path, [string]$Label) {
    if ([string]::IsNullOrWhiteSpace($Path) -or -not [IO.Path]::IsPathRooted($Path)) {
        throw "Specify an absolute $Label path."
    }
    $full = [IO.Path]::GetFullPath($Path)
    $prefix = $repoRoot.TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar
    if ($full.Equals($repoRoot, [StringComparison]::OrdinalIgnoreCase) -or
        $full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw "$Label must be outside the Git checkout."
    }
    return $full
}

function Read-Record([string]$Path) {
    Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-MazaoJson
}

function Get-Sha256([string]$Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Save-Record([string]$Path, [object]$Record) {
    $bytes = [Text.Encoding]::UTF8.GetBytes(($Record | ConvertTo-Json -Depth 30) + [Environment]::NewLine)
    $file = [IO.File]::Open($Path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
    try { $file.Write($bytes, 0, $bytes.Length) } finally { $file.Dispose() }
}

function Invoke-RemoteHelper([string]$Helper, [hashtable]$Payload, [string]$Mode = '') {
    $json = $Payload | ConvertTo-Json -Depth 30 -Compress
    $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json))
    $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot $Helper))
    $command = if ($Mode) { "python3 - $Mode $encoded" } else { "python3 - $encoded" }
    $response = $source | & ssh @sshOptions $server $command
    if ($LASTEXITCODE -ne 0) { throw "VPS $Helper $Mode failed (exit $LASTEXITCODE)." }
    return ($response -join "`n")
}

function Get-LiveBaseline {
    $payload = @{
        deployment = $Deployment
        spec = $spec
        controlSql = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'production-control-totals.sql'))
        allowUnhealthy = $true
    }
    $snapshot = Invoke-RemoteHelper 'mazao-release-inspect.py' $payload | ConvertFrom-MazaoJson
    $snapshot | Add-Member -NotePropertyName serverCapturedAtUtc -NotePropertyValue $snapshot.capturedAtUtc
    $snapshot.capturedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
    return $snapshot
}

function Invoke-GitHubJson([string]$Endpoint) {
    $response = & gh api $Endpoint
    if ($LASTEXITCODE -ne 0) { throw "GitHub could not verify $Endpoint." }
    ($response -join "`n") | ConvertFrom-MazaoJson
}

function Get-CertifiedRun {
    if ($RunId -le 0) { throw 'Specify the GitHub Actions run ID via -RunId.' }
    $branch = Invoke-GitHubJson "repos/$repository/branches/main"
    if ($branch.commit.sha -cne $CommitSha -or $branch.protected -ne $true) {
        throw 'Release SHA is not the current protected main commit.'
    }
    $run = Invoke-GitHubJson "repos/$repository/actions/runs/$RunId"
    if ($run.path -cne '.github/workflows/ci.yml' -or $run.head_sha -cne $CommitSha -or
        $run.event -cne 'push' -or $run.head_branch -cne 'main' -or $run.conclusion -cne 'success' -or
        $run.status -cne 'completed' -or $run.head_repository.full_name -cne $repository) {
        throw 'The selected run is not the successful CI run for this push to main.'
    }
    $artifacts = (Invoke-GitHubJson "repos/$repository/actions/runs/$RunId/artifacts?per_page=100").artifacts
    $selected = [ordered]@{}
    foreach ($prefix in @('mazao-api-image','mazao-pwa','mazaoyako-pwa')) {
        $name = "$prefix-$CommitSha"
        $matches = @($artifacts | Where-Object { $_.name -ceq $name -and $_.expired -eq $false })
        if ($matches.Count -ne 1) { throw "Expected one unexpired artifact named $name." }
        $selected[$prefix] = [ordered]@{ id = $matches[0].id; digest = $matches[0].digest }
    }
    return $selected
}

function Get-CandidateLedger {
    $result = & python (Join-Path $PSScriptRoot 'mazao-release-ledger.py') $repoRoot $CommitSha
    if ($LASTEXITCODE -ne 0) { throw 'Could not read migration checksums from the candidate Git commit.' }
    return @(($result -join "`n") | ConvertFrom-MazaoJson)
}

function Get-PackageMetadata([string]$ApiPackage, [string]$PwaPackage, [object[]]$ExpectedMigrations) {
    $manifest = ConvertTo-Json -InputObject $ExpectedMigrations -Depth 4 -Compress
    $pwaPrefix = if ($Deployment -eq 'Yako') { 'mazaoyako-pwa' } else { 'mazao-pwa' }
    $apiDigest = $hostedArtifacts['mazao-api-image'].digest
    $pwaDigest = $hostedArtifacts[$pwaPrefix].digest
    $result = $manifest | & python (Join-Path $PSScriptRoot 'mazao-release-package.py') $Deployment $CommitSha $ApiPackage $PwaPackage $apiDigest $pwaDigest
    if ($LASTEXITCODE -ne 0) { throw 'Release package contents failed validation.' }
    ($result -join "`n") | ConvertFrom-MazaoJson
}

if ($Action -eq 'Inspect') {
    $out = Get-RequiredPath $OutputPath 'baseline output'
    if (Test-Path -LiteralPath $out) { throw 'Baseline output already exists.' }
    $snapshot = Get-LiveBaseline
    Save-Record $out $snapshot
    Write-Output "$Deployment baseline saved to $out"
    if (@($snapshot.inspectionWarnings).Count -gt 0) {
        throw "Inspection found release blockers. Review inspectionWarnings in $out."
    }
    Assert-MazaoBaseline $snapshot $Deployment
    return
}

Assert-MazaoSha $CommitSha Commit
$evidence = Read-Record (Get-RequiredPath $EvidencePath 'release evidence')
$verifiedEvidence = Assert-MazaoDeploymentEvidence $evidence $Deployment $CommitSha
$baseline = $verifiedEvidence.baseline
if ($Action -eq 'Activate' -and -not $ConfirmProductionActivation) { throw 'Activate requires -ConfirmProductionActivation.' }
$hostedArtifacts = Get-CertifiedRun
$expectedLedger = @(Get-CandidateLedger)
Assert-MazaoLedger $baseline.database.migrationLedger $expectedLedger

if ($Action -eq 'Prepare') {
    $out = Get-RequiredPath $OutputPath 'new preparation directory'
    if (Test-Path -LiteralPath $out) { throw 'Preparation directory already exists.' }
    New-Item -ItemType Directory -Path $out | Out-Null
    $pwaPrefix = if ($Deployment -eq 'Yako') { 'mazaoyako-pwa' } else { 'mazao-pwa' }
    $api = $hostedArtifacts['mazao-api-image']
    $pwa = $hostedArtifacts[$pwaPrefix]
    $archives = @()
    if ($ApiArtifactZip) { $archives += @('--api-archive', (Get-RequiredPath $ApiArtifactZip 'downloaded API artifact')) }
    if ($PwaArtifactZip) { $archives += @('--pwa-archive', (Get-RequiredPath $PwaArtifactZip 'downloaded PWA artifact')) }
    & python (Join-Path $PSScriptRoot 'mazao-release-artifacts.py') $out $Deployment $CommitSha $api.id $api.digest $pwa.id $pwa.digest @archives | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Release artifact download or digest verification failed.' }

    $apiName = if ($Deployment -eq 'Yako') { "api-$CommitSha.tar" } else { "api-$CommitSha.zip" }
    $apiPackage = Join-Path $out $apiName
    $pwaPackage = Join-Path $out "pwa-$CommitSha.tar.gz"
    $packageMetadata = Get-PackageMetadata $apiPackage $pwaPackage $expectedLedger
    $prepared = [ordered]@{
        schemaVersion = 1
        deployment = $Deployment
        commitSha = $CommitSha
        runId = $RunId
        hostedArtifacts = $hostedArtifacts
        apiSha256 = Get-Sha256 $apiPackage
        pwaSha256 = Get-Sha256 $pwaPackage
        apiImageIds = @($packageMetadata.apiImageIds)
        apiRootFsDiffIds = @($packageMetadata.apiRootFsDiffIds)
        pwaIndexSha256 = $packageMetadata.pwaIndexSha256
        pwaTreeSha256 = $packageMetadata.pwaTreeSha256
        guestIdentityDeferred = [bool]$verifiedEvidence.guestIdentityDeferred
    }
    if ($null -ne $verifiedEvidence.countryOnlyApproval) {
        $prepared.countryOnlyApprovalSha256 = $verifiedEvidence.countryOnlyApproval.sha256
    }
    Save-Record (Join-Path $out 'prepared.json') $prepared
    Write-Output "$Deployment $CommitSha prepared in $out"
    return
}

$preparedFile = Get-RequiredPath $PreparedPath 'prepared release'
$cutover = Read-Record (Get-RequiredPath $CutoverPath 'cutover record')
$cutoverPreparedChecksum = $cutover.preparedSha256
$prepared = Read-Record $preparedFile
if ((Get-FileHash -LiteralPath $preparedFile -Algorithm SHA256).Hash.ToLowerInvariant() -cne $cutoverPreparedChecksum) {
    throw 'Prepared record checksum differs from the approved cutover record.'
}
if ($prepared.schemaVersion -ne 1 -or $prepared.deployment -cne $Deployment -or
    $prepared.commitSha -cne $CommitSha -or $prepared.runId -ne $RunId) {
    throw 'Prepared release does not match the chosen target and workflow.'
}
if (($prepared.guestIdentityDeferred -eq $true) -ne ([bool]$verifiedEvidence.guestIdentityDeferred)) {
    throw 'Prepared guest identity deferral differs from verified release evidence.'
}
foreach ($name in $hostedArtifacts.Keys) {
    $expected = $hostedArtifacts[$name]
    $actual = Get-MazaoField $prepared.hostedArtifacts $name
    if ($actual.id -ne $expected.id -or $actual.digest -cne $expected.digest) {
        throw "GitHub artifact identity or digest changed for $name."
    }
}

$finalBaselinePath = Get-RequiredPath $cutover.finalBaseline.path 'final baseline'
$finalBaselineSha = Get-Sha256 $finalBaselinePath
if ($cutover.finalBaseline.sha256 -cne $finalBaselineSha) { throw 'Final baseline file checksum mismatch.' }
$finalBaseline = Read-Record $finalBaselinePath
Assert-MazaoBaseline $finalBaseline $Deployment
Assert-MazaoCutoverEvidence $cutover $Deployment $CommitSha $finalBaselineSha $finalBaseline ([bool]$verifiedEvidence.guestIdentityDeferred)
Assert-MazaoCutoverApproval $verifiedEvidence.countryOnlyApproval $prepared $cutover
Assert-MazaoFreshTimestamp $finalBaseline.capturedAtUtc 'Final baseline' 2 | Out-Null
if ([DateTimeOffset]$finalBaseline.capturedAtUtc -lt [DateTimeOffset]$cutover.writesPausedAtUtc -or
    [DateTimeOffset]$finalBaseline.capturedAtUtc -gt [DateTimeOffset]$cutover.finalCheckpoint.createdAtUtc) {
    throw 'The final baseline must be captured between pausing writes and taking the checkpoint.'
}
Assert-MazaoLedger $finalBaseline.database.migrationLedger $expectedLedger
Assert-MazaoContinuity $baseline $finalBaseline $Deployment -BeforeCutover

$localDir = Split-Path -Parent $preparedFile
$apiSuffix = if ($Deployment -eq 'Yako') { 'tar' } else { 'zip' }
$apiPackage = Join-Path $localDir "api-$CommitSha.$apiSuffix"
$pwaPackage = Join-Path $localDir "pwa-$CommitSha.tar.gz"
if ((Get-Sha256 $apiPackage) -cne $prepared.apiSha256 -or (Get-Sha256 $pwaPackage) -cne $prepared.pwaSha256) {
    throw 'Release package checksum differs from the preparation record.'
}

$packageMetadata = Get-PackageMetadata $apiPackage $pwaPackage $expectedLedger
foreach ($key in @('pwaIndexSha256','pwaTreeSha256')) {
    if ((Get-MazaoField $packageMetadata $key) -cne (Get-MazaoField $prepared $key)) {
        throw "Package content differs from preparation metadata for $key."
    }
}

if ((@($packageMetadata.apiImageIds) -join ',') -cne (@($prepared.apiImageIds) -join ',')) {
    throw 'Package image IDs differ from the preparation metadata.'
}

if ((@($packageMetadata.apiRootFsDiffIds) -join ',') -cne (@($prepared.apiRootFsDiffIds) -join ',')) {
    throw 'Package root filesystem differs from preparation metadata.'
}

$out = Get-RequiredPath $OutputPath 'activation observation'
if (Test-Path -LiteralPath $out) { throw 'Activation observation path already exists.' }
if (-not (Test-Path -LiteralPath (Split-Path -Parent $out) -PathType Container)) {
    throw 'Create the activation observation parent directory before proceeding.'
}

$scriptName = if ($Deployment -eq 'Yako') { 'mazaoyako/activate-release.sh' } else { 'activate-release.sh' }
$reviewedScript = Join-Path $PSScriptRoot $scriptName
$scriptHash = Get-Sha256 $reviewedScript
$remoteScript = $cutover.activationScript.path
$installed = @($finalBaseline.activationScripts | Where-Object { $_.path -ceq $remoteScript -and $_.sha256 -ceq $scriptHash })
if ($installed.Count -ne 1 -or $cutover.activationScript.sha256 -cne $scriptHash) {
    throw 'The final baseline does not identify the reviewed activation script installed on the VPS.'
}

$payload = @{
    deployment = $Deployment
    commitSha = $CommitSha
    apiSha256 = $prepared.apiSha256
    pwaSha256 = $prepared.pwaSha256
    activationScriptPath = $remoteScript
    activationScriptSha256 = $scriptHash
    stagingNonce = [guid]::NewGuid().ToString('N')
    expectedDatabaseContainer = $finalBaseline.database.containerId
    expectedDatabaseSystemId = $finalBaseline.database.systemIdentifier
    expectedApiContainer = $finalBaseline.api.containerId
    expectedPreviousApiImageId = $finalBaseline.api.imageId
    expectedStaticTarget = $finalBaseline.static.currentTarget
    expectedComposeSha256 = $finalBaseline.host.composeSha256
    expectedEnvironmentSha256 = $finalBaseline.host.environmentSha256
    expectedDatabaseLedger = @($finalBaseline.database.migrationLedger)
    expectedApiRootFsDiffIds = @($prepared.apiRootFsDiffIds)
    expectedApiImageIds = @($prepared.apiImageIds)
    recoveryMode = (Get-MazaoField $evidence.rehearsals $Deployment).recoveryMode
    guestIdentityDeferred = [bool]$verifiedEvidence.guestIdentityDeferred
}
$fresh = Get-LiveBaseline
Assert-MazaoContinuity $finalBaseline $fresh $Deployment
Invoke-RemoteHelper 'mazao-release-remote.py' $payload 'preflight' | Out-Null

$phrase = Get-MazaoConfirmationPhrase $Deployment $CommitSha
Write-Host "Target $($spec.Origin), DB $($spec.Database), volume $($spec.Volume), GitHub run $RunId."
if ((Read-Host "Type $phrase to activate") -cne $phrase) { throw 'Activation confirmation did not match.' }
Assert-MazaoCutoverEvidence $cutover $Deployment $CommitSha $finalBaselineSha $finalBaseline ([bool]$verifiedEvidence.guestIdentityDeferred)
Invoke-RemoteHelper 'mazao-release-remote.py' $payload 'stage-dir' | Out-Null
$stagePath = "/srv/$($spec.Project)/incoming/.orchestrator-$CommitSha-$($payload.stagingNonce)"
& scp @sshOptions $apiPackage "$($server):$stagePath/api.part"
if ($LASTEXITCODE -ne 0) { throw 'API upload did not finish. Inspect staged files before retrying.' }
& scp @sshOptions $pwaPackage "$($server):$stagePath/pwa.part"
if ($LASTEXITCODE -ne 0) { throw 'PWA upload did not finish. Inspect staged files before retrying.' }

try {
    $fresh = Get-LiveBaseline
    Assert-MazaoContinuity $finalBaseline $fresh $Deployment
    Assert-MazaoCutoverEvidence $cutover $Deployment $CommitSha $finalBaselineSha $finalBaseline ([bool]$verifiedEvidence.guestIdentityDeferred)
    if ($null -ne $verifiedEvidence.countryOnlyApproval) {
        $verifiedEvidence = Assert-MazaoDeploymentEvidence $evidence $Deployment $CommitSha
        Assert-MazaoCutoverApproval $verifiedEvidence.countryOnlyApproval $prepared $cutover
    }
    Get-CertifiedRun | Out-Null
    $activationOutput = Invoke-RemoteHelper 'mazao-release-remote.py' $payload 'activate'
    $activationOutput | Write-Output
    $imageMarkers = [regex]::Matches($activationOutput, '(?m)^MAZAO_VERIFIED_RUNTIME_IMAGE=(sha256:[a-f0-9]{64})\r?$')
    if ($imageMarkers.Count -ne 1) { throw 'Activation did not identify the verified runtime image.' }
    $activatedImageId = $imageMarkers[0].Groups[1].Value
} catch {
    $failure = $_
    try { Save-Record $out (Get-LiveBaseline) }
    catch { Write-Warning "Could not capture state after the failed attempt: $_" }
    throw "Activation result requires operator review. Keep writes paused and inspect deployment state before any retry. $failure"
}

$after = Get-LiveBaseline
Save-Record $out $after
Assert-MazaoContinuity $finalBaseline $after $Deployment -AfterActivation
Assert-MazaoLedger $after.database.migrationLedger $expectedLedger -Exact
if ($after.api.sourceSha -cne $CommitSha -or $after.static.currentTarget -cne "$($spec.StaticRoot)/$CommitSha" -or
    $after.api.imageId -cne $activatedImageId -or $after.static.indexSha256 -cne $prepared.pwaIndexSha256 -or
    $after.static.treeSha256 -cne $prepared.pwaTreeSha256) {
    throw 'Running API or PWA failed release identity checks. Keep writes paused.'
}
Write-Output "$Deployment technical checks passed. Keep writes paused until authenticated business acceptance is recorded in the release record."
