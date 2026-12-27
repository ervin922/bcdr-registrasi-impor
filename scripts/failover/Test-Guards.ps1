. "$PSScriptRoot\Common.ps1"
$valid=@{Direction='a';Isolated=$true;Blocked=$true;Standby=$true;Replayed=$true;Timeline=$true;Drained=$true;FinalWal=$true;Reference=$true}
$count=0
foreach($target in 'a','b'){
    $valid.Direction=$target
    Assert-Promotion62 $valid
    $count++
    foreach($k in $valid.Keys){
        if($target -eq 'b' -and $k -in 'Drained','FinalWal','Reference'){continue}
        foreach($bad in @($false,'False',$null)){
            $trial=$valid.Clone()
            if($null -eq $bad){$trial.Remove($k)}else{$trial[$k]=$bad}
            $denied=$false
            try{Assert-Promotion62 $trial}catch{$denied=$_.Exception.Message -like 'STOP_*'}
            Assert-Role62 $denied "TEST_$k"
            $count++
        }
    }
}
Write-Host "PASS=$count"
