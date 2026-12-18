package com.chessgamekiller.app.ui

import kotlin.math.floor
import kotlin.math.max

/**
 * How far words shrink to fit their room, as the iPhone's minimumScaleFactor does: a rival's name
 * at the end of its film, and its words under its name in a game, are never cut off.
 */
object Fit {
    /**
     * One line: the share of its own size at which words [natural] wide fit in [room], never
     * below [least]. Rounded down to a hundredth, so the last letter is never clipped by a hair.
     */
    fun scale(natural: Float, room: Float, least: Float): Float {
        if (natural <= 0f || room <= 0f || natural <= room) return 1f
        return (floor(room / natural * 100f) / 100f).coerceIn(least, 1f)
    }

    /** One line: whether the words still run past [room] at their smallest, so they must wrap. */
    fun mustWrap(natural: Float, room: Float, least: Float): Boolean = room > 0f && natural * least > room

    /** Several lines: the largest share, stepping down from 1 to [least], at which [fits] says the words fit. */
    fun step(least: Float, by: Float = 0.05f, fits: (Float) -> Boolean): Float {
        var s = 1f
        while (s > least && !fits(s)) s = max(least, s - by)
        return s
    }
}
