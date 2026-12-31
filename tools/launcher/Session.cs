using System.Diagnostics;
using System.Net.NetworkInformation;
using System.Text.Json;
using System.Text.RegularExpressions;

sealed class Session(Workspace ws, Action<int,string> log, Action<int,string,bool> status)
{
    readonly HttpClient http = new(new HttpClientHandler{ UseProxy=false, AllowAutoRedirect=false })
        { Timeout=TimeSpan.FromSeconds(3) };
    Process? api, flutter, mirror;
    OwnedJob? job;
    Mutex? gate;
    string serial="";
    bool mapped, ownMirror;
    volatile bool ready;
    TaskCompletionSource? hot;
    public bool Running => gate!=null;
    public bool Debug => Alive(flutter) && ready;
    static bool Alive(Process? p) => p is { HasExited:false };
    bool Bound => IPGlobalProperties.GetIPGlobalProperties().GetActiveTcpListeners().Any(p=>p.Port==ws.Port);
    Task<string> Adb(string args) => ws.Run(ws.Adb,$"-s {serial} {args}");
    async Task<bool> Healthy()
    {
        try {
            var h=JsonSerializer.Deserialize<JsonElement>(await http.GetStringAsync(ws.Url+"/health"));
            return h.GetProperty("snapshot_match").GetBoolean() && h.GetProperty("encoder").GetString()=="MiniLM ONNX" && h.GetProperty("pairs").GetInt32()>0 && h.GetProperty("reader").GetString() is "qwen" or "extractive";
        } catch { return false; }
    }
    async Task<int> Tunnel(string? device=null)
    {
        string rules=await ws.Run(ws.Adb,$"-s {device??serial} reverse --list");
        var row=rules.Split('\n').FirstOrDefault(r=>Regex.IsMatch(r,@"^\S+\s+"+ws.Tcp+@"\s+"));
        return row==null ? 0 : row.TrimEnd().EndsWith(" "+ws.Tcp) ? 1 : -1;
    }
    async Task<string> Usb()
    {
        string devices=await ws.Run(ws.Adb,"devices");
        string id=await ws.Run(ws.Adb,"-d get-serialno");
        if (!Regex.IsMatch(id,@"^[\w.-]+$") || id.StartsWith("emulator-") ||
            !Regex.IsMatch(devices,@"(?m)^"+Regex.Escape(id)+@"\s+device\s*$") ||
            !string.Equals(await ws.Run(ws.Adb,$"-s {id} shell getprop ro.product.manufacturer"),
                "Infinix",StringComparison.OrdinalIgnoreCase))
            throw new Exception("Connect one authorized Infinix over USB.");
        return id;
    }
    public async Task Poll()
    {
        bool ok=await Healthy();
        status(0,ok ? $"{ws.Port}  ·  {(api==null?"External":"Ready")}" : $"Offline  ·  {ws.Port}",ok);
        try {
            var id=await Usb();
            if (serial!="" && serial!=id) throw new Exception();
            status(1,id,true);
            bool match=await Tunnel(id)==1;
            status(2,match ? $"{ws.Port} → {ws.Port}" : "Not linked",match);
        } catch { status(1,"Check USB",false); status(2,"Unavailable",false); }
        bool visible=Alive(mirror) && mirror!.MainWindowHandle!=IntPtr.Zero;
        if(mirror==null) {
            foreach(var p in Process.GetProcessesByName("scrcpy")) {
                using(p) visible |= p.MainWindowTitle.Contains("Infinix",StringComparison.OrdinalIgnoreCase);
            }
        }
        status(3,visible ? (ownMirror?"Mirroring":"External") : "Off",visible);
        status(4,Debug?"Debug ready":Alive(flutter)?"Building…":"Stopped",Debug);
    }
    Process Spawn(ProcessStartInfo info,int tab)
    {
        info.StandardOutputEncoding=info.StandardErrorEncoding=System.Text.Encoding.UTF8;
        var process=new Process{StartInfo=info};
        void Read(object sender,DataReceivedEventArgs e)
        {
            if (e.Data is not string line || line.Length==0) return;
            if (tab==2) {
                if (line.Contains("Flutter run key commands") || line.Contains("Dart VM Service")) ready=true;
                if (line.Contains("Reloaded ") || line.Contains("Restarted application") ||
                    line.Contains("Hot reload performed")) hot?.TrySetResult();
                if (line.Contains("Hot reload was rejected")) hot?.TrySetException(new Exception(line));
            }
            log(tab,line);
        }
        process.OutputDataReceived+=Read;
        process.ErrorDataReceived+=Read;
        process.Start();
        try {
            job!.Add(process);
            process.BeginErrorReadLine(); process.BeginOutputReadLine();
            log(0,$"{(tab==1?"Backend":"Flutter")} started · PID {process.Id}");
            return process;
        } catch {
            if (!process.HasExited) { process.Kill(true); process.WaitForExit(); }
            process.Dispose(); throw;
        }
    }

    public async Task Start(CancellationToken token)
    {
        log(0,"Checking workspace, port owner and USB authorization…");
        var report=await ws.Run("powershell.exe",
            @"-NoProfile -ExecutionPolicy Bypass -File scripts\start_dev.ps1 -CheckOnly",180);
        log(0,report);
        token.ThrowIfCancellationRequested();
        var mutex=new Mutex(false,@"Local\GiftGenieUSB-"+ws.Port);
        try {
            if (!mutex.WaitOne(0)) { mutex.Dispose(); throw new Exception("Another USB session is active."); }
        } catch (AbandonedMutexException) {}
        gate=mutex;
        job=new OwnedJob();
        serial=await Usb();
        if (!report.Contains("Infinix USB: "+serial)) throw new Exception("USB device changed during startup.");
        status(1,serial,true);
        if (report.Contains("Ready: "+ws.Url+" ")) {
            log(0,"Reusing verified external backend. Stop will leave it running.");
        } else {
            if (Bound) throw new Exception("Port changed after preflight. Check the listener and retry.");
            var backend=ws.Info(ws.Python,ws.ApiArgs);
            backend.Environment["GIFT_LAUNCHER_PIPE"]="1";
            backend.Environment["PYTHONUNBUFFERED"]="1";
            backend.Environment["PYTHONIOENCODING"]="utf-8";
            api=Spawn(backend,1);
        }
        status(0,"Starting…",false);
        var timer=Stopwatch.StartNew();
        while (!await Healthy()) {
            if (api is {HasExited:true} || timer.Elapsed.TotalSeconds>150)
                throw new Exception("Backend failed readiness. See Backend logs.");
            await Task.Delay(400,token);
        }
        var schema=JsonSerializer.Deserialize<JsonElement>(await http.GetStringAsync(ws.Url+"/openapi.json"));
        if (schema.GetProperty("info").GetProperty("title").GetString()!="Gift Genie local advisor" ||
            !schema.GetProperty("paths").GetProperty("/api/advisor/ask").TryGetProperty("post",out _) ||
            api is {HasExited:true}) throw new Exception("Unexpected API identity.");
        status(0,$"Ready  ·  {ws.Port}",true);
        log(0,"Advisor ready at "+ws.Url);
        token.ThrowIfCancellationRequested();
        if (await Tunnel()==0) {
            await Adb($"reverse --no-rebind {ws.Tcp} {ws.Tcp}");
            mapped=true;
        }
        if (await Tunnel()!=1) throw new Exception("Conflicting USB mapping. Inspect adb reverse --list.");
        status(2,$"{ws.Port} → {ws.Port}",true);
        log(0,$"USB {serial} · verified {ws.Tcp} → {ws.Tcp}");
        foreach(var p in Process.GetProcessesByName("scrcpy")) {
            if(mirror==null && p.MainWindowTitle.Contains("Infinix",StringComparison.OrdinalIgnoreCase)) mirror=p;
            else p.Dispose();
        }
        if (mirror==null) {
            if (!File.Exists(ws.Mirror)) throw new FileNotFoundException(ws.Mirror);
            mirror=Process.Start(new ProcessStartInfo(ws.Mirror){UseShellExecute=true});
            if (mirror==null || !mirror.ProcessName.Equals("scrcpy",StringComparison.OrdinalIgnoreCase)) {
                mirror=null; throw new Exception("Cannot identify the shortcut's scrcpy process.");
            }
            ownMirror=true;
        }
        for (int i=0;i<60 && Alive(mirror);i++) {
            mirror.Refresh();
            if (mirror.MainWindowHandle!=IntPtr.Zero) break;
            await Task.Delay(250,token);
        }
        if (!Alive(mirror) || mirror.MainWindowHandle==IntPtr.Zero) throw new Exception("Check the Infinix USB mirror shortcut.");
        log(0,$"scrcpy connected · PID {mirror.Id}");
        status(3,"Mirroring",true);
        token.ThrowIfCancellationRequested();
        if (await Usb()!=serial || await Tunnel()!=1 || !await Healthy()) throw new Exception("Connection changed. Retry.");
        var run=ws.Info("cmd.exe",$"/d /s /c \"\"{ws.Sdk}\\bin\\flutter.bat\" run -d {serial} --debug {ws.FlutterArgs}\"");
        run.Environment["GRADLE_OPTS"]="-Dorg.gradle.daemon=false -Dorg.gradle.workers.max=2 \"-Dorg.gradle.jvmargs=-Xmx1536m -XX:MaxMetaspaceSize=512m -XX:ReservedCodeCacheSize=192m\"";
        ready=false;
        flutter=Spawn(run,2);
        status(4,"Building…",false);
        timer.Restart();
        while (!Debug) {
            if (!Alive(flutter) || timer.Elapsed.TotalMinutes>12) throw new Exception("Flutter failed to attach. See Flutter logs.");
            await Task.Delay(350,token);
        }
        status(4,"Debug ready",true);
        log(0,"Flutter ready · r / R enabled");
    }

    public async Task Hot(string key,CancellationToken token)
    {
        if (!Debug) throw new Exception("Flutter disconnected. Restart the session.");
        hot=new(TaskCreationOptions.RunContinuationsAsynchronously);
        try {
            log(0,$"Sending {key} to Flutter");
            await flutter!.StandardInput.WriteAsync(key);
            await flutter.StandardInput.FlushAsync();
            await hot.Task.WaitAsync(TimeSpan.FromSeconds(90),token);
            log(0,key=="r"?"Hot reload complete":"Hot restart complete");
        } finally { hot=null; }
    }
    async Task End(Process? p,string input)
    {
        if (p==null) return;
        try {
            if (p.HasExited) return;
            try {
                if (input=="") p.CloseMainWindow();
                else { await p.StandardInput.WriteAsync(input); await p.StandardInput.FlushAsync(); }
                await p.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(10));
            } catch (Exception) when (!p.HasExited) {
                log(0,$"Forcing owned process tree {p.Id} to exit");
                p.Kill(entireProcessTree:true);
                await p.WaitForExitAsync();
            }
            log(0,$"PID {p.Id} exited");
        } finally { p.Dispose(); }
    }
    public async Task Stop()
    {
        var errors=new List<string>();
        async Task Safe(Func<Task> action) {
            try { await action(); } catch(Exception e) { errors.Add(e.Message); }
        }
        await Safe(()=>End(flutter,"q"));
        flutter=null; ready=false;
        if (ownMirror) await Safe(()=>End(mirror,""));
        else mirror?.Dispose();
        ownMirror=false; mirror=null;
        if (mapped) await Safe(async ()=>{
            if (await Tunnel()==1) {
                await Adb("reverse --remove "+ws.Tcp);
                if (await Tunnel()==1) throw new Exception("Tunnel still active.");
                log(0,"Removed "+ws.Tcp);
            }
        });
        mapped=false;
        await Safe(()=>End(api,"stop\n"));
        api=null;
        job?.Dispose(); job=null;
        gate?.ReleaseMutex(); gate?.Dispose(); gate=null;
        serial="";
        for (int i=0;i<5;i++) status(i,"Stopped",false);
        if (errors.Count!=0) throw new Exception(string.Join(" · ",errors));
        log(0,"Owned session stopped");
    }
}
