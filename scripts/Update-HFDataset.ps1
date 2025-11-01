# Update-HFDataset.ps1
# PowerShell script to clone or update Hugging Face datasets using git

[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [string]$DatasetName,
    
    [Parameter(Mandatory=$true)]
    [string]$LocalPath,
    
    [Parameter(Mandatory=$false)]
    [string]$Branch = "main",
    
    [Parameter(Mandatory=$false)]
    [switch]$ForceUpdate,
    
    [Parameter(Mandatory=$false)]
    [switch]$LFS = $true
)

# Function to write colored output
function Write-ColorOutput {
    param([string]$Message, [string]$Color = "White")
    Write-Host $Message -ForegroundColor $Color
}

# Function to check if git-lfs is installed
function Test-GitLFS {
    try {
        git lfs version | Out-Null
        return $true
    }
    catch {
        return $false
    }
}

# Main execution
try {
    Write-ColorOutput "🐢 Donatello Dataset Updater" "Cyan"
    Write-ColorOutput "================================" "Cyan"
    
    # Validate git installation
    if (!(Get-Command git -ErrorAction SilentlyContinue)) {
        throw "Git is not installed or not in PATH"
    }
    
    # Check git-lfs if required
    if ($LFS -and !(Test-GitLFS)) {
        Write-ColorOutput "⚠️  Git LFS not found. Installing..." "Yellow"
        # Attempt to install git-lfs (requires admin privileges)
        git lfs install
    }
    
    # Construct Hugging Face URL
    $HFUrl = "https://huggingface.co/datasets/$DatasetName"
    
    Write-ColorOutput "📦 Dataset: $DatasetName" "Green"
    Write-ColorOutput "📁 Local Path: $LocalPath" "Green"
    Write-ColorOutput "🌿 Branch: $Branch" "Green"
    
    # Check if directory exists
    if (Test-Path $LocalPath) {
        if ($ForceUpdate) {
            Write-ColorOutput "🔄 Force update enabled. Removing existing directory..." "Yellow"
            Remove-Item -Path $LocalPath -Recurse -Force
        }
        else {
            Write-ColorOutput "📂 Directory exists. Attempting to update..." "Blue"
            
            # Navigate to directory and pull updates
            Push-Location $LocalPath
            try {
                # Check if it's a git repository
                if (Test-Path ".git") {
                    Write-ColorOutput "⬇️  Pulling latest changes..." "Blue"
                    git checkout $Branch
                    git pull origin $Branch
                    
                    if ($LFS) {
                        Write-ColorOutput "📦 Updating LFS files..." "Blue"
                        git lfs pull
                    }
                }
                else {
                    throw "Directory exists but is not a git repository"
                }
            }
            finally {
                Pop-Location
            }
            
            Write-ColorOutput "✅ Dataset updated successfully!" "Green"
            return
        }
    }
    
    # Create parent directory if it doesn't exist
    $ParentDir = Split-Path $LocalPath -Parent
    if ($ParentDir -and !(Test-Path $ParentDir)) {
        Write-ColorOutput "📁 Creating parent directory: $ParentDir" "Blue"
        New-Item -Path $ParentDir -ItemType Directory -Force | Out-Null
    }
    
    # Clone the repository
    Write-ColorOutput "🔄 Cloning dataset from Hugging Face..." "Blue"
    
    if ($LFS) {
        git clone --branch $Branch $HFUrl $LocalPath
    }
    else {
        $env:GIT_LFS_SKIP_SMUDGE = "1"
        git clone --branch $Branch $HFUrl $LocalPath
        Remove-Item Env:GIT_LFS_SKIP_SMUDGE
    }
    
    if ($LASTEXITCODE -eq 0) {
        Write-ColorOutput "✅ Dataset cloned successfully!" "Green"
        
        # Display repository info
        Push-Location $LocalPath
        try {
            $CommitInfo = git log --oneline -1
            Write-ColorOutput "📊 Latest commit: $CommitInfo" "Gray"
            
            if ($LFS) {
                $LFSFiles = git lfs ls-files | Measure-Object | Select-Object -ExpandProperty Count
                Write-ColorOutput "📦 LFS files: $LFSFiles" "Gray"
            }
        }
        finally {
            Pop-Location
        }
    }
    else {
        throw "Git clone failed with exit code $LASTEXITCODE"
    }
}
catch {
    Write-ColorOutput "❌ Error: $($_.Exception.Message)" "Red"
    exit 1
}

Write-ColorOutput "🎉 Operation completed successfully!" "Green"