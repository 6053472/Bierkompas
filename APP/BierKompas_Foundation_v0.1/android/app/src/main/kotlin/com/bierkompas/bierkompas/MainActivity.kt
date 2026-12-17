package com.bierkompas.bierkompas

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ContentResolver
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannels()
    }

    /**
     * De drie meldingskanalen voor pushmeldingen, elk met een eigen geluid uit
     * res/raw. Android legt het geluid vast bij het aanmaken; daarna kan
     * alleen de gebruiker het nog veranderen (Instellingen > Apps >
     * BierKompas > Meldingen). Een ander geluid kiezen = nieuw kanaal-id
     * (bijv. bk_chat_2) en dat ook in de Edge Function aanpassen.
     * Opnieuw aanmaken bij elke start is veilig: een bestaand kanaal blijft
     * gewoon zoals het is.
     */
    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_COMMUNICATION_INSTANT)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val channels = listOf(
            ChannelSpec("bk_chat_1", "Chat", "Nieuwe chatberichten van Biervrienden", R.raw.bk_chat),
            ChannelSpec("bk_proost_1", "Proost", "Als een Biervriend met je proost", R.raw.bk_proost),
            ChannelSpec("bk_gedeeld_1", "Gedeeld", "Bier, evenementen en locaties die een Biervriend met je deelt", R.raw.bk_gedeeld),
        )
        for (spec in channels) {
            val channel = NotificationChannel(spec.id, spec.name, NotificationManager.IMPORTANCE_HIGH).apply {
                description = spec.description
                setSound(
                    Uri.parse("${ContentResolver.SCHEME_ANDROID_RESOURCE}://$packageName/${spec.sound}"),
                    attributes,
                )
                enableVibration(true)
            }
            manager.createNotificationChannel(channel)
        }
    }

    private data class ChannelSpec(val id: String, val name: String, val description: String, val sound: Int)
}
