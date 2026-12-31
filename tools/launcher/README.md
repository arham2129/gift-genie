# Gift Genie development console

Double-click **Gift Genie Launcher** on the Windows Desktop. Connect and authorize a single Infinix over USB, unlock it and press **Start**. Expand **Show logs** to follow the checks, Uvicorn and the Flutter debug build. Keep the panel open while developing. **Open in VS Code** opens the repository workspace independently.

**Hot Reload (r)** applies Dart changes. **Hot Restart (R)** resets Flutter state. **Restart** tears down and rebuilds the entire managed session. **Stop** or closing the window requests a graceful shutdown, with a process-tree fallback. During startup, close the window to cancel. No VS Code windows are managed.

## Install or rebuild

On Windows x64, complete the normal Gift Genie workspace setup. Install the .NET 10 SDK including the Windows Desktop runtime, or extract the verified Windows x64 SDK into the ignored folder `tools/launcher/.dotnet/`. Close the panel and run this from the repository root.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\launcher\Install.ps1
```

The installer publishes a framework-dependent Release app in `bin/Release/panel/` under this directory. Use the published executable in place. Moving it breaks workspace and private runtime discovery. The Desktop receives only the shortcut.

## Operation and troubleshooting

- The console reads the Local RAG and Android USB profiles from .vscode/launch.json and the Flutter environment from .vscode/settings.json. Reopen it after changing profiles. It runs scripts/start_dev.ps1 -CheckOnly before acquiring the USB session mutex.
- A port conflict stops startup. Check the Session tab for the owner. A verified external API, an existing mirror and a pre-existing matching tunnel are reused and left intact. External processes have no redirected streams. To manage them from the panel, start with those sessions closed.
- The original **scrcpy - Infinix USB** Desktop shortcut must target scrcpy.exe. The panel never supplies mirror flags.
- Each log pane retains 400 lines in memory. Logs can contain debugger URLs and paths. Redact them before sharing.
- Gradle uses a single-use daemon, up to two workers and a 1536 MiB Java heap. A rebuild can take several minutes. Avoid running a second emulator. A heap limit does not cap the entire Windows working set.
- If unplugged during shutdown, reconnect the same device and inspect its rules. Replace SERIAL and PORT below with the values from Session. Only remove the matching Gift Genie mapping if it was created by this session.

```powershell
adb -s SERIAL reverse --list
adb -s SERIAL reverse --remove tcp:PORT
```

## Check an existing setup

Run `powershell.exe -NoProfile -File scripts/start_dev.ps1 -CheckWorkspace` at the repository root to verify the configured tools and any running local API without taking over a device. The built executable also accepts `--check-workspace` for a quiet configuration check. Exit code zero means the paths and launch arguments resolved. Bootstrap installs `requirements/local.txt`. The USB session requires a matching private snapshot. An externally started API stays running when the panel stops.
