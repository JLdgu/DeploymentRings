$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$solutionPath = Join-Path $repoRoot "DeploymentRings.slnx"
[xml]$solution = Get-Content -Raw $solutionPath

$explicitItems = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($item in $solution.SelectNodes("//File[@Path]")) {
    [void]$explicitItems.Add($item.Path.Replace("\", "/"))
}
foreach ($project in $solution.SelectNodes("//Project[@Path]")) {
    [void]$explicitItems.Add($project.Path.Replace("\", "/"))
}

$explicitFolders = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($folder in $solution.SelectNodes("//Folder[@Name]")) {
    $folderPath = $folder.Name.Trim("/").Replace("\", "/")
    if ($folderPath -ne "Solution Items") {
        [void]$explicitFolders.Add($folderPath)
    }
}

$nestedFolders = @($solution.SelectNodes("//Folder/Folder"))
if ($nestedFolders.Count -gt 0) {
    throw "Solution folders must be declared as flat entries using their full paths."
}

$implicitProjectRoots = @(
    foreach ($project in $solution.SelectNodes("//Project[@Path]")) {
        $projectDirectory = Split-Path -Parent $project.Path
        if ($projectDirectory) {
            "$($projectDirectory.Replace("\", "/"))/"
        }
    }
)

$repositoryFiles = @(& git -C $repoRoot ls-files --cached --others --exclude-standard)
if ($LASTEXITCODE -ne 0) {
    throw "Unable to enumerate non-ignored repository files with git."
}

$missingItems = @(
    foreach ($file in $repositoryFiles) {
        $normalizedPath = $file.Replace("\", "/")
        if ($normalizedPath -eq "DeploymentRings.slnx" -or $explicitItems.Contains($normalizedPath)) {
            continue
        }

        $isImplicitProjectItem = $false
        foreach ($projectRoot in $implicitProjectRoots) {
            if ($normalizedPath.StartsWith($projectRoot, [StringComparison]::Ordinal)) {
                $isImplicitProjectItem = $true
                break
            }
        }

        if (-not $isImplicitProjectItem) {
            $normalizedPath
        }
    }
)

if ($missingItems.Count -gt 0) {
    Write-Error "These non-ignored files are not included in DeploymentRings.slnx:`n  $($missingItems -join "`n  ")"
    exit 1
}

$missingFolders = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($file in $repositoryFiles) {
    $pathParts = $file.Replace("\", "/").Split("/")
    for ($index = 1; $index -lt $pathParts.Length; $index++) {
        $folderPath = $pathParts[0..($index - 1)] -join "/"
        $isImplicitProjectFolder = $false
        foreach ($projectRoot in $implicitProjectRoots) {
            $projectDirectory = $projectRoot.TrimEnd("/")
            if ($folderPath.Equals($projectDirectory, [StringComparison]::Ordinal) -or
                $folderPath.StartsWith($projectRoot, [StringComparison]::Ordinal)) {
                $isImplicitProjectFolder = $true
                break
            }
        }

        if (-not $isImplicitProjectFolder -and -not $explicitFolders.Contains($folderPath)) {
            [void]$missingFolders.Add($folderPath)
        }
    }
}

if ($missingFolders.Count -gt 0) {
    $missingFolderList = @($missingFolders | Sort-Object)
    Write-Error "These non-ignored folders are not included in DeploymentRings.slnx:`n  $($missingFolderList -join "`n  ")"
    exit 1
}

Write-Output "All non-ignored files and folders are included in DeploymentRings.slnx."
