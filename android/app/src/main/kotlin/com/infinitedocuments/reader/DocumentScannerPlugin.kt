package com.infinitedocuments.reader

import android.content.Context
import android.os.Environment
import android.provider.MediaStore
import java.io.File
import java.util.Locale

typealias DocEntry = Map<String, Any>

object DocumentScannerPlugin {

    private val supportedExtensions = setOf(
        "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx",
        "epub", "mobi", "txt", "djvu", "djv", "chm", "rtf",
        "odt", "fb2", "azw", "azw3", "cbr", "cbz", "md",
        "jpg", "jpeg", "png", "webp", "bmp", "gif"
    )

    fun scanAllDocuments(context: Context): List<DocEntry> {
        val resultMap = LinkedHashMap<String, DocEntry>()

        try {
            val uri = MediaStore.Files.getContentUri("external")
            val projection = arrayOf(
                MediaStore.Files.FileColumns.DATA,
                MediaStore.Files.FileColumns.DISPLAY_NAME,
                MediaStore.Files.FileColumns.SIZE,
                MediaStore.Files.FileColumns.DATE_MODIFIED
            )
            context.contentResolver.query(uri, projection, null, null, null)?.use { cursor ->
                val dataIdx = cursor.getColumnIndex(MediaStore.Files.FileColumns.DATA)
                val sizeIdx = cursor.getColumnIndex(MediaStore.Files.FileColumns.SIZE)
                val modIdx = cursor.getColumnIndex(MediaStore.Files.FileColumns.DATE_MODIFIED)

                while (cursor.moveToNext()) {
                    if (dataIdx < 0) continue
                    val path = cursor.getString(dataIdx) ?: continue
                    if (isIgnoredPath(path)) continue
                    val file = File(path)
                    if (!file.exists() || !file.isFile) continue
                    val ext = file.extension.lowercase(Locale.ROOT)
                    if (ext in supportedExtensions) {
                        val size = if (sizeIdx >= 0) cursor.getLong(sizeIdx) else file.length()
                        val modifiedMs = if (modIdx >= 0) cursor.getLong(modIdx) * 1000L else file.lastModified()
                        resultMap[path] = mapOf(
                            "path" to path,
                            "name" to file.name,
                            "extension" to ext,
                            "size" to if (size > 0) size else file.length(),
                            "lastModified" to if (modifiedMs > 0) modifiedMs else file.lastModified()
                        )
                    }
                }
            }
        } catch (_: Exception) {
        }

        try {
            val root = Environment.getExternalStorageDirectory()
            if (root != null && root.exists()) {
                walkDirectory(root, resultMap)
            }
        } catch (_: Exception) {
        }

        return resultMap.values.toList()
    }

    private fun walkDirectory(dir: File, resultMap: MutableMap<String, DocEntry>) {
        val children = dir.listFiles() ?: return
        for (file in children) {
            val path = file.absolutePath
            if (file.isDirectory) {
                if (!isIgnoredPath(path) && !file.name.startsWith(".")) {
                    walkDirectory(file, resultMap)
                }
            } else if (file.isFile) {
                val ext = file.extension.lowercase(Locale.ROOT)
                if (ext in supportedExtensions && !resultMap.containsKey(path)) {
                    resultMap[path] = mapOf(
                        "path" to path,
                        "name" to file.name,
                        "extension" to ext,
                        "size" to file.length(),
                        "lastModified" to file.lastModified()
                    )
                }
            }
        }
    }

    private fun isIgnoredPath(path: String): Boolean {
        val lower = path.lowercase(Locale.ROOT)
        return lower.contains("/android/data/") ||
            lower.contains("/android/obb/") ||
            lower.contains("/.trash") ||
            lower.contains("/.infinitereaderrecyclebin")
    }
}
