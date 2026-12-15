package com.chessgamekiller.app.you

import android.content.Context
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.exifinterface.media.ExifInterface
import com.chessgamekiller.app.ui.PieceArt
import com.chessgamekiller.app.ui.PieceSet
import java.io.File

/**
 * A picture from the Vault (Profile/Portrait.swift): art the app already has, so every phone can
 * draw it from its name alone. Friends are sent only this name, never a photo (play/PROTOCOL.md,
 * `portrait`).
 */
enum class VaultPortrait(val id: String, val title: String, val set: PieceSet? = null) {
    // The four heroes painted for the King's hall.
    WOLF("wolf", "Wolf Knight"),
    DRAGONQUEEN("dragonqueen", "Dragon Queen"),
    SELLSWORD("sellsword", "Sellsword"),
    SHIELDMAIDEN("shieldmaiden", "Shieldmaiden"),
    // The six piece sets of Settings > Pieces.
    STONE("stone", "Stone", PieceSet.STONE),
    PORCELAIN("porcelain", "Porcelain", PieceSet.PORCELAIN),
    SOVEREIGN("sovereign", "Sovereign", PieceSet.SOVEREIGN),
    JADE("jade", "Imperial Jade", PieceSet.JADE),
    CRYSTAL("crystal", "Crystal", PieceSet.CRYSTAL),
    PEARL("pearl", "Black Pearl", PieceSet.BLACK_PEARL);

    companion object {
        /** A name from a friend's phone or from this one's settings, or null for anything this app doesn't have. */
        fun named(id: String?): VaultPortrait? = entries.firstOrNull { it.id == id }
    }
}

/** Your own portrait: a Vault picture, your own photo (kept on this phone only), or none. */
object Portraits {
    private const val PHOTO = "photo"
    private const val SIDE = 512

    private var prefs: SharedPreferences? = null
    private var folder: File? = null

    /** A Vault picture's id, "photo", or null for none. */
    var choice by mutableStateOf<String?>(null)
        private set
    /** Your own photo, when that is the choice. */
    var photo by mutableStateOf<ImageBitmap?>(null)
        private set

    val vault: VaultPortrait? get() = VaultPortrait.named(choice)
    val hasPhoto: Boolean get() = choice == PHOTO && photo != null
    val isSet: Boolean get() = vault != null || hasPhoto

    /** What friends are sent: the Vault picture's name. A photo never leaves this phone. */
    val serverName: String? get() = vault?.id

    fun load(context: Context) {
        val app = context.applicationContext
        val store = app.getSharedPreferences("portrait", Context.MODE_PRIVATE)
        prefs = store; folder = app.filesDir
        choice = store.getString("choice", null)
        photo = if (choice == PHOTO) runCatching { BitmapFactory.decodeFile(file()?.path)?.asImageBitmap() }.getOrNull() else null
        if (choice == PHOTO && photo == null) choice = null
    }

    fun pick(portrait: VaultPortrait) {
        choice = portrait.id; photo = null
        prefs?.edit()?.putString("choice", portrait.id)?.apply()
        runCatching { file()?.delete() }
    }

    /** Keeps a photo from the phone's library as the portrait: square, upright, 512 pixels. False when it can't be read. */
    fun pickPhoto(context: Context, uri: Uri): Boolean {
        val square = runCatching { squared(context, uri) }.getOrNull() ?: return false
        val saved = runCatching {
            file()?.outputStream()?.use { square.compress(Bitmap.CompressFormat.JPEG, 88, it) } ?: false
        }.getOrDefault(false)
        if (!saved) return false
        choice = PHOTO; photo = square.asImageBitmap()
        prefs?.edit()?.putString("choice", PHOTO)?.apply()
        return true
    }

    fun clear() {
        choice = null; photo = null
        prefs?.edit()?.remove("choice")?.apply()
        runCatching { file()?.delete() }
    }

    /** For the tap tests: a Vault picture without touching what is saved. */
    fun pose(portrait: VaultPortrait?) { choice = portrait?.id; photo = null }

    private fun file(): File? = folder?.let { File(it, "portrait.jpg") }

    private fun squared(context: Context, uri: Uri): Bitmap? {
        val resolver = context.contentResolver
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        var sample = 1
        while (minOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= SIDE) sample *= 2
        val decoded = resolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample })
        } ?: return null
        val turn = runCatching { resolver.openInputStream(uri)?.use { ExifInterface(it).rotationDegrees } ?: 0 }.getOrDefault(0)
        val side = minOf(decoded.width, decoded.height)
        val scale = SIDE.toFloat() / side
        val matrix = Matrix().apply { postScale(scale, scale); if (turn != 0) postRotate(turn.toFloat()) }
        // The middle square, turned upright and brought to size in one pass.
        return Bitmap.createBitmap(decoded, (decoded.width - side) / 2, (decoded.height - side) / 2, side, side, matrix, true)
    }
}

/** The heroes' paintings, read once from assets/portraits. */
private object PortraitArt {
    private val cache = mutableMapOf<String, ImageBitmap?>()

    fun hero(context: Context, id: String): ImageBitmap? = cache.getOrPut(id) {
        runCatching { context.assets.open("portraits/$id.jpg").use { BitmapFactory.decodeStream(it) }?.asImageBitmap() }.getOrNull()
    }
}

private val goldRim get() = Brush.linearGradient(listOf(Color(0xFFFFE9B0), Color(0xFFD6A545), Color(0xFF8A5A17)))

/** A Vault picture as a round coin: a hero's painting, or a piece set's knight standing on dark stone. */
@Composable
fun PortraitCoin(portrait: VaultPortrait, size: Dp, modifier: Modifier = Modifier, rim: Boolean = true) {
    val context = LocalContext.current
    Box(
        modifier.size(size).clip(CircleShape)
            .background(Brush.radialGradient(listOf(Color(0xFF3A342C), Color(0xFF14110E))))
            .then(if (rim) Modifier.border(maxOf(1f, size.value * 0.035f).dp, goldRim, CircleShape) else Modifier),
        contentAlignment = Alignment.Center,
    ) {
        val set = portrait.set
        if (set != null) PieceArt('N', Modifier.fillMaxSize().padding(size * 0.14f), set = set.id)
        else {
            val art = remember(portrait) { PortraitArt.hero(context, portrait.id) }
            if (art != null) Image(bitmap = art, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        }
    }
}

/** Your own photo as the same coin. */
@Composable
fun PhotoCoin(photo: ImageBitmap, size: Dp, modifier: Modifier = Modifier, rim: Boolean = true) {
    Image(
        bitmap = photo, contentDescription = null, contentScale = ContentScale.Crop,
        modifier = modifier.size(size).clip(CircleShape)
            .then(if (rim) Modifier.border(maxOf(1f, size.value * 0.035f).dp, goldRim, CircleShape) else Modifier),
    )
}

/** Your own coin: your portrait, or [fallback] (your initial on gold) when there is none. */
@Composable
fun MyPortraitCoin(size: Dp, modifier: Modifier = Modifier, fallback: @Composable () -> Unit) {
    val vault = Portraits.vault
    val photo = Portraits.photo
    when {
        vault != null -> PortraitCoin(vault, size, modifier)
        Portraits.hasPhoto && photo != null -> PhotoCoin(photo, size, modifier)
        else -> fallback()
    }
}
