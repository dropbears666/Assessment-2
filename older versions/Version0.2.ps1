#New-Item -Path "C:\ICTNWK428_Assessment2" -ItemType Directory -Force  # Create the folder for assignment, 
#Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned # Allows scripts for current user
#notepad C:\ICTNWK428_Assessment2\system_admin.psm1 # Create the script moduel file
#Uncomment if needed to make above again


#__________________________________________________
# Part 1 - LOG 


# Import the system administration module
Import-Module "$PSScriptRoot\system_adminV0_2.psm1" -Force

# Connect to Server1
$ps_session = Connect-ToComputer -ServerIP "192.168.1.10"

# Choose what function to test
Write-Host "=== SERVER TEST MENU ==="
Write-Host "1. Test server connection"
Write-Host "2. Test logging"












Write-Host "15. Test both"

$choice = Read-Host "Select an option"

if ($choice -eq "1") {
    Test-Server -Session $ps_session
    Write-Log -Task "Testing the connection to server" -Session $ps_session
        Write-Host "Server connection test completed"
}
elseif ($choice -eq "2") {
    Write-Log -Task "Testing the logging function" -Session $ps_session
    Write-Host "Logging test completed"
}
elseif ($choice -eq "15") {
    Test-Server -Session $ps_session
    Write-Log -Task "Testing all functions" -Session $ps_session
    Write-Host "All function test completed"
}
else {
    Write-Host "Invalid option"
}

# Display the log file from Server1
Invoke-Command -Session $ps_session -ScriptBlock {
    Get-Content "C:\ICTNWK428_Assessment2\logs.txt"
}

# Close the remote session
Remove-PSSession -Session $ps_session



