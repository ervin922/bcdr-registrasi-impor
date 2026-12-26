. "$PSScriptRoot\Common.ps1"
Invoke-Job62 'Topology' $false {
    $s=$peer[$primary]
    if($managed -and (Get-Info62 $s).State.Status -eq 'exited'){
        Test-Node62 $primary primary
        Assert-Role62 ((Get-Timeline62 $primary) -ceq $timeline) 'TLI'
        Write-Role62 "Isolated=$s Backup=BLOCKED"
    }else{Test-Pair62 $primary}
    Test-Route62 $primary
}
