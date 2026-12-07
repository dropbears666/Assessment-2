
# Import the system administration module
Import-Module "$PSScriptRoot\system_adminV0_8.psm1" -Force


# Connect to a computer in the domain
$ServerName = Read-Host "Enter the server name"
$ps_session = Connect-ToComputer -ComputerName $ServerName


# Choose what function to test
Write-Host "=== SERVER TEST MENU ==="
Write-Host "1. Test server connection"
Write-Host "2. Test logging"
Write-Host "3. Promote Server to Domain Controller"
Write-Host "4. Create Organisational Units from CSV"
Write-Host "5. Create users from CSV"
Write-Host "6. Join a computer to the domain"
Write-Host "7. Configure DHCP Server"
Write-Host "8. Check top ten System errors"
Write-Host "9. Schedule daily Disk Cleanup"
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


elseif ($choice -eq "3") {
    $ServerIP = Read-Host "Enter the server IP address"
    Promote-ToDomainController -ServerIP $ServerIP
}


elseif ($choice -eq "4") {
    New-OrganisationalUnit -Session $ps_session -CSVPath "C:\ICTNWK428_Assessment2\ADUsers.csv"
    Write-Host "Organisational Unit creation completed"
}


elseif ($choice -eq "5") {
    New-DomainUsers -Session $ps_session -CSVPath "C:\ICTNWK428_Assessment2\ADUsers.csv"
    Write-Log -Task "Created domain users from CSV file" -Session $ps_session
    Write-Host "User creation completed"
}


elseif ($choice -eq "6") {
    Join-ComputerToDomain
    Write-Log -Task "Tested joining a computer to the domain" -Session $ps_session
}


elseif ($choice -eq "7") {
    Configure-DHCP
    Write-Log -Task "Configured and checked DHCP service" -Session $ps_session
}

elseif ($choice -eq "8") {
    $ComputerIP = Read-Host "Enter the target computer IP address"
    Get-TopTenErrors -ComputerIP $ComputerIP
    Write-Log -Task "Checked the top ten System errors" -Session $ps_session
}


elseif ($choice -eq "9") {
    $ComputerIP = Read-Host "Enter the target computer IP address (leave blank for localhost)"

    if ($ComputerIP -eq "") {
        Register-DiskCleanup
    }
    else {
        Register-DiskCleanup -ComputerIP $ComputerIP
    }

    Write-Log -Task "Scheduled daily Disk Cleanup task" -Session $ps_session
}




elseif ($choice -eq "15") {
    Test-Server -Session $ps_session
    Write-Log -Task "Testing all functions" -Session $ps_session
    Write-Host "All function test completed"
}


else {
    Write-Host "Invalid option"
}


# Display the log file and close the session
if ($ps_session.State -eq "Opened") {
    Invoke-Command -Session $ps_session -ScriptBlock {
        Get-Content "C:\ICTNWK428_Assessment2\logs.txt"
    }

    Remove-PSSession -Session $ps_session
}
