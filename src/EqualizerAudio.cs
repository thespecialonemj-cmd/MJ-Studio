using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

namespace RecoilStudio
{
    public static class EqualizerAudio
    {
        [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
        private class EnumeratorClass { }

        [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IDeviceEnumerator
        {
            void EnumAudioEndpoints(int flow, uint mask, out IDeviceCollection devices);
        }

        [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IDeviceCollection
        {
            void GetCount(out uint count);
            void Item(uint index, out IDevice device);
        }

        [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IDevice
        {
            void Activate(ref Guid iid, uint context, IntPtr parameters, out IntPtr instance);
            void OpenPropertyStore(uint access, out IProperties properties);
        }

        [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IProperties
        {
            void GetCount(out uint count);
            void GetAt(uint index, out PropertyKey key);
            void GetValue(ref PropertyKey key, out PropertyValue value);
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct PropertyKey
        {
            public Guid Format;
            public uint Id;

            public PropertyKey(string format, uint id)
            {
                Format = new Guid(format);
                Id = id;
            }
        }

        [StructLayout(LayoutKind.Explicit, Size = 24)]
        private struct PropertyValue
        {
            [FieldOffset(0)] public ushort Type;
            [FieldOffset(8)] public IntPtr Pointer;
        }

        [DllImport("ole32.dll")]
        private static extern int PropVariantClear(ref PropertyValue value);

        public sealed class Device
        {
            public string Name { get; set; }
            public string Id { get; set; }
        }

        private static string ReadString(IProperties properties, PropertyKey key)
        {
            PropertyValue value;
            properties.GetValue(ref key, out value);
            try { return value.Type == 31 ? Marshal.PtrToStringUni(value.Pointer) : null; }
            finally { PropVariantClear(ref value); }
        }

        public static Device[] ListRenderDevices()
        {
            var result = new List<Device>();
            var enumerator = (IDeviceEnumerator)new EnumeratorClass();
            IDeviceCollection devices = null;
            try
            {
                enumerator.EnumAudioEndpoints(0, 1, out devices);
                uint count;
                devices.GetCount(out count);
                for (uint index = 0; index < count; index++)
                {
                    IDevice device = null;
                    IProperties properties = null;
                    try
                    {
                        devices.Item(index, out device);
                        device.OpenPropertyStore(0, out properties);
                        var name = ReadString(properties, new PropertyKey("a45c254e-df1c-4efd-8020-67d146a850e0", 14));
                        var id = ReadString(properties, new PropertyKey("1da5d803-d492-4edd-8c23-e0c0ffee7f0e", 4));
                        Guid guid;
                        if (!String.IsNullOrWhiteSpace(name) && Guid.TryParse(id, out guid))
                            result.Add(new Device { Name = name, Id = guid.ToString("B") });
                    }
                    catch (COMException) { /* A device may be unplugged during enumeration. */ }
                    finally
                    {
                        if (properties != null) Marshal.ReleaseComObject(properties);
                        if (device != null) Marshal.ReleaseComObject(device);
                    }
                }
            }
            finally
            {
                if (devices != null) Marshal.ReleaseComObject(devices);
                Marshal.ReleaseComObject(enumerator);
            }
            return result.ToArray();
        }

        public const string IncludeName = "GameManager-Equalizer.txt";
        public const string IncludeLine = "Include: " + IncludeName;
        public const string Neutral = "# GameManager Equalizer inactive\r\n";
        private static readonly UTF8Encoding Utf8 = new UTF8Encoding(false);

        public static bool Configure(string directory)
        {
            string path = Path.Combine(directory, "config.txt");
            byte[] original = File.ReadAllBytes(path);
            Encoding encoding;
            string config;
            using (var stream = new StreamReader(new MemoryStream(original), Utf8, true))
            {
                config = stream.ReadToEnd();
                encoding = stream.CurrentEncoding;
            }
            using (var reader = new StringReader(config))
            {
                string line;
                while ((line = reader.ReadLine()) != null)
                    if (String.Equals(line.Trim(), IncludeLine, StringComparison.OrdinalIgnoreCase))
                        return false;
            }
            string backup = Path.Combine(directory, "config.GameManager.backup");
            if (!File.Exists(backup)) File.Copy(path, backup, false);
            // An earlier Device or Stage directive could suppress the include.
            int preamble = encoding.GetPreamble().Length;
            var prefix = encoding.GetBytes("# GameManager Equalizer\r\n" + IncludeLine + "\r\n\r\n");
            var updated = new byte[original.Length + prefix.Length];
            Buffer.BlockCopy(original, 0, updated, 0, preamble);
            Buffer.BlockCopy(prefix, 0, updated, preamble, prefix.Length);
            Buffer.BlockCopy(original, preamble, updated, preamble + prefix.Length, original.Length - preamble);
            WriteAtomically(path, updated);
            return true;
        }

        public static void WritePreset(string directory, string preset)
        {
            WriteAtomically(Path.Combine(directory, IncludeName), Utf8.GetBytes(preset));
        }

        private static void WriteAtomically(string path, byte[] bytes)
        {
            string temporary = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
            try
            {
                File.WriteAllBytes(temporary, bytes);
                if (File.Exists(path)) File.Replace(temporary, path, null);
                else File.Move(temporary, path);
            }
            finally { if (File.Exists(temporary)) File.Delete(temporary); }
        }

        public static double Response(double hz, double frequency, double gain, double q)
        {
            double w0 = 2 * Math.PI * frequency / 48000;
            double w = 2 * Math.PI * hz / 48000;
            double amplitude = Math.Pow(10, gain / 40);
            double alphaSin = Math.Sin(w0) * Math.Sin(w) / q;
            double real = 2 * (Math.Cos(w) - Math.Cos(w0));
            double numerator = alphaSin * amplitude;
            double denominator = alphaSin / amplitude;
            return 10 * Math.Log10((real * real + numerator * numerator) / (real * real + denominator * denominator));
        }
    }
}
