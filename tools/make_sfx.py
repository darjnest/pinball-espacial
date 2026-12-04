#!/usr/bin/env python3
"""Genera los efectos de sonido del juego como archivos .wav (sonidos propios).

Solo usa la biblioteca estándar de Python. Cada sonido se arma con piezas
simples, igual que en jsfxr/Bfxr: una onda (cuadrada, seno, sierra o ruido),
un barrido de frecuencia y una envolvente de volumen.

Uso (desde la carpeta del proyecto):
    python3 tools/make_sfx.py

Para reemplazar un sonido por uno hecho en jsfxr, exporta el .wav con el mismo
nombre dentro de assets/sfx/ y Godot lo reimporta solo.
"""
import math
import os
import random
import struct
import wave

RATE = 22050
OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "sfx")
random.seed(1234)  # los ruidos salen siempre iguales


def osc(kind, phase):
    """Una muestra de la onda `kind` en la fase dada (0..1)."""
    p = phase % 1.0
    if kind == "square":
        return 1.0 if p < 0.5 else -1.0
    if kind == "saw":
        return 2.0 * p - 1.0
    if kind == "triangle":
        return 4.0 * abs(p - 0.5) - 1.0
    if kind == "noise":
        return random.uniform(-1.0, 1.0)
    return math.sin(2.0 * math.pi * p)


def tone(duration, f0, f1=None, kind="square", attack=0.005, decay_pow=1.5,
         vibrato_hz=0.0, vibrato_depth=0.0, lowpass=1.0):
    """Barrido de frecuencia f0 -> f1 con envolvente (ataque corto + caída)."""
    f1 = f0 if f1 is None else f1
    n = int(duration * RATE)
    samples = []
    phase = 0.0
    filtered = 0.0
    for i in range(n):
        t = i / n
        freq = f0 * (f1 / f0) ** t  # barrido exponencial: suena más natural
        if vibrato_hz:
            freq *= 1.0 + vibrato_depth * math.sin(2 * math.pi * vibrato_hz * i / RATE)
        phase += freq / RATE
        s = osc(kind, phase)
        # Filtro paso bajo de un polo: suaviza el ruido / las ondas cuadradas.
        filtered += lowpass * (s - filtered)
        env = min(1.0, (i / RATE) / attack) * (1.0 - t) ** decay_pow
        samples.append(filtered * env)
    return samples


def silence(duration):
    return [0.0] * int(duration * RATE)


def mix(*tracks):
    n = max(len(t) for t in tracks)
    return [sum(t[i] for t in tracks if i < len(t)) for i in range(n)]


def notes(freqs, note_len, kind="square", gap=0.0):
    out = []
    for f in freqs:
        out += tone(note_len, f, kind=kind, decay_pow=0.8) + silence(gap)
    return out


def save(name, samples, peak=0.6):
    top = max(1e-9, max(abs(s) for s in samples))
    data = b"".join(struct.pack("<h", int(s / top * peak * 32767)) for s in samples)
    path = os.path.join(OUT_DIR, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data)
    print(f"{path}  ({len(samples) / RATE:.2f} s)")


# Notas (Hz) para melodías cortas.
C4, E4, G4 = 261.6, 329.6, 392.0
C5, E5, G5 = 523.3, 659.3, 784.0
C6, E6, G6 = 1046.5, 1318.5, 1568.0

SOUNDS = {
    # Golpe seco y grave del flipper + "clic" de ruido.
    "flipper": mix(tone(0.07, 150, 80, "square", decay_pow=2.5, lowpass=0.3),
                   tone(0.012, 1, kind="noise", decay_pow=1.0, lowpass=0.6)),
    # "Pop" del bumper: sube de tono rápido.
    "bumper": mix(tone(0.14, 500, 1100, "sine", decay_pow=2.0),
                  tone(0.08, 250, 550, "square", decay_pow=3.0, lowpass=0.25)),
    # Chasquido del slingshot.
    "slingshot": mix(tone(0.05, 1, kind="noise", decay_pow=2.0, lowpass=0.5),
                     tone(0.09, 320, 160, "square", decay_pow=2.0, lowpass=0.3)),
    # Lanzador: soplido de ruido + barrido hacia arriba.
    "launch": mix(tone(0.35, 1, kind="noise", attack=0.05, decay_pow=1.2, lowpass=0.08),
                  tone(0.35, 180, 700, "sine", attack=0.02, decay_pow=1.0)),
    # Blip corto del rollover.
    "rollover": tone(0.06, 1250, 1500, "square", decay_pow=1.5, lowpass=0.35),
    # Multiplicador: arpegio que sube.
    "multiplier": notes([C6, E6, G6], 0.07, "square"),
    # Bonus por completar los rollovers: arpegio más largo.
    "bonus": notes([C5, E5, G5, C6, E6, G6], 0.06, "square"),
    # Agujero de gusano: barrido con vibrato.
    "warp": tone(0.45, 180, 1600, "sine", attack=0.02, decay_pow=0.8, vibrato_hz=18, vibrato_depth=0.08),
    # Portal a la Dimensión Bonus: barrido largo y "tembloroso".
    "portal": mix(tone(0.8, 90, 2200, "triangle", attack=0.05, decay_pow=0.6, vibrato_hz=9, vibrato_depth=0.15),
                  tone(0.8, 1, kind="noise", attack=0.2, decay_pow=0.8, lowpass=0.05)),
    # Escapar de la Dimensión Bonus: fanfarria.
    "escape": notes([G5, C6, E6], 0.08, "square") + tone(0.3, G6, kind="square", decay_pow=1.0),
    # Bola perdida: tono que cae.
    "drain": tone(0.6, 440, 110, "square", attack=0.01, decay_pow=1.0, lowpass=0.2),
    # Nivel completado: fanfarria ascendente más larga.
    "level_up": notes([C5, E5, G5, C6], 0.09, "square") + notes([E6, G6], 0.12, "square")
                + tone(0.45, C6 * 2, kind="square", decay_pow=0.9),
    # Misión nueva: dos tonos que suben, como un aviso de radio.
    "mission_start": notes([E5, B5 := 987.8], 0.08, "triangle", gap=0.04),
    # Misión cumplida: arpegio brillante corto.
    "mission_done": notes([G5, C6, E6, G6], 0.06, "square") + tone(0.25, C6 * 2, kind="triangle", decay_pow=1.0),
    # Ascenso de rango: fanfarria con dos acordes.
    "rank_up": notes([C5, G5, C6], 0.1, "square") + notes([D5 := 587.3, A5 := 880.0, D6 := 1174.7], 0.1, "square")
               + tone(0.6, C6 * 2, kind="square", decay_pow=0.8),
    # Spinner: "clic" muy corto y agudo (suena en cada media vuelta).
    "spinner": tone(0.03, 2400, 1800, "square", decay_pow=3.0, lowpass=0.5),
    # Rampa: zumbido que sube mientras la bola recorre el tubo.
    "ramp": mix(tone(0.7, 220, 880, "saw", attack=0.03, decay_pow=0.7, lowpass=0.12),
                tone(0.7, 330, 1320, "triangle", attack=0.03, decay_pow=0.9)),
    # Fin del juego: tres notas que bajan.
    "game_over": notes([G4, E4], 0.22, "square", gap=0.03) + tone(0.5, C4, kind="square", decay_pow=1.0),
}

def note_freq(semitones_from_a4):
    return 440.0 * 2 ** (semitones_from_a4 / 12.0)


def music_loop():
    """Loop de 8 compases a 120 BPM (16 s): La menor - Fa - Do - Sol, dos veces.

    Tres capas, como en un tracker de chiptune:
    - bajo (onda triangular) en corcheas,
    - arpegio (onda cuadrada suave) en semicorcheas,
    - "hi-hat" de ruido en los contratiempos.
    Se escribe en un solo buffer sumando cada nota en su posición.
    """
    bpm = 120
    beat = 60.0 / bpm
    bars = 8
    total = [0.0] * int(bars * 4 * beat * RATE)

    def add(start_s, samples, gain):
        i0 = int(start_s * RATE)
        for i, v in enumerate(samples):
            if i0 + i < len(total):
                total[i0 + i] += v * gain

    # Acordes: (raíz del bajo, notas del arpegio) en semitonos desde La4.
    chords = [(-24, [0, 3, 7, 12]),    # La menor
              (-28, [-4, 0, 3, 8]),    # Fa mayor
              (-21, [3, 7, 10, 15]),   # Do mayor
              (-26, [-2, 2, 5, 10])]   # Sol mayor
    for bar in range(bars):
        root, arp = chords[bar % 4]
        t0 = bar * 4 * beat
        for k in range(8):  # bajo en corcheas, con octava en los contratiempos
            f = note_freq(root + (12 if k % 2 else 0))
            add(t0 + k * beat / 2, tone(beat / 2 * 0.9, f, kind="triangle", decay_pow=0.6), 0.55)
        for k in range(16):  # arpegio en semicorcheas
            f = note_freq(arp[k % 4] + (12 if (k // 4) % 2 else 0))
            add(t0 + k * beat / 4, tone(beat / 4 * 0.8, f, kind="square", decay_pow=1.4, lowpass=0.18), 0.16)
        for k in range(4):  # hi-hat de ruido en cada contratiempo
            add(t0 + k * beat + beat / 2, tone(0.04, 1, kind="noise", decay_pow=3.0, lowpass=0.7), 0.12)
    return total


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    for name, samples in SOUNDS.items():
        save(name, samples)
    save("music", music_loop(), peak=0.5)
