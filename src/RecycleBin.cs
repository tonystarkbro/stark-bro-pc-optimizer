using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

namespace StarkOptimizer
{
    public static class RecycleBin
    {
        private const uint RecycleOnDelete = 0x00080000;
        private const uint NoErrorUI = 0x0400;
        private const uint EarlyFailure = 0x00100000;
        private const uint NoConnectedElements = 0x2000;

        [DllImport("shell32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
        private static extern int SHCreateItemFromParsingName(
            string path, IntPtr bindContext, ref Guid iid, out IntPtr item);

        [DllImport("user32.dll", ExactSpelling = true)]
        private static extern IntPtr GetShellWindow();

        public static void Send(string path)
        {
            if (Thread.CurrentThread.GetApartmentState() != ApartmentState.STA)
                throw new InvalidOperationException("Run PowerShell with -STA to use the Recycle Bin.");
            if (GetShellWindow() == IntPtr.Zero)
                throw new InvalidOperationException("The Windows desktop shell is unavailable in this session. The file was left in place.");

            var itemId = new Guid("43826d1e-e718-42ee-bc55-a1e261c37bfe");
            IntPtr item;
            Marshal.ThrowExceptionForHR(SHCreateItemFromParsingName(path, IntPtr.Zero, ref itemId, out item));
            IFileOperation operation = null;
            try
            {
                var operationClass = Type.GetTypeFromCLSID(new Guid("3ad05575-8857-4850-9277-11b85bdb8e09"), true);
                operation = (IFileOperation)Activator.CreateInstance(operationClass);
                operation.SetOperationFlags(RecycleOnDelete | NoErrorUI | EarlyFailure | NoConnectedElements);
                var sink = new RecycleSink();
                IntPtr sinkInterface = Marshal.GetComInterfaceForObject(sink, typeof(IProgressSink));
                try
                {
                    operation.DeleteItem(item, sinkInterface);
                    operation.PerformOperations();
                }
                finally
                {
                    Marshal.Release(sinkInterface);
                }
                bool aborted;
                operation.GetAnyOperationsAborted(out aborted);
                if (aborted || !sink.Confirmed)
                    throw new IOException("Windows did not confirm the item in the Recycle Bin.");
            }
            finally
            {
                if (operation != null) Marshal.ReleaseComObject(operation);
                Marshal.Release(item);
            }
        }

        [ComImport, Guid("947aab5f-0a5c-4c13-b4d6-4bf7836fc9f8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IFileOperation
        {
            void Advise(IntPtr sink, out uint cookie);
            void Unadvise(uint cookie);
            void SetOperationFlags(uint flags);
            void SetProgressMessage([MarshalAs(UnmanagedType.LPWStr)] string message);
            void SetProgressDialog(IntPtr dialog);
            void SetProperties(IntPtr properties);
            void SetOwnerWindow(IntPtr window);
            void ApplyPropertiesToItem(IntPtr item);
            void ApplyPropertiesToItems(IntPtr items);
            void RenameItem(IntPtr item, IntPtr name, IntPtr sink);
            void RenameItems(IntPtr items, IntPtr name);
            void MoveItem(IntPtr item, IntPtr destination, IntPtr name, IntPtr sink);
            void MoveItems(IntPtr items, IntPtr destination);
            void CopyItem(IntPtr item, IntPtr destination, IntPtr name, IntPtr sink);
            void CopyItems(IntPtr items, IntPtr destination);
            void DeleteItem(IntPtr item, IntPtr sink);
            void DeleteItems(IntPtr items);
            void NewItem(IntPtr destination, uint attributes, IntPtr name, IntPtr template, IntPtr sink);
            void PerformOperations();
            void GetAnyOperationsAborted([MarshalAs(UnmanagedType.Bool)] out bool aborted);
        }

        [ComVisible(true), Guid("04b0f1a7-9490-44bc-96e1-4296a31252e2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        public interface IProgressSink
        {
            [PreserveSig] int StartOperations();
            [PreserveSig] int FinishOperations(int result);
            [PreserveSig] int PreRenameItem(uint flags, IntPtr item, IntPtr name);
            [PreserveSig] int PostRenameItem(uint flags, IntPtr item, IntPtr name, int result, IntPtr created);
            [PreserveSig] int PreMoveItem(uint flags, IntPtr item, IntPtr destination, IntPtr name);
            [PreserveSig] int PostMoveItem(uint flags, IntPtr item, IntPtr destination, IntPtr name, int result, IntPtr created);
            [PreserveSig] int PreCopyItem(uint flags, IntPtr item, IntPtr destination, IntPtr name);
            [PreserveSig] int PostCopyItem(uint flags, IntPtr item, IntPtr destination, IntPtr name, int result, IntPtr created);
            [PreserveSig] int PreDeleteItem(uint flags, IntPtr item);
            [PreserveSig] int PostDeleteItem(uint flags, IntPtr item, int result, IntPtr created);
            [PreserveSig] int PreNewItem(uint flags, IntPtr destination, IntPtr name);
            [PreserveSig] int PostNewItem(uint flags, IntPtr destination, IntPtr name, IntPtr template, uint attributes, int result, IntPtr created);
            [PreserveSig] int UpdateProgress(uint total, uint completed);
            [PreserveSig] int ResetTimer();
            [PreserveSig] int PauseTimer();
            [PreserveSig] int ResumeTimer();
        }

        [ComVisible(true), ClassInterface(ClassInterfaceType.None)]
        public sealed class RecycleSink : IProgressSink
        {
            private const uint DeleteRecycleIfPossible = 0x80;
            private const int Cancelled = unchecked((int)0x800704C7);
            public bool Confirmed { get; private set; }

            public int PreDeleteItem(uint flags, IntPtr item)
            {
                return (flags & DeleteRecycleIfPossible) != 0 ? 0 : Cancelled;
            }

            public int PostDeleteItem(uint flags, IntPtr item, int result, IntPtr created)
            {
                // The Shell supplies a non-null item when it can identify the recycled entry.
                Confirmed = result >= 0 && created != IntPtr.Zero && (flags & DeleteRecycleIfPossible) != 0;
                return 0;
            }

            public int StartOperations() { return 0; }
            public int FinishOperations(int result) { return 0; }
            public int PreRenameItem(uint flags, IntPtr item, IntPtr name) { return Cancelled; }
            public int PostRenameItem(uint flags, IntPtr item, IntPtr name, int result, IntPtr created) { return 0; }
            public int PreMoveItem(uint flags, IntPtr item, IntPtr destination, IntPtr name) { return Cancelled; }
            public int PostMoveItem(uint flags, IntPtr item, IntPtr destination, IntPtr name, int result, IntPtr created) { return 0; }
            public int PreCopyItem(uint flags, IntPtr item, IntPtr destination, IntPtr name) { return Cancelled; }
            public int PostCopyItem(uint flags, IntPtr item, IntPtr destination, IntPtr name, int result, IntPtr created) { return 0; }
            public int PreNewItem(uint flags, IntPtr destination, IntPtr name) { return Cancelled; }
            public int PostNewItem(uint flags, IntPtr destination, IntPtr name, IntPtr template, uint attributes, int result, IntPtr created) { return 0; }
            public int UpdateProgress(uint total, uint completed) { return 0; }
            public int ResetTimer() { return 0; }
            public int PauseTimer() { return 0; }
            public int ResumeTimer() { return 0; }
        }
    }
}
