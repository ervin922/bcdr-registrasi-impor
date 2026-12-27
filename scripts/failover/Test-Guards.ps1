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
            $expected=if($k -ceq 'Direction'){'STOP_DIRECTION'}else{"STOP_$k"}
            $denied=$false
            try{
                Assert-Promotion62 $trial
            }catch{
                if($_.Exception.Message -cne $expected){throw}
                $denied=$true
            }
            Assert-Role62 $denied "TEST_$k"
            $count++
        }
    }
}
Assert-Role62 ($count -eq 47) 'TEST_COUNT'
Write-Host "PASS=$count"
