package com.aymen.dexbridge.android

import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import com.aymen.dexbridge.android.audio.AudioStreamClient
import com.aymen.dexbridge.android.discovery.BonjourDiscovery
import com.aymen.dexbridge.shared.protocol.BridgeMessage
import com.aymen.dexbridge.shared.transport.BridgeClient
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class DexBridgeCompanionApp : Application() {

    val appScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    val bridgeClient: BridgeClient by lazy {
        BridgeClient(scope = appScope) {
            BridgeMessage.Hello(
                deviceName = Build.DEVICE,
                model = "${Build.MANUFACTURER} ${Build.MODEL}",
                androidSdk = Build.VERSION.SDK_INT
            )
        }
    }

    val bonjourDiscovery: BonjourDiscovery by lazy {
        BonjourDiscovery(applicationContext)
    }

    val audioStreamClient: AudioStreamClient by lazy {
        AudioStreamClient(appScope)
    }

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    private fun createNotificationChannel() {
        val channel = NotificationChannel(
            CHANNEL_ID,
            "DexBridge Connection",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Keeps your S22 Plus connected to DexBridge on Mac"
            setShowBadge(false)
        }
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }

    companion object {
        const val CHANNEL_ID = "dexbridge_bridge_channel"
    }
}
