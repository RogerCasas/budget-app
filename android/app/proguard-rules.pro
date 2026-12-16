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
