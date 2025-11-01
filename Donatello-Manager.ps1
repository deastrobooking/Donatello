# Donatello-Manager.ps1
# Main PowerShell script for managing Donatello datasets

[CmdletBinding()]
param(
    [Parameter(Mandatory=$true, Position=0)]
    [ValidateSet("update", "sync", "backup", "verify", "status", "help")]
    [string]$Action,
    
    [Parameter(Mandatory=$false)]
    [string[]]$Datasets = @(),
    
    [Parameter(Mandatory=$false)]
    [switch]$All,
    
    [Parameter(Mandatory=$false)]
    [switch]$Force,
    
    [Parameter(Mandatory=$false)]
    [switch]$Parallel,
    
    [Parameter(Mandatory=$false)]
    [string]$Config = ".\config\datasets.json"
)

# Function to write colored output
function Write-ColorOutput {
    param([string]$Message, [string]$Color = "White")
    Write-Host $Message -ForegroundColor $Color
}

# Function to show help
function Show-Help {
    Write-ColorOutput "🐢 Donatello Dataset Manager" "Cyan"
    Write-ColorOutput "============================" "Cyan"
    Write-ColorOutput ""
    Write-ColorOutput "USAGE:" "Yellow"
    Write-ColorOutput "  .\Donatello-Manager.ps1 <action> [options]" "White"
    Write-ColorOutput ""
    Write-ColorOutput "ACTIONS:" "Yellow"
    Write-ColorOutput "  update   - Update specified datasets or all datasets" "White"
    Write-ColorOutput "  sync     - Sync branches across datasets" "White"
    Write-ColorOutput "  backup   - Create backups of datasets" "White"
    Write-ColorOutput "  verify   - Verify dataset integrity" "White"
    Write-ColorOutput "  status   - Show current status of datasets" "White"
    Write-ColorOutput "  help     - Show this help message" "White"
    Write-ColorOutput ""
    Write-ColorOutput "OPTIONS:" "Yellow"
    Write-ColorOutput "  -Datasets <names>  - Comma-separated list of dataset names" "White"
    Write-ColorOutput "  -All               - Apply action to all configured datasets" "White"
    Write-ColorOutput "  -Force             - Force operation (overwrite existing)" "White"
    Write-ColorOutput "  -Parallel          - Run operations in parallel where possible" "White"
    Write-ColorOutput "  -Config <path>     - Path to configuration file" "White"
    Write-ColorOutput ""
    Write-ColorOutput "EXAMPLES:" "Yellow"
    Write-ColorOutput "  .\Donatello-Manager.ps1 update -All" "Green"
    Write-ColorOutput "  .\Donatello-Manager.ps1 update -Datasets 'numina-math-cot','metamath-qa'" "Green"
    Write-ColorOutput "  .\Donatello-Manager.ps1 backup -All -Force" "Green"
    Write-ColorOutput "  .\Donatello-Manager.ps1 verify -Datasets 'python-alpaca-143k'" "Green"
    Write-ColorOutput "  .\Donatello-Manager.ps1 status" "Green"
}

# Function to get dataset status
function Get-DatasetStatus {
    $BaseDir = ".\datasets"
    
    if (!(Test-Path $BaseDir)) {
        Write-ColorOutput "📁 No datasets directory found" "Yellow"
        return
    }
    
    $DatasetDirs = Get-ChildItem -Path $BaseDir -Directory
    
    if ($DatasetDirs.Count -eq 0) {
        Write-ColorOutput "📁 No datasets found in $BaseDir" "Yellow"
        return
    }
    
    Write-ColorOutput "📊 Dataset Status Overview" "Cyan"
    Write-ColorOutput "==========================" "Cyan"
    
    foreach ($Dir in $DatasetDirs) {
        $IsGitRepo = Test-Path (Join-Path $Dir.FullName ".git")
        $FileCount = (Get-ChildItem -Path $Dir.FullName -File -Recurse).Count
        $Size = (Get-ChildItem -Path $Dir.FullName -File -Recurse | Measure-Object -Property Length -Sum).Sum
        
        $SizeFormatted = if ($Size -gt 1GB) { 
            "{0:N2} GB" -f ($Size / 1GB)
        } elseif ($Size -gt 1MB) {
            "{0:N2} MB" -f ($Size / 1MB)
        } elseif ($Size -gt 1KB) {
            "{0:N2} KB" -f ($Size / 1KB)
        } else {
            "$Size B"
        }
        
        Write-ColorOutput "`n📦 $($Dir.Name)" "Yellow"
        Write-ColorOutput "  📁 Files: $FileCount" "Gray"
        Write-ColorOutput "  📏 Size: $SizeFormatted" "Gray"
        Write-ColorOutput "  🔧 Git: $(if ($IsGitRepo) { 'Yes' } else { 'No' })" "Gray"
        
        if ($IsGitRepo) {
            Push-Location $Dir.FullName
            try {
                $Branch = git rev-parse --abbrev-ref HEAD 2>$null
                $LastCommit = git log --oneline -1 2>$null
                $Status = git status --porcelain 2>$null
                
                Write-ColorOutput "  🌿 Branch: $Branch" "Gray"
                Write-ColorOutput "  📝 Last: $LastCommit" "Gray"
                
                if ($Status) {
                    Write-ColorOutput "  ⚠️  Status: Modified" "Yellow"
                } else {
                    Write-ColorOutput "  ✅ Status: Clean" "Green"
                }
            }
            finally {
                Pop-Location
            }
        }
    }
}

# Main execution
try {
    # Show header
    Write-ColorOutput "🐢 Donatello Dataset Manager v1.0" "Cyan"
    Write-ColorOutput "====================================" "Cyan"
    
    switch ($Action.ToLower()) {
        "help" {
            Show-Help
            exit 0
        }
        
        "status" {
            Get-DatasetStatus
            exit 0
        }
        
        "update" {
            if ($All) {
                Write-ColorOutput "🔄 Updating all datasets..." "Blue"
                $ScriptPath = Join-Path $PSScriptRoot "scripts\Update-AllDatasets.ps1"
                $Params = @{ ConfigFile = $Config }
                if ($Force) { $Params.ForceUpdate = $true }
                if ($Parallel) { $Params.ParallelExecution = $true }
                & $ScriptPath @Params
            }
            elseif ($Datasets.Count -gt 0) {
                Write-ColorOutput "🔄 Updating specific datasets..." "Blue"
                $ScriptPath = Join-Path $PSScriptRoot "scripts\Update-HFDataset.ps1"
                
                foreach ($Dataset in $Datasets) {
                    $LocalPath = Join-Path ".\datasets" $Dataset
                    $Params = @{
                        DatasetName = $Dataset
                        LocalPath = $LocalPath
                    }
                    if ($Force) { $Params.ForceUpdate = $true }
                    & $ScriptPath @Params
                }
            }
            else {
                Write-ColorOutput "❌ Please specify datasets with -Datasets or use -All" "Red"
                exit 1
            }
        }
        
        "sync" {
            Write-ColorOutput "🔄 Syncing dataset branches..." "Blue"
            $ScriptPath = Join-Path $PSScriptRoot "scripts\Sync-DatasetBranches.ps1"
            $Params = @{}
            if ($Datasets.Count -gt 0) { $Params.DatasetFilter = $Datasets }
            & $ScriptPath @Params
        }
        
        "backup" {
            Write-ColorOutput "💾 Creating dataset backups..." "Blue"
            $ScriptPath = Join-Path $PSScriptRoot "scripts\Backup-Datasets.ps1"
            $Params = @{}
            if ($Datasets.Count -gt 0) { $Params.DatasetFilter = $Datasets }
            if ($Force) { $Params.Force = $true }
            & $ScriptPath @Params
        }
        
        "verify" {
            Write-ColorOutput "🔍 Verifying dataset integrity..." "Blue"
            $ScriptPath = Join-Path $PSScriptRoot "scripts\Verify-DatasetIntegrity.ps1"
            $Params = @{
                CheckLFSFiles = $true
                ValidateJSONFiles = $true
                CheckFileConsistency = $true
                GenerateReport = $true
            }
            if ($Datasets.Count -gt 0) { $Params.DatasetFilter = $Datasets }
            & $ScriptPath @Params
        }
        
        default {
            Write-ColorOutput "❌ Unknown action: $Action" "Red"
            Write-ColorOutput "Use 'help' action to see available commands" "Yellow"
            exit 1
        }
    }
}
catch {
    Write-ColorOutput "❌ Error: $($_.Exception.Message)" "Red"
    exit 1
}