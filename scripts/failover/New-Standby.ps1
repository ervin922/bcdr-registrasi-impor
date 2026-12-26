param([Parameter(Mandatory)][ValidateSet('a','b')][string]$Node,[switch]$Apply)
. "$PSScriptRoot\Common.ps1"
Invoke-Job62 'Rebuild' $Apply.IsPresent {
    $s=$Node.ToLowerInvariant()
    $p=$peer[$s]
    Assert-Role62 ($managed -and $primary -ceq $p) 'DIRECTION'
    Test-Node62 $p primary
    Test-Route62 $p
    Assert-Role62 ((Get-Timeline62 $p) -ceq $timeline -and (Get-Info62 $s).State.Status -eq 'exited') 'SOURCE'
    if(!$apply){return}
    $new=$initial[$s]+'_'+[guid]::NewGuid().ToString('N')
    Assert-Role62 (!(Invoke-Docker62 @('volume','ls','-q','--filter',"name=^$new$"))) 'EXISTS'
    Assert-Role62 ((Invoke-Docker62 @('volume','create','--label',"bcdr.run=$run",$new)) -ceq $new) 'CREATE'
    Write-Role62 "Archive=$($vol[$s]) New=$new"
    $seed=@'
set -euo pipefail
export PGCONNECT_TIMEOUT=5
test -z "$(ls -A /var/lib/postgresql)"
install -d -o postgres -g postgres -m 700 "$PGDATA"
export PGPASSWORD=$(cat /run/secrets/replication_password)
gosu postgres pg_basebackup -w -h "postgres-$1" -U replicator -D "$PGDATA" -X stream -c fast
unset PGPASSWORD
gosu postgres pg_verifybackup "$PGDATA"
gosu postgres touch "$PGDATA/standby.signal"
echo "$2" > /var/lib/postgresql/.bcdr-volume
'@
    $secret="$root\secrets\replication_password.txt"
    $null=Invoke-Docker62 @('run','--rm','-i','--pull','never','--network',$network,'--mount',"type=volume,src=$new,dst=/var/lib/postgresql,volume-nocopy",'--mount',"type=bind,src=$secret,dst=/run/secrets/replication_password,readonly",'--entrypoint','bash',$pgImage,'-s','--',$p,$new) $seed 300
    Test-Node62 $p primary
    Assert-Role62 ((Get-Info62 $s).State.Status -eq 'exited' -and (Get-Timeline62 $p) -ceq $timeline) 'RECHECK'
    $vol[$s]=$new
    Save-State62 $p $timeline
    Start-Component62 $s $p
    Test-Pair62 $p
    Test-Route62 $p
    Write-Role62 "BackupCandidate=$p"
}
