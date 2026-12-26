param([switch]$Apply)
. "$PSScriptRoot\Common.ps1"
Invoke-Job62 'Failback' $Apply.IsPresent {
    if($Apply){Invoke-Switch62 b}else{Test-Pair62 b; Test-Route62 b}
}
