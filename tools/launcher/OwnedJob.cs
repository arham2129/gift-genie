using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

// Last-resort cleanup for descendants left behind by flutter.bat or the venv redirector.
sealed class OwnedJob : IDisposable
{
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern SafeFileHandle CreateJobObject(IntPtr attributes, string? name);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool SetInformationJobObject(SafeFileHandle job, int type, byte[] info, int length);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool AssignProcessToJobObject(SafeFileHandle job, IntPtr process);
    readonly SafeFileHandle handle = CreateJobObject(IntPtr.Zero,null);
    public OwnedJob()
    {
        var limits = new byte[IntPtr.Size==8 ? 144 : 112];
        BitConverter.GetBytes(0x2000).CopyTo(limits,16); // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        if (handle.IsInvalid || !SetInformationJobObject(handle,9,limits,limits.Length))
            throw new System.ComponentModel.Win32Exception();
    }
    public void Add(Process p)
    {
        if (!AssignProcessToJobObject(handle,p.Handle))
            throw new System.ComponentModel.Win32Exception();
    }
    public void Dispose() => handle.Dispose();
}
