# Sync-DatasetBranches.ps1
# PowerShell script to sync specific branches across multiple datasets

[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)]
    [string[]]$Branches = @("main", "dev", "experimental"),
    
    [Parameter(Mandatory=$false)]
    [string]$BaseDirectory = ".\datasets",
    
    [Parameter(Mandatory=$false)]
    [string[]]$DatasetFilter = @(),
    
    [Parameter(Mandatory=$false)]
    [switch]$CreateMissingBranches,
    
    [Parameter(Mandatory=$false)]
    [switch]$DryRun
)

# Function to write colored output
function Write-ColorOutput {
    param([string]$Message, [string]$Color = "White")
    Write-Host $Message -ForegroundColor $Color
}

# Function to get all dataset directories
function Get-DatasetDirectories {
    if (!(Test-Path $BaseDirectory)) {
        return @()
    }
    
    $Dirs = Get-ChildItem -Path $BaseDirectory -Directory
    
    if ($DatasetFilter.Count -gt 0) {
        $Dirs = $Dirs | Where-Object { $_.Name -in $DatasetFilter }
    }
    
    return $Dirs | Where-Object { Test-Path (Join-Path $_.FullName ".git") }
}

# Function to sync branches for a dataset
function Sync-DatasetBranches {
    param(
        [System.IO.DirectoryInfo]$DatasetDir,
        [string[]]$BranchesToSync
    )
    
    $DatasetName = $DatasetDir.Name
    Write-ColorOutput "`n🔄 Syncing branches for: $DatasetName" "Cyan"
    
    Push-Location $DatasetDir.FullName
    try {
        # Fetch all remote branches
        if (!$DryRun) {
            Write-ColorOutput "  📡 Fetching remote branches..." "Blue"
            git fetch --all --prune
        }
        
        # Get current branch
        $CurrentBranch = git rev-parse --abbrev-ref HEAD
        Write-ColorOutput "  🌿 Current branch: $CurrentBranch" "Gray"
        
        # Get available remote branches
        $RemoteBranches = git branch -r | ForEach-Object { $_.Trim() -replace '^origin/', '' } | Where-Object { $_ -notlike '*HEAD*' }
        Write-ColorOutput "  📋 Available remote branches: $($RemoteBranches -join ', ')" "Gray"
        
        $SyncResults = @()
        
        foreach ($Branch in $BranchesToSync) {
            Write-ColorOutput "`n  🌿 Processing branch: $Branch" "Yellow"
            
            # Check if branch exists locally
            $LocalBranchExists = (git branch --list $Branch) -ne ""
            
            # Check if branch exists remotely
            $RemoteBranchExists = $Branch -in $RemoteBranches
            
            if ($RemoteBranchExists) {
                if ($LocalBranchExists) {
                    # Update existing local branch
                    Write-ColorOutput "    ⬇️  Updating local branch..." "Blue"
                    if (!$DryRun) {
                        git checkout $Branch
                        $PullResult = git pull origin $Branch
                        
                        if ($LASTEXITCODE -eq 0) {
                            Write-ColorOutput "    ✅ Successfully updated $Branch" "Green"
                            $SyncResults += @{ Branch = $Branch; Status = "Updated"; Message = "Success" }
                        }
                        else {
                            Write-ColorOutput "    ❌ Failed to update $Branch" "Red"
                            $SyncResults += @{ Branch = $Branch; Status = "Failed"; Message = "Pull failed" }
                        }
                    }
                    else {
                        Write-ColorOutput "    🔍 [DRY RUN] Would update $Branch" "Magenta"
                        $SyncResults += @{ Branch = $Branch; Status = "DryRun"; Message = "Would update" }
                    }
                }
                else {
                    # Create new local branch from remote
                    if ($CreateMissingBranches) {
                        Write-ColorOutput "    🆕 Creating local branch from remote..." "Green"
                        if (!$DryRun) {
                            git checkout -b $Branch origin/$Branch
                            
                            if ($LASTEXITCODE -eq 0) {
                                Write-ColorOutput "    ✅ Successfully created $Branch" "Green"
                                $SyncResults += @{ Branch = $Branch; Status = "Created"; Message = "Success" }
                            }
                            else {
                                Write-ColorOutput "    ❌ Failed to create $Branch" "Red"
                                $SyncResults += @{ Branch = $Branch; Status = "Failed"; Message = "Creation failed" }
                            }
                        }
                        else {
                            Write-ColorOutput "    🔍 [DRY RUN] Would create $Branch" "Magenta"
                            $SyncResults += @{ Branch = $Branch; Status = "DryRun"; Message = "Would create" }
                        }
                    }
                    else {
                        Write-ColorOutput "    ⏭️  Skipping $Branch (local branch doesn't exist)" "Yellow"
                        $SyncResults += @{ Branch = $Branch; Status = "Skipped"; Message = "Local branch missing" }
                    }
                }
            }
            else {
                Write-ColorOutput "    ⚠️  Remote branch $Branch not found" "Yellow"
                $SyncResults += @{ Branch = $Branch; Status = "NotFound"; Message = "Remote branch missing" }
            }
        }
        
        # Return to original branch
        if (!$DryRun -and $CurrentBranch -ne (git rev-parse --abbrev-ref HEAD)) {
            Write-ColorOutput "`n  🔄 Returning to original branch: $CurrentBranch" "Blue"
            git checkout $CurrentBranch
        }
        
        return @{
            Dataset = $DatasetName
            Results = $SyncResults
            Success = ($SyncResults | Where-Object { $_.Status -eq "Failed" }).Count -eq 0
        }
    }
    catch {
        Write-ColorOutput "  ❌ Error syncing $DatasetName`: $($_.Exception.Message)" "Red"
        return @{
            Dataset = $DatasetName
            Results = @()
            Success = $false
            Error = $_.Exception.Message
        }
    }
    finally {
        Pop-Location
    }
}

# Main execution
try {
    Write-ColorOutput "🐢 Donatello Branch Synchronizer" "Cyan"
    Write-ColorOutput "=================================" "Cyan"
    
    if ($DryRun) {
        Write-ColorOutput "🔍 DRY RUN MODE - No changes will be made" "Magenta"
    }
    
    Write-ColorOutput "🌿 Branches to sync: $($Branches -join ', ')" "Green"
    Write-ColorOutput "📁 Base directory: $BaseDirectory" "Green"
    
    # Get dataset directories
    $DatasetDirs = Get-DatasetDirectories
    
    if ($DatasetDirs.Count -eq 0) {
        throw "No dataset directories found in $BaseDirectory"
    }
    
    Write-ColorOutput "📊 Found $($DatasetDirs.Count) dataset(s) to process" "Blue"
    
    if ($DatasetFilter.Count -gt 0) {
        Write-ColorOutput "🎯 Filtering datasets: $($DatasetFilter -join ', ')" "Blue"
    }
    
    $AllResults = @()
    $StartTime = Get-Date
    
    foreach ($DatasetDir in $DatasetDirs) {
        $Result = Sync-DatasetBranches -DatasetDir $DatasetDir -BranchesToSync $Branches
        $AllResults += $Result
    }
    
    # Display summary
    $EndTime = Get-Date
    $Duration = $EndTime - $StartTime
    
    Write-ColorOutput "`n📊 Synchronization Summary" "Cyan"
    Write-ColorOutput "==========================" "Cyan"
    
    $SuccessfulDatasets = ($AllResults | Where-Object { $_.Success }).Count
    $FailedDatasets = ($AllResults | Where-Object { -not $_.Success }).Count
    
    Write-ColorOutput "✅ Successful datasets: $SuccessfulDatasets" "Green"
    Write-ColorOutput "❌ Failed datasets: $FailedDatasets" "Red"
    Write-ColorOutput "⏱️  Total time: $($Duration.ToString('mm\:ss'))" "Blue"
    
    # Detailed results
    foreach ($Result in $AllResults) {
        Write-ColorOutput "`n📦 Dataset: $($Result.Dataset)" "Yellow"
        
        if ($Result.Error) {
            Write-ColorOutput "  ❌ Error: $($Result.Error)" "Red"
        }
        else {
            foreach ($BranchResult in $Result.Results) {
                $StatusColor = switch ($BranchResult.Status) {
                    "Updated" { "Green" }
                    "Created" { "Green" }
                    "Failed" { "Red" }
                    "Skipped" { "Yellow" }
                    "NotFound" { "Yellow" }
                    "DryRun" { "Magenta" }
                    default { "Gray" }
                }
                
                Write-ColorOutput "  🌿 $($BranchResult.Branch): $($BranchResult.Status) - $($BranchResult.Message)" $StatusColor
            }
        }
    }
    
    Write-ColorOutput "`n🎉 Branch synchronization completed!" "Green"
    
    if ($FailedDatasets -gt 0) {
        exit 1
    }
}
catch {
    Write-ColorOutput "❌ Branch sync failed: $($_.Exception.Message)" "Red"
    exit 1
}