package com.satraders.billing

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ReceiptListener.install(this,MethodChannel(flutterEngine.dartExecutor.binaryMessenger,"sa/receipts"))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sa/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "version" -> {
                        @Suppress("DEPRECATION")
                        val info = packageManager.getPackageInfo(packageName, 0)
                        @Suppress("DEPRECATION")
                        val build = if (android.os.Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
                        result.success("v${info.versionName?.removeSuffix("-test")} • Build $build • TEST")
                    }
                    "online" -> {
                        val cm = getSystemService(android.net.ConnectivityManager::class.java)
                        result.success(cm.getNetworkCapabilities(cm.activeNetwork)
                            ?.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true)
                    }
                    "unlock" -> {
                        if (android.os.Build.VERSION.SDK_INT < 30) {
                            result.success(false)
                        } else {
                            val auth = android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG or
                                android.hardware.biometrics.BiometricManager.Authenticators.DEVICE_CREDENTIAL
                            val prompt = android.hardware.biometrics.BiometricPrompt.Builder(this)
                                .setTitle("Unlock S.A Traders")
                                .setAllowedAuthenticators(auth).build()
                            prompt.authenticate(android.os.CancellationSignal(), mainExecutor,
                                object : android.hardware.biometrics.BiometricPrompt.AuthenticationCallback() {
                                    override fun onAuthenticationSucceeded(value: android.hardware.biometrics.BiometricPrompt.AuthenticationResult) {
                                        result.success(true)
                                    }
                                    override fun onAuthenticationError(code: Int, message: CharSequence) {
                                        result.success(false)
                                    }
                                })
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sa/recovery")
            .setMethodCallHandler { call, result ->
                if (call.method == "directory") result.success(noBackupFilesDir.absolutePath)
                else result.notImplemented()
            }
    }
}
