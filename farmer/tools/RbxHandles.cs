using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
public static class RbxHandles {
  [DllImport("ntdll.dll")] static extern int NtQuerySystemInformation(int cls, IntPtr buf, int len, out int ret);
  [DllImport("ntdll.dll")] static extern int NtQueryObject(IntPtr h, int cls, IntPtr buf, int len, out int ret);
  [DllImport("kernel32.dll", SetLastError=true)] static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
  [DllImport("kernel32.dll", SetLastError=true)] static extern bool DuplicateHandle(IntPtr srcProc, IntPtr src, IntPtr dstProc, out IntPtr dst, uint access, bool inherit, uint options);
  [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  [DllImport("psapi.dll", SetLastError=true)] static extern bool EmptyWorkingSet(IntPtr h);
  public static bool Trim(int pid) { IntPtr h = OpenProcess(0x0500, false, pid); if (h == IntPtr.Zero) return false; bool ok = EmptyWorkingSet(h); CloseHandle(h); return ok; }
  static string QueryString(IntPtr h, int cls, int offset) {
    int len = 0x1000; IntPtr buf = Marshal.AllocHGlobal(len); try { int ret; int st = NtQueryObject(h, cls, buf, len, out ret); if (st != 0) return null;
      short l = Marshal.ReadInt16(buf, offset); IntPtr p = Marshal.ReadIntPtr(buf, offset + 8); if (p == IntPtr.Zero || l <= 0) return ""; return Marshal.PtrToStringUni(p, l / 2); } finally { Marshal.FreeHGlobal(buf); } }
  public static List<string> Find(int pid, string contains, bool close) {
    var res = new List<string>(); IntPtr proc = OpenProcess(0x0040, false, pid); if (proc == IntPtr.Zero) { res.Add("OPEN_FAILED " + Marshal.GetLastWin32Error()); return res; }
    int len = 0x100000; IntPtr buf = IntPtr.Zero; int ret; int st;
    while (true) { buf = Marshal.AllocHGlobal(len); st = NtQuerySystemInformation(64, buf, len, out ret); if (st == unchecked((int)0xC0000004)) { Marshal.FreeHGlobal(buf); len = Math.Max(len * 2, ret + 0x10000); continue; } break; }
    if (st != 0) { Marshal.FreeHGlobal(buf); CloseHandle(proc); res.Add("QUERY_FAILED " + st.ToString("X")); return res; }
    long count = Marshal.ReadIntPtr(buf).ToInt64(); int entry = 40; long baseOff = 16; int seen = 0;
    for (long i = 0; i < count; i++) { IntPtr e = new IntPtr(buf.ToInt64() + baseOff + i * entry); long upid = Marshal.ReadIntPtr(e, 8).ToInt64(); if (upid != pid) continue; seen++;
      IntPtr hv = Marshal.ReadIntPtr(e, 16); IntPtr dup;
      if (!DuplicateHandle(proc, hv, GetCurrentProcess(), out dup, 0, false, 2)) continue;
      string type = QueryString(dup, 2, 0); string name = null; if (type == "Event" || type == "Mutant" || type == "Section") name = QueryString(dup, 1, 0);
      CloseHandle(dup);
      if (name != null && name.IndexOf(contains, StringComparison.OrdinalIgnoreCase) >= 0) { bool closed = false; if (close) { IntPtr d2; closed = DuplicateHandle(proc, hv, GetCurrentProcess(), out d2, 0, false, 1); if (closed) CloseHandle(d2); }
        res.Add(type + " " + name + " handle=0x" + hv.ToInt64().ToString("X") + (close ? (closed ? " CLOSED" : " CLOSE_FAILED") : "")); } }
    Marshal.FreeHGlobal(buf); CloseHandle(proc); res.Add("HANDLES_SEEN " + seen); return res; } }

