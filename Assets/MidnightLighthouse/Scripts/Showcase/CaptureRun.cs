using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.Text;
using UnityEngine;

namespace MidnightLighthouse
{
    /// <summary>
    /// Build verification from the command line. "-mute" silences the audio. "-captureDir &lt;folder&gt;" places the
    /// camera at each viewpoint in turn, saves a screenshot there and quits. It does nothing during normal play.
    /// </summary>
    [DefaultExecutionOrder(100)]
    public sealed class CaptureRun : MonoBehaviour
    {
        [SerializeField] private Transform[] viewpoints;
        [SerializeField] private FirstPersonController player;
        [SerializeField] private Transform cameraTransform;

        private float savedVolume = 1f;
        private bool volumeChanged;
        private bool controlDisabledByUs;
        private bool holdingPose;
        private Vector3 heldPosition;
        private Quaternion heldRotation;

        private void Start()
        {
            CommandLineOptions options = CommandLineOptions.Parse(System.Environment.GetCommandLineArgs());
            if (options.Mute)
            {
                savedVolume = AudioListener.volume;
                volumeChanged = true;
                AudioListener.volume = 0f;
            }

            if (options.CaptureDirectory != null) StartCoroutine(Capture(options));
        }

        private void OnDestroy()
        {
            if (volumeChanged) AudioListener.volume = savedVolume;
            if (controlDisabledByUs && player != null) player.ControlEnabled = true;
        }

        // Other components (view mode switch) rewrite the camera pose in LateUpdate, so hold the capture pose here.
        private void LateUpdate()
        {
            if (holdingPose && cameraTransform != null)
                cameraTransform.SetPositionAndRotation(heldPosition, heldRotation);
        }

        private IEnumerator Capture(CommandLineOptions options)
        {
            if (viewpoints == null || viewpoints.Length == 0 || cameraTransform == null)
            {
                Debug.LogError("CaptureRun needs viewpoints and a camera transform.");
                Application.Quit(2);
                yield break;
            }

            string directory = options.CaptureDirectory;
            try { Directory.CreateDirectory(directory); }
            catch (System.Exception e)
            {
                Debug.LogError("CaptureRun cannot create '" + directory + "': " + e.Message);
                Application.Quit(2);
                yield break;
            }

            if (player != null)
            {
                controlDisabledByUs = player.ControlEnabled;
                player.ControlEnabled = false;
            }

            var files = new List<string>();
            for (int i = 0; i < viewpoints.Length; i++)
            {
                Transform viewpoint = viewpoints[i];
                if (viewpoint == null) continue;
                heldPosition = viewpoint.position;
                heldRotation = viewpoint.rotation;
                holdingPose = true;

                yield return new WaitForSeconds(options.SettleSeconds);

                string file = string.Format("{0:00}_{1}.png", i, SanitizeFileName(viewpoint.name));
                ScreenCapture.CaptureScreenshot(Path.Combine(directory, file));
                files.Add(file);
                for (int f = 0; f < 3; f++) yield return null;
            }
            holdingPose = false;

            var report = new StringBuilder();
            foreach (string file in files) report.AppendLine(file);
            try { File.WriteAllText(Path.Combine(directory, "capture_done.txt"), report.ToString()); }
            catch (System.Exception e) { Debug.LogError("CaptureRun cannot write capture_done.txt: " + e.Message); }
            Application.Quit();
        }

        private static string SanitizeFileName(string name)
        {
            if (string.IsNullOrWhiteSpace(name)) return "view";
            var sb = new StringBuilder(name.Length);
            char[] invalid = Path.GetInvalidFileNameChars();
            foreach (char c in name.Trim())
                sb.Append(char.IsWhiteSpace(c) || System.Array.IndexOf(invalid, c) >= 0 ? '_' : c);
            return sb.ToString();
        }
    }
}
