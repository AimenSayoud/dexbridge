package com.aymen.dexbridge.android.ui

import android.Manifest
import android.content.Intent
import android.provider.Settings
import android.view.HapticFeedbackConstants
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.automirrored.filled.VolumeOff
import androidx.compose.material.icons.automirrored.filled.VolumeUp
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Android
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.AttachFile
import androidx.compose.material.icons.filled.BatteryChargingFull
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.CameraAlt
import androidx.compose.material.icons.filled.CenterFocusStrong
import androidx.compose.material.icons.filled.Code
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.Dashboard
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Fingerprint
import androidx.compose.material.icons.filled.FolderOpen
import androidx.compose.material.icons.filled.Fullscreen
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.Keyboard
import androidx.compose.material.icons.filled.Layers
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.OpenInNew
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.QrCodeScanner
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Terminal
import androidx.compose.material.icons.filled.TouchApp
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material.icons.filled.Wifi
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.NavigationRail
import androidx.compose.material3.NavigationRailItem
import androidx.compose.material3.NavigationRailItemDefaults
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.fragment.app.FragmentActivity
import kotlin.math.abs
import kotlin.math.hypot
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.aymen.dexbridge.android.audio.AudioPlaybackState
import com.aymen.dexbridge.android.audio.AudioStreamMode
import com.aymen.dexbridge.android.audio.UpSource
import com.aymen.dexbridge.android.ui.components.DexCard
import com.aymen.dexbridge.android.ui.components.DexSectionHeader
import com.aymen.dexbridge.android.ui.components.DexStatusPill
import com.aymen.dexbridge.android.ui.components.DexTile
import com.aymen.dexbridge.android.ui.theme.DexColors
import com.aymen.dexbridge.shared.domain.ConnectionState
import com.aymen.dexbridge.shared.domain.DiscoveredMacHost
import com.aymen.dexbridge.shared.protocol.BridgeMessage
import com.aymen.dexbridge.shared.protocol.BridgeMessage.KeyboardInput.SpecialKey
import com.aymen.dexbridge.shared.protocol.BridgeMessage.MacCommand.CommandType
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning

private enum class CompanionTab(val label: String, val icon: ImageVector) {
    CONNECT("Connect", Icons.Default.Wifi),
    DECK("Deck", Icons.Default.Dashboard),
    PAD("Pad", Icons.Default.TouchApp),
    SHARE("Share", Icons.Default.Share),
    SETTINGS("System", Icons.Default.Settings)
}

@Composable
fun DashboardScreen(viewModel: MainViewModel) {
    val state by viewModel.connectionState.collectAsStateWithLifecycle()
    val hosts by viewModel.discoveredHosts.collectAsStateWithLifecycle()
    val hasNotifAccess by viewModel.notificationAccessGranted.collectAsStateWithLifecycle()
    val pairedMacName by viewModel.pairedMacName.collectAsStateWithLifecycle()
    val scanStatus by viewModel.scanStatusMessage.collectAsStateWithLifecycle()
    val activeAudio by viewModel.activeAudioCommand.collectAsStateWithLifecycle()
    val isPhoneMicActive by viewModel.isPhoneMicActive.collectAsStateWithLifecycle()
    val isRecordingVoiceMemo by viewModel.isRecordingVoiceMemo.collectAsStateWithLifecycle()
    val nowPlaying by viewModel.nowPlaying.collectAsStateWithLifecycle()
    val isPrivacyShieldOn by viewModel.isPrivacyShieldOn.collectAsStateWithLifecycle()
    val telemetry by viewModel.telemetry.collectAsStateWithLifecycle()
    val isUploading by viewModel.isUploadingFiles.collectAsStateWithLifecycle()
    val uploadProgress by viewModel.uploadProgress.collectAsStateWithLifecycle()
    val uploadingFileName by viewModel.uploadingFileName.collectAsStateWithLifecycle()
    val availableApks by viewModel.availableApks.collectAsStateWithLifecycle()
    val transferHistory by viewModel.transferHistory.collectAsStateWithLifecycle()
    val receivedFromMac by viewModel.receivedFromMac.collectAsStateWithLifecycle()
    val trackpadSensitivity by viewModel.trackpadSensitivity.collectAsStateWithLifecycle()
    val macTelemetry by viewModel.macTelemetry.collectAsStateWithLifecycle()
    val customMacros by viewModel.customMacros.collectAsStateWithLifecycle()
    val requireBiometric by viewModel.requireBiometric.collectAsStateWithLifecycle()
    val recentNotifications by viewModel.recentNotifications.collectAsStateWithLifecycle()
    val audioPlaybackState by viewModel.audioPlaybackState.collectAsStateWithLifecycle()
    val audioMode by viewModel.audioMode.collectAsStateWithLifecycle()
    val hasMicPermission by viewModel.hasMicPermission.collectAsStateWithLifecycle()

    val micPermLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission()
    ) {
        viewModel.refreshPermissions()
    }

    var currentTab by remember { mutableStateOf(CompanionTab.CONNECT) }

    BoxWithConstraints(modifier = Modifier.fillMaxSize()) {
        val isWide = maxWidth >= 600.dp

        Scaffold(
            containerColor = DexColors.Canvas,
            bottomBar = {
                if (!isWide) {
                    NavigationBar(containerColor = DexColors.Surface, tonalElevation = 0.dp) {
                        CompanionTab.entries.forEach { tab ->
                            NavigationBarItem(
                                selected = currentTab == tab,
                                onClick = { currentTab = tab },
                                icon = { Icon(tab.icon, contentDescription = tab.label) },
                                label = { Text(tab.label, fontSize = 11.sp) },
                                colors = NavigationBarItemDefaults.colors(
                                    selectedIconColor = DexColors.Cyan,
                                    selectedTextColor = DexColors.Cyan,
                                    indicatorColor = DexColors.Cyan.copy(alpha = 0.16f),
                                    unselectedIconColor = DexColors.TextMuted,
                                    unselectedTextColor = DexColors.TextMuted
                                )
                            )
                        }
                    }
                }
            }
        ) { padding ->
            Row(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding)
            ) {
                if (isWide) {
                    NavigationRail(
                        containerColor = DexColors.Surface,
                        modifier = Modifier.fillMaxHeight()
                    ) {
                        Spacer(Modifier.height(12.dp))
                        CompanionTab.entries.forEach { tab ->
                            NavigationRailItem(
                                selected = currentTab == tab,
                                onClick = { currentTab = tab },
                                icon = { Icon(tab.icon, contentDescription = tab.label) },
                                label = { Text(tab.label, fontSize = 11.sp) },
                                colors = NavigationRailItemDefaults.colors(
                                    selectedIconColor = DexColors.Cyan,
                                    selectedTextColor = DexColors.Cyan,
                                    indicatorColor = DexColors.Cyan.copy(alpha = 0.16f),
                                    unselectedIconColor = DexColors.TextMuted,
                                    unselectedTextColor = DexColors.TextMuted
                                )
                            )
                        }
                    }
                }

                Column(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .padding(horizontal = 16.dp, vertical = 12.dp)
                        .verticalScroll(rememberScrollState()),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Column(
                        modifier = Modifier
                            .widthIn(max = 980.dp)
                            .fillMaxWidth(),
                        verticalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        HeaderBar(state = state, pairedMacName = pairedMacName, telemetry = telemetry)

                        when (currentTab) {
                            CompanionTab.CONNECT -> ConnectContent(
                                isWide = isWide,
                                state = state,
                                hosts = hosts,
                                pairedMacName = pairedMacName,
                                scanStatus = scanStatus,
                                macTelemetry = macTelemetry,
                                audioPlaybackState = audioPlaybackState,
                                audioMode = audioMode,
                                hasMicPermission = hasMicPermission,
                                onScanQr = { viewModel.handleScannedQrUri(it) },
                                onConnect = { host, port -> viewModel.connect(host, port) },
                                onReconnect = { viewModel.reconnectSaved() },
                                onDisconnect = { viewModel.disconnect() },
                                onOpenShareTab = { currentTab = CompanionTab.SHARE },
                                onOpenDeckTab = { currentTab = CompanionTab.DECK },
                                onOpenPadTab = { currentTab = CompanionTab.PAD },
                                onCommand = { viewModel.sendCommand(it) },
                                onPushClipboard = { viewModel.pushPhoneClipboardToMac() },
                                onOpenMyFiles = { viewModel.openPhoneFolder(null) },
                                onRequestDuplexAudio = { down, up -> viewModel.requestDuplexAudioMode(down, up) },
                                onStopDuplexAudio = { viewModel.stopDuplexAudio() },
                                onRequestMicPermission = { micPermLauncher.launch(Manifest.permission.RECORD_AUDIO) }
                            )
                            CompanionTab.DECK -> DeckContent(
                                isWide = isWide,
                                isConnected = state is ConnectionState.Connected,
                                activeAudio = activeAudio,
                                isPhoneMicActive = isPhoneMicActive,
                                isRecordingVoiceMemo = isRecordingVoiceMemo,
                                nowPlaying = nowPlaying,
                                isPrivacyShieldOn = isPrivacyShieldOn,
                                customMacros = customMacros,
                                requireBiometric = requireBiometric,
                                onCommand = { viewModel.sendCommand(it) },
                                onRunMacro = { viewModel.runMacro(it) },
                                onAddMacro = { n, k, p, bio -> viewModel.addMacro(n, k, p, bio) },
                                onDeleteMacro = { viewModel.deleteMacro(it) },
                                onMoveMacro = { id, d -> viewModel.moveMacro(id, d) }
                            )
                            CompanionTab.PAD -> TrackpadContent(
                                isConnected = state is ConnectionState.Connected,
                                sensitivity = trackpadSensitivity,
                                onSensitivityChange = { viewModel.setTrackpadSensitivity(it) },
                                onTrackpad = { action, dx, dy, sy, sx -> viewModel.sendTrackpad(action, dx, dy, sy, sx) },
                                onSendKeyboardText = { viewModel.sendKeyboardText(it) },
                                onSendSpecialKey = { viewModel.sendSpecialKey(it) }
                            )
                            CompanionTab.SHARE -> ShareContent(
                                isWide = isWide,
                                isConnected = state is ConnectionState.Connected,
                                isUploading = isUploading,
                                uploadProgress = uploadProgress,
                                uploadingFileName = uploadingFileName,
                                availableApks = availableApks,
                                transferHistory = transferHistory,
                                receivedFromMac = receivedFromMac,
                                statusMessage = scanStatus,
                                onLoadApks = { viewModel.loadAvailableApks() },
                                onSendApk = { viewModel.sendApkItem(it) },
                                onPickFiles = { viewModel.sendPickedFiles(it) },
                                onResend = { viewModel.resendTransfer(it) },
                                onOpenFolder = { viewModel.openPhoneFolder(it) },
                                onSendText = { viewModel.sendShareText(it) },
                                onPushClipboard = { viewModel.pushPhoneClipboardToMac() }
                            )
                            CompanionTab.SETTINGS -> SettingsContent(
                                hasNotifAccess = hasNotifAccess,
                                requireBiometric = requireBiometric,
                                onToggleBiometric = { viewModel.setRequireBiometric(it) },
                                macTelemetry = macTelemetry,
                                recentNotifications = recentNotifications
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun HeaderBar(
    state: ConnectionState,
    pairedMacName: String?,
    telemetry: BridgeMessage.Telemetry
) {
    val dotColor = when (state) {
        is ConnectionState.Connected -> if (state.isRemote) DexColors.Cyan else DexColors.Emerald
        is ConnectionState.Connecting, ConnectionState.Discovering -> DexColors.Amber
        is ConnectionState.Error -> DexColors.Coral
        ConnectionState.Disconnected -> DexColors.TextMuted
    }
    val pillText = when (state) {
        is ConnectionState.Connected -> if (state.isRemote) "ONLINE · CF" else (pairedMacName ?: "WI-FI LINK")
        is ConnectionState.Connecting -> if (state.isRemote) "TUNNEL..." else "CONNECTING"
        ConnectionState.Discovering -> "SCANNING"
        is ConnectionState.Error -> "RETRYING"
        ConnectionState.Disconnected -> "OFFLINE"
    }

    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Text(
            text = "GalaxDeck",
            style = MaterialTheme.typography.titleLarge,
            fontWeight = FontWeight.Bold,
            color = Color.White,
            maxLines = 1
        )
        Spacer(Modifier.width(8.dp))
        Row(
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            DexStatusPill(
                text = "${telemetry.batteryPercent}% · ${telemetry.temperatureCelsius.toInt()}°C",
                dotColor = if (telemetry.temperatureCelsius >= 42.0) DexColors.Coral else DexColors.Cyan
            )
            DexStatusPill(
                text = pillText,
                dotColor = dotColor,
                modifier = Modifier.widthIn(max = 135.dp)
            )
        }
    }
}

@Composable
private fun ConnectContent(
    isWide: Boolean,
    state: ConnectionState,
    hosts: List<DiscoveredMacHost>,
    pairedMacName: String?,
    scanStatus: String?,
    macTelemetry: BridgeMessage.MacTelemetry?,
    audioPlaybackState: AudioPlaybackState,
    audioMode: AudioStreamMode,
    hasMicPermission: Boolean,
    onScanQr: (String) -> Unit,
    onConnect: (String, Int) -> Unit,
    onReconnect: () -> Unit,
    onDisconnect: () -> Unit,
    onOpenShareTab: () -> Unit,
    onOpenDeckTab: () -> Unit,
    onOpenPadTab: () -> Unit,
    onCommand: (CommandType) -> Unit,
    onPushClipboard: () -> Boolean,
    onOpenMyFiles: () -> Unit,
    onRequestDuplexAudio: (Boolean, UpSource) -> Unit,
    onStopDuplexAudio: () -> Unit,
    onRequestMicPermission: () -> Unit
) {
    val context = LocalContext.current
    var manualIp by remember { mutableStateOf("") }
    var showManualIp by remember { mutableStateOf(false) }
    var quickNote by remember { mutableStateOf<String?>(null) }
    val isConnected = state is ConnectionState.Connected
    val linkSummary = when (state) {
        is ConnectionState.Connected -> if (state.isRemote) {
            "Online · Cloudflare (${state.host})"
        } else {
            "Wi-Fi Linked · Cloudflare on Standby"
        }
        is ConnectionState.Connecting -> if (state.isRemote) {
            "Connecting via Cloudflare..."
        } else {
            "Connecting on Wi-Fi..."
        }
        ConnectionState.Discovering -> "Searching nearby Macs..."
        is ConnectionState.Error -> "Retrying link (${state.message})"
        ConnectionState.Disconnected -> "Not linked yet"
    }
    val linkColor = when (state) {
        is ConnectionState.Connected -> if (state.isRemote) DexColors.Cyan else DexColors.Emerald
        is ConnectionState.Connecting, ConnectionState.Discovering -> DexColors.Amber
        is ConnectionState.Error -> DexColors.Coral
        ConnectionState.Disconnected -> DexColors.TextMuted
    }

    val qrCard: @Composable (Modifier) -> Unit = { mod ->
        DexCard(modifier = mod, highlighted = true) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    DexSectionHeader(if (isConnected) "Mac Linked" else "Pair & Connect")
                    Text(
                        text = linkSummary,
                        fontSize = 11.sp,
                        color = linkColor,
                        maxLines = 1
                    )
                }
                Spacer(Modifier.width(8.dp))
                if (state is ConnectionState.Connected || state is ConnectionState.Connecting) {
                    OutlinedButton(
                        onClick = onDisconnect,
                        modifier = Modifier.semantics { contentDescription = "Disconnect from Mac" },
                        shape = RoundedCornerShape(8.dp),
                        border = BorderStroke(1.dp, DexColors.Coral.copy(alpha = 0.6f))
                    ) {
                        Text("Disconnect", fontSize = 11.sp, color = DexColors.Coral)
                    }
                } else if (pairedMacName != null) {
                    OutlinedButton(
                        onClick = onReconnect,
                        modifier = Modifier.semantics { contentDescription = "Reconnect to paired Mac" },
                        shape = RoundedCornerShape(8.dp),
                        border = BorderStroke(1.dp, DexColors.Cyan.copy(alpha = 0.6f))
                    ) {
                        Icon(Icons.Default.Refresh, contentDescription = null, modifier = Modifier.size(14.dp), tint = DexColors.Cyan)
                        Spacer(Modifier.width(4.dp))
                        Text("Reconnect", fontSize = 11.sp, color = DexColors.Cyan)
                    }
                }
            }

            Spacer(Modifier.height(6.dp))

            Button(
                onClick = {
                    val options = GmsBarcodeScannerOptions.Builder()
                        .setBarcodeFormats(Barcode.FORMAT_QR_CODE)
                        .enableAutoZoom()
                        .build()
                    GmsBarcodeScanning.getClient(context, options)
                        .startScan()
                        .addOnSuccessListener { barcode ->
                            barcode.rawValue?.let(onScanQr)
                        }
                },
                modifier = Modifier
                    .fillMaxWidth()
                    .height(50.dp)
                    .semantics { contentDescription = "Scan Mac QR Code to pair" },
                shape = RoundedCornerShape(10.dp),
                colors = ButtonDefaults.buttonColors(
                    containerColor = DexColors.Sapphire,
                    contentColor = Color.White
                )
            ) {
                Icon(Icons.Default.QrCodeScanner, contentDescription = null)
                Spacer(Modifier.width(8.dp))
                Text(
                    if (pairedMacName != null) "Re-Scan QR ($pairedMacName)" else "Scan Mac QR Code",
                    fontWeight = FontWeight.SemiBold
                )
            }

            scanStatus?.let {
                Spacer(Modifier.height(6.dp))
                Text(it, fontSize = 12.sp, color = DexColors.Cyan)
            }
        }
    }

    val linkCard: @Composable (Modifier) -> Unit = { mod ->
        DexCard(modifier = mod) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                DexSectionHeader("Nearby Macs")
                TextButton(onClick = { showManualIp = !showManualIp }) {
                    Text(if (showManualIp) "Hide IP" else "Enter IP", fontSize = 11.sp, color = DexColors.Cyan)
                }
            }

            if (hosts.isEmpty()) {
                Text(
                    "Searching local Wi-Fi / Hotspot via Bonjour...",
                    fontSize = 12.sp,
                    color = DexColors.TextMuted
                )
            } else {
                hosts.forEach { mac ->
                    OutlinedButton(
                        onClick = { onConnect(mac.host, mac.port) },
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(bottom = 8.dp),
                        shape = RoundedCornerShape(10.dp),
                        border = BorderStroke(1.dp, DexColors.Border)
                    ) {
                        Icon(Icons.Default.Computer, contentDescription = null, tint = DexColors.Cyan)
                        Spacer(Modifier.width(8.dp))
                        Text("${mac.name} · ${mac.host}", color = Color.White)
                    }
                }
            }

            if (showManualIp) {
                Spacer(Modifier.height(6.dp))
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    OutlinedTextField(
                        value = manualIp,
                        onValueChange = { manualIp = it },
                        label = { Text("Mac IP / wss:// / Pair URI") },
                        singleLine = true,
                        modifier = Modifier.weight(1f)
                    )
                    Button(
                        onClick = { onConnect(manualIp, 47892) },
                        enabled = manualIp.isNotBlank()
                    ) { Text("Link") }
                }
            }
        }
    }

    if (isWide) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            qrCard(Modifier.weight(1f))
            linkCard(Modifier.weight(1f))
        }
    } else {
        qrCard(Modifier)
        linkCard(Modifier)
    }

    // Duplex Audio Card (TetherTone-compatible full-duplex over TCP :47896)
    DuplexAudioCard(
        audioPlaybackState = audioPlaybackState,
        audioMode = audioMode,
        hasMicPermission = hasMicPermission,
        isConnected = isConnected,
        onRequestDuplexAudio = onRequestDuplexAudio,
        onStopDuplexAudio = onStopDuplexAudio,
        onRequestMicPermission = onRequestMicPermission
    )

    DexCard {
        DexSectionHeader("Quick Actions")
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                DexTile("Send Files", Icons.Default.FolderOpen, isConnected, modifier = Modifier.weight(1f)) {
                    onOpenShareTab()
                }
                DexTile("My Files", Icons.Default.OpenInNew, true, modifier = Modifier.weight(1f)) {
                    onOpenMyFiles()
                }
                DexTile("Push Clip", Icons.Default.AttachFile, isConnected, modifier = Modifier.weight(1f)) {
                    quickNote = if (onPushClipboard()) "Clipboard sent to Mac" else "Clipboard is empty"
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                DexTile("Trackpad", Icons.Default.TouchApp, isConnected, modifier = Modifier.weight(1f)) {
                    onOpenPadTab()
                }
                DexTile("DeX Deck", Icons.Default.Dashboard, isConnected, modifier = Modifier.weight(1f)) {
                    onOpenDeckTab()
                }
                DexTile("Snap DeX", Icons.Default.CameraAlt, isConnected, modifier = Modifier.weight(1f)) {
                    onCommand(CommandType.SNAP_DEX)
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                DexTile("Focus DeX", Icons.Default.Computer, isConnected, modifier = Modifier.weight(1f)) {
                    onCommand(CommandType.FOCUS_DEX)
                }
                DexTile("Play/Pause", Icons.Default.PlayArrow, isConnected, modifier = Modifier.weight(1f)) {
                    onCommand(CommandType.MEDIA_PLAY_PAUSE)
                }
                DexTile("Lock Mac", Icons.Default.Lock, isConnected, modifier = Modifier.weight(1f)) {
                    onCommand(CommandType.LOCK_MAC)
                }
            }
            quickNote?.let {
                Text(it, fontSize = 11.sp, color = DexColors.Cyan)
            }
        }
    }

    if (macTelemetry != null) {
        MacTelemetryCard(macTelemetry)
    }
}

@Composable
private fun DuplexAudioCard(
    audioPlaybackState: AudioPlaybackState,
    audioMode: AudioStreamMode,
    hasMicPermission: Boolean,
    isConnected: Boolean,
    onRequestDuplexAudio: (Boolean, UpSource) -> Unit,
    onStopDuplexAudio: () -> Unit,
    onRequestMicPermission: () -> Unit
) {
    val (pillText, pillColor) = when (audioPlaybackState) {
        is AudioPlaybackState.Playing -> {
            val via = if (audioPlaybackState.isUSB) "USB" else "Wi-Fi"
            "$via · ${audioPlaybackState.bufferMs}ms" to DexColors.Emerald
        }
        is AudioPlaybackState.Connecting -> "Linking..." to DexColors.Amber
        is AudioPlaybackState.Error -> "Error" to DexColors.Coral
        AudioPlaybackState.Idle -> "Standby" to DexColors.TextMuted
    }
    val isActive = audioPlaybackState is AudioPlaybackState.Playing || audioPlaybackState is AudioPlaybackState.Connecting
    val macToPhoneOn = isActive && audioMode.down
    val micToMacOn = isActive && audioMode.up == UpSource.MIC
    val bothOn = macToPhoneOn && micToMacOn

    DexCard {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            DexSectionHeader("Duplex Audio")
            DexStatusPill(text = pillText, dotColor = pillColor)
        }
        Spacer(Modifier.height(6.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            DexTile(
                label = "Mac → Phone",
                icon = Icons.AutoMirrored.Filled.VolumeUp,
                enabled = isConnected || isActive,
                active = macToPhoneOn && !micToMacOn,
                modifier = Modifier.weight(1f)
            ) {
                if (macToPhoneOn && !micToMacOn) onStopDuplexAudio()
                else onRequestDuplexAudio(true, UpSource.OFF)
            }
            DexTile(
                label = "Phone Mic",
                icon = Icons.Default.Mic,
                enabled = isConnected || isActive,
                active = micToMacOn && !macToPhoneOn,
                modifier = Modifier.weight(1f)
            ) {
                if (!hasMicPermission) {
                    onRequestMicPermission()
                } else if (micToMacOn && !macToPhoneOn) {
                    onStopDuplexAudio()
                } else {
                    onRequestDuplexAudio(false, UpSource.MIC)
                }
            }
            DexTile(
                label = "Both Ways",
                icon = Icons.Default.Bolt,
                enabled = isConnected || isActive,
                active = bothOn,
                modifier = Modifier.weight(1f)
            ) {
                if (!hasMicPermission) {
                    onRequestMicPermission()
                } else if (bothOn) {
                    onStopDuplexAudio()
                } else {
                    onRequestDuplexAudio(true, UpSource.MIC)
                }
            }
        }
        if (!hasMicPermission) {
            Spacer(Modifier.height(6.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Text(
                    text = "Grant Mic permission for Phone → Mac audio.",
                    fontSize = 11.sp,
                    color = DexColors.Amber,
                    modifier = Modifier.weight(1f)
                )
                TextButton(onClick = onRequestMicPermission) {
                    Text("Allow Mic", fontSize = 11.sp, color = DexColors.Cyan)
                }
            }
        } else if (audioPlaybackState is AudioPlaybackState.Error) {
            Spacer(Modifier.height(6.dp))
            Text(audioPlaybackState.message, fontSize = 11.sp, color = DexColors.Coral)
        }
    }
}

@Composable
private fun MacTelemetryCard(mac: BridgeMessage.MacTelemetry) {
    DexCard {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            DexSectionHeader("Mac Health")
            DexStatusPill(
                text = mac.activeDisplay,
                dotColor = DexColors.Cyan,
                modifier = Modifier.widthIn(max = 180.dp)
            )
        }
        Spacer(Modifier.height(6.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(modifier = Modifier.weight(1f)) {
                Text("CPU ${mac.cpuPercent}%", fontSize = 11.sp, color = Color.White, fontWeight = FontWeight.Medium)
                Spacer(Modifier.height(4.dp))
                LinearProgressIndicator(
                    progress = { (mac.cpuPercent / 100f).coerceIn(0f, 1f) },
                    modifier = Modifier.fillMaxWidth().height(6.dp),
                    color = if (mac.cpuPercent > 80) DexColors.Coral else DexColors.Cyan,
                    trackColor = DexColors.SurfaceElevated
                )
            }
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    "RAM ${mac.ramPercent}% (${mac.ramUsedGb}/${mac.ramTotalGb}G)",
                    fontSize = 11.sp,
                    color = Color.White,
                    fontWeight = FontWeight.Medium,
                    maxLines = 1
                )
                Spacer(Modifier.height(4.dp))
                LinearProgressIndicator(
                    progress = { (mac.ramPercent / 100f).coerceIn(0f, 1f) },
                    modifier = Modifier.fillMaxWidth().height(6.dp),
                    color = if (mac.ramPercent > 85) DexColors.Amber else DexColors.Sapphire,
                    trackColor = DexColors.SurfaceElevated
                )
            }
        }
        Spacer(Modifier.height(8.dp))
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Icon(
                Icons.Default.BatteryChargingFull,
                contentDescription = null,
                tint = if (mac.isCharging) DexColors.Emerald else DexColors.Cyan,
                modifier = Modifier.size(16.dp)
            )
            Text(
                text = "Mac Battery ${mac.batteryPercent}%${if (mac.isCharging) " · Charging" else ""}",
                fontSize = 11.sp,
                color = DexColors.TextMuted
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DeckContent(
    isWide: Boolean,
    isConnected: Boolean,
    activeAudio: CommandType,
    isPhoneMicActive: Boolean,
    isRecordingVoiceMemo: Boolean,
    nowPlaying: BridgeMessage.NowPlaying?,
    isPrivacyShieldOn: Boolean,
    customMacros: List<CustomMacro>,
    requireBiometric: Boolean,
    onCommand: (CommandType) -> Unit,
    onRunMacro: (CustomMacro) -> Unit,
    onAddMacro: (String, MacroKind, String, Boolean) -> Unit,
    onDeleteMacro: (String) -> Unit,
    onMoveMacro: (String, Int) -> Unit
) {
    val context = LocalContext.current
    val activity = context as? FragmentActivity
    var showMacroSheet by remember { mutableStateOf(false) }
    var editMacros by remember { mutableStateOf(false) }
    var macroName by remember { mutableStateOf("") }
    var macroPayload by remember { mutableStateOf("") }
    var macroKind by remember { mutableStateOf(MacroKind.APP) }
    var macroBiometric by remember { mutableStateOf(false) }

    if (showMacroSheet) {
        ModalBottomSheet(
            onDismissRequest = { showMacroSheet = false },
            containerColor = DexColors.Surface
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                DexSectionHeader("New Mac Macro")
                OutlinedTextField(
                    value = macroName,
                    onValueChange = { macroName = it },
                    label = { Text("Button Name (e.g. VS Code)") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    MacroKind.entries.forEach { kind ->
                        FilterChip(
                            selected = macroKind == kind,
                            onClick = { macroKind = kind },
                            label = { Text(kind.name) }
                        )
                    }
                }
                OutlinedTextField(
                    value = macroPayload,
                    onValueChange = { macroPayload = it },
                    label = {
                        Text(
                            when (macroKind) {
                                MacroKind.APP -> "App Name (e.g. Visual Studio Code)"
                                MacroKind.URL -> "URL (e.g. https://github.com)"
                                MacroKind.SCRIPT -> "zsh Command (e.g. open -a Terminal)"
                            }
                        )
                    },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Text("Require Fingerprint", color = Color.White, fontSize = 13.sp)
                    Switch(checked = macroBiometric, onCheckedChange = { macroBiometric = it })
                }
                Button(
                    onClick = {
                        onAddMacro(macroName, macroKind, macroPayload, macroBiometric)
                        macroName = ""
                        macroPayload = ""
                        macroBiometric = false
                        showMacroSheet = false
                    },
                    enabled = macroName.isNotBlank() && macroPayload.isNotBlank(),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Text("Save Macro")
                }
                Spacer(Modifier.height(12.dp))
            }
        }
    }

    val controlsCard: @Composable (Modifier) -> Unit = { mod ->
        DexCard(modifier = mod) {
            DexSectionHeader("DeX Controls")
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    DexTile("Snap", Icons.Default.CameraAlt, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.SNAP_DEX)
                    }
                    DexTile("Shield", Icons.Default.VisibilityOff, isConnected, active = isPrivacyShieldOn, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.TOGGLE_PRIVACY_SHIELD)
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    DexTile("Focus", Icons.Default.Computer, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.FOCUS_DEX)
                    }
                    DexTile("Play/Pause", Icons.Default.PlayArrow, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.MEDIA_PLAY_PAUSE)
                    }
                    DexTile("Lock Mac", Icons.Default.Lock, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.LOCK_MAC)
                    }
                }
                if (nowPlaying != null && nowPlaying.isPlaying) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        modifier = Modifier.padding(top = 2.dp)
                    ) {
                        Icon(Icons.Default.MusicNote, contentDescription = null, tint = DexColors.Cyan)
                        Text(
                            text = "${nowPlaying.title} · ${nowPlaying.artist}",
                            fontSize = 12.sp,
                            color = Color.White,
                            maxLines = 1
                        )
                    }
                }
            }
        }
    }

    val audioCard: @Composable (Modifier) -> Unit = { mod ->
        DexCard(modifier = mod) {
            DexSectionHeader("Audio & Mic")
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    DexTile("Mac", Icons.AutoMirrored.Filled.VolumeUp, isConnected, active = activeAudio == CommandType.SET_AUDIO_MAC, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.SET_AUDIO_MAC)
                    }
                    DexTile("Phone", Icons.AutoMirrored.Filled.VolumeOff, isConnected, active = activeAudio == CommandType.SET_AUDIO_PHONE, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.SET_AUDIO_PHONE)
                    }
                    DexTile("Both", Icons.Default.Bolt, isConnected, active = activeAudio == CommandType.SET_AUDIO_BOTH, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.SET_AUDIO_BOTH)
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    DexTile("Live Mic", Icons.Default.Mic, isConnected, active = isPhoneMicActive, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.TOGGLE_PHONE_MIC)
                    }
                    DexTile(
                        if (isRecordingVoiceMemo) "Stop Memo" else "Voice Memo",
                        Icons.Default.GraphicEq,
                        isConnected,
                        active = isRecordingVoiceMemo,
                        modifier = Modifier.weight(1f)
                    ) {
                        onCommand(CommandType.TOGGLE_VOICE_MEMO)
                    }
                }
            }
        }
    }

    val windowCard: @Composable (Modifier) -> Unit = { mod ->
        DexCard(modifier = mod) {
            DexSectionHeader("Windows & Spaces")
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    DexTile("Left ½", Icons.Default.Computer, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.WINDOW_SNAP_LEFT)
                    }
                    DexTile("Right ½", Icons.Default.Computer, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.WINDOW_SNAP_RIGHT)
                    }
                    DexTile("Full", Icons.Default.Fullscreen, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.WINDOW_MAXIMIZE)
                    }
                    DexTile("Center", Icons.Default.CenterFocusStrong, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.WINDOW_CENTER)
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    DexTile("Space ◀", Icons.Default.Layers, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.SPACE_LEFT)
                    }
                    DexTile("Mission", Icons.Default.Dashboard, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.MISSION_CONTROL)
                    }
                    DexTile("Space ▶", Icons.Default.Layers, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.SPACE_RIGHT)
                    }
                    DexTile("Lock Mac", Icons.Default.Lock, isConnected, modifier = Modifier.weight(1f)) {
                        if (requireBiometric && activity != null) {
                            authenticateWithBiometric(
                                activity = activity,
                                title = "Lock MacBook",
                                subtitle = "Confirm with S22 Plus fingerprint",
                                onSuccess = { onCommand(CommandType.LOCK_MAC) }
                            )
                        } else {
                            onCommand(CommandType.LOCK_MAC)
                        }
                    }
                }
                DexSectionHeader("Android 16 Windows")
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    DexTile("DeX Left", Icons.Default.Computer, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.ANDROID_SNAP_LEFT)
                    }
                    DexTile("DeX Right", Icons.Default.Computer, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.ANDROID_SNAP_RIGHT)
                    }
                    DexTile("DeX Full", Icons.Default.Fullscreen, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.ANDROID_SNAP_FULL)
                    }
                    DexTile("Pull App", Icons.Default.OpenInNew, isConnected, modifier = Modifier.weight(1f)) {
                        onCommand(CommandType.ANDROID_PULL_PHONE_APP)
                    }
                }
            }
        }
    }

    val macroCard: @Composable (Modifier) -> Unit = { mod ->
        DexCard(modifier = mod) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                DexSectionHeader("Macro Deck")
                Row {
                    IconButton(onClick = { editMacros = !editMacros }) {
                        Icon(
                            Icons.Default.Edit,
                            contentDescription = "Edit Macros",
                            tint = if (editMacros) DexColors.Cyan else DexColors.TextMuted
                        )
                    }
                    IconButton(onClick = { showMacroSheet = true }) {
                        Icon(Icons.Default.Add, contentDescription = "Add Macro", tint = DexColors.Cyan)
                    }
                }
            }
            if (editMacros) {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    customMacros.forEach { macro ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(DexColors.SurfaceElevated, RoundedCornerShape(10.dp))
                                .padding(horizontal = 10.dp, vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                "${macro.name} (${macro.kind.name})",
                                color = Color.White,
                                fontSize = 12.sp,
                                modifier = Modifier.weight(1f),
                                maxLines = 1
                            )
                            IconButton(onClick = { onMoveMacro(macro.id, -1) }) {
                                Icon(Icons.Default.ArrowUpward, contentDescription = "Up", tint = DexColors.Cyan, modifier = Modifier.size(18.dp))
                            }
                            IconButton(onClick = { onMoveMacro(macro.id, 1) }) {
                                Icon(Icons.Default.ArrowDownward, contentDescription = "Down", tint = DexColors.Cyan, modifier = Modifier.size(18.dp))
                            }
                            IconButton(onClick = { onDeleteMacro(macro.id) }) {
                                Icon(Icons.Default.Delete, contentDescription = "Delete", tint = DexColors.Coral, modifier = Modifier.size(18.dp))
                            }
                        }
                    }
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    customMacros.chunked(2).forEach { rowItems ->
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            rowItems.forEach { macro ->
                                val icon = when (macro.kind) {
                                    MacroKind.APP -> if (macro.requireBiometric) Icons.Default.Fingerprint else Icons.Default.Terminal
                                    MacroKind.URL -> Icons.Default.OpenInNew
                                    MacroKind.SCRIPT -> if (macro.requireBiometric) Icons.Default.Fingerprint else Icons.Default.Code
                                }
                                DexTile(
                                    label = macro.name,
                                    icon = icon,
                                    enabled = isConnected,
                                    modifier = Modifier.weight(1f)
                                ) {
                                    if ((macro.requireBiometric || (requireBiometric && macro.kind == MacroKind.SCRIPT)) && activity != null) {
                                        authenticateWithBiometric(
                                            activity = activity,
                                            title = "Run ${macro.name}",
                                            subtitle = "Fingerprint required for Mac macro",
                                            onSuccess = { onRunMacro(macro) }
                                        )
                                    } else {
                                        onRunMacro(macro)
                                    }
                                }
                            }
                            if (rowItems.size == 1) {
                                Spacer(Modifier.weight(1f))
                            }
                        }
                    }
                }
            }
        }
    }

    if (isWide) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                controlsCard(Modifier.weight(1f))
                audioCard(Modifier.weight(1f))
            }
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                windowCard(Modifier.weight(1f))
                macroCard(Modifier.weight(1f))
            }
        }
    } else {
        controlsCard(Modifier)
        audioCard(Modifier)
        windowCard(Modifier)
        macroCard(Modifier)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ShareContent(
    isWide: Boolean,
    isConnected: Boolean,
    isUploading: Boolean,
    uploadProgress: Float?,
    uploadingFileName: String?,
    availableApks: List<DiscoveredApk>,
    transferHistory: List<TransferHistoryEntry>,
    receivedFromMac: List<ReceivedFromMacEntry>,
    statusMessage: String?,
    onLoadApks: () -> Unit,
    onSendApk: (DiscoveredApk) -> Unit,
    onPickFiles: (List<android.net.Uri>) -> Unit,
    onResend: (TransferHistoryEntry) -> Unit,
    onOpenFolder: (String?) -> Unit,
    onSendText: (String) -> Unit,
    onPushClipboard: () -> Boolean
) {
    var beamText by remember { mutableStateOf("") }
    var clipFeedback by remember { mutableStateOf<String?>(null) }
    var showApkSheet by remember { mutableStateOf(false) }
    var apkQuery by remember { mutableStateOf("") }

    val galleryPicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickMultipleVisualMedia()
    ) { uris ->
        if (uris.isNotEmpty()) {
            onPickFiles(uris)
        }
    }

    val filePicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenMultipleDocuments()
    ) { uris ->
        if (uris.isNotEmpty()) {
            onPickFiles(uris)
        }
    }

    val samsungMyFilesPicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.StartActivityForResult()
    ) { result ->
        if (result.resultCode != android.app.Activity.RESULT_OK) return@rememberLauncherForActivityResult
        val data = result.data ?: return@rememberLauncherForActivityResult
        val uris = mutableListOf<android.net.Uri>()
        val clip = data.clipData
        if (clip != null) {
            for (i in 0 until clip.itemCount) {
                clip.getItemAt(i)?.uri?.let(uris::add)
            }
        } else {
            data.data?.let(uris::add)
        }
        if (uris.isNotEmpty()) {
            onPickFiles(uris)
        }
    }

    if (showApkSheet) {
        ModalBottomSheet(
            onDismissRequest = { showApkSheet = false },
            containerColor = DexColors.Surface
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                DexSectionHeader("Send APK to Mac")
                OutlinedTextField(
                    value = apkQuery,
                    onValueChange = { apkQuery = it },
                    label = { Text("Search apps or APKs") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                val filtered = availableApks.filter {
                    apkQuery.isBlank() || it.label.contains(apkQuery, ignoreCase = true)
                }
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(320.dp)
                        .verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    filtered.forEach { apk ->
                        OutlinedButton(
                            onClick = {
                                showApkSheet = false
                                onSendApk(apk)
                            },
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(10.dp),
                            border = BorderStroke(1.dp, DexColors.Border)
                        ) {
                            Icon(
                                if (apk.isDownloadedFile) Icons.Default.AttachFile else Icons.Default.Android,
                                contentDescription = null,
                                tint = DexColors.Cyan
                            )
                            Spacer(Modifier.width(8.dp))
                            Text(
                                "${apk.label} (${apk.sizeMb})",
                                color = Color.White,
                                maxLines = 1,
                                modifier = Modifier.weight(1f)
                            )
                        }
                    }
                }
                Spacer(Modifier.height(12.dp))
            }
        }
    }

    val filesCard: @Composable (Modifier) -> Unit = { mod ->
        DexCard(modifier = mod, highlighted = isUploading) {
            DexSectionHeader("Samsung Media & Files")
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                DexTile(
                    label = "Gallery",
                    icon = Icons.Default.PhotoLibrary,
                    enabled = isConnected && !isUploading,
                    modifier = Modifier.weight(1f)
                ) {
                    galleryPicker.launch(
                        PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageAndVideo)
                    )
                }
                DexTile(
                    label = "My Files",
                    icon = Icons.Default.FolderOpen,
                    enabled = isConnected && !isUploading,
                    modifier = Modifier.weight(1f)
                ) {
                    val myFilesIntent = Intent(Intent.ACTION_GET_CONTENT).apply {
                        type = "*/*"
                        addCategory(Intent.CATEGORY_OPENABLE)
                        putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                        setPackage("com.sec.android.app.myfiles")
                    }
                    runCatching {
                        samsungMyFilesPicker.launch(myFilesIntent)
                    }.onFailure {
                        filePicker.launch(arrayOf("*/*"))
                    }
                }
                DexTile(
                    label = "APKs",
                    icon = Icons.Default.Android,
                    enabled = isConnected && !isUploading,
                    modifier = Modifier.weight(1f)
                ) {
                    onLoadApks()
                    showApkSheet = true
                }
            }

            if (isUploading) {
                Spacer(Modifier.height(10.dp))
                uploadingFileName?.let {
                    Text("Sending $it...", fontSize = 11.sp, color = DexColors.Cyan, maxLines = 1)
                    Spacer(Modifier.height(4.dp))
                }
                if (uploadProgress != null) {
                    LinearProgressIndicator(
                        progress = { uploadProgress },
                        modifier = Modifier.fillMaxWidth(),
                        color = DexColors.Cyan
                    )
                } else {
                    LinearProgressIndicator(
                        modifier = Modifier.fillMaxWidth(),
                        color = DexColors.Cyan
                    )
                }
            }
            statusMessage?.let {
                Spacer(Modifier.height(6.dp))
                Text(it, fontSize = 12.sp, color = DexColors.Cyan)
            }
            if (receivedFromMac.isNotEmpty()) {
                Spacer(Modifier.height(10.dp))
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    DexSectionHeader("Received from Mac")
                    OutlinedButton(
                        onClick = { onOpenFolder(null) },
                        shape = RoundedCornerShape(8.dp),
                        border = BorderStroke(1.dp, DexColors.Border)
                    ) {
                        Icon(Icons.Default.FolderOpen, contentDescription = null, tint = DexColors.Cyan, modifier = Modifier.size(14.dp))
                        Spacer(Modifier.width(4.dp))
                        Text("My Files", fontSize = 11.sp, color = Color.White)
                    }
                }
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    receivedFromMac.take(5).forEach { item ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(DexColors.SurfaceElevated, RoundedCornerShape(10.dp))
                                .padding(horizontal = 10.dp, vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(
                                if (item.isDirectory) Icons.Default.FolderOpen else Icons.Default.AttachFile,
                                contentDescription = null,
                                tint = DexColors.Cyan,
                                modifier = Modifier.size(16.dp)
                            )
                            Spacer(Modifier.width(8.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(item.name, fontSize = 12.sp, color = Color.White, maxLines = 1)
                                Text(
                                    "${item.remotePath} · ${item.timestampLabel}",
                                    fontSize = 10.sp,
                                    color = DexColors.TextMuted,
                                    maxLines = 1
                                )
                            }
                            IconButton(onClick = { onOpenFolder(item.remotePath) }) {
                                Icon(
                                    Icons.Default.FolderOpen,
                                    contentDescription = "Open Folder",
                                    tint = DexColors.Cyan,
                                    modifier = Modifier.size(18.dp)
                                )
                            }
                        }
                    }
                }
            }
            if (transferHistory.isNotEmpty()) {
                Spacer(Modifier.height(10.dp))
                DexSectionHeader("Transfer History")
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    transferHistory.take(6).forEach { entry ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(DexColors.SurfaceElevated, RoundedCornerShape(10.dp))
                                .padding(horizontal = 10.dp, vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(
                                Icons.Default.AttachFile,
                                contentDescription = null,
                                tint = if (entry.succeeded) DexColors.Emerald else DexColors.Coral,
                                modifier = Modifier.size(16.dp)
                            )
                            Spacer(Modifier.width(8.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(entry.fileName, fontSize = 12.sp, color = Color.White, maxLines = 1)
                                Text(
                                    "${entry.sizeLabel} · ${entry.timestampLabel}",
                                    fontSize = 10.sp,
                                    color = DexColors.TextMuted
                                )
                            }
                            if (!entry.uriString.isNullOrBlank() || !entry.filePath.isNullOrBlank()) {
                                IconButton(
                                    onClick = { onResend(entry) },
                                    enabled = isConnected && !isUploading
                                ) {
                                    Icon(
                                        Icons.Default.Refresh,
                                        contentDescription = "Resend",
                                        tint = DexColors.Cyan,
                                        modifier = Modifier.size(18.dp)
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    val beamCard: @Composable (Modifier) -> Unit = { mod ->
        DexCard(modifier = mod) {
            DexSectionHeader("Beam & Clipboard")
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                OutlinedTextField(
                    value = beamText,
                    onValueChange = { beamText = it },
                    label = { Text("URL / Text") },
                    singleLine = true,
                    modifier = Modifier.weight(1f)
                )
                Button(
                    onClick = {
                        onSendText(beamText)
                        beamText = ""
                    },
                    enabled = isConnected && beamText.isNotBlank()
                ) {
                    Icon(Icons.AutoMirrored.Filled.Send, contentDescription = "Send")
                }
            }
            Spacer(Modifier.height(10.dp))
            DexTile(
                label = clipFeedback ?: "Push Clipboard → Mac",
                icon = Icons.Default.Share,
                enabled = isConnected,
                modifier = Modifier.fillMaxWidth()
            ) {
                val ok = onPushClipboard()
                clipFeedback = if (ok) "Sent Clipboard" else "Clipboard Empty"
            }
        }
    }

    if (isWide) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            filesCard(Modifier.weight(1f))
            beamCard(Modifier.weight(1f))
        }
    } else {
        filesCard(Modifier)
        beamCard(Modifier)
    }
}

@Composable
private fun TrackpadContent(
    isConnected: Boolean,
    sensitivity: Float,
    onSensitivityChange: (Float) -> Unit,
    onTrackpad: (BridgeMessage.TrackpadEvent.TrackpadAction, Float, Float, Float, Float) -> Unit,
    onSendKeyboardText: (String) -> Unit,
    onSendSpecialKey: (SpecialKey) -> Unit
) {
    val view = LocalView.current
    var scrollAccum by remember { mutableFloatStateOf(0f) }
    var isDragLocked by remember { mutableStateOf(false) }
    var naturalScroll by remember { mutableStateOf(true) }
    var showKeyboard by remember { mutableStateOf(false) }
    var typedBuffer by remember { mutableStateOf("") }
    val focusRequester = remember { FocusRequester() }
    var lastTapTimeMs by remember { mutableStateOf(0L) }

    LaunchedEffect(showKeyboard) {
        if (showKeyboard) {
            focusRequester.requestFocus()
        }
    }

    DexCard(highlighted = isConnected) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            DexSectionHeader("Mac Trackpad")
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Text(
                    text = String.format("%.1fx", sensitivity),
                    fontSize = 11.sp,
                    color = DexColors.Cyan
                )
                IconButton(
                    onClick = { showKeyboard = !showKeyboard },
                    enabled = isConnected
                ) {
                    Icon(
                        Icons.Default.Keyboard,
                        contentDescription = "Remote Keyboard & Voice",
                        tint = if (showKeyboard) DexColors.Cyan else DexColors.TextMuted
                    )
                }
            }
        }

        if (showKeyboard) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(bottom = 10.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    OutlinedTextField(
                        value = typedBuffer,
                        onValueChange = { next ->
                            if (next.length > typedBuffer.length && next.startsWith(typedBuffer)) {
                                val delta = next.substring(typedBuffer.length)
                                onSendKeyboardText(delta)
                            } else if (next.length < typedBuffer.length && typedBuffer.startsWith(next)) {
                                val count = typedBuffer.length - next.length
                                repeat(count) { onSendSpecialKey(SpecialKey.BACKSPACE) }
                            } else if (next.isNotEmpty()) {
                                onSendKeyboardText(next)
                            }
                            typedBuffer = next
                        },
                        label = { Text("Type or tap Mic for Voice") },
                        singleLine = true,
                        modifier = Modifier
                            .weight(1f)
                            .focusRequester(focusRequester)
                    )
                    Button(
                        onClick = {
                            onSendSpecialKey(SpecialKey.ENTER)
                            typedBuffer = ""
                        },
                        enabled = isConnected
                    ) {
                        Icon(Icons.AutoMirrored.Filled.Send, contentDescription = "Enter")
                    }
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    listOf(
                        "⏎ Enter" to SpecialKey.ENTER,
                        "⌫" to SpecialKey.BACKSPACE,
                        "⇥ Tab" to SpecialKey.TAB,
                        "Esc" to SpecialKey.ESCAPE,
                        "⌘C" to SpecialKey.CMD_C,
                        "⌘V" to SpecialKey.CMD_V,
                        "⌘Z" to SpecialKey.CMD_Z,
                        "⌘Space" to SpecialKey.SPOTLIGHT,
                        "◀" to SpecialKey.LEFT,
                        "▲" to SpecialKey.UP,
                        "▼" to SpecialKey.DOWN,
                        "▶" to SpecialKey.RIGHT
                    ).forEach { (label, key) ->
                        OutlinedButton(
                            onClick = {
                                view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
                                onSendSpecialKey(key)
                            },
                            enabled = isConnected,
                            shape = RoundedCornerShape(8.dp),
                            border = BorderStroke(1.dp, DexColors.Border)
                        ) {
                            Text(label, fontSize = 11.sp, color = Color.White)
                        }
                    }
                }
            }
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(340.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .background(DexColors.SurfaceElevated, RoundedCornerShape(12.dp))
                    .pointerInput(isConnected, sensitivity, isDragLocked, naturalScroll) {
                        if (!isConnected) return@pointerInput
                        awaitEachGesture {
                            val firstDown = awaitFirstDown(requireUnconsumed = false)
                            val downTime = System.currentTimeMillis()
                            var maxPointers = 1
                            var totalMovement = 0f
                            var longPressTriggered = false
                            var pendingDx = 0f
                            var pendingDy = 0f
                            var pendingScrollX = 0f
                            var pendingScrollY = 0f
                            var lastEmitMs = 0L

                            fun flushMoveOrScroll(force: Boolean) {
                                val now = System.currentTimeMillis()
                                if (!force && now - lastEmitMs < 16L) return
                                if (abs(pendingDx) > 0.05f || abs(pendingDy) > 0.05f) {
                                    val action = if (isDragLocked) {
                                        BridgeMessage.TrackpadEvent.TrackpadAction.DRAG
                                    } else {
                                        BridgeMessage.TrackpadEvent.TrackpadAction.MOVE
                                    }
                                    onTrackpad(action, pendingDx, pendingDy, 0f, 0f)
                                    pendingDx = 0f
                                    pendingDy = 0f
                                    lastEmitMs = now
                                }
                                if (abs(pendingScrollX) > 0.1f || abs(pendingScrollY) > 0.1f) {
                                    onTrackpad(
                                        BridgeMessage.TrackpadEvent.TrackpadAction.SCROLL,
                                        0f, 0f, pendingScrollY, pendingScrollX
                                    )
                                    pendingScrollX = 0f
                                    pendingScrollY = 0f
                                    lastEmitMs = now
                                }
                            }

                            while (true) {
                                val event = awaitPointerEvent()
                                val pressed = event.changes.filter { it.pressed }
                                if (pressed.size > maxPointers) {
                                    maxPointers = pressed.size
                                }
                                if (pressed.isEmpty()) {
                                    flushMoveOrScroll(force = true)
                                    val elapsed = System.currentTimeMillis() - downTime
                                    if (!longPressTriggered && totalMovement < 12f && elapsed < 300L) {
                                        if (maxPointers >= 2) {
                                            view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                                            onTrackpad(
                                                BridgeMessage.TrackpadEvent.TrackpadAction.RIGHT_CLICK,
                                                0f, 0f, 0f, 0f
                                            )
                                        } else {
                                            val now = System.currentTimeMillis()
                                            if (now - lastTapTimeMs < 240L) {
                                                lastTapTimeMs = 0L
                                                view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                                                onTrackpad(
                                                    BridgeMessage.TrackpadEvent.TrackpadAction.DOUBLE_CLICK,
                                                    0f, 0f, 0f, 0f
                                                )
                                            } else {
                                                lastTapTimeMs = now
                                                view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
                                                onTrackpad(
                                                    BridgeMessage.TrackpadEvent.TrackpadAction.LEFT_CLICK,
                                                    0f, 0f, 0f, 0f
                                                )
                                            }
                                        }
                                    }
                                    break
                                }

                                if (pressed.size >= 2) {
                                    var avgDx = 0f
                                    var avgDy = 0f
                                    pressed.forEach { ch ->
                                        val delta = ch.positionChange()
                                        avgDx += delta.x
                                        avgDy += delta.y
                                        ch.consume()
                                    }
                                    avgDx /= pressed.size
                                    avgDy /= pressed.size
                                    totalMovement += hypot(avgDx, avgDy)
                                    if (abs(avgDx) > 0.2f || abs(avgDy) > 0.2f) {
                                        scrollAccum += hypot(avgDx, avgDy)
                                        if (scrollAccum >= 38f) {
                                            scrollAccum = 0f
                                            view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                                        }
                                        val dir = if (naturalScroll) 1f else -1f
                                        pendingScrollY += avgDy * 1.25f * dir
                                        pendingScrollX += avgDx * 1.25f * dir
                                        flushMoveOrScroll(force = false)
                                    }
                                } else {
                                    val ch = pressed[0]
                                    val delta = ch.positionChange()
                                    val dist = hypot(delta.x, delta.y)
                                    totalMovement += dist
                                    if (!longPressTriggered && totalMovement < 8f &&
                                        System.currentTimeMillis() - downTime > 520L
                                    ) {
                                        longPressTriggered = true
                                        view.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
                                        onTrackpad(
                                            BridgeMessage.TrackpadEvent.TrackpadAction.RIGHT_CLICK,
                                            0f, 0f, 0f, 0f
                                        )
                                    }
                                    if (dist > 0.1f) {
                                        ch.consume()
                                        val accel = sensitivity * (1f + (dist / 22f).coerceAtMost(2.4f))
                                        pendingDx += delta.x * accel
                                        pendingDy += delta.y * accel
                                        flushMoveOrScroll(force = false)
                                    }
                                }
                            }
                            firstDown.consume()
                        }
                    },
                contentAlignment = Alignment.Center
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Icon(
                        Icons.Default.TouchApp,
                        contentDescription = "Touchpad",
                        tint = if (isConnected) DexColors.Cyan.copy(alpha = 0.4f) else DexColors.TextMuted.copy(alpha = 0.2f)
                    )
                    Spacer(Modifier.height(4.dp))
                    Text(
                        if (isDragLocked) "DRAG LOCKED" else "1-finger move · 2-finger scroll/right-click",
                        fontSize = 10.sp,
                        color = if (isDragLocked) DexColors.Amber else DexColors.TextMuted.copy(alpha = 0.65f)
                    )
                }
            }

            Box(
                modifier = Modifier
                    .width(44.dp)
                    .fillMaxHeight()
                    .background(DexColors.SurfaceElevated, RoundedCornerShape(12.dp))
                    .pointerInput(isConnected, naturalScroll) {
                        if (!isConnected) return@pointerInput
                        detectDragGestures { change, dragAmount ->
                            change.consume()
                            scrollAccum += abs(dragAmount.y)
                            if (scrollAccum >= 40f) {
                                scrollAccum = 0f
                                view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                            }
                            val dir = if (naturalScroll) 1f else -1f
                            onTrackpad(
                                BridgeMessage.TrackpadEvent.TrackpadAction.SCROLL,
                                0f,
                                0f,
                                dragAmount.y * 1.15f * dir,
                                0f
                            )
                        }
                    },
                contentAlignment = Alignment.Center
            ) {
                Text("⇅", color = DexColors.Cyan, fontSize = 18.sp)
            }
        }

        Spacer(Modifier.height(10.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            DexTile("Left Click", Icons.Default.TouchApp, isConnected, modifier = Modifier.weight(1f)) {
                view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
                onTrackpad(BridgeMessage.TrackpadEvent.TrackpadAction.LEFT_CLICK, 0f, 0f, 0f, 0f)
            }
            DexTile(
                if (isDragLocked) "Drop" else "Drag Lock",
                Icons.Default.TouchApp,
                isConnected,
                active = isDragLocked,
                modifier = Modifier.weight(1f)
            ) {
                view.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
                if (!isDragLocked) {
                    isDragLocked = true
                    onTrackpad(BridgeMessage.TrackpadEvent.TrackpadAction.LEFT_DOWN, 0f, 0f, 0f, 0f)
                } else {
                    isDragLocked = false
                    onTrackpad(BridgeMessage.TrackpadEvent.TrackpadAction.LEFT_UP, 0f, 0f, 0f, 0f)
                }
            }
            DexTile("Right Click", Icons.Default.TouchApp, isConnected, modifier = Modifier.weight(1f)) {
                view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                onTrackpad(BridgeMessage.TrackpadEvent.TrackpadAction.RIGHT_CLICK, 0f, 0f, 0f, 0f)
            }
        }

        Spacer(Modifier.height(6.dp))
        Slider(
            value = sensitivity,
            onValueChange = onSensitivityChange,
            valueRange = 0.8f..3.2f,
            colors = SliderDefaults.colors(
                thumbColor = DexColors.Cyan,
                activeTrackColor = DexColors.Cyan
            )
        )
    }
}

@Composable
private fun SettingsContent(
    hasNotifAccess: Boolean,
    requireBiometric: Boolean,
    onToggleBiometric: (Boolean) -> Unit,
    macTelemetry: BridgeMessage.MacTelemetry?,
    recentNotifications: List<BridgeMessage.NotificationEvent>
) {
    val context = LocalContext.current
    val activity = context as? FragmentActivity
    var bioTestStatus by remember { mutableStateOf<String?>(null) }

    DexCard {
        DexSectionHeader("System & Security")
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            DexTile(
                label = if (hasNotifAccess) "Alerts: ON" else "Enable Alerts",
                icon = Icons.Default.Notifications,
                enabled = true,
                active = hasNotifAccess,
                modifier = Modifier.weight(1f)
            ) {
                context.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
            }
            DexTile(
                label = "Battery Info",
                icon = Icons.Default.BatteryChargingFull,
                enabled = true,
                modifier = Modifier.weight(1f)
            ) {
                context.startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                        data = android.net.Uri.parse("package:${context.packageName}")
                    }
                )
            }
        }

        Spacer(Modifier.height(10.dp))
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(DexColors.SurfaceElevated, RoundedCornerShape(10.dp))
                .padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.weight(1f)
            ) {
                Icon(Icons.Default.Fingerprint, contentDescription = null, tint = DexColors.Cyan)
                Column {
                    Text("Ultrasonic Fingerprint Guard", fontSize = 12.sp, color = Color.White, fontWeight = FontWeight.Medium)
                    Text("Require fingerprint for Mac Lock & Scripts", fontSize = 10.sp, color = DexColors.TextMuted)
                }
            }
            Switch(checked = requireBiometric, onCheckedChange = onToggleBiometric)
        }

        Spacer(Modifier.height(8.dp))
        OutlinedButton(
            onClick = {
                activity?.let { act ->
                    authenticateWithBiometric(
                        activity = act,
                        title = "Verify S22 Plus Fingerprint",
                        subtitle = "Ultrasonic sensor check",
                        onSuccess = { bioTestStatus = "Fingerprint verified" },
                        onError = { bioTestStatus = it }
                    )
                }
            },
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(10.dp),
            border = BorderStroke(1.dp, DexColors.Border)
        ) {
            Icon(Icons.Default.Fingerprint, contentDescription = null, tint = DexColors.Cyan)
            Spacer(Modifier.width(8.dp))
            Text(bioTestStatus ?: "Test Ultrasonic Fingerprint", color = Color.White)
        }
    }

    if (macTelemetry != null) {
        MacTelemetryCard(macTelemetry)
    }

    if (recentNotifications.isNotEmpty()) {
        DexCard {
            DexSectionHeader("Notification History")
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                recentNotifications.take(8).forEach { item ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(DexColors.SurfaceElevated, RoundedCornerShape(10.dp))
                            .padding(horizontal = 10.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                "${item.appName} · ${item.title}",
                                fontSize = 11.sp,
                                color = Color.White,
                                fontWeight = FontWeight.Medium,
                                maxLines = 1
                            )
                            Text(
                                item.text,
                                fontSize = 10.sp,
                                color = DexColors.TextMuted,
                                maxLines = 1
                            )
                        }
                        item.otpCode?.let { otp ->
                            Spacer(Modifier.width(6.dp))
                            DexStatusPill(text = otp, dotColor = DexColors.Emerald)
                        }
                    }
                }
            }
        }
    }
}
