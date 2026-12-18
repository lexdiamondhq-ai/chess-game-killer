package com.chessgamekiller.app.game

/** How the fight is going for the rival, which its words follow (iOS RivalMood). */
enum class RivalMood {
    EVEN, AHEAD, BEHIND, DOOMED;

    companion object {
        /** [lead] is the rival's material lead in pawns. */
        fun of(lead: Int): RivalMood = when {
            lead <= -9 -> DOOMED
            lead <= -3 -> BEHIND
            lead >= 3 -> AHEAD
            else -> EVEN
        }
    }
}

/**
 * What a rival says under its name on the game screen, word for word as on the iPhone
 * (Model/RivalTaunt.swift): dark and gloomy, cockier as you climb, turning every second move of
 * yours, bragging when it is ahead, rattled when you are, and its last words near the end.
 */
object RivalTaunts {
    /** Moves (both sides') before the rival turns to its next line. */
    const val PLIES_PER_LINE = 4

    private val even = mapOf(
        Rival.APPRENTICE to listOf(
            "Oh. Hello. Are you nice?",
            "I'm only little. Please be gentle.",
            "Is it my turn? I wasn't watching.",
            "I wrote that move down. Is it good?",
            "I like the quiet squares best.",
            "Everyone says I'm brave. Sometimes.",
        ),
        Rival.CUB to listOf(
            "The dark is hungry. So am I.",
            "Little steps. Long shadows.",
            "Something is following you. Me.",
            "You smell like a lost game.",
            "Small teeth still draw blood.",
            "Mother says I can keep you.",
        ),
        Rival.HUNTER to listOf(
            "I've watched you since the forest.",
            "No one hears you out here.",
            "Your tracks end at my door.",
            "The woods remember every scream.",
            "Night falls. So will you.",
            "Every hunt ends the same way.",
        ),
        Rival.BERSERKER to listOf(
            "Your pieces will feed the crows.",
            "I don't think. I break things.",
            "The field is red. It wants more.",
            "I'll wear your king as a trophy.",
            "Your bones will make good dice.",
            "Pray. Nobody is listening.",
        ),
        Rival.LIONHEART to listOf(
            "My crown is made of men like you.",
            "Kneel now and keep your head.",
            "The throne room smells of graves.",
            "Kings have begged me for less.",
            "Your banner falls at dusk.",
            "History forgets the defeated.",
        ),
        // The Ashen King (Alex, 2026-12-10): cold, bored and mocking, as if you are beneath him.
        Rival.ASHEN_KING to listOf(
            "Is this all you have?",
            "Pathetic. Truly pathetic.",
            "I have crushed kings. You are less.",
            "Kneel. It will hurt less.",
            "You bore me. Hurry up and lose.",
            "You came here to lose. Good.",
        ),
    )
    private val ahead = mapOf(
        Rival.APPRENTICE to listOf(
            "Oh! I got one! Is that allowed?",
            "I didn't mean to. Sorry. Mine.",
            "Look! I'm winning! Am I winning?",
        ),
        Rival.CUB to listOf(
            "Mine now. Mother will be proud.",
            "I bit you. Did it hurt?",
            "Little teeth, big meal.",
            "You dropped something. I kept it.",
        ),
        Rival.HUNTER to listOf(
            "One down. The hunt goes on.",
            "I can smell you bleeding.",
            "Your tracks are getting slower.",
            "Run. It makes it more fun.",
        ),
        Rival.BERSERKER to listOf(
            "Your piece fed the crows.",
            "More! Bring me more!",
            "I'm wearing your army now.",
            "The field is drinking well.",
        ),
        Rival.LIONHEART to listOf(
            "Another head for the wall.",
            "Your court is emptying, little king.",
            "Bow. It's almost over.",
            "My throne thanks you.",
        ),
        Rival.ASHEN_KING to listOf(
            "Your army is dust in my hands.",
            "Is that the best you can do?",
            "Pathetic. You make this too easy.",
            "Look at you. Crumbling already.",
        ),
    )
    private val behind = mapOf(
        Rival.APPRENTICE to listOf(
            "Oh no. Where did my piece go?",
            "I'll just hide over here.",
            "Maybe if I stay very still...",
        ),
        Rival.CUB to listOf(
            "That... that wasn't fair.",
            "I'm not scared. I'm not.",
            "Mother? Mother?",
            "Lucky. Just lucky.",
        ),
        Rival.HUNTER to listOf(
            "That was luck. Nothing more.",
            "The woods are too quiet.",
            "Who is hunting who?",
            "I lost your scent...",
        ),
        Rival.BERSERKER to listOf(
            "No... no, I'll break you yet.",
            "That was luck.",
            "Blood in my eyes. Can't see.",
            "Stand still and fight me!",
        ),
        Rival.LIONHEART to listOf(
            "A lucky blow. Nothing more.",
            "Guards! Where are my guards?",
            "My crown... feels heavy.",
            "You dare? In my own hall?",
        ),
        Rival.ASHEN_KING to listOf(
            "Enjoy it. It will not last.",
            "You will regret that.",
            "A lucky cut. I will remember it.",
            "Careful. You are making me angry.",
        ),
    )
    private val doomed = mapOf(
        Rival.APPRENTICE to listOf(
            "Can I go back to my notes now?",
            "You win. You're very good.",
            "I'll be braver next time.",
        ),
        Rival.CUB to listOf(
            "I want to go home.",
            "Please... not like this.",
            "Mother, I tried.",
        ),
        Rival.HUNTER to listOf(
            "The hunter... is the hunted.",
            "Tell the woods I fought.",
            "Snow is so cold tonight.",
        ),
        Rival.BERSERKER to listOf(
            "No. Not like this.",
            "The crows... are watching me.",
            "One more swing. Just one.",
        ),
        Rival.LIONHEART to listOf(
            "Long live... the king.",
            "My throne... is empty.",
            "History will forget me.",
        ),
        Rival.ASHEN_KING to listOf(
            "You think you have won? Fool.",
            "Remember this day. I will.",
            "Kneel? No. I will never kneel.",
        ),
    )

    fun lines(rival: Rival, mood: RivalMood = RivalMood.EVEN): List<String> = when (mood) {
        RivalMood.EVEN -> even
        RivalMood.AHEAD -> ahead
        RivalMood.BEHIND -> behind
        RivalMood.DOOMED -> doomed
    }.getValue(rival)

    /** The line now: each game starts somewhere new in the lines and moves on as it goes. */
    fun line(rival: Rival, game: Int, ply: Int, mood: RivalMood = RivalMood.EVEN): String {
        val options = lines(rival, mood)
        return options[Math.floorMod(game + ply / PLIES_PER_LINE, options.size)]
    }
}
