# Running a Mazao production upgrade

Use Windows PowerShell 5.1, Git, Python 3.11 or newer, authenticated GitHub CLI, and OpenSSH with the VPS host key already trusted. Store evidence and packages in a restricted directory outside Git. The standard order on 38.247.142.209 starts with Yako and requires separate Country approval after Yako passes business acceptance. An owner can approve an independent Country release using the Country-only approval described below.

Country may be released with guest identity operations explicitly deferred. The API can start without guest identity keys, but hotel arrivals/check-in that require registration remain unavailable until the owner approves the property policy and the keys are securely configured. Existing guest identity data or a partial guest-registration schema blocks this deferral. Yako and all non-deferred releases continue to require recoverable guest identity keys.

## Inspect

Run the read-only capture for each deployment. Choose a new output file in an existing directory.

~~~powershell
.\infra\Invoke-MazaoRelease.ps1 Inspect -Deployment Yako -OutputPath C:\release-evidence\yako-baseline.json
.\infra\Invoke-MazaoRelease.ps1 Inspect -Deployment Country -OutputPath C:\release-evidence\country-baseline.json
~~~

The snapshot contains API and PWA hashes, database cluster and volume identity, migration checksums, control totals, container identities, and configuration hashes. The environment hash excludes the release image setting. It covers the other settings without copying their values into the snapshot. TLS probes use loopback with each configured hostname. Check public DNS and external reachability separately. Inspect saves the snapshot even when warnings prevent preparation.

## Prepare

Use a candidate at the tip of protected main and the successful push workflow for that exact SHA. The CLI verifies all three artifact records with GitHub, downloads the shared API and selected PWA archives by ID, checks their published digests, and packages them for the activation scripts. It compares the embedded migrations and ordered layer digests with the Git and image manifests. Activation compares the packaged contents with the certified ZIPs again. It also matches the loaded image ID against the certified archive's Docker and OCI IDs. Both migration runs and the application restart use the verified local image ID with image pulls disabled. Keep `prepared.json` and all archives in the preparation directory.

CI rebuilds the Country PWA after the loopback API integration suite, with the API origin unset. A browser test verifies that the resulting release bundle requests authentication from its own origin. Package verification rejects loopback URLs in release JavaScript and rejects the Yako API origin in the Country package. A passing CI artifact digest alone cannot establish the correct API routing.

~~~powershell
.\infra\Invoke-MazaoRelease.ps1 Prepare -Deployment Yako -CommitSha $sha -RunId $runId -EvidencePath C:\release-evidence\release.json -OutputPath C:\release-evidence\yako-prepared
~~~

If a direct download fails, download the original API or PWA ZIP from the
same run using GitHub in a browser, then pass its absolute path with
-ApiArtifactZip or -PwaArtifactZip. Preparation still queries GitHub for the
expected artifact and checks the hand-carried ZIP against the published digest.

The release record contains operator attestations backed by independent evidence. Supply the baseline, backup and rehearsal for the selected deployment. Record timestamps with UTC offsets and hashes in lowercase. Use `Get-FileHash -Algorithm SHA256` for file references. Keep secrets and backup files in their protected stores.

| JSON field | Required evidence |
| --- | --- |
| schemaVersion, commitSha | Integer 1 and the full candidate SHA |
| baselines.Yako, baselines.Country | Absolute path and sha256 of each inspection snapshot. The selected snapshot must be at most 24 hours old. |
| recovery.Yako, recovery.Country | deployment, database, sha256 of encrypted backup, objectVersion, completedAtUtc and restoreEvidenceReference. Include the source cluster systemIdentifier, volumeName, migrationLedger and businessControlsSha256 from the backup snapshot. Set encryptedOffHost, restoreVerified, configurationRecoveryVerified, financialIntegrityVerified and inventoryIntegrityVerified to true once verified. Normally also require identityKeysRecoveryVerified. Only for an explicitly deferred Country release, set guestIdentityKeysNotApplicable after verifying no guest identity rows exist and guest keys are absent. |
| rehearsals.Yako, rehearsals.Country | deployment, commitSha, backupSha256, businessControlsSha256, completedAtUtc, isolatedEnvironment, acceptanceEvidenceReference, rollbackEvidenceReference and recoveryMode. Set migrationRerunPassed, migrationChecksumsMatched, authenticatedBrowserAcceptancePassed, businessControlsMatched and recoveryProcedurePassed to true once verified. For compatible-rollback, set previousApiCompatible and include previousApiSourceSha, previousApiImageId, previousComposeSha256 and previousEnvironmentSha256 for the tested predecessor. Use forward-recovery when the tested procedure proceeds forward. A deferred Country release also requires guestIdentityOperationsDeferred and guestIdentityRowsVerifiedZero. |
| yakoAcceptance | For the standard Country sequence, absolute path and sha256 of a Yako acceptance record with deployment, commitSha, acceptedBy, acceptedAtUtc, releaseEvidenceReference and both accepted and authenticatedBusinessAcceptancePassed set to true. |
| countryApproval | For the standard Country sequence, approved, approvedBy, approvedAtUtc, changeReference and commitSha. Approval must follow Yako acceptance. |
| countryOnlyApproval | For an independently approved Country release, absolute path and sha256 of the owner decision described below. Omit yakoAcceptance and countryApproval for that release. |

Record backup and rehearsal evidence within seven days of the release. Match rehearsed business controls to the corresponding backup snapshot. Run application upgrade, migration rerun, authenticated workflows, and the selected recovery procedure in isolation. Exercise write-based business tests there.

### Country-only approval

For isolated rehearsal before release approval, obtain the exact protected-main push artifacts and verify their ZIP digests, migration manifest and package contents using the `mazao-release-artifacts.py`, `mazao-release-ledger.py` and `mazao-release-package.py` tools. Compile the Country backup and rehearsal evidence before requesting the owner decision for the certified candidate and planned change.

Record the decision in a separate evidence file with `schemaVersion` 1,
`deployment` set to `Country`, the exact `commitSha`, `approved` set to `true`,
and the named `approvedBy`, `approvedAtUtc` and `changeReference`. Include the
Country backup’s `backupSha256` and the rehearsal’s `acceptanceEvidenceReference`
from the release record. Approval must follow that rehearsal and be within the
seven-day evidence window. Save the recorded decision in the restricted evidence
directory and add its absolute `path` and lowercase `sha256` as
`countryOnlyApproval` in the release record. Prepare stores the decision digest.
Activate requires the same approved decision and the same `changeReference` in
the cutover record.

For a Country release that defers guest identity, the owner decision must also
contain `guestIdentityDeferred: true`, and the release record must contain the
same boolean. Remote preflight verifies that neither guest key is set and that
guest identity tables are absent or all present and empty. The rehearsal must
record that guest operations were deferred and guest identity rows were verified
zero. Do not configure a placeholder policy or collect guest identity details
during this release. Before enabling guest registration later, the owner must
approve accepted document types, the privacy notice and consent wording, and the
retention/deletion period; then configure and separately back up the guest
identity keyring.

## Activate

### Country write-pause gate

Prepare the gate before the maintenance window. The file `infra/country-write-pause.conf` belongs inside the `/api/v1/` proxy location blocks for the Country host `country.mazaoyako.co.ke` and its active alias `mazao.davemusau.co.ke`. Do not add it to Yako's `mazaoyako.co.ke` or `api.mazaoyako.co.ke` routes. Keep both Country names routed to the same API and confirm `sudo nginx -t` before reloading Nginx.

Create the marker directory as root-owned and searchable by the Nginx worker, but not writable by the application:

~~~sh
sudo install -d -o root -g root -m 0755 /var/lib/mazao-country
~~~

During the approved window, pause writes by creating the root-owned marker:

~~~sh
sudo install -o root -g root -m 0644 /dev/null /var/lib/mazao-country/release-write-pause
~~~

The gate returns HTTP 503 with `Retry-After: 900` for POST, PUT, PATCH and DELETE under `/api/v1/`; GET, HEAD and OPTIONS remain available. Verify the marker with a read-only readiness GET and a harmless POST to `/api/v1/commands`; the latter must receive the maintenance response before reaching the API. Never send a valid business command as a gate test. After the release and authenticated acceptance pass, reopen writes by removing only this exact marker:

~~~sh
sudo rm -- /var/lib/mazao-country/release-write-pause
~~~

The isolated Nginx smoke test for this include is recorded at `Countryside-Modernization-2026-12-17/Staging/nginx-write-pause-smoke/evidence.json`. Install the include and reload Nginx before the window, then verify the live route and marker behavior during the window. The remote preflight checks both Country routes before staging; the activation script checks the gate before migrations and again before switching the PWA. A missing marker, non-ready read route or POST without the maintenance response stops activation. The marker persists through a restart, so a failed release remains read-only until the operator deliberately removes it.

Pause business writes through technical and authenticated acceptance. Reconcile browser-held pending commands using the original command IDs. Capture an Inspect record after pausing writes, then take the final encrypted off-host checkpoint. The operator pauses writes and verifies that browser queues have drained.

| JSON field | Required evidence |
| --- | --- |
| schemaVersion, deployment, commitSha | Integer 1, Yako or Country, exact candidate SHA |
| preparedSha256 | SHA-256 of the prepared.json from this release |
| operator, changeReference, capturedAtUtc | Named operator, approved change reference and timestamp |
| writesPaused, writesPausedAtUtc, browserQueuesDrained, pendingCommands, drainEvidenceReference | True pause and drain flags, pause timestamp, numeric zero pending commands and operator evidence reference |
| finalBaseline | Absolute path and sha256 of the snapshot after the write pause |
| finalCheckpoint | complete and encryptedOffHost true, sha256, objectVersion and createdAtUtc. Include the source systemIdentifier, volumeName, migrationLedger and businessControlsSha256 for this checkpoint. They must match the final baseline. |
| activationScript | Exact path and sha256 of the reviewed script installed under the selected deployment directory |

The installed script must match the reviewed LF file. Review any required installed script and Compose changes before preparing the final baseline. Retain the existing credential and guest identity keys. For the explicitly approved Country deferral, verify guest key settings remain unset and no guest identity rows exist; protect separate key recovery material if keys are configured.

~~~powershell
.\infra\Invoke-MazaoRelease.ps1 Activate -Deployment Yako -CommitSha $sha -RunId $runId -EvidencePath C:\release-evidence\release.json -PreparedPath C:\release-evidence\yako-prepared\prepared.json -CutoverPath C:\release-evidence\yako-cutover.json -OutputPath C:\release-evidence\yako-after.json -ConfirmProductionActivation
~~~

The operator types the exact deployment and SHA confirmation. The CLI stages the chosen packages and checks live continuity. The activation command holds a lock shared by both projects and confirms the database identity and migration ledger again before running the deployment script. After activation, compare the database identity, candidate migration ledger, neighboring containers, Nginx, API image and PWA tree.

Keep writes paused after any failure or lost connection. Capture the live state and use the rehearsed recovery procedure before retrying. The activation scripts do not reverse migrations. Staged files may remain for investigation after an interrupted attempt. Reconcile business records and record authenticated acceptance before reopening writes.

## Local checks

The required TypeScript and production build job runs the artifact and evidence fixtures and checks both activation scripts for Bash syntax errors. The fixtures use temporary files and require no GitHub or VPS connection. Run them locally with these commands.

~~~powershell
python -B -m unittest discover -s infra/tests -v
powershell -NoProfile -File .\infra\tests\Test-MazaoReleaseEvidence.ps1
~~~
