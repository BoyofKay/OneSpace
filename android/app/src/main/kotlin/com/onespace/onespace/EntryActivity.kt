package com.onespace.onespace

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * The only door for other apps: shares, invitation links and sign-in links.
 *
 * Android opens a shared item inside the sending app's own window stack, so a share from
 * WhatsApp used to start a second OneSpace there. This invisible screen hands the item to the
 * one running OneSpace and closes itself. MainActivity is deliberately not `singleTask`: that
 * would cancel an open photo picker or store payment whenever the app icon is tapped.
 */
class EntryActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val incoming = intent
        if (incoming != null) {
            // Replace the sender's flags (it may ask for a new window), but keep its permission
            // to read the shared photo or file.
            val read = incoming.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION
            val open = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            val forward = Intent(incoming).setClass(this, MainActivity::class.java)
            forward.flags = open or read
            try {
                startActivity(forward)
            } catch (_: SecurityException) {
                // The sender did not really allow reading: MainActivity then explains the failure.
                forward.flags = open
                startActivity(forward)
            }
        }
        finish()
    }
}
