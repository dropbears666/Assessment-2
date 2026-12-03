#New-Item -Path "C:\ICTNWK428_Assessment2" -ItemType Directory -Force  # Create the folder for assignment, 
#Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned # Allows scripts for current user
#notepad C:\ICTNWK428_Assessment2\system_admin.psm1 # Create the script moduel file
#Uncomment if needed to make above again


#__________________________________________________
# Part 1 - LOG 

# Import the system administration module
Import-Module "$PSScriptRoot\system_adminV0_1.psm1" -Force

# Connect to Server1
$cred = Get-Credential
$ps_session = New-PSSession -ComputerName 192.168.1.10 -Credential $cred

# Test the logging function
Write-Log -Task "Testing the logging function" -Session $ps_session

# Display the log file from Server1
Invoke-Command -Session $ps_session -ScriptBlock {
    Get-Content "C:\ICTNWK428_Assessment2\logs.txt"
}

# Close the remote session
Remove-PSSession -Session $ps_session
