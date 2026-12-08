using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.InputSystem.LowLevel;

namespace MidnightLighthouse
{
    /// <summary>Null-safe polling helpers over the Input System devices (no input actions asset).</summary>
    internal static class GameInput
    {
        /// <summary>False while the game is paused through Time.timeScale.</summary>
        public static bool GameplayActive
        {
            get { return Time.timeScale > 0f; }
        }

        public static bool KeyPressed(Key key)
        {
            Keyboard keyboard = Keyboard.current;
            return keyboard != null && keyboard[key].wasPressedThisFrame;
        }

        public static bool KeyHeld(Key key)
        {
            Keyboard keyboard = Keyboard.current;
            return keyboard != null && keyboard[key].isPressed;
        }

        public static bool PadPressed(GamepadButton button)
        {
            Gamepad pad = Gamepad.current;
            return pad != null && pad[button].wasPressedThisFrame;
        }

        public static bool PadHeld(GamepadButton button)
        {
            Gamepad pad = Gamepad.current;
            return pad != null && pad[button].isPressed;
        }
    }
}
