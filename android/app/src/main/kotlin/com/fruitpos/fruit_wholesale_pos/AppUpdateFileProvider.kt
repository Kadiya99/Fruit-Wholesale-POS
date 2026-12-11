package com.fruitpos.fruit_wholesale_pos

import androidx.core.content.FileProvider

/** Dedicated FileProvider subclass to prevent manifest merger conflicts with Flutter plugins. */
class AppUpdateFileProvider : FileProvider()
