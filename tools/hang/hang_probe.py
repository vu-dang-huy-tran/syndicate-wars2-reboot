"""hang_probe.py <prozessname-anfang> – Momentaufnahme eines hängenden Godot-Prozesses (2026-11-02), nur Bordmittel:
CPU-Zeit je Thread über 3 s (Dauerschleife oder Warten?), dazu je Thread der Stack über dbghelp (Modul+Offset, Symbol aus den Exporten).
JIT-Code hat kein Modul und erscheint als <JIT/anon>. Liest nur, ändert nichts außer kurzem Anhalten der Threads."""
import ctypes, ctypes.wintypes as W, sys, time

k32 = ctypes.WinDLL("kernel32", use_last_error=True)
dbg = ctypes.WinDLL("dbghelp", use_last_error=True)
TH32CS_SNAPPROCESS, TH32CS_SNAPTHREAD = 2, 4
PROCESS_ALL = 0x1F0FFF
THREAD_ALL = 0x1F03FF
CONTEXT_FULL = 0x10000B


class PE(ctypes.Structure):
    _fields_ = [("dwSize", W.DWORD), ("cntUsage", W.DWORD), ("pid", W.DWORD), ("heap", ctypes.c_size_t), ("mod", W.DWORD),
                ("threads", W.DWORD), ("ppid", W.DWORD), ("pri", ctypes.c_long), ("flags", W.DWORD), ("name", ctypes.c_wchar * 260)]


class TE(ctypes.Structure):
    _fields_ = [("dwSize", W.DWORD), ("cntUsage", W.DWORD), ("tid", W.DWORD), ("pid", W.DWORD), ("base", ctypes.c_long),
                ("delta", ctypes.c_long), ("flags", W.DWORD)]


class ADDR(ctypes.Structure):
    _fields_ = [("Offset", ctypes.c_uint64), ("Segment", W.WORD), ("Mode", ctypes.c_int)]


class FRAME(ctypes.Structure):
    _fields_ = [("AddrPC", ADDR), ("AddrReturn", ADDR), ("AddrFrame", ADDR), ("AddrStack", ADDR), ("AddrBStore", ADDR),
                ("FuncTableEntry", ctypes.c_void_p), ("Params", ctypes.c_uint64 * 4), ("Far", W.BOOL), ("Virtual", W.BOOL),
                ("Reserved", ctypes.c_uint64 * 3), ("KdHelp", ctypes.c_uint64 * 14)]


class SYM(ctypes.Structure):
    _fields_ = [("SizeOfStruct", W.ULONG), ("TypeIndex", W.ULONG), ("Reserved", ctypes.c_uint64 * 2), ("Index", W.ULONG), ("Size", W.ULONG),
                ("ModBase", ctypes.c_uint64), ("Flags", W.ULONG), ("Value", ctypes.c_uint64), ("Address", ctypes.c_uint64), ("Register", W.ULONG),
                ("Scope", W.ULONG), ("Tag", W.ULONG), ("NameLen", W.ULONG), ("MaxNameLen", W.ULONG), ("Name", ctypes.c_char * 512)]


class MOD(ctypes.Structure):
    _fields_ = [("SizeOfStruct", W.DWORD), ("BaseOfImage", ctypes.c_uint64), ("ImageSize", W.DWORD), ("TimeDateStamp", W.DWORD), ("CheckSum", W.DWORD),
                ("NumSyms", W.DWORD), ("SymType", ctypes.c_int), ("ModuleName", ctypes.c_char * 32), ("ImageName", ctypes.c_char * 256),
                ("LoadedImageName", ctypes.c_char * 256)]


ctx_buf = ctypes.create_string_buffer(1232 + 64)


def ctx():
    a = ctypes.addressof(ctx_buf)
    off = (16 - a % 16) % 16
    return a + off


k32.OpenProcess.restype = ctypes.c_void_p
k32.OpenThread.restype = ctypes.c_void_p
k32.CreateToolhelp32Snapshot.restype = ctypes.c_void_p
dbg.SymFunctionTableAccess64.restype = ctypes.c_void_p
dbg.SymFunctionTableAccess64.argtypes = [ctypes.c_void_p, ctypes.c_uint64]
dbg.SymGetModuleBase64.restype = ctypes.c_uint64
dbg.SymGetModuleBase64.argtypes = [ctypes.c_void_p, ctypes.c_uint64]
FTA = ctypes.cast(dbg.SymFunctionTableAccess64, ctypes.c_void_p)
GMB = ctypes.cast(dbg.SymGetModuleBase64, ctypes.c_void_p)


def snapshot(flag, cls):
    h = k32.CreateToolhelp32Snapshot(flag, 0)
    e = cls()
    e.dwSize = ctypes.sizeof(cls)
    first, nxt = (k32.Process32FirstW, k32.Process32NextW) if cls is PE else (k32.Thread32First, k32.Thread32Next)
    ok = first(ctypes.c_void_p(h), ctypes.byref(e))
    out = []
    while ok:
        out.append(cls.from_buffer_copy(e))
        ok = nxt(ctypes.c_void_p(h), ctypes.byref(e))
    k32.CloseHandle(ctypes.c_void_p(h))
    return out


def thread_times(th):
    a, b, c, d = W.FILETIME(), W.FILETIME(), W.FILETIME(), W.FILETIME()
    k32.GetThreadTimes(th, ctypes.byref(a), ctypes.byref(b), ctypes.byref(c), ctypes.byref(d))
    return ((c.dwHighDateTime << 32) | c.dwLowDateTime) / 1e7, ((d.dwHighDateTime << 32) | d.dwLowDateTime) / 1e7


prefix = sys.argv[1].lower()
procs = [p for p in snapshot(TH32CS_SNAPPROCESS, PE) if p.name.lower().startswith(prefix) and "console" not in p.name.lower()]
print("Prozesse:", [(p.pid, p.name, p.threads) for p in procs])
if not procs:
    sys.exit(1)
pid = procs[-1].pid
hp = k32.OpenProcess(PROCESS_ALL, False, pid)
dbg.SymSetOptions(0x00000002 | 0x00000010)  # UNDNAME | DEFERRED_LOADS
dbg.SymInitialize(ctypes.c_void_p(hp), None, True)
ths = {}
for t in snapshot(TH32CS_SNAPTHREAD, TE):
    if t.pid == pid:
        h = k32.OpenThread(THREAD_ALL, False, t.tid)
        if h:
            ths[t.tid] = ctypes.c_void_p(h)
t0 = {tid: thread_times(h) for tid, h in ths.items()}
time.sleep(3.0)
t1 = {tid: thread_times(h) for tid, h in ths.items()}
busy = {tid: (t1[tid][0] - t0[tid][0], t1[tid][1] - t0[tid][1]) for tid in ths}
order = sorted(ths, key=lambda x: -(busy[x][0] + busy[x][1]))


def name_of(addr):
    m = MOD()
    m.SizeOfStruct = ctypes.sizeof(MOD)
    if not dbg.SymGetModuleInfo64(ctypes.c_void_p(hp), ctypes.c_uint64(addr), ctypes.byref(m)):
        return "<JIT/anon> %#x" % addr
    s = SYM()
    s.SizeOfStruct = 88
    s.MaxNameLen = 500
    d = ctypes.c_uint64(0)
    mod = m.ModuleName.decode(errors="replace")
    if dbg.SymFromAddr(ctypes.c_void_p(hp), ctypes.c_uint64(addr), ctypes.byref(d), ctypes.byref(s)):
        return "%s!%s+%#x" % (mod, s.Name.decode(errors="replace"), d.value)
    return "%s+%#x" % (mod, addr - m.BaseOfImage)


for tid in order:
    h = ths[tid]
    print("\n== Thread %d  CPU in 3 s: user %.2f s, kernel %.2f s, gesamt %.1f s" % (tid, busy[tid][0], busy[tid][1], t1[tid][0] + t1[tid][1]))
    k32.SuspendThread(h)
    p = ctx()
    ctypes.memset(p, 0, 1232)
    ctypes.c_uint32.from_address(p + 0x30).value = CONTEXT_FULL
    if k32.GetThreadContext(h, ctypes.c_void_p(p)):
        rip = ctypes.c_uint64.from_address(p + 0xF8).value
        rsp = ctypes.c_uint64.from_address(p + 0x98).value
        rbp = ctypes.c_uint64.from_address(p + 0xA0).value
        f = FRAME()
        f.AddrPC.Offset, f.AddrPC.Mode = rip, 3
        f.AddrStack.Offset, f.AddrStack.Mode = rsp, 3
        f.AddrFrame.Offset, f.AddrFrame.Mode = rbp, 3
        n = 0
        while n < 40 and dbg.StackWalk64(0x8664, ctypes.c_void_p(hp), h, ctypes.byref(f), ctypes.c_void_p(p), None, FTA, GMB, None):
            if not f.AddrPC.Offset:
                break
            print("   ", name_of(f.AddrPC.Offset))
            n += 1
    k32.ResumeThread(h)
