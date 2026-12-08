using System;
using System.Globalization;

namespace MidnightLighthouse
{
    /// <summary>Parsed player command line. Parsing never throws; unknown or malformed input is ignored.</summary>
    public sealed class CommandLineOptions
    {
        public const float DefaultSettleSeconds = 2f;

        public string CaptureDirectory { get; private set; }
        public bool Mute { get; private set; }
        public float SettleSeconds { get; private set; } = DefaultSettleSeconds;

        private CommandLineOptions() { }

        public static CommandLineOptions Parse(string[] args)
        {
            var options = new CommandLineOptions();
            if (args == null) return options;

            for (int i = 0; i < args.Length; i++)
            {
                string arg = args[i];
                if (arg == null) continue;

                if (Is(arg, "-mute")) options.Mute = true;
                else if (Is(arg, "-captureDir"))
                {
                    string value = ValueAfter(args, i);
                    if (value != null) { options.CaptureDirectory = value; i++; }
                }
                else if (Is(arg, "-captureSettle"))
                {
                    string value = ValueAfter(args, i);
                    if (value != null)
                    {
                        i++;
                        float seconds;
                        if (float.TryParse(value, NumberStyles.Float, CultureInfo.InvariantCulture, out seconds)
                            && !float.IsNaN(seconds) && !float.IsInfinity(seconds) && seconds >= 0f)
                            options.SettleSeconds = seconds;
                    }
                }
            }
            return options;
        }

        private static bool Is(string arg, string flag)
        {
            return string.Equals(arg, flag, StringComparison.OrdinalIgnoreCase);
        }

        // Returns the token after index, or null when it is missing, blank, or looks like another flag.
        private static string ValueAfter(string[] args, int index)
        {
            if (index + 1 >= args.Length) return null;
            string value = args[index + 1];
            if (string.IsNullOrWhiteSpace(value) || value.StartsWith("-", StringComparison.Ordinal)) return null;
            return value;
        }
    }
}
