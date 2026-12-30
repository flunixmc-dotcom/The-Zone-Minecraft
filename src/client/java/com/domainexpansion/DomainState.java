package com.domainexpansion;

/** Whether the domain is open, plus the cooldown that starts when it closes. */
public final class DomainState {
    private static final int COOLDOWN_TICKS = 10 * 20;
    private static boolean active;
    private static int cooldown;

    public static boolean isActive() { return active; }

    public static int cooldownSeconds() { return (cooldown + 19) / 20; }

    /** Returns false if the cooldown blocked opening. */
    public static boolean toggle() {
        if (active) {
            active = false;
            cooldown = COOLDOWN_TICKS;
            return true;
        }
        if (cooldown > 0) return false;
        active = true;
        return true;
    }

    public static void tick() {
        if (cooldown > 0) cooldown--;
    }

    public static void reset() {
        active = false;
        cooldown = 0;
    }
}
