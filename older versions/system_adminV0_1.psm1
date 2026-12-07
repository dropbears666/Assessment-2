
# Function to write log to logs.txt on Server1
function Write-Log {
    param (
        [Parameter(Mandatory = $true)]
        [string]$Task,

        [Parameter(Mandatory = $true)]
        [System.Management.Automation.Runspaces.PSSession]$Session
    )

    $DateTime = Get-Date -Format "dd/MM/yyyy HH:mm:ss"
    $LogEntry = "$DateTime - $Task"

    Invoke-Command -Session $Session -ScriptBlock {
        param ($Entry)

        # Create the log folder if it does not exist
        New-Item -Path "C:\ICTNWK428_Assessment2" -ItemType Directory -Force |
            Out-Null

        # Add the entry to the log file
        Add-Content -Path "C:\ICTNWK428_Assessment2\logs.txt" -Value $Entry
    } -ArgumentList $LogEntry
}

Export-ModuleMember -Function Write-Log
