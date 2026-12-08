using System;
using System.Collections.Generic;

namespace MidnightLighthouse
{
    /// <summary>On/off bookkeeping for every <see cref="Technique"/>. All techniques start on.</summary>
    public sealed class TechniqueState
    {
        private readonly bool[] on;

        public TechniqueState()
        {
            on = new bool[Enum.GetValues(typeof(Technique)).Length];
            for (int i = 0; i < on.Length; i++) on[i] = true;
        }

        public bool IsOn(Technique technique)
        {
            return on[IndexOf(technique)];
        }

        /// <summary>Sets the state; returns true when it actually changed.</summary>
        public bool Set(Technique technique, bool value)
        {
            int index = IndexOf(technique);
            if (on[index] == value) return false;
            on[index] = value;
            return true;
        }

        /// <summary>Flips the state and returns the new value.</summary>
        public bool Toggle(Technique technique)
        {
            int index = IndexOf(technique);
            on[index] = !on[index];
            return on[index];
        }

        /// <summary>Turns everything on and returns the techniques that were off before.</summary>
        public IReadOnlyList<Technique> ResetAll()
        {
            var changed = new List<Technique>();
            for (int i = 0; i < on.Length; i++)
            {
                if (on[i]) continue;
                on[i] = true;
                changed.Add((Technique)i);
            }
            return changed;
        }

        private int IndexOf(Technique technique)
        {
            int index = (int)technique;
            if (index < 0 || index >= on.Length)
                throw new ArgumentOutOfRangeException(nameof(technique), technique, "Unknown technique");
            return index;
        }
    }
}
