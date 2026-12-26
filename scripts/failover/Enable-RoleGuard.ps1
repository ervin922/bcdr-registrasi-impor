param([switch]$Apply,[string]$BackupId,[string]$SqlSHA256)
. "$PSScriptRoot\Common.ps1"
Invoke-Job62 'Guard' $Apply.IsPresent {
    Assert-Role62 (!$managed) 'MANAGED'
    Test-Pair62 a
    Test-Route62 a
    if(!$apply){return}
    Assert-Role62 ($BackupId -cmatch '^\d{17}-[0-9a-f]{8}$' -and $SqlSHA256 -match '^[0-9a-f]{64}$') 'BACKUP'
    $dump=Get-Item -LiteralPath "$root\backup\sql\$BackupId.sql"
    Assert-Role62 ($dump.LastWriteTime -gt (Get-Date).AddHours(-1) -and (Get-FileHash $dump.FullName).Hash -eq $SqlSHA256) 'DUMP'
    Assert-Role62 (![IO.File]::ReadAllText("$repo\postgres\role-guard.sh").Contains("`r")) 'LF'
    $null=Invoke-Docker62 @('compose','-p',$project,'-f','compose.roles.yaml','-f','compose.haproxy.yaml','--profile','standby','config','--quiet')
    $null=[IO.Directory]::CreateDirectory($roles)
    Assert-Role62 (!((Get-Item $roles).Attributes -band [IO.FileAttributes]::ReparsePoint)) 'LINK'
    Stop-Component62 f
    Stop-Component62 h
    Wait-Replay62 a b
    Assert-Role62 ((Get-Hash62 a) -ceq (Get-Hash62 b)) 'BASELINE'
    foreach($node in 'b','a'){
        $null=Invoke-Docker62 @('exec',$ids[$node],'bash','-ec',"set -C; echo $($vol[$node]) > /var/lib/postgresql/.bcdr-volume")
        Stop-Component62 $node
    }
    Save-State62 a $timeline
    $script:managed=$true
    Start-Component62 a a
    Start-Component62 b a
    Test-Pair62 a
    Open-Route62 a
}
