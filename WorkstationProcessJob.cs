using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;

namespace Workstation
{
    public sealed class ProcessJob : IDisposable
    {
        private readonly SafeFileHandle handle;

        public ProcessJob()
        {
            handle = CreateJobObjectW(IntPtr.Zero, null);
            if (handle.IsInvalid)
                throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not create the provider job.");

            var limits = new ExtendedLimits();
            limits.Basic.LimitFlags = 0x00002000; // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
            if (!SetInformationJobObject(handle, 9, ref limits, (uint)Marshal.SizeOf<ExtendedLimits>()))
            {
                int error = Marshal.GetLastWin32Error();
                handle.Dispose();
                throw new Win32Exception(error, "Could not configure provider job cleanup.");
            }
        }

        public void Add(IntPtr process)
        {
            if (!AssignProcessToJobObject(handle, process))
                throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not contain the provider worker.");
        }

        // Launch a non-MSIX executable suspended and assign it to this job before it executes,
        // preventing MSIX package silent-breakaway on Store-installed pwsh from escaping containment.
        public int RunContained(string filePath, string[] arguments) =>
            RunContained(filePath, arguments, null);

        public int RunContained(string filePath, string[] arguments, string stdinFilePath)
        {
            if (string.IsNullOrEmpty(filePath))
                throw new ArgumentException("Executable path is required.", nameof(filePath));

            return RunContainedCommandLine(filePath, BuildCommandLine(filePath, arguments), stdinFilePath);
        }

        public int RunContainedRaw(string filePath, string rawArguments) =>
            RunContainedRaw(filePath, rawArguments, null);

        public int RunContainedRaw(string filePath, string rawArguments, string stdinFilePath)
        {
            if (string.IsNullOrEmpty(filePath))
                throw new ArgumentException("Executable path is required.", nameof(filePath));

            string prefix = BuildCommandLine(filePath, null);
            string commandLine = string.IsNullOrEmpty(rawArguments) ? prefix : prefix + " " + rawArguments;
            return RunContainedCommandLine(filePath, commandLine, stdinFilePath);
        }

        private int RunContainedCommandLine(string filePath, string commandLine, string stdinFilePath)
        {
            IntPtr hStdinFile = IntPtr.Zero;
            if (!string.IsNullOrEmpty(stdinFilePath))
            {
                var sa = new SecurityAttributes
                {
                    nLength = Marshal.SizeOf<SecurityAttributes>(),
                    lpSecurityDescriptor = IntPtr.Zero,
                    bInheritHandle = true
                };
                const uint GENERIC_READ = 0x80000000;
                const uint FILE_SHARE_READ = 0x00000001;
                const uint OPEN_EXISTING = 3;
                const uint FILE_ATTRIBUTE_NORMAL = 0x00000080;
                hStdinFile = CreateFileW(stdinFilePath, GENERIC_READ, FILE_SHARE_READ, ref sa, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, IntPtr.Zero);
                if (hStdinFile == new IntPtr(-1))
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not open contained process stdin file.");
            }

            var startup = new StartupInfo
            {
                cb = Marshal.SizeOf<StartupInfo>(),
                dwFlags = 0x00000100, // STARTF_USESTDHANDLES
                hStdInput = hStdinFile != IntPtr.Zero ? hStdinFile : GetStdHandle(-10),
                hStdOutput = GetStdHandle(-11),
                hStdError = GetStdHandle(-12)
            };

            ProcessInformation processInfo;
            const uint CREATE_SUSPENDED = 0x00000004;
            bool created;
            try
            {
                created = CreateProcessW(filePath, new StringBuilder(commandLine), IntPtr.Zero, IntPtr.Zero, true, CREATE_SUSPENDED, IntPtr.Zero, null, ref startup, out processInfo);
            }
            finally
            {
                if (hStdinFile != IntPtr.Zero) CloseHandle(hStdinFile);
            }
            if (!created)
                throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not create contained process.");

            try
            {
                try
                {
                    Add(processInfo.hProcess);
                }
                catch
                {
                    TerminateProcess(processInfo.hProcess, 1);
                    throw;
                }

                if (ResumeThread(processInfo.hThread) == uint.MaxValue)
                {
                    int error = Marshal.GetLastWin32Error();
                    TerminateProcess(processInfo.hProcess, 1);
                    throw new Win32Exception(error, "Could not resume contained process.");
                }

                CloseHandle(processInfo.hThread);
                processInfo.hThread = IntPtr.Zero;

                const uint INFINITE = 0xFFFFFFFF;
                if (WaitForSingleObject(processInfo.hProcess, INFINITE) == uint.MaxValue)
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "Failed waiting for contained process.");

                if (!GetExitCodeProcess(processInfo.hProcess, out uint exitCode))
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not read contained process exit code.");

                return unchecked((int)exitCode);
            }
            finally
            {
                if (processInfo.hThread != IntPtr.Zero) CloseHandle(processInfo.hThread);
                if (processInfo.hProcess != IntPtr.Zero) CloseHandle(processInfo.hProcess);
            }
        }

        public static string BuildCommandLine(string filePath, IEnumerable<string> arguments)
        {
            var sb = new StringBuilder();
            AppendQuotedArgument(sb, filePath);
            if (arguments != null)
            {
                foreach (string arg in arguments)
                {
                    sb.Append(' ');
                    AppendQuotedArgument(sb, arg ?? string.Empty);
                }
            }
            return sb.ToString();
        }

        private static void AppendQuotedArgument(StringBuilder sb, string argument)
        {
            if (argument.Length > 0 && argument.IndexOfAny(new[] { ' ', '\t', '\n', '\v', '"' }) < 0)
            {
                sb.Append(argument);
                return;
            }

            sb.Append('"');
            int backslashes = 0;
            foreach (char c in argument)
            {
                if (c == '\\')
                {
                    backslashes++;
                }
                else if (c == '"')
                {
                    sb.Append('\\', backslashes * 2 + 1);
                    sb.Append('"');
                    backslashes = 0;
                }
                else
                {
                    if (backslashes > 0)
                    {
                        sb.Append('\\', backslashes);
                        backslashes = 0;
                    }
                    sb.Append(c);
                }
            }
            if (backslashes > 0)
                sb.Append('\\', backslashes * 2);
            sb.Append('"');
        }

        public void Dispose() => handle.Dispose();

        [StructLayout(LayoutKind.Sequential)]
        private struct SecurityAttributes
        {
            public int nLength;
            public IntPtr lpSecurityDescriptor;
            [MarshalAs(UnmanagedType.Bool)]
            public bool bInheritHandle;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct StartupInfo
        {
            public int cb;
            public IntPtr lpReserved, lpDesktop, lpTitle;
            public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
            public short wShowWindow, cbReserved2;
            public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct ProcessInformation
        {
            public IntPtr hProcess, hThread;
            public int dwProcessId, dwThreadId;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct BasicLimits
        {
            public long PerProcessUserTimeLimit, PerJobUserTimeLimit;
            public uint LimitFlags;
            public UIntPtr MinimumWorkingSetSize, MaximumWorkingSetSize;
            public uint ActiveProcessLimit;
            public UIntPtr Affinity;
            public uint PriorityClass, SchedulingClass;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct IoCounters
        {
            public ulong ReadOps, WriteOps, OtherOps, ReadBytes, WriteBytes, OtherBytes;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct ExtendedLimits
        {
            public BasicLimits Basic;
            public IoCounters Io;
            public UIntPtr ProcessMemoryLimit, JobMemoryLimit, PeakProcessMemoryUsed, PeakJobMemoryUsed;
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true, SetLastError = true)]
        private static extern SafeFileHandle CreateJobObjectW(IntPtr attributes, string name);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetInformationJobObject(SafeFileHandle job, int infoClass, ref ExtendedLimits limits, uint size);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool AssignProcessToJobObject(SafeFileHandle job, IntPtr process);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr GetStdHandle(int nStdHandle);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool CreateProcessW(string lpApplicationName, StringBuilder lpCommandLine, IntPtr lpProcessAttributes, IntPtr lpThreadAttributes, [MarshalAs(UnmanagedType.Bool)] bool bInheritHandles, uint dwCreationFlags, IntPtr lpEnvironment, string lpCurrentDirectory, ref StartupInfo lpStartupInfo, out ProcessInformation lpProcessInformation);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern uint ResumeThread(IntPtr hThread);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool TerminateProcess(IntPtr hProcess, uint uExitCode);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern uint WaitForSingleObject(IntPtr hHandle, uint dwMilliseconds);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool GetExitCodeProcess(IntPtr hProcess, out uint lpExitCode);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern IntPtr CreateFileW(string lpFileName, uint dwDesiredAccess, uint dwShareMode, ref SecurityAttributes lpSecurityAttributes, uint dwCreationDisposition, uint dwFlagsAndAttributes, IntPtr hTemplateFile);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool CloseHandle(IntPtr hObject);
    }
}
