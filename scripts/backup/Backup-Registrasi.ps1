param([switch]$Approved)
if (!$Approved) { throw 'DRAF. Persetujuan penerapan diperlukan.' }
. "$PSScriptRoot\Common.ps1"
Invoke-Job61 'backup' {
    $src = Read-Primary61
    $part = "$store\partial\$run.sql.part"
    $dest = "$store\sql\$run.sql"
    $ref = "$store\acuan\$run.txt"
    $meta = "$store\metadata\$run.json"
    $key = [IO.File]::ReadAllText("$root\secrets\backup_password.txt")
    if ($key -cnotmatch '\A[A-Za-z0-9_-]{64}\z') { throw 'Secret' }
    $body = [IO.File]::ReadAllText("$PSScriptRoot\snapshot.sh").Replace("`r","")
    $arg = 'exec -i ' + $src.Id + ' bash -c "IFS= read -r PGPASSWORD || exit 1; export PGPASSWORD; exec bash -s"'
    Write-Log61 "CMD=pg_dump plain UTF8 snapshot Sumber=$($src.Node) ID=$run"
    $file = [IO.File]::Open($part,'CreateNew','Write','None')
    try {
        $p = New-Process61 $arg
        $err = $p.StandardError.ReadToEndAsync()
        $out = $p.StandardOutput.BaseStream.CopyToAsync($file)
        $bytes = $utf8.GetBytes($key + "`n" + $body + "`n")
        $p.StandardInput.BaseStream.Write($bytes,0,$bytes.Length)
        $p.StandardInput.Close()
        $p.WaitForExit()
        $out.GetAwaiter().GetResult()
        $file.Flush($true)
        $result = $err.Result.Trim()
        Write-Log61 "pg_dumpExit=$($p.ExitCode) Bytes=$($file.Length)"
        if ($p.ExitCode -or !$file.Length -or $result -notmatch '^BCDR61\|[0-9 .:-]+\|[0-9]+\|[0-9a-f,:-]*$') { throw 'Dump' }
    } finally { $file.Dispose() }
    $end = (Get-Jam61).ToString('yyyy-MM-dd HH:mm:ss.fff')
    $fields = $result -split '\|'
    $baseline = $fields[2] + '|' + $fields[3]
    $post = Read-Primary61
    if ($post.Id -ne $src.Id -or $post.Cluster -ne $src.Cluster) { throw 'Peran berubah' }
    $hash = (Get-FileHash -LiteralPath $part -Algorithm SHA256).Hash
    [IO.File]::WriteAllText($ref,$baseline,$utf8)
    $rh = (Get-FileHash -LiteralPath $ref -Algorithm SHA256).Hash
    [IO.File]::Move($part,$dest)
    $m = [ordered]@{
        run=$run; source=$src.Node; cluster=$src.Cluster; snapshotWIB=$fields[1]
        finishWIB=$end; bytes=(Get-Item -LiteralPath $dest).Length
        sha256=$hash; referenceSHA256=$rh; rows=$fields[2]; status='DUMP_OK'
    }
    [IO.File]::WriteAllText($meta,($m | ConvertTo-Json),$utf8)
    Write-Log61 "SnapshotWIB=$($fields[1]) SelesaiWIB=$end Rows=$($fields[2]) SHA256=$hash AcuanSHA256=$rh Status=DUMP_OK"
}
