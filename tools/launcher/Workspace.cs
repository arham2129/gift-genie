using System.Diagnostics;
using System.Text.Json;
using System.Text.RegularExpressions;

sealed class Workspace
{
    public readonly string Root, Python, Sdk, Adb, ApiArgs, FlutterArgs;
    public readonly int Port;
    public string Url => $"http://127.0.0.1:{Port}";
    public string Tcp => $"tcp:{Port}";
    public string Mirror => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory),
        "scrcpy - Infinix USB.lnk");
    public Workspace()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir != null && !File.Exists(Path.Combine(dir.FullName, "Gift Genie.code-workspace")))
            dir = dir.Parent;
        Root = dir?.FullName ?? throw new Exception("Keep the executable inside the Gift Genie workspace.");
        Directory.SetCurrentDirectory(Root);
        string Expand(string s) => s.Replace("$"+"{workspaceFolder}", Root)
            .Replace("$"+"{env:LOCALAPPDATA}", Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData));
        JsonElement Read(string file) => JsonSerializer.Deserialize<JsonElement>(File.ReadAllText(".vscode/"+file+".json"),
            new JsonSerializerOptions { AllowTrailingCommas=true, ReadCommentHandling=JsonCommentHandling.Skip });
        var profiles = Read("launch").GetProperty("configurations").EnumerateArray().ToArray();
        JsonElement Profile(string name) => profiles.Single(p=>p.GetProperty("name").GetString()==name);
        var rag = Profile("Local RAG");
        var args = rag.GetProperty("args").EnumerateArray().Select(a=>a.GetString()!).ToList();
        int pos = args.IndexOf("--port");
        if (rag.GetProperty("module").GetString()!="uvicorn" || pos < 1 ||
            !int.TryParse(args[pos+1],out Port) || Port is <1 or >65535)
            throw new Exception("Check the Local RAG profile and --port.");
        ApiArgs = "-m uvicorn " + string.Join(" ", args.Select(a=>"\""+a+"\""));
        Python = Path.GetFullPath(Expand(rag.GetProperty("python").GetString()!));
        var settings = Read("settings");
        Sdk = Expand(settings.GetProperty("dart.flutterSdkPath").GetString()!);
        foreach (var item in settings.GetProperty("dart.env").EnumerateObject())
            Environment.SetEnvironmentVariable(item.Name, Expand(item.Value.GetString()!));
        Adb = Path.Combine(Environment.GetEnvironmentVariable("ANDROID_HOME")!, "platform-tools", "adb.exe");
        Environment.SetEnvironmentVariable("PATH", $@"{Sdk}\bin;{Path.GetDirectoryName(Adb)};{Environment.GetEnvironmentVariable("JAVA_HOME")}\bin;{Environment.GetEnvironmentVariable("PATH")}");
        var flags = Profile("Android USB").GetProperty("toolArgs").EnumerateArray()
            .Select(a=>a.GetString()!).Where(a=>!a.StartsWith("--dart-define=GIFT_RAG_URL="));
        FlutterArgs = string.Join(" ", flags) + $" --dart-define=GIFT_RAG_URL={Url}/api/advisor/ask";
        if (!Regex.IsMatch(FlutterArgs, @"^[-a-zA-Z0-9 _=./:]+$"))
            throw new Exception("Unsupported shell characters in Android USB arguments.");
    }

    public ProcessStartInfo Info(string exe, string args) => new(exe,args) {
        WorkingDirectory=Root, CreateNoWindow=true, UseShellExecute=false,
        RedirectStandardOutput=true, RedirectStandardError=true, RedirectStandardInput=true
    };

    public async Task<string> Run(string exe, string args, int seconds=8)
    {
        using var p = Process.Start(Info(exe,args))!;
        var output = p.StandardOutput.ReadToEndAsync();
        var errors = p.StandardError.ReadToEndAsync();
        try { await p.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(seconds)); }
        catch (TimeoutException) {
            if (!p.HasExited) { p.Kill(true); await p.WaitForExitAsync(); }
            throw new TimeoutException($"{Path.GetFileName(exe)} timed out. Check the USB connection and retry.");
        }
        var text = (await output).Trim();
        var error = (await errors).Trim();
        if (p.ExitCode!=0) throw new Exception($"{text} {error}".Trim());
        return text;
    }
}
