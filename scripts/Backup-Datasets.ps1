# Backup-Datasets.ps1
# PowerShell script to create backups of dataset repositories

[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)]
    [string]$BaseDirectory = ".\datasets",
    
    [Parameter(Mandatory=$false)]
    [string]$BackupDirectory = ".\backups",
    
    [Parameter(Mandatory=$false)]
    [ValidateSet("zip", "tar", "copy")]
    [string]$BackupType = "zip",
    
    [Parameter(Mandatory=$false)]
    [string[]]$DatasetFilter = @(),
    
    [Parameter(Mandatory=$false)]
    [switch]$IncludeGitHistory,
    
    [Parameter(Mandatory=$false)]
    [switch]$CompressLFS,
    
    [Parameter(Mandatory=$false)]
    [int]$RetentionDays = 30
)

# Function to write colored output
function Write-ColorOutput {
    param([string]$Message, [string]$Color = "White")
    Write-Host $Message -ForegroundColor $Color
}

# Function to get human-readable size
function Get-HumanReadableSize {
    param([long]$Size)
    
    $Units = @("B", "KB", "MB", "GB", "TB")
    $UnitIndex = 0
    
    while ($Size -ge 1024 -and $UnitIndex -lt $Units.Length - 1) {
        $Size = $Size / 1024
        $UnitIndex++
    }
    
    return "{0:N2} {1}" -f $Size, $Units[$UnitIndex]
}

# Function to clean old backups
function Remove-OldBackups {
    param([string]$BackupDir, [int]$Days)
    
    if (!(Test-Path $BackupDir)) {
        return
    }
    
    $CutoffDate = (Get-Date).AddDays(-$Days)
    $OldBackups = Get-ChildItem -Path $BackupDir -File | Where-Object { $_.LastWriteTime -lt $CutoffDate }
    
    if ($OldBackups.Count -gt 0) {
        Write-ColorOutput "🗑️  Removing $($OldBackups.Count) old backup(s)..." "Yellow"
        
        foreach ($Backup in $OldBackups) {
            Write-ColorOutput "  🗑️  Removing: $($Backup.Name)" "Gray"
            Remove-Item $Backup.FullName -Force
        }
    }
}

# Function to create ZIP backup
function New-ZipBackup {
    param([string]$SourcePath, [string]$BackupPath, [string]$DatasetName, [switch]$IncludeGit)
    
    Write-ColorOutput "  📦 Creating ZIP backup..." "Blue"
    
    # Create temporary directory for staging
    $TempDir = Join-Path $env:TEMP "donatello-backup-$DatasetName-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    New-Item -Path $TempDir -ItemType Directory -Force | Out-Null
    
    try {
        $StagingPath = Join-Path $TempDir $DatasetName
        
        if ($IncludeGit) {
            # Copy everything including .git
            Copy-Item -Path $SourcePath -Destination $StagingPath -Recurse -Force
        }
        else {
            # Copy without .git directory
            robocopy $SourcePath $StagingPath /E /XD .git /NFL /NDL /NJH /NJS
        }
        
        # Create ZIP archive
        Compress-Archive -Path $StagingPath -DestinationPath $BackupPath -Force
        
        return $true
    }
    catch {
        Write-ColorOutput "  ❌ ZIP backup failed: $($_.Exception.Message)" "Red"
        return $false
    }
    finally {
        # Clean up temporary directory
        if (Test-Path $TempDir) {
            Remove-Item -Path $TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

# Function to create TAR backup
function New-TarBackup {
    param([string]$SourcePath, [string]$BackupPath, [string]$DatasetName, [switch]$IncludeGit)
    
    Write-ColorOutput "  📦 Creating TAR backup..." "Blue"
    
    try {
        Push-Location (Split-Path $SourcePath -Parent)
        
        $TarArgs = @(
            "-czf", $BackupPath
            "--exclude-caches-all"
        )
        
        if (-not $IncludeGit) {
            $TarArgs += "--exclude=.git"
        }
        
        $TarArgs += (Split-Path $SourcePath -Leaf)
        
        # Use tar command if available
        if (Get-Command tar -ErrorAction SilentlyContinue) {
            & tar @TarArgs
            return $LASTEXITCODE -eq 0
        }
        else {
            throw "tar command not available"
        }
    }
    catch {
        Write-ColorOutput "  ❌ TAR backup failed: $($_.Exception.Message)" "Red"
        return $false
    }
    finally {
        Pop-Location
    }
}

# Function to create copy backup
function New-CopyBackup {
    param([string]$SourcePath, [string]$BackupPath, [string]$DatasetName, [switch]$IncludeGit)
    
    Write-ColorOutput "  📦 Creating directory copy..." "Blue"
    
    try {
        if ($IncludeGit) {
            # Copy everything including .git
            Copy-Item -Path $SourcePath -Destination $BackupPath -Recurse -Force
        }
        else {
            # Use robocopy for better performance and exclude .git
            $Result = robocopy $SourcePath $BackupPath /E /XD .git /NFL /NDL /NJH /NJS
            
            # Robocopy exit codes: 0-7 are success, 8+ are errors
            return $LASTEXITCODE -lt 8
        }
        
        return $true
    }
    catch {
        Write-ColorOutput "  ❌ Copy backup failed: $($_.Exception.Message)" "Red"
        return $false
    }
}

# Function to backup a single dataset
function Backup-SingleDataset {
    param([System.IO.DirectoryInfo]$DatasetDir, [string]$BackupDir, [hashtable]$Options)
    
    $DatasetName = $DatasetDir.Name
    $Timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    
    Write-ColorOutput "`n📦 Backing up dataset: $DatasetName" "Cyan"
    
    # Check if it's a git repository
    $IsGitRepo = Test-Path (Join-Path $DatasetDir.FullName ".git")
    if (-not $IsGitRepo) {
        Write-ColorOutput "  ⚠️  Not a git repository, backing up as regular directory" "Yellow"
    }
    
    # Get repository info if it's a git repo
    if ($IsGitRepo) {
        Push-Location $DatasetDir.FullName
        try {
            $CommitHash = git rev-parse --short HEAD
            $BranchName = git rev-parse --abbrev-ref HEAD
            Write-ColorOutput "  📊 Branch: $BranchName, Commit: $CommitHash" "Gray"
        }
        finally {
            Pop-Location
        }
    }
    
    # Calculate source size
    $SourceSize = (Get-ChildItem -Path $DatasetDir.FullName -Recurse -File | Measure-Object -Property Length -Sum).Sum
    Write-ColorOutput "  📏 Source size: $(Get-HumanReadableSize $SourceSize)" "Gray"
    
    # Determine backup filename/path
    $BackupName = switch ($Options.BackupType) {
        "zip" { "$DatasetName-$Timestamp.zip" }
        "tar" { "$DatasetName-$Timestamp.tar.gz" }
        "copy" { "$DatasetName-$Timestamp" }
    }
    
    $BackupPath = Join-Path $BackupDir $BackupName
    
    # Create backup
    $StartTime = Get-Date
    $Success = switch ($Options.BackupType) {
        "zip" { New-ZipBackup -SourcePath $DatasetDir.FullName -BackupPath $BackupPath -DatasetName $DatasetName -IncludeGit:$Options.IncludeGitHistory }
        "tar" { New-TarBackup -SourcePath $DatasetDir.FullName -BackupPath $BackupPath -DatasetName $DatasetName -IncludeGit:$Options.IncludeGitHistory }
        "copy" { New-CopyBackup -SourcePath $DatasetDir.FullName -BackupPath $BackupPath -DatasetName $DatasetName -IncludeGit:$Options.IncludeGitHistory }
    }
    
    $EndTime = Get-Date
    $Duration = $EndTime - $StartTime
    
    if ($Success) {
        # Get backup size
        if ($Options.BackupType -eq "copy") {
            $BackupSize = (Get-ChildItem -Path $BackupPath -Recurse -File | Measure-Object -Property Length -Sum).Sum
        }
        else {
            $BackupSize = (Get-Item $BackupPath).Length
        }
        
        $CompressionRatio = if ($SourceSize -gt 0) { [math]::Round(($BackupSize / $SourceSize) * 100, 1) } else { 0 }
        
        Write-ColorOutput "  ✅ Backup completed successfully!" "Green"
        Write-ColorOutput "  📏 Backup size: $(Get-HumanReadableSize $BackupSize) ($CompressionRatio% of original)" "Gray"
        Write-ColorOutput "  ⏱️  Time: $($Duration.ToString('mm\:ss'))" "Gray"
        
        return @{
            Success = $true
            Dataset = $DatasetName
            BackupPath = $BackupPath
            SourceSize = $SourceSize
            BackupSize = $BackupSize
            CompressionRatio = $CompressionRatio
            Duration = $Duration
        }
    }
    else {
        Write-ColorOutput "  ❌ Backup failed!" "Red"
        
        return @{
            Success = $false
            Dataset = $DatasetName
            Error = "Backup operation failed"
            Duration = $Duration
        }
    }
}

# Main execution
try {
    Write-ColorOutput "🐢 Donatello Dataset Backup Tool" "Cyan"
    Write-ColorOutput "=================================" "Cyan"
    
    # Validate source directory
    if (!(Test-Path $BaseDirectory)) {
        throw "Base directory not found: $BaseDirectory"
    }
    
    # Create backup directory
    if (!(Test-Path $BackupDirectory)) {
        Write-ColorOutput "📁 Creating backup directory: $BackupDirectory" "Blue"
        New-Item -Path $BackupDirectory -ItemType Directory -Force | Out-Null
    }
    
    # Clean old backups
    if ($RetentionDays -gt 0) {
        Write-ColorOutput "🗑️  Cleaning backups older than $RetentionDays days..." "Yellow"
        Remove-OldBackups -BackupDir $BackupDirectory -Days $RetentionDays
    }
    
    # Get dataset directories
    $DatasetDirs = Get-ChildItem -Path $BaseDirectory -Directory
    
    if ($DatasetFilter.Count -gt 0) {
        $DatasetDirs = $DatasetDirs | Where-Object { $_.Name -in $DatasetFilter }
        Write-ColorOutput "🎯 Filtering datasets: $($DatasetFilter -join ', ')" "Blue"
    }
    
    if ($DatasetDirs.Count -eq 0) {
        throw "No dataset directories found"
    }
    
    Write-ColorOutput "📊 Found $($DatasetDirs.Count) dataset(s) to backup" "Green"
    Write-ColorOutput "💾 Backup type: $BackupType" "Green"
    Write-ColorOutput "📁 Backup directory: $BackupDirectory" "Green"
    
    if ($IncludeGitHistory) {
        Write-ColorOutput "📚 Including git history" "Green"
    }
    
    # Backup options
    $BackupOptions = @{
        BackupType = $BackupType
        IncludeGitHistory = $IncludeGitHistory
        CompressLFS = $CompressLFS
    }
    
    $Results = @()
    $TotalStartTime = Get-Date
    
    foreach ($DatasetDir in $DatasetDirs) {
        $Result = Backup-SingleDataset -DatasetDir $DatasetDir -BackupDir $BackupDirectory -Options $BackupOptions
        $Results += $Result
    }
    
    # Display summary
    $TotalEndTime = Get-Date
    $TotalDuration = $TotalEndTime - $TotalStartTime
    
    Write-ColorOutput "`n📊 Backup Summary" "Cyan"
    Write-ColorOutput "=================" "Cyan"
    
    $SuccessfulBackups = ($Results | Where-Object { $_.Success }).Count
    $FailedBackups = ($Results | Where-Object { -not $_.Success }).Count
    
    $TotalSourceSize = ($Results | Where-Object { $_.Success } | Measure-Object -Property SourceSize -Sum).Sum
    $TotalBackupSize = ($Results | Where-Object { $_.Success } | Measure-Object -Property BackupSize -Sum).Sum
    
    $OverallCompression = if ($TotalSourceSize -gt 0) { [math]::Round(($TotalBackupSize / $TotalSourceSize) * 100, 1) } else { 0 }
    
    Write-ColorOutput "✅ Successful backups: $SuccessfulBackups" "Green"
    Write-ColorOutput "❌ Failed backups: $FailedBackups" "Red"
    Write-ColorOutput "📏 Total source size: $(Get-HumanReadableSize $TotalSourceSize)" "Blue"
    Write-ColorOutput "📦 Total backup size: $(Get-HumanReadableSize $TotalBackupSize)" "Blue"
    Write-ColorOutput "📊 Overall compression: $OverallCompression%" "Blue"
    Write-ColorOutput "⏱️  Total time: $($TotalDuration.ToString('hh\:mm\:ss'))" "Blue"
    
    if ($FailedBackups -gt 0) {
        Write-ColorOutput "`n❌ Failed Backups:" "Red"
        $Results | Where-Object { -not $_.Success } | ForEach-Object {
            Write-ColorOutput "  • $($_.Dataset): $($_.Error)" "Red"
        }
    }
    
    Write-ColorOutput "`n🎉 Backup operation completed!" "Green"
    
    if ($FailedBackups -gt 0) {
        exit 1
    }
}
catch {
    Write-ColorOutput "❌ Backup operation failed: $($_.Exception.Message)" "Red"
    exit 1
}