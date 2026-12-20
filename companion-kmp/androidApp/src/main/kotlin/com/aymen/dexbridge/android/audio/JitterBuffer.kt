package com.aymen.dexbridge.android.audio

import kotlin.math.abs

class JitterBuffer(
    sampleRate: Int,
    channels: Int,
    val targetMs: Int = 90,
    val maxMs: Int = 240
) {
    private val bytesPerFrame = channels * 2
    private val bytesPerMs = sampleRate * bytesPerFrame / 1000.0
    private val maxBytes = (maxMs * bytesPerMs).toInt()

    private val chunks = ArrayDeque<ByteArray>()
    private var headOffset = 0
    private var buffered = 0
    private val lock = Any()

    var underruns = 0
        private set
    var overruns = 0
        private set

    val bufferedMs: Int
        get() = synchronized(lock) { (buffered / bytesPerMs).toInt() }

    fun push(data: ByteArray) = synchronized(lock) {
        chunks.addLast(data)
        buffered += data.size
        while (buffered > maxBytes && chunks.size > 1) {
            val head = chunks.removeFirst()
            buffered -= head.size - headOffset
            headOffset = 0
            overruns++
        }
    }

    fun pull(dest: ByteArray, length: Int): Int = synchronized(lock) {
        var written = 0
        while (written < length && chunks.isNotEmpty()) {
            val head = chunks.first()
            val available = head.size - headOffset
            val take = minOf(available, length - written)
            head.copyInto(dest, written, headOffset, headOffset + take)
            written += take
            headOffset += take
            buffered -= take
            if (headOffset == head.size) {
                chunks.removeFirst()
                headOffset = 0
            }
        }
        if (written < length) {
            dest.fill(0, written, length)
            underruns++
        }
        written
    }

    fun trimTo(maxMs: Int, countAsOverrun: Boolean = true): Int = synchronized(lock) {
        val ceiling = (maxMs * bytesPerMs).toInt()
        var shed = 0
        while (buffered > ceiling && chunks.isNotEmpty()) {
            val head = chunks.first()
            val remaining = head.size - headOffset
            if (buffered - remaining < ceiling) {
                val drop = buffered - ceiling
                headOffset += drop
                buffered -= drop
                shed += drop
                break
            }
            chunks.removeFirst()
            headOffset = 0
            buffered -= remaining
            shed += remaining
        }
        if (shed > 0 && countAsOverrun) overruns++
        shed
    }

    fun reset() = synchronized(lock) {
        chunks.clear()
        headOffset = 0
        buffered = 0
    }

    /**
     * Smooth ±0.2% playback rate correction so Mac and phone clock drift
     * is absorbed without audible clicks.
     */
    fun speedCorrection(): Double {
        val errorMs = bufferedMs - targetMs
        if (abs(errorMs) <= 4) return 1.0
        val delta = (errorMs / 5000.0).coerceIn(-0.002, 0.002)
        return 1.0 + delta
    }
}
