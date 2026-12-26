param(
    [Parameter(Mandatory=$true)][ValidatePattern('^[0-9]{17}-[0-9a-f]{8}$')][string]$BackupId,
    [Parameter(Mandatory=$true)][ValidatePattern('^[0-9a-fA-F]{64}$')][string]$ExpectedSHA256,
    [Parameter(Mandatory=$true)][ValidatePattern('^[0-9a-fA-F]{64}$')][string]$ExpectedReferenceSHA256,
    [Parameter(Mandatory=$true)][ValidatePattern('^[0-9]{15,22}$')][string]$LabClusterId,
    [ValidateSet('registrasi_impor_restore')][string]$Target='registrasi_impor_restore',
    [switch]$Apply
)
. "$PSScriptRoot\Common.ps1"
Invoke-Job61 'restore' {
    Write-Log61 "CMD=validasi lab dan hash BackupId=$BackupId Apply=$Apply Target=$Target"
    $cid = Get-Container61 'bcdr61lab' 'restore-lab'
    $state = Read-Docker61 @('inspect','-f','{{.State.Status}}|{{.HostConfig.NetworkMode}}|{{len .HostConfig.PortBindings}}',$cid)
    if ($state -ne 'running|none|0') { throw 'Network' }
    $fmt = '{{range .Mounts}}{{if eq .Destination `/var/lib/postgresql`}}{{.Name}}{{end}}{{end}}'
    if ((Read-Docker61 @('inspect','-f',$fmt,$cid)) -ne 'bcdr61lab_data') { throw 'Volume' }
    $cmd = 'set -e; export PGPASSWORD=$(cat /run/secrets/lab_admin); exec psql -XwqAt -v ON_ERROR_STOP=1 -U postgres -d postgres'
    $cluster = 'SELECT system_identifier FROM pg_control_system();' | & docker.exe exec -i $cid sh -c $cmd 2>$null
    if ($LASTEXITCODE -or $cluster -ne $LabClusterId) { throw 'Lab' }
    $meta = "$store\metadata\$BackupId.json"
    $ref = "$store\acuan\$BackupId.txt"
    $dump = "$store\sql\$BackupId.sql"
    foreach ($f in $meta,$ref,$dump) {
        if ((Get-Item -LiteralPath $f -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Path' }
    }
    $m = [IO.File]::ReadAllText($meta) | ConvertFrom-Json
    if ($m.status -ne 'DUMP_OK' -or $m.run -ne $BackupId -or $m.cluster -eq $cluster -or
        $m.sha256 -ne $ExpectedSHA256 -or $m.referenceSHA256 -ne $ExpectedReferenceSHA256) { throw 'Metadata' }
    $reference = [IO.File]::ReadAllBytes($ref)
    $sha = [Security.Cryptography.SHA256]::Create()
    if ([BitConverter]::ToString($sha.ComputeHash($reference)).Replace('-','') -ne $ExpectedReferenceSHA256) { throw 'Reference' }
    $src = [IO.File]::Open($dump,'Open','Read','Read')
    try {
        if ($src.Length -ne $m.bytes -or [BitConverter]::ToString($sha.ComputeHash($src)).Replace('-','') -ne $ExpectedSHA256) { throw 'Checksum' }
        $src.Position = 0
        Write-Log61 'CMD=periksa target kosong dan akun lab'
        $check = Read-Docker61 @('exec',$cid,'bash','/opt/bcdr/restore.sh','check')
        if ($check -ne '1') { throw 'Target' }
        if (!$Apply) { Write-Log61 'Mode=PRECHECK saja. Belum dipulihkan.'; return }
        Write-Log61 'CMD=psql -X -v ON_ERROR_STOP=1 --single-transaction menuju lab'
        $p = New-Process61 "exec -i $cid bash /opt/bcdr/restore.sh apply"
        $err = $p.StandardError.ReadToEndAsync()
        $out = $p.StandardOutput.ReadToEndAsync()
        try { $src.CopyTo($p.StandardInput.BaseStream) } finally { $p.StandardInput.Close() }
        $p.WaitForExit()
        Write-Log61 "psqlExit=$($p.ExitCode)"
        if ($p.ExitCode -or $err.Result.Trim()) { throw 'Restore' }
        $actual = $out.Result.Trim()
        [IO.File]::WriteAllText("$store\acuan\$run-restored.txt",$actual,$utf8)
        if ($actual -cne $utf8.GetString($reference)) { throw 'Perbandingan' }
        Write-Log61 "RestoreValid=True Jumlah=$($m.rows) SemuaUUIDdanIsiCocok=True BackupId=$BackupId"
    } finally { $src.Dispose(); $sha.Dispose() }
}
