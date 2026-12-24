"""Bake the voices that need a throat: people jumping aside or getting wet, and the cat.

Each voice is a buzzing source heard through moving mouth resonances, which is what
makes a sound read as "whoa" or "meow" rather than as a tone sliding up and down.
Harmonics are summed one by one, so nothing folds back above the sample rate.
Needs numpy. Mono PCM at 22.05 kHz; every take is repeatable.
"""
from pathlib import Path
import wave
import numpy as np

RATE = 22050
OUT = Path(__file__).resolve().parents[1] / 'assets/audio/town'
# First three resonances of a grown-up's mouth, in Hz.
MOUTH = {
    'u': (330, 850, 2300), 'o': (480, 880, 2450), 'a': (780, 1220, 2600), 'e': (520, 1850, 2550),
    'i': (310, 2300, 3000), 'm': (250, 1050, 2200), 'ae': (700, 1700, 2500),
}

def curve(points, t):
    """Smooth path through (time, value) points."""
    xs, ys = zip(*points)
    i = np.clip(np.searchsorted(xs, t, side='right')-1, 0, len(xs)-2)
    x0, x1 = np.take(xs, i), np.take(xs, i+1)
    u = np.clip((t-x0)/np.maximum(x1-x0, 1e-6), 0, 1)
    u = u*u*(3-2*u)
    return np.take(ys, i)*(1-u)+np.take(ys, i+1)*u

def slow_noise(rng, n, rate):
    """A gentle random wander, about `rate` changes a second."""
    count = max(4, int(n/RATE*rate)+3)
    return np.interp(np.linspace(0, count-1, n), np.arange(count), rng.normal(size=count))

def voice(rng, seconds, pitch, mouth, loud, size=1.0, breath=.05, tilt=1.25, width=1.0, rough=0.0):
    n = round(seconds*RATE); t = np.arange(n)/RATE
    f0 = curve(pitch, t)*(1+.010*slow_noise(rng, n, 24)+.012*np.sin(2*np.pi*5.6*t+rng.uniform(0, 6)))
    formants = [curve([(at, MOUTH[v][k]*size) for at, v in mouth], t) for k in range(3)]
    phase = 2*np.pi*np.cumsum(f0)/RATE
    amount = curve(loud, t)*(1+.05*slow_noise(rng, n, 30))
    if rough: amount = amount*(1-rough*(.5+.5*np.sin(2*np.pi*26*t)))
    def heard(f):
        total = 0
        for centre, gain, band in zip(formants, (1.0, .62, .26), (95, 130, 210)):
            total = total+gain/np.sqrt(1+((f-centre)/(band*width*size*.75))**2)
        return total
    y = np.zeros(n)
    for k in range(1, int(9500/min(p for _, p in pitch))+1):
        f = f0*k
        fade = np.clip((8200-f)/1800, 0, 1)
        if not fade.any(): break
        y += np.sin(phase*k+.35*k*k % 6.28)*heard(f)*fade/k**tilt
    # Breath passes through the same mouth: shape noise frame by frame.
    hiss = np.zeros(n+512); window = np.hanning(512); freq = np.fft.rfftfreq(512, 1/RATE)
    noise = rng.normal(size=n+512)
    for start in range(0, n, 128):
        at = min(start, n-1)
        shape = sum(g/np.sqrt(1+((freq-c[at])/(b*1.6))**2) for c, g, b in zip(formants, (.5, .8, .7), (160, 220, 380)))
        hiss[start:start+512] += np.fft.irfft(np.fft.rfft(noise[start:start+512]*window)*shape, 512)*window
    y = y/np.max(np.abs(y))+hiss[:n]/np.max(np.abs(hiss))*breath*1.7
    return y*amount

def scuff(rng, seconds, at, long, strength):
    """Two quick soft shoe steps on paving."""
    n = round(seconds*RATE); y = np.zeros(n)
    freq = np.fft.rfftfreq(n, 1/RATE)
    grit = np.fft.irfft(np.fft.rfft(rng.normal(size=n))*np.exp(-((freq-1500)/1100)**2), n)
    thud = np.fft.irfft(np.fft.rfft(rng.normal(size=n))*np.exp(-((freq-140)/90)**2), n)
    t = np.arange(n)/RATE
    for k, begin in enumerate(at):
        age = t-begin
        env = np.where(age > 0, np.clip(age/.012, 0, 1)*np.exp(-np.maximum(age, 0)/long), 0)
        y += (grit/np.abs(grit).max()*.45+thud/np.abs(thud).max()*1.0)*env*(1-.25*k)
    return y*strength

def place(total, *parts):
    n = round(total*RATE); y = np.zeros(n)
    for begin, part in parts:
        i = round(begin*RATE); part = part[:n-i]; y[i:i+len(part)] += part
    return y

def dodge(v, rng):
    # Six neighbours of different ages, each with their own little yelp.
    if v == 0:    # "Whoop!"
        a = voice(rng, .30, [(0, 190), (.13, 330), (.22, 300), (.30, 250)], [(0, 'u'), (.09, 'u'), (.17, 'o'), (.24, 'u')], [(0, 0), (.03, .8), (.15, 1), (.215, .9), (.245, 0), (.30, 0)], 1.08)
    elif v == 1:  # "Oh!"
        a = voice(rng, .32, [(0, 150), (.05, 205), (.16, 175), (.32, 118)], [(0, 'a'), (.08, 'o'), (.32, 'u')], [(0, 0), (.018, 1), (.12, .85), (.32, 0)], .97, .07)
    elif v == 2:  # "Eek!"
        a = voice(rng, .27, [(0, 430), (.07, 610), (.20, 560), (.27, 500)], [(0, 'e'), (.05, 'i'), (.27, 'i')], [(0, 0), (.02, .8), (.16, .9), (.215, .5), (.235, 0), (.27, 0)], 1.18, .06, 1.5)
    elif v == 3:  # "Hup!"
        a = voice(rng, .24, [(0, 125), (.05, 185), (.15, 165), (.24, 140)], [(0, 'a'), (.10, 'a'), (.16, 'o')], [(0, .0), (.03, .35), (.055, 1), (.135, .9), (.155, 0), (.24, 0)], .94, .22)
    elif v == 4:  # "Wah-ah!"
        a = voice(rng, .42, [(0, 235), (.09, 370), (.19, 290), (.27, 350), (.42, 225)], [(0, 'u'), (.08, 'a'), (.20, 'ae'), (.42, 'a')], [(0, 0), (.03, .7), (.10, 1), (.19, .35), (.25, .9), (.42, 0)], 1.10)
    else:         # "Oop-sie"
        a = voice(rng, .46, [(0, 250), (.08, 330), (.16, 300), (.24, 395), (.33, 345), (.46, 280)], [(0, 'u'), (.15, 'u'), (.22, 'i'), (.46, 'i')], [(0, 0), (.02, 1), (.12, .85), (.145, 0), (.20, 0), (.25, .75), (.34, .6), (.46, 0)], 1.12)
        s = rng.normal(size=round(.09*RATE)); s = np.diff(s, prepend=0)*np.hanning(len(s))
        a = place(.46, (0, a), (.14, s/np.abs(s).max()*.16))
    first = (.10, .125, .09, .07, .15, .16)[v]
    return place(.62, (0, a), (0, scuff(rng, .62, (first, first+.115), .035, .34)))

def whoa(v, rng):
    size, base = ((1.0, 150), (1.12, 235), (.95, 125), (1.18, 300), (1.08, 215), (1.0, 165))[v]
    if v in (3, 4):  # a wet, laughing gasp: "Ah-ha!"
        a = voice(rng, .50, [(0, base*1.1), (.07, base*1.45), (.15, base*1.2), (.26, base*1.55), (.50, base*.95)], [(0, 'ae'), (.15, 'a'), (.50, 'ae')], [(0, 0), (.03, 1), (.10, .8), (.15, .05), (.20, .15), (.25, 1), (.50, 0)], size, .16)
        return a
    long = (.56, .60, .52, 0, 0, .66)[v]
    return voice(rng, long, [(0, base), (long*.36, base*1.75), (long*.55, base*1.6), (long, base*.88)], [(0, 'u'), (long*.22, 'o'), (long*.45, 'o'), (long*.75, 'a'), (long, 'a')], [(0, 0), (.05, .55), (long*.35, 1), (long*.7, .75), (long, 0)], size, .07)

def meow(v, rng):
    # A cat's mouth is small: high resonances that open wide on "a", then round
    # off on "ow". The pitch arches over it.
    size = 1.42
    if v == 0:    # the plain question
        return voice(rng, .78, [(0, 500), (.14, 690), (.34, 735), (.58, 600), (.78, 455)], [(0, 'm'), (.08, 'm'), (.19, 'i'), (.36, 'a'), (.60, 'o'), (.78, 'u')], [(0, 0), (.05, .28), (.10, .38), (.24, 1), (.46, .92), (.66, .42), (.78, 0)], size, .035, 1.15, 1.25)
    if v == 1:    # a short one
        return voice(rng, .46, [(0, 560), (.10, 780), (.24, 740), (.46, 540)], [(0, 'm'), (.05, 'm'), (.13, 'i'), (.24, 'a'), (.46, 'o')], [(0, 0), (.04, .3), (.13, 1), (.28, .85), (.46, 0)], size*1.05, .04, 1.2, 1.25)
    if v == 2:    # long and pleading
        return voice(rng, 1.02, [(0, 470), (.18, 640), (.40, 610), (.62, 700), (.82, 610), (1.02, 420)], [(0, 'm'), (.10, 'm'), (.24, 'e'), (.50, 'a'), (.80, 'a'), (1.02, 'u')], [(0, 0), (.08, .32), (.22, .85), (.45, .8), (.62, 1), (.84, .5), (1.02, 0)], size*.98, .04, 1.15, 1.25)
    if v == 3:    # "prrr-ow?" with a rolled start and a rising end
        a = voice(rng, .30, [(0, 330), (.20, 400), (.30, 520)], [(0, 'm'), (.30, 'e')], [(0, 0), (.05, .5), (.22, .6), (.30, .5)], size, .05, 1.35, 1.4, .85)
        b = voice(rng, .46, [(0, 520), (.16, 720), (.30, 690), (.46, 790)], [(0, 'e'), (.14, 'a'), (.32, 'a'), (.46, 'o')], [(0, 0), (.03, .5), (.15, 1), (.32, .7), (.46, 0)], size, .035, 1.2, 1.25)
        return place(.74, (0, a), (.275, b))
    if v == 4:    # a quiet "mew"
        return voice(rng, .52, [(0, 640), (.14, 860), (.30, 830), (.52, 640)], [(0, 'm'), (.08, 'm'), (.17, 'i'), (.32, 'e'), (.52, 'u')], [(0, 0), (.05, .25), (.17, .9), (.32, .7), (.52, 0)], size*1.12, .05, 1.4, 1.3)
    # two in a row, the second one softer
    a = voice(rng, .42, [(0, 540), (.11, 740), (.26, 700), (.42, 560)], [(0, 'm'), (.06, 'm'), (.15, 'i'), (.27, 'a'), (.42, 'o')], [(0, 0), (.04, .3), (.14, 1), (.28, .8), (.42, 0)], size, .035, 1.2, 1.25)
    b = voice(rng, .50, [(0, 500), (.12, 660), (.28, 620), (.50, 450)], [(0, 'm'), (.06, 'm'), (.16, 'e'), (.30, 'a'), (.50, 'u')], [(0, 0), (.05, .25), (.16, .75), (.30, .62), (.50, 0)], size, .04, 1.25, 1.25)
    return place(1.02, (0, a), (.51, b))

def store(kind, variant, y, loudness):
    # A little of the street around it, then the same loudness for every take.
    echo = np.concatenate([y, np.zeros(round(.10*RATE))])
    for delay, gain in ((.019, .13), (.031, .09), (.047, .06)):
        i = round(delay*RATE); echo[i:i+len(y)] += y*gain
    fade = round(.012*RATE); echo[-fade:] *= np.linspace(1, 0, fade)
    frames = np.sqrt(np.convolve(echo**2, np.ones(1100)/1100, 'same'))
    echo *= loudness/frames.max()
    peak = np.abs(echo).max()
    if peak > .70: echo = np.tanh(echo/peak*1.4)/np.tanh(1.4)*.70
    with wave.open(str(OUT/f'{kind}_{variant}.wav'), 'wb') as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
        f.writeframes((echo*32767).astype('<i2').tobytes())

if __name__ == '__main__':
    for kind, make, loudness in (('dodge', dodge, .30), ('whoa', whoa, .30), ('meow', meow, .27)):
        for v in range(6): store(kind, v, make(v, np.random.default_rng(900+v*17+len(kind))), loudness)
