# Release builds shrink the code with R8 (removes unused classes).
#
# The ML Kit Flutter plugin contains code for Chinese, Devanagari, Japanese
# and Korean text, but we only ship the Latin model (smaller app). R8 then
# complains those classes are missing. They are never used, because the app
# always asks for TextRecognitionScript.latin, so we tell R8 not to worry.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# ML Kit finds some of its own parts by name at run time (reflection). If
# R8 renames or removes them, text recognition fails on the phone with a
# generic "PlatformException: error" even though everything compiles
# (feedback F16, release builds only). Keep ML Kit and its internal vision
# classes as they are. Costs a little APK size.
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_** { *; }
-keep class com.google.android.gms.vision.** { *; }
-keep class com.google.firebase.components.** { *; }
