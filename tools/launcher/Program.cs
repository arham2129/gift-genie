using System.Diagnostics;
using System.Collections.Concurrent;

static class Program
{
    [STAThread]
    static void Main(string[] args)
    {
        if (args is ["--check-workspace"]) {
            var ws=new Workspace();
            var files=new[]{ws.Python,ws.Adb,Path.Combine(ws.Sdk,"bin","flutter.bat"),"requirements/local.txt"};
            Environment.ExitCode=files.All(File.Exists) && ws.ApiArgs.Contains("api.local:app") && ws.FlutterArgs.Contains(ws.Url) ? 0 : 1;
            return;
        }
        ApplicationConfiguration.Initialize();
        using var single=new Mutex(true,@"Local\GiftGeniePanel",out bool first);
        if (!first) { MessageBox.Show("Gift Genie is already open."); return; }
        try { Application.Run(new PanelWindow(new Workspace())); }
        catch (Exception ex) { MessageBox.Show(ex.Message,"Gift Genie"); }
    }
}

sealed class PanelWindow : Form
{
    static readonly Color Ink=Color.FromArgb(19,43,79), Blue=Color.FromArgb(27,64,137),
        Pale=Color.FromArgb(242,246,251), Muted=Color.FromArgb(77,97,128), Green=Color.FromArgb(12,112,84);
    readonly Session session;
    readonly Workspace ws;
    readonly Label[] dots=new Label[5], values=new Label[5];
    readonly Label state, memory;
    readonly Button start,stop,restart,reload,reset,toggle;
    readonly TabControl tabs=new();
    readonly TextBox[] views=new TextBox[3];
    readonly Queue<string>[] lines=[new(),new(),new()];
    readonly ConcurrentQueue<(int tab,string line)> queue=new();
    readonly System.Windows.Forms.Timer tick=new(){Interval=250};
    CancellationTokenSource? operation;
    bool closing, allowClose, polling, expanded;
    int cycle;
    Task? poll;
    Label TextAt(string text,int x,int y,int width,int height,float size,bool bold=false)
    {
        var label=new Label {Text=text,Left=x,Top=y,Width=width,Height=height,AutoEllipsis=true,
            ForeColor=Ink,Font=new Font("Segoe UI",size,bold?FontStyle.Bold:FontStyle.Regular),
            TextAlign=ContentAlignment.MiddleLeft,UseMnemonic=false};
        Controls.Add(label);
        return label;
    }
    Button ActionAt(string name,int x,int y,int w,EventHandler click)
    {
        var b=new Button {Text=name,Left=x,Top=y,Width=w,Height=38,BackColor=Color.White,
            ForeColor=Ink,FlatStyle=FlatStyle.Flat,Cursor=Cursors.Hand};
        b.FlatAppearance.BorderColor=Color.FromArgb(208,219,234);
        b.Click+=click; Controls.Add(b); return b;
    }
    public PanelWindow(Workspace workspace)
    {
        ws=workspace;
        session=new(ws,Log,Status);
        Text="Gift Genie • Development Console";
        Font=new Font("Segoe UI",10);
        AutoScaleDimensions=new SizeF(96,96);
        AutoScaleMode=AutoScaleMode.Dpi;
        StartPosition=FormStartPosition.CenterScreen;
        FormBorderStyle=FormBorderStyle.FixedSingle;
        MaximizeBox=false;
        BackColor=Pale;
        ClientSize=new Size(508,472);
        AutoScroll=true;
        TextAt("GIFT GENIE",22,13,230,24,10,true).ForeColor=Blue;
        TextAt("Development console",20,34,318,40,19,true);
        ActionAt("Open in VS Code",342,24,144,async (_,_)=>{
            try { await ws.Run("cmd.exe","/d /c code \"Gift Genie.code-workspace\"",30); }
            catch(Exception e){ Fail(e); }
        });
        state=TextAt("Ready to start",22,76,464,28,10,true);
        start=ActionAt("Start",22,112,146,(_,_)=>Run("Start"));
        start.BackColor=Blue; start.ForeColor=Color.White;
        stop=ActionAt("Stop",180,112,146,(_,_)=>Run("Stop"));
        restart=ActionAt("Restart",338,112,148,(_,_)=>Run("Restart"));
        string[] names=["RAG backend","Infinix USB","Port forwarding","Screen mirror","Flutter debug"];
        for(int i=0;i<5;i++) {
            int y=166+36*i;
            dots[i]=TextAt("   ●",22,y,38,36,10);
            var title=TextAt(names[i],60,y,174,36,10,true);
            values[i]=TextAt("Idle",234,y,252,36,10);
            dots[i].BackColor=title.BackColor=values[i].BackColor=Color.White;
            Status(i,"Idle",false);
        }
        reload=ActionAt("Hot Reload (r)",22,363,226,(_,_)=>Run("r"));
        reset=ActionAt("Hot Restart (R)",260,363,226,(_,_)=>Run("R"));
        toggle=ActionAt("Show logs",22,415,120,(_,_)=>Expand(!expanded));
        memory=TextAt("",150,415,336,38,9);
        memory.TextAlign=ContentAlignment.MiddleRight; memory.ForeColor=Muted;
        tabs.SetBounds(22,464,464,208);
        Controls.Add(tabs);
        for(int i=0;i<3;i++) {
            tabs.TabPages.Add(new[]{"Session","Backend","Flutter"}[i]);
            views[i]=new TextBox {Multiline=true,ReadOnly=true,ScrollBars=ScrollBars.Both,WordWrap=false,
                BackColor=Color.White,ForeColor=Ink,Dock=DockStyle.Fill,Font=new Font("Consolas",9),MaxLength=0};
            tabs.TabPages[i].Controls.Add(views[i]);
        }
        var copy=ActionAt("Copy",300,681,88,(_,_)=>{
            var text=views[tabs.SelectedIndex].Text;
            try { if(text.Length>0) Clipboard.SetText(text); } catch(Exception e){ Log(0,e.Message); }
        });
        var clear=ActionAt("Clear",398,681,88,(_,_)=>{
            int i=tabs.SelectedIndex; lines[i].Clear(); views[i].Clear();
        });
        tabs.VisibleChanged+=(_,_)=>copy.Visible=clear.Visible=tabs.Visible;
        tabs.Visible=copy.Visible=clear.Visible=false;
        EnableButtons();
        tick.Tick+=(_,_)=>RefreshPanel();
        Shown+=(_,_)=>{ tick.Start(); RefreshPanel(); };
        FormClosing+=(_,e)=>{
            if (allowClose) return;
            e.Cancel=true; closing=true;
            if (operation!=null) operation.Cancel();
            else Run("Stop");
        };
    }
    void Expand(bool show)
    {
        expanded=show;
        toggle.Text=show?"Hide logs":"Show logs";
        tabs.Visible=show;
        var area=Screen.FromControl(this).WorkingArea;
        ClientSize=new Size(ClientSize.Width, Math.Min((show?738:472)*DeviceDpi/96,area.Height-56));
        if(Bottom>area.Bottom) Top=Math.Max(area.Top,area.Bottom-Height);
        if(show) for(int i=0;i<3;i++) DrawLog(i);
    }
    void Status(int index,string message,bool ok)
    {
        dots[index].ForeColor=values[index].ForeColor=ok?Green:Muted;
        values[index].Text=message;
    }
    void Log(int tab,string message)
    {
        foreach(var raw in message.Replace("\r","").Split('\n')) {
            var line=raw.Length>1200?raw[..1200]+"…":raw;
            queue.Enqueue((tab,$"{DateTime.Now:HH:mm:ss}  {line}"));
            while(queue.Count>900) queue.TryDequeue(out _);
        }
    }
    void DrawLog(int i)
    {
        var box=views[i];
        if(box.SelectionLength>0) return;
        box.Text=string.Join(Environment.NewLine,lines[i]);
        box.SelectionStart=box.TextLength; box.ScrollToCaret();
    }
    void RefreshPanel()
    {
        int dirty=0;
        for(int k=0;k<200 && queue.TryDequeue(out var item);k++) {
            var buffer=lines[item.tab];
            if(buffer.Count>=400) buffer.Dequeue();
            buffer.Enqueue(item.line); dirty|=1<<item.tab;
        }
        if(expanded) for(int i=0;i<3;i++) if((dirty & (1<<i))!=0) DrawLog(i);
        if(cycle++%16!=0) return;
        memory.Text=$"Launcher  ·  {Environment.WorkingSet/1048576} MiB     /     Port {ws.Port}";
        if(!polling && operation==null && !closing) poll=Check();
    }
    async Task Check()
    {
        polling=true;
        try {
            await session.Poll();
            if(session.Running && operation==null) {
                state.Text=session.Debug && dots.All(d=>d.ForeColor==Green)?"Running":"Check connections · see status below";
                EnableButtons();
            }
        } finally { polling=false; }
    }

    void EnableButtons()
    {
        var free=operation==null && !closing;
        start.Enabled=free && !session.Running;
        start.BackColor=start.Enabled?Blue:Color.White;
        start.ForeColor=start.Enabled?Color.White:Muted;
        stop.Enabled=free && session.Running;
        restart.Enabled=free && session.Running;
        reload.Enabled=reset.Enabled=free && session.Debug;
    }
    void Fail(Exception ex)
    {
        Log(0,ex.Message);
        state.Text="Check logs · "+ex.Message.Split('\n')[0];
        state.ForeColor=Color.Firebrick;
        tabs.SelectedIndex=0; Expand(true);
    }
    async void Run(string action)
    {
        if(operation!=null) return;
        operation=new();
        EnableButtons();
        state.ForeColor=Blue;
        state.Text=action switch {
            "r"=>"Reloading…","R"=>"Restarting Flutter…","Stop"=>"Stopping…",
            "Restart"=>"Restarting session…",_=>"Starting…"
        };
        try {
            if(poll!=null) await poll;
            if(action is "Stop" or "Restart") await session.Stop();
            if(action is "Start" or "Restart") await session.Start(operation.Token);
            if(action is "r" or "R") await session.Hot(action,operation.Token);
            state.Text=session.Running?"Running":"Stopped";
        } catch(Exception ex) {
            if(!closing) Fail(ex);
            if(session.Running && action is "Start" or "Restart") {
                try { await session.Stop(); } catch(Exception error){ Log(0,error.Message); }
            }
        } finally {
            if(closing) {
                tick.Stop();
                try { if(session.Running) await session.Stop(); }
                catch(Exception e){MessageBox.Show(e.Message,"Check cleanup");}
                allowClose=true; BeginInvoke(Close);
            }
            operation.Dispose(); operation=null; EnableButtons();
        }
    }
}
