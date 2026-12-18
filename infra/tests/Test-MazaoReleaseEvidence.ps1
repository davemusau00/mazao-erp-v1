#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'MazaoReleaseEvidence.psm1') -Force -DisableNameChecking

function Assert-Rejected([scriptblock]$Check, [string]$ExpectedError) {
    try {
        & $Check | Out-Null
    } catch {
        if ($_.Exception.Message -notlike "*$ExpectedError*") { throw }
        return
    }
    throw "The evidence check accepted $ExpectedError."
}

$hash = 'a' * 64
$commit = 'b' * 40
$now = [DateTimeOffset]::UtcNow
Assert-MazaoFreshTimestamp $now 'Fixture timestamp' 1 | Out-Null
Assert-MazaoFreshTimestamp $now.UtcDateTime 'Fixture timestamp' 1 | Out-Null
Assert-Rejected { Assert-MazaoFreshTimestamp $now.DateTime 'Fixture timestamp' 1 } 'requires a timestamp with a UTC offset'
$ledger = @([pscustomobject]@{ version = '001_initial'; checksum = $hash })
$candidate = $ledger + [pscustomobject]@{ version = '002_added'; checksum = 'c' * 64 }
Assert-MazaoLedger $ledger $candidate
Assert-MazaoLedger $candidate $candidate -Exact
Assert-Rejected { Assert-MazaoLedger $ledger $candidate -Exact } 'ledger length'
Assert-Rejected { Assert-MazaoLedger @(@{ version = '001_other'; checksum = $hash }) $candidate } 'name/checksum mismatch'
Assert-Rejected { Assert-MazaoLedger @(@{ version = '001_initial'; checksum = 'd' * 64 }) $candidate } 'name/checksum mismatch'

$temp = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
New-Item -Path $temp -ItemType Directory | Out-Null
try {
    $spec = Get-MazaoDeploymentSpec Yako
    $snapshot = [ordered]@{
        schemaVersion = 1
        capturedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
        deployment = 'Yako'
        identity = $spec
        inspectionWarnings = @()
        api = @{
            healthy = $true
            containerId = $hash
            sourceSha = $commit
            hostBinding = '127.0.0.1:4102'
            imageId = "sha256:$hash"
        }
        database = @{
            healthy = $true
            name = 'mazaoyako'
            containerId = $hash
            systemIdentifier = '1234567891234567891'
            volumeName = 'mazaoyako-postgres-data'
            volumeCreatedAt = '2026-01-01T00:00:00Z'
            migrationLedger = $ledger
            imageId = "sha256:$hash"
        }
        static = @{
            isSymlink = $true
            indexSha256 = $hash
            treeSha256 = $hash
            currentTarget = "$($spec.StaticRoot)/$commit"
        }
        host = @{
            nginxConfigValid = $true
            nginxConfigSha256 = $hash
            composeSha256 = $hash
            environmentSha256 = $hash
            diskAvailableBytes = 200
        }
        businessControls = @{
            balancedJournals = $true
            stockLedgerReconciled = $true
            accountsReconciled = $true
            sha256 = $hash
        }
        containers = @(@{ name = 'mazaoyako-db-1' }, @{ name = 'mazaoyako-api-1' })
        nginxSiteHashes = @{ 'mazaoyako' = $hash }
    }
    $baselinePath = Join-Path $temp 'baseline.json'
    $snapshotJson = $snapshot | ConvertTo-Json -Depth 10
    $snapshotJson | Set-Content -LiteralPath $baselinePath -Encoding UTF8
    $baselineRef = @{
        path = $baselinePath
        sha256 = (Get-FileHash -LiteralPath $baselinePath).Hash.ToLowerInvariant()
    }
    $backup = @{
        deployment = 'Yako'
        database = 'mazaoyako'
        systemIdentifier = $snapshot.database.systemIdentifier
        volumeName = $snapshot.database.volumeName
        migrationLedger = $ledger
        sha256 = $hash
        businessControlsSha256 = $hash
        completedAtUtc = [DateTimeOffset]::UtcNow.AddMinutes(-5).ToString('o')
        restoreEvidenceReference = 'fixture restore'
        objectVersion = 'fixture backup'
        encryptedOffHost = $true
        restoreVerified = $true
        configurationRecoveryVerified = $true
        identityKeysRecoveryVerified = $true
        financialIntegrityVerified = $true
        inventoryIntegrityVerified = $true
    }
    $rehearsal = @{
        deployment = 'Yako'
        commitSha = $commit
        backupSha256 = $hash
        businessControlsSha256 = $hash
        completedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
        isolatedEnvironment = 'fixture environment'
        acceptanceEvidenceReference = 'fixture acceptance'
        rollbackEvidenceReference = 'fixture rollback'
        recoveryMode = 'compatible-rollback'
        previousApiCompatible = $true
        previousApiImageId = $snapshot.api.imageId
        previousApiSourceSha = $snapshot.api.sourceSha
        previousComposeSha256 = $snapshot.host.composeSha256
        previousEnvironmentSha256 = $snapshot.host.environmentSha256
        migrationRerunPassed = $true
        migrationChecksumsMatched = $true
        authenticatedBrowserAcceptancePassed = $true
        businessControlsMatched = $true
        recoveryProcedurePassed = $true
    }
    $evidence = @{
        schemaVersion = 1
        commitSha = $commit
        baselines = @{ Yako = $baselineRef }
        recovery = @{ Yako = $backup }
        rehearsals = @{ Yako = $rehearsal }
    } | ConvertTo-Json -Depth 8 | ConvertFrom-MazaoJson
    $baseline = (Assert-MazaoDeploymentEvidence $evidence Yako $commit).baseline
    Assert-Rejected { Assert-MazaoBaseline $baseline Country } 'does not identify the target'
    $evidence.recovery.Yako.restoreVerified = $false
    Assert-Rejected { Assert-MazaoDeploymentEvidence $evidence Yako $commit } 'restoreVerified'
    $evidence.recovery.Yako.restoreVerified = $true
    $evidence.recovery.Yako.volumeName = 'mazao-postgres-data'
    Assert-Rejected { Assert-MazaoDeploymentEvidence $evidence Yako $commit } 'database identity mismatch'
    $evidence.recovery.Yako.volumeName = 'mazaoyako-postgres-data'
    $evidence.rehearsals.Yako.previousApiImageId = 'sha256:' + ('f' * 64)
    Assert-Rejected { Assert-MazaoDeploymentEvidence $evidence Yako $commit } 'Tested rollback application'
    $evidence.rehearsals.Yako.previousApiImageId = $baseline.api.imageId
    $evidence.rehearsals.Yako.previousApiCompatible = $false
    Assert-Rejected { Assert-MazaoDeploymentEvidence $evidence Yako $commit } 'previousApiCompatible'
    $evidence.rehearsals.Yako.recoveryMode = 'forward-recovery'
    Assert-MazaoDeploymentEvidence $evidence Yako $commit | Out-Null

    $after = $snapshotJson | ConvertFrom-MazaoJson
    Assert-MazaoContinuity $baseline $after Yako
    $after.host.environmentSha256 = 'c' * 64
    Assert-Rejected { Assert-MazaoContinuity $baseline $after Yako } 'environmentSha256 changed'
    $after.host.environmentSha256 = $hash
    $after.database.systemIdentifier = '2234567891234567891'
    Assert-Rejected { Assert-MazaoContinuity $baseline $after Yako } 'systemIdentifier'
    $after.database.systemIdentifier = $baseline.database.systemIdentifier
    $after.businessControls.sha256 = 'c' * 64
    Assert-Rejected { Assert-MazaoContinuity $baseline $after Yako } 'Business control totals changed'

    $cutover = [pscustomobject]@{
        schemaVersion = 1
        deployment = 'Yako'
        commitSha = $commit
        operator = 'fixture operator'
        changeReference = 'fixture change'
        writesPaused = $true
        writesPausedAtUtc = $now.AddMinutes(-3).ToString('o')
        browserQueuesDrained = $true
        pendingCommands = 0
        drainEvidenceReference = 'fixture queue'
        capturedAtUtc = $now.ToString('o')
        finalBaseline = @{ sha256 = $hash }
        finalCheckpoint = @{
            complete = $true
            encryptedOffHost = $true
            sha256 = $hash
            objectVersion = 'fixture checkpoint'
            createdAtUtc = $now.AddMinutes(-1).ToString('o')
            systemIdentifier = $baseline.database.systemIdentifier
            volumeName = $baseline.database.volumeName
            migrationLedger = $ledger
            businessControlsSha256 = $hash
        }
    }
    Assert-MazaoCutoverEvidence $cutover Yako $commit $hash $baseline
    $cutover.finalCheckpoint.businessControlsSha256 = 'c' * 64
    Assert-Rejected { Assert-MazaoCutoverEvidence $cutover Yako $commit $hash $baseline } 'Final checkpoint business controls differ'
    $cutover.finalCheckpoint.businessControlsSha256 = $hash
    $cutover.finalCheckpoint.migrationLedger = $candidate
    Assert-Rejected { Assert-MazaoCutoverEvidence $cutover Yako $commit $hash $baseline } 'ledger length'

    $country = $snapshotJson | ConvertFrom-MazaoJson
    $countrySpec = Get-MazaoDeploymentSpec Country
    $country.deployment = 'Country'
    $country.identity = $countrySpec
    $country.api.hostBinding = '127.0.0.1:4101'
    $country.database.name = 'mazao'
    $country.database.volumeName = 'mazao-postgres-data'
    $country.static.currentTarget = "$($countrySpec.StaticRoot)/$commit"
    $countryPath = Join-Path $temp 'country.json'
    $country | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $countryPath -Encoding UTF8
    $countryRef = @{
        path = $countryPath
        sha256 = (Get-FileHash -LiteralPath $countryPath).Hash.ToLowerInvariant()
    }
    $backup.deployment = 'Country'
    $backup.database = 'mazao'
    $backup.volumeName = $countrySpec.Volume
    $rehearsal.deployment = 'Country'
    $yakoAcceptancePath = Join-Path $temp 'yako-acceptance.json'
    @{
        deployment = 'Yako'
        commitSha = $commit
        accepted = $true
        acceptedAtUtc = [DateTimeOffset]::UtcNow.AddMinutes(-5).ToString('o')
        acceptedBy = 'fixture operator'
        releaseEvidenceReference = 'fixture release'
        authenticatedBusinessAcceptancePassed = $true
    } | ConvertTo-Json | Set-Content -LiteralPath $yakoAcceptancePath -Encoding UTF8
    $countryEvidence = @{
        schemaVersion = 1
        commitSha = $commit
        baselines = @{ Country = $countryRef }
        recovery = @{ Country = $backup }
        rehearsals = @{ Country = $rehearsal }
        yakoAcceptance = @{
            path = $yakoAcceptancePath
            sha256 = (Get-FileHash -LiteralPath $yakoAcceptancePath).Hash.ToLowerInvariant()
        }
        countryApproval = @{
            approved = $true
            approvedAtUtc = [DateTimeOffset]::UtcNow.AddMinutes(-10).ToString('o')
            approvedBy = 'fixture owner'
            changeReference = 'fixture change'
            commitSha = $commit
        }
    } | ConvertTo-Json -Depth 8 | ConvertFrom-MazaoJson
    Assert-Rejected { Assert-MazaoDeploymentEvidence $countryEvidence Country $commit } 'subsequent Country approval'
    $countryEvidence.countryApproval.approvedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
    Assert-MazaoDeploymentEvidence $countryEvidence Country $commit | Out-Null

    $countryOnlyEvidence = @{
        schemaVersion = 1
        commitSha = $commit
        baselines = @{ Country = $countryRef }
        recovery = @{ Country = $backup }
        rehearsals = @{ Country = $rehearsal }
    }
    $countryOnlyApprovalPath = Join-Path $temp 'country-only-approval.json'
    $ownerApproval = [ordered]@{
        schemaVersion = 1
        deployment = 'Country'
        commitSha = $commit
        approved = $true
        approvedBy = 'fixture owner'
        approvedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
        changeReference = 'fixture Country change'
        backupSha256 = $backup.sha256
        acceptanceEvidenceReference = $rehearsal.acceptanceEvidenceReference
    }
    function Set-CountryOnlyApproval {
        $ownerApproval | ConvertTo-Json | Set-Content -LiteralPath $countryOnlyApprovalPath -Encoding UTF8
        $countryOnlyEvidence.countryOnlyApproval = @{
            path = $countryOnlyApprovalPath
            sha256 = (Get-FileHash -LiteralPath $countryOnlyApprovalPath -Algorithm SHA256).Hash.ToLowerInvariant()
        }
    }
    Set-CountryOnlyApproval
    $verifiedCountry = Assert-MazaoDeploymentEvidence $countryOnlyEvidence Country $commit
    $prepared = @{ countryOnlyApprovalSha256 = $verifiedCountry.countryOnlyApproval.sha256 }
    $countryCutover = @{ changeReference = $ownerApproval.changeReference }
    Assert-MazaoCutoverApproval $verifiedCountry.countryOnlyApproval $prepared $countryCutover
    Assert-MazaoCutoverApproval $null @{} $countryCutover
    Assert-Rejected { Assert-MazaoCutoverApproval $null $prepared $countryCutover } 'approval used during preparation'
    Assert-Rejected { Assert-MazaoCutoverApproval $verifiedCountry.countryOnlyApproval @{} $countryCutover } 'approval used during preparation'
    Assert-Rejected { Assert-MazaoCutoverApproval $verifiedCountry.countryOnlyApproval $prepared @{ changeReference = 'another change' } } 'change reference differs'
    Assert-Rejected { Assert-MazaoDeploymentEvidence $countryOnlyEvidence Yako $commit } 'applies to Country only'

    $countryOnlyEvidence.yakoAcceptance = $countryEvidence.yakoAcceptance
    Assert-Rejected { Assert-MazaoDeploymentEvidence $countryOnlyEvidence Country $commit } 'one Country approval path'
    $countryOnlyEvidence.Remove('yakoAcceptance')
    $countryOnlyEvidence.countryOnlyApproval.sha256 = 'c' * 64
    Assert-Rejected { Assert-MazaoDeploymentEvidence $countryOnlyEvidence Country $commit } 'checksum mismatch'
    foreach ($case in @(
        @{ key = 'deployment'; value = 'Yako'; error = 'exact Country release' },
        @{ key = 'commitSha'; value = 'c' * 40; error = 'exact Country release' },
        @{ key = 'backupSha256'; value = 'c' * 64; error = 'exact Country release' },
        @{ key = 'acceptanceEvidenceReference'; value = 'different acceptance'; error = 'exact Country release' },
        @{ key = 'approvedAtUtc'; value = $now.AddMinutes(-10).ToString('o'); error = 'follow its rehearsal' },
        @{ key = 'approvedAtUtc'; value = $now.AddDays(-8).ToString('o'); error = 'stale' },
        @{ key = 'approved'; value = $false; error = 'Required evidence failed: approved' }
    )) {
        $original = $ownerApproval[$case.key]
        $ownerApproval[$case.key] = $case.value
        Set-CountryOnlyApproval
        Assert-Rejected { Assert-MazaoDeploymentEvidence $countryOnlyEvidence Country $commit } $case.error
        $ownerApproval[$case.key] = $original
    }
    Set-CountryOnlyApproval
    $backup.restoreVerified = $false
    Assert-Rejected { Assert-MazaoDeploymentEvidence $countryOnlyEvidence Country $commit } 'restoreVerified'
    $backup.restoreVerified = $true
    $rehearsal.recoveryProcedurePassed = $false
    Assert-Rejected { Assert-MazaoDeploymentEvidence $countryOnlyEvidence Country $commit } 'recoveryProcedurePassed'
    $rehearsal.recoveryProcedurePassed = $true
    Assert-MazaoDeploymentEvidence $countryOnlyEvidence Country $commit | Out-Null

    $countryOnlyEvidence.guestIdentityDeferred = $true
    $backup.identityKeysRecoveryVerified = $false
    $backup.guestIdentityKeysNotApplicable = $true
    $rehearsal.guestIdentityOperationsDeferred = $true
    $rehearsal.guestIdentityRowsVerifiedZero = $true
    $ownerApproval.guestIdentityDeferred = $true
    Set-CountryOnlyApproval
    $verifiedDeferredCountry = Assert-MazaoDeploymentEvidence $countryOnlyEvidence Country $commit
    $deferredPrepared = @{
        countryOnlyApprovalSha256 = $verifiedDeferredCountry.countryOnlyApproval.sha256
        guestIdentityDeferred = $true
    }
    $deferredApproval = @{
        changeReference = $ownerApproval.changeReference
        guestIdentityDeferred = $true
    }
    Assert-MazaoCutoverApproval $verifiedDeferredCountry.countryOnlyApproval $deferredPrepared $deferredApproval
    Assert-Rejected { Assert-MazaoCutoverApproval $verifiedDeferredCountry.countryOnlyApproval $deferredPrepared @{ changeReference = $ownerApproval.changeReference } } 'deferral differs'

    $deferredCutover = $cutover | ConvertTo-Json -Depth 10 | ConvertFrom-MazaoJson
    $deferredCutover.deployment = 'Country'
    $deferredCutover | Add-Member -NotePropertyName guestIdentityDeferred -NotePropertyValue $true
    $deferredCutover.finalBaseline.sha256 = $countryRef.sha256
    $deferredCutover.finalCheckpoint.systemIdentifier = $country.database.systemIdentifier
    $deferredCutover.finalCheckpoint.volumeName = $country.database.volumeName
    $deferredCutover.finalCheckpoint.migrationLedger = $ledger
    Assert-MazaoCutoverEvidence $deferredCutover Country $commit $countryRef.sha256 $country $true
    Assert-Rejected { Assert-MazaoCutoverEvidence $deferredCutover Country $commit $countryRef.sha256 $country } 'differs from the approved release'
    $deferredCutover.guestIdentityDeferred = $false
    Assert-Rejected { Assert-MazaoCutoverEvidence $deferredCutover Country $commit $countryRef.sha256 $country $true } 'differs from the approved release'
    $deferredCutover.guestIdentityDeferred = $true

    $backup.guestIdentityKeysNotApplicable = $false
    Assert-Rejected { Assert-MazaoDeploymentEvidence $countryOnlyEvidence Country $commit } 'guestIdentityKeysNotApplicable'
    $backup.guestIdentityKeysNotApplicable = $true
    $rehearsal.guestIdentityRowsVerifiedZero = $false
    Assert-Rejected { Assert-MazaoDeploymentEvidence $countryOnlyEvidence Country $commit } 'guestIdentityRowsVerifiedZero'
    $rehearsal.guestIdentityRowsVerifiedZero = $true
    $ownerApproval.guestIdentityDeferred = $false
    Set-CountryOnlyApproval
    Assert-Rejected { Assert-MazaoDeploymentEvidence $countryOnlyEvidence Country $commit } 'explicitly match the guest identity deferral'

    Write-Output 'Release evidence checks passed.'
} finally {
    foreach ($file in Get-ChildItem -LiteralPath $temp -File) {
        Remove-Item -LiteralPath $file.FullName
    }
    Remove-Item -LiteralPath $temp
}
