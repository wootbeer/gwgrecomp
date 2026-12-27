# Native side of the Android app (Gradle's externalNativeBuild points here).
#
# libmain.so: ModernGekko's runner (tools/moderngekko_run.cpp) with Dolphin's
# core and SDL3; SDLActivity loads it and calls its main. With GWG_GENERATED_DIR
# (a build of your own, see android/README.md) also libgRGLE7D_recomp.so: the
# game's code, compiled from the module the desktop build generated from your own
# disc. Without it nothing of the game is built in: its code is translated on the
# device, from the player's disc.
cmake_minimum_required(VERSION 3.25)
project(gwgrecomp_android C CXX)

set(GWG_GENERATED_DIR "" CACHE PATH
    "dolrecomp-output/generated of your desktop build (modules/RGLE7D/<hash>/dolrecomp-output/generated)")
if(GWG_GENERATED_DIR AND NOT EXISTS "${GWG_GENERATED_DIR}/generated.h")
  message(FATAL_ERROR
    "No recompiled game code at '${GWG_GENERATED_DIR}'. Run make recompile on the desktop "
    "first and set gwg.desktopDir in android/local.properties (android/README.md).")
endif()

set(_repo "${CMAKE_CURRENT_SOURCE_DIR}/..")
set(_mg "${_repo}/lib/ModernGekko")

# The same ModernGekko options as the desktop build (Makefile), less the
# desktop tools and Lossless Scaling (too slow on phone GPUs, as ortarecomp
# measured).
set(BUILD_TESTING OFF CACHE BOOL "" FORCE)
set(MODERNGEKKO_ENABLE_DISC_TOOL OFF CACHE BOOL "" FORCE)
set(MODERNGEKKO_WII_CLASSIC_CONTROLLERS ON CACHE BOOL "" FORCE)
set(MODERNGEKKO_USER_DIRECTORY_NAME gwgrecomp CACHE STRING "" FORCE)
set(MODERNGEKKO_DEFAULT_WINDOW_TITLE "Geometry Wars: Galaxies" CACHE STRING "" FORCE)
add_subdirectory("${_mg}" moderngekko)

if(GWG_GENERATED_DIR)
# The game module, built the way moderngekko-port builds it on the desktop.
set(GAME_ID RGLE7D CACHE STRING "" FORCE)
set(GENERATED_DIR "${GWG_GENERATED_DIR}" CACHE PATH "" FORCE)
set(CHASSIS_ABI_DIR "${_mg}/vendor/dolphin/Source/Core/Core/PowerPC/StaticRecomp" CACHE PATH "" FORCE)
get_filename_component(_profile "${_repo}/config/ModuleProfiles/RGLE7D.profdata" ABSOLUTE)
set(RECOMPCORE_MODULE_PROFILE "${_profile}" CACHE FILEPATH "" FORCE)
set(GXRUNTIME_DIR "${_mg}/vendor/dolphin/GXRuntime" CACHE PATH "" FORCE)
add_subdirectory("${_mg}/vendor/dolphin/module-template" module)
# Android installs only lib*.so from the APK.
set_target_properties(gRGLE7D_recomp PROPERTIES PREFIX "lib")
endif()

# The Java side's calls into libmain: disc extraction for the first start, and
# the touch controls (descore's touch module, drawn by TouchControlsView).
target_sources(moderngekko-run PRIVATE
    jni/gwg_jni.cpp
    jni/gwg_touch.cpp
    jni/descore/touch/descore_touch.c)
set_source_files_properties(jni/descore/touch/descore_touch.c
    TARGET_DIRECTORY moderngekko-run PROPERTIES
    COMPILE_DEFINITIONS DESCORE_TOUCH_NO_GL)
target_include_directories(moderngekko-run PRIVATE "${_mg}/tools" jni)
