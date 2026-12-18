package com.chessgamekiller.app.ui

/**
 * How the flat board's pieces sit on their squares: the iPhone's Floating Cut-outs on Gilded
 * marble (Sculpted/SculptedFlatSet.swift), each with a soft shadow down and to the right.
 */
object CutoutSet {
    /** How far across a square the pictures reach before each piece's own growth. */
    const val SPAN = 0.92f

    /** Where the shadow falls from under the piece, in squares: to the right and toward you. */
    const val SHADOW_X = 0.075f
    const val SHADOW_Y = 0.1f
    const val SHADOW_ALPHA = 0.42f

    /**
     * How much bigger each piece is drawn: as far as it can grow without leaving its square. The
     * queen and king are the widest, so they grow least.
     */
    fun growth(piece: Char): Float = when (piece.lowercaseChar()) {
        'k' -> 1.13f
        'q' -> 1.10f
        'r', 'n' -> 1.22f
        else -> 1.19f
    }

    /** How far across its square a piece's picture reaches on the board. */
    fun span(piece: Char): Float = SPAN * growth(piece)
}
