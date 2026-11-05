package com.yanoclub.yanoclub_flutter

import android.app.NotificationChannel
import android.app.NotificationManager
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNewOrdersChannel()
    }

    /**
     * The channel new-order push notifications arrive on, with the same chime the app plays
     * while it is open (res/raw/new_order.wav). The system shows those notifications itself
     * when the app is closed, so the channel has to exist beforehand: it is created on every
     * launch (a no-op once it exists).
     *
     * Android fixes a channel's sound when it is first created. The server names this channel
     * id and sound in every push: change either only together with the backend (OrderPush).
     */
    private fun createNewOrdersChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return   // older Android: the push names the sound itself
        val sound = Uri.parse("android.resource://$packageName/${R.raw.new_order}")
        val channel = NotificationChannel(NEW_ORDERS_CHANNEL, "New orders", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Online orders and bookings from your customers"
            setSound(
                sound,
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            enableVibration(true)
        }
        getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
    }

    companion object {
        const val NEW_ORDERS_CHANNEL = "new_orders"
    }
}
