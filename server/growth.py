"""Simulates Don't Let It Die with the server's real rules, minute by minute, for different numbers of new players a day.
Everything about people (retention, when they press, who answers a push, who pays) is an assumption, set at the top."""
import math, sys, json
import numpy as np

DAYS = 120
RET = lambda d: 1.0 if d == 0 else 0.30 * d ** -0.63          # share of a day's installs still playing d days later (D1 30%, D7 9%, D30 3.5%)
PRESS_SHARE = 0.8                                             # of today's players, how many spend their press
ZONES = [(-5 * 60, 0.35), (60, 0.35), (8 * 60, 0.30)]         # Americas, Europe, Asia: offset from UTC in minutes, share
PUSH_ON = 0.5                                                 # share who allowed notifications
PUSH_60S = 0.04                                               # of those awake, who open and press within a minute of the danger push
PUSH_10MIN = 0.10                                             # who open within ten minutes of the death push
PAY = [0.010, 0.006, 0.003, 0.0015]                           # chance that one person looking at dead Kevin pays, by price tier
PRICE = [0.99, 1.99, 4.99, 9.99]
OTHER = 0.0015 * 2.2                                          # names, outfits, leaves: dollars per player per day
APPLE = 0.15
NURSERY, MIN_DAY = 40, 1440

def activity():
    a = np.zeros(1440)
    for m in range(1440):
        h = m / 60
        a[m] = 0 if h < 7.5 else (0.6 + 0.9 * math.exp(-((h - 20.5) / 2.5) ** 2) + 0.3 * math.exp(-((h - 12.5) / 2) ** 2)) if h < 24 else 0
    a[:60] = 0.25; a[60:450] = 0.03                           # a few night owls
    return a / a.sum()
ACT = activity()
WORLD = sum(w * np.roll(ACT, -off) for off, w in ZONES)       # share of a day's presses in each UTC minute
AWAKE = np.array([sum(w for off, w in ZONES if 8 * 60 <= (m + off) % 1440 < 23 * 60) for m in range(1440)])

def window(p): n = max(20, p); return min(360, max(1, math.log(5 * n) * 1440 / n))

def run(new, seed, floor=1.0, panic=150, spike=None):
    rng = np.random.default_rng(seed)
    ret = np.array([RET(d) for d in range(DAYS)])
    t, deadline, tier, born, n = 0, 1440.0, 0, 0, 1
    dead_until = None
    lives, deaths, revived, money, by_panic, saved_panic, panics = [], np.zeros(DAYS), 0, 0.0, 0, 0, 0
    dau_log = []; stamps = []
    for day in range(DAYS):
        dau = new * ret[:day + 1].sum()
        if spike:
            for d0, size in spike:
                if day >= d0: dau += size * ret[day - d0]
        dau_log.append(dau)
        p = dau * PRESS_SHARE
        nursery = p < NURSERY
        win = min(360, max(floor, math.log(5 * max(20, p)) * 1440 / max(20, p)))
        lam = p * WORLD
        presses = rng.poisson(lam)
        strike = rng.integers(15 * 60, 21 * 60)
        money += dau * OTHER
        for m in range(1440):
            now = day * 1440 + m
            if dead_until is not None:
                if now < dead_until: continue
                dead_until = None; n += 1; tier = 0; born = now
                deadline = now + (1440 if nursery else win)
            k = presses[m]
            died = False
            if panic is not None and p >= panic and m == strike and deadline - now > 1:
                panics += 1
                helpers = rng.binomial(int(dau * 1.5 * PUSH_ON * AWAKE[m]), PUSH_60S)
                if k + helpers > 0: saved_panic += 1; k = max(k, 1)
                else: died = True; by_panic += 1
            if not died and k == 0 and now >= deadline: died = True
            if not died and k > 0:
                # a window of a minute or less: it dies if some gap between two presses inside this minute is longer than the window
                if win <= 1 and lam[m] >= 3 and rng.random() < 1 - math.exp(-lam[m] * math.exp(-lam[m] * win)): died = True
                if not died:
                    if nursery: deadline = min(now + 7 * 1440, max(deadline, now) + min(36 * 60, max(60, 36 * 60 / max(1, p))))
                    else: deadline = now + win
            if died:
                deaths[day] += 1
                viewers = rng.binomial(int(dau * 1.5 * PUSH_ON * AWAKE[m]), PUSH_10MIN) + rng.poisson(lam[m] * 10 * 1.5)
                c = PAY[min(tier, 3)]
                if tier < 4 and rng.random() < 1 - (1 - c) ** viewers:   # four revivals a creature, as on the server
                    revived += 1; money += PRICE[min(tier, 3)]; tier += 1
                    deadline = now + (1440 if nursery else win)
                else:
                    lives.append((now - born) / 1440); dead_until = now + 10; stamps.append(now)
    lives = np.array(lives) if lives else np.array([DAYS])
    last30 = deaths[-30:].sum() / 30
    return dict(dau=dau_log[-1], pressers=dau_log[-1] * PRESS_SHARE, window=min(360, max(floor, math.log(5 * max(20, dau_log[-1] * PRESS_SHARE)) * 1440 / max(20, dau_log[-1] * PRESS_SHARE))), creatures=n, deaths_per_day=last30,
                median_life=float(np.median(lives)), longest=float(lives.max()), revived=revived, panic_deaths=by_panic,
                panic_saved=saved_panic / max(1, panics), money=money * (1 - APPLE), installs=new * DAYS + sum(x[1] for x in spike or []), peak=max(dau_log), stamps=stamps, dau_log=dau_log)

