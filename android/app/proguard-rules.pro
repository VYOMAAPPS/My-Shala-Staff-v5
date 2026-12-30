# Release builds minify (isMinifyEnabled = true in build.gradle.kts). Same rules as the parent app.

# Flutter wrapper rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.**

# Razorpay (Campus Wallet top-up)
-keep class com.razorpay.** { *; }
-dontwarn com.razorpay.**
-keepattributes *Annotation*
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}

# Cashfree (Campus Wallet top-up)
-keep class com.cashfree.** { *; }
-dontwarn com.cashfree.**

# Ignore warnings for classes that are referenced but not used
-ignorewarnings
