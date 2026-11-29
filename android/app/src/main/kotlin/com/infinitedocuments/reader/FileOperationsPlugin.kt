package com.infinitedocuments.reader

import android.content.Context
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.drawable.Icon
import android.media.MediaScannerConnection
import android.os.Build
import java.io.File
import java.util.UUID

object FileOperationsPlugin {

    fun renameFile(context: Context, oldPath: String, newName: String): String? {
        val oldFile = File(oldPath)
        if (!oldFile.exists()) return null
        val parent = oldFile.parentFile ?: return null
        val safeName = if (newName.contains(".")) newName else "$newName.${oldFile.extension}"
        val newFile = File(parent, safeName)
        if (newFile.exists()) return null
        val success = oldFile.renameTo(newFile)
        if (success) {
            MediaScannerConnection.scanFile(
                context,
                arrayOf(oldFile.absolutePath, newFile.absolutePath),
                null,
                null
            )
            return newFile.absolutePath
        }
        return null
    }

    fun moveToRecycleBin(context: Context, originalPath: String): String? {
        val src = File(originalPath)
        if (!src.exists()) return null
        val binDir = File(context.filesDir, "recycle_bin")
        if (!binDir.exists()) binDir.mkdirs()

        val trashedFile = File(binDir, "${UUID.randomUUID()}_${src.name}")
        return try {
            if (!src.renameTo(trashedFile)) {
                src.copyTo(trashedFile, overwrite = true)
                src.delete()
            }
            MediaScannerConnection.scanFile(context, arrayOf(originalPath), null, null)
            trashedFile.absolutePath
        } catch (e: Exception) {
            null
        }
    }

    fun restoreFromRecycleBin(context: Context, trashedPath: String, originalPath: String): Boolean {
        val src = File(trashedPath)
        if (!src.exists()) return false
        var dest = File(originalPath)
        dest.parentFile?.mkdirs()

        if (dest.exists()) {
            val base = dest.nameWithoutExtension
            val ext = dest.extension
            dest = File(dest.parentFile, "${base}_restored_${System.currentTimeMillis()}.$ext")
        }

        return try {
            if (!src.renameTo(dest)) {
                src.copyTo(dest, overwrite = true)
                src.delete()
            }
            MediaScannerConnection.scanFile(context, arrayOf(dest.absolutePath), null, null)
            true
        } catch (e: Exception) {
            false
        }
    }

    fun deletePermanently(trashedPath: String): Boolean {
        val file = File(trashedPath)
        return if (file.exists()) file.delete() else true
    }

    fun pinDocumentShortcut(context: Context, filePath: String, title: String): Boolean {
        val launchIntent = Intent(context, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            putExtra("shortcut_file_path", filePath)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val shortcutManager = context.getSystemService(ShortcutManager::class.java)
            if (shortcutManager != null && shortcutManager.isRequestPinShortcutSupported) {
                val iconId = context.resources.getIdentifier(
                    "ic_launcher",
                    "mipmap",
                    context.packageName
                )
                val builder = ShortcutInfo.Builder(context, "doc_${filePath.hashCode()}")
                    .setShortLabel(title.take(24))
                    .setLongLabel(title)
                    .setIntent(launchIntent)
                if (iconId != 0) {
                    builder.setIcon(Icon.createWithResource(context, iconId))
                }
                shortcutManager.requestPinShortcut(builder.build(), null)
                return true
            }
        }
        return false
    }
}
