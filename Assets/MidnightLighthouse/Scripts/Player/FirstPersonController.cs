using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.InputSystem.LowLevel;

namespace MidnightLighthouse
{
    /// <summary>
    /// Keyboard/mouse and gamepad first-person walker built on <see cref="CharacterController"/>.
    /// Yaw rotates the root, pitch rotates <c>cameraPivot</c>.
    /// </summary>
    [RequireComponent(typeof(CharacterController))]
    public sealed class FirstPersonController : MonoBehaviour
    {
        [SerializeField] private Transform cameraPivot;
        [SerializeField] private float walkSpeed = 3f;
        [SerializeField] private float sprintSpeed = 5.2f;
        [SerializeField] private float jumpHeight = 0.5f;
        [SerializeField] private float gravity = -19.6f;
        [SerializeField] private float mouseSensitivity = 0.08f;
        [SerializeField] private float gamepadLookSpeed = 140f;
        [SerializeField] private float minPitch = -80f;
        [SerializeField] private float maxPitch = 80f;
        [SerializeField] private float acceleration = 12f;
        [SerializeField] private float headBobAmplitude = 0.025f;
        [SerializeField] private float headBobFrequency = 1.7f;

        private const float GroundStick = -2f;
        private const float GroundProbe = 0.15f;

        private CharacterController body;
        private float yaw;
        private float pitch;
        private float pivotBaseY;
        private Vector3 planarVelocity;
        private float verticalVelocity;
        private float bobPhase;
        private float bobWeight;
        private bool grounded;

        /// <summary>When false there is no movement or look input; gravity still applies.</summary>
        public bool ControlEnabled { get; set; } = true;
        public float Yaw { get { return yaw; } }
        public float Pitch { get { return pitch; } }
        public bool IsGrounded { get { return grounded; } }
        public float PlanarSpeed { get { return planarVelocity.magnitude; } }

        private void Awake()
        {
            body = GetComponent<CharacterController>();
            yaw = transform.eulerAngles.y;
            if (cameraPivot != null)
            {
                pivotBaseY = cameraPivot.localPosition.y;
                pitch = ClampPitch(Mathf.DeltaAngle(0f, cameraPivot.localEulerAngles.x));
            }
            ApplyLook();
        }

        /// <summary>Moves the player instantly; the CharacterController is disabled around the move.</summary>
        public void Teleport(Vector3 position, float yawDegrees, float pitchDegrees)
        {
            if (!IsFinite(position) || float.IsNaN(yawDegrees) || float.IsInfinity(yawDegrees)
                || float.IsNaN(pitchDegrees) || float.IsInfinity(pitchDegrees))
                throw new System.ArgumentException("Teleport arguments must be finite");

            if (body == null) body = GetComponent<CharacterController>();
            body.enabled = false;
            transform.position = position;
            body.enabled = true;
            yaw = yawDegrees;
            pitch = ClampPitch(pitchDegrees);
            planarVelocity = Vector3.zero;
            verticalVelocity = 0f;
            ApplyLook();
        }

        private void Update()
        {
            float dt = Time.deltaTime;
            if (dt <= 0f) return;

            bool jump = false;
            Vector3 desired = Vector3.zero;
            if (ControlEnabled)
            {
                ReadLook(dt);
                jump = GameInput.KeyPressed(Key.Space) || GameInput.PadPressed(GamepadButton.South);
                bool sprint = GameInput.KeyHeld(Key.LeftShift) || GameInput.PadHeld(GamepadButton.LeftStick);
                Vector2 move = ReadMove();
                desired = (transform.right * move.x + transform.forward * move.y) * (sprint ? sprintSpeed : walkSpeed);
            }

            float blend = 1f - Mathf.Exp(-Mathf.Max(0f, acceleration) * dt);
            planarVelocity = Vector3.Lerp(planarVelocity, desired, blend);

            float g = -Mathf.Abs(gravity);
            if (grounded && verticalVelocity < 0f) verticalVelocity = GroundStick;
            if (jump && grounded && OnWalkableGround()) verticalVelocity = Mathf.Sqrt(Mathf.Max(0f, jumpHeight) * -2f * g);
            verticalVelocity += g * dt;

            body.Move((planarVelocity + Vector3.up * verticalVelocity) * dt);
            grounded = body.isGrounded;

            ApplyLook();
            UpdateHeadBob(dt);
        }

        /// <summary>
        /// True when the surface under the controller is one it could walk up. The CharacterController also reports
        /// itself grounded while it touches a steep face, and a jump allowed there climbs walls one hop at a time.
        /// </summary>
        private bool OnWalkableGround()
        {
            Vector3 centre = transform.TransformPoint(body.center);
            float toFeet = body.height * 0.5f;
            RaycastHit hit;
            if (Physics.SphereCast(centre, body.radius * 0.95f, Vector3.down, out hit, toFeet - body.radius + GroundProbe, ~0, QueryTriggerInteraction.Ignore)
                && Vector3.Angle(hit.normal, Vector3.up) <= body.slopeLimit)
                return true;
            // On the edge of a step the sphere meets a corner and reports a tilted normal, so ask the surface straight below too.
            return Physics.Raycast(centre, Vector3.down, out hit, toFeet + GroundProbe, ~0, QueryTriggerInteraction.Ignore)
                && Vector3.Angle(hit.normal, Vector3.up) <= body.slopeLimit;
        }

        private void ReadLook(float dt)
        {
            Vector2 look = Vector2.zero;
            if (Cursor.lockState == CursorLockMode.Locked)
            {
                Mouse mouse = Mouse.current;
                if (mouse != null) look += mouse.delta.ReadValue() * mouseSensitivity;
            }
            Gamepad pad = Gamepad.current;
            if (pad != null && Cursor.lockState == CursorLockMode.Locked)
                look += pad.rightStick.ReadValue() * (gamepadLookSpeed * dt);

            yaw += look.x;
            pitch = ClampPitch(pitch - look.y);
        }

        private static Vector2 ReadMove()
        {
            Vector2 move = Vector2.zero;
            if (GameInput.KeyHeld(Key.W) || GameInput.KeyHeld(Key.UpArrow)) move.y += 1f;
            if (GameInput.KeyHeld(Key.S) || GameInput.KeyHeld(Key.DownArrow)) move.y -= 1f;
            if (GameInput.KeyHeld(Key.D) || GameInput.KeyHeld(Key.RightArrow)) move.x += 1f;
            if (GameInput.KeyHeld(Key.A) || GameInput.KeyHeld(Key.LeftArrow)) move.x -= 1f;
            Gamepad pad = Gamepad.current;
            if (pad != null) move += pad.leftStick.ReadValue();
            return Vector2.ClampMagnitude(move, 1f);
        }

        private void ApplyLook()
        {
            transform.rotation = Quaternion.Euler(0f, yaw, 0f);
            if (cameraPivot != null) cameraPivot.localRotation = Quaternion.Euler(pitch, 0f, 0f);
        }

        private void UpdateHeadBob(float dt)
        {
            if (cameraPivot == null) return;
            float speed = planarVelocity.magnitude;
            float target = grounded && speed > 0.1f ? 1f : 0f;
            bobWeight = Mathf.MoveTowards(bobWeight, target, dt * 6f);
            float stride = walkSpeed > 0.01f ? speed / walkSpeed : 0f;
            bobPhase += dt * headBobFrequency * Mathf.PI * 2f * stride;
            if (bobPhase > Mathf.PI * 200f) bobPhase -= Mathf.PI * 200f;

            Vector3 local = cameraPivot.localPosition;
            local.y = pivotBaseY + Mathf.Sin(bobPhase) * headBobAmplitude * bobWeight;
            cameraPivot.localPosition = local;
        }

        private float ClampPitch(float value)
        {
            return Mathf.Clamp(value, Mathf.Min(minPitch, maxPitch), Mathf.Max(minPitch, maxPitch));
        }

        private static bool IsFinite(Vector3 v)
        {
            return !(float.IsNaN(v.x) || float.IsNaN(v.y) || float.IsNaN(v.z)
                     || float.IsInfinity(v.x) || float.IsInfinity(v.y) || float.IsInfinity(v.z));
        }
    }
}
