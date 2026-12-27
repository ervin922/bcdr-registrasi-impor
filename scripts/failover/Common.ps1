#requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$repo=(Resolve-Path "$PSScriptRoot\..\..").Path
$root=Split-Path $repo
$project='bcdr-registrasi-impor'
$network=$project+'_bcdr-net'
$roles="$root\runtime\roles"
$state="$roles\current"
$guard='/opt/role-guard.sh'
$image='postgres:18'
$encoding=New-Object Text.UTF8Encoding($false)
$initial=@{a=$project+'_pg_a_data';b=$project+'_pg_b_data'}
$vol=$initial.Clone()
$services=@{a='postgres-a';b='postgres-b';h='haproxy';f='flask'}
$ids=@{}
$peer=@{a='b';b='a'}
$cluster=''
$timeline=''
$primary=''
$timer=[Diagnostics.Stopwatch]::StartNew()
function Assert-Role62($ok,$code){
    if(!$ok){throw "STOP_$code"}
}
function Write-Role62($message){
    $time=[DateTime]::UtcNow.AddHours(7).ToString('yyyy-MM-dd HH:mm:ss.fff')
    $line="[$time WIB] ms=$($timer.ElapsedMilliseconds) $message"
    [IO.File]::AppendAllText("$evidence\kejadian.log",$line+"`r`n",$encoding)
    Write-Host $line
}
function Invoke-Docker62([string[]]$Argv,[string]$Data='',[int]$Seconds=30){
    $si=New-Object Diagnostics.ProcessStartInfo
    $si.FileName=$docker
    $si.WorkingDirectory=$repo
    $si.Arguments=($Argv | ForEach-Object {
        Assert-Role62 ($_ -notmatch '["\r\n]' -and !$_.EndsWith('\')) 'ARG'
        '"'+$_+'"'
    }) -join ' '
    foreach($n in 'a','b'){$si.EnvironmentVariables['BCDR_'+$n.ToUpper()+'_VOLUME']=$vol[$n]}
    $si.UseShellExecute=$false
    $si.CreateNoWindow=$true
    $si.RedirectStandardInput=$true
    $si.RedirectStandardOutput=$true
    $si.RedirectStandardError=$true
    $proc=New-Object Diagnostics.Process
    $proc.StartInfo=$si
    try{
        $null=$proc.Start()
        $stdout=$proc.StandardOutput.ReadToEndAsync()
        $stderr=$proc.StandardError.ReadToEndAsync()
        if($Data){
            $bytes=$encoding.GetBytes($Data.Replace("`r",'')+"`n")
            $proc.StandardInput.BaseStream.Write($bytes,0,$bytes.Length)
        }
        $proc.StandardInput.Close()
        if(!$proc.WaitForExit(1000*$Seconds)){$proc.Kill();throw 'STOP_TIMEOUT'}
        Assert-Role62 ($proc.ExitCode -eq 0) ("DOCKER_"+$Argv[0]+"_"+$proc.ExitCode)
        return $stdout.Result.Trim()
    }finally{$proc.Dispose()}
}
function Get-Node62($n){
    $id=Invoke-Docker62 @('ps','-aq','--no-trunc','--filter',"label=com.docker.compose.project=$project",'--filter',"label=com.docker.compose.service=$($services[$n])",'--filter','label=com.docker.compose.oneoff=False')
    Assert-Role62 ($id -cmatch '^[a-f0-9]{64}$') "ID_$n"
    return $id
}
function Get-Info62($n){
    $id=Get-Node62 $n
    Assert-Role62 ($ids[$n] -ceq $id) "CHANGED_$n"
    $obj=(Invoke-Docker62 @('inspect',$id) | ConvertFrom-Json)[0]
    Assert-Role62 ($obj.HostConfig.RestartPolicy.Name -in @('no','')) 'RESTART'
    if($n -in 'a','b'){
        $m=@($obj.Mounts | Where-Object {$_.Destination -eq '/var/lib/postgresql'})
        Assert-Role62 ($m.Count -eq 1 -and $m[0].Name -ceq $vol[$n] -and $m[0].RW -and $obj.Image -eq $pgImage) "VOLUME_$n"
        $owners=Invoke-Docker62 @('ps','-a','-q','--no-trunc','--filter',"volume=$($vol[$n])")
        Assert-Role62 ($owners -ceq $id) "OWNER_$n"
        if($managed){
            $bind=@($obj.Mounts | Where-Object {$_.Destination -in '/run/roles','/opt/role-guard.sh' -and !$_.RW -and $_.Type -eq 'bind'})
            Assert-Role62 ($bind.Count -eq 2) 'GUARD_MOUNT'
            Assert-Role62 (($obj.Config.Entrypoint -join ' ') -ceq "/bin/bash $guard") "GUARD_$n"
            Assert-Role62 ($obj.Config.Env -ccontains "BCDR_VOLUME=$($vol[$n])" -and $obj.Config.Env -ccontains "BCDR_NODE=$n") 'ENV'
        }
    }
    return $obj
}
function Read-Sql62($n,$query){
    $shell='export PGPASSWORD=$(cat /run/secrets/postgres_password); exec psql -XwqAt -U postgres -d registrasi_impor -v ON_ERROR_STOP=1'
    Invoke-Docker62 @('exec','-i',$ids[$n],'bash','-ec',$shell) $query 45
}
function Test-Node62($n,$role){
    $obj=Get-Info62 $n
    Assert-Role62 ($obj.State.Status -eq 'running' -and $obj.State.Health.Status -eq 'healthy') "HEALTH_$n"
    $res=Read-Sql62 $n "SELECT system_identifier,pg_is_in_recovery(),current_setting('transaction_read_only'),current_setting('server_version_num')::int/10000 FROM pg_control_system();"
    $mode=if($role -eq 'primary'){'f|off'}else{'t|on'}
    Assert-Role62 ($res -ceq "$cluster|$mode|18") "ROLE_$n"
    if($managed){
        $hash=Invoke-Docker62 @('exec',$ids[$n],'sha256sum',$guard)
        Assert-Role62 (($hash -split ' ')[0] -eq (Get-FileHash "$repo\postgres\role-guard.sh").Hash) 'GUARD_HASH'
        $marker=Invoke-Docker62 @('exec',$ids[$n],'cat','/var/lib/postgresql/.bcdr-volume')
        Assert-Role62 ($marker -ceq $vol[$n]) 'MARKER'
    }
    Write-Role62 "Node=$n Role=$role Cluster=$cluster Volume=$($vol[$n]) Id=$($ids[$n])"
}
function Get-Timeline62($n){
    $t=Read-Sql62 $n 'SELECT left(pg_walfile_name(pg_current_wal_lsn()),8);'
    Assert-Role62 ($t -cmatch '^[0-9A-F]{8}$') 'TIMELINE'
    [Convert]::ToInt64($t,16).ToString()
}
function Get-Hash62($n){
    Read-Sql62 $n "SET TIME ZONE 'Asia/Jakarta'; SELECT id_transaksi,encode(sha256(convert_to(to_jsonb(t)::text,'UTF8')),'hex') FROM public.registrasi_dokumen t ORDER BY id_transaksi;"
}
function Wait-Replay62($p,$s){
    $lsn=Read-Sql62 $p 'SELECT pg_current_wal_flush_lsn();'
    Assert-Role62 ($lsn -cmatch '^[A-F0-9]+/[A-F0-9]+$') 'LSN'
    $until=(Get-Date).AddSeconds(60)
    do{
        $rx=Read-Sql62 $s "SELECT pg_last_wal_replay_lsn()>='$lsn'::pg_lsn,not pg_is_wal_replay_paused(),received_tli FROM pg_stat_wal_receiver WHERE sender_host='postgres-$p' AND status='streaming';"
        if($rx -ceq "t|t|$timeline"){break}
        Assert-Role62 ((Get-Date) -lt $until) 'REPLAY'
        Start-Sleep -Milliseconds 500
    }while($true)
    $tx=Read-Sql62 $p "SELECT application_name,sync_state,state FROM pg_stat_replication;"
    Assert-Role62 ($tx -ceq "postgres-$s|async|streaming") 'SENDER'
    Write-Role62 "Primary=$p Standby=$s WAL=$lsn Replay=PASS Timeline=$timeline"
}
function Test-Pair62($p){
    $s=$peer[$p]
    Test-Node62 $p primary
    Test-Node62 $s standby
    Assert-Role62 ((Get-Timeline62 $p) -ceq $timeline) 'TLI'
    Wait-Replay62 $p $s
}
function Save-State62($p,$t){
    $tmp="$roles\$run.tmp"
    [IO.File]::WriteAllText($tmp,"$p $($vol.a) $($vol.b) $cluster $t`n",$encoding)
    if([IO.File]::Exists($state)){[IO.File]::Replace($tmp,$state,"$roles\$([guid]::NewGuid()).old")}
    else{[IO.File]::Move($tmp,$state)}
    $script:primary=$p
    $script:timeline=$t
    Write-Role62 "Permit=$p Timeline=$t"
}
function Start-Component62($n,$route){
    $cmd=@('compose','-p',$project,'-f','compose.roles.yaml','-f','compose.haproxy.yaml')
    if($route -eq 'b'){$cmd+=@('-f','compose.route-b.yaml')}
    $cmd+=@('--profile','standby','up','-d','--no-deps','--force-recreate','--no-build','--pull','never',$services[$n])
    $null=Invoke-Docker62 $cmd '' 90
    $ids[$n]=Get-Node62 $n
    if($n -eq 'h'){return}
    $until=(Get-Date).AddSeconds(80)
    do{
        $obj=Get-Info62 $n
        Assert-Role62 ($obj.State.Status -eq 'running') 'START'
        if($obj.State.Health.Status -eq 'healthy'){break}
        Assert-Role62 ((Get-Date) -lt $until) 'READY'
        Start-Sleep -Seconds 1
    }while($true)
}
function Stop-Component62($n){
    if((Get-Info62 $n).State.Status -eq 'running'){
        $null=Invoke-Docker62 @('stop','-t','25',$ids[$n]) '' 40
    }
    Assert-Role62 ((Get-Info62 $n).State.Status -eq 'exited') "STOP_$n"
    Write-Role62 "Stopped=$n"
}
function Test-Route62($p,[switch]$Probe){
    $cfg='/usr/local/etc/haproxy/haproxy.cfg'
    $local=if($p -eq 'a'){'haproxy.cfg'}else{'haproxy-b.cfg'}
    $null=Get-Info62 h
    $sum=Invoke-Docker62 @('exec',$ids.h,'sha256sum',$cfg)
    Assert-Role62 (($sum -split ' ')[0] -eq (Get-FileHash "$repo\haproxy\$local").Hash) 'PROXY_HASH'
    $null=Invoke-Docker62 @('exec',$ids.h,'haproxy','-c','-f',$cfg)
    $ip=(Get-Info62 $p).NetworkSettings.Networks.$network.IPAddress
    Assert-Role62 ($ip -match '^[0-9.]+$') 'IP'
    $id=if($Probe){[guid]::NewGuid().ToString()}else{'read'}
    Write-Role62 "Probe=$id"
    $data=@'
import sys
from app import app, connect
ip, uid = sys.argv[1:]
with connect() as db:
    r=db.execute("select host(inet_server_addr()) as ip, pg_is_in_recovery() as recovery, current_setting('transaction_read_only') as ro").fetchone()
    if r != dict(ip=ip,recovery=False,ro='off'):
        sys.exit(2)
if uid != 'read':
    c=app.test_client()
    item=dict(id_transaksi=uid, nomor_dokumen='FO-'+uid, jenis_dokumen='UJI',
              referensi_invoice='INV-'+uid, referensi_bl_awb='BL-'+uid,
              uraian_barang='SINTETIS', jumlah_barang=1, satuan='PCS', nilai_pajak_impor='1.00')
    if c.post('/api/registrasi',json=item).status_code != 201:
        sys.exit(3)
    obj=c.get('/api/registrasi/'+uid).get_json()
    if obj['status']!='UTUH' or any(obj['database'][k]!=v for k,v in item.items()):
        sys.exit(4)
print('OK')
'@
    if((Get-Info62 f).State.Status -eq 'running'){
        Assert-Role62 (!$Probe) 'WRITES'
        $cmd=@('exec','-i',$ids.f,'python','-B','-',$ip,$id)
    }else{
        $cmd=@('compose','-p',$project,'-f','compose.roles.yaml','-f','compose.haproxy.yaml','-f','compose.flask.yaml','-f','compose.flask-proxy.yaml','run','--rm','--no-deps','--pull','never','-T','flask','python','-B','-',$ip,$id)
    }
    Assert-Role62 ((Invoke-Docker62 $cmd $data 45) -ceq 'OK') 'FLASK'
    Write-Role62 "HAProxy=$p Probe=$id PASS"
    if($Probe){$script:probeId=$id}
}
function Open-Route62($p,[switch]$Probe){
    Start-Component62 h $p
    Start-Sleep -Seconds 4
    Test-Node62 $p primary
    Test-Route62 $p -Probe:$Probe
    $null=Invoke-Docker62 @('start',$ids.f)
    Assert-Role62 ((Get-Info62 f).State.Status -eq 'running') 'FLASK_START'
    if($Probe){
        try{
            Start-Sleep -Seconds 2
            $result=Invoke-RestMethod -Uri "http://127.0.0.1:5000/api/registrasi/$probeId" -UseBasicParsing -MaximumRedirection 0 -TimeoutSec 10
            Assert-Role62 ($result.status -ceq 'UTUH' -and $result.database.id_transaksi -ceq $probeId -and @($result.log).Count -eq 1) 'GET'
        }catch{Stop-Component62 f;throw}
    }
    Write-Role62 'Writes=OPEN'
}
function Assert-Promotion62([hashtable]$Facts){
    Assert-Role62 ($null -ne $Facts -and $Facts.ContainsKey('Direction')) 'DIRECTION'
    Assert-Role62 ($Facts['Direction'] -is [string] -and ($Facts['Direction'] -ceq 'a' -or $Facts['Direction'] -ceq 'b')) 'DIRECTION'
    $required=@('Isolated','Blocked','Standby','Replayed','Timeline')
    if($Facts['Direction'] -ceq 'a'){$required+=@('Drained','FinalWal','Reference')}
    foreach($key in $required){
        Assert-Role62 ($Facts[$key] -is [bool] -and $Facts[$key]) $key
    }
}
function Invoke-Switch62($p){
    $s=$peer[$p]
    Assert-Role62 ($managed -and $primary -ceq $p) 'SOURCE'
    $facts=@{Direction=$s}
    $source=Get-Info62 $p
    $flaskInfo=Get-Info62 f
    Assert-Role62 ($flaskInfo.Config.Env -ccontains 'DB_HOST=haproxy') 'DB_HOST'
    $null=Invoke-Docker62 @('compose','-p',$project,'-f','compose.roles.yaml','-f','compose.haproxy.yaml','-f','compose.route-b.yaml','--profile','standby','config','--quiet')
    if($source.State.Status -eq 'running'){Test-Pair62 $p}
    else{Assert-Role62 ($p -eq 'a' -and $source.State.Status -eq 'exited') 'OFFLINE'}
    Test-Node62 $s standby
    $pause=$timer.ElapsedMilliseconds
    Write-Role62 'Writes=PAUSE'
    Stop-Component62 f
    Stop-Component62 h
    if($p -eq 'b'){
        $open=Read-Sql62 $p "SELECT count(*) FROM pg_stat_activity WHERE backend_type='client backend' AND pid<>pg_backend_pid();"
        Assert-Role62 ($open -eq '0') 'DRAIN'
        $facts.Drained=$true
        $baseline=Get-Hash62 $p
        [IO.File]::WriteAllText("$evidence\baseline.txt",$baseline,$encoding)
        Wait-Replay62 $p $s
        $facts.FinalWal=$true
        Assert-Role62 ((Get-Hash62 $s) -ceq $baseline) 'DATA'
    }
    Save-State62 'blocked' $timeline
    Stop-Component62 $p
    $until=(Get-Date).AddSeconds(30)
    do{
        $replay=Read-Sql62 $s "SELECT pg_is_in_recovery() AND NOT pg_is_wal_replay_paused() AND pg_last_wal_replay_lsn()>=pg_last_wal_receive_lsn() AND NOT EXISTS (SELECT FROM pg_stat_wal_receiver WHERE status='streaming'),timeline_id FROM pg_control_checkpoint();"
        if($replay -ceq "t|$timeline"){break}
        Assert-Role62 ((Get-Date) -lt $until) 'WAL_TLI'
        Start-Sleep -Milliseconds 500
    }while($true)
    $facts.Replayed=$true
    $facts.Timeline=$true
    if($p -eq 'b'){$facts.Reference=((Get-Hash62 $s) -ceq $baseline)}
    Test-Node62 $s standby
    $facts.Standby=$true
    $facts.Blocked=([IO.File]::ReadAllText($state).StartsWith('blocked ') -and (Get-Info62 f).State.Status -eq 'exited' -and (Get-Info62 h).State.Status -eq 'exited')
    $facts.Isolated=((Get-Info62 $p).State.Status -eq 'exited')
    Assert-Promotion62 $facts
    Write-Role62 "Promote=$s"
    Assert-Role62 ((Read-Sql62 $s 'SELECT pg_promote(true,30);') -ceq 't') 'PROMOTE'
    Test-Node62 $s primary
    $next=Get-Timeline62 $s
    Assert-Role62 ([long]$next -gt [long]$timeline -and (Get-Info62 $p).State.Status -eq 'exited') 'PRIMARY'
    if($p -eq 'b'){Assert-Role62 ((Get-Hash62 $s) -ceq $baseline) 'FINAL_DATA'}
    Save-State62 $s $next
    Open-Route62 $s -Probe
    Write-Role62 "PauseMs=$($timer.ElapsedMilliseconds-$pause) Backup=BLOCKED"
}
function Invoke-Job62($action,[bool]$apply,[scriptblock]$work){
    $script:run='FO-'+[DateTime]::UtcNow.AddHours(7).ToString('yyyyMMddHHmmssfff')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8)
    $script:evidence="$root\bukti\6.2\$run"
    New-Item -ItemType Directory -Path $evidence | Out-Null
    $lock=$null
    try{
        Write-Role62 "Run=$run Action=$action Apply=$apply"
        Assert-Role62 ($root -eq "$env:USERPROFILE\FP_Infrastruktur") 'ROOT'
        foreach($path in @($root,$repo,"$root\runtime","$root\backup\locks")){
            Assert-Role62 (!((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) 'LINK'
        }
        $script:docker=(Get-Command docker.exe -CommandType Application).Source
        Assert-Role62 (!$env:DOCKER_HOST -and !$env:DOCKER_CONTEXT -and !(Test-Path "$repo\.env")) 'ENV'
        Assert-Role62 ((Invoke-Docker62 @('context','show')) -ceq 'desktop-linux') 'CONTEXT'
        if($apply){
            $lock=[IO.File]::Open("$root\backup\locks\bcdr.lock",'OpenOrCreate','ReadWrite','None')
            $dirty=git.exe -C $repo status --porcelain
            Assert-Role62 (!$LASTEXITCODE -and !$dirty) 'GIT'
            Assert-Role62 (!(Get-ScheduledTask | Where-Object {$_.TaskName -eq 'BCDR-Backup-Registrasi-Impor' -and $_.State -ne 'Disabled'})) 'TASK'
        }
        $script:pgImage=Invoke-Docker62 @('image','inspect','-f','{{.Id}}',$image)
        foreach($n in $services.Keys){$ids[$n]=Get-Node62 $n}
        $script:managed=Test-Path -LiteralPath $state
        if($managed){
            $line=[IO.File]::ReadAllText($state).Trim()
            Assert-Role62 ($line -cmatch '^([ab]) (bcdr-registrasi-impor_pg_a_data(_[a-f0-9]{32})?) (bcdr-registrasi-impor_pg_b_data(_[a-f0-9]{32})?) ([0-9]+) ([0-9]+)$') 'STATE'
            $script:primary=$Matches[1]
            $vol.a=$Matches[2]
            $vol.b=$Matches[4]
            $script:cluster=$Matches[6]
            $script:timeline=$Matches[7]
        }else{
            $script:primary='a'
            $script:cluster=Read-Sql62 a 'SELECT system_identifier FROM pg_control_system();'
            $script:timeline=Get-Timeline62 a
        }
        Assert-Role62 ($cluster -match '^[0-9]+$') 'CLUSTER'
        Write-Role62 "Managed=$managed Primary=$primary Cluster=$cluster Timeline=$timeline"
        & $work
        Write-Role62 "PASS=$action"
    }catch{
        $code=$_.Exception.Message
        if($code -cnotmatch '^STOP_[a-zA-Z0-9_]+$'){$code=$_.Exception.GetType().Name}
        Write-Role62 "STOP=$code Line=$($_.InvocationInfo.ScriptLineNumber)"
        exit 1
    }finally{if($null -ne $lock){$lock.Dispose()}}
}
