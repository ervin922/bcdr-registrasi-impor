# DRAF 6.1. Tidak ada fallback ke akun admin untuk pg_dump atau restore.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Join-Path $env:USERPROFILE 'FP_Infrastruktur'
$repo = Join-Path $root 'bcdr-registrasi-impor'
$store = Join-Path $root 'backup'
$taskName = 'BCDR-Backup-Registrasi-Impor'
$utf8 = New-Object Text.UTF8Encoding($false)
$tz = [TimeZoneInfo]::FindSystemTimeZoneById('SE Asia Standard Time')
function Get-Jam61 { [TimeZoneInfo]::ConvertTimeFromUtc([DateTime]::UtcNow,$tz) }
function Write-Log61([string]$msg) {
    $t = (Get-Jam61).ToString('yyyy-MM-dd HH:mm:ss.fff')
    [IO.File]::AppendAllText($log,"[$t WIB] $msg`r`n",$utf8)
}
function Test-Folder61([string]$path) {
    $d = Get-Item -LiteralPath $path -Force
    if (!$d.PSIsContainer -or ($d.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Folder' }
}
function Invoke-Job61([string]$action,[scriptblock]$work) {
    $run = (Get-Jam61).ToString('yyyyMMddHHmmssfff') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8)
    $log = Join-Path $store "logs\$run.log"
    $lock = $null
    $opened = $false
    try {
        foreach ($p in @($root,$store,"$store\logs")) { Test-Folder61 $p }
        $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        $access = (Get-Acl -LiteralPath $store).GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])
        foreach ($rule in $access) {
            if ($rule.AccessControlType -eq 'Allow' -and $rule.IdentityReference.Value -notin @($sid,'S-1-5-18')) { throw 'ACL' }
        }
        [IO.File]::Open($log,'CreateNew','Write','Read').Dispose()
        $opened = $true
        Write-Log61 "Run=$run Operasi=$action Operator=Ananta Rizaldy Lubis Draf=ChatGPT Reviewer=Belum_dicatat"
        Write-Log61 'CMD=git --version, git rev-parse HEAD'
        $v = & git.exe --version 2>$null
        if ($LASTEXITCODE) { throw 'Git' }
        $head = & git.exe -C $repo rev-parse HEAD 2>$null
        if ($LASTEXITCODE -or $head -notmatch '^[a-f0-9]{40}$') { throw 'HEAD' }
        Write-Log61 "$v HEAD=$head"
        foreach ($f in 'locks','sql','partial','metadata','acuan') { Test-Folder61 "$store\$f" }
        Write-Log61 'CMD=FileShare.None kunci bersama backup, restore dan perubahan peran'
        $lock = [IO.File]::Open("$store\locks\bcdr.lock",'OpenOrCreate','ReadWrite','None')
        if ($action -eq 'disable') { & $work; Write-Log61 'Hasil=PASS Operasi=disable'; return }
        if ($env:DOCKER_HOST -or $env:DOCKER_CONTEXT) { throw 'Context' }
        $ctx = & docker.exe context show 2>$null
        if ($LASTEXITCODE -or $ctx -ne 'desktop-linux') { throw 'Context' }
        $free = (Get-PSDrive -Name $store.Substring(0,1)).Free
        Write-Log61 "CMD=Get-PSDrive FreeBytes=$free"
        if ($free -lt 5368709120) { throw 'Disk' }
        & $work
        Write-Log61 "Hasil=PASS Operasi=$action"
        Write-Host "PASS $action $run"
    } catch {
        if ($opened) {
            Write-Log61 "Hasil=GAGAL Baris=$($_.InvocationInfo.ScriptLineNumber) Jenis=$($_.Exception.GetType().Name)"
        }
        Write-Host "STOP $action $run. Periksa tahap terakhir pada log."
        exit 1
    } finally {
        if ($null -ne $lock) { $lock.Dispose() }
    }
}
function Read-Docker61([string[]]$params61) {
    $r = @(& docker.exe @params61 2>$null)
    if ($LASTEXITCODE -or $r.Count -ne 1) { throw 'Docker' }
    return $r[0]
}
function Get-Container61([string]$project,[string]$service) {
    $cid = Read-Docker61 @('ps','-aq','--no-trunc','--filter',"label=com.docker.compose.project=$project",'--filter',"label=com.docker.compose.service=$service",'--filter','label=com.docker.compose.oneoff=False')
    if ($cid -notmatch '^[0-9a-f]{64}$') { throw 'Container' }
    return $cid
}
function Read-Primary61 {
    Write-Log61 'CMD=docker inspect + psql SELECT recovery, mode, cluster, versi'
    $primaries = @()
    $cluster = ''
    foreach ($node in 'postgres-a','postgres-b') {
        $cid = Get-Container61 'bcdr-registrasi-impor' $node
        $health = Read-Docker61 @('inspect','-f','{{.State.Status}}|{{.State.Health.Status}}',$cid)
        if ($health -ne 'running|healthy') { throw 'Isolasi belum diverifikasi' }
        $cmd = 'set -e; export PGPASSWORD=$(cat /run/secrets/postgres_password); exec psql -XwqAt -v ON_ERROR_STOP=1 -U postgres -d registrasi_impor'
        $sql = "SELECT pg_is_in_recovery(),current_setting('transaction_read_only'),system_identifier,current_setting('server_version_num') FROM pg_control_system();"
        $r = $sql | & docker.exe exec -i $cid sh -c $cmd 2>$null
        if ($LASTEXITCODE -or $r -notmatch '^(f\|off|t\|on)\|([0-9]+)\|18[0-9]{4}$') { throw 'SQL' }
        $parts = $r -split '\|'
        if ($cluster -and $cluster -ne $parts[2]) { throw 'Cluster' }
        $cluster = $parts[2]
        Write-Log61 "Node=$node Recovery=$($parts[0]) ReadOnly=$($parts[1]) Versi=$($parts[3])"
        if ($parts[0] -eq 'f') { $primaries += [pscustomobject]@{Node=$node; Id=$cid; Cluster=$cluster} }
    }
    if ($primaries.Count -ne 1) { throw 'Primary' }
    return $primaries[0]
}
function New-Process61([string]$arguments) {
    $p = New-Object Diagnostics.Process
    $p.StartInfo.FileName = (Get-Command docker.exe -CommandType Application).Source
    $p.StartInfo.Arguments = $arguments
    $p.StartInfo.UseShellExecute = $false
    $p.StartInfo.RedirectStandardInput = $true
    $p.StartInfo.RedirectStandardOutput = $true
    $p.StartInfo.RedirectStandardError = $true
    if (!$p.Start()) { throw 'Docker' }
    return $p
}
