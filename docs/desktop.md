# Desktop preview builds

The desktop build opens the assembly sandbox. Both bays, the entire parts catalog and the flight range are immediately available. Players can unpack a ZIP and run it without installing the editor. The Windows executable is unsigned. The macOS bundle has a local ad hoc signature and no notarization or verified publisher identity. Windows SmartScreen or macOS security controls may prevent launch. Prefer the editor workflow on systems where the preview cannot run.

## Play an existing preview

1. Sign in to GitHub and open [Flight checks](https://github.com/NightTrek/open-space-program/actions/workflows/check.yml). Choose a successful **manual** run on `main` and check its commit. For Linux, check the **verify** job. For Windows or macOS, check **Native preview** for your system. [Read access is enough to download a build](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/download-workflow-artifacts).
2. Under **Artifacts**, download `Open-Space-Program-<commit>`. The `flight-checks` artifact contains reports, not the game. If the preview is missing, expired or older than the revision you want, [run that revision with Godot](../README.md#start-playing).
3. Unpack the download, then extract the **entire** ZIP for your platform. Keep the program, game data and notices together.
4. **Before switching builds**, [back up your workshop](flight-centre.md#protect-your-workshop-when-switching-versions). Different commits can show the same version number. A separate installation folder can still share your workshop.
5. Open the program below directly to play. The game starts in Assembly. To reopen a saved session, choose **Restore** before saving.

| Platform ZIP | Start inside OpenSpaceProgram/ |
| --- | --- |
| open-space-program-linux-x86_64.zip | OpenSpaceProgram.x86_64 |
| open-space-program-windows-x86_64.zip | OpenSpaceProgram.exe |
| open-space-program-macos-universal.zip | OpenSpaceProgram.app on Intel or Apple Silicon |

Each ZIP contains the project's [license](../LICENSE) in `LICENSE.txt` and the engine's copyright, component and license texts in `GODOT-NOTICES.txt`. The latter comes from the pinned Godot editor. The app bundle also contains both notices inside Contents/Resources.

## Build and inspect

To export from Linux, use Python 3.10+ and the standard Godot 4.7.2 stable editor on PATH, or set `GODOT` to its absolute path. Download the matching [official export templates](https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz) once. Pass the original archive to the script without unpacking it.

```sh
python3 tools/desktop.py /path/to/Godot_v4.7.2-stable_export_templates.tpz
python3 tools/desktop/check.py
(cd build && sha256sum -c SHA256SUMS)
```

The build verifies template SHA-256 `f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011` before extracting anything. It stages the selected release templates under a temporary home. The import runs in a temporary project containing the project settings, export presets, client and core. The script follows static resource references from the configured sandbox scene. It stages that set of scripts, scenes, shaders and identifiers before running each preset. A direct editor export from the entire source tree may include extra resources. Use the script for a sandbox-only pack. The legacy program, its training fixture and its saved files stay outside these exports. macOS builds enable the texture import format Godot requires for Apple Silicon in that copy. The editor may open local sockets during import and export. Godot signs the macOS export ad hoc using its built-in local tool. The two notice files go into a disposable template copy before signing, leaving the verified upstream archive unchanged. The script downloads nothing and uses no signing service.

For one target, add `--platform linux`, `--platform windows` or `--platform macos` to both Python commands. Each successful invocation replaces the selected ZIPs and writes `build/SHA256SUMS` for exactly that invocation. Older ZIPs from other invocations may remain in the directory. Use the manifest to identify matching outputs. Hashes detect corruption when compared with a trusted copy of the manifest.

The optional checker verifies ZIP integrity, SHA-256, executable architecture, launch permissions, notices and bundle metadata. It uses Godot to mount each actual PCK in an empty project and checks that it can load the sandbox scene, and looks for leaked development directories and legacy content. When adding runtime roots or dynamic dependencies, update the resource discovery step in [desktop.py](../tools/desktop.py). Test on each target OS to verify launch, graphics, save locations and input.

## Linux clean-install journey

Exercise the extracted game with a fresh profile and no source tree in its working directory.

```sh
sandbox=$(mktemp -d)
unzip -q build/open-space-program-linux-x86_64.zip -d "$sandbox"
(
  cd "$sandbox" || exit 1
  export HOME="$sandbox/home" XDG_DATA_HOME="$sandbox/data"
  export XDG_CONFIG_HOME="$sandbox/config" XDG_CACHE_HOME="$sandbox/cache"
  ./OpenSpaceProgram/OpenSpaceProgram.x86_64 --headless -- --self-test
)
```

Expect exit status zero and `SELF-TEST PASS`. This check clicks through both assembly bays, a powered ascent, the map and vehicle selection. It restores a workshop checkpoint and an automatic backup. A hung process, engine error or missing success marker means the journey needs investigation. On an X11 display, replace `--headless` with `--display-driver x11 --audio-driver Dummy` to include graphics. A software-rendered pass exercises the compatibility renderer. Physical graphics timing, native Windows and macOS launches and hardware input still need separate testing.

See [the desktop proposal](proposals/desktop.md) for the scope of these previews.


## GitHub previews

With [write access](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow), open [Flight checks](https://github.com/NightTrek/open-space-program/actions/workflows/check.yml), choose **Run workflow** and leave **Export and verify desktop previews** selected. The workflow runs verification, retrieves the official release templates, verifies the pinned digest, builds all three targets and tests the extracted Linux binary both headlessly and with software rendering. The desktop artifact name includes the exact commit. The native jobs use the same archives on Windows and macOS. A downloaded artifact alone does not establish that those jobs passed. Check the workflow results.

**Automated check, not interactive play.** Use `python3 tools/desktop/play.py` from the repository root with the exported ZIPs and SHA256SUMS in `build/`. The script selects the current platform, verifies the ZIP against the manifest and runs `--self-test` in a disposable directory. On macOS it also asks the operating system to validate the application signature. Adding `--rendered` shows the test on screen. It still exits when the test ends. Supply `--archives DIRECTORY` to use an unpacked Actions artifact instead.

This manual preview path does not create a release. Push and pull request runs keep their normal test workload. The generated engine notices and project license accompany every archive. Building does not change repository visibility.
