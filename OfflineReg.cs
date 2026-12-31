using System;
using System.Runtime.InteropServices;
using System.Text;

namespace W11XL
{
    // Scrittura del registro offline con SeBackup/SeRestore: ignora le ACL TrustedInstaller
    // delle hive caricate (solo hive dell'immagine montata, sotto HKLM\XL_*).
    public static class OfflineReg
    {
        static readonly UIntPtr HKLM = new UIntPtr(0x80000002u);
        const int REG_OPTION_BACKUP_RESTORE = 4;
        const int KEY_ALL_ACCESS = 0xF003F;
        const int KEY_READ = 0x20019;
        const int ERROR_FILE_NOT_FOUND = 2;

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegCreateKeyEx(UIntPtr hKey, string subKey, int reserved, string cls, int options, int sam, IntPtr sec, out IntPtr result, out int disp);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegOpenKeyEx(UIntPtr hKey, string subKey, int options, int sam, out IntPtr result);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegSetValueEx(IntPtr hKey, string name, int reserved, int type, byte[] data, int size);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegQueryValueEx(IntPtr hKey, string name, IntPtr reserved, out int type, byte[] data, ref int size);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegDeleteValue(IntPtr hKey, string name);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegDeleteTree(IntPtr hKey, string subKey);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegDeleteKeyEx(IntPtr hKey, string subKey, int sam, int reserved);
        [DllImport("advapi32.dll")]
        static extern int RegCloseKey(IntPtr hKey);

        [DllImport("advapi32.dll", SetLastError = true)]
        static extern bool OpenProcessToken(IntPtr process, int access, out IntPtr token);
        [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
        static extern bool LookupPrivilegeValue(string system, string name, out long luid);
        [DllImport("advapi32.dll", SetLastError = true)]
        static extern bool AdjustTokenPrivileges(IntPtr token, bool disableAll, ref TokPriv1Luid newState, int len, IntPtr prev, IntPtr relen);
        [DllImport("kernel32.dll")]
        static extern IntPtr GetCurrentProcess();

        [StructLayout(LayoutKind.Sequential, Pack = 1)]
        struct TokPriv1Luid { public int Count; public long Luid; public int Attr; }

        public static void EnablePrivileges()
        {
            IntPtr tok;
            if (!OpenProcessToken(GetCurrentProcess(), 0x28, out tok)) throw new System.ComponentModel.Win32Exception();
            foreach (var p in new[] { "SeBackupPrivilege", "SeRestorePrivilege", "SeTakeOwnershipPrivilege" })
            {
                var tp = new TokPriv1Luid { Count = 1, Attr = 2 };
                if (!LookupPrivilegeValue(null, p, out tp.Luid)) throw new System.ComponentModel.Win32Exception();
                if (!AdjustTokenPrivileges(tok, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero)) throw new System.ComponentModel.Win32Exception();
                if (Marshal.GetLastWin32Error() != 0) throw new Exception("Privilegio non assegnato: " + p);
            }
        }

        static IntPtr Create(string path)
        {
            IntPtr h; int disp;
            int rc = RegCreateKeyEx(HKLM, path, 0, null, REG_OPTION_BACKUP_RESTORE, KEY_ALL_ACCESS, IntPtr.Zero, out h, out disp);
            if (rc != 0) throw new System.ComponentModel.Win32Exception(rc, "RegCreateKeyEx " + path);
            return h;
        }

        public static bool KeyExists(string path)
        {
            IntPtr h;
            int rc = RegOpenKeyEx(HKLM, path, 0, KEY_READ, out h);
            if (rc == 0) { RegCloseKey(h); return true; }
            if (rc == ERROR_FILE_NOT_FOUND) return false;
            return true; // esiste ma non leggibile
        }

        public static void AddKey(string path) { RegCloseKey(Create(path)); }

        public static void SetValue(string path, string name, int type, byte[] data)
        {
            IntPtr h = Create(path);
            try
            {
                int rc = RegSetValueEx(h, name, 0, type, data, data == null ? 0 : data.Length);
                if (rc != 0) throw new System.ComponentModel.Win32Exception(rc, "RegSetValueEx " + path + "\\" + name);
            }
            finally { RegCloseKey(h); }
        }

        // Restituisce null se la chiave o il valore non esistono.
        public static byte[] GetValue(string path, string name, out int type)
        {
            type = 0;
            if (!KeyExists(path)) return null;
            IntPtr h = Create(path);
            try
            {
                int size = 0;
                int rc = RegQueryValueEx(h, name, IntPtr.Zero, out type, null, ref size);
                if (rc == ERROR_FILE_NOT_FOUND) return null;
                if (rc != 0 && rc != 234) throw new System.ComponentModel.Win32Exception(rc, "RegQueryValueEx " + path + "\\" + name);
                var buf = new byte[size];
                rc = RegQueryValueEx(h, name, IntPtr.Zero, out type, buf, ref size);
                if (rc != 0) throw new System.ComponentModel.Win32Exception(rc, "RegQueryValueEx " + path + "\\" + name);
                return buf;
            }
            finally { RegCloseKey(h); }
        }

        public static void DeleteValue(string path, string name)
        {
            if (!KeyExists(path)) return;
            IntPtr h = Create(path);
            try
            {
                int rc = RegDeleteValue(h, name);
                if (rc != 0 && rc != ERROR_FILE_NOT_FOUND) throw new System.ComponentModel.Win32Exception(rc, "RegDeleteValue " + path + "\\" + name);
            }
            finally { RegCloseKey(h); }
        }

        public static void DeleteKey(string path)
        {
            if (!KeyExists(path)) return;
            int cut = path.LastIndexOf('\\');
            string parent = path.Substring(0, cut), child = path.Substring(cut + 1);
            IntPtr h = Create(parent);
            try
            {
                IntPtr hc = Create(path);
                try
                {
                    int rc0 = RegDeleteTree(hc, null);
                    if (rc0 != 0 && rc0 != ERROR_FILE_NOT_FOUND) throw new System.ComponentModel.Win32Exception(rc0, "RegDeleteTree " + path);
                }
                finally { RegCloseKey(hc); }
                int rc = RegDeleteKeyEx(h, child, 0x100, 0);
                if (rc != 0 && rc != ERROR_FILE_NOT_FOUND) throw new System.ComponentModel.Win32Exception(rc, "RegDeleteKeyEx " + path);
            }
            finally { RegCloseKey(h); }
        }
    }
}
