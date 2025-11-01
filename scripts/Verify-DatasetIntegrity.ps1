# Verify-DatasetIntegrity.ps1
# PowerShell script to verify the integrity and completeness of datasets

[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)]
    [string]$BaseDirectory = ".\datasets",
    
    [Parameter(Mandatory=$false)]
    [string[]]$DatasetFilter = @(),
    
    [Parameter(Mandatory=$false)]
    [switch]$CheckLFSFiles,
    
    [Parameter(Mandatory=$false)]
    [switch]$ValidateJSONFiles,
    
    [Parameter(Mandatory=$false)]
    [switch]$CheckFileConsistency,
    
    [Parameter(Mandatory=$false)]
    [switch]$GenerateReport,
    
    [Parameter(Mandatory=$false)]
    [string]$ReportPath = ".\integrity-report.json"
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

# Function to validate JSON files
function Test-JSONFiles {
    param([string]$DatasetPath)
    
    $JSONFiles = Get-ChildItem -Path $DatasetPath -Filter "*.json" -Recurse
    $Results = @{
        TotalFiles = $JSONFiles.Count
        ValidFiles = 0
        InvalidFiles = @()
    }
    
    foreach ($JSONFile in $JSONFiles) {
        try {
            $Content = Get-Content $JSONFile.FullName -Raw
            $Parsed = $Content | ConvertFrom-Json
            $Results.ValidFiles++
        }
        catch {
            $Results.InvalidFiles += @{
                File = $JSONFile.FullName
                Error = $_.Exception.Message
            }
        }
    }
    
    return $Results
}

# Function to check LFS files
function Test-LFSFiles {
    param([string]$DatasetPath)
    
    Push-Location $DatasetPath
    try {
        $Results = @{
            LFSEnabled = $false
            TotalLFSFiles = 0
            MissingLFSFiles = @()
            LFSStatus = "Unknown"
        }
        
        # Check if LFS is enabled
        if (Test-Path ".gitattributes") {
            $GitAttributes = Get-Content ".gitattributes"
            $Results.LFSEnabled = $GitAttributes -match "filter=lfs"
        }
        
        if ($Results.LFSEnabled) {
            # Get LFS files list
            $LFSFiles = git lfs ls-files 2>$null
            
            if ($LFSFiles) {
                $Results.TotalLFSFiles = $LFSFiles.Count
                
                # Check LFS file status
                foreach ($LFSFile in $LFSFiles) {
                    $FileName = ($LFSFile -split '\s+')[2]
                    
                    if (Test-Path $FileName) {
                        # Check if it's a pointer file (indicates missing LFS content)
                        $Content = Get-Content $FileName -TotalCount 3 -Raw
                        if ($Content -match "version https://git-lfs.github.com/spec") {
                            $Results.MissingLFSFiles += $FileName
                        }
                    }
                    else {
                        $Results.MissingLFSFiles += $FileName
                    }
                }
                
                $Results.LFSStatus = if ($Results.MissingLFSFiles.Count -eq 0) { "Complete" } else { "Incomplete" }
            }
        }
        
        return $Results
    }
    finally {
        Pop-Location
    }
}

# Function to check file consistency
function Test-FileConsistency {
    param([string]$DatasetPath)
    
    Push-Location $DatasetPath
    try {
        $Results = @{
            GitStatus = "Unknown"
            ModifiedFiles = @()
            UntrackedFiles = @()
            ConflictFiles = @()
        }
        
        # Check git status
        $GitStatusOutput = git status --porcelain 2>$null
        
        if ($GitStatusOutput) {
            foreach ($Line in $GitStatusOutput) {
                $StatusCode = $Line.Substring(0, 2)
                $FileName = $Line.Substring(3)
                
                switch -Regex ($StatusCode) {
                    '^M' { $Results.ModifiedFiles += $FileName }
                    '^\?\?' { $Results.UntrackedFiles += $FileName }
                    '^UU|^AA|^DD' { $Results.ConflictFiles += $FileName }
                }
            }
        }
        
        $Results.GitStatus = if ($Results.ModifiedFiles.Count -eq 0 -and 
                                $Results.UntrackedFiles.Count -eq 0 -and 
                                $Results.ConflictFiles.Count -eq 0) { "Clean" } else { "Modified" }
        
        return $Results
    }
    finally {
        Pop-Location
    }
}

# Function to get dataset statistics
function Get-DatasetStats {
    param([string]$DatasetPath)
    
    $Stats = @{
        TotalFiles = 0
        TotalSize = 0
        FileTypes = @{}
        LargestFiles = @()
    }
    
    $Files = Get-ChildItem -Path $DatasetPath -File -Recurse
    $Stats.TotalFiles = $Files.Count
    $Stats.TotalSize = ($Files | Measure-Object -Property Length -Sum).Sum
    
    # Group by file extension
    $FileGroups = $Files | Group-Object Extension
    foreach ($Group in $FileGroups) {
        $Extension = if ($Group.Name) { $Group.Name } else { "(no extension)" }
        $Stats.FileTypes[$Extension] = @{
            Count = $Group.Count
            TotalSize = ($Group.Group | Measure-Object -Property Length -Sum).Sum
        }
    }
    
    # Get top 10 largest files
    $Stats.LargestFiles = $Files | Sort-Object Length -Descending | Select-Object -First 10 | ForEach-Object {
        @{
            Name = $_.Name
            Path = $_.FullName.Replace($DatasetPath, "").TrimStart('\', '/')
            Size = $_.Length
            SizeFormatted = Get-HumanReadableSize $_.Length
        }
    }
    
    return $Stats
}

# Function to verify a single dataset
function Test-DatasetIntegrity {
    param([System.IO.DirectoryInfo]$DatasetDir, [hashtable]$Options)
    
    $DatasetName = $DatasetDir.Name
    Write-ColorOutput "`n🔍 Verifying dataset: $DatasetName" "Cyan"
    
    $VerificationResult = @{
        Dataset = $DatasetName
        Path = $DatasetDir.FullName
        IsGitRepo = $false
        Status = "Unknown"
        Issues = @()
        Stats = $null
        LFS = $null
        JSON = $null
        FileConsistency = $null
        Timestamp = Get-Date
    }
    
    # Check if it's a git repository
    $VerificationResult.IsGitRepo = Test-Path (Join-Path $DatasetDir.FullName ".git")
    
    if (-not $VerificationResult.IsGitRepo) {
        Write-ColorOutput "  ⚠️  Not a git repository" "Yellow"
        $VerificationResult.Issues += "Not a git repository"
    }
    
    # Get basic statistics
    Write-ColorOutput "  📊 Gathering statistics..." "Blue"
    $VerificationResult.Stats = Get-DatasetStats -DatasetPath $DatasetDir.FullName
    
    Write-ColorOutput "  📁 Files: $($VerificationResult.Stats.TotalFiles)" "Gray"
    Write-ColorOutput "  📏 Size: $(Get-HumanReadableSize $VerificationResult.Stats.TotalSize)" "Gray"
    
    # Check LFS files if requested
    if ($Options.CheckLFSFiles -and $VerificationResult.IsGitRepo) {
        Write-ColorOutput "  📦 Checking LFS files..." "Blue"
        $VerificationResult.LFS = Test-LFSFiles -DatasetPath $DatasetDir.FullName
        
        if ($VerificationResult.LFS.LFSEnabled) {
            Write-ColorOutput "  📦 LFS Status: $($VerificationResult.LFS.LFSStatus)" "Gray"
            Write-ColorOutput "  📦 LFS Files: $($VerificationResult.LFS.TotalLFSFiles)" "Gray"
            
            if ($VerificationResult.LFS.MissingLFSFiles.Count -gt 0) {
                Write-ColorOutput "  ⚠️  Missing LFS files: $($VerificationResult.LFS.MissingLFSFiles.Count)" "Yellow"
                $VerificationResult.Issues += "Missing LFS files: $($VerificationResult.LFS.MissingLFSFiles.Count)"
            }
        }
    }
    
    # Validate JSON files if requested
    if ($Options.ValidateJSONFiles) {
        Write-ColorOutput "  🔍 Validating JSON files..." "Blue"
        $VerificationResult.JSON = Test-JSONFiles -DatasetPath $DatasetDir.FullName
        
        Write-ColorOutput "  📄 JSON Files: $($VerificationResult.JSON.TotalFiles)" "Gray"
        Write-ColorOutput "  ✅ Valid: $($VerificationResult.JSON.ValidFiles)" "Gray"
        
        if ($VerificationResult.JSON.InvalidFiles.Count -gt 0) {
            Write-ColorOutput "  ❌ Invalid JSON files: $($VerificationResult.JSON.InvalidFiles.Count)" "Red"
            $VerificationResult.Issues += "Invalid JSON files: $($VerificationResult.JSON.InvalidFiles.Count)"
        }
    }
    
    # Check file consistency if requested
    if ($Options.CheckFileConsistency -and $VerificationResult.IsGitRepo) {
        Write-ColorOutput "  🔄 Checking file consistency..." "Blue"
        $VerificationResult.FileConsistency = Test-FileConsistency -DatasetPath $DatasetDir.FullName
        
        Write-ColorOutput "  🔄 Git Status: $($VerificationResult.FileConsistency.GitStatus)" "Gray"
        
        if ($VerificationResult.FileConsistency.ModifiedFiles.Count -gt 0) {
            Write-ColorOutput "  ⚠️  Modified files: $($VerificationResult.FileConsistency.ModifiedFiles.Count)" "Yellow"
            $VerificationResult.Issues += "Modified files: $($VerificationResult.FileConsistency.ModifiedFiles.Count)"
        }
        
        if ($VerificationResult.FileConsistency.ConflictFiles.Count -gt 0) {
            Write-ColorOutput "  ❌ Conflict files: $($VerificationResult.FileConsistency.ConflictFiles.Count)" "Red"
            $VerificationResult.Issues += "Conflict files: $($VerificationResult.FileConsistency.ConflictFiles.Count)"
        }
    }
    
    # Determine overall status
    if ($VerificationResult.Issues.Count -eq 0) {
        $VerificationResult.Status = "Healthy"
        Write-ColorOutput "  ✅ Dataset integrity: HEALTHY" "Green"
    }
    elseif ($VerificationResult.Issues | Where-Object { $_ -match "Conflict|Invalid" }) {
        $VerificationResult.Status = "Critical"
        Write-ColorOutput "  ❌ Dataset integrity: CRITICAL" "Red"
    }
    else {
        $VerificationResult.Status = "Warning"
        Write-ColorOutput "  ⚠️  Dataset integrity: WARNING" "Yellow"
    }
    
    if ($VerificationResult.Issues.Count -gt 0) {
        Write-ColorOutput "  📋 Issues found:" "Yellow"
        foreach ($Issue in $VerificationResult.Issues) {
            Write-ColorOutput "    • $Issue" "Yellow"
        }
    }
    
    return $VerificationResult
}

# Main execution
try {
    Write-ColorOutput "🐢 Donatello Dataset Integrity Checker" "Cyan"
    Write-ColorOutput "======================================" "Cyan"
    
    # Validate base directory
    if (!(Test-Path $BaseDirectory)) {
        throw "Base directory not found: $BaseDirectory"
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
    
    Write-ColorOutput "📊 Found $($DatasetDirs.Count) dataset(s) to verify" "Green"
    
    # Verification options
    $VerificationOptions = @{
        CheckLFSFiles = $CheckLFSFiles
        ValidateJSONFiles = $ValidateJSONFiles
        CheckFileConsistency = $CheckFileConsistency
    }
    
    Write-ColorOutput "🔍 Verification options:" "Blue"
    Write-ColorOutput "  📦 LFS Files: $CheckLFSFiles" "Gray"
    Write-ColorOutput "  📄 JSON Validation: $ValidateJSONFiles" "Gray"
    Write-ColorOutput "  🔄 File Consistency: $CheckFileConsistency" "Gray"
    
    $Results = @()
    $StartTime = Get-Date
    
    foreach ($DatasetDir in $DatasetDirs) {
        $Result = Test-DatasetIntegrity -DatasetDir $DatasetDir -Options $VerificationOptions
        $Results += $Result
    }
    
    # Display summary
    $EndTime = Get-Date
    $Duration = $EndTime - $StartTime
    
    Write-ColorOutput "`n📊 Verification Summary" "Cyan"
    Write-ColorOutput "=======================" "Cyan"
    
    $HealthyCount = ($Results | Where-Object { $_.Status -eq "Healthy" }).Count
    $WarningCount = ($Results | Where-Object { $_.Status -eq "Warning" }).Count
    $CriticalCount = ($Results | Where-Object { $_.Status -eq "Critical" }).Count
    
    Write-ColorOutput "✅ Healthy: $HealthyCount" "Green"
    Write-ColorOutput "⚠️  Warning: $WarningCount" "Yellow"
    Write-ColorOutput "❌ Critical: $CriticalCount" "Red"
    Write-ColorOutput "⏱️  Total time: $($Duration.ToString('mm\:ss'))" "Blue"
    
    # Total statistics
    $TotalFiles = ($Results.Stats | Measure-Object -Property TotalFiles -Sum).Sum
    $TotalSize = ($Results.Stats | Measure-Object -Property TotalSize -Sum).Sum
    
    Write-ColorOutput "`n📈 Overall Statistics:" "Blue"
    Write-ColorOutput "  📁 Total files: $TotalFiles" "Gray"
    Write-ColorOutput "  📏 Total size: $(Get-HumanReadableSize $TotalSize)" "Gray"
    
    # Generate report if requested
    if ($GenerateReport) {
        Write-ColorOutput "`n📄 Generating integrity report..." "Blue"
        
        $Report = @{
            GeneratedAt = Get-Date
            Summary = @{
                TotalDatasets = $Results.Count
                HealthyDatasets = $HealthyCount
                WarningDatasets = $WarningCount
                CriticalDatasets = $CriticalCount
                TotalFiles = $TotalFiles
                TotalSize = $TotalSize
                VerificationDuration = $Duration.ToString()
            }
            VerificationOptions = $VerificationOptions
            Results = $Results
        }
        
        $Report | ConvertTo-Json -Depth 10 | Set-Content $ReportPath
        Write-ColorOutput "✅ Report saved to: $ReportPath" "Green"
    }
    
    Write-ColorOutput "`n🎉 Integrity verification completed!" "Green"
    
    if ($CriticalCount -gt 0) {
        exit 2
    }
    elseif ($WarningCount -gt 0) {
        exit 1
    }
}
catch {
    Write-ColorOutput "❌ Integrity verification failed: $($_.Exception.Message)" "Red"
    exit 1
}