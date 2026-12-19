package com.chessgamekiller.app.ui

import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Constraints

/** The style at a share of its size: the letters, the space between them and the line height together. */
private fun TextStyle.shrunk(by: Float): TextStyle =
    if (by >= 1f) this else copy(
        fontSize = fontSize * by,
        letterSpacing = if (letterSpacing.isSp) letterSpacing * by else letterSpacing,
        lineHeight = if (lineHeight.isSp) lineHeight * by else lineHeight,
    )

/**
 * Words that shrink to fit instead of being cut off, as on the iPhone (lineLimit with
 * minimumScaleFactor). The fit is measured before anything is drawn, so nothing jumps. On one
 * line, words that are still too wide at their smallest wrap onto a second line, so all of them
 * always show. [modifier] goes on the box around the words; give the style a text size in sp.
 */
@Composable
fun FitText(text: String, style: TextStyle, modifier: Modifier = Modifier, maxLines: Int = 1, least: Float = 0.6f) {
    val measurer = rememberTextMeasurer()
    // Measured in the very style the words are drawn in.
    val whole = LocalTextStyle.current.merge(style)
    BoxWithConstraints(modifier) {
        val room = constraints.maxWidth
        val bounded = constraints.hasBoundedWidth
        val fit = remember(text, whole, room, bounded, maxLines, least) {
            if (!bounded || !whole.fontSize.isSp) {
                1f to false
            } else if (maxLines <= 1) {
                val natural = measurer.measure(text, whole, softWrap = false, maxLines = 1).size.width.toFloat()
                Fit.scale(natural, room.toFloat(), least) to Fit.mustWrap(natural, room.toFloat(), least)
            } else {
                Fit.step(least) { share ->
                    !measurer.measure(text, whole.shrunk(share), maxLines = maxLines, constraints = Constraints(maxWidth = room)).hasVisualOverflow
                } to false
            }
        }
        val wrap = maxLines > 1 || fit.second
        Text(text, style = whole.shrunk(fit.first), maxLines = if (fit.second) 2 else maxLines, softWrap = wrap)
    }
}

/**
 * The style for a label in bar chrome: it follows the phone's font size up to [most] times its
 * design size and no further (see [Fit.capShare]), so it stays inside its coin or pill.
 */
@Composable
fun TextStyle.capped(most: Float = 1.15f): TextStyle = shrunk(Fit.capShare(LocalDensity.current.fontScale, most))
