package com.example.frontend

import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example.frontend/installer")
            .setMethodCallHandler { call, result ->
                if (call.method == "installApk") {
                    val path = call.argument<String>("path")
                    if (path.isNullOrEmpty()) {
                        result.error("BAD_PATH", "path is required", null)
                    } else {
                        result.success(installApk(path))
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun signerHashes(info: PackageInfo): Set<String> {
        val signatures: List<Signature>? =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.signingInfo?.apkContentsSigners?.toList()
            } else {
                @Suppress("DEPRECATION") info.signatures?.toList()
            }
        return signatures?.map { it.toCharsString() }?.toSet() ?: emptySet()
    }

    private fun hasMatchingSignature(file: File): Boolean {
        val flags =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                PackageManager.GET_SIGNING_CERTIFICATES
            } else {
                @Suppress("DEPRECATION") PackageManager.GET_SIGNATURES
            }
        val archive = packageManager.getPackageArchiveInfo(file.absolutePath, flags) ?: return false
        val installed = packageManager.getPackageInfo(packageName, flags)
        val archiveHashes = signerHashes(archive)
        return archiveHashes.isNotEmpty() && archiveHashes == signerHashes(installed)
    }

    private fun installApk(path: String): String {
        val file = File(path)
        if (!file.exists()) return "error:Downloaded APK file not found"
        if (!hasMatchingSignature(file)) return "signature_mismatch"

        // Android 8+: user must allow installs from this app once.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            val settingsIntent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName"),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(settingsIntent)
            return "permission_required"
        }

        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(intent)
        return "installer_opened"
    }
}
