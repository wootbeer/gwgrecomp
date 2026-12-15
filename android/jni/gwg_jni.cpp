// Calls from the app's Java side into libmain.so.

#include "disc_extract.hpp"

#include <jni.h>

#include <string>

namespace {
std::string ToString(JNIEnv *env, jstring value) {
  const char *chars = env->GetStringUTFChars(value, nullptr);
  std::string result(chars ? chars : "");
  if (chars)
    env->ReleaseStringUTFChars(value, chars);
  return result;
}
} // namespace

// SetupActivity.nativeExtractDisc(image, folder, progress): extracts the
// disc's game partition into folder (sys/, files/). image may be a
// /proc/self/fd/N path for a file the document picker opened. progress is a
// java.util.function.IntConsumer, called with 0-100. Returns "" when done, or
// what went wrong.
extern "C" JNIEXPORT jstring JNICALL
Java_io_github_wootbeer_gwgrecomp_SetupActivity_nativeExtractDisc(
    JNIEnv *env, jclass, jstring image, jstring folder, jobject progress) {
  jmethodID accept = nullptr;
  if (progress) {
    jclass consumer = env->GetObjectClass(progress);
    accept = env->GetMethodID(consumer, "accept", "(I)V");
  }
  std::string error;
  const bool ok = moderngekko::frontend::ExtractDisc(
      ToString(env, image), ToString(env, folder),
      [&](int percent) {
        if (accept)
          env->CallVoidMethod(progress, accept, static_cast<jint>(percent));
      },
      &error);
  return env->NewStringUTF(ok ? "" : error.c_str());
}
