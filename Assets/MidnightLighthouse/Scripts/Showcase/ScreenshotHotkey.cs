using System;
using System.IO;
using UnityEngine;
using UnityEngine.InputSystem;

namespace MidnightLighthouse
{
    /// <summary>F12 saves a PNG under persistentDataPath/Screenshots.</summary>
    public sealed class ScreenshotHotkey : MonoBehaviour
    {
        /// <summary>Raised with the full path; the file itself is written at the end of the frame.</summary>
        public event Action<string> Captured;

        private void Update()
        {
            if (!GameInput.KeyPressed(Key.F12)) return;

            string directory = Path.Combine(Application.persistentDataPath, "Screenshots");
            try { Directory.CreateDirectory(directory); }
            catch (Exception e)
            {
                Debug.LogWarning("Screenshot folder unavailable: " + e.Message);
                return;
            }
            string path = Path.Combine(directory, "midnight_" + DateTime.Now.ToString("yyyyMMdd_HHmmss_fff") + ".png");
            ScreenCapture.CaptureScreenshot(path);
            if (Captured != null) Captured(path);
        }
    }
}
