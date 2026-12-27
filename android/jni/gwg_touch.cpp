// On-screen touch controls for Geometry Wars: Galaxies (Android), on top of
// descore's touch module (descore/touch, the owner's shared Android code), as
// in ortarecomp's touch_controls.c.
//
// TouchControlsView (Java) calls the JNI functions here on the UI thread: it
// forwards touches, the screen size and whether a gamepad is connected, and
// draws the controls from descore_touch_get_shapes(). What they hold goes to
// player 1's Classic Controller through Dolphin's touch input overrider
// (InputCommon/ControllerInterface/Touch), the same emulated controller a
// gamepad drives: the left stick moves, the right stick aims and fires, BOMB is
// L (the game bombs with it), START is + (it pauses), OK and BACK are A and B
// for the game's menus. Those listen to the D-pad only, and the D-pad does
// nothing in play, so the left stick presses it too. MENU opens the in-game
// menu (settings, quit). A control is locked while a finger holds it: a plain override ends as
// soon as the gamepad's own input changes, and a handheld's built-in sticks
// report tiny changes at rest, which let go of the touch sticks.

extern "C" {
#include "descore/touch/descore_touch.h" // C, without guards of its own
}

#include "frontend_config.hpp"
#include "moderngekko/lockstep.hpp"
#include "moderngekko/menu.hpp"
#include "netplay/messages.h"

#include "Core/Core.h"
#include "Core/System.h"
#include "InputCommon/ControllerInterface/Touch/InputOverrider.h"

#include <SDL3/SDL.h>
#include <jni.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <string>

namespace {

using ciface::Touch::ControlID;

enum Button { BUTTON_A, BUTTON_B, BUTTON_BOMB, BUTTON_START, BUTTON_MENU, BUTTON_COUNT };
const char *const kLabels[BUTTON_COUNT] = {"OK", "BACK", "BOMB", "START", "MENU"};
constexpr int kGameButtons = BUTTON_MENU; // those before it are the controller's
// The Classic Controller inputs each button holds (BOMB: L, both its click
// and its analog travel, as a pad's trigger pulled all the way).
const ControlID kControls[kGameButtons][2] = {
    {ControlID::CLASSIC_A_BUTTON, ControlID::CLASSIC_A_BUTTON},
    {ControlID::CLASSIC_B_BUTTON, ControlID::CLASSIC_B_BUTTON},
    {ControlID::CLASSIC_L_DIGITAL, ControlID::CLASSIC_L_ANALOG},
    {ControlID::CLASSIC_PLUS_BUTTON, ControlID::CLASSIC_PLUS_BUTTON},
};
// The Wii Remote the touch controls drive: player 1's, or online this
// phone's own player's.
int Player() { return moderngekko::lockstep::LocalPort(); }
constexpr int kMoveStick = 0, kAimStick = 1;

bool initialized, gamepad_connected, overrider_registered;
std::atomic<int> setting_mode{0}; // 0 auto (hide with a gamepad), 1 always, 2 off

bool ButtonsHidden() {
  switch (setting_mode.load()) {
  case 1:
    return false;
  case 2:
    return true;
  default:
    return gamepad_connected;
  }
}

// To the app's log ("Share log"). Not SDL_Log: once the game runs, Dolphin's
// gamepad code has SDL's messages.
template <typename... Args> void Log(const char *format, Args... args) {
  std::fprintf(stderr, (std::string("touch: ") + format + "\n").c_str(), args...);
}

// What the fingers hold. The in-game menu holds controls of its own the same
// way (the game's Home button always, the buttons while it is open), and those
// aren't let go here.
std::array<bool, ControlID::NUMBER_OF_CONTROLS> held{};

bool IsStick(ControlID control) {
  return control == ControlID::CLASSIC_LEFT_STICK_X || control == ControlID::CLASSIC_LEFT_STICK_Y ||
         control == ControlID::CLASSIC_RIGHT_STICK_X || control == ControlID::CLASSIC_RIGHT_STICK_Y;
}

void Hold(int player, ControlID control, double state) {
  held[control] = true;
  ciface::Touch::LockControlState(player, control, state);
}

void LetGo(int player, ControlID control) {
  if (!held[control])
    return;
  held[control] = false;
  if (IsStick(control) || !moderngekko::menu::IsOpen())
    ciface::Touch::ClearControlState(player, control);
}

// The game ignores a stick up to about 0.3 of the way, a third of the circle
// under the thumb, and the ship stopped there on each change of direction.
// Past a small rest area the stick is beyond that at once, and all the way
// at about half the circle. Aiming is a direction only: all the way.
constexpr float kRest = 0.07f, kFull = 0.55f, kGameDeadZone = 0.40f;

// The D-pad direction the left stick holds: 0 none, else a ControlID.
int dpad_held = 0;
void HoldDpad(float x, float y) {
  const float ax = std::fabs(x), ay = std::fabs(y);
  int wanted = 0;
  // One direction at a time; the one held stays through the corners.
  if (std::max(ax, ay) >= (dpad_held ? 0.35f : 0.5f)) {
    const bool was_x = dpad_held == ControlID::CLASSIC_DPAD_LEFT || dpad_held == ControlID::CLASSIC_DPAD_RIGHT;
    const bool use_x = dpad_held ? ax * (was_x ? 1.4f : 1.0f) > ay * (was_x ? 1.0f : 1.4f) : ax > ay;
    wanted = use_x ? (x < 0 ? ControlID::CLASSIC_DPAD_LEFT : ControlID::CLASSIC_DPAD_RIGHT)
                   : (y < 0 ? ControlID::CLASSIC_DPAD_UP : ControlID::CLASSIC_DPAD_DOWN);
  }
  if (wanted == dpad_held)
    return;
  if (dpad_held)
    LetGo(Player(), static_cast<ControlID>(dpad_held));
  dpad_held = wanted;
  if (wanted)
    Hold(Player(), static_cast<ControlID>(wanted), 1.0);
}

void OnKey(unsigned char key, int down) {
  if (key >= BUTTON_COUNT || !overrider_registered)
    return;
  if (key == BUTTON_MENU) {
    if (down && !moderngekko::menu::IsOpen())
      moderngekko::menu::Back(); // opens it
    return;
  }
  for (const ControlID control : kControls[key]) {
    if (down)
      Hold(Player(), control, 1.0);
    else
      LetGo(Player(), control);
  }
}

// descore's y grows downwards, the Classic Controller's upwards. Released
// (0, 0): the override goes, so a gamepad's stick works again.
void OnStick(int index, float x, float y) {
  if (!overrider_registered)
    return;
  const bool move = index == kMoveStick;
  const ControlID cx = move ? ControlID::CLASSIC_LEFT_STICK_X : ControlID::CLASSIC_RIGHT_STICK_X;
  const ControlID cy = move ? ControlID::CLASSIC_LEFT_STICK_Y : ControlID::CLASSIC_RIGHT_STICK_Y;
  if (move)
    HoldDpad(x, y);
  if (x == 0.0f && y == 0.0f) {
    LetGo(Player(), cx);
    LetGo(Player(), cy);
    return;
  }
  const float length = std::hypot(x, y);
  float scale = 0.0f;
  if (length > kRest) {
    const float pushed = std::min(1.0f, (length - kRest) / (kFull - kRest));
    scale = (move ? kGameDeadZone + (1.0f - kGameDeadZone) * pushed : 1.0f) / length;
  }
  Hold(Player(), cx, std::clamp(x * scale, -1.0f, 1.0f));
  Hold(Player(), cy, std::clamp(-y * scale, -1.0f, 1.0f));
}

void ReleaseAll() {
  for (int id = 0; id < DESCORE_TOUCH_MAX_POINTERS; id++)
    descore_touch_handle(DESCORE_TOUCH_ACTION_POINTER_UP, id, -1.0f, -1.0f);
  if (!overrider_registered)
    return;
  for (int i = ControlID::FIRST_WII_CONTROL; i <= ControlID::LAST_WII_CONTROL; ++i)
    LetGo(Player(), static_cast<ControlID>(i));
}

// Both sticks low in the corners, where thumbs rest, and each comes to a thumb
// put down elsewhere in its part of the screen; BOMB just above the aim stick,
// OK beside it (the other thumb has the menu's direction); MENU and BACK top
// left and START top right, away from the sticks. Sizes follow the screen height and the
// Size setting (descore's scale steps).
void Layout(int width, int height) {
  const float w = static_cast<float>(width), h = static_cast<float>(height);
  const float base = std::max(h * 0.12f, descore_touch_min_cell_px());
  const float c = base * descore_touch_scale_value(descore_touch_scale_step()) /
                  descore_touch_scale_value(DESCORE_TOUCH_SCALE_DEFAULT_STEP);
  const float m = h * 0.04f;
  const float r = c * 1.35f; // stick radius
  // MENU, BACK and START: small, along the top edge, over as little of the HUD
  // (score, multiplier, the target) as can be.
  const float tw = c * 1.35f, th = c * 0.65f;
  const unsigned char keys[BUTTON_COUNT] = {BUTTON_A, BUTTON_B, BUTTON_BOMB, BUTTON_START, BUTTON_MENU};

  descore_touch_set_screen_size(width, height);
  descore_touch_set_stick(kMoveStick, m + r * 1.15f, h - m - r * 1.15f, r, OnStick);
  descore_touch_set_stick(kAimStick, w - m - r * 1.15f, h - m - r * 1.15f, r, OnStick);
  const float zone_top = h * 0.2f, zone_width = w * 0.42f;
  descore_touch_set_stick_zone(kMoveStick, 0, zone_top, zone_width, h - zone_top);
  descore_touch_set_stick_zone(kAimStick, w - zone_width, zone_top, zone_width, h - zone_top);
  descore_touch_set_stick_style(kMoveStick, DESCORE_TOUCH_STICK_ANALOG);
  descore_touch_set_stick_style(kAimStick, DESCORE_TOUCH_STICK_ANALOG);

  const float above = h - m - r * 2.3f - c * 0.25f - c; // a row above the sticks
  descore_touch_set_button(BUTTON_A, w - m - r * 1.15f - c * 1.8f, above, c, c, &keys[BUTTON_A], 1, false);
  descore_touch_set_button(BUTTON_BOMB, w - m - r * 1.15f - c * 0.5f, above, c, c, &keys[BUTTON_BOMB], 1,
                           false);
  const float corner = m * 0.5f;
  descore_touch_set_button(BUTTON_MENU, corner, corner, tw, th, &keys[BUTTON_MENU], 1, false);
  descore_touch_set_button(BUTTON_B, corner * 2.0f + tw, corner, tw, th, &keys[BUTTON_B], 1, false);
  descore_touch_set_button(BUTTON_START, w - corner - tw, corner, tw, th, &keys[BUTTON_START], 1,
                           false);
}

std::filesystem::path UserDirectory(JNIEnv *env, jstring path) {
  const char *chars = env->GetStringUTFChars(path, nullptr);
  std::filesystem::path result = chars ? chars : "";
  if (chars)
    env->ReleaseStringUTFChars(path, chars);
  return result;
}

moderngekko::frontend::ConfigResult LoadUserConfig(JNIEnv *env, jstring path) {
  return moderngekko::frontend::LoadConfig(UserDirectory(env, path), true);
}

jint TouchModeNumber(const std::string &mode) {
  return mode == "always" ? 1 : mode == "off" ? 2 : 0;
}

} // namespace

#define TOUCH_JNI(name) Java_io_github_wootbeer_gwgrecomp_TouchControlsView_##name

extern "C" {

// The screen size and settings (mode 0 auto, 1 always, 2 off; size step
// 0-8, descore's; opacity in percent); lays the controls out again.
JNIEXPORT void JNICALL TOUCH_JNI(nativeLayout)(JNIEnv *, jclass, jint width, jint height,
                                               jfloat density, jint mode, jint size_step,
                                               jint opacity) {
  if (!initialized) {
    descore_touch_init(BUTTON_COUNT, OnKey, nullptr);
    initialized = true;
  }
  ReleaseAll(); // a finger held through it would leave its control held
  setting_mode = mode;
  descore_touch_set_display_density(density);
  descore_touch_set_scale_step(size_step);
  descore_touch_set_opacity(static_cast<float>(opacity) / 100.0f);
  Layout(width, height);
  if (ButtonsHidden())
    ReleaseAll();
  descore_touch_set_gamepad_connected(ButtonsHidden());
  Log("laid out at %dx%d (mode %d, size step %d, opacity %d%%)", width, height, mode,
          size_step, opacity);
}

// One pointer of a touch event (Android's action codes, which descore
// shares). Bit 0: taken; bit 2: redraw.
JNIEXPORT jint JNICALL TOUCH_JNI(nativeTouch)(JNIEnv *, jclass, jint action, jint pointer_id,
                                              jfloat x, jfloat y) {
  if (!initialized || pointer_id < 0 || pointer_id >= DESCORE_TOUCH_MAX_POINTERS)
    return 0;
  const bool taken = descore_touch_handle(action, pointer_id, x, y);
  return taken ? (1 | 4) : 0;
}

// `reason`: why every finger was let go, for the log (empty: not worth a line).
JNIEXPORT void JNICALL TOUCH_JNI(nativeReleaseAll)(JNIEnv *env, jclass, jstring reason) {
  if (!initialized)
    return;
  const char *text = reason ? env->GetStringUTFChars(reason, nullptr) : nullptr;
  static int lines;
  if (text && *text && std::find(held.begin(), held.end(), true) != held.end() && ++lines <= 50)
    Log("let go of what the fingers held: %s", text);
  if (text)
    env->ReleaseStringUTFChars(reason, text);
  ReleaseAll();
}

// A gamepad (a handheld's built-in one too) connected or gone: on Auto the
// controls hide while there is one.
JNIEXPORT void JNICALL TOUCH_JNI(nativeSetGamepadConnected)(JNIEnv *, jclass, jboolean connected) {
  if (gamepad_connected != static_cast<bool>(connected))
    Log("%s", connected ? "a gamepad has the game (Auto hides the controls)" : "no gamepad in use");
  gamepad_connected = connected;
  if (!initialized)
    return;
  if (ButtonsHidden())
    ReleaseAll();
  descore_touch_set_gamepad_connected(ButtonsHidden());
}

// Shapes to draw, 7 floats each (kind, button, x, y, w, h, alpha); returns how
// many.
JNIEXPORT jint JNICALL TOUCH_JNI(nativeGetShapes)(JNIEnv *env, jclass, jfloatArray out) {
  if (!initialized)
    return 0;
  DescoreTouchShape shapes[DESCORE_TOUCH_MAX_BUTTONS + 16];
  const int capacity = std::min<int>(env->GetArrayLength(out) / 7, SDL_arraysize(shapes));
  const int count = descore_touch_get_shapes(shapes, capacity);
  jfloat *v = env->GetFloatArrayElements(out, nullptr);
  for (int i = 0; i < count; i++) {
    jfloat *o = v + i * 7;
    o[0] = static_cast<jfloat>(shapes[i].kind);
    o[1] = static_cast<jfloat>(shapes[i].button);
    o[2] = shapes[i].x;
    o[3] = shapes[i].y;
    o[4] = shapes[i].w;
    o[5] = shapes[i].h;
    o[6] = shapes[i].alpha;
  }
  env->ReleaseFloatArrayElements(out, v, 0);
  return count;
}

JNIEXPORT jstring JNICALL TOUCH_JNI(nativeButtonLabel)(JNIEnv *env, jclass, jint button) {
  return env->NewStringUTF(button >= 0 && button < BUTTON_COUNT ? kLabels[button] : "");
}

// Bit 1: the in-game menu is open (its rows take the taps).
// Bit 0: the game is running, so touch is for the controls (before that, and
// while it is paused in the background, touches are let through). The first
// time, hooks the controls into this player's (player 1's offline) emulated Wii Remote and Classic
// Controller (they exist once the game has booted).
JNIEXPORT jint JNICALL TOUCH_JNI(nativePoll)(JNIEnv *, jclass) {
  const bool running = Core::GetState(Core::System::GetInstance()) == Core::State::Running;
  if (running && !overrider_registered) {
    ciface::Touch::RegisterWiiInputOverrider(Player());
    overrider_registered = true;
    Log("controls hooked into player %d", Player() + 1);
  }
  return (running ? 1 : 0) | (moderngekko::menu::IsOpen() ? 2 : 0);
}

// The in-game menu: the phone's Back button (false: no menu), a tap (as
// fractions of the screen), and what was chosen in it for Java to open: 1 the
// touch settings, 2 the chat, 0 nothing.
JNIEXPORT jboolean JNICALL TOUCH_JNI(nativeMenuBack)(JNIEnv *, jclass) {
  return moderngekko::menu::Back() ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT void JNICALL TOUCH_JNI(nativeMenuTap)(JNIEnv *, jclass, jfloat x, jfloat y) {
  moderngekko::menu::Tap(x, y);
}

JNIEXPORT jint JNICALL TOUCH_JNI(nativeMenuRequest)(JNIEnv *, jclass) {
  switch (moderngekko::menu::TakeHostRequest()) {
  case moderngekko::menu::HostRequest::TouchSettings:
    return 1;
  case moderngekko::menu::HostRequest::Chat:
    return 2;
  default:
    return 0;
  }
}

// The touch settings live in config.ini's [Touch] (touch, touch_size,
// touch_opacity), with the launcher's other settings: its Controls page
// and the in-game menu's Touch controls change the same values.
JNIEXPORT jintArray JNICALL TOUCH_JNI(nativeTouchSettings)(JNIEnv *env, jclass,
                                                           jstring user_directory) {
  moderngekko::frontend::ConfigResult config = LoadUserConfig(env, user_directory);
  const moderngekko::frontend::ConfigResult defaults;
  if (!config)
    config = defaults;
  const jint values[3] = {TouchModeNumber(config.touch), config.touch_size,
                          config.touch_opacity};
  jintArray result = env->NewIntArray(3);
  if (result)
    env->SetIntArrayRegion(result, 0, 3, values);
  return result;
}

JNIEXPORT void JNICALL TOUCH_JNI(nativeSaveTouchSettings)(JNIEnv *env, jclass,
                                                          jstring user_directory, jint mode,
                                                          jint size_step, jint opacity) {
  moderngekko::frontend::ConfigResult config = LoadUserConfig(env, user_directory);
  if (!config) {
    Log("settings not saved, config.ini: %s", config.error.c_str());
    return;
  }
  config.touch = mode == 1 ? "always" : mode == 2 ? "off" : "auto";
  config.touch_size = std::clamp<int>(size_step, 0, 8);
  config.touch_opacity = std::clamp<int>(opacity, 0, 100);
  std::string error;
  if (!moderngekko::frontend::SaveConfig(UserDirectory(env, user_directory), config, &error))
    Log("settings not saved: %s", error.c_str());
}

// Netplay's chat, from the in-game menu (Android has no T key for the
// overlay). The text comes from an EditText as
// Java's modified UTF-8; chat_send keeps only plain ASCII of it.
JNIEXPORT jstring JNICALL TOUCH_JNI(nativeSendChat)(JNIEnv *env, jclass, jstring text) {
  std::string typed;
  if (text != nullptr) {
    const char *chars = env->GetStringUTFChars(text, nullptr);
    if (chars != nullptr) {
      typed.assign(chars, strnlen(chars, 2048));
      env->ReleaseStringUTFChars(text, chars);
    }
  }
  const std::string problem = mgnet::chat_send(typed);
  return env->NewStringUTF(problem.c_str());
}

} // extern "C"
