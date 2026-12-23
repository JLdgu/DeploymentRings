# Preparing a release

## Configure code signing

Publishing is done locally with `publish.ps1`, which uses `dotnet publish` and Authenticode-signs the resulting EXE and DLL files. The script reads the code-signing PFX from `C:\dev\EUCCodeSign.pfx` and requires SignTool at `C:\Program Files (x86)\Microsoft SDKs\ClickOnce\SignTool`. Keep the PFX and password out of the repository.

In PowerShell, run the publish script. It always prompts for the PFX password with hidden input:

```powershell
.\publish.ps1 -Version "1.2.3"
```

The script writes the signed files to `publish\` and imports the certificate into the current user's certificate store for signing. It removes the imported certificate afterward if it was not already present.

1. Make sure the changes intended for the release are merged into `main`.
2. Choose a unique release version. The version comes from the Git tag; use `vMAJOR.MINOR.PATCH`, optionally with a prerelease suffix such as `v1.2.3-rc.1`.
3. Check that the CI workflow passes for the commit being released.
4. Create and push the release tag from that commit:

   ```powershell
   git checkout main
   git pull
   git tag -a v1.2.3 -m "Release v1.2.3"
   git push origin v1.2.3
   ```

5. The **Release** GitHub Actions workflow validates the tag and runs tests only. It does not publish or upload binaries; run `publish.ps1` locally to create the signed files.
