package com.aymen.dexbridge.android

import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import com.aymen.dexbridge.android.audio.AudioStreamClient
import com.aymen.dexbridge.android.discovery.BonjourDiscovery
import com.aymen.dexbridge.shared.protocol.BridgeMessage
import com.aymen.dexbridge.shared.transport.BridgeClient
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class GalaxDeckCompanionApp : Application() {

    val appScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    val bridgeClient: BridgeClient by lazy {
        BridgeClient(
            scope = appScope,
            isOnLocalNetwork = { isWifiOrEthernetActive() }
        ) {
            BridgeMessage.Hello(
                deviceName = Build.DEVICE,
                model = "${Build.MANUFACTURER} ${Build.MODEL}",
                androidSdk = Build.VERSION.SDK_INT
            )
        }
    }

    fun isWifiOrEthernetActive(): Boolean {
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return false
        val network = cm.activeNetwork ?: return false
        val caps = cm.getNetworkCapabilities(network) ?: return false
        return caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)
    }

    val bonjourDiscovery: BonjourDiscovery by lazy {
        BonjourDiscovery(applicationContext)
    }

    val audioStreamClient: AudioStreamClient by lazy {
        AudioStreamClient(appScope, applicationContext)
    }

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    private fun createNotificationChannel() {
        val channel = NotificationChannel(
            CHANNEL_ID,
            "GalaxDeck Connection",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Keeps your Samsung Galaxy connected to GalaxDeck on Mac"
            setShowBadge(false)
        }
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }

    companion object {
        const val CHANNEL_ID = "galaxdeck_bridge_channel"
    }
}
