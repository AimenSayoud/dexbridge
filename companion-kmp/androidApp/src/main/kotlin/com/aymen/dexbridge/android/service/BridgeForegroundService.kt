package com.aymen.dexbridge.android.service

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.IBinder
import androidx.core.app.NotificationCompat
import com.aymen.dexbridge.android.GalaxDeckCompanionApp
import com.aymen.dexbridge.android.share.BinaryTransferClient
import com.aymen.dexbridge.android.telemetry.DeviceTelemetryReader
import com.aymen.dexbridge.android.ui.MainActivity
import com.aymen.dexbridge.shared.domain.ConnectionState
import com.aymen.dexbridge.shared.protocol.BridgeMessage
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

class BridgeForegroundService : Service() {

    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private var telemetryJob: Job? = null
    private var incomingJob: Job? = null
    private var stateJob: Job? = null
    private var clipboardManager: ClipboardManager? = null
    private var lastSyncedClip: String? = null
    private var connectivityManager: ConnectivityManager? = null
    private var networkCallbackRegistered = false
    private val networkCallback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            val app = application as? GalaxDeckCompanionApp ?: return
            app.bridgeClient.onNetworkChanged(app.isWifiOrEthernetActive())
        }

        override fun onLost(network: Network) {
            val app = application as? GalaxDeckCompanionApp ?: return
            app.bridgeClient.onNetworkChanged(app.isWifiOrEthernetActive())
        }

        override fun onCapabilitiesChanged(network: Network, networkCapabilities: NetworkCapabilities) {
            val app = application as? GalaxDeckCompanionApp ?: return
            val isLocal = networkCapabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                networkCapabilities.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)
            app.bridgeClient.onNetworkChanged(isLocal)
        }
    }
    private val clipListener = ClipboardManager.OnPrimaryClipChangedListener {
        val app = application as? GalaxDeckCompanionApp ?: return@OnPrimaryClipChangedListener
        pushLocalClipboardIfChanged(app)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val app = application as GalaxDeckCompanionApp
        val prefs = getSharedPreferences("galaxdeck_pairing", Context.MODE_PRIVATE)
        val host = intent?.getStringExtra(EXTRA_HOST) ?: prefs.getString("host", null)
        val port = intent?.getIntExtra(EXTRA_PORT, BridgeMessage.DEFAULT_PORT)
            ?: prefs.getInt("port", BridgeMessage.DEFAULT_PORT)
        val token = intent?.getStringExtra(EXTRA_TOKEN) ?: prefs.getString("token", null)
        val remoteUrl = intent?.getStringExtra(EXTRA_REMOTE_URL) ?: prefs.getString("remote_url", null)

        val currentState = app.bridgeClient.connectionState.value
        val initialText = formatNotificationText(currentState)
        startForeground(NOTIFICATION_ID, buildNotification(initialText))

        if (!token.isNullOrBlank()) {
            app.bridgeClient.setPairingToken(token)
        }
        if (!remoteUrl.isNullOrBlank()) {
            app.bridgeClient.setRemoteWssUrl(remoteUrl)
        }
        if (!host.isNullOrBlank() || !remoteUrl.isNullOrBlank()) {
            app.bridgeClient.connect(host.orEmpty(), port, remoteUrl)
        }

        registerClipboardListener()
        registerNetworkCallback()
        startTelemetryLoop(app)
        startIncomingListener(app)
        observeConnectionState(app)
        return START_STICKY
    }

    private fun registerNetworkCallback() {
        if (networkCallbackRegistered) return
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return
        connectivityManager = cm
        runCatching {
            cm.registerDefaultNetworkCallback(networkCallback)
            networkCallbackRegistered = true
        }
    }

    private fun registerClipboardListener() {
        if (clipboardManager != null) return
        val cm = getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return
        clipboardManager = cm
        runCatching { cm.addPrimaryClipChangedListener(clipListener) }
    }

    private fun pushLocalClipboardIfChanged(app: GalaxDeckCompanionApp) {
        if (app.bridgeClient.connectionState.value !is ConnectionState.Connected) return
        val cm = clipboardManager ?: return
        val text = runCatching {
            cm.primaryClip?.getItemAt(0)?.coerceToText(this)?.toString()?.trim().orEmpty()
        }.getOrDefault("")
        if (text.isEmpty() || text == lastSyncedClip) return
        lastSyncedClip = text
        app.bridgeClient.send(
            BridgeMessage.SharePayload(
                kind = BridgeMessage.SharePayload.Kind.CLIPBOARD,
                content = text
            )
        )
    }

    private fun formatNotificationText(state: ConnectionState): String = when (state) {
        is ConnectionState.Connected -> if (state.isRemote) {
            "Online via Cloudflare (${state.host})"
        } else {
            "Connected on Wi-Fi (${state.host})"
        }
        is ConnectionState.Connecting -> if (state.isRemote) {
            "Connecting online (Cloudflare)..."
        } else {
            "Connecting to ${state.host}..."
        }
        ConnectionState.Discovering -> "Searching for Mac..."
        is ConnectionState.Error -> "Retrying (${state.message})..."
        ConnectionState.Disconnected -> "Disconnected"
    }

    private fun observeConnectionState(app: GalaxDeckCompanionApp) {
        stateJob?.cancel()
        val nm = getSystemService(NotificationManager::class.java)
        stateJob = serviceScope.launch {
            app.bridgeClient.connectionState.collect { state ->
                nm.notify(NOTIFICATION_ID, buildNotification(formatNotificationText(state)))
            }
        }
    }

    private fun startIncomingListener(app: GalaxDeckCompanionApp) {
        incomingJob?.cancel()
        incomingJob = serviceScope.launch(Dispatchers.Main) {
            app.bridgeClient.incomingMessages.collect { msg ->
                when (msg) {
                    is BridgeMessage.SharePayload -> {
                        if (msg.kind == BridgeMessage.SharePayload.Kind.CLIPBOARD ||
                            msg.kind == BridgeMessage.SharePayload.Kind.TEXT
                        ) {
                            lastSyncedClip = msg.content.trim()
                            val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                            clipboard.setPrimaryClip(ClipData.newPlainText("GalaxDeck", msg.content))
                        }
                    }
                    is BridgeMessage.NowPlaying -> {
                        latestNowPlaying = if (msg.isPlaying) msg else null
                    }
                    is BridgeMessage.FileOffer -> {
                        handleFileOffer(app, msg)
                    }
                    is BridgeMessage.MacAudioStream -> {
                        handleMacAudioStream(app, msg)
                    }
                    else -> Unit
                }
            }
        }
    }

    private fun handleMacAudioStream(app: GalaxDeckCompanionApp, msg: BridgeMessage.MacAudioStream) {
        if (!msg.enabled) {
            app.audioStreamClient.stop()
            return
        }
        val prefs = getSharedPreferences("galaxdeck_pairing", Context.MODE_PRIVATE)
        val state = app.bridgeClient.connectionState.value
        val host = (state as? ConnectionState.Connected)?.host ?: prefs.getString("host", null)
        val token = prefs.getString("token", null)
        if (!host.isNullOrBlank() && !token.isNullOrBlank()) {
            app.audioStreamClient.start(host = host, token = token, port = msg.port)
        }
    }

    private fun handleFileOffer(app: GalaxDeckCompanionApp, offer: BridgeMessage.FileOffer) {
        serviceScope.launch(Dispatchers.IO) {
            val prefs = getSharedPreferences("galaxdeck_pairing", Context.MODE_PRIVATE)
            val state = app.bridgeClient.connectionState.value
            val host = (state as? ConnectionState.Connected)?.host ?: prefs.getString("host", null)
            val token = prefs.getString("token", null)
            if (host.isNullOrBlank() || token.isNullOrBlank()) return@launch

            val savedPath = BinaryTransferClient.pullOfferedFile(
                context = applicationContext,
                host = host,
                token = token,
                offerId = offer.offerId,
                fileName = offer.name,
                mimeType = offer.mimeType
            )
            if (savedPath != null) {
                val receipt = BridgeMessage.FileReceived(
                    name = offer.name,
                    remotePath = savedPath,
                    isDirectory = false,
                    timestampMs = System.currentTimeMillis()
                )
                _pulledFiles.emit(receipt)
                val nm = getSystemService(NotificationManager::class.java)
                val openIntent = Intent(this@BridgeForegroundService, MainActivity::class.java)
                val pending = PendingIntent.getActivity(
                    this@BridgeForegroundService,
                    offer.offerId.hashCode(),
                    openIntent,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
                val notif = NotificationCompat.Builder(this@BridgeForegroundService, GalaxDeckCompanionApp.CHANNEL_ID)
                    .setContentTitle("Received from Mac")
                    .setContentText("${offer.name} → Download/GalaxDeck")
                    .setSmallIcon(android.R.drawable.stat_sys_download_done)
                    .setContentIntent(pending)
                    .setAutoCancel(true)
                    .build()
                nm.notify(2000 + (offer.offerId.hashCode() and 0x7FFF), notif)
            }
        }
    }

    private fun startTelemetryLoop(app: GalaxDeckCompanionApp) {
        telemetryJob?.cancel()
        val reader = DeviceTelemetryReader(applicationContext)
        telemetryJob = serviceScope.launch {
            while (isActive) {
                if (app.bridgeClient.connectionState.value is ConnectionState.Connected) {
                    app.bridgeClient.send(reader.read())
                }
                delay(15_000L)
            }
        }
    }

    private fun buildNotification(text: String): Notification {
        val openIntent = Intent(this, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            openIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

        return NotificationCompat.Builder(this, GalaxDeckCompanionApp.CHANNEL_ID)
            .setContentTitle("GalaxDeck Companion")
            .setContentText(text)
            .setSmallIcon(android.R.drawable.stat_sys_data_bluetooth)
            .setContentIntent(pendingIntent)
            .setOngoing(true)
            .build()
    }

    override fun onDestroy() {
        if (networkCallbackRegistered) {
            runCatching { connectivityManager?.unregisterNetworkCallback(networkCallback) }
            networkCallbackRegistered = false
        }
        runCatching { clipboardManager?.removePrimaryClipChangedListener(clipListener) }
        clipboardManager = null
        (application as? GalaxDeckCompanionApp)?.audioStreamClient?.stop()
        telemetryJob?.cancel()
        incomingJob?.cancel()
        stateJob?.cancel()
        serviceScope.cancel()
        super.onDestroy()
    }

    companion object {
        private const val NOTIFICATION_ID = 1001
        private const val EXTRA_HOST = "extra_host"
        private const val EXTRA_PORT = "extra_port"
        private const val EXTRA_TOKEN = "extra_token"
        private const val EXTRA_REMOTE_URL = "extra_remote_url"
        @Volatile
        var latestNowPlaying: BridgeMessage.NowPlaying? = null

        private val _pulledFiles = MutableSharedFlow<BridgeMessage.FileReceived>(extraBufferCapacity = 16)
        val pulledFiles = _pulledFiles.asSharedFlow()

        fun start(
            context: Context,
            host: String,
            port: Int = BridgeMessage.DEFAULT_PORT,
            token: String? = null,
            remoteUrl: String? = null
        ) {
            val intent = Intent(context, BridgeForegroundService::class.java).apply {
                putExtra(EXTRA_HOST, host)
                putExtra(EXTRA_PORT, port)
                if (!token.isNullOrBlank()) {
                    putExtra(EXTRA_TOKEN, token)
                }
                if (!remoteUrl.isNullOrBlank()) {
                    putExtra(EXTRA_REMOTE_URL, remoteUrl)
                }
            }
            context.startForegroundService(intent)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, BridgeForegroundService::class.java))
        }
    }
}
