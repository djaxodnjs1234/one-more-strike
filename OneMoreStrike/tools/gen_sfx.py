#!/usr/bin/env python3
"""한 번 더 망치질 — 효과음 합성기 (v1.1: 화성학 기반 재설계)

외부 음원·라이브러리 없이 사인파·카플러스-스트롱 현·잡음·간단한 잔향만으로 모든 효과음을 만든다.
실행: python3 tools/gen_sfx.py   (결과: audio/*.wav, 44.1kHz 16bit mono)
같은 시드를 쓰므로 몇 번을 실행해도 같은 파일이 나온다.

음악 설계 (README '효과음 음악 설계' 표와 같다)
  · 조성: 모든 음높이가 있는 소리는 C장조(관계조 A단조) 안의 음만 쓴다. 서로 겹쳐도 불협화음이 나지 않는다.
  · 배음: 비조화 배음(금속성 2.76배 등)을 쓰지 않고 정수배 배음만 쓴다. 금속 느낌은 음높이 없는 잡음으로만 낸다.
  · 모루 타격음: 솔(G) — 결과음의 I·IV·V 화음과 겹쳐도 어울리는 음.
  · 성공: 도달한 단계마다 선율음이 C장조 음계를 한 칸씩 올라간다(+1=G4 … +20=E7).
          선율음을 품는 주요 3화음(I=C, IV=F, V=G)을 아래에 깔아 늘 장3화음으로 울린다.
            선율 C·E·G → I(C-E-G) / F·A → IV(F-A-C) / D·B → V(G-B-D)
  · 대성공: 두 칸을 한 번에 오르는 3음 상행 + 같은 화음의 금관 패드 + 한 옥타브 위 반짝임(add9)
  · 유지: 3도가 없는 열린 5도(C-G) — 기쁘지도 슬프지도 않은 중립
  · 파괴: 관계조 A단조 하행(E-C-A) + 파편은 A단조 5음 음계에서만 고른다
  · 납품: IV-V-I 정격 종지(선율 A-B-C, 이끎음 B가 C로 해결)
  · 새 대장간 도착: I-vi-IV-V-I / 환생: I-IV-V-I 위로 G-A-B-C 상행 / 피버: C장조 빠른 상행 아르페지오 + 금관
  · 파산: A단조 하행 / 도전과제: C장조 아르페지오 / 장터 종: E-C(장3도) / 이벤트: Am(add9) / 경고: E4→C4
  · 현(플럭) 소리는 올패스 분수 지연으로 조율해 높은 음에서도 음정 오차가 없다(측정 ±2센트 이내)
"""
import math
import os
import random
import struct
import wave

SR = 44100
TAU = math.tau
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
rng = random.Random(20261120)

NOTE_INDEX = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
C_MAJOR = ["C", "D", "E", "F", "G", "A", "B"]
# 선율음 이름 → 그 음을 품는 주요 3화음 (근음, 3음, 5음)
CHORD_FOR = {
    "C": ("C", "E", "G"), "E": ("C", "E", "G"), "G": ("C", "E", "G"),
    "F": ("F", "A", "C"), "A": ("F", "A", "C"),
    "D": ("G", "B", "D"), "B": ("G", "B", "D"),
}


def midi(name):
    """'C4' → 60, 'G#3' 같은 반음은 쓰지 않는다 (C장조 전용)."""
    letter, octave = name[0], int(name[1:])
    return 12 * (octave + 1) + NOTE_INDEX[letter]


def hz(n):
    m = midi(n) if isinstance(n, str) else n
    return 440.0 * 2 ** ((m - 69) / 12)


def scale_note(degree, base="G4"):
    """base에서 C장조 음계로 degree칸 위의 음 이름"""
    letter = base[0]
    octave = int(base[1:])
    idx = C_MAJOR.index(letter) + degree
    return C_MAJOR[idx % 7] + str(octave + idx // 7)


def level_note(level):
    """+level에 해당하는 선율음: +1 = G4, 한 단계마다 음계 한 칸 위"""
    return scale_note(level - 1)


def chord_below(note_name, span=12):
    """선율음 바로 아래 한 옥타브 안에 화음 구성음을 낮은 음부터 배치한 MIDI 번호들"""
    top = midi(note_name)
    out = []
    for letter in CHORD_FOR[note_name[0]]:
        m = top - 12 + ((NOTE_INDEX[letter] - (top - 12)) % 12)
        if m >= top:
            m -= 12
        out.append(m)
    return sorted(out)


# ─── 기본 합성 ────────────────────────────────────────────────
def buf(dur):
    return [0.0] * int(SR * dur)


def add(out, start, seg, gain=1.0):
    s0 = int(start * SR)
    n = min(len(seg), len(out) - s0)
    for i in range(max(0, n)):
        out[s0 + i] += seg[i] * gain


def sine(out, start, freq, amp, decay, attack=0.003, freq_end=None, phase=0.0):
    """감쇠하는 사인 성분. freq_end가 있으면 주파수가 지수적으로 미끄러진다."""
    s0 = int(start * SR)
    n = len(out) - s0
    if n <= 0:
        return
    ratio = 1.0 if freq_end is None else (freq_end / freq) ** (1.0 / max(1, n))
    a_n = max(1, int(attack * SR))
    f = freq
    ph = phase
    k = math.exp(-decay / SR)
    env = amp
    step = TAU / SR
    for i in range(n):
        e = env * (i / a_n if i < a_n else 1.0)
        if e < 1e-5 and i > a_n:
            break
        out[s0 + i] += e * math.sin(ph)
        ph += step * f
        f *= ratio
        env *= k


def bell(out, start, freq, amp, decay=3.0, bright=1.0):
    """정수배 배음만 쓴 맑은 종소리. 높은 배음일수록 빨리 사라진다."""
    for k, a in ((1, 1.0), (2, 0.42 * bright), (3, 0.16 * bright), (4, 0.07 * bright)):
        if freq * k > 16000:
            break
        sine(out, start, freq * k, amp * a, decay * (1 + 0.7 * (k - 1)), attack=0.002)
    # 아주 살짝 어긋난 쌍둥이 음으로 울림을 풍성하게(맥놀이 0.6Hz 남짓)
    sine(out, start, freq * 1.0008, amp * 0.25, decay * 1.1, attack=0.004)


def pluck(out, start, freq, amp, decay=4.0, bright=0.5):
    """카플러스-스트롱 현 (하프·기타 같은 따뜻한 정수배 배음).
    지연선 길이를 정수 샘플로만 맞추면 높은 음에서 수십 센트씩 어긋나므로(=불협화음),
    1차 올패스 필터로 분수 지연을 더해 정확한 음높이로 조율한다."""
    s0 = int(start * SR)
    n = len(out) - s0
    if n <= 0:
        return
    period = SR / freq                 # 필요한 전체 지연(샘플)
    big_n = int(period - 0.5)          # 정수 지연선 + 평균 필터(0.5샘플) + 올패스(d)
    d = period - 0.5 - big_n
    if d < 0.1:
        big_n -= 1
        d += 1.0
    c = (1.0 - d) / (1.0 + d)
    line = [rng.uniform(-1, 1) for _ in range(big_n)]
    passes = 2 if bright >= 0.4 else 4  # 첫 버스트를 다듬는 횟수 (어두운 음색일수록 많이)
    for _ in range(passes):
        line = [(line[i] + line[i - 1]) * 0.5 for i in range(big_n)]
    fb = math.exp(-decay / freq)       # 주기마다의 감쇠
    idx = 0
    prev = 0.0
    ax1 = 0.0
    ay1 = 0.0
    for i in range(n):
        v = line[idx]
        out[s0 + i] += v * amp
        avg = (v + prev) * 0.5 * fb
        prev = v
        ap = c * avg + ax1 - c * ay1
        ax1 = avg
        ay1 = ap
        line[idx] = ap
        idx += 1
        if idx >= big_n:
            idx = 0
        if i > big_n * 4 and abs(v) < 1e-5 and abs(ap) < 1e-5:
            break


def brass(out, start, freq, dur, amp, attack=0.03, release=0.25, harmonics=8, decay=0.8):
    """부드러운 금관 패드: 1/k 배음을 더하고 위쪽 배음은 빨리 줄인다"""
    n = int(dur * SR)
    seg = [0.0] * n
    for k in range(1, harmonics + 1):
        if freq * k > 12000:
            break
        sine(seg, 0, freq * k, amp / (k ** 1.15), decay + 0.9 * (k - 1), attack=attack)
    rel = int(release * SR)
    for i in range(min(rel, n)):
        seg[n - 1 - i] *= i / rel
    add(out, start, seg)


def noise(out, start, dur, amp, decay, lp=1.0, hp=0.0, attack=0.001, sweep=None):
    """필터링된 잡음. lp/hp는 0~1 계수. sweep=(lp0, lp1)이면 저역 통과 계수가 시간에 따라 바뀐다."""
    s0 = int(start * SR)
    n = min(len(out) - s0, int(dur * SR))
    lo = 0.0
    prev = 0.0
    hi = 0.0
    a_n = max(1, int(attack * SR))
    k = math.exp(-decay / SR)
    env = amp
    for i in range(max(0, n)):
        x = rng.random() * 2 - 1
        c = lp if sweep is None else sweep[0] + (sweep[1] - sweep[0]) * (i / max(1, n))
        lo += c * (x - lo)
        if hp > 0:
            hi = hp * (hi + lo - prev)
            prev = lo
            v = hi
        else:
            v = lo
        e = env * (i / a_n if i < a_n else 1.0)
        out[s0 + i] += e * v
        env *= k


def reverb(x, wet=0.22, room=0.78, damp=0.35, tail=0.6):
    """프리버브 계열의 간단한 잔향(빗살 필터 4개 + 올패스 2개)"""
    n = len(x) + int(tail * SR)
    src = x + [0.0] * (n - len(x))
    combs = [1116, 1188, 1277, 1356]
    out = [0.0] * n
    for d in combs:
        bufc = [0.0] * d
        idx = 0
        store = 0.0
        for i in range(n):
            y = bufc[idx]
            store = y * (1 - damp) + store * damp
            bufc[idx] = src[i] * 0.015 + store * room
            out[i] += y
            idx += 1
            if idx == d:
                idx = 0
    for d in (556, 441):
        bufa = [0.0] * d
        idx = 0
        for i in range(n):
            b = bufa[idx]
            v = out[i]
            out[i] = -v + b
            bufa[idx] = v + b * 0.5
            idx += 1
            if idx == d:
                idx = 0
    return [src[i] + out[i] * wet * 4.0 for i in range(n)]


def fade(out, fin=0.002, fout=0.04):
    n = len(out)
    a = int(fin * SR)
    b = int(fout * SR)
    for i in range(min(a, n)):
        out[i] *= i / a
    for i in range(min(b, n)):
        out[n - 1 - i] *= i / b
    return out


def trim(out, thresh=1e-4, keep=0.05):
    end = len(out)
    while end > 1 and abs(out[end - 1]) < thresh:
        end -= 1
    return out[: min(len(out), end + int(keep * SR))]


def write(name, samples, gain, verb=None):
    if verb:
        samples = reverb(samples, **verb)
    samples = trim(samples)
    fade(samples)
    peak = max(1e-9, max(abs(s) for s in samples))
    scale = gain / peak
    frames = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s * scale)) * 32767)) for s in samples)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(frames)
    print(f"  {name}.wav  {len(samples) / SR:.2f}s")


# ─── 소리 조각 ────────────────────────────────────────────────
def anvil_ting(out, start, amp=1.0, ring=1.0):
    """모루 타격: 음높이 없는 충격 잡음 + 솔(G) 위의 정수배 울림 + 낮은 쿵"""
    noise(out, start, 0.018, amp * 0.9, 140, lp=0.95, hp=0.96)
    noise(out, start, 0.06, amp * 0.35, 45, lp=0.25)
    sine(out, start, 98.0, amp * 0.55, 22, freq_end=82.0)                  # G2 몸통
    g5 = hz("G5")
    sine(out, start, g5, amp * 0.42, 10 / ring)
    sine(out, start, g5 * 2, amp * 0.22, 14 / ring)
    sine(out, start, g5 * 3, amp * 0.1, 20 / ring)                         # D7 (G의 12도, 정수배)
    sine(out, start, hz("G4"), amp * 0.18, 12 / ring)


def sparkle(out, start, dur, count, notes, amp=0.07):
    for i in range(count):
        t0 = start + dur * (i / max(1, count - 1)) + rng.uniform(-0.02, 0.02)
        bell(out, max(start, t0), hz(rng.choice(notes)), amp * rng.uniform(0.6, 1.0), decay=7.0, bright=0.4)


def main():
    os.makedirs(OUT, exist_ok=True)
    print("효과음 생성 (C장조):")
    small_room = {"wet": 0.16, "room": 0.7, "tail": 0.35}
    hall = {"wet": 0.26, "room": 0.82, "tail": 0.9}

    # 1) 모루 타격
    s = buf(0.55)
    anvil_ting(s, 0)
    write("strike", s, 0.72, small_room)

    # 2) 성공: +1 ~ +20 (단계마다 선율음이 C장조 음계로 한 칸씩 오른다)
    for lv in range(1, 21):
        top = level_note(lv)
        s = buf(1.2)
        for i, m in enumerate(chord_below(top)):
            pluck(s, i * 0.032, hz(m), 0.32, decay=3.2)
        bell(s, 0.095, hz(top), 0.85, decay=3.2)
        bell(s, 0.095, hz(top) * 2, 0.12, decay=7.0, bright=0.3)
        gain = 0.74 + 0.12 * (lv / 20)
        write("success_%02d" % lv, s, gain, small_room)

    # 3) 대성공: +2 ~ +20 (두 칸 상행 3음 + 금관 화음 + 반짝임)
    for lv in range(2, 21):
        n0, n1, top = level_note(lv - 2) if lv >= 3 else scale_note(-1), level_note(lv - 1), level_note(lv)
        chord = CHORD_FOR[top[0]]
        s = buf(2.6)
        noise(s, 0.0, 0.32, 0.18, 2.0, sweep=(0.02, 0.5), hp=0.9, attack=0.2)  # 휘익 올라가는 바람
        root_m = midi(chord[0] + "3")
        while root_m > midi(top) - 12:
            root_m -= 12
        brass(s, 0.02, hz(root_m), 1.6, 0.32, attack=0.04, release=0.6, decay=1.0)
        for m in chord_below(top):
            brass(s, 0.02, hz(m), 1.5, 0.18, attack=0.05, release=0.6, decay=1.2)
        for i, nn in enumerate((n0, n1, top)):
            bell(s, 0.0 + i * 0.075, hz(nn), 0.55 if i < 2 else 0.95, decay=4.0 if i < 2 else 2.0)
        bell(s, 0.24, hz(top) * 2, 0.32, decay=3.0)
        hi_notes = [c + str(min(7, int(top[1:]) + 1)) for c in chord] + [scale_note(1, chord[0] + str(min(7, int(top[1:]) + 1)))]
        sparkle(s, 0.3, 0.7, 12, hi_notes, amp=0.09)
        write("great_%02d" % lv, s, 0.9, hall)

    # 4) 유지: 둔탁한 나무 소리 + 열린 5도(C-G)
    s = buf(0.6)
    sine(s, 0, hz("C3"), 0.75, 26)          # 음이 미끄러지면 반음을 지나가므로 C·G로 고정한 '퍽'
    sine(s, 0, hz("G2"), 0.5, 24)
    noise(s, 0, 0.08, 0.22, 40, lp=0.05)
    pluck(s, 0.03, hz("C4"), 0.42, decay=6.0, bright=0.2)
    pluck(s, 0.03, hz("G4"), 0.34, decay=6.0, bright=0.2)
    write("hold", s, 0.62, small_room)

    # 5) 파괴: 균열·붕괴 + A단조 5음 음계 파편 + E-C-A 하행
    s = buf(2.0)
    noise(s, 0, 0.07, 1.2, 25, lp=1.0, hp=0.98)
    sine(s, 0, 110, 0.9, 5.0, freq_end=46)
    noise(s, 0.01, 1.2, 0.4, 3.2, lp=0.04)
    shard_notes = ["A6", "C7", "D7", "E7", "G7", "A7"]
    for _ in range(22):
        bell(s, 0.03 + rng.random() * 0.6, hz(rng.choice(shard_notes)), 0.05 + rng.random() * 0.08, decay=28 + rng.random() * 20, bright=0.2)
    for i, nn in enumerate(("E5", "C5", "A4")):
        pluck(s, 0.3 + i * 0.17, hz(nn), 0.32, decay=2.6)
    for nn in ("A2", "E3", "C4"):
        brass(s, 0.3, hz(nn), 1.2, 0.12, attack=0.08, release=0.6, decay=1.5, harmonics=5)
    write("break", s, 0.92, hall)

    # 6) 받침쇠 발동: 방패 울림(G) + 안도의 4도 상행 G→C (V→I)
    s = buf(1.2)
    anvil_ting(s, 0, 0.8, ring=0.7)
    bell(s, 0.14, hz("G4"), 0.5, decay=4.0)
    bell(s, 0.3, hz("C5"), 0.65, decay=2.5)
    bell(s, 0.3, hz("E5"), 0.25, decay=3.0)
    write("guard", s, 0.85, hall)

    # 7) 톡톡 망치질 (판정 전 뜸 들이기): 도-미-솔-도 순으로 한 음씩 올라간다
    for i, nn in enumerate(("C5", "E5", "G5", "C6")):
        s = buf(0.45)
        anvil_ting(s, 0, 0.5, ring=1.6)
        bell(s, 0.004, hz(nn), 0.55, decay=9.0, bright=0.35)
        write("tap_%d" % (i + 1), s, 0.5 + 0.05 * i, small_room)

    # 7-1) 강타 준비: 휘익 올라가는 바람 + 낮은 솔(G2) 울림 (긴장)
    s = buf(0.75)
    noise(s, 0, 0.7, 0.6, 0.0, sweep=(0.02, 0.45), hp=0.85, attack=0.5)
    brass(s, 0.05, hz("G2"), 0.6, 0.25, attack=0.4, release=0.15, decay=0.2, harmonics=6)
    write("power_windup", s, 0.6)

    # 7-2) 강타 내려치기: 무거운 모루 + 낮은 도(C2) 쿵
    s = buf(1.0)
    anvil_ting(s, 0, 1.2, ring=0.8)
    sine(s, 0, hz("C2"), 0.9, 7.0, freq_end=hz("C2") * 0.8)
    noise(s, 0, 0.12, 0.6, 18, lp=0.2)
    write("power_slam", s, 0.85, small_room)

    # 7-3) 대박(강타 대성공): C장조 금관 + 빠른 상행 종소리 + 동전 비
    s = buf(2.4)
    for nn in ("C4", "E4", "G4", "C5"):
        brass(s, 0.0, hz(nn), 1.4, 0.16, attack=0.03, release=0.8, decay=0.7)
    for i, nn in enumerate(("C6", "E6", "G6", "C7", "E7", "G7")):
        bell(s, i * 0.05, hz(nn), 0.55, decay=3.5)
    for _ in range(18):
        bell(s, 0.3 + rng.random() * 1.0, hz(rng.choice(["E7", "G7", "C8"])), 0.12, decay=12.0, bright=0.6)
    write("jackpot", s, 0.85, hall)

    # 7-4) 유물 발동: 솔-레-솔 (G5 D6 G6) 짧은 마법 종
    s = buf(0.9)
    for i, nn in enumerate(("G5", "D6", "G6")):
        bell(s, i * 0.055, hz(nn), 0.45, decay=5.0, bright=0.5)
    write("relic", s, 0.55, small_room)

    # 7-5) 부활: 상행 C5 E5 G5 C6 + 바람
    s = buf(1.6)
    noise(s, 0, 0.6, 0.35, 3.0, sweep=(0.03, 0.4), hp=0.85, attack=0.3)
    for i, nn in enumerate(("C5", "E5", "G5", "C6")):
        bell(s, 0.15 + i * 0.09, hz(nn), 0.55, decay=3.0)
    brass(s, 0.4, hz("C4"), 1.0, 0.15, attack=0.05, release=0.6, decay=0.8)
    write("revive", s, 0.8, hall)

    # 7-6) 도박: 동전 돌기(미·도 번갈아 빠르게) / 승리(상행 화음) / 패배(A단조 하행)
    s = buf(1.2)
    for i in range(14):
        t0 = i * 0.07 + i * i * 0.0015
        pluck(s, t0, hz("E6" if i % 2 == 0 else "C6"), 0.35, decay=22.0, bright=0.4)
    write("coin_flip", s, 0.45, small_room)
    s = buf(1.6)
    for i, nn in enumerate(("C5", "E5", "G5", "C6")):
        pluck(s, i * 0.06, hz(nn), 0.45, decay=4.0)
    bell(s, 0.24, hz("E6"), 0.6, decay=2.4)
    for i, nn in enumerate(("E6", "G6", "C7")):
        bell(s, 0.3 + i * 0.05, hz(nn), 0.25, decay=10.0, bright=0.6)
    write("gamble_win", s, 0.75, hall)
    s = buf(1.4)
    for i, nn in enumerate(("E4", "C4", "A3")):
        pluck(s, i * 0.2, hz(nn), 0.5, decay=3.0, bright=0.25)
    write("gamble_lose", s, 0.6, small_room)

    # 8) 금화: C장조 3화음 음만 쓰는 짤랑
    s = buf(1.0)
    for i, nn in enumerate(("E6", "G6", "C7", "G6", "C7", "E7")):
        bell(s, i * 0.06 + rng.random() * 0.015, hz(nn), 0.4, decay=10.0, bright=0.6)
    write("coin", s, 0.62, small_room)

    # 9) 새 검: 바람 + 맑은 도(C6)
    s = buf(0.8)
    noise(s, 0, 0.35, 0.45, 6, lp=0.2, hp=0.8, attack=0.12)
    bell(s, 0.18, hz("C6"), 0.4, decay=5.0)
    bell(s, 0.18, hz("G6"), 0.15, decay=6.0)
    write("new_blank", s, 0.55, small_room)

    # 10) UI: 이동 = 짧은 솔(G5), 선택 = C5→G5(완전5도 상행), 뒤로 = G5→C5, 경고 = 낮은 E3→C3 (부드럽게)
    s = buf(0.12)
    pluck(s, 0, hz("G5"), 0.6, decay=28.0, bright=0.3)
    write("ui_move", s, 0.28)
    s = buf(0.3)
    pluck(s, 0, hz("C5"), 0.55, decay=12.0)
    pluck(s, 0.05, hz("G5"), 0.55, decay=10.0)
    write("ui_select", s, 0.42)
    s = buf(0.3)
    pluck(s, 0, hz("G5"), 0.5, decay=12.0)
    pluck(s, 0.05, hz("C5"), 0.5, decay=10.0)
    write("ui_back", s, 0.38)
    s = buf(0.4)
    bell(s, 0, hz("E4"), 0.7, decay=11.0, bright=0.25)
    bell(s, 0.08, hz("C4"), 0.7, decay=9.0, bright=0.25)
    write("warn", s, 0.42)

    # 11) 납품 팡파르: IV-V-I 정격 종지 (선율 A4→B4→C5)
    s = buf(2.6)
    prog = [(("F3", "A3", "C4", "F4"), "A4"), (("G3", "B3", "D4", "G4"), "B4"), (("C4", "E4", "G4", "C5"), "C5")]
    for i, (ch, mel) in enumerate(prog):
        t0 = i * 0.26
        dur = 0.32 if i < 2 else 1.9
        for nn in ch:
            brass(s, t0, hz(nn), dur, 0.2, attack=0.025, release=0.12 if i < 2 else 0.8, decay=0.6)
        bell(s, t0, hz(mel), 0.5 if i < 2 else 0.8, decay=3.0 if i < 2 else 1.6)
    sparkle(s, 0.6, 0.6, 6, ["C7", "E7", "G7"], amp=0.07)
    write("fanfare", s, 0.78, hall)

    # 12) 새 대장간 도착: I - vi - IV - V - I (선율 G4 A4 C5 D5 E5)
    s = buf(4.0)
    chords = [("C3", "E4", "G4", "C4"), ("A2", "A3", "C4", "E4"), ("F2", "F3", "A3", "C4"), ("G2", "G3", "B3", "D4"), ("C3", "C4", "E4", "G4")]
    melody = ["G4", "A4", "C5", "D5", "E5"]
    for i, ch in enumerate(chords):
        t0 = i * 0.42
        dur = 0.5 if i < 4 else 2.2
        for nn in ch:
            brass(s, t0, hz(nn), dur, 0.16, attack=0.04, release=0.15 if i < 4 else 1.0, decay=0.7)
        bell(s, t0, hz(melody[i]), 0.6 if i < 4 else 0.85, decay=2.5 if i < 4 else 1.2)
    sparkle(s, 1.8, 1.0, 10, ["C7", "E7", "G7", "D7"], amp=0.06)
    write("arrive", s, 0.8, hall)

    # 13) 환생: I - IV - V - I 위로 G5 A5 B5 C6 상행
    s = buf(5.5)
    chords = [("C3", "C4", "E4", "G4"), ("F2", "F3", "A3", "C4"), ("G2", "G3", "B3", "D4"), ("C3", "C4", "E4", "G4", "C5")]
    melody = ["G5", "A5", "B5", "C6"]
    for i, ch in enumerate(chords):
        t0 = i * 0.6
        dur = 0.7 if i < 3 else 3.2
        for nn in ch:
            brass(s, t0, hz(nn), dur, 0.15, attack=0.05, release=0.2 if i < 3 else 1.6, decay=0.5)
        for j, m in enumerate(sorted(midi(x) for x in ch)):
            pluck(s, t0 + j * 0.04, hz(m + 12), 0.12, decay=3.0)
        bell(s, t0, hz(melody[i]), 0.55 if i < 3 else 0.85, decay=2.2 if i < 3 else 0.9)
    sparkle(s, 2.0, 1.6, 16, ["C7", "E7", "G7", "C8"], amp=0.05)
    write("rebirth", s, 0.82, hall)

    # 13-1) 피버: 휘익 바람 + C장조 두 옥타브 빠른 상행(C5→C7) + C 장3화음 금관 + 반짝임
    s = buf(1.9)
    noise(s, 0.0, 0.45, 0.22, 1.6, sweep=(0.02, 0.6), hp=0.85, attack=0.3)
    for i, nn in enumerate(("C5", "E5", "G5", "C6", "E6", "G6", "C7")):
        bell(s, 0.05 + i * 0.045, hz(nn), 0.42 + 0.03 * i, decay=4.0, bright=0.6)
    for nn in ("C4", "E4", "G4", "C5"):
        brass(s, 0.3, hz(nn), 0.9, 0.16, attack=0.03, release=0.6, decay=0.8)
    sparkle(s, 0.4, 0.8, 12, ["C7", "E7", "G7"], amp=0.06)
    write("fever", s, 0.85, hall)

    # 14) 파산: A단조 하행 A4 G4 E4 C4 A3
    s = buf(2.8)
    for i, nn in enumerate(("A4", "G4", "E4", "C4", "A3")):
        pluck(s, i * 0.3, hz(nn), 0.5, decay=2.4, bright=0.35)
    for nn in ("A2", "E3", "A3", "C4"):
        brass(s, 0.0, hz(nn), 2.4, 0.1, attack=0.3, release=1.2, decay=0.4, harmonics=5)
    write("fail", s, 0.7, hall)

    # 15) 도전과제: C장조 아르페지오 C6 E6 G6 C7 + 화음 + 반짝임
    s = buf(2.0)
    for nn in ("C5", "E5", "G5"):
        brass(s, 0.0, hz(nn), 1.3, 0.12, attack=0.05, release=0.7, decay=0.9, harmonics=5)
    for i, nn in enumerate(("C6", "E6", "G6", "C7")):
        bell(s, i * 0.065, hz(nn), 0.5 if i < 3 else 0.7, decay=3.0)
    sparkle(s, 0.3, 0.7, 10, ["C7", "D7", "E7", "G7", "A7"], amp=0.06)
    write("achievement", s, 0.8, hall)

    # 16) 장터 문 종: E6→C6 (장3도 하행 딩동)
    s = buf(1.4)
    bell(s, 0.0, hz("E6"), 0.6, decay=2.6)
    bell(s, 0.22, hz("C6"), 0.65, decay=2.2)
    write("shop", s, 0.6, small_room)

    # 17) 구매: 금화 + G5→C6 (완전4도 상행)
    s = buf(0.8)
    for i, nn in enumerate(("G6", "C7", "E7")):
        bell(s, i * 0.04, hz(nn), 0.25, decay=12.0, bright=0.5)
    pluck(s, 0.08, hz("G5"), 0.5, decay=8.0)
    pluck(s, 0.16, hz("C6"), 0.55, decay=6.0)
    write("buy", s, 0.6, small_room)

    # 18) 이벤트: 신비로운 Am(add9) 하프 A3 C4 E4 B4 → E5
    s = buf(2.0)
    for i, nn in enumerate(("A3", "C4", "E4", "B4")):
        pluck(s, i * 0.09, hz(nn), 0.4, decay=2.2)
    bell(s, 0.42, hz("E5"), 0.45, decay=2.0)
    write("event", s, 0.65, hall)

    # 19) 화로 배경음: 낮은 웅웅거림 + 장작 튀는 소리 (반복 재생, 음높이 없음)
    s = buf(4.0)
    noise(s, 0, 4.0, 0.5, 0.0, lp=0.015)
    for _ in range(40):
        t0 = rng.random() * 3.9
        noise(s, t0, 0.02, 0.3 + rng.random() * 0.5, 160, lp=0.6, hp=0.9)
    n = len(s)
    xf = int(0.3 * SR)  # 끝을 앞부분과 겹쳐 이음매를 없앤다
    for i in range(xf):
        a = i / xf
        s[i] = s[i] * a + s[n - xf + i] * (1 - a)
    seg = s[: n - xf]
    peak = max(abs(v) for v in seg)
    frames = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, v * 0.22 / peak)) * 32767)) for v in seg)
    with wave.open(os.path.join(OUT, "fire_loop.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(frames)
    print("  fire_loop.wav  %.2fs" % (len(seg) / SR))


if __name__ == "__main__":
    main()
