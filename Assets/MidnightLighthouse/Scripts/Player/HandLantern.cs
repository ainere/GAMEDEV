using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.InputSystem.LowLevel;

namespace MidnightLighthouse
{
    /// <summary>
    /// The lantern the player carries. F takes it out or puts it away. Putting it away draws it in toward the body
    /// and lowers it below the view, tilting from the hand as it goes, and its light fades out before it gets there.
    /// Taking it out reverses that, and the lantern swings briefly before it hangs still. Held out, it also draws
    /// back toward the body when something is in front of it, so neither the model nor its light passes through a
    /// wall.
    /// </summary>
    public sealed class HandLantern : MonoBehaviour
    {
        [SerializeField] private Light lanternLight;
        [SerializeField] private Renderer glassRenderer;
        [SerializeField, ColorUsage(false, true)] private Color emissionColor = new Color(4f, 2.2f, 0.8f);
        [SerializeField] private float lightIntensity = 3f;
        [SerializeField] private bool startsLit = true;

        [Header("Taking out and putting away")]
        [SerializeField] private float raiseSeconds = 0.55f;
        [SerializeField] private float stowSeconds = 0.5f;
        [Tooltip("Local position when put away: beside the hip, wholly below the bottom edge of the view.")]
        [SerializeField] private Vector3 stowedPosition = new Vector3(0.26f, -0.7f, 0.36f);
        [Tooltip("Where the hand holds the lantern, in the lantern's own space. The lantern tilts and swings about this point.")]
        [SerializeField] private Vector3 gripPoint = new Vector3(0f, 0.285f, 0f);
        [Tooltip("Tilt in degrees when fully put away. X tips the base away from the player, Y leans it toward the body.")]
        [SerializeField] private Vector2 stowTilt = new Vector2(22f, 9f);
        [Tooltip("Size in degrees of the swing as the lantern comes to rest in the hand.")]
        [SerializeField] private float settleSwingDegrees = 6f;

        [Header("Drawing back from obstacles")]
        [Tooltip("Local position when something blocks the held position. Inside the player's collision radius and below the view.")]
        [SerializeField] private Vector3 tuckedPosition = new Vector3(0.14f, -0.4f, 0.18f);
        [SerializeField] private float obstacleRadius = 0.14f;

        /// <summary>At or below this free fraction of the reach, the lantern is fully tucked.</summary>
        private const float TuckedAtFraction = 0.45f;
        /// <summary>The light is out below this level and full above the next one, so it never travels lit to the hip.</summary>
        private const float GlowStartsAt = 0.4f;
        private const float GlowFullAt = 0.9f;
        /// <summary>Above 1, the lantern is drawn in before it is lowered, and raised before it is held out.</summary>
        private const float PathBend = 1.6f;
        private const float SettleStartsAt = 0.8f;
        private const float SettleDamping = 3f;
        private const float SettleRadiansPerSecond = 7.5f;
        private const float SettleFinished = 10f;

        private MaterialPropertyBlock block;
        private Renderer[] renderers;
        private Vector3 heldPosition;
        private Quaternion heldRotation;
        private float level;       // 0 = put away, 1 = held out
        private float reach = 1f;  // 0 = tucked against the body, 1 = at the held position
        private float settleClock = SettleFinished;
        private bool lit;

        /// <summary>True while the lantern is held out.</summary>
        public bool IsLit { get { return lit; } }
        public event System.Action<bool> LitChanged;

        private void Awake()
        {
            block = new MaterialPropertyBlock();
            renderers = GetComponentsInChildren<Renderer>(true);
            heldPosition = transform.localPosition;
            heldRotation = transform.localRotation;
            lit = startsLit;
            level = lit ? 1f : 0f;
            Apply();
            Pose();
        }

        private void OnDisable()
        {
            if (glassRenderer != null) glassRenderer.SetPropertyBlock(null);
        }

        private void OnEnable()
        {
            if (block != null) Apply();
        }

        public void SetLit(bool value)
        {
            if (lit == value) return;
            lit = value;
            if (LitChanged != null) LitChanged(lit);
        }

        private void Update()
        {
            if (GameInput.GameplayActive && (GameInput.KeyPressed(Key.F) || GameInput.PadPressed(GamepadButton.West)))
                SetLit(!lit);

            // One number drives the whole motion, so reversing part way continues from where the lantern is.
            float seconds = lit ? raiseSeconds : stowSeconds;
            float before = level;
            level = Mathf.MoveTowards(level, lit ? 1f : 0f, seconds > 0.0001f ? Time.deltaTime / seconds : 1f);
            // The swing begins while the lantern is still arriving, so the two motions run into each other.
            if (lit && before < SettleStartsAt && level >= SettleStartsAt)
                settleClock = 0f;
            else if (settleClock < SettleFinished)
                settleClock += Time.deltaTime;
            Apply();
        }

        private void LateUpdate()
        {
            // After the player and the camera pivot have moved this frame. Drawing back is immediate so the lantern
            // never spends a frame inside a wall; returning is eased.
            float free = FreeReach();
            reach = free < reach ? free : Mathf.MoveTowards(reach, free, Time.deltaTime * 4f);
            Pose();
        }

        /// <summary>Places the lantern for the current level and reach.</summary>
        private void Pose()
        {
            float eased = level * level * level * (level * (level * 6f - 15f) + 10f);
            float outward = Mathf.Pow(eased, PathBend);
            float upward = 1f - Mathf.Pow(1f - eased, PathBend);

            Vector3 held = Vector3.Lerp(tuckedPosition, heldPosition, reach);
            // With an obstacle in front, the lantern goes straight down from where it is tucked.
            float stowedDepth = Mathf.Lerp(tuckedPosition.z, stowedPosition.z, reach);
            var position = new Vector3(
                Mathf.Lerp(stowedPosition.x, held.x, outward),
                Mathf.Lerp(stowedPosition.y, held.y, upward),
                Mathf.Lerp(stowedDepth, held.z, outward));

            // The swing on arrival tips the base toward the camera, so it shrinks as the lantern draws back.
            float swing = settleClock < SettleFinished
                ? settleSwingDegrees * reach * eased * Mathf.Exp(-SettleDamping * settleClock) * Mathf.Sin(SettleRadiansPerSecond * settleClock)
                : 0f;
            float away = 1f - eased;
            Quaternion tilt = Quaternion.Euler(-stowTilt.x * away - swing, 0f, -stowTilt.y * away + swing * 0.35f);

            // The transform's origin is the lantern's base. Turning about the grip keeps the hand still.
            transform.localRotation = heldRotation * tilt;
            transform.localPosition = position + heldRotation * (gripPoint - tilt * gripPoint);
        }

        /// <summary>How much of the way to the held position is clear: 1 with nothing in front, 0 when fully blocked.</summary>
        private float FreeReach()
        {
            Transform pivot = transform.parent;
            if (pivot == null) return 1f;
            Vector3 origin = pivot.position;
            Vector3 toHeld = pivot.TransformPoint(heldPosition) - origin;
            float distance = toHeld.magnitude;
            if (distance < 0.0001f) return 1f;

            RaycastHit hit;
            if (!Physics.SphereCast(origin, obstacleRadius, toHeld / distance, out hit, distance, ~0, QueryTriggerInteraction.Ignore))
                return 1f;
            return Mathf.InverseLerp(TuckedAtFraction, 1f, hit.distance / distance);
        }

        private void Apply()
        {
            // Hidden only once fully put away, by which point the lantern is below the view.
            bool visible = level > 0.001f;
            if (renderers != null)
                foreach (Renderer r in renderers)
                    if (r != null && r.enabled != visible) r.enabled = visible;

            float glow = Mathf.SmoothStep(0f, 1f, Mathf.InverseLerp(GlowStartsAt, GlowFullAt, level));

            // Only the intensity is animated. The enabled flag belongs to the realtime lights toggle.
            if (lanternLight != null)
                lanternLight.intensity = lightIntensity * glow;

            if (glassRenderer != null)
            {
                glassRenderer.GetPropertyBlock(block);
                block.SetColor(ShaderIds.EmissionColor, emissionColor * glow);
                glassRenderer.SetPropertyBlock(block);
            }
        }
    }
}
