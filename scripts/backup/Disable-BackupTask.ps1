param([switch]$Approved)
if (!$Approved) { throw 'DRAF. Perlu persetujuan penonaktifan.' }
. "$PSScriptRoot\Common.ps1"
Invoke-Job61 'disable' {
    Write-Log61 'CMD=Get-ScheduledTask dan Disable-ScheduledTask tanpa hapus'
    $task = Get-ScheduledTask -TaskPath '\' -TaskName $taskName
    $expected = '-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "' + (Join-Path $PSScriptRoot 'Backup-Registrasi.ps1') + '" -Approved'
    if ($task.Description -ne 'BCDR61 registrasi impor' -or $task.Actions.Count -ne 1 -or $task.Actions[0].Arguments -ne $expected) { throw 'Identitas task' }
    $null = Disable-ScheduledTask -InputObject $task
    Write-Log61 'Disabled=True'
}
