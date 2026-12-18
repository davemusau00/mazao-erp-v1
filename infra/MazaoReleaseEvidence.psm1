Set-StrictMode -Version Latest

function ConvertFrom-MazaoJson {
    param([Parameter(Mandatory, ValueFromPipeline)][string]$InputObject)
    process {
        if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) {
            ConvertFrom-Json -InputObject $InputObject -DateKind String
        } else {
            ConvertFrom-Json -InputObject $InputObject
        }
    }
}

function Get-MazaoDeploymentSpec {
    param([Parameter(Mandatory)][ValidateSet('Country','Yako')][string]$Deployment)
    if ($Deployment -eq 'Yako') {
        $project = 'mazaoyako'
        $origin = 'mazaoyako.co.ke'
        $port = 4102
    } else {
        $project = 'mazao'
        $origin = 'country.mazaoyako.co.ke'
        $port = 4101
    }
    @{
        Origin = $origin
        Project = $project
        Database = $project
        Volume = "$project-postgres-data"
        ApiPort = $port
        StaticCurrent = "/var/www/$project/current"
        StaticRoot = "/var/www/$project/releases"
        ApiContainer = "$project-api-1"
        DatabaseContainer = "$project-db-1"
    }
}

function Get-MazaoField($Object, [string]$Name) {
    if ($Object -is [System.Collections.IDictionary]) { return $Object[$Name] }
    if ($null -ne $Object) {
        $field = $Object.PSObject.Properties[$Name]
        if ($null -ne $field) { return $field.Value }
    }
}

function Assert-MazaoSha([string]$Value, [ValidateSet('Commit','Sha256')][string]$Kind = 'Sha256') {
    $pattern = if ($Kind -eq 'Commit') { '^[a-f0-9]{40}$' } else { '^[a-f0-9]{64}$' }
    if ($Value -cnotmatch $pattern) { throw "Invalid $Kind value." }
}

function Assert-Flags($Record, [string[]]$Names) {
    foreach ($name in $Names) {
        $value = Get-MazaoField $Record $name
        if ($value -isnot [bool] -or -not $value) { throw "Required evidence failed: $name." }
    }
}

function Assert-Text($Record, [string[]]$Names) {
    foreach ($name in $Names) {
        $value = Get-MazaoField $Record $name
        if ($value -isnot [string] -or [string]::IsNullOrWhiteSpace($value)) {
            throw "Missing evidence field: $name."
        }
    }
}

function Get-MazaoConfirmationPhrase([string]$Deployment, [string]$CommitSha) {
    Assert-MazaoSha $CommitSha Commit
    "ACTIVATE $($Deployment.ToUpperInvariant()) $CommitSha"
}

function Assert-MazaoFreshTimestamp($Value, [string]$Description, [int]$MaxAgeHours) {
    # PowerShell versions differ in whether ConvertFrom-Json converts ISO timestamps.
    if ($Value -is [DateTimeOffset] -or ($Value -is [DateTime] -and $Value.Kind -ne [DateTimeKind]::Unspecified)) {
        $stamp = [DateTimeOffset]$Value
    } elseif ($Value -is [string] -and $Value -match '(?:Z|[+-]\d\d:\d\d)$') {
        $stamp = [DateTimeOffset]::Parse($Value, [Globalization.CultureInfo]::InvariantCulture)
    } else {
        throw "$Description requires a timestamp with a UTC offset."
    }
    $age = [DateTimeOffset]::UtcNow - $stamp
    if ($age.TotalHours -gt $MaxAgeHours -or $age.TotalMinutes -lt -5) { throw "$Description is stale or in the future." }
    return $stamp
}

function Read-VerifiedRecord($Reference) {
    Assert-Text $Reference @('path','sha256')
    Assert-MazaoSha $Reference.sha256
    if (-not [IO.Path]::IsPathRooted($Reference.path)) { throw 'Evidence file paths must be absolute.' }
    $bytes = [IO.File]::ReadAllBytes($Reference.path)
    $algorithm = [Security.Cryptography.SHA256]::Create()
    try {
        $digest = [BitConverter]::ToString($algorithm.ComputeHash($bytes)).Replace('-', '').ToLowerInvariant()
    } finally {
        $algorithm.Dispose()
    }
    if ($digest -cne $Reference.sha256) { throw 'Evidence file checksum mismatch.' }
    [Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xFEFF) | ConvertFrom-MazaoJson
}

function Assert-MazaoBaseline($Baseline, [string]$Deployment) {
    $spec = Get-MazaoDeploymentSpec $Deployment
    if ($Baseline.schemaVersion -ne 1 -or $Baseline.deployment -cne $Deployment -or
        @($Baseline.inspectionWarnings).Count -ne 0) { throw 'Deployment snapshot has warnings or does not identify the target.' }
    foreach ($key in $spec.Keys) {
        if ([string](Get-MazaoField $Baseline.identity $key) -cne [string]$spec[$key]) {
            throw "Deployment snapshot identity mismatch for $key."
        }
    }
    Assert-Flags $Baseline.api @('healthy')
    Assert-Flags $Baseline.database @('healthy')
    Assert-Flags $Baseline.static @('isSymlink')
    Assert-Flags $Baseline.host @('nginxConfigValid')
    Assert-Flags $Baseline.businessControls @('balancedJournals','stockLedgerReconciled','accountsReconciled')
    foreach ($id in @($Baseline.api.containerId,$Baseline.database.containerId,$Baseline.static.indexSha256,
        $Baseline.static.treeSha256,$Baseline.host.composeSha256,$Baseline.host.environmentSha256,
        $Baseline.host.nginxConfigSha256,$Baseline.businessControls.sha256)) {
        Assert-MazaoSha $id
    }
    Assert-MazaoSha $Baseline.api.sourceSha Commit
    if ($Baseline.api.imageId -cnotmatch '^sha256:[a-f0-9]{64}$') { throw 'API image ID is invalid.' }
    Assert-Text $Baseline.database @('volumeCreatedAt')
    if ($Baseline.database.systemIdentifier -notmatch '^\d{16,22}$' -or
        $Baseline.database.name -cne $spec.Database -or $Baseline.database.volumeName -cne $spec.Volume -or
        $Baseline.api.hostBinding -cne "127.0.0.1:$($spec.ApiPort)" -or
        $Baseline.static.currentTarget -cne "$($spec.StaticRoot)/$($Baseline.api.sourceSha)" -or
        $Baseline.host.diskAvailableBytes -le 0 -or @($Baseline.database.migrationLedger).Count -eq 0 -or
        @($Baseline.containers).Count -lt 2 -or @($Baseline.nginxSiteHashes.PSObject.Properties).Count -eq 0) {
        throw 'Deployment snapshot is missing required identity or continuity evidence.'
    }
}

function Assert-MazaoLedger($Actual, $Expected, [switch]$Exact) {
    $applied = @($Actual)
    $candidate = @($Expected)
    if ($applied.Count -eq 0 -or $applied.Count -gt $candidate.Count -or ($Exact -and $applied.Count -ne $candidate.Count)) {
        throw 'Migration ledger length differs from the expected release.'
    }
    for ($i = 0; $i -lt $applied.Count; $i++) {
        if ($applied[$i].version -cne $candidate[$i].version -or $applied[$i].checksum -cne $candidate[$i].checksum) {
            throw "Migration name/checksum mismatch at position $($i + 1)."
        }
        Assert-MazaoSha $applied[$i].checksum
    }
}

function Assert-MazaoContinuity($Before, $After, [string]$Deployment, [switch]$BeforeCutover, [switch]$AfterActivation) {
    Assert-MazaoBaseline $Before $Deployment
    Assert-MazaoBaseline $After $Deployment
    $spec = Get-MazaoDeploymentSpec $Deployment
    foreach ($key in @('containerId','systemIdentifier','volumeName','volumeCreatedAt','imageId')) {
        if ((Get-MazaoField $Before.database $key) -cne (Get-MazaoField $After.database $key)) {
            throw "Database continuity failed for $key."
        }
    }
    foreach ($key in @('composeSha256','environmentSha256','nginxConfigSha256')) {
        if ((Get-MazaoField $Before.host $key) -cne (Get-MazaoField $After.host $key)) { throw "$key changed." }
    }
    if (-not $BeforeCutover -and $Before.businessControls.sha256 -cne $After.businessControls.sha256) {
        throw 'Business control totals changed after the final checkpoint.'
    }
    $beforeNeighbors = @($Before.containers | Where-Object { $_.name -cne $spec.ApiContainer })
    $afterNeighbors = @($After.containers | Where-Object { $_.name -cne $spec.ApiContainer })
    if (($beforeNeighbors | ConvertTo-Json -Depth 6 -Compress) -cne ($afterNeighbors | ConvertTo-Json -Depth 6 -Compress) -or
        ($Before.nginxSiteHashes | ConvertTo-Json -Depth 4 -Compress) -cne ($After.nginxSiteHashes | ConvertTo-Json -Depth 4 -Compress)) {
        throw 'Neighbor container or Nginx site inventory changed.'
    }
    if (-not $AfterActivation) {
        Assert-MazaoLedger $After.database.migrationLedger $Before.database.migrationLedger -Exact
        if ($Before.api.containerId -cne $After.api.containerId -or $Before.static.treeSha256 -cne $After.static.treeSha256) {
            throw 'The running API or PWA changed before activation.'
        }
    }
}

function Assert-DatabaseEvidence($Record, $Baseline, [string]$Description) {
    foreach ($key in @('systemIdentifier','volumeName')) {
        if ((Get-MazaoField $Record $key) -cne (Get-MazaoField $Baseline.database $key)) {
            throw "$Description database identity mismatch for $key."
        }
    }
    Assert-MazaoLedger $Record.migrationLedger $Baseline.database.migrationLedger -Exact
}

function Assert-MazaoDeploymentEvidence($Evidence, [string]$Deployment, [string]$CommitSha) {
    if ($Evidence.schemaVersion -ne 1 -or $Evidence.commitSha -cne $CommitSha) { throw 'Release evidence does not match the selected SHA.' }
    $countryOnlyReference = Get-MazaoField $Evidence 'countryOnlyApproval'
    $guestDeferralValue = Get-MazaoField $Evidence 'guestIdentityDeferred'
    if ($null -ne $guestDeferralValue -and $guestDeferralValue -isnot [bool]) {
        throw 'guestIdentityDeferred must be an explicit boolean.'
    }
    $guestIdentityDeferred = $guestDeferralValue -eq $true
    if ($guestIdentityDeferred -and ($Deployment -cne 'Country' -or $null -eq $countryOnlyReference)) {
        throw 'Guest identity deferral requires a Country-only approval.'
    }
    if ($null -ne $countryOnlyReference -and $Deployment -cne 'Country') {
        throw 'A Country-only approval applies to Country only.'
    }
    $baseline = Read-VerifiedRecord (Get-MazaoField $Evidence.baselines $Deployment)
    Assert-MazaoBaseline $baseline $Deployment
    Assert-MazaoFreshTimestamp $baseline.capturedAtUtc 'Production baseline' 24 | Out-Null
    $backup = Get-MazaoField $Evidence.recovery $Deployment
    $rehearsal = Get-MazaoField $Evidence.rehearsals $Deployment
    $spec = Get-MazaoDeploymentSpec $Deployment
    if ($backup.deployment -cne $Deployment -or $backup.database -cne $spec.Database -or
        $rehearsal.deployment -cne $Deployment -or $rehearsal.commitSha -cne $CommitSha -or
        $rehearsal.backupSha256 -cne $backup.sha256) { throw "$Deployment rehearsal or backup identity mismatch." }
    $backupFlags = @('encryptedOffHost','restoreVerified','configurationRecoveryVerified','financialIntegrityVerified','inventoryIntegrityVerified')
    if ($guestIdentityDeferred) {
        Assert-Flags $backup @('guestIdentityKeysNotApplicable')
        Assert-Flags $rehearsal @('guestIdentityOperationsDeferred','guestIdentityRowsVerifiedZero')
    } else {
        $backupFlags += 'identityKeysRecoveryVerified'
    }
    Assert-Flags $backup $backupFlags
    Assert-DatabaseEvidence $backup $baseline 'Restored backup'
    Assert-Flags $rehearsal @('migrationRerunPassed','migrationChecksumsMatched','authenticatedBrowserAcceptancePassed','businessControlsMatched','recoveryProcedurePassed')
    if ($rehearsal.recoveryMode -ceq 'compatible-rollback') {
        Assert-Flags $rehearsal @('previousApiCompatible')
        if ($rehearsal.previousApiImageId -cne $baseline.api.imageId -or
            $rehearsal.previousApiSourceSha -cne $baseline.api.sourceSha -or
            $rehearsal.previousComposeSha256 -cne $baseline.host.composeSha256 -or
            $rehearsal.previousEnvironmentSha256 -cne $baseline.host.environmentSha256) {
            throw 'Tested rollback application or configuration does not match the running deployment.'
        }
    } elseif ($rehearsal.recoveryMode -cne 'forward-recovery') {
        throw "$Deployment rehearsal is missing its tested recovery mode."
    }
    Assert-Text $backup @('objectVersion','restoreEvidenceReference')
    Assert-Text $rehearsal @('isolatedEnvironment','acceptanceEvidenceReference','rollbackEvidenceReference')
    foreach ($hash in @($backup.sha256,$backup.businessControlsSha256,$rehearsal.businessControlsSha256)) { Assert-MazaoSha $hash }
    $restoredAt = Assert-MazaoFreshTimestamp $backup.completedAtUtc "$Deployment backup verification" 168
    $rehearsedAt = Assert-MazaoFreshTimestamp $rehearsal.completedAtUtc "$Deployment rehearsal" 168
    if ($backup.businessControlsSha256 -cne $rehearsal.businessControlsSha256 -or $rehearsedAt -lt $restoredAt) {
        throw "$Deployment rehearsal does not match the restored backup."
    }
    $countryOnlyApproval = $null
    if ($null -ne $countryOnlyReference) {
        if ($null -ne (Get-MazaoField $Evidence 'yakoAcceptance') -or $null -ne (Get-MazaoField $Evidence 'countryApproval')) {
            throw 'Use one Country approval path per release record.'
        }
        $approval = Read-VerifiedRecord $countryOnlyReference
        Assert-Flags $approval @('approved')
        Assert-Text $approval @('approvedBy','changeReference','acceptanceEvidenceReference')
        $approvalGuestDeferral = Get-MazaoField $approval 'guestIdentityDeferred'
        if ($null -ne $approvalGuestDeferral -and $approvalGuestDeferral -isnot [bool]) {
            throw 'Country approval guestIdentityDeferred must be an explicit boolean.'
        }
        if (($approvalGuestDeferral -eq $true) -ne $guestIdentityDeferred) {
            throw 'Country-only approval must explicitly match the guest identity deferral.'
        }
        Assert-MazaoSha $approval.backupSha256
        $approvedAt = Assert-MazaoFreshTimestamp $approval.approvedAtUtc 'Country-only approval' 168
        if ($approval.schemaVersion -ne 1 -or $approval.deployment -cne 'Country' -or
            $approval.commitSha -cne $CommitSha -or $approval.backupSha256 -cne $backup.sha256 -or
            $approval.acceptanceEvidenceReference -cne $rehearsal.acceptanceEvidenceReference -or $approvedAt -lt $rehearsedAt) {
            throw 'Country-only approval must cover this exact Country release and follow its rehearsal.'
        }
        $countryOnlyApproval = [pscustomobject]@{ sha256 = $countryOnlyReference.sha256; changeReference = $approval.changeReference; guestIdentityDeferred = $guestIdentityDeferred }
    } elseif ($Deployment -eq 'Country') {
        $yako = Read-VerifiedRecord $Evidence.yakoAcceptance
        $approval = $Evidence.countryApproval
        Assert-Flags $yako @('accepted','authenticatedBusinessAcceptancePassed')
        Assert-Flags $approval @('approved')
        Assert-Text $yako @('acceptedBy','releaseEvidenceReference')
        Assert-Text $approval @('approvedBy','changeReference')
        $acceptedAt = Assert-MazaoFreshTimestamp $yako.acceptedAtUtc 'Yako acceptance' 168
        $approvedAt = Assert-MazaoFreshTimestamp $approval.approvedAtUtc 'Country approval' 168
        if ($yako.deployment -cne 'Yako' -or $yako.commitSha -cne $CommitSha -or
            $approval.commitSha -cne $CommitSha -or $approvedAt -le $acceptedAt) {
            throw 'Country is deferred until Yako acceptance and subsequent Country approval for this SHA.'
        }
    }
    [pscustomobject]@{ baseline = $baseline; countryOnlyApproval = $countryOnlyApproval; guestIdentityDeferred = $guestIdentityDeferred }
}

function Assert-MazaoCutoverApproval($CountryOnlyApproval, $Prepared, $Cutover) {
    if ((Get-MazaoField $CountryOnlyApproval 'sha256') -cne (Get-MazaoField $Prepared 'countryOnlyApprovalSha256')) {
        throw 'Release approval differs from the approval used during preparation.'
    }
    $approvedGuestDeferral = (Get-MazaoField $CountryOnlyApproval 'guestIdentityDeferred') -eq $true
    $preparedGuestDeferral = (Get-MazaoField $Prepared 'guestIdentityDeferred') -eq $true
    $cutoverGuestDeferral = (Get-MazaoField $Cutover 'guestIdentityDeferred') -eq $true
    if ($approvedGuestDeferral -ne $preparedGuestDeferral -or $preparedGuestDeferral -ne $cutoverGuestDeferral) {
        throw 'Guest identity deferral differs between approval, preparation and cutover.'
    }
    if ($null -ne $CountryOnlyApproval -and $Cutover.changeReference -cne $CountryOnlyApproval.changeReference) {
        throw 'Cutover change reference differs from the Country-only approval.'
    }
}

function Assert-MazaoCutoverEvidence($Cutover, [string]$Deployment, [string]$CommitSha, [string]$BaselineSha256, $Baseline, [bool]$GuestIdentityDeferred = $false) {
    $cutoverGuestDeferral = Get-MazaoField $Cutover 'guestIdentityDeferred'
    if ($null -ne $cutoverGuestDeferral -and $cutoverGuestDeferral -isnot [bool]) {
        throw 'Cutover guestIdentityDeferred must be an explicit boolean.'
    }
    if (($cutoverGuestDeferral -eq $true) -ne $GuestIdentityDeferred) {
        throw 'Cutover guest identity deferral differs from the approved release.'
    }
    if ($Cutover.schemaVersion -ne 1 -or $Cutover.deployment -cne $Deployment -or
        $Cutover.commitSha -cne $CommitSha -or $Cutover.finalBaseline.sha256 -cne $BaselineSha256) {
        throw 'Cutover record does not match the release or final baseline.'
    }
    Assert-Flags $Cutover @('writesPaused','browserQueuesDrained')
    Assert-Text $Cutover @('operator','changeReference','drainEvidenceReference')
    if (($Cutover.pendingCommands -isnot [int] -and $Cutover.pendingCommands -isnot [long]) -or $Cutover.pendingCommands -ne 0) {
        throw 'Pending commands must be drained before activation.'
    }
    $pausedAt = Assert-MazaoFreshTimestamp $Cutover.writesPausedAtUtc 'Write pause' 2
    $recordedAt = Assert-MazaoFreshTimestamp $Cutover.capturedAtUtc 'Cutover record' 2
    $checkpoint = $Cutover.finalCheckpoint
    Assert-Flags $checkpoint @('complete','encryptedOffHost')
    Assert-Text $checkpoint @('objectVersion')
    Assert-MazaoSha $checkpoint.sha256
    Assert-DatabaseEvidence $checkpoint $Baseline 'Final checkpoint'
    if ($checkpoint.businessControlsSha256 -cne $Baseline.businessControls.sha256) {
        throw 'Final checkpoint business controls differ from the final baseline.'
    }
    $checkpointAt = Assert-MazaoFreshTimestamp $checkpoint.createdAtUtc 'Final checkpoint' 2
    if ($checkpointAt -lt $pausedAt -or $recordedAt -lt $checkpointAt) { throw 'Cutover evidence timestamps are out of order.' }
}

Export-ModuleMember -Function ConvertFrom-MazaoJson,Get-MazaoDeploymentSpec,Get-MazaoField,Assert-MazaoSha,Get-MazaoConfirmationPhrase,Assert-MazaoBaseline,Assert-MazaoFreshTimestamp,Assert-MazaoLedger,Assert-MazaoContinuity,Assert-MazaoDeploymentEvidence,Assert-MazaoCutoverApproval,Assert-MazaoCutoverEvidence
