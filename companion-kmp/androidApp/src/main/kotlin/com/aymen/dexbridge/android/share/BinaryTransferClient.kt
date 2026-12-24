package com.aymen.dexbridge.android.share

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import org.json.JSONObject
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.net.InetSocketAddress
import java.net.Socket

object BinaryTransferClient {
    private const val BINARY_DROP_PORT = 47893

    fun resolveFileMetadata(context: Context, uri: Uri): Pair<String, Long> {
        var name: String? = null
        var size: Long = -1L
        context.contentResolver.query(
            uri,
            arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
            null,
            null,
            null
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                val sizeIdx = cursor.getColumnIndex(OpenableColumns.SIZE)
                if (nameIdx >= 0) name = cursor.getString(nameIdx)
                if (sizeIdx >= 0) size = cursor.getLong(sizeIdx)
            }
        }
        val safeName = name?.takeIf { it.isNotBlank() }
            ?: uri.lastPathSegment?.substringAfterLast('/')
            ?: "GalaxDeck-File"
        return safeName to size
    }

    fun sendFile(
        context: Context,
        uri: Uri,
        host: String,
        token: String,
        onProgress: (sentBytes: Long, totalBytes: Long) -> Unit = { _, _ -> }
    ): String? = runCatching {
        val (fileName, totalBytes) = resolveFileMetadata(context, uri)
        val headerJson = JSONObject()
            .put("token", token)
            .put("fileName", fileName)
            .toString()
            .toByteArray(Charsets.UTF_8)

        context.contentResolver.openInputStream(uri)?.use { input ->
            Socket().use { socket ->
                socket.connect(InetSocketAddress(host, BINARY_DROP_PORT), 5_000)
                socket.tcpNoDelay = true
                DataOutputStream(socket.getOutputStream()).use { out ->
                    out.writeLong(headerJson.size.toLong())
                    out.write(headerJson)
                    val buffer = ByteArray(65_536)
                    var totalSent = 0L
                    while (true) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        out.write(buffer, 0, read)
                        totalSent += read
                        onProgress(totalSent, totalBytes)
                    }
                    out.flush()
                }
            }
        } ?: return null
        fileName
    }.getOrNull()

    fun sendLocalFile(
        file: File,
        exportName: String,
        host: String,
        token: String,
        onProgress: (sentBytes: Long, totalBytes: Long) -> Unit = { _, _ -> }
    ): String? = runCatching {
        if (!file.exists() || !file.canRead()) return null
        val totalBytes = file.length()
        val headerJson = JSONObject()
            .put("token", token)
            .put("fileName", exportName)
            .toString()
            .toByteArray(Charsets.UTF_8)

        file.inputStream().use { input ->
            Socket().use { socket ->
                socket.connect(InetSocketAddress(host, BINARY_DROP_PORT), 5_000)
                socket.tcpNoDelay = true
                DataOutputStream(socket.getOutputStream()).use { out ->
                    out.writeLong(headerJson.size.toLong())
                    out.write(headerJson)
                    val buffer = ByteArray(65_536)
                    var totalSent = 0L
                    while (true) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        out.write(buffer, 0, read)
                        totalSent += read
                        onProgress(totalSent, totalBytes)
                    }
                    out.flush()
                }
            }
        }
        exportName
    }.getOrNull()

    /**
     * Pulls a file offered by the Mac over BinaryDropServer (port 47893) without ADB,
     * saving it into Download/GalaxDeck via MediaStore (no storage permission needed on API 29+).
     */
    fun pullOfferedFile(
        context: Context,
        host: String,
        token: String,
        offerId: String,
        fileName: String,
        mimeType: String = "application/octet-stream"
    ): String? = runCatching {
        val safeName = File(fileName).name.ifBlank { "GalaxDeck-File" }
        val headerJson = JSONObject()
            .put("token", token)
            .put("op", "pull")
            .put("offerId", offerId)
            .toString()
            .toByteArray(Charsets.UTF_8)

        Socket().use { socket ->
            socket.connect(InetSocketAddress(host, BINARY_DROP_PORT), 5_000)
            socket.soTimeout = 30_000
            socket.tcpNoDelay = true

            val out = DataOutputStream(socket.getOutputStream())
            out.writeLong(headerJson.size.toLong())
            out.write(headerJson)
            out.flush()

            val input = DataInputStream(socket.getInputStream())
            val size = input.readLong()
            if (size < 0L) return null

            val resolver = context.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, safeName)
                put(MediaStore.Downloads.MIME_TYPE, mimeType.ifBlank { "application/octet-stream" })
                put(
                    MediaStore.Downloads.RELATIVE_PATH,
                    "${Environment.DIRECTORY_DOWNLOADS}/GalaxDeck"
                )
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val itemUri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: return null

            try {
                resolver.openOutputStream(itemUri)?.use { fileOut ->
                    val buffer = ByteArray(65_536)
                    var remaining = size
                    while (remaining > 0L) {
                        val toRead = minOf(buffer.size.toLong(), remaining).toInt()
                        val read = input.read(buffer, 0, toRead)
                        if (read <= 0) break
                        fileOut.write(buffer, 0, read)
                        remaining -= read
                    }
                    fileOut.flush()
                    if (remaining > 0L) {
                        resolver.delete(itemUri, null, null)
                        return null
                    }
                } ?: run {
                    resolver.delete(itemUri, null, null)
                    return null
                }

                val done = ContentValues().apply {
                    put(MediaStore.Downloads.IS_PENDING, 0)
                }
                resolver.update(itemUri, done, null, null)
                "/sdcard/Download/GalaxDeck/$safeName"
            } catch (t: Throwable) {
                resolver.delete(itemUri, null, null)
                throw t
            }
        }
    }.getOrNull()
}
