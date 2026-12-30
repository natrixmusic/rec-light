cmake_minimum_required(VERSION 3.24)
set(CMAKE_OSX_ARCHITECTURES "arm64;x86_64" CACHE STRING "")
set(CMAKE_OSX_DEPLOYMENT_TARGET "12.0" CACHE STRING "")
project(RecLicht VERSION 1.3.0 LANGUAGES C CXX)
if(APPLE)
  enable_language(OBJC OBJCXX)
endif()
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if(DEFINED JUCE_MAP)
  add_subdirectory(${JUCE_MAP} juce EXCLUDE_FROM_ALL)
else()
  include(FetchContent)
  FetchContent_Declare(JUCE GIT_REPOSITORY https://github.com/juce-framework/JUCE.git GIT_TAG 8.0.6 GIT_SHALLOW TRUE)
  FetchContent_MakeAvailable(JUCE)
endif()
if(APPLE)
  include(juce-au.cmake)
endif()

juce_add_plugin(RecLicht
  PRODUCT_NAME "Rec-licht"
  COMPANY_NAME "Natrix"
  BUNDLE_ID me.natrix.reclicht.plugin
  PLUGIN_MANUFACTURER_CODE Ntrx
  PLUGIN_CODE Rlcm
  FORMATS VST3 AU
  VST3_CATEGORIES Fx Tools
  IS_SYNTH FALSE
  NEEDS_MIDI_INPUT FALSE
  NEEDS_MIDI_OUTPUT FALSE
  IS_MIDI_EFFECT FALSE
  COPY_PLUGIN_AFTER_BUILD FALSE)

target_sources(RecLicht PRIVATE Source/Plugin.cpp)
target_include_directories(RecLicht PUBLIC Source)
target_compile_definitions(RecLicht PUBLIC JUCE_WEB_BROWSER=0 JUCE_USE_CURL=0 JUCE_VST3_CAN_REPLACE_VST2=0 JUCE_DISPLAY_SPLASH_SCREEN=0 JUCE_REPORT_APP_USAGE=0)
target_link_libraries(RecLicht PRIVATE juce::juce_audio_utils PUBLIC juce::juce_recommended_config_flags juce::juce_recommended_lto_flags)

# De test bouwt dezelfde bron nog eens, los van een DAW.
juce_add_console_app(RecLichtTest PRODUCT_NAME "RecLichtTest")
target_sources(RecLichtTest PRIVATE test/Test.cpp Source/Plugin.cpp)
target_include_directories(RecLichtTest PRIVATE Source)
target_compile_definitions(RecLichtTest PRIVATE JUCE_WEB_BROWSER=0 JUCE_USE_CURL=0 JUCE_MODAL_LOOPS_PERMITTED=1)
target_link_libraries(RecLichtTest PRIVATE juce::juce_audio_utils juce::juce_recommended_config_flags)
