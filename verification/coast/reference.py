"""Numerical reference from the Cartesian acceleration, independent of conic elements."""
from decimal import Decimal as D

MU = 2 ** 42
RADIUS = 2 ** 20
SPEED = 2 ** 11
HZ = 120


def dot(p, v):
    return sum(a * b for a, b in zip(p, v))


def norm(p):
    return dot(p, p).sqrt()


def distance(p, q):
    return norm([a - b for a, b in zip(p, q)])


def invariants(p, v, mu=MU):
    energy = dot(v, v) / 2 - D(mu) / norm(p)
    angular = [p[i] * v[j] - p[j] * v[i] for i, j in ((1, 2), (2, 0), (0, 1))]
    return energy, angular


def step(p, v, dt, order):
    """Expand p(t + dt*z) about z=0. Evaluate the polynomial at z=1."""
    terms = [p, [dt * u for u in v]]
    q, w = [], []
    for n in range(order - 1):
        # q = p.p and w = q^(-3/2). At n>0 use 2 q w' = -3 q' w.
        q.append(sum(dot(terms[k], terms[n - k]) for k in range(n + 1)))
        if n == 0:
            w.append(1 / (q[0] * q[0].sqrt()))
        else:
            total = sum((2 * n + k) * q[k] * w[n - k] for k in range(1, n + 1))
            w.append(-total / (2 * n * q[0]))
        factor = -MU * dt * dt / ((n + 1) * (n + 2))
        terms.append([factor * sum(terms[k][axis] * w[n - k] for k in range(n + 1))
                      for axis in range(3)])
    position = [sum(column) for column in zip(*terms)]
    velocity = [sum(n * term for n, term in enumerate(column)) / dt for column in zip(*terms)]
    return position, velocity


def integrate(initial, ticks, order, divisions):
    """Return one position and velocity at each solved tick. Use the caller's Decimal precision."""
    p, v = initial
    previous = 0
    for tick in ticks:
        remaining = D(tick - previous) / HZ
        while remaining > 0:
            r = norm(p)
            free_fall = (r ** 3 / MU).sqrt()
            crossing = r / norm(v)
            dt = min(remaining, min(free_fall, crossing) / divisions)
            p, v = step(p, v, dt, order)
            remaining -= dt
        previous = tick
        yield p, v
