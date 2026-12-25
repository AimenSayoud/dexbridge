package com.aymen.dexbridge.android.ui

import android.app.Application
import android.app.DownloadManager
import android.content.ClipboardManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Environment
import android.provider.Settings
import java.io.File
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.aymen.dexbridge.android.GalaxDeckCompanionApp
import com.aymen.dexbridge.android.audio.AudioCapturePermissions
import com.aymen.dexbridge.android.audio.AudioPlaybackState
import com.aymen.dexbridge.android.audio.AudioStreamMode
import com.aymen.dexbridge.android.audio.UpSource
import com.aymen.dexbridge.android.service.BridgeForegroundService
import com.aymen.dexbridge.android.service.DexNotificationListener
import com.aymen.dexbridge.android.share.BinaryTransferClient
import com.aymen.dexbridge.android.telemetry.DeviceTelemetryReader
import com.aymen.dexbridge.shared.domain.ConnectionState
import com.aymen.dexbridge.shared.domain.DiscoveredMacHost
import com.aymen.dexbridge.shared.protocol.BridgeMessage
import com.aymen.dexbridge.shared.protocol.BridgeMessage.MacCommand.CommandType
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.filterIsInstance
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID

data class DiscoveredApk(
    val label: String,
    val exportName: String,
    val file: File,
    val sizeMb: String,
    val isDownloadedFile: Boolean
)

@Serializable
enum class MacroKind {
    APP,
    URL,
    SCRIPT
}

@Serializable
data class CustomMacro(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val kind: MacroKind,
    val payload: String,
    val requireBiometric: Boolean = false
)

@Serializable
data class TransferHistoryEntry(
    val id: String = UUID.randomUUID().toString(),
    val fileName: String,
    val sizeLabel: String,
    val timestampLabel: String,
    val uriString: String? = null,
    val filePath: String? = null,
    val succeeded: Boolean = true
)

@Serializable
data class ReceivedFromMacEntry(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val remotePath: String,
    val isDirectory: Boolean = false,
    val timestampLabel: String
)

class MainViewModel(application: Application) : AndroidViewModel(application) {

    private val app = application as GalaxDeckCompanionApp

    val connectionState: StateFlow<ConnectionState> = app.bridgeClient.connectionState
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), ConnectionState.Disconnected)

    val audioPlaybackState: StateFlow<AudioPlaybackState> = app.audioStreamClient.state
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), AudioPlaybackState.Idle)

    val audioMode: StateFlow<AudioStreamMode> = app.audioStreamClient.mode
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), AudioStreamMode())

    private val _hasMicPermission = MutableStateFlow(AudioCapturePermissions.hasMicPermission(app))
    val hasMicPermission: StateFlow<Boolean> = _hasMicPermission.asStateFlow()

    val discoveredHosts: StateFlow<List<DiscoveredMacHost>> = app.bonjourDiscovery.discoveredHosts
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())

    private val prefs = app.getSharedPreferences("galaxdeck_pairing", Context.MODE_PRIVATE)
    private val _notificationAccessGranted = MutableStateFlow(false)
    val notificationAccessGranted: StateFlow<Boolean> = _notificationAccessGranted.asStateFlow()

    private val _pairedMacName = MutableStateFlow(prefs.getString("mac_name", null))
    val pairedMacName: StateFlow<String?> = _pairedMacName.asStateFlow()

    private val _scanStatusMessage = MutableStateFlow<String?>(null)
    val scanStatusMessage: StateFlow<String?> = _scanStatusMessage.asStateFlow()

    private val _activeAudioCommand = MutableStateFlow(CommandType.SET_AUDIO_MAC)
    val activeAudioCommand: StateFlow<CommandType> = _activeAudioCommand.asStateFlow()

    private val _isPhoneMicActive = MutableStateFlow(false)
    val isPhoneMicActive: StateFlow<Boolean> = _isPhoneMicActive.asStateFlow()

    private val _isPrivacyShieldOn = MutableStateFlow(false)
    val isPrivacyShieldOn: StateFlow<Boolean> = _isPrivacyShieldOn.asStateFlow()

    private val _isRecordingVoiceMemo = MutableStateFlow(false)
    val isRecordingVoiceMemo: StateFlow<Boolean> = _isRecordingVoiceMemo.asStateFlow()

    val nowPlaying: StateFlow<BridgeMessage.NowPlaying?> = app.bridgeClient.incomingMessages
        .filterIsInstance<BridgeMessage.NowPlaying>()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), BridgeForegroundService.latestNowPlaying)

    val macTelemetry: StateFlow<BridgeMessage.MacTelemetry?> = app.bridgeClient.incomingMessages
        .filterIsInstance<BridgeMessage.MacTelemetry>()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    val recentNotifications: StateFlow<List<BridgeMessage.NotificationEvent>> =
        DexNotificationListener.recentNotifications

    private val jsonCodec = Json { ignoreUnknownKeys = true }

    private val _customMacros = MutableStateFlow<List<CustomMacro>>(loadSavedMacros())
    val customMacros: StateFlow<List<CustomMacro>> = _customMacros.asStateFlow()

    private val _requireBiometric = MutableStateFlow(prefs.getBoolean("require_biometric", true))
    val requireBiometric: StateFlow<Boolean> = _requireBiometric.asStateFlow()

    private val _transferHistory = MutableStateFlow<List<TransferHistoryEntry>>(loadSavedHistory())
    val transferHistory: StateFlow<List<TransferHistoryEntry>> = _transferHistory.asStateFlow()

    private val _receivedFromMac = MutableStateFlow<List<ReceivedFromMacEntry>>(loadSavedReceivedFromMac())
    val receivedFromMac: StateFlow<List<ReceivedFromMacEntry>> = _receivedFromMac.asStateFlow()

    private val _telemetry = MutableStateFlow(DeviceTelemetryReader(app).read())
    val telemetry: StateFlow<BridgeMessage.Telemetry> = _telemetry.asStateFlow()

    private val _isUploadingFiles = MutableStateFlow(false)
    val isUploadingFiles: StateFlow<Boolean> = _isUploadingFiles.asStateFlow()

    private val _uploadProgress = MutableStateFlow<Float?>(null)
    val uploadProgress: StateFlow<Float?> = _uploadProgress.asStateFlow()

    private val _uploadingFileName = MutableStateFlow<String?>(null)
    val uploadingFileName: StateFlow<String?> = _uploadingFileName.asStateFlow()

    private val _availableApks = MutableStateFlow<List<DiscoveredApk>>(emptyList())
    val availableApks: StateFlow<List<DiscoveredApk>> = _availableApks.asStateFlow()

    private val _recentTransfers = MutableStateFlow<List<String>>(emptyList())
    val recentTransfers: StateFlow<List<String>> = _recentTransfers.asStateFlow()

    private val _trackpadSensitivity = MutableStateFlow(1.6f)
    val trackpadSensitivity: StateFlow<Float> = _trackpadSensitivity.asStateFlow()

    init {
        app.bonjourDiscovery.startDiscovery()
        refreshPermissions()
        autoReconnectIfSaved()
        observeBonjourAutoConnect()
        observeMacFileReceipts()
    }

    private fun observeMacFileReceipts() {
        viewModelScope.launch {
            kotlinx.coroutines.flow.merge(
                app.bridgeClient.incomingMessages.filterIsInstance<BridgeMessage.FileReceived>(),
                BridgeForegroundService.pulledFiles
            ).collect { msg ->
                MediaScannerConnection.scanFile(app, arrayOf(msg.remotePath), null, null)
                val entry = ReceivedFromMacEntry(
                    name = msg.name,
                    remotePath = msg.remotePath,
                    isDirectory = msg.isDirectory,
                    timestampLabel = nowTimeLabel()
                )
                val updated = (listOf(entry) + _receivedFromMac.value).take(12)
                _receivedFromMac.value = updated
                runCatching {
                    prefs.edit().putString("received_from_mac_v1", jsonCodec.encodeToString(updated)).apply()
                }
            }
        }
    }

    private fun observeBonjourAutoConnect() {
        viewModelScope.launch {
            discoveredHosts.collect { hosts ->
                val state = app.bridgeClient.connectionState.value
                val savedToken = prefs.getString("token", null)
                val savedRemote = prefs.getString("remote_url", null)
                if (state is ConnectionState.Disconnected && !savedToken.isNullOrBlank()) {
                    val mac = hosts.firstOrNull() ?: return@collect
                    prefs.edit().putString("host", mac.host).putInt("port", mac.port).apply()
                    BridgeForegroundService.start(app, mac.host, mac.port, savedToken, savedRemote)
                }
            }
        }
    }

    private fun autoReconnectIfSaved() {
        val savedHost = prefs.getString("host", null)
        val savedPort = prefs.getInt("port", BridgeMessage.DEFAULT_PORT)
        val savedToken = prefs.getString("token", null)
        val savedRemote = prefs.getString("remote_url", null)
        if (!savedToken.isNullOrBlank() && (!savedHost.isNullOrBlank() || !savedRemote.isNullOrBlank())) {
            app.bridgeClient.setPairingToken(savedToken)
            app.bridgeClient.setRemoteWssUrl(savedRemote)
            BridgeForegroundService.start(app, savedHost.orEmpty(), savedPort, savedToken, savedRemote)
        }
    }

    fun handleScannedQrUri(rawValue: String) {
        val uri = runCatching { Uri.parse(rawValue.trim()) }.getOrNull()
        if (uri == null || uri.scheme != "galaxdeck" || uri.host != "pair") {
            _scanStatusMessage.value = "Invalid GalaxDeck QR code"
            return
        }
        val host = uri.getQueryParameter("h")?.trim().orEmpty()
        val port = uri.getQueryParameter("p")?.toIntOrNull() ?: BridgeMessage.DEFAULT_PORT
        val token = uri.getQueryParameter("t")?.trim().orEmpty()
        val macName = uri.getQueryParameter("n")?.trim().orEmpty().ifEmpty { "MacBook" }
        val remoteUrl = uri.getQueryParameter("w")?.trim().orEmpty()
            .takeIf { it.startsWith("wss://") || it.startsWith("https://") }
            ?.replaceFirst("https://", "wss://")

        if ((host.isEmpty() && remoteUrl.isNullOrBlank()) || token.isEmpty()) {
            _scanStatusMessage.value = "QR code missing host or token"
            return
        }

        prefs.edit().apply {
            if (host.isNotEmpty()) putString("host", host)
            putInt("port", port)
            putString("token", token)
            putString("mac_name", macName)
            if (!remoteUrl.isNullOrBlank()) putString("remote_url", remoteUrl) else remove("remote_url")
            apply()
        }

        _pairedMacName.value = macName
        _scanStatusMessage.value = if (!remoteUrl.isNullOrBlank()) {
            "Paired with $macName (Wi-Fi + Cloudflare)"
        } else {
            "Paired with $macName ($host)"
        }
        app.bridgeClient.setPairingToken(token)
        app.bridgeClient.setRemoteWssUrl(remoteUrl)
        BridgeForegroundService.start(app, host, port, token, remoteUrl)
    }

    fun refreshPermissions() {
        val flat = Settings.Secure.getString(
            app.contentResolver,
            "enabled_notification_listeners"
        ).orEmpty()
        val cn = ComponentName(app, DexNotificationListener::class.java).flattenToString()
        _notificationAccessGranted.value = flat.contains(cn)
        _hasMicPermission.value = AudioCapturePermissions.hasMicPermission(app)
        _telemetry.value = DeviceTelemetryReader(app).read()
    }

    fun requestDuplexAudioMode(down: Boolean, up: UpSource) {
        val newMode = AudioStreamMode(down = down, up = up)
        app.audioStreamClient.requestMode(newMode)
        if (!down && up == UpSource.OFF) {
            app.audioStreamClient.stop()
            return
        }
        val state = app.audioStreamClient.state.value
        if (state is AudioPlaybackState.Idle || state is AudioPlaybackState.Error) {
            val connHost = (app.bridgeClient.connectionState.value as? ConnectionState.Connected)?.host
            val host = connHost ?: prefs.getString("host", null)
            val token = prefs.getString("token", null)
            if (!host.isNullOrBlank() && !token.isNullOrBlank()) {
                app.audioStreamClient.start(host = host, token = token)
            } else {
                _scanStatusMessage.value = "Link Mac first to start duplex audio"
            }
        }
    }

    fun stopDuplexAudio() {
        app.audioStreamClient.stop()
    }

    fun reconnectSaved() {
        val savedHost = prefs.getString("host", null)
        val savedPort = prefs.getInt("port", BridgeMessage.DEFAULT_PORT)
        val savedToken = prefs.getString("token", null)
        val savedRemote = prefs.getString("remote_url", null)
        if (!savedToken.isNullOrBlank() && (!savedHost.isNullOrBlank() || !savedRemote.isNullOrBlank())) {
            app.bridgeClient.setPairingToken(savedToken)
            app.bridgeClient.setRemoteWssUrl(savedRemote)
            BridgeForegroundService.start(app, savedHost.orEmpty(), savedPort, savedToken, savedRemote)
        } else {
            _scanStatusMessage.value = "Scan Mac QR code first"
        }
    }

    fun connect(host: String, port: Int = BridgeMessage.DEFAULT_PORT) {
        val trimmed = host.trim()
        if (trimmed.isEmpty()) return
        if (trimmed.startsWith("galaxdeck://pair")) {
            handleScannedQrUri(trimmed)
            return
        }
        val savedToken = prefs.getString("token", null)
        val savedRemote = prefs.getString("remote_url", null)
        if (trimmed.startsWith("wss://") || trimmed.startsWith("https://")) {
            val wss = trimmed.replaceFirst("https://", "wss://")
            prefs.edit().putString("remote_url", wss).apply()
            BridgeForegroundService.start(app, prefs.getString("host", "").orEmpty(), port, savedToken, wss)
        } else {
            BridgeForegroundService.start(app, trimmed, port, savedToken, savedRemote)
        }
    }

    fun disconnect() {
        app.bridgeClient.disconnect()
        BridgeForegroundService.stop(app)
    }

    fun sendCommand(command: CommandType, argument: String? = null) {
        when (command) {
            CommandType.SET_AUDIO_MAC, CommandType.SET_AUDIO_PHONE, CommandType.SET_AUDIO_BOTH ->
                _activeAudioCommand.value = command
            CommandType.TOGGLE_PHONE_MIC ->
                _isPhoneMicActive.value = !_isPhoneMicActive.value
            CommandType.TOGGLE_VOICE_MEMO ->
                _isRecordingVoiceMemo.value = !_isRecordingVoiceMemo.value
            CommandType.TOGGLE_PRIVACY_SHIELD ->
                _isPrivacyShieldOn.value = !_isPrivacyShieldOn.value
            else -> Unit
        }
        app.bridgeClient.send(BridgeMessage.MacCommand(command, argument))
    }

    fun sendKeyboardText(text: String) {
        if (text.isEmpty()) return
        app.bridgeClient.send(BridgeMessage.KeyboardInput(text = text))
    }

    fun sendSpecialKey(key: BridgeMessage.KeyboardInput.SpecialKey) {
        app.bridgeClient.send(BridgeMessage.KeyboardInput(key = key))
    }

    fun setRequireBiometric(enabled: Boolean) {
        _requireBiometric.value = enabled
        prefs.edit().putBoolean("require_biometric", enabled).apply()
    }

    fun runMacro(macro: CustomMacro) {
        val cmd = when (macro.kind) {
            MacroKind.APP -> CommandType.LAUNCH_MAC_APP
            MacroKind.URL -> CommandType.OPEN_MAC_URL
            MacroKind.SCRIPT -> CommandType.RUN_MACRO_SCRIPT
        }
        sendCommand(cmd, macro.payload)
    }

    fun addMacro(name: String, kind: MacroKind, payload: String, requireBiometric: Boolean) {
        val trimmedName = name.trim()
        val trimmedPayload = payload.trim()
        if (trimmedName.isEmpty() || trimmedPayload.isEmpty()) return
        val updated = _customMacros.value + CustomMacro(
            name = trimmedName,
            kind = kind,
            payload = trimmedPayload,
            requireBiometric = requireBiometric
        )
        _customMacros.value = updated
        saveMacros(updated)
    }

    fun deleteMacro(id: String) {
        val updated = _customMacros.value.filterNot { it.id == id }
        _customMacros.value = updated
        saveMacros(updated)
    }

    fun moveMacro(id: String, delta: Int) {
        val list = _customMacros.value.toMutableList()
        val idx = list.indexOfFirst { it.id == id }
        val target = idx + delta
        if (idx < 0 || target !in list.indices) return
        val item = list.removeAt(idx)
        list.add(target, item)
        _customMacros.value = list
        saveMacros(list)
    }

    fun sendShareText(text: String) {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return
        val isUrl = trimmed.startsWith("http://") || trimmed.startsWith("https://")
        app.bridgeClient.send(
            BridgeMessage.SharePayload(
                kind = if (isUrl) BridgeMessage.SharePayload.Kind.URL else BridgeMessage.SharePayload.Kind.TEXT,
                content = trimmed
            )
        )
    }

    private var lastAutoPushedClip: String? = null

    fun autoSyncClipboardIfFocused() {
        if (app.bridgeClient.connectionState.value !is ConnectionState.Connected) return
        val clipboard = app.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val text = runCatching {
            clipboard.primaryClip?.getItemAt(0)?.coerceToText(app)?.toString()?.trim().orEmpty()
        }.getOrDefault("")
        if (text.isEmpty() || text == lastAutoPushedClip) return
        lastAutoPushedClip = text
        app.bridgeClient.send(
            BridgeMessage.SharePayload(
                kind = BridgeMessage.SharePayload.Kind.CLIPBOARD,
                content = text
            )
        )
    }

    fun pushPhoneClipboardToMac(): Boolean {
        val clipboard = app.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val text = clipboard.primaryClip?.getItemAt(0)?.coerceToText(app)?.toString()?.trim().orEmpty()
        if (text.isEmpty()) return false
        lastAutoPushedClip = text
        return app.bridgeClient.send(
            BridgeMessage.SharePayload(
                kind = BridgeMessage.SharePayload.Kind.CLIPBOARD,
                content = text
            )
        )
    }

    fun setTrackpadSensitivity(value: Float) {
        _trackpadSensitivity.value = value
    }

    fun sendPickedFiles(uris: List<Uri>) {
        if (uris.isEmpty()) return
        val host = prefs.getString("host", null)
        val token = prefs.getString("token", null)
        if (host.isNullOrBlank() || token.isNullOrBlank()) {
            _scanStatusMessage.value = "Scan Mac QR first"
            return
        }

        _isUploadingFiles.value = true
        viewModelScope.launch(Dispatchers.IO) {
            val sentNames = mutableListOf<String>()
            for (uri in uris) {
                val (displayName, totalBytes) = BinaryTransferClient.resolveFileMetadata(app, uri)
                _uploadingFileName.value = displayName
                _uploadProgress.value = 0f
                val result = BinaryTransferClient.sendFile(app, uri, host, token) { sent, total ->
                    if (total > 0) {
                        _uploadProgress.value = (sent.toFloat() / total.toFloat()).coerceIn(0f, 1f)
                    }
                }
                val sizeLabel = if (totalBytes > 0) {
                    String.format(Locale.US, "%.1f MB", totalBytes / (1024.0 * 1024.0))
                } else {
                    "—"
                }
                recordTransfer(
                    TransferHistoryEntry(
                        fileName = displayName,
                        sizeLabel = sizeLabel,
                        timestampLabel = nowTimeLabel(),
                        uriString = uri.toString(),
                        succeeded = result != null
                    )
                )
                if (result != null) {
                    sentNames.add(result)
                }
            }
            withContext(Dispatchers.Main) {
                _isUploadingFiles.value = false
                _uploadProgress.value = null
                _uploadingFileName.value = null
                if (sentNames.isNotEmpty()) {
                    _recentTransfers.value = (sentNames + _recentTransfers.value).take(8)
                    _scanStatusMessage.value = "Sent ${sentNames.size} file(s) → Mac Downloads"
                } else {
                    _scanStatusMessage.value = "File transfer failed"
                }
            }
        }
    }

    fun loadAvailableApks() {
        viewModelScope.launch(Dispatchers.IO) {
            val results = mutableListOf<DiscoveredApk>()

            // 1. Scan /sdcard/Download for .apk files
            val downloadsDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
            downloadsDir?.listFiles()
                ?.filter { it.isFile && it.name.endsWith(".apk", ignoreCase = true) }
                ?.forEach { file ->
                    results.add(
                        DiscoveredApk(
                            label = file.nameWithoutExtension,
                            exportName = file.name,
                            file = file,
                            sizeMb = String.format("%.1f MB", file.length() / (1024.0 * 1024.0)),
                            isDownloadedFile = true
                        )
                    )
                }

            // 2. Scan user-installed apps on S22 Plus (extract base.apk)
            val pm = app.packageManager
            val apps = pm.getInstalledApplications(0)
                .filter { (it.flags and ApplicationInfo.FLAG_SYSTEM) == 0 && it.packageName != app.packageName }
                .sortedBy { pm.getApplicationLabel(it).toString().lowercase() }

            for (info in apps) {
                val apkFile = File(info.sourceDir)
                if (apkFile.exists() && apkFile.canRead()) {
                    val label = pm.getApplicationLabel(info).toString()
                    val cleanName = label.replace(Regex("[^A-Za-z0-9._-]"), "_")
                    results.add(
                        DiscoveredApk(
                            label = label,
                            exportName = "$cleanName.apk",
                            file = apkFile,
                            sizeMb = String.format("%.1f MB", apkFile.length() / (1024.0 * 1024.0)),
                            isDownloadedFile = false
                        )
                    )
                }
            }

            _availableApks.value = results
        }
    }

    fun sendApkItem(item: DiscoveredApk) {
        val host = prefs.getString("host", null)
        val token = prefs.getString("token", null)
        if (host.isNullOrBlank() || token.isNullOrBlank()) {
            _scanStatusMessage.value = "Scan Mac QR first"
            return
        }

        _isUploadingFiles.value = true
        _uploadingFileName.value = item.exportName
        _uploadProgress.value = 0f

        viewModelScope.launch(Dispatchers.IO) {
            val sent = BinaryTransferClient.sendLocalFile(item.file, item.exportName, host, token) { s, t ->
                if (t > 0) {
                    _uploadProgress.value = (s.toFloat() / t.toFloat()).coerceIn(0f, 1f)
                }
            }
            recordTransfer(
                TransferHistoryEntry(
                    fileName = item.exportName,
                    sizeLabel = item.sizeMb,
                    timestampLabel = nowTimeLabel(),
                    filePath = item.file.absolutePath,
                    succeeded = sent != null
                )
            )
            withContext(Dispatchers.Main) {
                _isUploadingFiles.value = false
                _uploadProgress.value = null
                _uploadingFileName.value = null
                if (sent != null) {
                    _recentTransfers.value = (listOf(sent) + _recentTransfers.value).take(8)
                    _scanStatusMessage.value = "Sent $sent → Mac Downloads"
                } else {
                    _scanStatusMessage.value = "Failed to send ${item.exportName}"
                }
            }
        }
    }

    fun resendTransfer(entry: TransferHistoryEntry) {
        if (!entry.uriString.isNullOrBlank()) {
            sendPickedFiles(listOf(Uri.parse(entry.uriString)))
            return
        }
        val path = entry.filePath ?: return
        val file = File(path)
        if (!file.exists()) {
            _scanStatusMessage.value = "Original file no longer available"
            return
        }
        sendApkItem(
            DiscoveredApk(
                label = entry.fileName,
                exportName = entry.fileName,
                file = file,
                sizeMb = entry.sizeLabel,
                isDownloadedFile = true
            )
        )
    }

    fun sendTrackpad(
        action: BridgeMessage.TrackpadEvent.TrackpadAction,
        dx: Float = 0f,
        dy: Float = 0f,
        scrollY: Float = 0f,
        scrollX: Float = 0f
    ) {
        app.bridgeClient.send(
            BridgeMessage.TrackpadEvent(
                action = action,
                dx = dx,
                dy = dy,
                scrollY = scrollY,
                scrollX = scrollX
            )
        )
    }

    private fun recordTransfer(entry: TransferHistoryEntry) {
        val updated = (listOf(entry) + _transferHistory.value).take(20)
        _transferHistory.value = updated
        runCatching {
            prefs.edit().putString("transfer_history_v1", jsonCodec.encodeToString(updated)).apply()
        }
    }

    private fun loadSavedHistory(): List<TransferHistoryEntry> {
        val raw = prefs.getString("transfer_history_v1", null) ?: return emptyList()
        return runCatching { jsonCodec.decodeFromString<List<TransferHistoryEntry>>(raw) }.getOrDefault(emptyList())
    }

    private fun saveMacros(list: List<CustomMacro>) {
        runCatching {
            prefs.edit().putString("custom_macros_v1", jsonCodec.encodeToString(list)).apply()
        }
    }

    private fun loadSavedMacros(): List<CustomMacro> {
        val raw = prefs.getString("custom_macros_v1", null)
        if (!raw.isNullOrBlank()) {
            val decoded = runCatching { jsonCodec.decodeFromString<List<CustomMacro>>(raw) }.getOrNull()
            if (decoded != null) return decoded
        }
        return listOf(
            CustomMacro(name = "Terminal", kind = MacroKind.APP, payload = "Terminal", requireBiometric = false),
            CustomMacro(name = "Safari", kind = MacroKind.APP, payload = "Safari", requireBiometric = false),
            CustomMacro(name = "Clean RAM", kind = MacroKind.SCRIPT, payload = "purge || true", requireBiometric = true)
        )
    }

    fun openPhoneFolder(remotePath: String? = null) {
        val myFilesIntent = app.packageManager.getLaunchIntentForPackage("com.sec.android.app.myfiles")
        if (myFilesIntent != null) {
            myFilesIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            runCatching {
                app.startActivity(myFilesIntent)
                return
            }
        }
        val downloadsIntent = Intent(DownloadManager.ACTION_VIEW_DOWNLOADS).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        runCatching { app.startActivity(downloadsIntent) }
    }

    private fun loadSavedReceivedFromMac(): List<ReceivedFromMacEntry> {
        val raw = prefs.getString("received_from_mac_v1", null) ?: return emptyList()
        return runCatching { jsonCodec.decodeFromString<List<ReceivedFromMacEntry>>(raw) }.getOrDefault(emptyList())
    }

    private fun nowTimeLabel(): String =
        SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date())

    override fun onCleared() {
        app.bonjourDiscovery.stopDiscovery()
        super.onCleared()
    }
}
