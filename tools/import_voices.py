"""Copia as falas escolhidas do pacote "Dublagem PT-BR" para assets/voice/<grupo>_<n>.wav.

Uso: python tools/import_voices.py "F:/Downloads/Dublagem PT-BR/sound"

Converte para WAV 16 bits mono 22050 Hz, corta o silencio das pontas e nivela o volume
(cada fala fica com o mesmo pico, para nenhuma gritar mais alto que as outras).
O jogo toca um arquivo sorteado do grupo (scripts/autoload/sfx.gd, VOICE_GROUPS).
"""
import os
import sys
import wave

import numpy as np

GROUPS = {
    "go": ["radio/go", "radio/letsgo", "radio/moveout", "radio/locknload", "bot/alright_lets_do_this"],
    "planted": ["radio/bombpl"],
    "defused": ["radio/bombdef"],
    "enemy_down": ["radio/enemydown", "bot/got_him", "bot/took_him_out", "bot/hes_down", "bot/enemy_down",
                   "bot/killed_him", "bot/took_him_down", "bot/dropped_him"],
    "one_left": ["bot/theres_one_left", "bot/one_guy_left", "bot/one_guy"],
    "fire_in_hole": ["radio/ct_fireinhole"],
    "blind": ["bot/im_blind", "bot/my_eyes", "bot/i_cant_see", "bot/ive_been_blinded"],
    "on_fire": ["bot/i_am_on_fire"],
    "pain": ["bot/pain2", "bot/pain4", "bot/pain5", "bot/pain9", "bot/pain10", "bot/ouch", "bot/ow"],
    "time_low": ["bot/time_is_running_out", "bot/theres_not_much_time_left"],
    "win": ["bot/good_job_team", "bot/nice_work_team", "bot/we_owned_them", "bot/yesss", "bot/well_done"],
    "lose": ["bot/aww_man", "bot/oh_man", "bot/aw_hell", "bot/oh_no"],
    "fallback": ["radio/fallback"],
    "regroup": ["radio/regroup"],
    "on_my_way": ["bot/on_my_way", "bot/on_my_way2", "bot/be_right_there"],
    "guard_bomb": ["bot/im_going_to_guard_the_bomb", "bot/im_going_to_watch_the_bomb"],
}
RATE = 22050


def read(path):
    with wave.open(path) as w:
        ch, sw, sr, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        raw = w.readframes(n)
    if sw == 1:
        a = (np.frombuffer(raw, np.uint8).astype(np.float32) - 128.0) / 128.0
    elif sw == 2:
        a = np.frombuffer(raw, "<i2").astype(np.float32) / 32768.0
    else:
        raise ValueError("%s: %d bytes por amostra" % (path, sw))
    a = a.reshape(-1, ch).mean(1)
    if sr != RATE:
        t = np.arange(int(len(a) * RATE / sr)) * sr / RATE
        a = np.interp(t, np.arange(len(a)), a)
    return a


def clean(a):
    a = a - a.mean()
    env = np.convolve(np.abs(a), np.ones(220) / 220, "same")
    on = np.nonzero(env > 0.02 * env.max())[0]
    if len(on):
        a = a[max(on[0] - 300, 0):min(on[-1] + 1500, len(a))]
    a = a / max(np.abs(a).max(), 1e-6) * 0.85
    fade = min(200, len(a) // 4)
    a[:fade] *= np.linspace(0, 1, fade)
    a[-fade:] *= np.linspace(1, 0, fade)
    return a


def main(src, dst):
    os.makedirs(dst, exist_ok=True)
    for f in os.listdir(dst):
        if f.endswith(".wav"):
            os.remove(os.path.join(dst, f))
    total = 0
    for group, files in GROUPS.items():
        for i, rel in enumerate(files):
            a = clean(read(os.path.join(src, rel + ".wav")))
            out = os.path.join(dst, "%s_%d.wav" % (group, i))
            with wave.open(out, "wb") as w:
                w.setnchannels(1)
                w.setsampwidth(2)
                w.setframerate(RATE)
                w.writeframes((a * 32767).astype("<i2").tobytes())
            total += 1
    print("%d falas em %s" % (total, dst))


if __name__ == "__main__":
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    main(sys.argv[1], os.path.join(here, "assets", "voice"))
