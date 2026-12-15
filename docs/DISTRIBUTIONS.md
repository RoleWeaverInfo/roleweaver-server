# Version 1.2.0 distributions

| Archive | Audience |
| --- | --- |
| RoleWeaver-Server-Addon-1.2.0.tar.gz | Linux NWN:EE/NWNX server owners |
| RoleWeaver-Remote-Installer-1.2.0.zip | Windows administrators with SSH access to a Linux server |
| RoleWeaver-Demo-1.2.0.tar.gz | Players and builders testing a separate editable world on Linux |

Extract the entire Windows ZIP to keep the installer, README, Linux archive and checksum together. The two Linux packages each contain START_HERE.md, RELEASE_NOTES.md, RELEASE.json and an executable setup.sh. The reference platform is Ubuntu 24.04 x86-64 with Python 3.12. NWN, NWNX, Redis and the compiler are separate dependencies. Both Linux packages include the optional translation adapter source. Building it requires the matching Linux x86-64 8193.37-17 environment.

## Example world

The Linux demo includes `demo/world/YourWorld_Fixed.mod` and `demo/content.json`. The Server Add-on carries the same module and content under `addon/example-world/`. Installing on an existing server leaves the choice of module with the owner. The editable example uses `my_world` and `roleweaver:my_world`. Demo setup rebuilds the scripts with the selected instance ID and Redis prefix.

New demos use authored characters and lore. The package excludes prior conversations, player memories, translations, saves, provider keys, dashboard credentials, logs and backups. Change the first-run passwords before sharing a demo. See [Dashboard login](DASHBOARD_LOGIN.md). Preserve your instance data when upgrading.

## World-specific resources

Release archives omit the source checkout's `integrations/` directory. Each adapter
can list extra repository-only helpers and tests in `integrations/<world>/source-only.txt`,
one relative path per line under `tools/` or `tests/`. Keep modules, configuration
and live data out of Git. Set up [your world's loot and quest rules](WORLD-SETTINGS.md)
on a staging instance before switching the live server.

## Build and inspect

From a clean source checkout with Python 3.12, use PowerShell on Windows to build all three downloads.

```powershell
python tools/package_release.py --kind all --output-dir dist
./windows-installer/package.ps1 -OutputDirectory dist -AddonArchive dist/RoleWeaver-Server-Addon-1.2.0.tar.gz
python tools/verify_release.py --addon dist/RoleWeaver-Server-Addon-1.2.0.tar.gz --demo dist/RoleWeaver-Demo-1.2.0.tar.gz --installer dist/RoleWeaver-Remote-Installer-1.2.0.zip
```

The Linux packager checks an explicit list of inputs, authored seed fields and packaged Markdown links. Each Linux archive has a manifest and reproducible gzip and tar metadata. Verification compares the shared code and example files in both archives, then checks the bundled installer payload byte for byte.

Download the matching .sha256 file alongside each archive. On Linux use the line for your package.

```bash
sha256sum -c RoleWeaver-Server-Addon-1.2.0.tar.gz.sha256
sha256sum -c RoleWeaver-Remote-Installer-1.2.0.zip.sha256
sha256sum -c RoleWeaver-Demo-1.2.0.tar.gz.sha256
```

## Publication

Review the [release notes](releases/1.2.0.md), [checklist](RELEASE_CHECKLIST.md) and [asset notes](../THIRD_PARTY_NOTICES.md). Tag the reviewed commit `v1.2.0`. The tag workflow builds the three archives and their checksums and creates a draft. Verify all six files before publication and check the public downloads afterward. Keep private runtime folders and external worlds out of all packages.
