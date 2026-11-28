package com.infinitedocuments.reader

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    private val methodChannelName = "com.infinitedocuments.reader/native"
    private val intentChannelName = "com.infinitedocuments.reader/intents"

    private var initialFilePath: String? = null
    private var intentEventSink: EventChannel.EventSink? = null
    private val executor = Executors.newSingleThreadExecutor()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        initialFilePath = extractFilePathFromIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val path = extractFilePathFromIntent(intent)
        if (path != null) {
            initialFilePath = path
            intentEventSink?.success(path)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, intentChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    intentEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    intentEventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialOpenFile" -> {
                        val path = initialFilePath
                        initialFilePath = null
                        result.success(path)
                    }
                    "hasStoragePermission" -> {
                        result.success(checkStoragePermission())
                    }
                    "requestStoragePermission" -> {
                        requestStoragePermission()
                        result.success(true)
                    }
                    "scanDocuments" -> {
                        executor.execute {
                            val docs = DocumentScannerPlugin.scanAllDocuments(applicationContext)
                            runOnUiThread { result.success(docs) }
                        }
                    }
                    "renameFile" -> {
                        val oldPath = call.argument<String>("oldPath") ?: ""
                        val newName = call.argument<String>("newName") ?: ""
                        result.success(FileOperationsPlugin.renameFile(applicationContext, oldPath, newName))
                    }
                    "moveToRecycleBin" -> {
                        val path = call.argument<String>("path") ?: ""
                        result.success(FileOperationsPlugin.moveToRecycleBin(applicationContext, path))
                    }
                    "restoreFromRecycleBin" -> {
                        val trashedPath = call.argument<String>("trashedPath") ?: ""
                        val originalPath = call.argument<String>("originalPath") ?: ""
                        result.success(
                            FileOperationsPlugin.restoreFromRecycleBin(
                                applicationContext,
                                trashedPath,
                                originalPath
                            )
                        )
                    }
                    "deletePermanently" -> {
                        val trashedPath = call.argument<String>("trashedPath") ?: ""
                        result.success(FileOperationsPlugin.deletePermanently(trashedPath))
                    }
                    "pinShortcut" -> {
                        val path = call.argument<String>("path") ?: ""
                        val title = call.argument<String>("title") ?: "Document"
                        result.success(FileOperationsPlugin.pinDocumentShortcut(this, path, title))
                    }
                    "openDefaultReaderSettings" -> {
                        openAppDefaultSettings()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun checkStoragePermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.READ_EXTERNAL_STORAGE
            ) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun requestStoragePermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            if (!Environment.isExternalStorageManager()) {
                try {
                    val intent = Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION).apply {
                        data = Uri.parse("package:$packageName")
                    }
                    startActivity(intent)
                } catch (_: Exception) {
                    startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
                }
            }
        } else {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(
                    Manifest.permission.READ_EXTERNAL_STORAGE,
                    Manifest.permission.WRITE_EXTERNAL_STORAGE
                ),
                1001
            )
        }
    }

    private fun openAppDefaultSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            Intent(Settings.ACTION_APP_OPEN_BY_DEFAULT_SETTINGS, Uri.parse("package:$packageName"))
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
        }
        startActivity(intent)
    }

    private fun extractFilePathFromIntent(intent: Intent?): String? {
        if (intent == null) return null
        val shortcutPath = intent.getStringExtra("shortcut_file_path")
        if (!shortcutPath.isNullOrEmpty() && File(shortcutPath).exists()) {
            return shortcutPath
        }

        val uri: Uri? = when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
            }
            else -> null
        }

        if (uri == null) return null
        if (uri.scheme == "file") return uri.path

        if (uri.scheme == "content") {
            return copyContentUriToCache(uri)
        }
        return null
    }

    private fun copyContentUriToCache(uri: Uri): String? {
        return try {
            var fileName = "document_${System.currentTimeMillis()}"
            contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (nameIndex >= 0 && cursor.moveToFirst()) {
                    fileName = cursor.getString(nameIndex) ?: fileName
                }
            }
            val externalDir = File(cacheDir, "opened_external")
            if (!externalDir.exists()) externalDir.mkdirs()
            val outFile = File(externalDir, fileName)
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(outFile).use { output ->
                    input.copyTo(output)
                }
            }
            outFile.absolutePath
        } catch (_: Exception) {
            null
        }
    }
}
