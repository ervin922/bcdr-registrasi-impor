param([switch]$Apply)
. "$PSScriptRoot\Common.ps1"
Invoke-Job62 'Failover' $Apply.IsPresent {
    if($Apply){Invoke-Switch62 a}else{Test-Pair62 a; Test-Route62 a}
}
