"""Reference outputs of a Kalman filter on irregular times for KalmanFilterTest.

An independent plain-NumPy recursion, written step by step: at every row it
builds the transition and process noise of the interval dt = t(k) - t(k-1)
(dt(1) = t(1) - t0) from the closed forms of the continuous-time model, then
predicts and corrects in the textbook form (explicit ``inv`` of the
innovation covariance and the short update ``P = (I - K H) P``), not the
Joseph form of patworks.monitoring.kalmanFilter. The two agree in exact
arithmetic, so the MATLAB filter matches these numbers to round-off.

Times are dyadic fractions of a second (multiples of 1/8 s), so they are
exact as numbers, durations (milliseconds) and datetimes, and the MATLAB
test can give them in all three forms.

Two cases:

``RandomWalk`` - one state, one channel; F(dt) = 1, Q(dt) = q dt with
    q = 0.02, R = 0.09, x0 = 1, P0 = 4, t0 = 2 s. 20 rows with a long gap
    (6 s) before row 11; row 7 is missing.

``ConstantVelocity`` - level and slope, two channels; F(dt) = [1 dt; 0 1],
    Q(dt) = q [dt^3/3 dt^2/2; dt^2/2 dt] with q = 0.05,
    H = [1 0; 1 2], R = [0.5 0.1; 0.1 0.8], x0 = [0; 1], P0 = diag(4, 1),
    t0 = 0. 18 rows; row 6 fully missing, row 10 misses channel 1.

JSON layout per case (T rows): ``Times`` and ``InitialTime`` in seconds;
``Z`` with missing values stored as 0 and ``Missing`` (1 = missing);
``PriorState``/``State`` T-by-n; ``PriorCovariance``, ``Covariance``
T-by-(n*n), ``InnovationCovariance`` T-by-(m*m) and ``Gain`` T-by-(n*m),
each row one matrix in column-major (MATLAB) order; ``Innovation`` T-by-m.
Entries of missing channels are 0 (compare them only where observed).

Needs numpy. Run from the repository root:
    python3 tests/fixtures/make_kalman_irregular_fixture.py
"""
import json
from pathlib import Path

import numpy as np


def random_walk_matrices(q):
    return (lambda dt: np.array([[1.0]]),
            lambda dt: np.array([[q * dt]]))


def constant_velocity_matrices(q):
    return (lambda dt: np.array([[1.0, dt], [0.0, 1.0]]),
            lambda dt: q * np.array([[dt ** 3 / 3.0, dt ** 2 / 2.0],
                                     [dt ** 2 / 2.0, dt]]))


def kalman(Z, times, t0, F_of, Q_of, H, R, x0, P0):
    n, m = len(x0), H.shape[0]
    x, P = np.array(x0, dtype=float), np.array(P0, dtype=float)
    out = {key: [] for key in ["PriorState", "PriorCovariance", "State", "Covariance",
                               "Innovation", "InnovationCovariance", "Gain"]}
    previous = t0
    for z, t in zip(Z, times):
        dt = t - previous
        previous = t
        F = F_of(dt)
        Q = Q_of(dt)
        x = F @ x
        P = F @ P @ F.T + Q
        out["PriorState"].append(x.copy())
        out["PriorCovariance"].append(P.flatten(order="F"))
        obs = ~np.isnan(z)
        e = np.zeros(m)
        S = np.zeros((m, m))
        K = np.zeros((n, m))
        if obs.any():
            Ho = H[obs, :]
            Ro = R[np.ix_(obs, obs)]
            eo = z[obs] - Ho @ x
            So = Ho @ P @ Ho.T + Ro
            Ko = P @ Ho.T @ np.linalg.inv(So)
            x = x + Ko @ eo
            P = (np.eye(n) - Ko @ Ho) @ P
            e[obs] = eo
            S[np.ix_(obs, obs)] = So
            K[:, obs] = Ko
        out["State"].append(x.copy())
        out["Covariance"].append(P.flatten(order="F"))
        out["Innovation"].append(e)
        out["InnovationCovariance"].append(S.flatten(order="F"))
        out["Gain"].append(K.flatten(order="F"))
    return {key: np.array(value).tolist() for key, value in out.items()}


def case(Z, times, t0, F_of, Q_of, H, R, x0, P0, extra):
    missing = np.isnan(Z)
    ref = {"Times": times.tolist(), "InitialTime": t0,
           "H": H.tolist(), "R": R.tolist(), "x0": list(x0), "P0": P0.tolist(),
           "Z": np.where(missing, 0.0, Z).tolist(),
           "Missing": missing.astype(int).tolist()}
    ref.update(extra)
    ref.update(kalman(Z, times, t0, F_of, Q_of, H, R, x0, P0))
    return ref


def random_walk_case():
    q, t0 = 0.02, 2.0
    k = np.arange(1, 21, dtype=float)
    steps = 0.125 * (1 + (7 * np.arange(20)) % 13)      # 0.125 .. 1.625 s
    steps[10] = 6.0                                      # a gap before row 11
    times = t0 + np.cumsum(steps)
    truth = 1.0 + 0.5 * (times > 12.0)
    z = truth + 0.3 * np.sin(1.7 * k) + 0.1 * np.cos(4.3 * k)
    z[6] = np.nan
    Z = z.reshape(-1, 1)
    F_of, Q_of = random_walk_matrices(q)
    return case(Z, times, t0, F_of, Q_of, np.array([[1.0]]), np.array([[0.09]]),
                [1.0], np.array([[4.0]]), {"q": q})


def constant_velocity_case():
    q, t0 = 0.05, 0.0
    H = np.array([[1.0, 0.0], [1.0, 2.0]])
    R = np.array([[0.5, 0.1], [0.1, 0.8]])
    k = np.arange(1, 19, dtype=float)
    steps = 0.25 * (1 + (5 * np.arange(18)) % 7)       # 0.25 .. 1.75 s
    steps[12] = 3.5
    times = t0 + np.cumsum(steps)
    position = 0.5 + 1.1 * times + 0.02 * times ** 2
    velocity = 1.1 + 0.04 * times
    truth = np.column_stack([position, velocity])
    noise = np.column_stack([0.6 * np.sin(1.3 * k + 0.2), 0.7 * np.cos(2.1 * k)])
    Z = truth @ H.T + noise
    Z[5, :] = np.nan
    Z[9, 0] = np.nan
    F_of, Q_of = constant_velocity_matrices(q)
    return case(Z, times, t0, F_of, Q_of, H, R, [0.0, 1.0], np.diag([4.0, 1.0]), {"q": q})


def main():
    ref = {
        "_comment": "Generated by tests/fixtures/make_kalman_irregular_fixture.py; see its docstring.",
        "RandomWalk": random_walk_case(),
        "ConstantVelocity": constant_velocity_case(),
    }
    path = Path(__file__).with_name("kalman_irregular_reference.json")
    path.write_text(json.dumps(ref, indent=1) + "\n")
    print(f"wrote {path}")
    for name in ["RandomWalk", "ConstantVelocity"]:
        c = ref[name]
        print(name, "times", c["Times"][:4], "...", c["Times"][-1])
        print(name, "final state", repr(c["State"][-1]), "covariance", repr(c["Covariance"][-1]))


if __name__ == "__main__":
    main()
