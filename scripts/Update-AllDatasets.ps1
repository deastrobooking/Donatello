# Update-AllDatasets.ps1
# PowerShell script to batch update all configured Hugging Face datasets

[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)]
    [string]$ConfigFile = ".\config\datasets.json",
    
    [Parameter(Mandatory=$false)]
    [string]$BaseDirectory = ".\datasets",
    
    [Parameter(Mandatory=$false)]
    [switch]$ForceUpdate,
    
    [Parameter(Mandatory=$false)]
    [switch]$ParallelExecution,
    
    [Parameter(Mandatory=$false)]
    [int]$MaxParallelJobs = 3
)

# Function to write colored output
function Write-ColorOutput {
    param([string]$Message, [string]$Color = "White")
    Write-Host $Message -ForegroundColor $Color
}

# Default dataset configuration if config file doesn't exist
$DefaultDatasets = @(
    @{
        "name" = "AI-MO/NuminaMath-CoT"
        "local_path" = "numina-math-cot"
        "branch" = "main"
        "lfs" = $true
    },
    @{
        "name" = "meta-math/MetaMathQA"
        "local_path" = "metamath-qa"
        "branch" = "main"
        "lfs" = $true
    },
    @{
        "name" = "TIGER-Lab/MathInstruct"
        "local_path" = "math-instruct"
        "branch" = "main"
        "lfs" = $true
    },
    @{
        "name" = "microsoft/orca-math-word-problems-200k"
        "local_path" = "orca-math-200k"
        "branch" = "main"
        "lfs" = $true
    },
    @{
        "name" = "m-a-p/CodeFeedback-Filtered-Instruction"
        "local_path" = "code-feedback-filtered"
        "branch" = "main"
        "lfs" = $true
    },
    @{
        "name" = "Vezora/Tested-143k-Python-Alpaca"
        "local_path" = "python-alpaca-143k"
        "branch" = "main"
        "lfs" = $true
    },
    @{
        "name" = "gretelai/synthetic_text_to_sql"
        "local_path" = "synthetic-text-to-sql"
        "branch" = "main"
        "lfs" = $true
    }
)

# Function to load dataset configuration
function Get-DatasetConfig {
    if (Test-Path $ConfigFile) {
        Write-ColorOutput "📄 Loading configuration from: $ConfigFile" "Blue"
        try {
            $config = Get-Content $ConfigFile | ConvertFrom-Json
            return $config.datasets
        }
        catch {
            Write-ColorOutput "⚠️  Failed to parse config file. Using default configuration." "Yellow"
            return $DefaultDatasets
        }
    }
    else {
        Write-ColorOutput "📄 Config file not found. Creating default configuration..." "Yellow"
        
        # Create config directory if it doesn't exist
        $ConfigDir = Split-Path $ConfigFile -Parent
        if (!(Test-Path $ConfigDir)) {
            New-Item -Path $ConfigDir -ItemType Directory -Force | Out-Null
        }
        
        # Create default config file
        $DefaultConfig = @{
            "datasets" = $DefaultDatasets
            "base_directory" = $BaseDirectory
            "default_branch" = "main"
            "created_date" = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        }
        
        $DefaultConfig | ConvertTo-Json -Depth 3 | Set-Content $ConfigFile
        Write-ColorOutput "✅ Default configuration created at: $ConfigFile" "Green"
        
        return $DefaultDatasets
    }
}

# Function to update a single dataset
function Update-SingleDataset {
    param(
        [hashtable]$Dataset,
        [string]$BaseDir,
        [switch]$Force
    )
    
    $DatasetName = $Dataset.name
    $LocalPath = Join-Path $BaseDir $Dataset.local_path
    $Branch = if ($Dataset.branch) { $Dataset.branch } else { "main" }
    $UseLFS = if ($Dataset.lfs -ne $null) { $Dataset.lfs } else { $true }
    
    Write-ColorOutput "`n🔄 Processing: $DatasetName" "Cyan"
    
    # Build parameters for Update-HFDataset.ps1
    $UpdateParams = @{
        DatasetName = $DatasetName
        LocalPath = $LocalPath
        Branch = $Branch
    }
    
    if ($Force) {
        $UpdateParams.ForceUpdate = $true
    }
    
    if (-not $UseLFS) {
        $UpdateParams.LFS = $false
    }
    
    try {
        # Call the individual update script
        $ScriptPath = Join-Path $PSScriptRoot "Update-HFDataset.ps1"
        if (Test-Path $ScriptPath) {
            & $ScriptPath @UpdateParams
        }
        else {
            throw "Update-HFDataset.ps1 not found at: $ScriptPath"
        }
        
        return @{ Success = $true; Dataset = $DatasetName; Message = "Updated successfully" }
    }
    catch {
        Write-ColorOutput "❌ Failed to update $DatasetName`: $($_.Exception.Message)" "Red"
        return @{ Success = $false; Dataset = $DatasetName; Message = $_.Exception.Message }
    }
}

# Main execution
try {
    Write-ColorOutput "🐢 Donatello Batch Dataset Updater" "Cyan"
    Write-ColorOutput "====================================" "Cyan"
    
    # Create base directory if it doesn't exist
    if (!(Test-Path $BaseDirectory)) {
        Write-ColorOutput "📁 Creating base directory: $BaseDirectory" "Blue"
        New-Item -Path $BaseDirectory -ItemType Directory -Force | Out-Null
    }
    
    # Load dataset configuration
    $Datasets = Get-DatasetConfig
    
    if ($Datasets.Count -eq 0) {
        throw "No datasets configured"
    }
    
    Write-ColorOutput "📊 Found $($Datasets.Count) datasets to process" "Green"
    
    $Results = @()
    $StartTime = Get-Date
    
    if ($ParallelExecution) {
        Write-ColorOutput "⚡ Running parallel updates (Max jobs: $MaxParallelJobs)..." "Yellow"
        
        $Jobs = @()
        foreach ($Dataset in $Datasets) {
            # Wait if we have too many jobs running
            while ((Get-Job -State Running).Count -ge $MaxParallelJobs) {
                Start-Sleep -Seconds 2
            }
            
            $Job = Start-Job -ScriptBlock {
                param($Dataset, $BaseDir, $Force, $ScriptRoot)
                
                # Source the update function
                $UpdateScript = Join-Path $ScriptRoot "Update-HFDataset.ps1"
                if (Test-Path $UpdateScript) {
                    # Execute update script
                    $DatasetName = $Dataset.name
                    $LocalPath = Join-Path $BaseDir $Dataset.local_path
                    $Branch = if ($Dataset.branch) { $Dataset.branch } else { "main" }
                    
                    $UpdateParams = @{
                        DatasetName = $DatasetName
                        LocalPath = $LocalPath
                        Branch = $Branch
                    }
                    
                    if ($Force) { $UpdateParams.ForceUpdate = $true }
                    if ($Dataset.lfs -eq $false) { $UpdateParams.LFS = $false }
                    
                    try {
                        & $UpdateScript @UpdateParams
                        return @{ Success = $true; Dataset = $DatasetName; Message = "Updated successfully" }
                    }
                    catch {
                        return @{ Success = $false; Dataset = $DatasetName; Message = $_.Exception.Message }
                    }
                }
                else {
                    return @{ Success = $false; Dataset = $Dataset.name; Message = "Update script not found" }
                }
            } -ArgumentList $Dataset, $BaseDirectory, $ForceUpdate, $PSScriptRoot
            
            $Jobs += $Job
        }
        
        # Wait for all jobs to complete and collect results
        Write-ColorOutput "⏳ Waiting for all jobs to complete..." "Blue"
        $Results = $Jobs | Wait-Job | Receive-Job
        $Jobs | Remove-Job
    }
    else {
        Write-ColorOutput "🔄 Running sequential updates..." "Yellow"
        
        foreach ($Dataset in $Datasets) {
            $Result = Update-SingleDataset -Dataset $Dataset -BaseDir $BaseDirectory -Force:$ForceUpdate
            $Results += $Result
        }
    }
    
    # Display summary
    $EndTime = Get-Date
    $Duration = $EndTime - $StartTime
    
    Write-ColorOutput "`n📊 Update Summary" "Cyan"
    Write-ColorOutput "=================" "Cyan"
    
    $SuccessCount = ($Results | Where-Object { $_.Success }).Count
    $FailedCount = ($Results | Where-Object { -not $_.Success }).Count
    
    Write-ColorOutput "✅ Successful: $SuccessCount" "Green"
    Write-ColorOutput "❌ Failed: $FailedCount" "Red"
    Write-ColorOutput "⏱️  Total time: $($Duration.ToString('mm\:ss'))" "Blue"
    
    if ($FailedCount -gt 0) {
        Write-ColorOutput "`n❌ Failed Updates:" "Red"
        $Results | Where-Object { -not $_.Success } | ForEach-Object {
            Write-ColorOutput "  • $($_.Dataset): $($_.Message)" "Red"
        }
    }
    
    Write-ColorOutput "`n🎉 Batch update completed!" "Green"
}
catch {
    Write-ColorOutput "❌ Batch update failed: $($_.Exception.Message)" "Red"
    exit 1
}