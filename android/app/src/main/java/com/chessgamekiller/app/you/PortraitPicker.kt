package com.chessgamekiller.app.you

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.chessgamekiller.app.home.Page
import com.chessgamekiller.app.ui.Palette
import com.chessgamekiller.app.ui.QuietButton
import com.chessgamekiller.app.ui.SectionTitle
import com.chessgamekiller.app.ui.Type

/** Pick your portrait: your own photo, or one from the Vault (Profile/Portrait.swift, PortraitPicker). */
@Composable
fun PortraitPicker(onDone: () -> Unit) {
    val context = LocalContext.current
    var photoFailed by remember { mutableStateOf(false) }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) photoFailed = !Portraits.pickPhoto(context, uri)
    }
    Page("Your portrait", "portrait-page", onDone = onDone, doneTag = "portrait-done") {
        // The one you wear now, large, with its name.
        Column(Modifier.fillMaxWidth().padding(top = 18.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            MyPortraitCoin(112.dp) {
                Box(
                    Modifier.size(112.dp).clip(CircleShape).border(1.dp, Palette.gold.copy(alpha = 0.5f), CircleShape),
                    contentAlignment = Alignment.Center,
                ) { Text("♟", fontSize = 44.sp, color = Palette.inkSoft) }
            }
            Text(
                Portraits.vault?.title ?: if (Portraits.hasPhoto) "Your photo" else "No portrait yet",
                style = Type.small.copy(fontSize = 14.sp, fontWeight = FontWeight.SemiBold), modifier = Modifier.testTag("portrait-current"),
            )
        }
        SectionTitle("The Vault")
        val tiles: List<VaultPortrait?> = listOf<VaultPortrait?>(null) + VaultPortrait.entries
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            for (row in tiles.chunked(4)) {
                Row(Modifier.fillMaxWidth()) {
                    for (portrait in row) {
                        Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                            if (portrait == null) PhotoTile { runCatching { pick.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) } }
                            else Tile(on = Portraits.vault == portrait, label = portrait.title, tag = "portrait-${portrait.id}", onClick = { Portraits.pick(portrait) }) {
                                PortraitCoin(portrait, 68.dp, rim = false)
                            }
                        }
                    }
                    // A short last row keeps its tiles the same width as the rows above.
                    repeat(4 - row.size) { Box(Modifier.weight(1f)) }
                }
            }
        }
        Text(
            "Friends you play see your Vault portrait. Your own photo stays on this phone: friends see your initial instead.",
            style = Type.small.copy(fontSize = 13.sp, lineHeight = 18.sp),
            modifier = Modifier.padding(horizontal = 20.dp).padding(top = 18.dp),
        )
        if (Portraits.isSet) {
            Text(
                "Remove portrait",
                style = Type.button.copy(fontSize = 15.sp, color = Color(0xFFC2414B)), textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 10.dp).fillMaxWidth().clickable { Portraits.clear() }.padding(vertical = 14.dp).testTag("portrait-remove"),
            )
        }
    }
    if (photoFailed) AlertDialog(
        onDismissRequest = { photoFailed = false },
        containerColor = Palette.card,
        title = { Text("That photo couldn't be used", style = Type.heading) },
        text = { Text("Try another photo.", style = Type.body) },
        confirmButton = { QuietButton("OK") { photoFailed = false } },
    )
}

/** One coin of the grid, ringed in gold when it is the one you wear. */
@Composable
private fun Tile(on: Boolean, label: String, tag: String, onClick: () -> Unit, content: @Composable () -> Unit) {
    Box(
        Modifier.size(78.dp).clip(CircleShape)
            .border(2.5.dp, if (on) Palette.gold else Color.Transparent, CircleShape)
            .clickable(onClick = onClick)
            .semantics { contentDescription = label; selected = on }
            .testTag(tag),
        contentAlignment = Alignment.Center,
    ) { content() }
}

/** Your own photo: the photo once there is one, a dashed-looking gold ring with a plus until then. */
@Composable
private fun PhotoTile(onClick: () -> Unit) {
    val photo = Portraits.photo
    Tile(on = Portraits.hasPhoto, label = if (photo == null) "Use my own photo" else "Change my photo", tag = "portrait-photo", onClick = onClick) {
        if (photo != null && Portraits.hasPhoto) PhotoCoin(photo, 68.dp, rim = false)
        else Column(
            Modifier.size(68.dp).clip(CircleShape).border(1.5.dp, Palette.gold.copy(alpha = 0.8f), CircleShape),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
        ) {
            Text("+", fontSize = 20.sp, fontWeight = FontWeight.SemiBold, color = Palette.gold)
            Text("My photo", fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, color = Palette.gold)
        }
    }
}
