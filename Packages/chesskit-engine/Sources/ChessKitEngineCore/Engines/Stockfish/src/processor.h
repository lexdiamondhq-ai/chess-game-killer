#ifndef PROCESSOR_H_INCLUDED
#define PROCESSOR_H_INCLUDED

// The Makefile hands these to the compiler for each processor. A Swift package is built without
// the Makefile and can't tell processors apart in its settings, so they are chosen here. Without
// them Stockfish still plays the same moves, about six times slower.
#if defined(__aarch64__) || defined(__arm64__)
    #ifndef IS_64BIT
        #define IS_64BIT
    #endif
    #ifndef USE_POPCNT
        #define USE_POPCNT
    #endif
    #ifndef USE_NEON
        #define USE_NEON 8
    #endif
#elif defined(__x86_64__)
    #ifndef IS_64BIT
        #define IS_64BIT
    #endif
#endif

#endif  // #ifndef PROCESSOR_H_INCLUDED
