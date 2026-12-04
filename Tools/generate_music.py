"""Render 'Bubble Steps': a bright piano arrangement of the traditional Frère Jacques melody.
The public-domain melody is paired with original accompaniment and synthesized sound.
No recordings, samples, MIDI files, or commercial arrangements are used.
Run: python3 Tools/generate_music.py
"""
from array import array
from functools import lru_cache
from pathlib import Path
import math
import sys
import wave

RATE = 24000
BEAT = 60 / 112
LENGTH = 16 * 4 * BEAT

@lru_cache(maxsize=None)
def piano(midi):
    frequency = 440 * 2 ** ((midi - 69) / 12)
    sound = []
    for i in range(int(RATE * 2.8)):
        t = i / RATE
        attack = 1 - math.exp(-t * 210)
        value = sum(weight * math.sin(2 * math.pi * frequency * harmonic * (1 + 0.00012 * harmonic * harmonic) * t)
                    * math.exp(-t * (1.9 + harmonic * 0.65))
                    for harmonic, weight in [(1, 1), (2, .32), (3, .14), (4, .07), (5, .025)])
        sound.append(value * attack)
    return sound


def render():
    samples = [0.0] * int(RATE * LENGTH)
    # Frère Jacques / 两只老虎: a traditional public-domain melody, arranged in C major.
    # The second pass repeats the tune so the game loop stays easy to recognize.
    theme = [
        [(72, 0), (74, 1), (76, 2), (72, 3)],
        [(72, 0), (74, 1), (76, 2), (72, 3)],
        [(76, 0), (77, 1), (79, 2)],
        [(76, 0), (77, 1), (79, 2)],
        [(79, 0), (81, .5), (79, 1), (77, 1.5), (76, 2), (72, 3)],
        [(79, 0), (81, .5), (79, 1), (77, 1.5), (76, 2), (72, 3)],
        [(72, 0), (79, 1), (72, 2)],
        [(72, 0), (79, 1), (72, 2)],
    ]
    melody = theme * 2
    chords = [[48, 55, 60, 64], [45, 52, 57, 60], [41, 48, 53, 57], [43, 50, 55, 59]]
    def note(pitch, beat, gain):
        start = int(beat * BEAT * RATE)
        for offset, value in enumerate(piano(pitch)):
            samples[(start + offset) % len(samples)] += value * gain
    for bar in range(16):
        chord = chords[bar % 4]
        for j, pitch in enumerate(chord):
            note(pitch, bar * 4 + j, .11 if j == 0 else .075)
        for j, (pitch, beat) in enumerate(melody[bar]):
            note(pitch, bar * 4 + beat, .145 if j % 2 == 0 else .125)
    # Small circular room reflections; wrap tails so the loop remains continuous.
    dry = samples[:]
    for delay, gain in [(0.103, .13), (.197, .075), (.293, .04)]:
        shift = int(delay * RATE)
        for i, value in enumerate(dry): samples[(i + shift) % len(samples)] += value * gain
    peak = max(map(abs, samples))
    pcm = array('h', (round(value / peak * 0.78 * 32767) for value in samples))
    if sys.byteorder != 'little': pcm.byteswap()
    destination = Path(__file__).resolve().parents[1] / 'BalanceMaze/Audio/BubbleSteps.wav'
    with wave.open(str(destination), 'wb') as audio:
        audio.setnchannels(1); audio.setsampwidth(2); audio.setframerate(RATE); audio.writeframes(pcm.tobytes())
    rms = math.sqrt(sum(v * v for v in pcm) / len(pcm)) / 32767
    assert rms > .02 and max(map(abs, pcm)) < 32767
    assert abs(pcm[0] - pcm[-1]) < 1200, 'Loop must not click at the boundary'
    print(f'{destination.name}: {LENGTH:.1f}s, peak 0.78, RMS {rms:.3f}, seamless loop boundary checked')

def render_effects():
    destination = Path(__file__).resolve().parents[1] / 'BalanceMaze/Audio'
    for name, duration in [('SoftTap', .11), ('LittleWin', 1.6)]:
        sound = [0.0] * int(RATE * duration)
        if name == 'SoftTap':
            for i in range(len(sound)):
                t = i / RATE
                sound[i] = .21 * (1-math.exp(-t*1600)) * math.exp(-t*48) * (math.sin(2*math.pi*740*t) + .2*math.sin(2*math.pi*1110*t))
        else:
            for pitch, start in [(76, 0), (79, .13), (84, .26)]:
                offset = int(start * RATE)
                for i, value in enumerate(piano(pitch)):
                    if i+offset >= len(sound): break
                    sound[i+offset] += value * .22
        for i in range(len(sound)):
            sound[i] *= min(1, (len(sound)-1-i) / (RATE*.04))
        pcm = array('h', (round(max(-.95,min(.95,value))*32767) for value in sound))
        if sys.byteorder != 'little': pcm.byteswap()
        with wave.open(str(destination / (name+'.wav')), 'wb') as audio:
            audio.setnchannels(1); audio.setsampwidth(2); audio.setframerate(RATE); audio.writeframes(pcm.tobytes())
        assert max(map(abs,pcm)) > 1000 and pcm[-1] == 0
        print(f'{name}.wav: original synthesized effect, clean tail, no clipping')

if __name__ == '__main__':
    render()
    render_effects()
