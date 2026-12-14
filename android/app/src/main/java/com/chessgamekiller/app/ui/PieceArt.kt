package com.chessgamekiller.app.ui

import androidx.compose.foundation.Image
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import com.chessgamekiller.app.Progress

/**
 * One piece standing on its own, as the iPhone's 3D board draws it (its shadow at its foot), in
 * the piece set chosen in Settings: for Home's glass pedestals and the army's pages. An uppercase
 * letter is a white piece. Falls back to the flat piece if the board art is missing.
 */
@Composable
fun PieceArt(piece: Char, modifier: Modifier = Modifier, set: String = Progress.pieceSet.id) {
    val context = LocalContext.current
    val image = remember(piece, set) {
        if (BoardArt.load(context) && BoardArt.has(set)) runCatching { BoardArt.sprite(set, piece, black = false).image }.getOrNull() else null
    }
    if (image != null) Image(bitmap = image, contentDescription = null, contentScale = ContentScale.Fit, modifier = modifier)
    else Image(painterResource(pieceDrawable(piece)), contentDescription = null, contentScale = ContentScale.Fit, modifier = modifier)
}
