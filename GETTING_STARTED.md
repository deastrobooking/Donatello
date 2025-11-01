# 🚀 Getting Started with Donatello

Welcome to **Donatello** - your comprehensive toolkit for managing AI training datasets focused on mathematics, science, coding, and physics!

## 📋 Prerequisites

Before using Donatello, ensure you have:

- **PowerShell 5.1+** (Windows) or **PowerShell Core 6+** (Cross-platform)
- **Git** with **Git LFS** support
- **Hugging Face CLI** (optional, for authentication)

### Installing Prerequisites

#### Git LFS Installation
```bash
# Ubuntu/Debian
sudo apt-get install git-lfs

# macOS (with Homebrew)
brew install git-lfs

# Windows (with Chocolatey)
choco install git-lfs

# Initialize Git LFS
git lfs install
```

#### Hugging Face CLI (Optional)
```bash
pip install huggingface-hub
huggingface-cli login
```

## 🎯 Quick Start

### 1. Clone the Repository
```bash
git clone https://github.com/deastrobooking/Donatello.git
cd Donatello
```

### 2. Update All Datasets
```powershell
# Update all configured datasets
.\Donatello-Manager.ps1 update -All

# Update specific datasets
.\Donatello-Manager.ps1 update -Datasets "numina-math-cot","metamath-qa"

# Force update (removes existing and re-clones)
.\Donatello-Manager.ps1 update -All -Force
```

### 3. Check Dataset Status
```powershell
# View current status of all datasets
.\Donatello-Manager.ps1 status
```

### 4. Verify Dataset Integrity
```powershell
# Comprehensive integrity check
.\Donatello-Manager.ps1 verify -All

# Quick check for specific datasets
.\Donatello-Manager.ps1 verify -Datasets "python-alpaca-143k"
```

### 5. Create Backups
```powershell
# Backup all datasets
.\Donatello-Manager.ps1 backup -All

# Backup with compression
.\scripts\Backup-Datasets.ps1 -BackupType zip -IncludeGitHistory
```

## 📂 Directory Structure

After running the scripts, your directory will look like:

```
Donatello/
├── README.md                          # This beautiful README
├── LICENSE                            # MIT License
├── Donatello-Manager.ps1             # Main management script
├── config/
│   └── datasets.json                 # Dataset configuration
├── scripts/
│   ├── Update-HFDataset.ps1          # Individual dataset updater
│   ├── Update-AllDatasets.ps1        # Batch dataset updater
│   ├── Sync-DatasetBranches.ps1      # Branch synchronization
│   ├── Backup-Datasets.ps1           # Dataset backup tool
│   └── Verify-DatasetIntegrity.ps1   # Integrity checker
├── datasets/                         # Downloaded datasets (created automatically)
│   ├── numina-math-cot/
│   ├── metamath-qa/
│   ├── python-alpaca-143k/
│   └── ...
└── backups/                          # Dataset backups (created when needed)
```

## 🔧 Configuration

### Dataset Configuration File: `config/datasets.json`

Customize which datasets to manage by editing the configuration file:

```json
{
    "datasets": [
        {
            "name": "AI-MO/NuminaMath-CoT",
            "local_path": "numina-math-cot",
            "branch": "main",
            "lfs": true,
            "description": "Chain-of-thought mathematical reasoning",
            "category": "mathematics"
        }
    ],
    "base_directory": "./datasets",
    "default_branch": "main"
}
```

### Adding New Datasets

1. **Edit Configuration**: Add new entries to `config/datasets.json`
2. **Update**: Run `.\Donatello-Manager.ps1 update -All`

Example new dataset entry:
```json
{
    "name": "your-org/your-dataset",
    "local_path": "your-dataset-folder",
    "branch": "main",
    "lfs": true,
    "description": "Your dataset description",
    "category": "your-category"
}
```

## 🛠️ Advanced Usage

### Individual Script Usage

#### Update Single Dataset
```powershell
.\scripts\Update-HFDataset.ps1 -DatasetName "AI-MO/NuminaMath-CoT" -LocalPath ".\datasets\numina-math"
```

#### Parallel Updates
```powershell
.\scripts\Update-AllDatasets.ps1 -ParallelExecution -MaxParallelJobs 5
```

#### Branch Synchronization
```powershell
.\scripts\Sync-DatasetBranches.ps1 -Branches @("main", "dev") -CreateMissingBranches
```

#### Advanced Backup Options
```powershell
# Create compressed backups with git history
.\scripts\Backup-Datasets.ps1 -BackupType tar -IncludeGitHistory -RetentionDays 7

# Backup specific datasets only
.\scripts\Backup-Datasets.ps1 -DatasetFilter @("numina-math-cot", "metamath-qa")
```

#### Comprehensive Integrity Check
```powershell
.\scripts\Verify-DatasetIntegrity.ps1 -CheckLFSFiles -ValidateJSONFiles -CheckFileConsistency -GenerateReport
```

## 🎨 Customization

### PowerShell Execution Policy

If you encounter execution policy issues:

```powershell
# Check current policy
Get-ExecutionPolicy

# Allow local scripts (run as Administrator)
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser

# Or bypass for this session only
Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process
```

### Environment Variables

Set these for enhanced functionality:

```powershell
# Hugging Face token for private repositories
$env:HUGGING_FACE_HUB_TOKEN = "your_token_here"

# Custom Git LFS settings
$env:GIT_LFS_SKIP_SMUDGE = "1"  # Skip LFS downloads temporarily
```

## 🔍 Troubleshooting

### Common Issues

#### Git LFS Files Not Downloading
```powershell
# Force LFS file download
cd datasets/your-dataset
git lfs pull
```

#### Permission Denied Errors
```powershell
# Run PowerShell as Administrator or adjust execution policy
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
```

#### Large Repository Timeouts
```powershell
# Increase Git timeout
git config --global http.lowSpeedLimit 0
git config --global http.lowSpeedTime 999999
```

#### Disk Space Issues
```powershell
# Check dataset sizes
.\Donatello-Manager.ps1 status

# Clean old backups
.\scripts\Backup-Datasets.ps1 -RetentionDays 7
```

### Logging and Debugging

Enable verbose output:
```powershell
# Add -Verbose flag to any script
.\Donatello-Manager.ps1 update -All -Verbose

# Check git operations
git config --global --add safe.directory '*'
```

## 🏆 Best Practices

1. **Regular Updates**: Schedule weekly dataset updates
2. **Backup Strategy**: Create backups before major updates
3. **Integrity Checks**: Run verification after downloads
4. **Disk Management**: Monitor disk space usage
5. **Version Control**: Keep track of dataset versions

### Recommended Workflow

```powershell
# 1. Check current status
.\Donatello-Manager.ps1 status

# 2. Create backup before updates
.\Donatello-Manager.ps1 backup -All

# 3. Update datasets
.\Donatello-Manager.ps1 update -All

# 4. Verify integrity
.\Donatello-Manager.ps1 verify -All

# 5. Clean old backups
.\scripts\Backup-Datasets.ps1 -RetentionDays 14
```

## 🤝 Contributing

We welcome contributions! Please:

1. Fork the repository
2. Create a feature branch
3. Submit a pull request

### Adding New Datasets

To suggest new datasets:

1. Open an issue with dataset details
2. Include Hugging Face URL and description
3. Specify the category (math, science, coding, physics)

## 📞 Support

- **Issues**: [GitHub Issues](https://github.com/deastrobooking/Donatello/issues)
- **Discussions**: [GitHub Discussions](https://github.com/deastrobooking/Donatello/discussions)
- **Documentation**: This README and script help

## 🎉 Happy Dataset Management!

You're now ready to manage your AI training datasets like a pro! 🐢✨