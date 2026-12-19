# Driving Alexandria Line

## Plan your departure

Choose a train in the main menu. The other two remain parked and block their tracks. The timer starts when you choose **Start driving**. There is no train selector during play.

| Raml departure | Path with no request | How to reach the Qaed platform |
| --- | --- | --- |
| Rail 1 · 174 | Bahri | Stay straight. E at the diamond takes you to Qibly. |
| Rail 2 · 180 | Qibly | Press Q before the Raml crossover. |
| Rail 3 · 183 | Joins Rail 2 and continues on Qibly | Press Q before the shared crossover to reach Rail 1. |

Qaed Ibrahim has one Bahri platform. Qibly bypasses it, so take Bahri for the scheduled trip. Approaching Azarita from the mosque, the Qibly platform by Dental College comes first, followed by the intersection and the Bahri platform.

## Controls

| Input | Action |
| --- | --- |
| W / Up | Apply power with the doors fully closed. Release to coast. |
| S / Down | Brake to a stop. |
| Space | Stop immediately. |
| O | Open or close the platform-side doors while stationary. |
| Q / Left, E / Right | Queue left or right for the next junction. Repeat the same input to cancel. |
| R | Change to the opposite cab and reverse travel direction while stopped with doors closed. Clears a queued turn. |
| Mouse, Home | Look around from the fixed seat and recenter the view. |
| Left click / B | Sound the horn / ring the bell. |
| Esc | Release or recapture the mouse. |
| C or 1 / 2 / 3 | Cycle cameras or select cab, chase or orbit. |
| P | Toggle perspective and orthographic projection. |
| T | Override the automatic day, evening and night progression with a manual lighting preset. |
| F1 / F2 / F3 | Developer shortcuts to the departure, mosque approach or Azarita approach. They do not reset the score or timetable. |

![Folding panels, central rail and boarding steps](tram_preview/doors.jpg)

## Listen from the cab

Hold W to hear the electric motor rise in pitch. Release it to coast and listen for the wheels. Brake with S to hear the brake shoes. A sharper clatter follows each bogie over the points. The folding doors hiss while moving and click when fully closed.

## Read the line

The HUD shows speed in km/h, FPS, station distance, points, time remaining and the next junction. Read the available exits before queuing a turn. A choice applies once, when the leading end reaches the points. All three cars follow it. Straight follows the current track. An unavailable turn causes a derailment at the junction.

On the Bahri approach to Azarita, **E** at the west crossover moves onto Qibly. Stay there for Dental College or queue **Q** at the east crossover to return to Bahri. Follow the HUD in reverse, since the choices depend on your approach. On the return from Azarita, **E** at Qaed east enters the turnaround. At Qaed west, **Q** rejoins the Bahri line. The default loop exit leads to Qibly.

The two Raml city branches are accessible from the inbound junctions. At Raml Bahri, Q leads to the siding choice and E leads to the city branch. At the siding, straight goes to Rail 2 and Q goes to Rail 3. Remember which bay you left. Hitting a parked tram or buffer ends a scheduled trip.

## Stop and score

At 36 km/h, allow about 25 m to brake. At the maximum speed of roughly 60 km/h, allow about 69 m. These estimates assume continuous braking at 2 m/s². Start earlier to leave room for corrections. The station distance counts down to the stopping target and stays at zero after you pass it.

| Event | Effect |
| --- | --- |
| Stop error up to 1 m / up to 3 m / greater | 50 / 30 / 10 points inside the station sensor |
| Punctuality | Up to 30 extra points per scored stop. Each full second late costs one of these points. |
| Boarding | 10 points when the doors fully open. The same station has a 20-second cooldown, even if you reopen the doors. |
| Missed station or opening doors while moving | −20 points |
| Derailment, parked tram or buffer impact | Immediate trip failure |

Raml is the starting stop and earns boarding points only. The targets are **75 seconds** for Qaed Ibrahim and **140 seconds** for Azarita, measured from departure menu confirmation. A perfect on-time stop at both scored stations earns 160 points before boarding bonuses. The final stop can trigger the result before you open its doors.

The scheduled trip ends when both scored stations are resolved, the score drops below zero, a fatal incident occurs or the timer exceeds 180 seconds. You need at least 140 points at completion. **Play again** reloads the departure menu.

## Free drive

Choose **Keep driving** after a win. You retain your position and winning score. Timetable deadlines end, while boarding cooldowns, missed stops, switches and collision rules remain active. A failure shows **Low score** and resets points to zero. Continue to resume at rest. After a collision or derailment the train backs away two metres, giving you room to correct the mistake.
