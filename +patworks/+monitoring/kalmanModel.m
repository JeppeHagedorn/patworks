function [F, Q] = kalmanModel(name, q)
    %kalmanModel - Interval-dependent F and Q of a common continuous-time model
    %   [F, Q] = patworks.monitoring.kalmanModel(name, q) returns the state
    %   transition F and the process noise covariance Q of a continuous-time
    %   model as function handles of the interval dt in seconds, for
    %   patworks.monitoring.kalmanFilter with irregular Times:
    %
    %       "randomWalk"        one state (a level that drifts):
    %                           F(dt) = 1,            Q(dt) = q*dt
    %       "constantVelocity"  two states, level and rate (per second):
    %                           F(dt) = [1 dt; 0 1],
    %                           Q(dt) = q*[dt^3/3 dt^2/2; dt^2/2 dt]
    %
    %   Both are the exact discretisation of continuous white noise of
    %   spectral density q: the variance the level gains per second (random
    %   walk), or the density of the white acceleration (constant velocity,
    %   the continuous white noise acceleration model). A step over an
    %   interval therefore equals the steps over its pieces, which is what
    %   makes the filter consistent over irregular gaps.
    %
    %   Inputs:
    %       name - "randomWalk" or "constantVelocity"
    %       q    - spectral density of the process noise, a nonnegative
    %              scalar: (state units)^2 per second for "randomWalk",
    %              (level units)^2 per second^3 for "constantVelocity"
    %
    %   Outputs:
    %       F, Q - function handles of dt (seconds). Pass them to
    %              kalmanFilter with Times and InitialTime, with an H that
    %              observes the states (1 for "randomWalk", [1 0] to
    %              observe the level of "constantVelocity").
    %
    %   Notes:
    %       Any other model is two handles of the same form written by hand
    %       (F = @(dt) ..., Q = @(dt) ...). q is a modelling choice like Q
    %       of a fixed-step filter: tune it on development runs.
    %
    %   References:
    %       Bar-Shalom, Y., Li, X. R. and Kirubarajan, T. (2001). Estimation
    %       with Applications to Tracking and Navigation. Wiley, section
    %       6.2 (discretised continuous-time kinematic models).
    %
    %   Example:
    %       [F, Q] = patworks.monitoring.kalmanModel("constantVelocity", 0.01);
    %       F(0.5), Q(0.5)
    %       t = [0.5; 1; 2.5; 3; 6];
    %       z = [1.1; 1.4; 2.1; 2.6; 4.0];
    %       r = patworks.monitoring.kalmanFilter(z, F, [1 0], Q, 0.04, [1; 0.5], ...
    %           eye(2), Times=t, InitialTime=0);
    %       disp([t r.State])
    %
    %   See also patworks.monitoring.kalmanFilter
    arguments
        name (1,1) string {mustBeMember(name, ["randomWalk", "constantVelocity"])}
        q (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative}
    end
    if name == "randomWalk"
        F = @(~) 1;
        Q = @(dt) q * dt;
    else
        F = @(dt) [1 dt; 0 1];
        Q = @(dt) q * [dt^3/3, dt^2/2; dt^2/2, dt];
    end
end
