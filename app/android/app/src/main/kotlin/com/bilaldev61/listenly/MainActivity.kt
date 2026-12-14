package com.bilaldev61.listenly

import com.ryanheise.audioservice.AudioServiceActivity

// Shares its Flutter engine with the background audio service, so playback
// keeps going with the screen off or in another app.
class MainActivity : AudioServiceActivity()
