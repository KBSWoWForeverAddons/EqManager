# EqManager Workspace Rules

- **Always deploy changes for testing:** Before asking the user to test addon changes in-game or reload their UI, deploy from the repository root. On Linux run `python3 deploy.py` for WoW Forever. On Windows run `powershell.exe -ExecutionPolicy Bypass -File .\deploy.ps1`. Check that deployment succeeds.
