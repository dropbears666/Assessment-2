
# Import the system administration module
Import-Module "$PSScriptRoot\system_adminV0_12.psm1" -Force


# Connect to Server1
$ServerName = Read-Host "Enter the server name"
$Credential = Get-Credential -Message "Enter domain Administrator credentials"

try {
    $ps_session = New-PSSession -ComputerName $ServerName -Credential $Credential -ErrorAction Stop
    Write-Host "Connected to $ServerName successfully."
}
catch {
    Write-Host "Unable to connect to $ServerName : $($_.Exception.Message)" -ForegroundColor Red
    return
}


# Choose what function to run
Write-Host ""
Write-Host "=== SERVER ADMINISTRATION MENU ==="
Write-Host ""
Write-Host "1. Promote Server to Domain Controller"
Write-Host "2. Create Organisational Units from CSV"
Write-Host "3. Create users from CSV"
Write-Host "4. Join a computer to the domain"
Write-Host "5. Configure DHCP Server"
Write-Host "6. Check top ten System errors"
Write-Host "7. Schedule daily Disk Cleanup"
Write-Host "8. Map shared drive as S:"
Write-Host ""

$choice = Read-Host "Select an option"


if ($choice -eq "1") {
    $ServerIP = Read-Host "Enter the server IP address"
    Promote-ToDomainController -ServerIP $ServerIP
}

elseif ($choice -eq "2") {
    New-OrganisationalUnit -Session $ps_session -CSVPath "C:\ICTNWK428_Assessment2\ADUsers.csv"
    Write-Host "Organisational Unit creation completed"
}

elseif ($choice -eq "3") {
    New-DomainUsers -Session $ps_session -CSVPath "C:\ICTNWK428_Assessment2\ADUsers.csv"
    Write-Log -Task "Created domain users from CSV file" -Session $ps_session
    Write-Host "User creation completed"
}

elseif ($choice -eq "4") {
    Join-ComputerToDomain
    Write-Log -Task "Tested joining a computer to the domain" -Session $ps_session
}

elseif ($choice -eq "5") {
    Configure-DHCP
    Write-Log -Task "Configured and checked DHCP service" -Session $ps_session
}

elseif ($choice -eq "6") {
    $ComputerIP = Read-Host "Enter the target computer IP address"
    Get-TopTenErrors -ComputerIP $ComputerIP
    Write-Log -Task "Checked the top ten System errors" -Session $ps_session
}

elseif ($choice -eq "7") {
    $ComputerIP = Read-Host "Enter the target computer IP address (leave blank for localhost)"

    if ($ComputerIP -eq "") {
        Register-DiskCleanup
    }
    else {
        Register-DiskCleanup -ComputerIP $ComputerIP
    }

    Write-Log -Task "Scheduled daily Disk Cleanup task" -Session $ps_session
}

elseif ($choice -eq "8") {
    Map-SharedDrive
    Write-Log -Task "Mapped the shared drive as S:" -Session $ps_session
}

else {
    Write-Host "Invalid option"
}


# Display the log file and close the session
if ($ps_session -and $ps_session.State -eq "Opened") {
    Invoke-Command -Session $ps_session -ScriptBlock {
        Get-Content "C:\ICTNWK428_Assessment2\logs.txt"
    }

    Remove-PSSession -Session $ps_session
}
