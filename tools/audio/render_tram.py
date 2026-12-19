"""Render field recordings and synthesized tram effects. Run with Python 3, no external packages."""
from array import array
from math import cos, exp, pi, sin, tau
from pathlib import Path
from random import Random
import sys
import wave

RATE = 32000
OUT = Path(__file__).resolve().parents[2] / "assets/audio/tram"
rng = Random(174)


def noise(n, low, high):
    """Band-limited mechanical noise using two one-pole filters."""
    a, b = [1 - exp(-tau * f / RATE) for f in (low, high)]
    x = y = 0
    result = []
    for _ in range(n):
        v = rng.uniform(-1, 1)
        x += a * (v - x)
        y += b * (v - y)
        result.append(y - x)
    return result


def save(name, samples, loop=False):
    # Crossfade the pre-roll into the tail for continuous wheel and motor loops.
    if loop:
        fade = RATE // 4
        for i in range(fade):
            j = len(samples) - fade + i
            t = i * pi / (2 * fade)
            samples[j] = samples[j] * cos(t) + samples[i] * sin(t)
        samples = samples[fade:]
    else:
        for i in range(320):
            samples[-1-i] *= i / 320
    gain = 26000 / max(map(abs, samples))
    pcm = array("h", (round(v * gain) for v in samples))
    if sys.byteorder != "little":
        pcm.byteswap()
    with wave.open(str(OUT / (name + ".wav")), "wb") as wav:
        wav.setparams((1, 2, RATE, 0, "NONE", ""))
        wav.writeframes(pcm.tobytes())


def strike(data, start, modes, level=1, duration=.35):
    first = round(start * RATE)
    burst = noise(int(duration * RATE), 520, 7200)
    for i, v in enumerate(burst[:len(data)-first]):
        t = i / RATE
        ring = sum(g * sin(tau * f * t) * exp(-t / decay) for f, g, decay in modes)
        data[first+i] += level * min(1, t * 1400) * (ring + 1.4*v*exp(-185*t))


def excerpt(name, start, end, low, high):
    """Fold stereo to mono, band-limit before linear resampling, then trim peaks."""
    path = OUT.parents[2] / "docs/references/audios" / (name + ".wav")
    with wave.open(str(path)) as source:
        if source.getnchannels() != 2 or source.getsampwidth() != 2:
            raise ValueError(f"Expected stereo 16-bit PCM in {path}")
        rate = source.getframerate()
        source.setpos(round(start * rate))
        pcm = array("h", source.readframes(round((end - start) * rate)))
    if sys.byteorder != "little":
        pcm.byteswap()
    data = [(a + b) / 65536 for a, b in zip(pcm[::2], pcm[1::2])]
    # Second-order Butterworth high- and low-pass filters.
    for cutoff, high_pass in [(low, True), (high, False)]:
        angle = tau * cutoff / rate
        c = cos(angle)
        alpha = sin(angle) / (2 ** .5)
        sign = -1 if high_pass else 1
        gain = (1 - sign * c) / 2
        x1 = x2 = y1 = y2 = 0.
        for i, x in enumerate(data):
            y = (gain * (x + 2 * sign * x1 + x2) + 2*c*y1 - (1-alpha)*y2) / (1+alpha)
            x2, x1, y2, y1 = x1, x, y1, y
            data[i] = y
    result = []
    for i in range(round((len(data)-1) * RATE / rate)):
        pos = i * rate / RATE
        j = int(pos)
        result.append(data[j] + (data[j+1] - data[j]) * (pos-j))
    peak = max(map(abs, result))
    return [v / peak for v in result]


def impact(name, source, start, end, low, high):
    samples = excerpt(source, start, end, low, high)
    for i in range(len(samples)):
        samples[i] *= min(1, i / 160, (len(samples)-i) / 1600)
    save(name, samples)


def render():
    OUT.mkdir(parents=True, exist_ok=True)
    impact("horn", "horn_two_time", 0, .68, 165, 7800)
    impact("close", "doors_closing", .05, 1.05, 180, 7400)
    impact("latch", "doors_closing", 1.84, 2.18, 85, 6200)
    impact("points", "passing_on_junction", 2.91, 3.19, 65, 5400)
    impact("points_alt", "passing_on_junction", 3.51, 3.79, 65, 5400)

    rolling = excerpt("tram_passing_by_ending_with_brakes", 3.05, 6.3, 43, 410)
    save("rolling", rolling, True)
    # Start after the horn in the original loop opening.
    brakes = excerpt("braking", 7.86, 9.10, 520, 7100)
    save("brake", brakes, True)

    # Reinforce the late acceleration tone with phase-stable harmonics.
    cab = excerpt("speeding_up_from_inside", 20.25, 22.5, 280, 1250)
    motor = []
    for i, sample in enumerate(cab):
        phase = tau * 384 * i / RATE
        motor.append(.46*sample + .30*sin(phase) + .12*sin(2*phase) + .055*sin(3*phase))
    save("traction", motor, True)

    metal = [(112, .84, .039), (238, .64, .028), (668, .37, .087),
             (1283, .26, .061), (2637, .17, .066)]
    data = [0.] * (2 * RATE)
    strike(data, 0, [(778, .64, .57), (785, .28, .42), (1700, .34, .31),
                     (2702, .28, .16), (4186, .19, .09)], duration=2)
    save("bell", data)

    # Opening has no isolated recording. Synthesize the pneumatic movement.
    air = noise(RATE, 900, 6600)
    data = []
    for i, v in enumerate(air):
        t = i / RATE
        sweep = 162*t + 51*t*t
        pressure = (1-exp(-70*t))*exp(-4*t)
        data.append(1.1*v*pressure + sin(pi*t)*(.116*sin(tau*sweep)
                    + .042*sin(tau*3*sweep) + .22*v))
    strike(data, .01, metal, .45)
    strike(data, .51, metal, .25)
    save("open", data)


if __name__ == "__main__":
    render()
