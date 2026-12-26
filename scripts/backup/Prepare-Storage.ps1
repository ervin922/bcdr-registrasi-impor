param([switch]$Approved)
if (!$Approved) { throw 'DRAF. Perlu persetujuan pembuatan penyimpanan.' }
. "$PSScriptRoot\Common.ps1"
$run = 'S61-' + (Get-Jam61).ToString('yyyyMMddHHmmssfff')
foreach ($p in @($root,"$root\bukti","$root\bukti\6.1")) { Test-Folder61 $p }
$folder = New-Item -ItemType Directory -Path "$root\bukti\6.1\$run"
$log = Join-Path $folder.FullName 'storage.log'
try {
    Write-Log61 "Run=$run Operator=Ananta Rizaldy Lubis Draf=ChatGPT Reviewer=Belum_dicatat"
    Write-Log61 'CMD=git --version dan pemeriksaan lokasi baru'
    $v = & git.exe --version 2>$null
    if ($LASTEXITCODE) { throw 'Git' }
    Write-Log61 "$v"
    if (Test-Path -LiteralPath $store) { throw 'Sudah ada' }
    if ((Get-PSDrive -Name $store.Substring(0,1)).Free -lt 5368709120) { throw 'Disk' }
    $acl = New-Object System.Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true,$false)
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $system = New-Object Security.Principal.SecurityIdentifier('S-1-5-18')
    foreach ($principal in $me,$system) {
        $rule = [Security.AccessControl.FileSystemAccessRule]::new(
            $principal,'FullControl','ContainerInherit, ObjectInherit','None','Allow'
        )
        $acl.AddAccessRule($rule)
    }
    Write-Log61 'CMD=Directory.CreateDirectory baru dengan ACL operator dan SYSTEM'
    $null = [IO.Directory]::CreateDirectory($store,$acl)
    foreach ($sub in 'logs','locks','sql','partial','metadata','acuan') {
        $null = New-Item -ItemType Directory -Path "$store\$sub"
    }
    foreach ($p in @($store,"$store\logs","$store\locks","$store\sql","$store\partial","$store\metadata","$store\acuan")) {
        Test-Folder61 $p
        $actual = Get-Acl -LiteralPath $p
        $rules = @($actual.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier]))
        $allowed = @($rules | Where-Object { $_.AccessControlType -eq 'Allow' } | ForEach-Object { $_.IdentityReference.Value })
        if ($allowed.Count -ne 2 -or $allowed -notcontains $me.Value -or $allowed -notcontains $system.Value) { throw 'ACL' }
    }
    Write-Log61 'Hasil=PASS Folder=7 ACL=operator_dan_SYSTEM'
} catch {
    Write-Log61 "Hasil=GAGAL Baris=$($_.InvocationInfo.ScriptLineNumber) Jenis=$($_.Exception.GetType().Name)"
    exit 1
}
