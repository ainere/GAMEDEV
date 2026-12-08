using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.InputSystem.LowLevel;

namespace MidnightLighthouse
{
    /// <summary>Esc / gamepad start pauses; Q quits while paused; left click resumes.</summary>
    public sealed class PauseControl : MonoBehaviour
    {
        [SerializeField] private FirstPersonController player;

        private bool paused;
        private bool started;
        private bool cursorOwned;
        private float savedTimeScale = 1f;
        private bool savedControl = true;
        private CursorLockMode savedLockState;
        private bool savedCursorVisible;

        public bool IsPaused { get { return paused; } }
        public event System.Action<bool> PausedChanged;

        private void Start()
        {
            savedLockState = Cursor.lockState;
            savedCursorVisible = Cursor.visible;
            cursorOwned = true;
            started = true;
            LockCursor();
        }

        private void OnDisable()
        {
            if (paused)
            {
                Time.timeScale = savedTimeScale;
                paused = false;
            }
            if (cursorOwned)
            {
                Cursor.lockState = savedLockState;
                Cursor.visible = savedCursorVisible;
                cursorOwned = false;
            }
        }

        private void OnEnable()
        {
            if (started && !cursorOwned)
            {
                cursorOwned = true;
                LockCursor();
            }
        }

        private void OnApplicationFocus(bool hasFocus)
        {
            if (hasFocus && started && cursorOwned && !paused) LockCursor();
        }

        private void Update()
        {
            bool pausePressed = GameInput.KeyPressed(Key.Escape) || GameInput.PadPressed(GamepadButton.Start);
            if (pausePressed)
            {
                SetPaused(!paused);
                return;
            }
            if (!paused) return;

            Mouse mouse = Mouse.current;
            if (GameInput.KeyPressed(Key.Q)) Application.Quit();
            else if (mouse != null && mouse.leftButton.wasPressedThisFrame) SetPaused(false);
        }

        private void SetPaused(bool value)
        {
            if (paused == value) return;
            paused = value;
            if (paused)
            {
                savedTimeScale = Time.timeScale;
                Time.timeScale = 0f;
                if (player != null)
                {
                    savedControl = player.ControlEnabled;
                    player.ControlEnabled = false;
                }
                Cursor.lockState = CursorLockMode.None;
                Cursor.visible = true;
            }
            else
            {
                Time.timeScale = savedTimeScale;
                if (player != null) player.ControlEnabled = savedControl;
                LockCursor();
            }
            if (PausedChanged != null) PausedChanged(paused);
        }

        private static void LockCursor()
        {
            Cursor.lockState = CursorLockMode.Locked;
            Cursor.visible = false;
        }
    }
}
