param(
    [string]$Configuration = "Release",
    [string]$Version,
    [string]$OutputDirectory = "publish"
)

$ErrorActionPreference = "Stop"

$certificatePath = "C:\dev\EUCCodeSign.pfx"
if (-not (Test-Path -LiteralPath $certificatePath -PathType Leaf)) {
    throw "Signing certificate not found at '$certificatePath'."
}

$signToolPath = "C:\Program Files (x86)\Microsoft SDKs\ClickOnce\SignTool"
$signTool = Join-Path $signToolPath "signtool.exe"
if (-not (Test-Path $signTool)) {
    Write-Error "SignTool.exe not found at $signToolPath. Please verify the path." -ErrorAction Continue
    exit 1
}
$env:Path += ";$signToolPath"

$projectPath = "DeploymentRings\DeploymentRings.csproj"
$publishArguments = @(
    "publish", $projectPath,
    "--configuration", $Configuration,
    "--output", $OutputDirectory,
    "--runtime", "win-x64",
    "--self-contained", "false"
)
if (-not [string]::IsNullOrWhiteSpace($Version)) {
    $publishArguments += "-p:Version=$Version"
}

$certificateStore = "Cert:\CurrentUser\My"
$existingThumbprints = @(Get-ChildItem $certificateStore | ForEach-Object Thumbprint)
$importedThumbprints = @()
$securePassword = $null

try {
    $securePassword = Read-Host "Enter the PFX password" -AsSecureString

    & dotnet @publishArguments
    if ($LASTEXITCODE -ne 0) {
        throw "dotnet publish failed with exit code $LASTEXITCODE."
    }

    $importedCertificates = @(Import-PfxCertificate `
        -FilePath $certificatePath `
        -CertStoreLocation $certificateStore `
        -Password $securePassword)
    $importedThumbprints = @($importedCertificates | ForEach-Object Thumbprint)
    $signingCertificate = $importedCertificates |
        Where-Object HasPrivateKey |
        Select-Object -First 1
    if (-not $signingCertificate) {
        throw "The PFX does not contain a certificate with a private key."
    }

    $filesToSign = @(Get-ChildItem -Path $OutputDirectory -File -Recurse |
        Where-Object { $_.Extension -in @(".exe", ".dll") })
    if ($filesToSign.Count -eq 0) {
        throw "No EXE or DLL files were found in '$OutputDirectory' to sign."
    }

    foreach ($file in $filesToSign) {
        & $signTool sign /fd SHA256 /sha1 $signingCertificate.Thumbprint /s My /t http://time.certum.pl/ $file.FullName
        if ($LASTEXITCODE -ne 0) {
            throw "SignTool failed to sign '$($file.FullName)' with exit code $LASTEXITCODE."
        }

        & $signTool verify /pa $file.FullName
        if ($LASTEXITCODE -ne 0) {
            throw "SignTool failed to verify the signature on '$($file.FullName)'."
        }
    }
}
finally {
    foreach ($thumbprint in $importedThumbprints) {
        if ($thumbprint -notin $existingThumbprints) {
            $certificateInStore = Join-Path $certificateStore $thumbprint
            if (Test-Path $certificateInStore) {
                Remove-Item $certificateInStore -Force
            }
        }
    }

    if ($securePassword) {
        $securePassword.Dispose()
    }
}