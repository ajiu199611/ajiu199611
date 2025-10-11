#include <Arduino.h>
#define USE_NIMBLE
#include <BleMouse.h>

// BLE device name and manufacturer (visible to the phone)
static BleMouse bleMouse("Kuaishou Swipe", "ESP32-C3", 100);

// Timing configuration (adjust as needed)
static const uint32_t START_DELAY_MS = 5000;      // Wait after connect to position cursor
static const uint32_t SWIPE_INTERVAL_MS = 3500;   // Time between swipes

// Drag gesture configuration
static const int DRAG_DISTANCE_PIXELS = 800;      // Total upward drag distance
static const int DRAG_STEP_PIXELS = 16;           // Pixels per step (smaller = smoother)
static const int DRAG_STEP_DELAY_MS = 3;          // Delay per step for smoothness
static const int PRESS_HOLD_MS = 50;              // Hold before moving to ensure drag
static const int AFTER_RELEASE_MS = 120;          // Small delay after releasing

static unsigned long startMillis = 0;
static unsigned long lastSwipeAt = 0;
static bool automationArmed = false;

static void performSwipeUp()
{
  bleMouse.press(MOUSE_LEFT);
  delay(PRESS_HOLD_MS);

  int remaining = DRAG_DISTANCE_PIXELS;
  while (remaining > 0) {
    const int step = remaining > DRAG_STEP_PIXELS ? DRAG_STEP_PIXELS : remaining;
    bleMouse.move(0, -step); // negative Y = up
    delay(DRAG_STEP_DELAY_MS);
    remaining -= step;
  }

  delay(AFTER_RELEASE_MS);
  bleMouse.release(MOUSE_LEFT);
}

void setup()
{
  Serial.begin(115200);
  delay(1000);
  Serial.println("[KS] Booting...");

  bleMouse.begin();
  Serial.println("[KS] BLE Mouse started, waiting for connection...");

  startMillis = millis();
}

void loop()
{
  if (!bleMouse.isConnected()) {
    // Not connected, disarm automation and wait
    automationArmed = false;
    delay(250);
    return;
  }

  // Arm automation after an initial delay (time to place cursor over video)
  if (!automationArmed) {
    if (millis() - startMillis >= START_DELAY_MS) {
      automationArmed = true;
      lastSwipeAt = 0; // force immediate first swipe
      Serial.println("[KS] Connected. Automation armed.");
    } else {
      delay(50);
      return;
    }
  }

  const unsigned long now = millis();
  if (now - lastSwipeAt < SWIPE_INTERVAL_MS) {
    delay(10);
    return;
  }

  Serial.println("[KS] Swipe up");
  performSwipeUp();
  lastSwipeAt = now;
  delay(10);
}
