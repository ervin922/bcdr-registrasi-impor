param([switch]$Approved)
if (!$Approved) { throw 'DRAF. Perlu persetujuan pendaftaran.' }
. "$PSScriptRoot\Common.ps1"
Invoke-Job61 'register' {
    Write-Log61 'CMD=Register-ScheduledTask sesi empat jam tanpa overwrite'
    $script = Join-Path $PSScriptRoot 'Backup-Registrasi.ps1'
    $exe = Join-Path $PSHOME 'powershell.exe'
    $arg = '-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "' + $script + '" -Approved'
    $action = New-ScheduledTaskAction -Execute $exe -Argument $arg -WorkingDirectory $repo
    $first = (Get-Date).AddMinutes(2)
    $trigger = New-ScheduledTaskTrigger -Once -At $first -RepetitionInterval (New-TimeSpan -Minutes 15) -RepetitionDuration (New-TimeSpan -Hours 4)
    $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    $null = Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Description 'BCDR61 registrasi impor'
    Write-Log61 "Terdaftar=True PertamaLokal=$($first.ToString('s')) Interval=15m"
}
