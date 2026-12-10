#!/usr/bin/env python3
"""Cold-charging cut-off logic in ups_monitor (no hardware touched)."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import ups_monitor as um  # noqa: E402

ok = um.charge_allowed

# feature off or no temperature -> always charge (the board default)
assert ok(True, -10, False, 10) and ok(False, -10, False, 10)
assert ok(False, None, True, 10)

# charging: pauses only below the threshold
assert ok(True, 10.0, True, 10)
assert not ok(True, 9.9, True, 10)

# paused: resumes only at threshold + hysteresis
assert not ok(False, 10.0, True, 10)
assert not ok(False, 14.9, True, 10)
assert ok(False, 15.0, True, 10)

# walk the temperature down and back up: exactly one pause and one resume
state, flips = True, []
for t in [20, 15, 11, 10, 9, 9.5, 10.5, 12, 14, 9, 13, 15, 16, 12, 10]:
    new = ok(state, t, True, 10)
    if new != state:
        flips.append((t, new))
    state = new
assert flips == [(9, False), (15, True)], flips

# averaging: first reading taken as is, then moves gradually; None readings are ignored
a = um.TempAverage(tau_s=300)
assert a.update(None, 0) is None
assert a.update(20.0, 0) == 20.0
v = a.update(0.0, 2)                 # one 2 s poll toward 0 °C
assert 19.8 < v < 19.9, v
assert a.update(None, 4) == v
for i in range(3, 3000):             # long cold spell converges to the new temperature
    v = a.update(0.0, 2 * i)
assert v < 0.1, v
a2 = um.TempAverage(tau_s=300)       # a brief spike barely moves it
a2.update(5.0, 0)
assert a2.update(40.0, 2) < 5.5

print('test_ups OK')
